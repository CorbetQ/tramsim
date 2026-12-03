#!/usr/bin/env python3
"""Offline Angers source lock, frame adapter checks and corridor inventory.

No acquisition, mesh rebuild or runtime migration is performed. --freeze-inputs
explicitly refreshes the source lock after a reviewed source change. --check
fails on changed/missing locked inputs or broken graph structure; documented
source uncertainties remain visible gaps, not fabricated survey errors.
"""
import argparse
from collections import Counter, defaultdict
import gzip
import hashlib
import json
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/import"))
from geoframe import LegacyFrame, finite_number, geographic_to_lambert93

MANIFEST_PATH = "data/geography/angers_twin.json"
INPUT_PATHS = [
    "data/free/angers.json", "data/networks/angers_a.json", "data/networks/angers_b.json", "data/networks/angers_c.json",
    "data/geography/osm/angers.json.gz", "data/geography/osm/angers_shelters.json.gz",
    "data/geography/ign_rail/angers.json.gz", "data/geography/depot_buildings/angers.json.gz",
    "data/geography/reference/angers.json.gz", "data/scenes/angers.json", "data/scenes/angers.bin",
    "data/scenes/angers_terrain.json", "data/scenes/angers_ground.bin", "data/scenes/angers_land.bin",
    "data/scenes/angers_bridges.json", "data/scenes/angers_road_levels.json", "data/scenes/angers_track.json",
    "data/station_models/angers.json", "data/station_models/angers_landmarks.source.json",
    "tools/import/angers_station_references.json", "docs/angers-twin/lidar-metadata-sample.json",
]


def load_json(path):
    raw = Path(path).read_bytes()
    return json.loads(gzip.decompress(raw) if str(path).endswith(".gz") else raw)


