#!/usr/bin/env python3
"""Build a self-contained Angers source tree; never edit or delete the source project.

python tools/edition/build.py stage --platform pc --output build/angers/pc
python tools/edition/build.py validate --stage build/angers/pc
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import uuid
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[2]
EDITION = json.loads((ROOT / "data/editions/angers.json").read_text(encoding="utf-8"))
VARIANTS = frozenset(EDITION["variants"])
KITS = frozenset(EDITION["kits"])
HEAVY = ("tram_parts/", "tram_livery/", "assets/models/", "assets/lightmaps/")
RX = re.compile(rb"res://([^\"'\s\x00:]+)")
CITY_DIRS = {"free", "scenes", "networks", "missions", "stations", "station_models"}
MSI_NAMESPACE = "2cc426f3-d3b3-4c29-8752-78dc5ba5a00a"
EDITION_README = """# TramSim Angers 2027

Simulateur PC hors ligne du réseau angevin. Les trains de service sont les Citadis
302 et 305 Irigo. Le 405 est une étude accessible en conduite libre.

Pour l’installation sous Windows 11, ouvrir le MSI correspondant à votre PC
(x64 pour Intel ou AMD, ARM64 pour Snapdragon). À la fin, cocher Lancer TramSim
Angers 2027 puis cliquer sur Terminer. Le raccourci TramSim Angers 2027 se trouve
ensuite dans le menu Démarrer. Avec le ZIP portable, extraire le dossier entier
et ouvrir TramSimAngers2027.exe.

Depuis l’accueil, choisir Jour ou Nuit sous Belle-Beille Campus → Le Quai
pour parcourir les sept stations de la ligne B en Citadis 305.
Choisir Dépôt Raymond-Perron pour préparer une rame, sortir sur la ligne A
et revenir au dépôt pour le remisage.

