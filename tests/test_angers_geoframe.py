"""Meaningful preparation-frame, source-lock and corridor regression checks.

No optional GIS package is required. EPSG controls below were generated with
pyproj 3.8.0 / PROJ 9.8.1, Transformer(4171 -> 2154, always_xy=True).
They validate projection arithmetic, not the datum/epoch or source accuracy.
"""
import copy
from contextlib import redirect_stderr
import io
import math
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "tools/import"), str(ROOT / "tools/qa")]
from geoframe import LegacyFrame, geographic_to_lambert93, lambert93_to_geographic
import angers_twin as audit


class AngersGeoframe(unittest.TestCase):
    # latitude, longitude, independent E, independent N
    CONTROLS = [
        (46.5, 3.0, 700000.0, 6600000.0),
        (47.443902, -.554032, 432251.29098189546, 6710865.329050376),
        (47.4708, -.5532, 432448.3425972056, 6713847.560151969),
        (47.5115, -.5952, 429493.7568226662, 6718507.426275786),
        (47.486, -.515, 435397.98747432756, 6715405.720178706),
        (41.9, 8.73, 1176109.4278296628, 6106089.776320561),
        (48.8566, 2.3522, 652469.0227091359, 6862035.259420079),
        (43.2965, 5.3698, 892390.2215663685, 6247035.256802095),
        (50.6292, 3.0573, 704061.14589143, 7059136.589458545),
        (48.3904, -4.4861, 146632.9785275159, 6836262.326655938),
    ]

    def test_projection_matches_independent_epsg_controls(self):
        for lat, lon, easting, northing in self.CONTROLS:
            with self.subTest(lat=lat, lon=lon):
                self.assertLess(math.dist(geographic_to_lambert93(lat, lon), (easting, northing)), .0001)
                inverse = lambert93_to_geographic(easting, northing)
                self.assertLess(math.dist(inverse, (lat, lon)), 1e-10)

    def test_delivered_legacy_axes_and_scale_are_preserved(self):
        frame = LegacyFrame(47.443902, -.554032, 37.9)
        # Fixed legacy frame controls; do not replace these with Lambert offsets.
        self.assertEqual(frame.fwd(47.443902, -.554032), (0., 0.))
        self.assertEqual(frame.fwd(47.47, -.55), (303.2166376180979, -2901.969203934465))
        self.assertEqual(frame.fwd(47.5115, -.5952), (-3095.938129330874, -7516.565033625992))
        e, n, h = frame.legacy_to_projected(0, 0, -7.9)
        self.assertAlmostEqual(e, self.CONTROLS[1][2], places=7)
        self.assertAlmostEqual(n, self.CONTROLS[1][3], places=7)
        self.assertAlmostEqual(h, 30.)
        self.assertFalse(frame.descriptor()["runtime_migration_active"])
        self.assertFalse(frame.descriptor()["vertical_transform_applied"])

    def test_every_shipped_physical_vertex_roundtrips_without_mutation(self):
        net = audit.load_json(ROOT / "data/free/angers.json")
        original = copy.deepcopy(net)
        frame = LegacyFrame.from_network(net)
        for edge in net["edges"]:
            for (x, z), y in zip(edge["pts"], edge["y"]):
                restored = frame.projected_to_legacy(*frame.legacy_to_projected(x, z, y))
                self.assertLess(math.dist(restored, (x, z, y)), 2e-8)
        self.assertEqual(net, original)

    def test_line_b_reframing_preserves_scene_alignment_and_altitude(self):
        city = LegacyFrame(47.443902, -.554032, 37.9)
        line_b = LegacyFrame(47.489111, -.526948, 37.9)
        # This is the scale+translation already required by CityScene, not a
        # global coordinate replacement. Test throughout the city, not just 0.
        for lat, lon, _, _ in AngersGeoframe.CONTROLS[1:5]:
            p_city = (*city.fwd(lat, lon), 2.)
            p_b = city.reframe(*p_city, line_b)
            expected_b = (*line_b.fwd(lat, lon), 2.)
            self.assertLess(math.dist(p_b, expected_b), 2e-8)
            self.assertLess(math.dist(line_b.reframe(*p_b, city), p_city), 2e-8)
        different_height = LegacyFrame(line_b.lat0, line_b.lon0, 30.)
        self.assertAlmostEqual(city.reframe(0, 0, 0, different_height)[2], 7.9)
        self.assertNotEqual(city.affine_to(line_b)["scale_xyz"][0], 1.)

    def test_invalid_inputs_and_implicit_height_origin_are_rejected(self):
        for value in [math.nan, math.inf, True, "47"]:
            with self.assertRaises(ValueError):
                geographic_to_lambert93(value, 3)
        for point in [(0, 0), (89, 3), (47, 150)]:
            with self.assertRaises(ValueError):
                geographic_to_lambert93(*point)
        for point in [(math.inf, 0), (700000., 12655612.049876), (0, 0)]:
            with self.assertRaises(ValueError):
                lambert93_to_geographic(*point)
        with self.assertRaises(ValueError):
            LegacyFrame.from_network({"origin": [47, 3]})
        with self.assertRaises(ValueError):
            LegacyFrame.from_network({"origin": [47, 3], "alt0": True})


