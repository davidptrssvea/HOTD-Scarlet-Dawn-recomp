"""Verify the staged scripts match both editions and the input allowlist is exact."""
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree

root = Path(__file__).resolve().parents[1]
dist = root / "dist"
inputs = dist / "signpath-inputs"
spec = ElementTree.parse(root / ".release/signpath.xml")
paths = [node.get("path") for node in spec.findall(".//*[@path]")]
actual = [file.relative_to(inputs).as_posix() for file in inputs.rglob("*") if file.is_file()]
if len(paths) != 8 or sorted(paths) != sorted(actual):
    raise ValueError(f"Unexpected SignPath files: {actual}")
version = (root / "scarlet-version.txt").read_text().strip()
for edition, prefix in [("Standard", ""), ("No-Artwork", "No-Artwork-")]:
    with ZipFile(dist / f"{prefix}ScarletDawn-Local-Builder-{version}.zip") as archive:
        for name in paths:
            if not name.endswith(".ps1") or ("/" in name and not name.startswith(edition + "/")):
                continue
            if (inputs / name).read_bytes() != archive.read("ScarletDawn-Local-Builder/" + Path(name).name):
                raise ValueError(name)
        if archive.read("ScarletDawn-Local-Builder/LICENSE") != (root / "LICENSE").read_bytes():
            raise ValueError("MIT license mismatch")
print("Both editions match the staged scripts and include the license.")
