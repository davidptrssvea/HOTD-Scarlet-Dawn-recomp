#!/usr/bin/env python3
"""Prepare and run a local Scarlet Dawn Export installation with Proton via umu."""

import argparse
import base64
from datetime import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib

KIT = Path(__file__).resolve().parent
EXE = "Hodzero/Binaries/Win64/Hodzero-Win64-Shipping.exe"
PAK = "Hodzero/Content/Paks/Hodzero-WindowsNoEditor.pak"
ACF = "Hodzero/Content/Hodzero_V1/ADX/NewProject.acf"
STEREO_PAK = "Hodzero-CodexStereo_P.pak"
LEGACY_STEREO_HASH = "1D3FFBA7E20A81B5551FE8120C05ACE197E274A27A0A9F3F80439EF17FC001F9"
CREDIT_PAK = "Hodzero-CodexCreditSounds_P.pak"
CREDIT_SHA = "9002CEFB02CFA1D61771CA275C5F43FF25095622513714F98BF87EECA221E33C"
INPUT_SECTION = "/Script/Engine.InputSettings"
SECTION = re.compile(r"^\s*\[([^\]]+)\]")
INI_KEY = re.compile(r"^\s*([^;#=]+?)\s*=")

DEFAULTS = {
    "Resolution": "1280x720", "Scale": 75, "Quality": 0, "Display": "Windowed", "VSync": False,
    "StereoFix": True, "InputMode": "Mouse", "Gun1": "auto", "Gun2": "disabled", "BorderWidth": 50,
    "OffscreenReload": True, "MouseRightClickReload": False, "SindenSwitchWeaponOnReload": False,
    "MuteCreditSounds": False,
    "CreditMode": "FreePlay", "CreditBudget": 3, "ReticleStyle": "Original", "ReticleSize": 2,
    "ReticleColor": "White", "GamepadSensitivity": 100, "FrameCap": 60, "MotionBlur": 0,
    "AntiAliasing": -1, "Shadows": -1, "TextureDetail": -1, "TexturePool": -1, "Effects": -1,
    "Occlusion": -1, "Reflections": -1, "VolumetricFog": -1, "Bloom": -1, "DepthOfField": -1,
}
CHOICES = {
    "Resolution": ("960x540", "1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"),
    "Scale": (50, 67, 75, 85, 100), "Quality": range(4), "Display": ("Windowed", "Borderless"),
    "InputMode": ("Mouse", "Sinden", "RawInput", "Gamepad"), "BorderWidth": (0, 25, 50, 75, 100),
    "CreditMode": ("FreePlay", "Manual", "Budget"), "CreditBudget": range(1, 100),
    "ReticleStyle": ("Original", "Off", "Dot", "Cross", "Ring", "RingDot", "OpenCross"),
    "ReticleColor": ("White", "Red", "Green", "Cyan", "Amber"), "ReticleSize": (1, 2, 3),
    "GamepadSensitivity": (50, 75, 100, 125, 150, 175), "FrameCap": (30, 45, 60), "MotionBlur": (0, 3),
    "AntiAliasing": (-1, 0, 2, 4), "Shadows": range(-1, 4), "TextureDetail": range(-1, 4),
    "TexturePool": (-1, 512, 768, 1024, 1536, 2048, 3072, 4096), "Effects": range(-1, 4),
    "Occlusion": (-1, 0, 1, 3), "Reflections": range(-1, 4), "VolumetricFog": (-1, 0, 1),
    "Bloom": (-1, 0, 3, 5), "DepthOfField": range(-1, 3),
}


def sha(data):
    return hashlib.sha256(data).hexdigest().upper()


def file_hash(path):
    if path.is_file():
        with path.open("rb") as stream:
            return hashlib.file_digest(stream, "sha256").hexdigest().upper()
    return None


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write_file(path, data):
    if path.is_symlink():
        raise ValueError(f"Expected a local file, found a symbolic link: {path}")
    if file_hash(path) == sha(data):
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        pending = Path(stream.name)
        try:
            stream.write(data)
            stream.close()
            pending.replace(path)
        finally:
            pending.unlink(missing_ok=True)


