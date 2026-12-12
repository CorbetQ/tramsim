"""Rejoin carriageways and pedestrian paths through the precalculated Angers track bed.

Use the BD TOPO lines packed in the TSC and the matching surface classes in
the elevation mesh. A candidate must meet the appropriate mapped surface at
the edge of the rail reservation. The script runs offline, before export.
"""
import json
import math
import struct
import sys
from pathlib import Path

import brotli
import numpy as np
import shapely
from PIL import Image, ImageDraw
from shapely import LineString, box
from shapely.ops import substring

from ign_scene import L_MAJOR, L_PATH, L_RAIL, read_tiles

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/qa"))
from audit_ground import decode

TILE = 400
CELL = 24
PAD = 1
PIXELS_M = 4
SLOT = (CELL + 2 * PAD) * PIXELS_M
COLS = 24
OUTPUT = ROOT / "assets/textures/angers_2027"


def at_grade(edge):
    axis = LineString(edge["pts"])
    # The span abscissae are supplied in the network's metric coordinate frame.
    spans = sorted(edge.get("bridge", []) + edge.get("tunnel", []))
    start = 0.0
    for first, last in spans:
        if first > start + 0.5:
            yield substring(axis, start, first)
        start = max(start, last)
    if start < axis.length - 0.5:
        yield substring(axis, start, axis.length)


def network_corridor():
    net = json.loads((ROOT / "data/free/angers.json").read_text())
    axes = [part for edge in net["edges"] if len(edge["pts"]) > 1 for part in at_grade(edge)]
    def reserve(radius):
        return shapely.union_all([part.buffer(radius, cap_style="flat", quad_segs=2) for part in axes])

    return reserve(2.42), reserve(.85)


def road_lines(raw, key):
    """Skip buildings and land-use geometry to read the original TSC road axes."""
    p = 2
    for _ in range(struct.unpack_from("<H", raw)[0]):
        vertices = raw[p]
        p += 5 + vertices * 4
        p += 1 + raw[p] * 3
    count, = struct.unpack_from("<H", raw, p)
    p += 2
    for _ in range(count):
        _, vertices, triangles = struct.unpack_from("<BHH", raw, p)
        p += 5 + vertices * 4 + triangles * 6
    count, = struct.unpack_from("<H", raw, p)
    p += 2
    offset = np.array(key) * TILE
    for _ in range(count):
        kind, width, n = struct.unpack_from("<BBH", raw, p)
        p += 4
        pts = np.frombuffer(raw, "<i2", n * 2, p).reshape(-1, 2) * 0.1 + offset
        p += n * 4
        if n >= 2 and kind < L_RAIL:
            line = LineString(pts)
            if line.length > 0.25:
                yield kind, width * 0.2, line


def marking_groups(raw, position, origin):
    # TGR stores the existing crosswalk and stop-line layout after its lane lines.
    line_count, = struct.unpack_from("<H", raw, position)
    position += 2
    for _ in range(line_count):
        position += 4 + raw[position + 1] * 4
    rect_count, = struct.unpack_from("<H", raw, position)
    position += 2
    for _ in range(rect_count):
        kind, x, z, angle, width, length = struct.unpack_from("<BhhHBB", raw, position)
        position += 9
        centre = np.array([x, z]) * .1 + origin
        yield kind, centre, angle, width, length


def marking_rectangles(raw, position, origin):
    for kind, centre, angle, width, length in marking_groups(raw, position, origin):
        direction = np.array([math.cos(angle * math.tau / 65535), math.sin(angle * math.tau / 65535)])
        lateral = np.array([-direction[1], direction[0]])
        offsets = np.arange(-width*.05+.25, width*.05-.25+1e-6, 1.) if kind == 0 else [0.]
        for offset in offsets:
            along = direction * (length * .05)
            across = lateral * (.25 if kind == 0 else width * .05)
            c = centre + lateral * offset
            yield shapely.Polygon([c-along-across, c+along-across, c+along+across, c-along+across])