class AngersAudit(unittest.TestCase):
    def test_capsule_rectangle_distance_handles_tangencies_and_crossings(self):
        self.assertEqual(audit.segment_rect_distance((-2, 0), (2, 0), (-1, -1, 1, 1)), 0)
        self.assertEqual(audit.segment_rect_distance((-2, 1), (2, 1), (-1, -1, 1, 1)), 0)
        self.assertEqual(audit.segment_rect_distance((-2, 3), (2, 3), (-1, -1, 1, 1)), 2)
        self.assertAlmostEqual(audit.segment_rect_distance((2, 2), (3, 3), (-1, -1, 1, 1)), math.sqrt(2))
        self.assertEqual(audit.segment_rect_distance((2, 0), (2, 0), (-1, -1, 1, 1)), 1)

    def test_corridor_union_does_not_double_count_parallel_or_duplicate_edges(self):
        line = [((0, 0), (100, 0))]
        first = audit.corridor_inventory(line, radius=20, cell_m=5, tile_m=25)
        duplicate = audit.corridor_inventory(line + line + [((100, 0), (0, 0))], radius=20, cell_m=5, tile_m=25)
        self.assertEqual(first, duplicate)
        actual_area = 100 * 40 + math.pi * 20 ** 2
        self.assertLessEqual(first["area_lower_bound_m2"], actual_area)
        self.assertGreaterEqual(first["area_upper_bound_m2"], actual_area)
        # A corner is outside the capsule despite lying in its expanded bbox.
        self.assertNotIn([-2, -2], audit.corridor_inventory([((0, 0), (0, 0))], radius=30, cell_m=5, tile_m=25)["audit_tiles"])
        # A buffer tangent to a grid line must include both touching tiles.
        tangent = audit.corridor_inventory([((0, 0), (0, 0))], radius=25, cell_m=5, tile_m=25)
        self.assertIn([-2, -1], tangent["audit_tiles"])
        self.assertIn([1, 0], tangent["audit_tiles"])
        far = audit.corridor_inventory(line + [((0, 100), (100, 100))], radius=20, cell_m=5, tile_m=25)
        self.assertEqual(far["estimated_area_m2"], first["estimated_area_m2"] * 2)

    def test_segment_index_matches_exhaustive_search(self):
        segments = [((-230, 15), (540, 20)), ((10, -300), (20, 200)), ((-50, -50), (-50, -50))]
        index = audit.SegmentIndex(segments)
        for point in [(0, 0), (-250, 40), (500, 300), (2000, -2000), (-100, -100)]:
            self.assertAlmostEqual(index.distance(point), min(audit.distance_to_segment(point, *s) for s in segments), places=10)

    def test_source_lock_detects_changes_missing_files_and_incomplete_manifest(self):
        # Use the real path allowlist, isolated tiny fixtures and explicit hashes.
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for path in audit.INPUT_PATHS:
                (root / path).parent.mkdir(parents=True, exist_ok=True)
                (root / path).write_bytes(b"abc")
            manifest = {"frozen_inputs": audit.lock_inputs(root)}
            self.assertTrue(all(r["status"] == "locked" for r in audit.validate_lock(root, manifest)))
            self.assertEqual(manifest["frozen_inputs"][0]["sha256"], "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
            (root / audit.INPUT_PATHS[0]).write_bytes(b"different")
            (root / audit.INPUT_PATHS[1]).unlink()
            self.assertEqual([r["status"] for r in audit.validate_lock(root, manifest)][:2], ["changed", "missing"])
            manifest["frozen_inputs"].pop()
            with self.assertRaisesRegex(ValueError, "exactly once"):
                audit.validate_lock(root, manifest)

    def test_discontinuous_turnback_is_visible_and_crossing_does_not_connect(self):
        net = {"id": "fixture", "origin": [47, -.5], "alt0": 30, "nodes": ["A", "B", "C"], "stations": [],
               "edges": [{"id": "a", "from": "A", "to": "B", "pts": [[0, 0], [100, 0]], "y": [0, 0], "length": 100},
                         {"id": "b", "from": "B", "to": "C", "pts": [[160, 0], [200, 0]], "y": [1, 1], "length": 40}]}
        result = audit.graph_inventory(net, {})
        self.assertEqual(result["junction_gaps_over_1cm"][0]["horizontal_m"], 60)
        self.assertEqual(result["junction_gaps_over_1cm"][0]["vertical_m"], 1)
        net["edges"][1].update({"from": "C", "to": "D", "pts": [[50, -50], [50, 50]], "length": 100})
        net["nodes"].append("D")
        result = audit.graph_inventory(net, {})
        self.assertEqual(result["undirected_component_node_counts"], [2, 2])
        self.assertFalse(result["junction_gaps_over_1cm"])

    def test_frozen_real_sources_and_evidence_cannot_be_mistaken_for_survey(self):
        manifest = audit.load_json(ROOT / audit.MANIFEST_PATH)
        self.assertTrue(all(r["status"] == "locked" for r in audit.validate_lock(ROOT, manifest)))
        report = audit.load_json(ROOT / "docs/angers-twin/geodata-audit.json")
        self.assertFalse(report["summary"]["absolute_accuracy_measured"])
        self.assertFalse(report["summary"]["runtime_migration_active"])
        self.assertFalse(report["frame_mismatches"])
        self.assertEqual(report["target_epoch"], audit.load_json(ROOT / "data/editions/angers.json")["reference_epoch"])
        inventory = report["station_inventory"]
        self.assertEqual(len(inventory), 42)
        self.assertEqual(sum(site["platforms"] for site in inventory), 79)
        self.assertEqual(next(site["platform_ways"] for site in inventory if site["name"] == "St-Serge Université"),
                         [1279080725, 1279080726])
        self.assertFalse(any(report["station_platform_errors"].values()))
        self.assertGreater(report["summary"]["junction_gaps_over_1cm"], 0)
        self.assertTrue(all(row["not_absolute_accuracy"] for row in report["mission_physical_comparison"]))

    def test_cli_never_overwrites_a_locked_input_or_comparison_baseline(self):
        path = ROOT / audit.INPUT_PATHS[0]
        before = audit.fingerprint(path)
        with redirect_stderr(io.StringIO()):
            self.assertEqual(audit.main(["--output", str(path)]), 2)
            self.assertEqual(audit.main(["--output", "same-report.json", "--check-report", "same-report.json"]), 2)
        self.assertEqual(audit.fingerprint(path), before)

    def test_freeze_is_rejected_before_writing_an_invalid_source_lock(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name in audit.INPUT_PATHS:
                (root / name).parent.mkdir(parents=True, exist_ok=True)
                (root / name).write_bytes(b"abc")
            manifest_path = root / audit.MANIFEST_PATH
            manifest_path.write_bytes((ROOT / audit.MANIFEST_PATH).read_bytes())
            before = manifest_path.read_bytes()
            with patch.object(audit, "build_report", return_value={"summary": {"structural_errors": 1}}), redirect_stderr(io.StringIO()):
                self.assertEqual(audit.main(["--root", str(root), "--freeze-inputs"]), 2)
            self.assertEqual(manifest_path.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