def case_path(root, relative):
    for name in Path(relative).parts:
        exact = root / name
        if exact.exists() or not root.is_dir():
            root = exact
            continue
        matches = [p for p in root.iterdir() if p.name.casefold() == name.casefold()]
        if len(matches) > 1:
            raise ValueError(f"Ambiguous game path: {exact}")
        root = matches[0] if matches else exact
    return root


def check_game(game, aim, recipe):
    exe = case_path(game, EXE)
    pak = case_path(game, PAK)
    acf = case_path(game, ACF)
    for path in (exe, pak, acf):
        if not path.is_file() or not path.resolve().is_relative_to(game.resolve()):
            raise ValueError(f"Missing game data or external symbolic link: {path}")
    if file_hash(exe) != aim["SourceSHA256"] or pak.stat().st_size != recipe["PakSize"]:
        raise ValueError("The game copy differs from the supported Scarlet Dawn Export build.")
    if file_hash(acf) not in (recipe["OriginalAcfSHA256"], recipe["StereoAcfSHA256"]):
        raise ValueError("Unsupported NewProject.acf. Use the supported Export dump.")
    return exe, pak, acf


def install_game(root, dump, aim, recipe):
    game = root / "Game"
    if game.exists():
        if game.is_symlink():
            raise ValueError("Game must be a local directory.")
        return check_game(game, aim, recipe)
    if dump is None:
        raise ValueError("Pass --dump with an extracted Scarlet Dawn Export to create the installation.")
    dump = dump.resolve()
    layouts = ("", "Game", "WindowsNoEditor", "HOTDSD/App/Hodzero/WindowsNoEditor",
               "App/Hodzero/WindowsNoEditor", "Hodzero/WindowsNoEditor")
    source = next((p for layout in layouts if (p := case_path(dump, layout)).is_dir()
                   and case_path(p, EXE).is_file() and case_path(p, PAK).is_file()), None)
    if source is None:
        raise ValueError("Could not locate the WindowsNoEditor directory in the extracted Export dump.")
    if root.is_relative_to(source) or source.is_relative_to(root):
        raise ValueError("Choose a separate installation directory outside the extracted dump.")
    check_game(source, aim, recipe)
    with tempfile.TemporaryDirectory(prefix=".scarlet-copy-", dir=root) as directory:
        staged = Path(directory) / "Game"
        print("Copying the local game files...", flush=True)
        for folder in ("Engine/Binaries", "Hodzero/Content/Hodzero_V1"):
            shutil.copytree(case_path(source, folder), staged / folder)
        for relative in (EXE, PAK):
            target = staged / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(case_path(source, relative), target)
        check_game(staged, aim, recipe)
        staged.rename(game)
    return check_game(game, aim, recipe)


def patch_exe(original, label, patch):
    target = original.parent / ("Hodzero-Win64-Shipping-Scarlet" + label + ".exe")
    if file_hash(target) == patch["PatchedSHA256"]:
        return target
    source = original.read_bytes()
    if len(source) != patch["SourceLength"] or sha(source) != patch["SourceSHA256"]:
        raise ValueError(f"The executable does not match the supported input for {label}.")
    output = bytearray(source)
    for edit in patch["Edits"]:
        offset = edit["Offset"]
        before = base64.b64decode(edit["Before"], validate=True)
        after = base64.b64decode(edit["After"], validate=True)
        if len(before) != len(after) or not 0 <= offset <= len(source) - len(before):
            raise ValueError(f"Invalid patch region for {label}.")
        if source[offset:offset + len(before)] != before:
            raise ValueError(f"The original byte sequence differs for {label}.")
        output[offset:offset + len(after)] = after
    output.extend(base64.b64decode(patch["Append"], validate=True))
    if sha(output) != patch["PatchedSHA256"]:
        raise ValueError(f"The generated {label} executable failed verification.")
    write_file(target, output)
    return target


def export_from_pak(stream, chunks, length, expected):
    output = bytearray()
    for offset, size in chunks:
        stream.seek(offset)
        compressed = stream.read(size)
        decoder = zlib.decompressobj()
        output.extend(decoder.decompress(compressed, length + 1 - len(output)))
        if len(compressed) != size or not decoder.eof or len(output) > length:
            raise ValueError("An arcade audio export differs from the supported build.")
    if len(output) != length or sha(output) != expected:
        raise ValueError("An arcade audio export failed byte verification.")
    return output