def fingerprint(path):
    data = Path(path).read_bytes()
    return {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def lock_inputs(root):
    return [{"path": p, **fingerprint(root / p)} for p in INPUT_PATHS]


def validate_lock(root, manifest):
    rows = []
    locked = manifest.get("frozen_inputs", [])
    paths = [item.get("path") for item in locked]
    if len(set(paths)) != len(paths) or set(paths) != set(INPUT_PATHS):
        raise ValueError("frozen_inputs must contain each declared Angers input exactly once")
    for item in locked:
        path = root / item["path"]
        if not path.is_file():
            rows.append({"path": item["path"], "status": "missing"})
            continue
        current = fingerprint(path)
        rows.append({"path": item["path"], **current,
                     "status": "locked" if all(current[k] == item.get(k) for k in current) else "changed"})
    return rows


def distance_to_segment(point, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    length2 = dx * dx + dz * dz
    u = max(0.0, min(1.0, ((point[0] - a[0]) * dx + (point[1] - a[1]) * dz) / length2)) if length2 else 0.0
    return math.hypot(point[0] - a[0] - u * dx, point[1] - a[1] - u * dz)


def segment_intersects_rect(a, b, rect):
    """Closed line/rectangle clipping, including tangencies and zero length."""
    lo, hi = 0.0, 1.0
    for p, q, minimum, maximum in [(a[0], b[0], rect[0], rect[2]), (a[1], b[1], rect[1], rect[3])]:
        delta = q - p
        if delta == 0:
            if not minimum <= p <= maximum:
                return False
        else:
            t0, t1 = sorted(((minimum - p) / delta, (maximum - p) / delta))
            lo, hi = max(lo, t0), min(hi, t1)
            if lo > hi:
                return False
    return True


def segment_rect_distance(a, b, rect):
    if segment_intersects_rect(a, b, rect):
        return 0.0
    xmin, ymin, xmax, ymax = rect
    corners = [(xmin, ymin), (xmin, ymax), (xmax, ymin), (xmax, ymax)]
    def point_rect(p):
        return math.hypot(max(xmin - p[0], 0, p[0] - xmax), max(ymin - p[1], 0, p[1] - ymax))
    return min(point_rect(a), point_rect(b), *(distance_to_segment(p, a, b) for p in corners))


def all_segments(edges):
    return [(a, b) for edge in edges for a, b in zip(edge["pts"], edge["pts"][1:]) if a != b]


def corridor_inventory(segments, radius=200.0, cell_m=25.0, tile_m=400.0):
    """Union area bounds by cell distance; tile/capsule intersections are exact.

    Distances refer to the supplied projected polylines. Cell-center distance is
    1-Lipschitz: +/- half the cell diagonal gives conservative area bounds. The
    25 m analysis grid is an area estimator, not a terrain elevation resolution.
    """
    if not segments or not all(finite_number(v) and v > 0 for v in (radius, cell_m, tile_m)):
        raise ValueError("nonempty segments and positive finite corridor/grid sizes required")
    half_diagonal = cell_m / math.sqrt(2)
    outer_radius = radius + half_diagonal
    cells, inside, outside, tiles = {}, set(), set(), set()
    bounds = [math.inf, math.inf, -math.inf, -math.inf]
    for a, b in segments:
        for i in range(2):
            bounds[i] = min(bounds[i], a[i] - radius, b[i] - radius)
            bounds[i + 2] = max(bounds[i + 2], a[i] + radius, b[i] + radius)
        xmin, ymin = min(a[0], b[0]), min(a[1], b[1])
        xmax, ymax = max(a[0], b[0]), max(a[1], b[1])
        for ix in range(math.floor((xmin - outer_radius) / cell_m), math.floor((xmax + outer_radius) / cell_m) + 1):
            for iy in range(math.floor((ymin - outer_radius) / cell_m), math.floor((ymax + outer_radius) / cell_m) + 1):
                key = ix, iy
                if key in inside:
                    continue
                d = distance_to_segment(((ix + .5) * cell_m, (iy + .5) * cell_m), a, b)
                if d <= outer_radius:
                    outside.add(key)
                    if d <= radius:
                        cells[key] = True
                    if d <= radius - half_diagonal:
                        inside.add(key)
        # Include the tile immediately below an exact grid-boundary minimum:
        # a closed capsule can touch it at its upper/right boundary.
        for tx in range(math.ceil((xmin - radius) / tile_m) - 1, math.floor((xmax + radius) / tile_m) + 1):
            for ty in range(math.ceil((ymin - radius) / tile_m) - 1, math.floor((ymax + radius) / tile_m) + 1):
                if (tx, ty) not in tiles and segment_rect_distance(a, b, (tx * tile_m, ty * tile_m, (tx + 1) * tile_m, (ty + 1) * tile_m)) <= radius:
                    tiles.add((tx, ty))
    return {"horizontal_crs": "EPSG:2154", "buffer_m": radius, "bounds_en_m": [round(x, 3) for x in bounds],
            "area_method": "union of projected buffered polylines; cell centers and conservative half-diagonal bounds",
            "area_grid_m": cell_m, "estimated_area_m2": len(cells) * cell_m ** 2,
            "area_lower_bound_m2": len(inside) * cell_m ** 2, "area_upper_bound_m2": len(outside) * cell_m ** 2,
            "audit_tile_m": tile_m, "audit_tile_origin_en_m": [0, 0], "audit_tiles": [list(t) for t in sorted(tiles)],
            "audit_tile_count": len(tiles), "tile_policy": "preparation inventory only; these Lambert93 indices are NOT runtime scenery tile indices"}


def quantiles(values):
    if not values:
        return {"count": 0, "p50_m": None, "p95_m": None, "max_m": None}
    values = sorted(values)
    return {"count": len(values), "p50_m": round(values[math.ceil(.5 * len(values)) - 1], 6),
            "p95_m": round(values[math.ceil(.95 * len(values)) - 1], 6), "max_m": round(values[-1], 6)}


class SegmentIndex:
    def __init__(self, segments, step=100.0):
        self.segments, self.step, self.cells = segments, step, defaultdict(set)
        for index, (a, b) in enumerate(segments):
            for x in range(math.floor(min(a[0], b[0]) / step), math.floor(max(a[0], b[0]) / step) + 1):
                for z in range(math.floor(min(a[1], b[1]) / step), math.floor(max(a[1], b[1]) / step) + 1):
                    self.cells[x, z].add(index)

    def distance(self, point):
        x, z = (math.floor(v / self.step) for v in point)
        ids = set().union(*(self.cells.get((x + dx, z + dz), set()) for dx in (-1, 0, 1) for dz in (-1, 0, 1)))
        nearest = min((distance_to_segment(point, *self.segments[i]) for i in ids), default=math.inf)
        # If farther than the search radius, unseen cells might be closer.
        return nearest if nearest < self.step else min(distance_to_segment(point, *s) for s in self.segments)


def graph_inventory(net, osm_nodes):
    frame = LegacyFrame.from_network(net)
    ids, endpoints, heights, grades, lengths, source_deltas = set(), defaultdict(list), [], [], [], []
    errors, warnings = [], []
    adjacency = defaultdict(set)
    for edge in net["edges"]:
        eid = edge["id"]
        if eid in ids:
            errors.append({"kind": "duplicate_edge_id", "edge": eid})
        ids.add(eid)
        points, ys = edge.get("pts", []), edge.get("y", [])
        if (len(points) < 2 or len(ys) != len(points) or any(not isinstance(p, list) or len(p) != 2 or not all(map(finite_number, p)) for p in points) or not all(map(finite_number, ys))):
            errors.append({"kind": "invalid_polyline_or_heights", "edge": eid})
            continue
        heights.extend(y + frame.alt0 for y in ys)
        length = sum(math.dist(a, b) for a, b in zip(points, points[1:]))
        lengths.append(length)
        if not finite_number(edge.get("length")) or abs(length - edge["length"]) > .5:
            warnings.append({"kind": "declared_length_differs_from_polyline", "edge": eid,
                             "polyline_m": round(length, 6), "declared_m": edge.get("length")})
        for a, b, y0, y1 in zip(points, points[1:], ys, ys[1:]):
            distance = math.dist(a, b)
            if distance >= 1:
                grades.append(abs(y1 - y0) / distance)
        for index, key in [(0, "node_from"), (-1, "node_to")]:
            node = edge["from"] if index == 0 else edge["to"]
            endpoints[node].append({"edge": eid, "point": (*points[index], ys[index])})
            source_node = osm_nodes.get(edge.get("source", {}).get(key))
            if source_node:
                source_deltas.append(math.dist(points[index], frame.fwd(source_node["lat"], source_node["lon"])))
        adjacency[edge["from"]].add(edge["to"])
        adjacency[edge["to"]].add(edge["from"])
    junction_xy, junction_y, junction_gaps = [], [], []
    for node, rows in endpoints.items():
        xy, vertical = [], []
        for i, row in enumerate(rows):
            a = row["point"]
            for other in rows[i + 1:]:
                b = other["point"]
                xy.append(math.dist(a[:2], b[:2])); vertical.append(abs(a[2] - b[2]))
        junction_xy.extend(xy); junction_y.extend(vertical)
        if max(xy, default=0) > .01 or max(vertical, default=0) > .01:
            junction_gaps.append({"node": node, "edges": [r["edge"] for r in rows],
                                  "horizontal_m": round(max(xy, default=0), 6), "vertical_m": round(max(vertical, default=0), 6),
                                  "classification": "delivered graph discontinuity; review simplified turnbacks before repair"})
    for station in net.get("stations", []):
        if station["edge"] not in ids:
            errors.append({"kind": "station_edge_missing", "station": station["name"]})
    declared_nodes = set(map(str, net.get("nodes", [])))
    if declared_nodes != set(endpoints):
        errors.append({"kind": "declared_nodes_mismatch", "missing": sorted(set(endpoints) - declared_nodes), "unused": sorted(declared_nodes - set(endpoints))})
    unseen, components = set(adjacency), []
    while unseen:
        stack, count = [min(unseen)], 0
        while stack:
            node = stack.pop()
            if node not in unseen:
                continue
            unseen.remove(node); count += 1
            stack.extend(adjacency[node] & unseen)
        components.append(count)
    return {"network_id": net["id"], "edges": len(net["edges"]), "nodes": len(declared_nodes),
            "stations_directional": len(net.get("stations", [])), "station_names": sorted({s["name"] for s in net.get("stations", [])}),
            "service_edges": sum(bool(e.get("service")) for e in net["edges"]), "polyline_length_sum_m": round(sum(lengths), 3),
            "length_semantics": "sum of supplied edges; not advertised route length or deduplicated track-km",
            "height_range_assumed_IGN69_m": [round(min(heights), 6), round(max(heights), 6)] if heights else None,
            "max_abs_grade_segments_at_least_1m": round(max(grades, default=0), 6),
            "undirected_component_node_counts": sorted(components, reverse=True),
            "dead_end_nodes": sum(len(v) == 1 for v in adjacency.values()),
            "source_endpoint_displacement_m": quantiles(source_deltas),
            "junction_horizontal_gap_m": quantiles(junction_xy), "junction_vertical_gap_m": quantiles(junction_y),
            "junction_gaps_over_1cm": junction_gaps, "structural_errors": errors, "warnings": warnings}


def comparison(net, physical):
    target_frame = LegacyFrame.from_network(physical)
    source_frame = LegacyFrame.from_network(net)
    index = SegmentIndex(all_segments(physical["edges"]))
    distances, worst = [], None
    # Deduplicate repeated vertices at junctions. This is vertex-weighted, not
    # length-weighted and not a comparison with an independent surveyed truth.
    seen = set()
    for edge in net["edges"]:
        for point in edge["pts"]:
            key = tuple(point)
            if key in seen:
                continue
            seen.add(key)
            p = target_frame.fwd(*source_frame.inv(*point))
            d = index.distance(p)
            distances.append(d)
            if worst is None or d > worst["distance_m"]:
                worst = {"edge": edge["id"], "legacy_xz_m": list(point), "distance_m": d}
    if worst:
        worst["distance_m"] = round(worst["distance_m"], 6)
    return {"network": net["id"], "metric": "nearest physical polyline, unique mission vertices; legacy-metric approximation",
            "not_absolute_accuracy": True, **quantiles(distances),
            "vertices_over_1m": sum(d > 1 for d in distances), "vertices_over_3m": sum(d > 3 for d in distances),
            "vertices_over_5m": sum(d > 5 for d in distances), "worst_vertex": worst}


def build_report(root, manifest):
    edition = load_json(root / "data/editions/angers.json")
    physical = load_json(root / "data/free/angers.json")
    models = load_json(root / "data/station_models/angers.json")
    references = load_json(root / "tools/import/angers_station_references.json")
    scene = load_json(root / "data/scenes/angers.json")
    terrain = load_json(root / "data/scenes/angers_terrain.json")
    rail = load_json(root / "data/geography/ign_rail/angers.json.gz")
    osm = load_json(root / "data/geography/osm/angers.json.gz")
    osm_nodes = {n["id"]: n for n in osm["elements"] if n["type"] == "node"}
    missions = [load_json(root / f"data/networks/angers_{line}.json") for line in "abc"]
    frame = LegacyFrame.from_network(physical)
    frame_mismatches = []
    layer_frames = [{"layer": net["id"], "origin_lat_lon": net["origin"], "alt0_m": net["alt0"],
                     "to_physical_legacy": LegacyFrame.from_network(net).affine_to(frame)} for net in [physical, *missions]]
    # B intentionally has its own origin; CityScene adapts it by scale and
    # translation. Only the shared city/physical source frame must agree here.
    if scene.get("origin") != physical["origin"]:
        frame_mismatches.append({"layer": "scenery", "origin": scene.get("origin")})
    if terrain.get("alt0") != physical["alt0"]:
        frame_mismatches.append({"layer": "terrain", "alt0": terrain.get("alt0")})
    projected_edges, roundtrips = [], []
    for edge in physical["edges"]:
        points = []
        for (x, z), y in zip(edge["pts"], edge["y"]):
            p = frame.legacy_to_projected(x, z, y)
            roundtrips.append(math.dist((x, z, y), frame.projected_to_legacy(*p)))
            points.append(p[:2])
        projected_edges.append({"pts": points})
    lock = validate_lock(root, manifest)
    graphs = [graph_inventory(net, osm_nodes) for net in [physical, *missions]]
    stations = []
    platform_ids = {row["osm_way"] for row in physical["platforms"]}
    mapped = Counter()
    for model in models["stations"]:
        name = model["name"]
        views = references["stations"].get(name, {}).get("street", [])
        ways = model["platform_ways"]
        mapped.update(ways)
        stations.append({"id": model["id"], "name": name, "lat_lon": [model["lat"], model["lon"]],
                         "projected_en_m": [round(v, 3) for v in geographic_to_lambert93(model["lat"], model["lon"])],
                         "physical_stop_records": sum(s["name"] == name for s in physical["stations"]),
                         "platforms": len(platform_ids.intersection(ways)), "platform_ways": ways,
                         "street_references": len(views), "reference_capture_dates": sorted({r["date"][:10] for r in views if r.get("date")}),
                         "reference_licenses": sorted({r["license"] for r in views if r.get("license")}),
                         "survey_limitations": model.get("survey_limitations", [])})
    platform_errors = {"unknown": sorted(mapped.keys() - platform_ids), "unassigned": sorted(platform_ids - mapped.keys()),
                       "repeated": sorted(way for way, n in mapped.items() if n > 1)}
    structures = []
    for edge in physical["edges"]:
        for kind in ("bridge", "tunnel", "trench"):
            for interval in edge.get(kind, []):
                structures.append({"edge": edge["id"], "kind": kind, "interval_m": interval,
                                   "source_way": edge.get("source", {}).get("way"),
                                   "quality": "mapped or inferred section; not a distinct surveyed engineering structure"})
    precisions = {key: dict(sorted(Counter(str(f["properties"].get(key)) for f in rail["features"]).items()))
                  for key in ("precision_planimetrique", "precision_altimetrique", "position_par_rapport_au_sol")}
    return {"schema": 1, "dataset": "angers_digital_twin_preflight", "report_version": 1,
            "scope": "Angers only; offline audit and preparation coordinates, shipped geometry unchanged",
            "target_epoch": edition["reference_epoch"], "source_lock_id": manifest["lock_id"], "source_code_reference": manifest["source_code_reference"],
            "frozen_inputs": lock, "frame": frame.descriptor(),
            "layer_frames": layer_frames, "frame_mismatches": frame_mismatches,
            "adapter_roundtrip_m": {**quantiles(roundtrips), "tolerance_m": 0.000001,
                                    "all_within_tolerance": all(d <= .000001 for d in roundtrips),
                                    "meaning": "numerical adapter reversibility only; not source or surveyed accuracy"},
            "corridor": corridor_inventory(all_segments(projected_edges), radius=200),
            "graphs": graphs, "mission_physical_comparison": [comparison(net, physical) for net in missions],
            "station_inventory": stations, "station_platform_errors": platform_errors, "structure_sections": structures,
            "depots": [{"name": d["name"], "kind": d["kind"], "track_edge_count": len(d.get("tracks", [])),
                        "building_count": len(d.get("buildings", [])), "position_legacy_xz": d["position"],
                        "quality": "OSM tracks, IGN footprints; building details reconstructed"} for d in physical["depots"]],
            "source_quality": {"osm_snapshot": physical.get("source_date"), "physical_estimated": physical.get("estimated", []),
                               "platforms": len(physical["platforms"]),
                               "platform_width_estimated": sum(bool(p.get("width_estimated")) for p in physical["platforms"]),
                               "platform_height_estimated": sum(bool(p.get("height_estimated")) for p in physical["platforms"]),
                               "signal_records": len(physical.get("signals", [])), "ign_rail_feature_count": len(rail["features"]),
                               "ign_rail_precision_attributes": precisions,
                               "street_reference_count": sum(len(s.get("street", [])) for s in references["stations"].values()),
                               "street_license_counts": dict(sorted(Counter(r["license"] for s in references["stations"].values() for r in s.get("street", [])).items())),
                               "reference_date_is_acquisition_date": False,
                               "scene_source": scene.get("source"), "scene_tiles": scene.get("tiles"), "scene_corridor_m": scene.get("corridor_m"),
                               "terrain_source": terrain.get("source"), "terrain_lidar_coverage_reported_by_importer": terrain.get("lidar_mnt_coverage"),
                               "coverage_is_independent_survey_validation": False},
            "open_gaps": manifest["open_gaps"],
            "summary": {"locked_files": sum(r["status"] == "locked" for r in lock), "changed_or_missing_files": sum(r["status"] != "locked" for r in lock),
                        "structural_errors": sum(len(g["structural_errors"]) for g in graphs) + len(frame_mismatches) + sum(map(len, platform_errors.values())),
                        "junction_gaps_over_1cm": sum(len(g["junction_gaps_over_1cm"]) for g in graphs),
                        "documented_gaps": len(manifest["open_gaps"]),
                        "absolute_accuracy_measured": False, "runtime_migration_active": False, "new_map_acquisition_imported": False}}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", type=Path, default=ROOT)
    ap.add_argument("--output", type=Path, help="write deterministic JSON report; otherwise print JSON")
    ap.add_argument("--check", action="store_true", help="fail on source drift or invalid graph structure")
    ap.add_argument("--freeze-inputs", action="store_true", help="explicitly update hashes after reviewing source changes")
    ap.add_argument("--check-report", type=Path, help="also require exact equality to an earlier deterministic report")
    args = ap.parse_args(argv)
    try:
        root = args.root.resolve()
        path = root / MANIFEST_PATH
        if args.output and args.output.resolve() in {root / p for p in [MANIFEST_PATH, *INPUT_PATHS]}:
            raise ValueError("report output must not overwrite a locked source or its manifest")
        if args.output and args.check_report and args.output.resolve() == args.check_report.resolve():
            raise ValueError("report output and comparison baseline must be different files")
        expected_report = load_json(args.check_report) if args.check_report else None
        manifest = load_json(path)
        if args.freeze_inputs:
            manifest["frozen_inputs"] = lock_inputs(root)
        report = build_report(root, manifest)
        if args.freeze_inputs:
            if report["summary"]["structural_errors"]:
                raise ValueError("cannot refresh source lock while graph/frame structure is invalid")
            write_json(path, manifest)
        if args.output:
            write_json(args.output, report)
            print(json.dumps(report["summary"], ensure_ascii=False))
        else:
            print(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False))
        stale = expected_report is not None and expected_report != report
        return 1 if stale or (args.check and (report["summary"]["changed_or_missing_files"] or report["summary"]["structural_errors"])) else 0
    except (ValueError, KeyError, OSError, TypeError) as exc:
        print(f"Angers audit failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
