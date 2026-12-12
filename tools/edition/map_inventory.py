"""Publish the offline map inventory, checking all network edges and urban tiles."""
from hashlib import sha256
from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[2]
MAP = ROOT / "data/angers_map_3d"


def read(relative):
    return json.loads((ROOT / relative).read_bytes())


def describe(paths):
    rows = []
    for path in sorted(paths):
        body = path.read_bytes()
        rows.append({"path": path.relative_to(ROOT).as_posix(), "bytes": len(body),
                     "sha256": sha256(body).hexdigest()})
    return rows


def inventory():
    urban = read("data/scenes/angers.json")
    terrain = read("data/scenes/angers_terrain.json")
    city = list((MAP / "city").glob("*.scn"))
    if len(city) != urban["tiles"]:
        raise ValueError(f"Expected {urban['tiles']} urban tiles, found {len(city)}")
    rail = {}
    networks = ["data/free/angers.json", *[f"data/networks/angers_{line}.json" for line in "abc"]]
    for filename in networks:
        network = read(filename)
        folder = MAP / "rail" / network["id"]
        expected = {re.sub(r'[:/\\?*"<>|]', '_', e["id"]) for e in network["edges"]}
        actual = {p.stem for p in folder.glob("*.scn")}
        if expected != actual:
            raise ValueError(f"{folder}: missing {expected-actual}, extra {actual-expected}")
        rail[network["id"]] = len(actual)
    source_files = networks + ["data/scenes/angers" + ext for ext in
                              [".json", ".bin", "_terrain.json", "_ground.bin", "_mapped_crossings.json"]]
    files = describe(p for p in MAP.rglob("*") if p.suffix in {".res", ".scn"})
    if not (MAP / "horizon.scn").is_file():
        raise ValueError("Missing baked terrain horizon")
    return {"schema": 1, "origin_lat_lon": urban["origin"], "meters_per_unit": 1,
            "tile_size_m": urban["tile_m"], "city_tiles": len(city),
            "tile_footprint_km2": len(city) * urban["tile_m"] ** 2 / 1e6,
            "rail_sectors": rail, "urban_source": urban["source"],
            "terrain_source": terrain["source"], "lidar_mnt_coverage": terrain["lidar_mnt_coverage"],
            "sources": describe(ROOT / name for name in source_files), "files": files}


if __name__ == "__main__":
    (MAP / "index.json").write_text(json.dumps(inventory(), ensure_ascii=False, indent=2) + "\n")