def make_pak(exports):
    def string(value):
        data = value.encode("utf-8") + b"\0"
        return struct.pack("<i", len(data)) + data

    pak = bytearray()
    index = bytearray(string("../../../") + struct.pack("<i", len(exports)))
    for name, data in exports.items():
        entry = struct.pack("<QQQI20sBI", 0, len(data), len(data), 0, hashlib.sha1(data).digest(), 0, 0)
        index.extend(string(name) + struct.pack("<Q", len(pak)) + entry[8:])
        pak.extend(entry)
        pak.extend(data)
    offset = len(pak)
    pak.extend(index)
    pak.extend(struct.pack("<BIIQQ20s", 0, 0x5A6F12E1, 4, offset, len(index), hashlib.sha1(index).digest()))
    return pak


def verify(data, expected):
    if sha(data) != expected:
        raise ValueError("A generated Scarlet Dawn resource failed verification.")
    return data


def stereo_data(pak, recipe):
    with pak.open("rb") as stream:
        exports = {item["path"]: export_from_pak(stream, item["chunks"], item["length"], item["sha256"])
                   for item in recipe["Exports"]}
    ini_name, _, uexp_name = exports
    uexp = exports[uexp_name]
    offset = recipe["AcfOffset"]
    stereo = verify(uexp[offset:offset + recipe["AcfLength"]], recipe["StereoAcfSHA256"])
    original = bytearray(stereo)
    for address, value in recipe["OriginalAcfEdits"]:
        original[address] = value
    verify(original, recipe["OriginalAcfSHA256"])
    for address, value in recipe["EmbeddedEdits"]:
        uexp[address] = value
    verify(uexp, recipe["EmbeddedSHA256"])
    ini = exports[ini_name].decode("utf-8")
    for key, value in (
        ("OutputsLogAtom=False", "OutputsLogAtom=True"), ("SoundRendererType=5", "SoundRendererType=1"),
        ("+AsrRackConfig=(SoundRendererType=9)", "+AsrRackConfig=(SoundRendererType=1)"),
    ):
        ini = ini.replace(key, value)
    for key, value in (("Hardware2", ""), ("Hardware3", ""), ("WASAPI_BitsPerSample", "16"),
                       ("WASAPI_SamplingRate", "48000"), ("WASAPI_NumChannels", "2")):
        ini = re.sub(rf"(?m)^{key}=[^\r\n]*", f"{key}={value}", ini)
    exports[ini_name] = verify(ini.encode("utf-8"), recipe["IniSHA256"])
    return {"NewProject.original.acf": original, "NewProject.stereo.acf": stereo,
            STEREO_PAK: verify(make_pak(exports), recipe["OutputSHA256"])}


def credit_data(pak):
    items = (
        ("Hodzero/Content/HodZero/Blueprints/GameMode/BPC_StartButton.uexp",
         [(65368137, 1260)], 4933, "AB9C07448970FF62CC18A92AA2491263D88D666FAB614AD6B0D001D526D75133", 2619, -70),
        ("Hodzero/Content/HodZero_v1/Blueprints/GameInstance/BP_HodGameInstance.uexp",
         [(477866073, 15885), (477881958, 5460)], 107765,
         "27E9F4E2700907D3414E727B337C812894C47F5FE278910FE66A467D1FB89A4D", 18824, -429),
    )
    exports = {}
    with pak.open("rb") as stream:
        for name, chunks, length, expected, offset, previous in items:
            data = export_from_pak(stream, chunks, length, expected)
            if data[offset - 1] != 0x20 or struct.unpack_from("<i", data, offset)[0] != previous:
                raise ValueError("Unsupported Start or coin sound export.")
            struct.pack_into("<i", data, offset, 0)
            exports[name] = data
    return verify(make_pak(exports), CREDIT_SHA)


