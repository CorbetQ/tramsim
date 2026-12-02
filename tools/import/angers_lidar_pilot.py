#!/usr/bin/env python3
"""Bounded IGN MNT LiDAR HD pilot. Downloads are explicit; no runtime network.

python tools/import/angers_lidar_pilot.py fetch --output data/geography/angers_lidar_pilot
python tools/import/angers_lidar_pilot.py report --output docs/angers-twin/lidar-pilot.json

The comparison is against the stored TGR TIN, before the runtime rail clamps.
It measures disagreement between derived products, never absolute accuracy.
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import io
import json
import math
from pathlib import Path
import struct
import urllib.parse
import urllib.request

import numpy as np
from PIL import Image

from geoframe import LegacyFrame, geographic_to_lambert93, lambert93_to_geographic

ROOT = Path(__file__).resolve().parents[2]
LAYER = "IGNF_LIDAR-HD_MNT_ELEVATION.ELEVATIONGRIDCOVERAGE.LAMB93"
MAX_RESPONSE_BYTES = 2 * 1024 * 1024
MAX_TILE_RAW = 16 * 1024 * 1024
SITES = {"ralliement": "Ralliement", "foch": "Foch-Maison Bleue"}
ORIGINALS = "data/geography/angers_lidar_pilot"


class IGNRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        target = urllib.parse.urlsplit(newurl)
        if target.scheme != "https" or target.hostname != "data.geopf.fr":
            raise ValueError("Unapproved download redirect")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def atomic_json(path, value):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + ".part")
    temporary.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")
    temporary.replace(path)


def validate_report_output(path, originals, root=ROOT):
    output = Path(path).resolve()
    if output.is_relative_to(Path(originals).resolve()):
        raise ValueError("Report cannot overwrite source rasters or their retrieval catalogue")
    approved = output == (root / "data/geography/angers_lidar_pilot.json").resolve()
    approved |= any(output.is_relative_to((root / directory).resolve()) for directory in ("build", "docs/angers-twin"))
    if not approved: raise ValueError("Report output must be a build/Angers documentation path, not runtime/source data")
    return output


def point_on(edge, offset):
    pts = np.asarray(edge["pts"], dtype=np.float64)
    arc = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))))
    at = np.clip(offset / float(edge["length"]), 0, 1) * arc[-1]
    index = min(max(int(np.searchsorted(arc, at)) - 1, 0), len(pts) - 2)
    fraction = (at - arc[index]) / max(arc[index + 1] - arc[index], 1e-12)
    return pts[index] * (1 - fraction) + pts[index + 1] * fraction


def site_request(network, key):
    station = next(s for s in network["stations"] if s["name"] == SITES[key])
    edge = next(e for e in network["edges"] if e["id"] == station["edge"])
    frame = LegacyFrame.from_network(network)
    x, z = point_on(edge, float(station["offset"]))
    east, north, _ = frame.legacy_to_projected(float(x), float(z), 0)
    east = round(east * 2) / 2; north = round(north * 2) / 2
    bbox = [east - 100, north - 100, east + 100, north + 100]
    query = {"SERVICE": "WMS", "VERSION": "1.3.0", "EXCEPTIONS": "text/xml", "REQUEST": "GetMap",
             "LAYERS": LAYER, "FORMAT": "image/geotiff", "STYLES": "", "CRS": "EPSG:2154",
             "BBOX": ",".join(map(str, bbox)), "WIDTH": "400", "HEIGHT": "400",
             "FILENAME": f"angers_{key}_mnt_2025_50cm.tif"}
    return {"station": SITES[key], "bbox_lambert93_m": bbox, "pixel_size_m": .5,
            "shape": [400, 400], "url": "https://data.geopf.fr/wms-r?" + urllib.parse.urlencode(query)}


def read_raster(path, expected=None):
    """Validate the float GeoTIFF and pixel-to-world transform, not just its name."""
    with Image.open(path) as image:
        if image.mode != "F": raise ValueError("MNT must be float32, not an RGB elevation picture")
        tags = dict(image.tag_v2)
        scale = tags.get(33550, ())
        tie = tags.get(33922, ())
        if len(scale) != 3 or len(tie) != 6 or scale[0] <= 0 or scale[1] <= 0:
            raise ValueError("Missing/invalid GeoTIFF georeferencing")
        if tie[:3] != (0.0, 0.0, 0.0): raise ValueError("Unexpected raster origin")
        if "EPSG:2154" not in str(tags.get(34737, "")): raise ValueError("Not identified as Lambert-93")
        array = np.asarray(image, dtype=np.float32)
        bbox = [tie[3], tie[4] - image.height * scale[1], tie[3] + image.width * scale[0], tie[4]]
        if expected is not None:
            if list(array.shape) != expected["shape"] or not np.allclose(bbox, expected["bbox_lambert93_m"], rtol=0, atol=1e-7):
                raise ValueError("Returned raster differs from requested grid")
            if scale[:2] != (.5, .5): raise ValueError("Unexpected MNT resolution")
        nodata = float(str(tags.get(42113, "-9999")).strip())
        valid = np.isfinite(array) & (array != nodata) & (array > -20) & (array < 5000)
        if not valid.any(): raise ValueError("Raster has no usable MNT values")
        return array.copy(), valid, bbox


def fetch_one(request, destination):
    url = urllib.parse.urlsplit(request["url"])
    if url.scheme != "https" or url.hostname != "data.geopf.fr": raise ValueError("Unapproved download host")
    destination = Path(destination)
    if destination.exists():
        read_raster(destination, request)
        return {"cache_hit": True, "bytes": destination.stat().st_size, "sha256": sha256(destination)}
    req = urllib.request.Request(request["url"], headers={"User-Agent": "TramSim-Angers-pilot/1.0"})
    opener = urllib.request.build_opener(IGNRedirect())
    with opener.open(req, timeout=60) as response:
        if urllib.parse.urlsplit(response.url).hostname != "data.geopf.fr": raise ValueError("Unapproved redirect")
        if response.headers.get("Content-Type", "").split(";")[0] not in ("image/geotiff", "image/tiff"):
            raise ValueError("IGN returned a non-GeoTIFF response")
        if int(response.headers.get("Content-Length", 0)) > MAX_RESPONSE_BYTES: raise ValueError("Response exceeds pilot budget")
        payload = response.read(MAX_RESPONSE_BYTES + 1)
    if len(payload) > MAX_RESPONSE_BYTES: raise ValueError("Response exceeds pilot budget")
    read_raster(io.BytesIO(payload), request)
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(".part")
    temporary.write_bytes(payload)
    temporary.replace(destination)
    return {"cache_hit": False, "bytes": len(payload), "sha256": sha256(destination),
            "retrieved_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat()}


class TerrainTin:
    """Read only needed compressed tiles; never imports or regenerates terrain.py."""
    def __init__(self, path):
        self.path = Path(path); self.tiles = {}; self.bytes_read = 0
        with self.path.open("rb") as stream:
            header = stream.read(40)
            if len(header) != 40 or header[:4] not in (b"TGR1", b"TGR2"): raise ValueError("Unsupported TGR")
            self.wide = header[:4] == b"TGR2"
            self.tile_m = struct.unpack_from("<f", header, 8)[0]
            count = struct.unpack_from("<I", header, 12)[0]
            if not 0 < count <= 100000 or self.tile_m <= 0: raise ValueError("Invalid TGR table")
            index = stream.read(count * 24)
            if len(index) != count * 24: raise ValueError("Truncated TGR index")
            self.index = {}
            for i in range(count):
                x, z, offset, stored, raw, _ = struct.unpack_from("<iiIIIf", index, i * 24)
                if offset < 40 + count * 24 or offset + stored > self.path.stat().st_size or raw > MAX_TILE_RAW:
                    raise ValueError("Invalid TGR block range")
                self.index[x, z] = offset, stored, raw
            self.bytes_read = 40 + len(index)

    def tile(self, key):
        if key in self.tiles: return self.tiles[key]
        if key not in self.index: return None
        import brotli
        offset, stored, size = self.index[key]
        with self.path.open("rb") as stream:
            stream.seek(offset); payload = stream.read(stored)
        self.bytes_read += len(payload)
        data = brotli.decompress(payload)
        if len(data) != size: raise ValueError("TGR raw size mismatch")
        base, vertices, triangles = struct.unpack_from("<fII", data)
        if 12 + vertices * (8 if self.wide else 6) + triangles * 7 > len(data): raise ValueError("Truncated TGR mesh")
        position = 12
        x = np.cumsum(np.frombuffer(data, "<i2", vertices, position)).astype(float) / 64; position += vertices * 2
        z = np.cumsum(np.frombuffer(data, "<i2", vertices, position)).astype(float) / 64; position += vertices * 2
        y = base + np.cumsum(np.frombuffer(data, "<i4" if self.wide else "<i2", vertices, position)).astype(float) / 100
        position += vertices * (4 if self.wide else 2)
        a = np.cumsum(np.frombuffer(data, "<i2", triangles, position)); position += triangles * 2
        b = a + np.frombuffer(data, "<i2", triangles, position); position += triangles * 2
        c = b + np.frombuffer(data, "<i2", triangles, position); position += triangles * 2
        indices = np.stack((a, b, c), axis=1)
        if indices.min() < 0 or indices.max() >= vertices: raise ValueError("Invalid TGR triangle index")
        xyz = np.stack((x, z, y), axis=1)[indices]
        material = np.frombuffer(data, "u1", triangles, position) & 31
        self.tiles[key] = xyz, material, xyz[:, :, :2].min(axis=1), xyz[:, :, :2].max(axis=1)
        return self.tiles[key]

    def sample(self, x, z):
        key = math.floor(x / self.tile_m), math.floor(z / self.tile_m)
        tile = self.tile(key)
        if tile is None: return None
        points, materials, low, high = tile
        px, pz = x - key[0] * self.tile_m, z - key[1] * self.tile_m
        hit = (low[:, 0] <= px + 1e-7) & (high[:, 0] >= px - 1e-7)
        hit &= (low[:, 1] <= pz + 1e-7) & (high[:, 1] >= pz - 1e-7)
        for index in np.flatnonzero(hit):
            a, b, c = points[index]
            first = b - a; second = c - a
            den = first[0] * second[1] - second[0] * first[1]
            if abs(den) < 1e-9: continue
            u = ((px - a[0]) * second[1] - second[0] * (pz - a[1])) / den
            v = (first[0] * (pz - a[1]) - (px - a[0]) * first[1]) / den
            if min(u, v, 1 - u - v) >= -1e-5:
                return float(a[2] + first[2] * u + second[2] * v), int(materials[index])
        return None


def rail_segments(network):
    segments = []
    for edge in network["edges"]:
        points = np.asarray(edge.get("pts", []), dtype=float)
        if len(points) > 1: segments.extend(np.stack((points[:-1], points[1:]), axis=1))
    array = np.asarray(segments)
    return array, array.min(axis=1), array.max(axis=1)


def distance_to_rails(point, index):
    p = np.asarray(point, dtype=float)
    segments, low, high = index
    selected = np.all(high >= p - 20, axis=1) & np.all(low <= p + 20, axis=1)
    xy = segments[selected]
    if not len(xy): return math.inf
    delta = xy[:, 1] - xy[:, 0]
    t = np.clip(np.sum((p - xy[:, 0]) * delta, axis=1) / np.maximum(np.sum(delta * delta, axis=1), 1e-12), 0, 1)
    return float(np.linalg.norm(p - (xy[:, 0] + t[:, None] * delta), axis=1).min())


def statistics(values):
    values = np.asarray(values, dtype=float)
    if not len(values): return {"samples": 0}
    return {"samples": len(values), "median_signed_m": float(np.median(values)),
            "p95_abs_m": float(np.percentile(abs(values), 95)), "max_abs_m": float(abs(values).max()),
            "rmse_disagreement_m": float(np.sqrt(np.mean(values * values)))}


def compare(original_dir, root=ROOT):
    network = json.loads((root / "data/free/angers.json").read_text())
    frame = LegacyFrame.from_network(network)
    tin = TerrainTin(root / "data/scenes/angers_ground.bin")
    rails = rail_segments(network)
    sites = {}
    catalogue = json.loads((Path(original_dir) / "sources.json").read_text())
    for key in SITES:
        request = site_request(network, key)
        path = Path(original_dir) / f"{key}_mnt_2025_50cm.tif"
        grid, valid, bbox = read_raster(path, request)
        all_deltas = []; outside_corridor = []; rejected = 0
        # 5 m sample spacing over a 200x200 m patch, no new precision claim.
        for row in range(5, 400, 10):
            for col in range(5, 400, 10):
                if not valid[row, col]: continue
                east = bbox[0] + (col + .5) * .5; north = bbox[3] - (row + .5) * .5
                x, z, _ = frame.projected_to_legacy(east, north, 0)
                old = tin.sample(x, z)
                if old is None: rejected += 1; continue
                height, material = old
                delta = float(grid[row, col]) - (height + frame.alt0)
                all_deltas.append(delta)
                if distance_to_rails((x, z), rails) > 16 and material not in (7, 8, 9, 10, 15, 16):
                    outside_corridor.append(delta)
        source = catalogue["sources"][key]
        if source["sha256"] != sha256(path): raise ValueError("Original MNT differs from retrieval catalogue")
        sites[key] = {**request, "file": path.relative_to(root).as_posix(), "sha256": sha256(path),
                      "retrieved_at_utc": source.get("retrieved_at_utc"),
                      "bytes": path.stat().st_size, "valid_pixels": int(valid.sum()), "nodata_pixels": int((~valid).sum()),
                      "height_min_max_IGN69_m": [float(grid[valid].min()), float(grid[valid].max())],
                      "all_overlap": statistics(all_deltas), "off_rail_and_water_materials": statistics(outside_corridor),
                      "missing_stored_TIN_samples": rejected}
    return {"schema": 1, "kind": "real_IGN_MNT_LiDAR_HD_pilot", "runtime_applied": False,
            "horizontal_crs": "EPSG:2154", "vertical_crs": "EPSG:5720 IGN69 from IGN metadata",
            "pixel_size_m": .5, "source_acquisition_date_from_catalogue": "2025-01-14", "source_edition_date_from_catalogue": "2025-06-13",
            "wms_snapshot_is_version_pinned": False,
            "source_license": "Licence Ouverte 2.0", "source_license_url": "https://www.etalab.gouv.fr/licence-ouverte-open-licence/",
            "source_catalogue": "docs/angers-twin/lidar-metadata-sample.json",
            "stored_TIN_sha256": sha256(root / "data/scenes/angers_ground.bin"),
            "terrain_bytes_read": tin.bytes_read, "terrain_tiles_decoded": len(tin.tiles),
            "comparison": "Source MNT absolute normal heights minus raw stored TGR TIN+alt0, before runtime rail clamps; disagreement is not independent absolute error.",
            "limitations": ["MNT is a derived ground model; building footprints can contain interpolation rather than observations.",
                            "Off-rail subset excludes 16m around all rail axes and water/tram/ballast materials, but is not a full survey-quality bridge/building mask.",
                            "No rail, quay, road deck or runtime terrain was changed. Do not apply a direct height replacement without structure-aware stitching and clearance tests.",
                            "Acquisition/edition dates come from the local IGN tile catalogue. The live WMS is not edition-pinned; source bytes and retrieval times freeze this response only.",
                            "50cm pixel size does not establish 50cm accuracy; see source LiDAR specification."],
            "sites": sites}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    fetch = sub.add_parser("fetch"); fetch.add_argument("--output", type=Path, default=ROOT / ORIGINALS)
    report = sub.add_parser("report"); report.add_argument("--originals", type=Path, default=ROOT / ORIGINALS)
    report.add_argument("--output", type=Path, default=ROOT / "docs/angers-twin/lidar-pilot.json")
    args = parser.parse_args()
    if args.command == "fetch":
        network = json.loads((ROOT / "data/free/angers.json").read_text())
        catalogue_path = args.output / "sources.json"
        catalogue = json.loads(catalogue_path.read_text()) if catalogue_path.exists() else {"schema": 1, "author": "IGN", "license": "Licence Ouverte 2.0", "sources": {}}
        for key in SITES:
            request = site_request(network, key)
            previous = catalogue["sources"].get(key, {})
            target = args.output / f"{key}_mnt_2025_50cm.tif"
            if target.exists() and (previous.get("sha256") != sha256(target) or previous.get("url") != request["url"]):
                raise ValueError("Uncatalogued or changed cache; preserve it and choose a new output directory")
            result = fetch_one(request, target)
            if result["cache_hit"] and previous.get("sha256") == result["sha256"]:
                result["retrieved_at_utc"] = previous.get("retrieved_at_utc")
            catalogue["sources"][key] = {**request, **result}
            print(key, result)
        atomic_json(catalogue_path, catalogue)
    else:
        result = compare(args.originals)
        target = validate_report_output(args.output, args.originals)
        atomic_json(target, result)
        print(json.dumps({key: value["off_rail_and_water_materials"] for key, value in result["sites"].items()}, indent=2))


if __name__ == "__main__": main()