def source_surfaces(path, keys):
    data = path.read_bytes()
    groups = {1: [], 14: [], 18: []}
    markings = []
    for i in range(struct.unpack_from("<I", data, 12)[0]):
        x, z, offset, size, _, _ = struct.unpack_from("<iiIIIf", data, 40 + i * 24)
        if (x, z) not in keys:
            continue
        raw = brotli.decompress(data[offset:offset + size])
        verts, indices = decode(raw, data.startswith(b"TGR2"))
        stride = 8 if data.startswith(b"TGR2") else 6
        start = 12 + len(verts) * stride + len(indices) * 6
        materials = np.frombuffer(raw, np.uint8, len(indices), start) & 31
        origin = np.array([x, z]) * TILE
        points = verts[:, [0, 2]] + origin
        for code, meshes in groups.items():
            meshes.extend(shapely.polygons(points[indices[materials == code]]))
        markings.extend(marking_rectangles(raw, start + len(indices), origin))
    return {code: shapely.union_all(meshes) for code, meshes in groups.items()}, shapely.union_all(markings)


def polygons(geometry):
    for part in shapely.get_parts(geometry):
        if part.geom_type == "Polygon" and not part.is_empty and part.area > 0.0001:
            yield part
        elif part.geom_type in ("MultiPolygon", "GeometryCollection"):
            yield from polygons(part)


def repair(scenes, corridor, track_core, surfaces):
    nearby = corridor.buffer(8.0, quad_segs=2)
    apron_limit = corridor.buffer(.35, quad_segs=2)
    roadway = surfaces[1].union(surfaces[18]).intersection(nearby)
    paths = surfaces[14].intersection(nearby)
    candidates = []
    for key, raw in sorted(scenes.items()):
        for kind, width, line in road_lines(raw, key):
            width = max(1.0, width)
            footprints = line.buffer(width * 0.5, cap_style="flat", join_style="mitre", mitre_limit=2.0)
            if not footprints.intersects(corridor):
                continue
            pedestrian = kind == L_PATH
            # A service stub or bridge above the rails has no matching pavement
            # on either shoulder at grade. Nearby unrelated pavements are excluded.
            support = paths if pedestrian else roadway
            for piece in polygons(footprints.intersection(nearby)):
                if not piece.intersects(corridor):
                    continue
                contact = piece.intersection(support)
                if contact.area < (1.0 if pedestrian else 4.0):
                    continue
                crossing = piece.intersection(track_core)
                if crossing.area < .24:
                    continue
                # A road merely grazing the outside of a reservation should
                # not paint a second longitudinal ribbon on a grass verge.
                apron = piece.intersection(apron_limit).intersection(crossing.buffer(3.4, quad_segs=4))
                code = 14 if pedestrian else (18 if kind == L_MAJOR else 1)
                candidates.append((code, apron))
    result = {}
    claimed = shapely.Polygon()
    for code in (18, 1, 14):
        result[code] = shapely.union_all([area for mat, area in candidates if mat == code]).difference(claimed)
        claimed = claimed.union(result[code])
    return result


def mapped_surfaces():
    survey = json.loads((ROOT / "data/scenes/angers_mapped_crossings.json").read_text())
    city = json.loads((ROOT / "data/scenes/angers.json").read_text())
    if survey["origin_lat_lon"] != city["origin"]:
        raise ValueError("Mapped surfaces must use the Angers city frame")
    depot_apron = shapely.Polygon(survey["depot_apron_xz_m"])
    if depot_apron.is_empty or not depot_apron.is_valid:
        raise ValueError("Invalid Raymond-Perron depot apron")
    areas, paint = [], []
    for crossing in survey["crossings"]:
        area = shapely.Polygon(crossing["walkway_xz_m"])
        if area.is_empty or not area.is_valid:
            raise ValueError(f"Invalid walkway for {crossing['name']}")
        areas.append(area)
        for rectangle in crossing.get("zebra_xz_m", []):
            left, right, end_right, end_left = np.asarray(rectangle)
            length = (np.linalg.norm(end_left - left) + np.linalg.norm(end_right - right)) * .5
            # Start and end between bars, with roughly half a metre of paint
            # followed by half a metre of visible asphalt.
            count = max(1, round(length))
            for index in range(count):
                first = (index + .25) / count
                last = (index + .75) / count
                paint.append(shapely.Polygon([
                    left + (end_left - left) * first, right + (end_right - right) * first,
                    right + (end_right - right) * last, left + (end_left - left) * last,
                ]))
    return shapely.union_all(areas), shapely.union_all(paint), depot_apron