def sync_audio(root, pak, acf, settings, recipe):
    stereo = pak.parent / STEREO_PAK
    credit = pak.parent / CREDIT_PAK
    for path, hashes in (
        (stereo, (recipe["OutputSHA256"], LEGACY_STEREO_HASH)), (credit, (CREDIT_SHA,)),
    ):
        if path.is_symlink() or (path.exists() and file_hash(path) not in hashes):
            raise ValueError(f"Move the unrecognised patch out of the installation: {path}")
    enabled = settings["StereoFix"]
    name = "NewProject.stereo.acf" if enabled else "NewProject.original.acf"
    wanted = recipe["StereoAcfSHA256"] if enabled else recipe["OriginalAcfSHA256"]
    if enabled or file_hash(acf) != wanted:
        audio = root / "Local/Audio"
        expected = {name: wanted, STEREO_PAK: recipe["OutputSHA256"]}
        if any(file_hash(audio / file) != expected[file] for file in expected):
            for file, data in stereo_data(pak, recipe).items():
                write_file(audio / file, data)
        write_file(acf, (audio / name).read_bytes())
        if enabled:
            write_file(stereo, (audio / STEREO_PAK).read_bytes())
    if not enabled:
        stereo.unlink(missing_ok=True)
    if settings["MuteCreditSounds"]:
        if not credit.is_file():
            write_file(credit, credit_data(pak))
    else:
        credit.unlink(missing_ok=True)


def load_settings(path, changes):
    saved = read_json(path) if path.is_file() else {}
    if not isinstance(saved, dict):
        raise ValueError("Settings.json must be a JSON object.")
    for change in changes:
        key, sep, value = change.partition("=")
        if not sep or key not in DEFAULTS:
            raise ValueError(f"Unknown setting: {change}")
        try:
            saved[key] = json.loads(value)
        except json.JSONDecodeError:
            saved[key] = value
    settings = {key: saved.get(key, default) for key, default in DEFAULTS.items()}
    for key, value in settings.items():
        if type(value) is not type(DEFAULTS[key]) or (key in CHOICES and value not in CHOICES[key]):
            raise ValueError(f"Invalid setting {key}: {value!r}")
    guns = (settings["Gun1"], settings["Gun2"])
    if any(not value or len(value) > 1023 or "\0" in value for value in guns):
        raise ValueError("Invalid lightgun device path.")
    if guns[0].casefold() == guns[1].casefold() and guns[0] not in ("auto", "disabled"):
        raise ValueError("Choose different device paths for the two lightguns.")
    if changes or not path.is_file():
        write_file(path, (json.dumps(saved | settings, indent=2) + "\n").encode())
    return settings


def ini_lines(path):
    return path.read_text(encoding="utf-8-sig").splitlines() if path.is_file() else []


def write_ini(path, lines):
    write_file(path, ("\r\n".join(lines) + "\r\n").encode())


def update_ini(path, sections):
    names = {name.casefold(): name for name in sections}
    keys = {name: {key.casefold() for key in values} for name, values in sections.items()}
    seen = set()
    active = None
    output = []

    def put_values(name):
        output.extend(f"{key}={value}" for key, value in sections[name].items() if value is not None)

    for line in ini_lines(path):
        header = SECTION.match(line)
        if header:
            active = names.get(header[1].casefold())
            output.append(line)
            if active is not None and active not in seen:
                put_values(active)
                seen.add(active)
            continue
        key = INI_KEY.match(line)
        if active is None or not key or key[1].casefold() not in keys[active]:
            output.append(line)
    for name in sections:
        if name not in seen:
            output.extend(("", f"[{name}]"))
            put_values(name)
    write_ini(path, output)


def update_input(path):
    bindings = {"P1Start": ("One", "Enter"), "P1GunTrigger": ("LeftMouseButton",),
                "P1GunSelect": ("RightMouseButton",), "P1GunSpecial": ("MiddleMouseButton",)}
    action = re.compile(r'^\s*[+.]?ActionMappings\s*=\s*\(\s*ActionName\s*=\s*"?([A-Za-z0-9_]+)"?\s*,', re.I)
    lines = ini_lines(path)
    existing = set()
    end = None
    active = False
    for index, line in enumerate(lines):
        header = SECTION.match(line)
        if header:
            active = header[1].casefold() == INPUT_SECTION.casefold()
        if active:
            end = index + 1
            if match := action.match(line):
                existing.add(match[1].casefold())
    missing = [f'ActionMappings=(ActionName="{name}",Key={key},bShift=False,bCtrl=False,bAlt=False,bCmd=False)'
               for name, keys in bindings.items() if name.casefold() not in existing for key in keys]
    if not missing:
        return
    if end is None:
        lines.extend(("", f"[{INPUT_SECTION}]"))
        end = len(lines)
    lines[end:end] = missing
    write_ini(path, lines)


