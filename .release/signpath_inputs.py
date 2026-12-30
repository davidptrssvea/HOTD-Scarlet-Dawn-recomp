"""Rebuild the two PE inputs and stage only first-party files for SignPath review."""
from pathlib import Path
import argparse
import os
import re
import runpy
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
PRODUCT = "Scarlet Dawn PC Local Builder"


def run(*args, cwd):
    result = subprocess.run(args, cwd=cwd, capture_output=True,
                            creationflags=subprocess.CREATE_NO_WINDOW)
    if result.returncode:
        raise RuntimeError((result.stdout + result.stderr).decode(errors="replace"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mingw", type=Path, required=True, help="MinGW-w64 x64 bin directory")
    args = parser.parse_args()
    tools = args.mingw.resolve()
    os.environ["PATH"] = str(tools) + os.pathsep + os.environ["PATH"]
    tag = (ROOT / "scarlet-version.txt").read_text().strip()
    if not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
        raise ValueError(tag)
    version = tag[1:] + ".0"
    out = ROOT / "dist/signpath-inputs"
    out.parent.mkdir(exist_ok=True)
    if out.exists():
        raise FileExistsError(out)
    with TemporaryDirectory(dir=out.parent) as temp:
        stage = Path(temp)
        for name in ("Launcher.cs", "scarlet-version.txt", "scarlet-lightgun.c", "scarlet-reticle.h",
                     ".release/build-launcher.ps1", "scarlet-menu.ps1", "scarlet-update.ps1",
                     "scarlet-settings.ps1", "setup.ps1"):
            dest = stage / name
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(ROOT / name, dest)
        finder = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
        vs = subprocess.check_output([finder, "-latest", "-products", "*", "-requires",
            "Microsoft.Component.MSBuild", "-property", "installationPath"], text=True).strip()
        compiler = Path(vs) / "MSBuild/Current/Bin/Roslyn/csc.exe"
        run("pwsh.exe", "-NoProfile", "-NonInteractive", "-File", stage / ".release/build-launcher.ps1",
            "-Compiler", compiler, cwd=stage)
        resource = f'''1 VERSIONINFO
FILEVERSION {version.replace(".", ",")}
PRODUCTVERSION {version.replace(".", ",")}
FILEOS 0x40004
FILETYPE 2
BEGIN
 BLOCK "StringFileInfo"
 BEGIN
  BLOCK "040904b0"
  BEGIN
   VALUE "ProductName", "{PRODUCT}\\0"
   VALUE "ProductVersion", "{version}\\0"
   VALUE "FileVersion", "{version}\\0"
   VALUE "OriginalFilename", "ScarletLightgun.dll\\0"
  END
 END
 BLOCK "VarFileInfo"
 BEGIN
  VALUE "Translation", 0x409, 1200
 END
END
'''
        (stage / "version.rc").write_text(resource, encoding="ascii")
        run(tools / "windres.exe", "version.rc", "-O", "coff", "-o", "version.o", cwd=stage)
        run(tools / "gcc.exe", "-m64", "-shared", "-O2", "-static-libgcc", "-s", "scarlet-lightgun.c",
            "version.o", "-o", "ScarletLightgun.dll", "-lcomctl32", "-lgdi32", "-lxinput9_1_0", cwd=stage)
        run("pwsh.exe", "-NoProfile", "-NonInteractive", "-Command",
            "$ErrorActionPreference='Stop'; foreach($n in 'Play Scarlet Dawn.exe','ScarletLightgun.dll') {"
            "$v=(Get-Item -LiteralPath $n).VersionInfo;"
            f"if ($v.ProductName -cne '{PRODUCT}' -or $v.ProductVersion -cne '{version}') "
            "{throw ('Unexpected product metadata for '+$n)}}", cwd=stage)
        module = runpy.run_path(str(ROOT / ".github/no-artwork/no_artwork.py"))
        candidate = stage / "inputs"
        candidate.mkdir()
        for name in ("Play Scarlet Dawn.exe", "ScarletLightgun.dll", "setup.ps1", "scarlet-settings.ps1"):
            shutil.copyfile(stage / name, candidate / name)
        for variant in ("Standard", "No-Artwork"):
            folder = candidate / variant
            folder.mkdir()
            for name in ("scarlet-menu.ps1", "scarlet-update.ps1"):
                data = (stage / name).read_bytes()
                if variant == "No-Artwork":
                    data = module["scarlet_script"](name, data)
                (folder / name).write_bytes(data)
        candidate.rename(out)
    print("Unsigned review inputs:", out)


if __name__ == "__main__":
    main()