def parking_footprints(corridor, source):
    """Keep above-ground surface lots close enough to be seen from the tram."""
    from terrain import Frame
    net = json.loads((ROOT / "data/free/angers.json").read_text())
    frame = Frame(*net["origin"])
    context = corridor.buffer(95.0, quad_segs=4)
    selected = []
    for feature in source["features"]:
        geometry = shapely.geometry.shape(feature["geometry"])
        metres = shapely.transform(geometry, lambda xy: np.column_stack(frame.fwd(xy[:,1], xy[:,0])))
        if metres.area < 480 or not metres.intersects(context):
            continue
        selected.append((feature["id"], metres))
    return selected


def export_parking(corridor, source):
    plans = []
    for source_id, area in parking_footprints(corridor, json.loads(source.read_text())):
        for poly in polygons(area.simplify(.35, preserve_topology=True)):
            rings = [np.array(r.coords).round(2).tolist() for r in [poly.exterior, *poly.interiors]]
            plans.append({"source_id": source_id, "rings": rings})
    result = {"source": "Géoplateforme IGN WFS PARKING.SUP.500:parkings_sup500m2", "lots": plans}
    file = ROOT / "data/scenes/angers_parkings.json"
    file.write_text(json.dumps(result, ensure_ascii=False, separators=(",",":")) + "\n")


def parking_surfaces(corridor, patches):
    data = json.loads((ROOT / "data/scenes/angers_parkings.json").read_text())
    lots = [shapely.Polygon(lot["rings"][0], lot["rings"][1:]) for lot in data["lots"]]
    use = shapely.union_all(lots).difference(corridor.buffer(1.0))
    return use.difference(shapely.union_all(list(patches.values())))


