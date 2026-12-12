"""Verify offline edition closure, source preservation and package isolation."""
import importlib.util
import json
import os
import tempfile
import unittest
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("angers_edition_build", ROOT / "tools/edition/build.py")
edition = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(edition)


class AngersEditionBuildTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory(prefix="tramsim-edition-", dir=os.environ.get("TMPDIR"))
        cls.pc = Path(cls.temp.name) / "pc"
        cls.mobile = Path(cls.temp.name) / "mobile"
        cls.originals = {relative: edition.sha256(ROOT / relative) for relative in (
            "project.godot", "export_presets.cfg", "data/index.json", "data/rolling_stock/parts_manifest.json",
            "tools/windows/build_installer.py", "assets/models/rolling_stock/manifest.json")}
        edition.stage(ROOT, cls.pc, "pc")
        edition.stage(ROOT, cls.mobile, "mobile")

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def test_only_angers_with_identified_concept_is_shipped(self):
        report = edition.validate(self.pc)
        self.assertTrue(report["ok"])
        self.assertGreater(report["files"], 100)
        self.assertTrue((self.pc / "data/scenes/angers.bin").is_file())
        self.assertFalse((self.pc / "data/scenes/nantes.bin").exists())
        self.assertFalse((self.pc / "tram_parts/compositions/nantes_x05.json").exists())
        self.assertFalse((self.pc / "data/packs/plan.json").exists())
        self.assertFalse((self.pc / "data/rolling_stock/meshy_citadis/nantes405_body.glb").exists())
        self.assertFalse((self.pc / "data/rolling_stock/thumbs/variants/nantes__citadis_dualis.png").exists())
        entries = json.loads((self.pc / "data/rolling_stock/variants/index.json").read_text())["entries"]
        self.assertEqual({row["id"] for row in entries}, edition.VARIANTS)
        self.assertEqual({row["id"] for row in entries if row["fictional"]}, {"angers__concept_citadis_405"})

    def test_closure_contains_parts_equipment_liveries_and_external_glb_textures(self):
        pm = json.loads((self.pc / "data/rolling_stock/parts_manifest.json").read_text())
        seeds = {value.decode() for value in edition.RX.findall(json.dumps(pm).encode())}
        reached = edition.closure(self.pc, seeds)
        self.assertTrue(any("equipements/angers_x05" in path for path in reached))
        self.assertTrue(any("tram_livery/materials/shared/" in path for path in reached))
        self.assertTrue(any("tram_livery/livery/angers_x02" in path for path in reached))
        for path in reached:
            self.assertTrue((self.pc / path).is_file(), path)

    def test_foch_meshes_and_atlas_survive_staging(self):
        sector = "data/station_models/angers_foch"
        near = f"{sector}/angers_maison_bleue_lod0.glb"
        atlas = f"{sector}/angers_maison_bleue_atlas.jpg"
        self.assertTrue((self.pc / near).is_file())
        self.assertFalse((self.mobile / near).exists())
        self.assertFalse((self.mobile / (near + ".import")).exists())
        for project in (self.pc, self.mobile):
            for lod in (1, 2):
                mesh = f"{sector}/angers_maison_bleue_lod{lod}.glb"
                self.assertEqual(edition.resource_dependencies(project / mesh, mesh), {atlas})
                self.assertTrue((project / (mesh + ".import")).is_file())
            self.assertTrue((project / atlas).is_file())
            self.assertIn("mipmaps/generate=true", (project / (atlas + ".import")).read_text())

    def test_platform_texture_payload_and_local_identity(self):
        self.assertTrue(edition.validate(self.mobile)["ok"])
        self.assertTrue((self.pc / "assets/textures/pbr/albedo_2k.jpg").is_file())
        self.assertFalse((self.mobile / "assets/textures/pbr/albedo_2k.jpg").exists())
        self.assertTrue((self.mobile / "assets/textures/pbr/albedo_1k.jpg").is_file())
        project = (self.mobile / "project.godot").read_text()
        self.assertIn('config/custom_user_dir_name="TramSimAngers2027"', project)
        self.assertIn('edition="angers"', project)
        self.assertIn('textures/vram_compression/import_s3tc_bptc=false', project)
        self.assertIn('textures/vram_compression/import_etc2_astc=true', project)
        presets = (self.mobile / "export_presets.cfg").read_text()
        self.assertNotIn('platform="Android"', presets)
        self.assertNotIn("assets/models/*", presets)
        self.assertNotIn("data/scenes/*", presets)
        self.assertNotIn("data/free/*", presets)

    def test_windows_tools_keep_signature_validation_and_separate_upgrade_identity(self):
        script = (self.pc / "tools/windows/build_installer.py").read_text()
        namespace = str(uuid.uuid5(uuid.UUID(edition.MSI_NAMESPACE), "edition/angers-2027"))
        self.assertIn(namespace, script)
        self.assertNotIn(edition.MSI_NAMESPACE, script)
        self.assertIn("TramSimAngers2027.exe", script)
        verification = (self.pc / "tools/windows/verify_runtime.ps1").read_text()
        self.assertIn("TramSimAngers2027.exe", verification)
        self.assertIn("Get-AuthenticodeSignature", verification)
        self.assertIn("signature.Status -ne 'Valid'", verification)
        package = (self.pc / "tools/windows/test_package.ps1").read_text()
        self.assertIn("Run-Msi '/fvomus'", package)
        self.assertIn("Wrong MSI platform", package)

    def test_generated_msi_authoring_is_native_and_coinstallable(self):
        path = self.pc / "tools/windows/build_installer.py"
        spec = importlib.util.spec_from_file_location("angers_installer", path)
        installer = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(installer)
        payload = Path(self.temp.name) / "windows-payload"
        payload.mkdir(exist_ok=True)
        (payload / "TramSimAngers2027.exe").write_bytes(b"not-executed-test-fixture")
        (payload / "TramSimAngers2027.pck").write_bytes(b"test-fixture-pack")
        ns = {"w": installer.NS}
        for arch in ("x64", "arm64"):
            tree = installer.generate(payload, arch, "0.13.2")
            package = tree.getroot().find("w:Package", ns)
            self.assertEqual(package.get("Scope"), "perUser")
            original_upgrade = str(uuid.uuid5(uuid.UUID(edition.MSI_NAMESPACE), "upgrade/" + arch)).upper()
            self.assertNotEqual(package.get("UpgradeCode"), original_upgrade)
            registry = tree.findall(".//w:RegistryValue", ns)
            self.assertTrue(all("TramSimAngers2027" in row.get("Key") for row in registry))
            self.assertTrue(all(row.get("Root") == "HKCU" for row in registry))
            files = tree.findall(".//w:File", ns)
            self.assertEqual({row.get("Name") for row in files}, {"TramSimAngers2027.exe", "TramSimAngers2027.pck"})
            self.assertTrue(all(row.get("Bitness") == "always64" for row in tree.findall(".//w:Component", ns)))

            native = installer.generate(payload, arch, "0.13.2", launch_on_finish=True)
            game = native.find('.//w:File[@Id="TramSimExe"]', ns)
            self.assertEqual(game.get("Name"), "TramSimAngers2027.exe")
            shortcut = native.find('.//w:Shortcut[@Id="StartShortcut"]', ns)
            self.assertEqual(shortcut.get("Name"), f"TramSim Angers 2027 ({arch.upper()})")
            self.assertEqual(shortcut.get("Target"), "[INSTALLDIR]TramSimAngers2027.exe")
            self.assertEqual(shortcut.get("WorkingDirectory"), "INSTALLDIR")
            checkbox = native.find('.//w:Control[@Type="CheckBox"]', ns)
            self.assertEqual(checkbox.get("Text"), "Lancer TramSim Angers 2027")

    def test_source_files_and_import_sidecars_are_preserved(self):
        for path, digest in self.originals.items():
            self.assertEqual(edition.sha256(ROOT / path), digest, path)
        original = ROOT / "tram_parts/extremites/angers_x05/end_a_lod1.glb.import"
        copy = self.pc / original.relative_to(ROOT)
        self.assertTrue(copy.is_file())
        self.assertNotEqual(original.stat().st_ino, copy.stat().st_ino)
        self.assertEqual(original.read_bytes(), copy.read_bytes())

    def test_corruption_and_reuse_are_rejected(self):
        path = self.mobile / "data/index.json"
        original = path.read_text()
        try:
            edition.atomic_text(path, original + " ")
            with self.assertRaisesRegex(ValueError, "Changed staging file"):
                edition.validate(self.mobile)
        finally:
            edition.atomic_text(path, original)
        with self.assertRaisesRegex(ValueError, "already exists"):
            edition.stage(ROOT, self.pc, "pc")

    def test_paths_and_nonlocal_glb_dependencies_are_rejected(self):
        for path in ("../secret", "/etc/passwd", "res://../../secret", "a\\b"):
            with self.assertRaises(ValueError):
                edition.safe_relative(path)
        with self.assertRaises(ValueError):
            edition.stage(ROOT, ROOT, "pc")
        with self.assertRaises(ValueError):
            edition.windows_support(ROOT, ROOT)


if __name__ == "__main__":
    unittest.main()
