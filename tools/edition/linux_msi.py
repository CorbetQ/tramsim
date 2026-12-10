#!/usr/bin/env python3
"""Build a native Windows MSI on Linux using Debian msitools (wixl/msibuild).

The canonical authoring is the .wxs produced by windows_2027.py. A native WiX 5
build and Windows installation/repair test also run on each Windows CI runner.
"""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET


def cross_build(authoring: Path, target: Path, arch: str) -> None:
    root = ET.parse(authoring).getroot()
    for element in root.iter():
        element.tag = element.tag.rsplit("}", 1)[-1]
    product = root.find("Package")
    if product is None or product.get("Scope") != "perUser":
        raise ValueError("Expected the per-user Angers WiX 5 package")
    product.tag = "Product"
    product.set("Id", "*")
    product.set("Codepage", "1252")
    product.insert(0, ET.Element("Package", InstallerVersion=product.attrib.pop("InstallerVersion"),
                                 InstallScope=product.attrib.pop("Scope"), Compressed="yes"))
    root_dir = ET.SubElement(product, "Directory", Id="TARGETDIR", Name="SourceDir")
    for folder in product.findall("StandardDirectory"):
        product.remove(folder)
        folder.tag = "Directory"
        root_dir.append(folder)

    # wixl 0.106 consumes WiX 3 input. Carry unsupported WiX settings into the
    # standard MSI tables below. Both products carry only 64-bit components.
    root.set("xmlns", "http://schemas.microsoft.com/wix/2006/wi")
    queries = []
    payload = {}
    for element in product.iter():
        if element.tag == "MajorUpgrade":
            if element.attrib.pop("Schedule") != "afterInstallInitialize":
                raise ValueError("Unsupported upgrade schedule")
            queries.append("UPDATE `InstallExecuteSequence` SET `Sequence` = 1501 "
                           "WHERE `Action` = 'RemoveExistingProducts'")
        elif element.tag == "RemoveFolder" and "Directory" in element.attrib:
            directory = element.attrib.pop("Directory")
            queries.append(f"UPDATE `RemoveFile` SET `DirProperty` = '{directory}' "
                           f"WHERE `FileKey` = '{element.get('Id')}'")
        elif element.tag == "MediaTemplate":
            element.attrib.pop("CompressionLevel", None)
        elif element.tag == "File":
            source = Path(element.get("Source")).resolve(strict=True)
            directory = source.parent
            while not (directory / "TramSimAngers2027.exe").is_file():
                if directory == directory.parent:
                    raise ValueError(f"No game executable alongside {source}")
                directory = directory.parent
            payload[source.relative_to(directory)] = source
            element.set("Source", os.path.relpath(source, authoring.parent))
        if "Bitness" in element.attrib:
            if element.attrib.pop("Bitness") != "always64":
                raise ValueError("Expected a native 64-bit package")
            element.set("Win64", "yes")
    wix3 = authoring.with_suffix(".wixl.wxs")
    ET.ElementTree(root).write(wix3, encoding="utf-8", xml_declaration=True)
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = target.with_suffix(".building.msi")
    try:
        # wixl 0.106 accepts x64 for 64-bit tables. MSI Processor is set in
        # SummaryInformation. ARM64 EXE bytes already come from the ARM archive.
        subprocess.run(["wixl", "-a", "x64", "-o", temporary, wix3.name],
                       cwd=authoring.parent, check=True)
        properties = subprocess.check_output(["msiinfo", "export", temporary, "Property"], text=True)
        secure = next(row.split("\t")[1] for row in properties.splitlines()
                      if row.startswith("SecureCustomProperties\t"))
        queries.append(f"UPDATE `Property` SET `Value` = '{secure};INSTALLDIR' "
                       "WHERE `Property` = 'SecureCustomProperties'")
        template = ("Arm64" if arch == "arm64" else "x64") + ";" + product.get("Language")
        command = ["msibuild", temporary, "-q", *queries,
                   "-s", product.get("Name"), product.get("Manufacturer"), template]
        subprocess.run(command, check=True)
        summary = subprocess.check_output(["msiinfo", "suminfo", temporary], text=True)
        if f"Template: {template}" not in summary:
            raise RuntimeError(f"MSI architecture verification failed: {summary}")
        with tempfile.TemporaryDirectory(prefix="angers-msi-") as directory:
            subprocess.run(["msiextract", "-C", directory, temporary], check=True,
                           stdout=subprocess.DEVNULL)
            unpacked = Path(directory) / "Programs" / "TramSimAngers2027" / arch
            extracted = {p.relative_to(unpacked) for p in unpacked.rglob("*") if p.is_file()}
            if extracted != set(payload):
                raise ValueError("Installer payload differs from the verified portable version")
            for name, source in payload.items():
                with source.open("rb") as a, (unpacked / name).open("rb") as b:
                    if hashlib.file_digest(a, "sha256").digest() != hashlib.file_digest(b, "sha256").digest():
                        raise ValueError(f"Corrupted installer file: {name}")
        temporary.replace(target)
    finally:
        temporary.unlink(missing_ok=True)
        wix3.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--arch", choices=("x64", "arm64"), required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    started = time.monotonic()
    target = args.output.resolve()
    cross_build(args.source.resolve(), target, args.arch)
    with target.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    target.with_name(target.name + ".sha256").write_text(f"{digest}  {target.name}\n")
    print(f"{target.name}: {target.stat().st_size} bytes, SHA-256 {digest}, "
          f"payload verified in {time.monotonic() - started:.1f} s")