def config_files(config, settings):
    s = settings
    width, height = s["Resolution"].split("x")
    quality = s["Quality"]
    display = 2 if s["Display"] == "Windowed" else 1
    frame = s["FrameCap"]
    scale = s["Scale"]
    scalability = {"sg.ResolutionQuality": scale}
    for name in ("ViewDistance", "AntiAliasing", "Shadow", "PostProcess", "Texture", "Effects", "Foliage"):
        scalability[f"sg.{name}Quality"] = quality
    for field, name in (("Shadows", "Shadow"), ("TextureDetail", "Texture"), ("Effects", "Effects")):
        if s[field] >= 0:
            scalability[f"sg.{name}Quality"] = s[field]
    update_ini(config / "GameUserSettings.ini", {
        "ScalabilityGroups": scalability,
        "/Script/Engine.GameUserSettings": {
            "ResolutionSizeX": width, "ResolutionSizeY": height, "LastUserConfirmedResolutionSizeX": width,
            "LastUserConfirmedResolutionSizeY": height, "FullscreenMode": display,
            "LastConfirmedFullscreenMode": display, "bUseVSync": str(s["VSync"]),
            "FrameRateLimit": f"{frame}.000000", "Version": 5,
        },
    })
    system = {
        "r.ScreenPercentage": scale, "t.MaxFPS": frame, "r.VSync": int(s["VSync"]),
        "r.Streaming.PoolSize": s["TexturePool"] if s["TexturePool"] >= 0 else (512, 768, 1024, 1536)[quality],
        "r.PostProcessAAQuality": s["AntiAliasing"] if s["AntiAliasing"] >= 0 else (0, 2, 3, 4)[quality],
        "r.ShadowQuality": (0, 2, 3, 5)[scalability["sg.ShadowQuality"]],
        "r.MotionBlurQuality": s["MotionBlur"],
        "r.DepthOfFieldQuality": s["DepthOfField"] if s["DepthOfField"] >= 0 else (0, 1, 1, 2)[quality],
        "r.AmbientOcclusionLevels": s["Occlusion"] if s["Occlusion"] >= 0 else quality,
        "r.AmbientOcclusionMaxQuality": {0: 0, 1: 60, 3: 100}.get(s["Occlusion"]),
        "r.FullScreenMode": 1 if display == 1 and (s["InputMode"] != "Mouse" or
                                                   s["ReticleStyle"] != "Original") else None,
    }
    for field, key in (("Reflections", "SSR.Quality"), ("VolumetricFog", "VolumetricFog"), ("Bloom", "BloomQuality")):
        system[f"r.{key}"] = s[field] if s[field] >= 0 else None
    stereo = s["StereoFix"]
    update_ini(config / "Engine.ini", {
        "SystemSettings": system, "ConsoleVariables": {"t.MaxFPS": frame, "r.VSync": int(s["VSync"])},
        "Audio": {"Channels": 2 if stereo else None},
        "/Script/CriWareRuntime.CriWarePluginSettings": {
            "WASAPI_NumChannels": 2 if stereo else None, "WASAPI_SamplingRate": 48000 if stereo else None,
            "WASAPI_BitsPerSample": 16 if stereo else None,
        },
    })
    free = str(s["CreditMode"] == "FreePlay").lower()
    update_ini(config / "Game.ini", {"/Script/Hodzero.AppGameInstance": {
        "DebugWithoutAMDaemon": "true", "DebugAMCredit": free, "DebugAMCreditFreePlay": free,
        "DevelopSetting_PlayerGunDevice": 1,
    }})
    update_input(config / "Input.ini")
    return width, height