def pack(surfaces, markings):
    # Keep quarter-metre texels at the rail. Parking-only cells can use
    # half-metre texels, packed into the same texture after the fine cells.
    track_cells, parking_cells = set(), set()
    for surface, cells in [(v, parking_cells if k == 20 else track_cells) for k, v in surfaces.items()] + [(markings, track_cells)]:
        for poly in polygons(surface):
            x0, z0, x1, z1 = (math.floor(v / CELL) for v in poly.bounds)
            for x in range(x0, x1 + 1):
                for z in range(z0, z1 + 1):
                    bounds = box(x * CELL, z * CELL, (x + 1) * CELL, (z + 1) * CELL)
                    if bounds.intersects(poly):
                        cells.add((x, z))
    parking_cells -= track_cells
    xs, zs = np.array(list(track_cells | parking_cells)).T
    first_x, first_z = int(min(xs)), int(min(zs))
    lookup = Image.new("RGB", (int(max(xs)) - first_x + 1, int(max(zs)) - first_z + 1))
    track_rows = math.ceil(len(track_cells) / COLS)
    parking_rows = math.ceil(len(parking_cells) / (COLS * 2))
    atlas = Image.new("RGBA", (COLS * SLOT, track_rows * SLOT + parking_rows * SLOT // 2))

    def tile_image(x, z, pixels_m):
        origin = np.array([x * CELL - PAD, z * CELL - PAD])
        area = box(*origin, *(origin + CELL + 2 * PAD))
        tile_px = int((CELL + 2 * PAD) * pixels_m)
        supersample = 4
        draw_px = tile_px * supersample
        tile = Image.new("RGB", (draw_px, draw_px))
        draw = ImageDraw.Draw(tile)

        def ring(line):
            return [tuple(uv) for uv in (np.array(line.coords) - origin) * pixels_m * supersample]

        for code, surface in surfaces.items():
            for poly in polygons(surface.intersection(area)):
                color = (0, 0, 255) if code == 14 else (255, {18: 255, 20: 64}.get(code, 0), 0)
                draw.polygon(ring(poly.exterior), fill=color)
                for hole in poly.interiors:
                    draw.polygon(ring(hole), fill=(0, 0, 0))
        paint = Image.new("L", (draw_px, draw_px))
        ink = ImageDraw.Draw(paint)
        for poly in polygons(markings.intersection(area)):
            ink.polygon(ring(poly.exterior), fill=255)
            for hole in poly.interiors:
                ink.polygon(ring(hole), fill=0)
        # Downsample the numeric coverage channels separately. Resizing an
        # RGBA image with premultiplied alpha would erase unpainted roads.
        tile = tile.resize((tile_px, tile_px), Image.Resampling.BOX)
        tile.putalpha(paint.resize((tile_px, tile_px), Image.Resampling.BOX))
        return tile

    for index, (x, z) in enumerate(sorted(track_cells)):
        col, row = index % COLS, index // COLS
        atlas.paste(tile_image(x, z, PIXELS_M), (col * SLOT, row * SLOT))
        lookup.putpixel((x - first_x, z - first_z), (2 * col, 2 * row, 128))
    for index, (x, z) in enumerate(sorted(parking_cells)):
        col, row = index % (COLS * 2), 2 * track_rows + index // (COLS * 2)
        atlas.paste(tile_image(x, z, PIXELS_M / 2), (col * SLOT // 2, row * SLOT // 2))
        lookup.putpixel((x - first_x, z - first_z), (col, row, 255))
    atlas.save(OUTPUT / "raccords_voirie.png", optimize=True)
    lookup.save(OUTPUT / "raccords_index.png")
    (OUTPUT / "raccords_voirie.json").write_text(json.dumps({
        "first_cell": [first_x, first_z], "cell_m": CELL, "border_m": PAD,
        "slot_px": SLOT, "pixels_per_m": PIXELS_M,
    }, indent=2) + "\n")
    print(f"{len(track_cells)} close track cells and {len(parking_cells)} parking cells; {atlas.width} × {atlas.height}")
    for code, surface in surfaces.items():
        print(f"{code}: {len(list(polygons(surface)))} footprints, {surface.area:.0f} m²")


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--parking-wfs", type=Path, help="update the stored parking footprints from a WFS GeoJSON extract")
    args = parser.parse_args()
    corridor, track_core = network_corridor()
    if args.parking_wfs:
        export_parking(corridor, args.parking_wfs)
    cells, _ = read_tiles((ROOT / "data/scenes/angers.bin").read_bytes())
    selection = {key: raw for key, raw in cells.items()
                 if corridor.intersects(box(key[0] * TILE, key[1] * TILE,
                                            (key[0] + 1) * TILE, (key[1] + 1) * TILE).buffer(15))}
    surfaces, markings = source_surfaces(ROOT / "data/scenes/angers_ground.bin", selection)
    patches = repair(selection, corridor, track_core, surfaces)
    footways, surveyed_paint, depot_apron = mapped_surfaces()
    patches[18] = patches[18].difference(footways)
    patches[1] = patches[1].difference(footways)
    patches[14] = patches[14].union(footways)
    patches[20] = parking_surfaces(corridor, patches).union(
        depot_apron.difference(shapely.union_all(list(patches.values())))
    )
    paint = markings.intersection(patches[1].union(patches[18]))
    pack(patches, paint.union(surveyed_paint))


if __name__ == "__main__":
    main()
