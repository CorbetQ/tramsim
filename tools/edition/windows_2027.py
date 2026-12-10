#!/usr/bin/env python3
"""Build both offline Windows distributions from the same Angers source snapshot.

python tools/edition/windows_2027.py --godot /path/to/godot --output /tmp/angers-build
"""

import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import zipfile

from build import ROOT, sha256, stage, validate, windows_support

PRODUCT = "TramSimAngers2027"
GODOT_VERSION = "4.6.3"
TARGETS = {"x64": "Windows", "arm64": "Windows ARM64"}


def godot_run(engine, arguments, cwd, log, *, expect=None):
    started = time.monotonic()
    with log.open("w", encoding="utf-8") as output:
        status = subprocess.run([engine, "--headless", "--audio-driver", "Dummy", *arguments],
                                cwd=cwd, stdout=output, stderr=subprocess.STDOUT)
    content = log.read_text(encoding="utf-8", errors="replace")
    if status.returncode or re.search(r"(?m)^(SCRIPT ERROR|ERROR:|ECHEC)|Parse Error:", content):
        raise RuntimeError(f"Godot failed, see {log}\n{content[-3000:]}")
    if expect and expect not in content:
        raise RuntimeError(f"Missing expected startup marker {expect!r}, see {log}")
    return round(time.monotonic() - started, 2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="Fresh, empty build directory")
    parser.add_argument("--runtime-cache", type=Path, default=Path.home()/".cache/tramsim-godot")
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    version = subprocess.check_output([engine, "--version"], text=True).strip()
    if not version.startswith(GODOT_VERSION + ".stable.official."):
        parser.error(f"Official Godot {GODOT_VERSION} is required; found {version}")
    target = args.output.resolve()
    if target.exists() and any(target.iterdir()):
        parser.error(f"Choose an empty output directory: {target}")
    target.mkdir(parents=True, exist_ok=True)
    # A build under the checkout must never be scanned as another Godot project.
    (target / ".gdignore").touch()
    project, support = target/"pc", target/"support"
    reports, empty, dist = target/"reports", target/"empty", target/"dist"
    for folder in (reports, empty, dist):
        folder.mkdir()
    started = time.monotonic()
    stage(ROOT, project, "pc")
    receipt = {"engine": version, "stage": validate(project), "targets": {}}
    windows_support(ROOT, support)
    product_version = re.search(r'^config/version="([^"]+)"$',
                                (project/"project.godot").read_text(), re.M).group(1)
    (support/"product-version.txt").write_text(product_version+"\n")
    receipt["import_seconds"] = godot_run(engine, ["--editor", "--path", str(project), "--import"],
                                         empty, reports/"import.log")
    replay_digest = None
    for arch, preset in TARGETS.items():
        payload = target/f"win-{arch}"
        payload.mkdir()
        pack = payload/(PRODUCT + ".pck")
        seconds = godot_run(engine, ["--path", str(project), "--export-pack", preset, str(pack)],
                            empty, reports/f"export-{arch}.log")
        godot_run(engine, ["--path", str(empty), "--main-pack", str(pack), "-s",
                           str(ROOT/"tools/edition/verify_export.gd")],
                  empty, reports/f"reopen-{arch}.log", expect="ANGERS_EXPORT|passed")
        godot_run(engine, ["--path", str(empty), "--main-pack", str(pack), "--quit-after", "20",
                           "--", "--windows-package-smoke"],
                  empty, reports/f"boot-{arch}.log", expect="WINDOWS_PACKAGE_SMOKE|ready")
        replay = ["--path", str(empty), "--main-pack", str(pack), "--script",
                  "res://src/diagnostics/angers_service_replay.gd"]
        if replay_digest:
            replay.extend(["--", "--expect=" + replay_digest])
        replay_log = reports/f"replay-{arch}.log"
        godot_run(engine, replay, empty, replay_log, expect="ANGERS_REPLAY_V1|")
        match = re.search(r"ANGERS_REPLAY_V1\|([a-f0-9]{64})\|", replay_log.read_text())
        if not match:
            raise RuntimeError(f"No simulation digest found in {replay_log}")
        replay_digest = match.group(1)
        (support/"replay-sha256.txt").write_text(replay_digest + "\n")
        receipt["simulation_replay_sha256"] = replay_digest
        subprocess.run([sys.executable, support/"tools/windows/prepare_runtime.py",
                        "--arch", arch, "--destination", payload, "--cache", args.runtime_cache,
                        "--godot-version", GODOT_VERSION], check=True)
        # Run this only on a physical Windows PC for release-grade GPU measurements.
        shutil.copyfile(support/"tools/windows/qualify_performance.ps1", payload/"qualify_performance.ps1")
        subprocess.run([sys.executable, support/"tools/windows/build_installer.py", "--source", payload,
                        "--arch", arch, "--version", product_version,
                        "--output", target/f"{PRODUCT}-{arch}.wxs"], check=True)
        archive = dist/f"{PRODUCT}-windows-{arch}.zip"
        with zipfile.ZipFile(archive, "x", zipfile.ZIP_DEFLATED, compresslevel=5) as z:
            for file in sorted(p for p in payload.rglob("*") if p.is_file()):
                z.write(file, file.relative_to(payload))
        digest = sha256(archive)
        (dist/(archive.name + ".sha256")).write_text(f"{digest}  {archive.name}\n")
        receipt["targets"][arch] = {"zip": archive.name, "zip_bytes": archive.stat().st_size,
                                     "sha256": digest, "pck_sha256": sha256(pack),
                                     "export_seconds": seconds, "runtime": json.loads(
                                         (payload/"RUNTIME-PROVENANCE.json").read_text())}
    receipt.update(total_seconds=round(time.monotonic() - started, 2),
                   pck_menu_boot="passed under build-host Godot",
                   windows_installation="requires native CI or a physical Windows PC", physical_gpu_measured=False)
    (reports/"build.json").write_text(json.dumps(receipt, ensure_ascii=False, indent=2)+"\n")
    print(json.dumps(receipt, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
