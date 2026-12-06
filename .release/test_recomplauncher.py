"""Exercise the published entry point with RecompLauncher's Windows environment."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parents[1]


def main():
    dump = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else None
    tag = (ROOT / "scarlet-version.txt").read_text().strip()
    zip_path = ROOT / "dist" / f"ScarletDawn-Local-Builder-{tag}.zip"
    with tempfile.TemporaryDirectory(prefix="Scarlet RecompLauncher ", dir=ROOT.parent) as tmp:
        test = Path(tmp)
        with zipfile.ZipFile(zip_path) as archive:
            archive.extractall(test)
        bundle = test / "ScarletDawn-Local-Builder"
        profile = json.loads((bundle / "recomplauncher.json").read_text(encoding="utf-8"))
        data = bundle / "recompdata"
        env = dict(os.environ, RECOMPLAUNCHER="1", RECOMPLAUNCHER_DATA=str(data))
        env.pop("SCARLET_PREPARE_DUMP", None)
        info = profile["prepare"]
        command = [str(bundle / info["program"][0]), *info["args"]]

        def prepare(source=None):
            run_env = env if source is None else dict(env, SCARLET_PREPARE_DUMP=str(source))
            return subprocess.run(command, cwd=bundle, env=run_env, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, encoding="utf-8", timeout=180)

        bad = prepare(test)
        assert bad.returncode and "wrong-input game " in bad.stdout, bad.stdout
        if dump is None:
            print("PASS wrong dump is reported through the real packaged launcher")
            return

        first = prepare(dump)
        assert first.returncode == 0 and "progress 1 Scarlet Dawn is ready" in first.stdout, first.stdout
        resolve = lambda path: Path(path.replace("{data}", str(data)))
        assert all(resolve(path).is_file() for path in info["done"])
        settings = resolve(profile["config"][0]["file"][0]["path"])
        old = json.loads(settings.read_text(encoding="utf-8"))
        for setting in profile["settings"]:
            for key, raw in setting["choices"][-1]["set"].items():
                try:
                    old[key] = json.loads(raw)
                except json.JSONDecodeError:
                    old[key] = raw
        settings.write_text(json.dumps(old), encoding="utf-8")
        # A fixture in UE4's SaveGames directory tests the intended backup scope.
        saves = resolve(profile["saves"][0])
        saves.mkdir(parents=True, exist_ok=True)
        save = saves / "qa.sav"
        save.write_bytes(b"save backup fixture")
        signature = resolve(info["done"][0])
        signature.unlink()
        second = prepare()
        assert second.returncode == 0 and "progress 1 Scarlet Dawn is ready" in second.stdout, second.stdout
        fast = prepare()
        assert fast.returncode == 0 and "progress 1 Already built" in fast.stdout, fast.stdout
        assert json.loads(settings.read_text(encoding="utf-8")) == old
        assert save.read_bytes() == b"save backup fixture"
        assert not (data / info["program"][0]).exists(), "Program copied into writable data"
        config = data / "Local/Profile/Saved/Config/WindowsNoEditor/GameUserSettings.ini"
        assert "ResolutionSizeX=3840" in config.read_text(encoding="utf-8")
        assert "bUseVSync=True" in config.read_text(encoding="utf-8")
        runtime = data / "Game/Hodzero/Binaries/Win64/ScarletLightgun.dll"
        assert hashlib.sha256(runtime.read_bytes()).digest() == hashlib.sha256((bundle / runtime.name).read_bytes()).digest()
        print("PASS packaged setup from original dump, settings, save preservation and rebuild without dump")


if __name__ == "__main__":
    main()
