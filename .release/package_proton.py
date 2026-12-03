"""Package the PowerShell-free Proton starter and verified local patch recipes."""
import hashlib
import json
from pathlib import Path
import re
import sys
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

root = Path(__file__).resolve().parents[1]
if len(sys.argv) != 2 or not re.fullmatch(r"proton-preview\.[1-9][0-9]*", sys.argv[1]):
    sys.exit("Usage: package_proton.py proton-preview.N")
tag = sys.argv[1]
name = "ScarletDawn-Proton"
paths = ("scarlet-proton.py", "scarlet-aim-patch.json", "scarlet-lightgun-patch.json",
         "ScarletLightgun.dll", "PROTON.md")
config = (root / "scarlet-settings.ps1").read_text()
recipe = re.search(r"\$script:ScarletStereoRecipe=@'\n(\{.*?\})\n'@ \| ConvertFrom-Json", config, re.S)
if recipe is None:
    raise ValueError("The verified Scarlet stereo recipe was not found.")
data = {name: (root / name).read_bytes() for name in paths}
data["scarlet-stereo-recipe.json"] = (json.dumps(json.loads(recipe[1]), indent=2) + "\n").encode()
if hashlib.sha256(data["ScarletLightgun.dll"]).hexdigest().upper() != json.loads(
    data["scarlet-lightgun-patch.json"]
)["DllSHA256"]:
    raise ValueError("The packaged lightgun DLL does not match the executable patch.")
output = root / "dist" / f"{name}-{tag}.zip"
output.parent.mkdir(exist_ok=True)
with ZipFile(output, "w") as archive:
    for path, content in sorted(data.items()):
        info = ZipInfo(f"{name}/{path}", (2026, 12, 1, 0, 0, 0))
        info.external_attr = (0o100755 if path == "scarlet-proton.py" else 0o100644) << 16
        archive.writestr(info, content, compress_type=ZIP_DEFLATED, compresslevel=9)
with ZipFile(output) as archive:
    if archive.testzip() is not None or len(archive.namelist()) != len(data):
        raise ValueError("The Proton archive failed validation.")
print(output)
