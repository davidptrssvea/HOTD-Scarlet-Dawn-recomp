from pathlib import Path
import hashlib
import json
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

root = Path(__file__).resolve().parent.parent
tag = (root / "scarlet-version.txt").read_text().strip()
name = "ScarletDawn-Local-Builder"
program = (
    "Launcher.cs", "Play Scarlet Dawn.exe", "README.md", "RELEASE-NOTES.md",
    "ScarletLightgun.dll", "build-scarlet-lightgun-patch.py", "scarlet-aim.S",
    "scarlet-aim-patch.json", "scarlet-lightgun-patch.json", "scarlet-lightgun.c",
    "scarlet-menu.ps1", "scarlet-menu.xaml", "scarlet-reticle.h", "scarlet-settings.ps1",
    "scarlet-update.ps1", "scarlet-version.txt",
)
manifest = {
    "format": 1,
    "version": tag,
    "files": [{"path": path, "sha256": hashlib.sha256((root / path).read_bytes()).hexdigest()}
              for path in sorted(program)],
}
manifest_path = root / "package-manifest.json"
manifest_json = json.dumps(manifest, indent=2) + "\n"
if manifest_path.exists() and b"\r\n" in manifest_path.read_bytes():
    manifest_json = manifest_json.replace("\n", "\r\n")
paths = sorted((*program, "LICENSE", "CODE_SIGNING.md", "PRIVACY.md", "DOWNLOAD.md",
                "Setup.cmd", "setup.ps1", "recomplauncher.json", manifest_path.name))


def build(directory):
    output = directory / f"{name}-{tag}.zip"
    output.parent.mkdir(exist_ok=True)
    with ZipFile(output, "w") as archive:
        for path in paths:
            info = ZipInfo(f"{name}/{path}", (2026, 11, 17, 0, 0, 0))
            info.external_attr = 0o100644 << 16
            data = manifest_json.encode("utf-8") if path == manifest_path.name else (root / path).read_bytes()
            archive.writestr(info, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(output) as archive:
        if archive.namelist() != [f"{name}/{path}" for path in paths] or archive.testzip() is not None:
            raise ValueError("The generated release archive failed its integrity check.")
    return output


if __name__ == "__main__":
    manifest_path.write_bytes(manifest_json.encode("utf-8"))
    print(build(root / "dist"))
