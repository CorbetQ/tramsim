import hashlib
import importlib.util
import json
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("angers_apk_storage", ROOT / "tools/edition/apk_storage.py")
storage = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(storage)


class AngersApkStorageTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.source = Path(self.tmp.name) / "source.apk"
        self.output = Path(self.tmp.name) / "seekable-unsigned.apk"

    def fixture(self, compressed=True):
        with zipfile.ZipFile(self.source, "w") as archive:
            archive.writestr("assets/data/scenes/angers.bin", b"TSC4" + bytes(range(256)) * 300,
                             compress_type=zipfile.ZIP_DEFLATED if compressed else zipfile.ZIP_STORED)
            archive.writestr("assets/data/scenes/angers_ground.bin", b"TGR2" + b"terrain" * 300,
                             compress_type=zipfile.ZIP_STORED)
            archive.writestr("assets/data/scenes/angers.json", b'{"tiles":535}', compress_type=zipfile.ZIP_DEFLATED)
            archive.writestr("lib/arm64-v8a/libgodot_android.so", b"unchanged-native-fixture", compress_type=zipfile.ZIP_STORED)
            archive.writestr("META-INF/CERT.RSA", b"old-signature")
            archive.writestr("META-INF/MANIFEST.MF", b"old-manifest")
            archive.writestr("META-INF/services/example", b"keep-nonsignature-metadata")

    def test_compressed_blobs_become_seekable_without_payload_changes(self):
        self.fixture()
        original = self.source.read_bytes()
        report = storage.make_seekable(self.source, self.output)
        self.assertTrue(report["changed"])
        self.assertTrue(report["signature_invalidated"])
        self.assertTrue(all(row["stored"] for row in storage.inspect(self.output)["indexed"]))
        self.assertEqual(self.source.read_bytes(), original)
        with zipfile.ZipFile(self.source) as first, zipfile.ZipFile(self.output) as last:
            for name in last.namelist():
                self.assertEqual(first.read(name), last.read(name), name)
            self.assertNotIn("META-INF/CERT.RSA", last.namelist())
            self.assertNotIn("META-INF/MANIFEST.MF", last.namelist())
            self.assertIn("META-INF/services/example", last.namelist())
            self.assertEqual(last.getinfo("assets/data/scenes/angers.json").compress_type, zipfile.ZIP_DEFLATED)
            self.assertEqual(last.getinfo("lib/arm64-v8a/libgodot_android.so").compress_type, zipfile.ZIP_STORED)

    def test_already_stored_apk_keeps_its_signature_and_creates_nothing(self):
        self.fixture(compressed=False)
        original = self.source.read_bytes()
        report = storage.make_seekable(self.source, self.output)
        self.assertFalse(report["changed"])
        self.assertFalse(report["signature_invalidated"])
        self.assertFalse(self.output.exists())
        self.assertEqual(self.source.read_bytes(), original)

    def test_sources_and_existing_outputs_cannot_be_overwritten(self):
        self.fixture()
        with self.assertRaises(ValueError):
            storage.make_seekable(self.source, self.source)
        self.output.write_bytes(b"preserved")
        with self.assertRaises(ValueError):
            storage.make_seekable(self.source, self.output)
        self.assertEqual(self.output.read_bytes(), b"preserved")

    def test_final_apk_must_match_external_mobile_manifest(self):
        path = "data/vehicles.json"
        payload = b'["302","305"]'
        expected = {"edition": "angers", "platform": "mobile", "offline": True, "files": [
            {"path": path, "bytes": len(payload), "sha256": hashlib.sha256(payload).hexdigest()}]}
        manifest = self.source.parent / "embedded.json"
        manifest.write_text(json.dumps(expected))
        for actual, embedded, error in [
            (payload, manifest.read_bytes(), None),
            (b'["302","405"]', manifest.read_bytes(), "APK data differ"),
            (payload, b"{}", "offline manifest differs"),
        ]:
            with self.subTest(error=error):
                with zipfile.ZipFile(self.source, "w") as archive:
                    archive.writestr("assets/data/editions/embedded.json", embedded)
                    archive.writestr("assets/" + path, actual)
                if error:
                    with self.assertRaisesRegex(ValueError, error):
                        storage.verify_embedded(self.source, manifest)
                else:
                    self.assertEqual(storage.verify_embedded(self.source, manifest), 1)

    def test_missing_indexed_blobs_are_an_error(self):
        with zipfile.ZipFile(self.source, "w") as archive:
            archive.writestr("assets/data/scenes/nantes.bin", b"not-angers")
        with self.assertRaisesRegex(ValueError, "No directly addressable"):
            storage.make_seekable(self.source, self.output)

    def test_path_escape_entries_are_rejected_without_extraction(self):
        self.fixture()
        with zipfile.ZipFile(self.source, "a") as archive:
            archive.writestr("../escape", b"unsafe")
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            storage.make_seekable(self.source, self.output)
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
