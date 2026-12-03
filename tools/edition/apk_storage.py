#!/usr/bin/env python3
"""Keep indexed Angers geometry directly seekable inside an APK.

Godot can deflate .bin assets. Android then cannot seek those compressed assets
without extra decompression. This tool copies an APK without extracting it,
changes only indexed blobs to ZIP_STORED, and checks their uncompressed bytes.
A changed archive is UNSIGNED: zipalign and apksigner must run afterwards.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import shutil
import zipfile
from pathlib import Path, PurePosixPath

INDEXED = re.compile(r"^assets/data/scenes/angers[^/]*\.bin$")
SIGNATURE = re.compile(r"^META-INF/(?:MANIFEST\.MF|[^/]+\.(?:SF|RSA|DSA|EC))$", re.I)


def _digest(archive: zipfile.ZipFile, name: str) -> str:
    digest = hashlib.sha256()
    with archive.open(name) as stream:
        while chunk := stream.read(1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest()


def inspect(apk: Path) -> dict:
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        if len(set(names)) != len(names):
            raise ValueError("Duplicate APK entries are not supported")
        for name in names:
            path = PurePosixPath(name)
            if path.is_absolute() or ".." in path.parts or "\\" in name:
                raise ValueError("Unsafe APK entry")
        indexed = [info for info in archive.infolist() if INDEXED.fullmatch(info.filename)]
        if not indexed:
            raise ValueError("No directly addressable indexed Angers geometry in APK")
        return {"indexed": [{"path": info.filename, "bytes": info.file_size, "crc32": f"{info.CRC:08x}",
                             "sha256": _digest(archive, info.filename),
                             "stored": info.compress_type == zipfile.ZIP_STORED} for info in indexed]}


def verify_embedded(apk: Path, staged_manifest: Path) -> int:
    """Compare the signed mobile package with the exact staged inputs, before Godot import."""
    expected = staged_manifest.read_bytes()
    manifest = json.loads(expected)
    if (manifest.get("edition"), manifest.get("platform"), manifest.get("offline")) != ("angers", "mobile", True):
        raise ValueError("Expected the offline Angers mobile manifest")
    rows = [row for row in manifest["files"] if row["path"].endswith((".json", ".bin"))]
    if not rows:
        raise ValueError("No raw data in staging manifest")
    with zipfile.ZipFile(apk) as archive:
        if archive.read("assets/data/editions/embedded.json") != expected:
            raise ValueError("APK offline manifest differs from mobile staging")
        for row in rows:
            name = "assets/" + row["path"]
            if archive.getinfo(name).file_size != row["bytes"] or _digest(archive, name) != row["sha256"]:
                raise ValueError(f"APK data differ from staging: {name}")
    return len(rows)


def make_seekable(source: Path, destination: Path) -> dict:
    source, destination = source.resolve(), destination.resolve()
    if source == destination:
        raise ValueError("Source APK must be preserved; use a different output path")
    if destination.exists():
        raise ValueError("Output APK already exists")
    before = inspect(source)
    if all(row["stored"] for row in before["indexed"]):
        return {"schema": 1, "changed": False, "signature_invalidated": False,
                "indexed": before["indexed"], "output_created": False}
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_name(destination.name + ".partial")
    if temporary.exists():
        raise ValueError("Partial APK already exists; preserve or remove it explicitly")
    try:
        with zipfile.ZipFile(source) as incoming, zipfile.ZipFile(temporary, "w", allowZip64=False) as outgoing:
            outgoing.comment = incoming.comment
            for entry in incoming.infolist():
                if SIGNATURE.fullmatch(entry.filename):
                    continue
                target = copy.copy(entry)
                if INDEXED.fullmatch(entry.filename):
                    target.compress_type = zipfile.ZIP_STORED
                # Reading through ZipFile verifies each input CRC while streaming.
                with incoming.open(entry) as src, outgoing.open(target, "w") as dst:
                    shutil.copyfileobj(src, dst, length=1024 * 1024)
        after = inspect(temporary)
        for first, last in zip(before["indexed"], after["indexed"], strict=True):
            if not last["stored"] or any(first[key] != last[key] for key in ("path", "bytes", "crc32", "sha256")):
                raise ValueError("Indexed geometry changed while rewriting APK")
        # Also compare every remaining entry's size, CRC and compression method.
        with zipfile.ZipFile(source) as incoming, zipfile.ZipFile(temporary) as outgoing:
            expected = {info.filename: info for info in incoming.infolist() if not SIGNATURE.fullmatch(info.filename)}
            if set(expected) != set(outgoing.namelist()):
                raise ValueError("APK payload entry set changed")
            for name, first in expected.items():
                last = outgoing.getinfo(name)
                compression = zipfile.ZIP_STORED if INDEXED.fullmatch(name) else first.compress_type
                if (first.file_size, first.CRC, compression) != (last.file_size, last.CRC, last.compress_type):
                    raise ValueError("APK payload metadata changed")
        temporary.replace(destination)
    except BaseException:
        temporary.unlink(missing_ok=True)
        raise
    return {"schema": 1, "changed": True, "signature_invalidated": True,
            "indexed": after["indexed"], "output_created": True,
            "required_next_steps": ["zipalign -P 16", "apksigner sign", "apksigner verify"]}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--check", action="store_true", help="fail unless every indexed blob is ZIP_STORED")
    parser.add_argument("--staged-manifest", type=Path, help="also check every raw JSON/BIN in the final APK against mobile staging")
    args = parser.parse_args()
    if args.staged_manifest and not args.check:
        parser.error("--staged-manifest applies to the final --check")
    if args.check:
        report = inspect(args.input)
        report["ok"] = all(row["stored"] for row in report["indexed"])
        if args.staged_manifest:
            report["verified_raw_files"] = verify_embedded(args.input, args.staged_manifest)
        if not report["ok"]:
            raise SystemExit("Indexed APK blobs must be ZIP_STORED")
    else:
        if args.output is None:
            parser.error("--output is required unless --check is used")
        report = make_seekable(args.input, args.output)
    text = json.dumps(report, indent=2) + "\n"
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(text)
    print(text, end="")


if __name__ == "__main__":
    main()
