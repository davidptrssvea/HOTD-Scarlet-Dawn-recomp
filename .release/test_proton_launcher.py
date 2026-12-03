import base64
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("scarlet_proton", Path(__file__).resolve().parents[1] / "scarlet-proton.py")
scarlet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scarlet)


class ProtonLauncherTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)

    def test_patch_checks_input_and_is_repeatable(self):
        original = self.root / "source.exe"
        original.write_bytes(b"012345")
        encode = lambda data: base64.b64encode(data).decode()
        recipe = {
            "SourceLength": 6, "SourceSHA256": scarlet.sha(b"012345"),
            "PatchedSHA256": scarlet.sha(b"01ab45zz"), "Append": encode(b"zz"),
            "Edits": [{"Offset": 2, "Before": encode(b"23"), "After": encode(b"ab")}],
        }
        exe = scarlet.patch_exe(original, "Test", recipe)
        self.assertEqual(exe.read_bytes(), b"01ab45zz")
        timestamp = exe.stat().st_mtime_ns
        scarlet.patch_exe(original, "Test", recipe)
        self.assertEqual(exe.stat().st_mtime_ns, timestamp)
        self.assertEqual(original.read_bytes(), b"012345")
        recipe["PatchedSHA256"] = scarlet.sha(b"different")
        recipe["Edits"][0]["Before"] = encode(b"xx")
        with self.assertRaisesRegex(ValueError, "original byte sequence"):
            scarlet.patch_exe(original, "Test", recipe)
        self.assertEqual(exe.read_bytes(), b"01ab45zz")

    def test_settings_and_custom_bindings_survive(self):
        settings_file = self.root / "Local/Settings.json"
        settings_file.parent.mkdir()
        settings_file.write_text('{"InputMode":"Gamepad","GamepadSensitivity":125,"Extra":7}')
        settings = scarlet.load_settings(settings_file, ["CreditMode=Budget", "CreditBudget=9"])
        self.assertEqual(settings["GamepadSensitivity"], 125)
        self.assertEqual(json.loads(settings_file.read_text())["Extra"], 7)
        before = settings_file.read_bytes()
        with self.assertRaisesRegex(ValueError, "CreditBudget"):
            scarlet.load_settings(settings_file, ["CreditBudget=true"])
        self.assertEqual(settings_file.read_bytes(), before)

        config = self.root / "Config"
        config.mkdir()
        input_ini = config / "Input.ini"
        input_ini.write_text('[/Script/Engine.InputSettings]\n+ActionMappings=(ActionName="P1Start",Key=F5)\n')
        scarlet.config_files(config, settings)
        self.assertIn("DebugAMCreditFreePlay=false", (config / "Game.ini").read_text())
        self.assertIn('ActionName="P1Start",Key=F5', input_ini.read_text())
        self.assertNotIn('ActionName="P1Start",Key=One', input_ini.read_text())
        self.assertIn('ActionName="P1GunTrigger",Key=LeftMouseButton', input_ini.read_text())
        generation = {path: path.read_bytes() for path in config.iterdir()}
        scarlet.config_files(config, settings)
        self.assertTrue(all(path.read_bytes() == value for path, value in generation.items()))

    def test_wine_arguments_preserve_spaces_and_unicode(self):
        path = Path("/home/qa/Spel åä/Scarlet Dawn/Profile")
        self.assertEqual(scarlet.wine_path(path), r"Z:\home\qa\Spel åä\Scarlet Dawn\Profile")

    def test_right_click_reload_is_opt_in_for_mouse(self):
        (self.root / "Game").mkdir()
        settings_file = self.root / "Local/Settings.json"
        settings_file.parent.mkdir()
        settings_file.write_text('{"InputMode":"Mouse","ReticleStyle":"Dot","Extra":7}')
        variants = [([], "0"), (["MouseRightClickReload=true"], "1"), ([], "1"),
                    (["InputMode=RawInput"], "0"), (["InputMode=Sinden"], "0"),
                    (["InputMode=Gamepad"], "0"), (["InputMode=Mouse"], "1"),
                    (["MouseRightClickReload=false"], "0")]
        for overrides, expected in variants:
            with self.subTest(overrides=overrides):
                settings = scarlet.load_settings(settings_file, overrides)
                with patch.object(scarlet.subprocess, "call", return_value=0) as runner:
                    scarlet.launch(self.root, self.root / "game.exe", settings, "1280", "720", "umu-run")
                self.assertEqual(runner.call_args.kwargs["env"]["SCARLET_MOUSE_RIGHT_CLICK_RELOAD"], expected)
        saved = json.loads(settings_file.read_text())
        self.assertEqual(saved["ReticleStyle"], "Dot")
        self.assertEqual(saved["Extra"], 7)


if __name__ == "__main__":
    unittest.main()