def wine_path(path):
    if any(char in str(path) for char in ('"', "\\", "\n", "\r")):
        raise ValueError(f"The installation path cannot be passed to Wine: {path}")
    return "Z:" + str(path).replace("/", "\\")


def launch(root, exe, settings, width, height, runner):
    log_dir = root / "Local/Logs"
    log_dir.mkdir(parents=True, exist_ok=True)
    log = log_dir / datetime.now().strftime("Hodzero-Proton-%Y%m%d-%H%M%S-%f.log")
    s = settings
    env = os.environ.copy()
    env.pop("SCARLET_SETTINGS_ROOT", None)
    env.setdefault("GAMEID", "umu-default")
    env.setdefault("WINEPREFIX", str(root / "Local/ProtonPrefix"))
    env.update({f"SCARLET_{key}": str(value) for key, value in {
        "CREDIT_MODE": s["CreditMode"], "CREDIT_BUDGET": s["CreditBudget"],
        "GUN_MODE": s["InputMode"], "GUN_P1": s["Gun1"], "GUN_P2": s["Gun2"],
        "GUN_RELOAD": int(s["OffscreenReload"]), "GAMEPAD_SENSITIVITY": s["GamepadSensitivity"],
        "MOUSE_RIGHT_CLICK_RELOAD": int(s["InputMode"] == "Mouse" and s["MouseRightClickReload"]),
        "GUN_BORDER": s["BorderWidth"] if s["InputMode"] in ("RawInput", "Sinden") else 0,
        "SINDEN_SWITCH_WEAPON_ON_RELOAD": int(s["SindenSwitchWeaponOnReload"] and s["InputMode"] == "Sinden"),
        "RETICLE_STYLE": s["ReticleStyle"], "RETICLE_SIZE": s["ReticleSize"], "RETICLE_COLOR": s["ReticleColor"],
    }.items()})
    args = [runner, str(exe), "-launch=pc", "-NotInstalled", "-unattended", "-nosplash",
            "-windowed" if s["Display"] == "Windowed" else "-fullscreen",
            f"-ResX={width}", f"-ResY={height}",
            f'-UserDir={wine_path(root / "Local/Profile")}', f"-abslog={wine_path(log)}"]
    print(f"Starting Scarlet Dawn through Proton. Game log: {log}", flush=True)
    return subprocess.call(args, cwd=root / "Game", env=env)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installation", type=Path)
    parser.add_argument("--dump", type=Path)
    parser.add_argument("--set", dest="settings", action="append", default=[], metavar="KEY=VALUE")
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--runner", default="umu-run", help="Path to umu-run")
    args = parser.parse_args()
    runner = None if args.prepare_only else shutil.which(args.runner)
    if not args.prepare_only and not runner:
        raise ValueError("umu-run is required to launch through Proton.")
    root = args.installation.resolve()
    wine_path(root)
    local = root / "Local"
    if local.is_symlink():
        raise ValueError("Local must be a local directory.")
    local.mkdir(parents=True, exist_ok=True)
    aim = read_json(KIT / "scarlet-aim-patch.json")
    lightgun = read_json(KIT / "scarlet-lightgun-patch.json")
    recipe = read_json(KIT / "scarlet-stereo-recipe.json")
    dll = verify((KIT / "ScarletLightgun.dll").read_bytes(), lightgun["DllSHA256"])
    with (local / "Run.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Scarlet Dawn is already preparing or running here.") from None
        original, pak, acf = install_game(root, args.dump, aim, recipe)
        settings = load_settings(local / "Settings.json", args.settings)
        exe = patch_exe(patch_exe(original, "Aim", aim), "Lightgun", lightgun)
        write_file(exe.parent / "ScarletLightgun.dll", dll)
        sync_audio(root, pak, acf, settings, recipe)
        width, height = config_files(local / "Profile/Saved/Config/WindowsNoEditor", settings)
        if args.prepare_only:
            print(f"Verified the local Scarlet Dawn installation: {root}", flush=True)
            return 0
        return launch(root, exe, settings, width, height, runner)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, zlib.error) as error:
        sys.exit(f"Scarlet Dawn: {error}")
