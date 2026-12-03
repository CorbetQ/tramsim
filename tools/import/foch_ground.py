#!/usr/bin/env python3
"""Bake observed Foch finishes into the existing triangles. Run offline from any directory."""
import argparse
import json
import math
import struct
import sys
from pathlib import Path

import brotli
import numpy as np
import shapely
from shapely import LineString, Point, Polygon
from shapely.ops import substring

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/qa"))
from audit_ground import decode

SCENES = ROOT / "data/scenes"
SOURCE = SCENES / "angers_foch_surfaces.json"
TARGET = SCENES / "angers_foch_finishes.bin"
ORIGIN_LAT, ORIGIN_LON = json.loads((SCENES / "angers.json").read_text())["origin"]


def local(lon, lat):
    return [math.radians(lon - ORIGIN_LON) * 6371008.8 * math.cos(math.radians(ORIGIN_LAT)),
            -math.radians(lat - ORIGIN_LAT) * 6371008.8]


def geometry():
    finishes = []
    models = json.loads((ROOT / "data/station_models/angers.json").read_text())["stations"]
    stops = [item for item in models if item["name"] in ("Foch-Maison Bleue", "Foch-Haras")]
    vicinity = shapely.union_all([Point(local(s["lon"], s["lat"])).buffer(64) for s in stops])
    for segment in json.loads(SOURCE.read_text())["axis_segments"]:
        axis = LineString([local(*c) for c in segment["lonlat"]])
        cycle = segment["velo_type"] == "BANDE CYCLABLE"
        # ALM's offset from the BD TOPO kerb varies between carriageways.
        # Positive right offset in the city plane (south is +Z) = GEOS left.
        outer = 1.95 if axis.coords[-1][0] < axis.coords[0][0] and cycle else 0.65
        width = 1.5 if cycle else 2.85
        # The west-side bus lane intersects both station buffers in disjoint pieces.
        for line in shapely.get_parts(axis.intersection(vicinity)):
            if line.geom_type != "LineString" or line.is_empty:
                continue
            edge = line.offset_curve(outer - width / 2)
            finishes.append((1 if cycle else 2, edge.buffer(width / 2, cap_style="flat")))
            if line.length > 10:
                border = line.offset_curve(outer - width + .07)
                for distance in np.arange(2., border.length - 1., 5.):
                    dash = substring(border, distance, distance + 1.6).buffer(.055, cap_style="flat")
                    finishes.append((3, dash))
    # The existing IGN-traced sidewalk at Maison Bleue has zero remaining station overlay
    # triangles. Restore the finish only on underlying ground/sidewalk (never the median).
    station = next(s for s in stops if s["name"] == "Foch-Maison Bleue")
    for surface in station["surfaces"]:
        if surface["type"] == "paving":
            finishes.append((4, Polygon([local(lon, lat) for lat, lon in surface["footprint"]])))
    return {kind: shapely.union_all([p for k,p in finishes if k == kind]) for kind in (1, 2, 3, 4)}


def triangulate(poly):
    if poly.geom_type not in ("Polygon", "MultiPolygon"):
        return []
    return list(shapely.get_parts(shapely.constrained_delaunay_triangles(poly)))


def build():
    masks = geometry()
    extent = shapely.union_all(list(masks.values())).envelope
    ground = (SCENES / "angers_ground.bin").read_bytes()
    chunks = []
    areas = np.zeros(5)
    for row in range(struct.unpack_from('<I', ground, 12)[0]):
        x, z, offset, stored, _, _ = struct.unpack_from('<iiIIIf', ground, 40 + 24 * row)
        if not shapely.box(x*400, z*400, (x+1)*400, (z+1)*400).intersects(extent):
            continue
        raw = brotli.decompress(ground[offset:offset+stored])
        wide = ground[:4] == b'TGR2'
        vertices, tris = decode(raw, wide)
        material = np.frombuffer(raw, np.uint8, len(tris), 12 + len(vertices)*(8 if wide else 6) + len(tris)*6) & 31
        points = vertices[:, [0,2]] + [x*400, z*400]
        faces = shapely.polygons(points[tris])
        records = []
        for i in np.flatnonzero(shapely.intersects(faces, extent)):
            surface = material[i]
            layers = [3, 1, 2] if surface in (1, 18) else [4] if surface in (0, 2) else []
            rest = faces[i]
            fragments = []
            for kind in layers:
                if not masks[kind].intersects(rest):
                    continue
                fill = rest.intersection(masks[kind])
                if fill.area < 1e-6:
                    continue
                fragments += [(kind, t) for t in triangulate(fill)]
                rest = rest.difference(masks[kind])
            if not fragments:
                continue
            fragments += [(0, t) for t in triangulate(rest)]
            assert abs(sum(t.area for _,t in fragments) - faces[i].area) < 1e-5
            v = points[tris[i]]
            basis = np.linalg.inv(np.stack((v[1]-v[0], v[2]-v[0])))
            record = bytearray(struct.pack('<5HBH', i, *tris[i], len(fragments), int(surface), 0))
            for kind, t in fragments:
                bary = (np.array(t.exterior.coords[:3]) - v[0]) @ basis
                record.extend(struct.pack('<B6f', kind, *bary.ravel()))
                areas[kind] += t.area
            records.append(record)
        if records:
            chunks.append((x, z, len(records), b''.join(records)))
    assert np.all(areas[1:] > 1.), areas
    data = bytearray(b'FSF1' + struct.pack('<H', len(chunks)))
    offset = 6 + 12 * len(chunks)
    for x,z,n,chunk in chunks:
        data.extend(struct.pack('<hhHHI', x,z,n,0,offset))
        offset += len(chunk)
    for *_,chunk in chunks:
        data.extend(chunk)
    print(f'{len(chunks)} tiles, {sum(c[2] for c in chunks)} source faces, {len(data)} bytes; m² by finish {areas[1:].round(1)}')
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = build()
    if args.check:
        if TARGET.read_bytes() != output:
            raise SystemExit("Foch terrain patch out of date")
    else:
        TARGET.write_bytes(output)
