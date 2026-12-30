"""Build both editions from the checkout, then sign and verify their final bytes."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import re
import runpy
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
TARGETS = {"setup.ps1", "scarlet-menu.ps1", "scarlet-settings.ps1", "scarlet-update.ps1",
           "Play Scarlet Dawn.exe", "ScarletLightgun.dll"}


def digest(data):
    return sha256(data).hexdigest()


def refresh(files):
    recipe = "scarlet-lightgun-patch.json"
    old = json.loads(files[recipe])["DllSHA256"].encode("ascii")
    new = digest(files["ScarletLightgun.dll"]).upper().encode("ascii")
    files[recipe] = files[recipe].replace(old, new, 1)
    if json.loads(files[recipe])["DllSHA256"] != new.decode():
        raise ValueError("DLL recipe mismatch")
    manifest = json.loads(files["package-manifest.json"])
    for entry in manifest["files"]:
        entry["sha256"] = digest(files[entry["path"]])
    files["package-manifest.json"] = (json.dumps(manifest, indent=2) + "\n").encode()


def build_pair(destination, sign_and_verify, prefix=""):
    # Always derive No-Artwork first. Its menu and updater differ from Standard.
    package = runpy.run_path(str(ROOT / ".release/package.py"))
    base = package["name"] + "/"
    paths = package["paths"]
    if {n for n in paths if n.lower().endswith((".ps1", ".dll", ".exe"))} != TARGETS:
        raise ValueError("Review signing targets before shipping new code")
    if destination.exists():
        raise FileExistsError(destination)
    destination.parent.mkdir(exist_ok=True, parents=True)
    with TemporaryDirectory(dir=destination.parent) as tmp:
        standard = package["build"](Path(tmp))
        variant = runpy.run_path(str(ROOT / ".github/no-artwork/no_artwork.py"))["build"](standard)
        stage = Path(tmp) / "finished"
        stage.mkdir()
        cache = {}
        sums = {}
        for source in (standard, variant):
            with ZipFile(source) as archive:
                if archive.namelist() != [base + n for n in paths]:
                    raise ValueError("Unexpected package contents")
                files = {n: archive.read(base + n) for n in paths}
            for name in sorted(TARGETS):
                key = (name, digest(files[name]))
                if key not in cache:
                    path = Path(tmp) / name
                    path.write_bytes(files[name])
                    sign_and_verify(path)
                    cache[key] = path.read_bytes()
                    if cache[key] == files[name]:
                        raise ValueError("No signature added to " + name)
                files[name] = cache[key]
            refresh(files)
            output = stage / (prefix + source.name)
            with ZipFile(output, "w", ZIP_DEFLATED, compresslevel=9) as archive:
                for name in paths:
                    archive.writestr(base + name, files[name])
            with ZipFile(output) as archive:
                if archive.testzip() or any(archive.read(base + n) != files[n] for n in paths):
                    raise ValueError("Signed archive integrity check failed")
            sums[output.name] = digest(output.read_bytes())
        checksums = "".join(f"{sums[n]}  {n}\n" for n in sorted(sums))
        (stage / "SHA256SUMS.txt").write_bytes(checksums.encode("ascii"))
        stage.rename(destination)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--signtool", type=Path, required=True)
    parser.add_argument("--thumbprint", required=True, help="Code signing certificate in CurrentUser/My")
    parser.add_argument("--timestamp", required=True, help="RFC 3161 timestamp service URL")
    parser.add_argument("--out", type=Path, required=True, help="New folder for verified artifacts only")
    args = parser.parse_args()
    if not args.signtool.is_absolute() or not args.signtool.is_file():
        parser.error("Provide the absolute path to the Windows SDK signtool.exe")
    if not re.fullmatch("[a-fA-F0-9]{40}", args.thumbprint) or not re.fullmatch(r"https?://\S+", args.timestamp):
        parser.error("Invalid certificate thumbprint or timestamp URL")

    def sign_and_verify(path):
        subprocess.run([args.signtool, "sign", "/sha1", args.thumbprint, "/fd", "SHA256",
                        "/tr", args.timestamp, "/td", "SHA256", path], check=True)
        # A missing timestamp (/tw warning), untrusted chain or invalid signature is fatal.
        subprocess.run([args.signtool, "verify", "/pa", "/tw", path], check=True)

    build_pair(args.out.resolve(), sign_and_verify)
    print("Verified signed packages:", args.out)


if __name__ == "__main__":
    main()