Les sauvegardes se trouvent dans %APPDATA%\\TramSimAngers2027.
Les crédits et la provenance du moteur sont dans CREDITS.md et RUNTIME-PROVENANCE.json.
"""


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest()


def safe_relative(value: str) -> str:
    path = PurePosixPath(value.removeprefix("res://"))
    if path.is_absolute() or ".." in path.parts or "\\" in value or not path.parts:
        raise ValueError(f"Unsafe resource path: {value!r}")
    return path.as_posix()


def source_file(root: Path, relative: str) -> Path:
    relative = safe_relative(relative)
    path = root / relative
    if path.is_symlink() or not path.resolve().is_relative_to(root.resolve()):
        raise ValueError(f"Resource escapes source tree: {relative}")
    if not path.is_file():
        raise ValueError(f"Missing source dependency: {relative}")
    return path


def atomic_text(path: Path, text: str) -> None:
    """Replace the directory entry only after the new contents have been written."""
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + ".edition-tmp")
    temporary.write_text(text, encoding="utf-8")
    temporary.replace(path)


def write_json(path: Path, data: object) -> None:
    atomic_text(path, json.dumps(data, ensure_ascii=False, indent=1) + "\n")


def copy_source(root: Path, output: Path, relative: str) -> None:
    source = source_file(root, relative)
    target = output / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    # Keep a snapshot even when Blender or Godot rewrites a mesh in place during
    # another editor session. A staged hard link would change behind the manifest.
    shutil.copyfile(source, target)
    sidecar = source.with_name(source.name + ".import")
    if sidecar.is_file():
        shutil.copyfile(sidecar, target.with_name(target.name + ".import"))


def resource_dependencies(path: Path, relative: str) -> set[str]:
    """Follow source resource references and external glTF images/buffers."""
    data = path.read_bytes()
    dependencies: set[str] = set()
    if path.suffix in (".json", ".gd", ".tres", ".tscn", ".scn", ".res", ".gdshader"):
        for value in RX.findall(data):
            candidate = value.decode("utf-8", errors="strict")
            # Procedural pseudo-paths have no corresponding source file.
            if candidate.endswith(("/", "%s", "%s.json")) or any(c in candidate for c in ("%", "*", "{", "}")):
                continue
            dependencies.add(safe_relative(candidate))
    if path.suffix == ".glb":
        if len(data) < 20 or data[:4] != b"glTF":
            raise ValueError(f"Invalid GLB: {relative}")
        length, kind = struct.unpack_from("<II", data, 12)
        if kind != 0x4E4F534A or 20 + length > len(data):
            raise ValueError(f"Truncated GLB JSON: {relative}")
        gltf = json.loads(data[20:20 + length])
        for item in gltf.get("images", []) + gltf.get("buffers", []):
            uri = item.get("uri", "")
            if uri and not uri.startswith("data:"):
                if ":" in uri or "?" in uri or "#" in uri:
                    raise ValueError(f"Non-local GLB dependency: {uri}")
                candidate = os.path.normpath(str(PurePosixPath(relative).parent / uri))
                dependencies.add(safe_relative(candidate))
    return dependencies


def closure(root: Path, seeds: set[str]) -> set[str]:
    seen: set[str] = set()
    pending = list(seeds)
    while pending:
        relative = safe_relative(pending.pop())
        if relative in seen:
            continue
        path = source_file(root, relative)
        seen.add(relative)
        for dependency in resource_dependencies(path, relative):
            # Metadata may contain optional runtime paths; heavy assets must exist.
            if dependency.startswith(HEAVY):
                pending.append(dependency)
    return seen


def angers_key(value: str) -> bool:
    return value == "angers" or value.startswith("angers_")


def filtered_metadata(root: Path) -> dict[str, object]:
    read = lambda rel: json.loads((root / rel).read_text(encoding="utf-8"))
    result: dict[str, object] = {}
    for relative in ("data/index.json", "data/catalogue/free_lines.json"):
        data = read(relative)
        data["networks"] = [entry for entry in data.get("networks", []) if entry.get("city") == "Angers"]
        result[relative] = data
    relative = "data/rolling_stock/variants/index.json"
    data = read(relative)
    data["entries"] = [entry for entry in data["entries"] if entry["id"] in VARIANTS]
    if {entry["id"] for entry in data["entries"]} != VARIANTS:
        raise ValueError("The Angers catalogue is missing a declared vehicle")
    result[relative] = data
    families = {entry["family"] for entry in data["entries"]}
    relative = "data/rolling_stock/research.json"
    research = read(relative)
    research["families"] = {key: value for key, value in research["families"].items() if key in families}
    research["liveries"] = {key: value for key, value in research["liveries"].items() if key == "angers"}
    result[relative] = research
    relative = "data/audio/families.json"
    audio = read(relative)
    audio["profiles"] = {key: value for key, value in audio["profiles"].items() if key in families}
    audio["variant_profiles"] = {key: value for key, value in audio["variant_profiles"].items() if key in VARIANTS}
    banks = {profile.get("bank") for profile in (*audio["profiles"].values(), *audio["variant_profiles"].values())}
    audio["banks"] = {key: value for key, value in audio["banks"].items()
                      if key in banks or families.intersection(value.get("compatible_families", []))}
    result[relative] = audio
    relative = "data/sources/gtfs_catalogue.json"
    feeds = read(relative)
    feeds["networks"] = [entry for entry in feeds["networks"] if entry["id"] == "angers"]
    result[relative] = feeds
    relative = "data/rolling_stock/variants/technical_overrides.json"
    result[relative] = {key: value for key, value in read(relative).items() if key in VARIANTS}
    relative = "data/rolling_stock/parts_manifest.json"
    data = read(relative)
    data["variants"] = {key: value for key, value in data["variants"].items() if key in VARIANTS}
    data["kits"] = {key: value for key, value in data["kits"].items() if key in KITS}
    liveries = {value["livery"] for value in data["variants"].values()}
    data["liveries"] = {key: value for key, value in data["liveries"].items() if key in liveries}
    result[relative] = data
    relative = "assets/models/rolling_stock/manifest.json"
    data = read(relative)
    data["variants"] = {key: value for key, value in data["variants"].items() if key in VARIANTS}
    result[relative] = data
    relative = "assets/models/landmark_models.json"
    data = read(relative)
    data["models"] = [entry for entry in data["models"] if entry["city"] == "angers"]
    result[relative] = data
    for relative, field in (("data/landmarks.json", "cities"), ("data/crossings.json", "networks"),
                            ("data/station_shelters.json", "networks")):
        data = read(relative)
        data[field] = {key: value for key, value in data[field].items() if angers_key(key)}
        result[relative] = data
    for relative in ("data/city_identity.json", "data/city_styles.json", "data/facade_styles.json"):
        data = read(relative)
        # Styles contain schema/defaults as well as a per-city section on some versions.
        if "angers" in data:
            data = {key: value for key, value in data.items() if key == "angers" or key in ("schema", "default", "source")}
        elif isinstance(data.get("cities"), dict):
            data["cities"] = {key: value for key, value in data["cities"].items() if angers_key(key)}
        result[relative] = data
    for relative in ("data/rolling_stock/livery_layouts.json", "data/rolling_stock/variants/livery_overrides.json"):
        result[relative] = {key: value for key, value in read(relative).items() if key in VARIANTS}
    relative = "data/rolling_stock/liveries.json"
    result[relative] = {key: value for key, value in read(relative).items() if key == "angers" or key.startswith("_")}
    for relative in ("data/rolling_stock/meshy_citadis/build_report.json", "data/rolling_stock/meshy_citadis/contour_study.json"):
        result[relative] = {key: value for key, value in read(relative).items() if key in ("angers302", "angers305")}
    return result


def stage_windows_tools(root: Path, output: Path) -> None:
    """Reuse audited packaging logic with isolated product identifiers.

    This does not edit the executable or sign it. Windows still verifies the
    unmodified official runtime, native MSI installation, repair and uninstall.
    """
    namespace = str(uuid.uuid5(uuid.UUID(MSI_NAMESPACE), "edition/angers-2027"))
    for path in (root / "tools/windows").iterdir():
        if path.suffix not in (".py", ".ps1", ".json"):
            continue
        text = path.read_text(encoding="utf-8")
        text = text.replace("TramSimFrance", "TramSimAngers2027").replace("tramsimfrance", "tramsimangers2027").replace("Tram Sim France", "TramSim Angers 2027")
        if path.name == "build_installer.py":
            if MSI_NAMESPACE not in text:
                raise ValueError("Windows MSI namespace changed; review edition adapter")
            text = text.replace(MSI_NAMESPACE, namespace)
        atomic_text(output / "tools/windows" / path.name, text)


def windows_support(root: Path, output: Path) -> dict:
    root = root.resolve()
    output = output.resolve()
    if output == root or root.is_relative_to(output):
        raise ValueError("Windows support output must not contain the source project")
    if output.exists():
        raise ValueError("Windows support output already exists; choose a fresh directory")
    output.mkdir(parents=True)
    stage_windows_tools(root, output)
    shutil.copyfile(root / "CREDITS.md", output / "CREDITS.md")
    guide = output / "docs/windows/LISEZMOI.md"
    guide.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(root / "docs/angers-twin/WINDOWS.md", guide)
    atomic_text(output / "README.md", EDITION_README)
    return {"ok": True, "output": str(output), "edition": "angers"}


def configure_project(output: Path, platform: str) -> None:
    path = output / "project.godot"
    text = path.read_text(encoding="utf-8")
    text = re.sub(r'^config/name=".*"$', 'config/name="TramSim Angers 2027"', text, flags=re.M)
    text = re.sub(r'^config/use_custom_user_dir=.*\n|^config/custom_user_dir_name=.*\n', "", text, flags=re.M)
    text = text.replace('[application]\n', '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="TramSimAngers2027"\n', 1)
    if '[tramsim]' not in text:
        text += '\n[tramsim]\nedition="angers"\n'
    elif re.search(r'^edition=', text, re.M):
        text = re.sub(r'^edition=.*$', 'edition="angers"', text, flags=re.M)
    else:
        text = text.replace('[tramsim]', '[tramsim]\nedition="angers"', 1)
    # Build only the GPU compression family consumed by this platform.
    for key, enabled in (("import_etc2_astc", platform == "mobile"), ("import_s3tc_bptc", platform == "pc")):
        text = re.sub(rf'^textures/vram_compression/{key}=.*$',
                      f'textures/vram_compression/{key}={str(enabled).lower()}', text, flags=re.M)
    atomic_text(path, text)


def configure_imports(output: Path, platform: str) -> None:
    """Remove stale imported-format declarations, not the source import settings."""
    suffix, family = ("etc2", "etc2_astc") if platform == "pc" else ("s3tc", "s3tc_bptc")
    for path in output.rglob("*.import"):
        text = path.read_text(encoding="utf-8")
        if 'importer="texture"' not in text:
            continue
        updated = re.sub(rf'^path\.{suffix}=.*\n', '', text, flags=re.M)
        updated = updated.replace(f', "{family}"', '').replace(f'"{family}", ', '')
        updated = re.sub(rf', "res://[^"\n]+\.{suffix}\.ctex"', '', updated)
        if updated != text:
            atomic_text(path, updated)
    path = output / "export_presets.cfg"
    text = path.read_text(encoding="utf-8")
    excludes = "override.cfg, tests/*, tools/*, docs/windows/*, data/geography/*, build/*, .github/*, data/audio/reference/*, server/*"
    text = re.sub(r'^exclude_filter=".*"$', f'exclude_filter="{excludes}"', text, flags=re.M)
    text = text.replace('package/unique_name="fr.tramsim.game"', 'package/unique_name="fr.tramsim.game.angers"')
    text = text.replace("TramSimFrance", "TramSimAngers2027").replace("Tram Sim France", "TramSim Angers 2027")
    text = text.replace('custom_features=""', 'custom_features="angers_offline"')
    atomic_text(path, text)


def stage(root: Path, output: Path, platform: str) -> dict:
    root = root.resolve()
    output = output.resolve()
    if output == root or root.is_relative_to(output):
        raise ValueError("Staging output must not contain the source project")
    if output.exists():
        raise ValueError("Staging output already exists; choose a fresh directory")
    metadata = filtered_metadata(root)
    stock_entries = metadata["data/rolling_stock/variants/index.json"]["entries"]
    families = {entry["family"] for entry in stock_entries}
    audio = metadata["data/audio/families.json"]
    streams = {"banks/real_rail_designed.ogg"}
    for record in (*audio["banks"].values(), *audio["profiles"].values(), *audio["variant_profiles"].values()):
        streams.update(record.get("streams", {}).values())
    seeds: set[str] = set()
    for relative in ("data/rolling_stock/parts_manifest.json", "assets/models/landmark_models.json"):
        for value in RX.findall(json.dumps(metadata[relative]).encode()):
            seeds.add(value.decode())
    # Keep the original two complete fallbacks as well as the modular bodies.
    for entry in metadata["assets/models/rolling_stock/manifest.json"]["variants"].values():
        directory = root / "assets/models/rolling_stock" / entry["dir"]
        for path in directory.rglob("*"):
            if path.is_file() and path.suffix not in (".import", ".md"):
                seeds.add(path.relative_to(root).as_posix())
    # These are the playable Farcy models, separate from the legacy fallback kits.
    farcy_models = root / "assets/models/rolling_stock/farcy_2027"
    for asset in farcy_models.rglob("*"):
        if asset.is_file() and asset.suffix not in (".import", ".md"):
            seeds.add(asset.relative_to(root).as_posix())
    heavy_files = closure(root, seeds)
    selected = set(heavy_files)
    for folder in ("src", "data", "assets/textures"):
        for path in (root / folder).rglob("*"):
            if not path.is_file() or path.suffix in (".import", ".pyc") or "__pycache__" in path.parts:
                continue
            relative = path.relative_to(root).as_posix()
            parts = PurePosixPath(relative).parts
            if relative.startswith(("data/geography/", "data/packs/", "data/audio/reference/")):
                continue
            if relative.startswith(("data/audio/banks/", "data/audio/v2/")) and relative.removeprefix("data/audio/") not in streams:
                continue
            if relative.startswith("data/rolling_stock/plans/") and path.stem not in families:
                continue
            if relative.startswith("data/sources/") and path.name != "gtfs_catalogue.json":
                continue
            if relative.startswith("data/rolling_stock/meshy_sources/"):
                continue
            if relative.startswith("data/rolling_stock/meshy_citadis/") and path.stem.startswith("nantes"):
                continue
            if relative.startswith("data/rolling_stock/thumbs/variants/") and path.stem not in VARIANTS:
                continue
            if relative.startswith("data/rolling_stock/thumbs/") and "variants" not in parts and path.stem not in ("citadis_302", "citadis_x05"):
                continue
            if folder == "data" and len(parts) > 2 and parts[1] in CITY_DIRS and not angers_key(path.stem.split(".")[0]):
                continue
            # Full-resolution orthophotos are sources for offline dressing.
            if relative.startswith("assets/textures/angers_2027/ortho/"):
                continue
            if relative.startswith("assets/textures/vegetation/france_"):
                continue
            if platform == "mobile" and relative.startswith("assets/textures/pbr/") and path.name.endswith("_2k.jpg"):
                continue
            if platform == "mobile" and relative == "data/station_models/angers_foch/angers_maison_bleue_lod0.glb":
                continue
            selected.add(relative)
    selected.update(("project.godot", "export_presets.cfg", "icon.svg", "CREDITS.md", "README.md",
                     "docs/refonte-visuelle/budgets.json"))
    for path in (root / "docs/windows").glob("*"):
        if path.is_file():
            selected.add(path.relative_to(root).as_posix())
    selected.update(metadata)
    output.mkdir(parents=True)
    for relative in sorted(selected):
        copy_source(root, output, relative)
    for relative, value in metadata.items():
        write_json(output / relative, value)
    atomic_text(output / "README.md", EDITION_README)
    configure_project(output, platform)
    configure_imports(output, platform)
    stage_windows_tools(root, output)
    # The embedded manifest also serves as the input inventory for post-export verification.
    files = [{"path": relative, "bytes": (output / relative).stat().st_size, "sha256": sha256(output / relative)}
             for relative in sorted(selected) if not relative.startswith(("docs/", "tools/"))]
    manifest = {"schema": 1, "edition": "angers", "platform": platform, "offline": True,
                "variants": sorted(VARIANTS), "kits": sorted(KITS), "files": files,
                "source_bytes": sum(row["bytes"] for row in files)}
    write_json(output / "data/editions/embedded.json", manifest)
    return manifest


def validate(output: Path) -> dict:
    output = output.resolve()
    manifest = json.loads((output / "data/editions/embedded.json").read_text())
    if manifest.get("edition") != "angers" or not manifest.get("offline"):
        raise ValueError("Not an offline Angers staging tree")
    if set(manifest.get("variants", [])) != VARIANTS or set(manifest.get("kits", [])) != KITS:
        raise ValueError("Unexpected rolling stock")
    for row in manifest["files"]:
        path = source_file(output, row["path"])
        if path.stat().st_size != row["bytes"] or sha256(path) != row["sha256"]:
            raise ValueError(f"Changed staging file: {row['path']}")
    pm = json.loads((output / "data/rolling_stock/parts_manifest.json").read_text())
    service_variants = {"angers__citadis_302", "angers__citadis_x05"}
    if not service_variants <= set(pm["variants"]) <= VARIANTS or set(pm["kits"]) != KITS:
        raise ValueError("Parts manifest contains foreign models")
    for folder in CITY_DIRS:
        for path in (output / "data" / folder).glob("*"):
            if path.is_file() and not angers_key(path.stem.split(".")[0]):
                raise ValueError(f"Foreign city in staged data: {path.name}")
    for folder in (output / "assets/models").iterdir():
        if folder.is_dir() and folder.name not in ("angers", "rolling_stock"):
            raise ValueError(f"Foreign city model: {folder.name}")
    for relative in manifest["files"]:
        path = output / relative["path"]
        if path.suffix == ".glb":
            for dependency in resource_dependencies(path, relative["path"]):
                source_file(output, dependency)
    return {"ok": True, "files": len(manifest["files"]), "source_bytes": manifest["source_bytes"],
            "platform": manifest["platform"], "offline": True}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("stage")
    build.add_argument("--platform", choices=("mobile", "pc"), required=True)
    build.add_argument("--output", type=Path, required=True)
    build.add_argument("--source", type=Path, default=ROOT)
    check = commands.add_parser("validate")
    check.add_argument("--stage", type=Path, required=True)
    support = commands.add_parser("windows-support")
    support.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "stage":
        result = stage(args.source, args.output, args.platform)
    elif args.command == "windows-support":
        result = windows_support(ROOT, args.output)
    else:
        result = validate(args.stage)
    print(json.dumps({key: value for key, value in result.items() if key != "files" or not isinstance(value, list)}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
