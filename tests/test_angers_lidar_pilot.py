"""Real-raster provenance checks and independent synthetic TIN sampling tests."""
import importlib.util
import io
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest

import numpy as np
from PIL import Image, TiffImagePlugin

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/import"))
import angers_lidar_pilot as pilot


def raster_bytes(array, x0=432000.0, north=6714000.0):
    info = TiffImagePlugin.ImageFileDirectory_v2()
    info[33550] = (.5, .5, 0.0)
    info[33922] = (0.0, 0.0, 0.0, x0, north, 0.0)
    info[34737] = "EPSG:2154|"
    info[42113] = "-9999"
    out = io.BytesIO(); Image.fromarray(array).save(out, format="TIFF", tiffinfo=info)
    return out.getvalue()


class LidarPilot(unittest.TestCase):
    def test_float_geotiff_georeferencing_and_nodata(self):
        arr = np.array([[10, 11], [12, -9999]], dtype=np.float32)
        values, valid, bbox = pilot.read_raster(io.BytesIO(raster_bytes(arr)))
        self.assertEqual(bbox, [432000, 6713999, 432001, 6714000])
        self.assertEqual(int(valid.sum()), 3)
        np.testing.assert_array_equal(values, arr)

    def test_rgb_picture_and_empty_mnt_are_rejected(self):
        rgb = io.BytesIO(); Image.new("RGB", (2, 2)).save(rgb, format="TIFF")
        with self.assertRaisesRegex(ValueError, "float32"): pilot.read_raster(io.BytesIO(rgb.getvalue()))
        with self.assertRaisesRegex(ValueError, "no usable"):
            pilot.read_raster(io.BytesIO(raster_bytes(np.full((2, 2), -9999, np.float32))))

    def test_shifted_grid_does_not_pass_for_requested_bbox(self):
        expected = {"shape": [2, 2], "bbox_lambert93_m": [432010, 6713999, 432011, 6714000]}
        with self.assertRaisesRegex(ValueError, "differs"):
            pilot.read_raster(io.BytesIO(raster_bytes(np.ones((2, 2), np.float32))), expected)

    def test_download_host_rejected_before_network(self):
        with self.assertRaisesRegex(ValueError, "Unapproved"):
            pilot.fetch_one({"url": "https://example.com/source.tif"}, "unused.tif")
        with self.assertRaisesRegex(ValueError, "Unapproved"):
            pilot.fetch_one({"url": "http://data.geopf.fr/source.tif"}, "unused.tif")

    def test_report_cannot_overwrite_runtime_sources_or_originals(self):
        originals = ROOT / pilot.ORIGINALS
        for path in (ROOT / "data/scenes/angers_ground.bin", ROOT / "data/free/angers.json", originals / "sources.json"):
            with self.assertRaises(ValueError): pilot.validate_report_output(path, originals)
        self.assertEqual(pilot.validate_report_output(ROOT / "build/pilot.json", originals), ROOT / "build/pilot.json")

    def test_curved_station_offset_uses_polyline_arc(self):
        edge = {"length": 20, "pts": [[0, 0], [10, 0], [10, 10]]}
        np.testing.assert_allclose(pilot.point_on(edge, 5), [5, 0])
        np.testing.assert_allclose(pilot.point_on(edge, 15), [10, 5])

    @unittest.skipUnless(importlib.util.find_spec("brotli"), "Install project import requirements for TGR tests")
    def test_delta_tin_decode_and_barycentric_plane(self):
        import brotli
        def diff(values, dtype): return np.diff(np.asarray([0] + values)).astype(dtype).tobytes()
        raw = struct.pack("<fII", 10, 4, 2)
        raw += diff([0, 25600, 0, 25600], "<i2")
        raw += diff([0, 0, 25600, 25600], "<i2")
        raw += diff([0, 400, 800, 1200], "<i4")
        raw += diff([0, 1], "<i2") + np.array([1, 1], "<i2").tobytes() + np.array([1, 1], "<i2").tobytes() + bytes([1, 3])
        payload = brotli.compress(raw)
        blob = b"TGR2" + struct.pack("<IfIIIIIII", 2, 400.0, 1, 0, 0, 0, 0, 0, 0)
        blob += struct.pack("<iiIIIf", 0, 0, 64, len(payload), len(raw), 10)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "plane.bin"; path.write_bytes(blob + payload)
            tin = pilot.TerrainTin(path)
            self.assertAlmostEqual(tin.sample(100, 100)[0], 13)
            self.assertAlmostEqual(tin.sample(300, 300)[0], 19)
            self.assertIsNone(tin.sample(500, 300))
            read = tin.bytes_read; tin.sample(100, 100)
            self.assertEqual(tin.bytes_read, read, "repeat sample reuses decoded tile")

    def test_original_real_rasters_have_frozen_hashes_and_grid(self):
        manifest_path = ROOT / "data/geography/angers_lidar_pilot.json"
        manifest = json.loads(manifest_path.read_text())
        self.assertFalse(manifest["runtime_applied"])
        self.assertEqual(manifest["source_license"], "Licence Ouverte 2.0")
        network = json.loads((ROOT / "data/free/angers.json").read_text())
        for key in pilot.SITES:
            row = manifest["sites"][key]; path = ROOT / row["file"]
            self.assertEqual(pilot.sha256(path), row["sha256"])
            values, mask, bbox = pilot.read_raster(path, pilot.site_request(network, key))
            self.assertEqual(values.shape, (400, 400)); self.assertEqual(int(mask.sum()), 160000)
            self.assertLess(path.stat().st_size, pilot.MAX_RESPONSE_BYTES)
            self.assertEqual(bbox, row["bbox_lambert93_m"])

    def test_runtime_tin_hash_is_reference_not_modified_by_report(self):
        manifest = json.loads((ROOT / "data/geography/angers_lidar_pilot.json").read_text())
        self.assertEqual(manifest["stored_TIN_sha256"], pilot.sha256(ROOT / "data/scenes/angers_ground.bin"))
        self.assertIn("not independent absolute error", manifest["comparison"])
        for row in manifest["sites"].values():
            self.assertEqual(row["all_overlap"]["samples"], 1600)
            self.assertGreater(row["off_rail_and_water_materials"]["samples"], 100)


if __name__ == "__main__": unittest.main()
