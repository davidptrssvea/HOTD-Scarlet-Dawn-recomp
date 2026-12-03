# Scarlet Dawn on Steam Deck with a USB lightgun

**User-tested setup.** A community tester reported working aim with a **RetroShooter RS4 Reaper** in Steam Deck Desktop Mode, running Scarlet Dawn through Proton. Aim initially failed in both Mouse and RawInput modes, and the cursor was stuck in a corner in RawInput mode. After setting up `evdev`, the cursor moved again. Aim started working after the tester added their direct-pointer bridge.

The tester reported that off-screen reload did not work with their original Mouse-mode setup. Proton preview.2 adds [right-click reload in Mouse mode](PROTON.md#right-click-reload-in-mouse-mode). It uses the right-click event from the existing bridge. The new option, the revised bridge below, Gun4IR and Gaming Mode still need a Steam Deck hardware test.

## Set up Scarlet Dawn in Desktop Mode

1. On the Deck, select **Steam → Power → Switch to Desktop**. Connect and calibrate your lightgun following its own instructions. [Steam Deck Desktop Mode](https://help.steampowered.com/en/faqs/view/671A-4453-E8D2-323C/)
2. Follow the [Proton setup guide](PROTON.md) to extract the preview package and find the required `WindowsNoEditor` folder in your **Scarlet Dawn (2018) Export** dump. Keep the package, dump, and installation in separate folders.
3. If `umu-run` is already available, use its path from `command -v umu-run`. For a portable installation, download the official archive into `Downloads` and extract it once with the commands below. [UMU 1.4.4 portable archive](https://github.com/Open-Wine-Components/umu-launcher/releases/download/1.4.4/umu-launcher-1.4.4-zipapp.tar)

```sh
mkdir -p "$HOME/.local/opt/umu-1.4.4"
tar -xkf "$HOME/Downloads/umu-launcher-1.4.4-zipapp.tar" -C "$HOME/.local/opt/umu-1.4.4"
```

## Try the lightgun in Mouse mode

Run the following in Konsole. Adjust the preview folder, dump, installation, and runner paths to match where you put them. Use a new installation directory if you want to test with a separate set of settings.

```sh
cd "$HOME/Downloads/Scarlet Dawn Proton" &&
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" \
  --dump "$HOME/Downloads/WindowsNoEditor" \
  --runner "$HOME/.local/opt/umu-1.4.4/umu/umu-run" \
  --set InputMode=Mouse \
  --set Display=Windowed \
  --set OffscreenReload=true
```

The settings are saved for this installation. You can omit `--dump` on later runs. UMU may download its runtime on the first launch. Test aim and trigger during a stage. For a gun that sends a right-click from its reload button or off-screen trigger, follow the [Mouse-mode reload steps](PROTON.md#right-click-reload-in-mouse-mode). If aim and buttons work, you can go straight to [adding the game to Steam](#add-the-game-to-steam).

The community tester used a 720p window. If stereo audio preparation fails on a verified Export copy, you can retry with `--set StereoFix=false` to use the original audio. Keep the executable, PAK, and ACF checks in place.

## Optional direct-pointer bridge

Try this if the gun exposes absolute X/Y but Scarlet Dawn fails to track it in Mouse mode. The script reads one input device you specify and forwards its absolute axes and pointer buttons through an ephemeral virtual device. It needs access to the chosen event device and `/dev/uinput`. If access is denied, check your device vendor’s SteamOS setup for device-specific permissions. Run the bridge as your normal desktop user. [Linux input device properties](https://docs.kernel.org/input/event-codes.html#device-properties) · [Python-evdev documentation](https://python-evdev.readthedocs.io/en/stable/install.html#binary-wheels)

The tester's original `evdev` installation and device permission steps are still being confirmed. The example below creates a user-local Python environment for the bridge. If no compatible binary wheel is available for your Python version, this step stops and you can continue testing Mouse mode on its own.

```sh
python3 -m venv "$HOME/.local/share/scarlet-dawn/lightgun-venv" &&
"$HOME/.local/share/scarlet-dawn/lightgun-venv/bin/python" -m pip install --only-binary=:all: evdev-binary
```

Save the following as `~/.local/share/scarlet-dawn/lightgun-bridge.py`.

```python
import argparse
from contextlib import closing
from pathlib import Path
import re

from evdev import InputDevice, UInput, ecodes
from evdev.uinput import UInputError


def bridge(device_path):
    device = Path(device_path).resolve(strict=True)
    if device.parent != Path("/dev/input") or not re.fullmatch(r"event[0-9]+", device.name):
        raise ValueError("Select the lightgun's /dev/input/event device or its symlink.")

    axes = (ecodes.ABS_X, ecodes.ABS_Y)
    pointer_buttons = {
        ecodes.BTN_LEFT, ecodes.BTN_RIGHT, ecodes.BTN_MIDDLE,
        ecodes.BTN_SIDE, ecodes.BTN_EXTRA, ecodes.BTN_TOUCH,
    }
    with closing(InputDevice(str(device))) as source:
        caps = source.capabilities(absinfo=True)
        axis_info = dict(caps.get(ecodes.EV_ABS, []))
        buttons = sorted(pointer_buttons.intersection(caps.get(ecodes.EV_KEY, [])))
        if any(axis not in axis_info or axis_info[axis].max <= axis_info[axis].min
               for axis in axes):
            raise ValueError("This device must expose valid absolute X and Y axes.")
        if ecodes.BTN_LEFT not in buttons and ecodes.BTN_TOUCH not in buttons:
            raise ValueError("Select the lightgun's pointer interface with a trigger button.")

        virtual_caps = {
            ecodes.EV_ABS: [(axis, axis_info[axis]) for axis in axes],
            ecodes.EV_KEY: buttons,
        }
        with UInput(virtual_caps, name="Scarlet Dawn Direct Pointer",
                    bustype=ecodes.BUS_USB, input_props=[ecodes.INPUT_PROP_DIRECT]) as pointer:
            print(f"Bridging {source.name} ({device}). Press Ctrl+C to stop.", flush=True)
            for event in source.read_loop():
                if ((event.type == ecodes.EV_ABS and event.code in axes)
                        or (event.type == ecodes.EV_KEY and event.code in buttons)):
                    pointer.write_event(event)
                elif event.type == ecodes.EV_SYN:
                    if event.code == ecodes.SYN_REPORT:
                        pointer.syn()
                    elif event.code == ecodes.SYN_DROPPED:
                        raise OSError("Input events were lost. Restart the bridge.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Bridge one USB lightgun to a direct pointer.")
    parser.add_argument("device", help="The lightgun's event device or its stable symlink")
    args = parser.parse_args()
    try:
        bridge(args.device)
    except KeyboardInterrupt:
        pass
    except (OSError, UInputError, ValueError) as error:
        parser.exit(1, f"Lightgun bridge: {error}\n")
```

Find the lightgun’s pointer entry using `ls -l /dev/input/by-id/` or `ls -l /dev/input/by-path/`. Replace the example path below with that entry. A stable symlink is preferable because `eventN` numbers can change after reconnecting.

```sh
"$HOME/.local/share/scarlet-dawn/lightgun-venv/bin/python" \
  "$HOME/.local/share/scarlet-dawn/lightgun-bridge.py" \
  "/dev/input/by-id/your-lightgun-event-mouse"
```

Keep that terminal open. Launch Scarlet Dawn separately once the bridge prints `Bridging`. Press **Ctrl+C** in the bridge terminal after you exit the game. If you see duplicate clicks, stop the bridge and retest with the original input setup.

## Add the game to Steam

- Add the `Play Scarlet Dawn` shortcut for your installation using the [Steam setup steps](PROTON.md#add-the-game-to-steam). Include the same `--runner` path in that script if you used a portable UMU.
- In the shortcut’s **Properties → Compatibility**, leave **Force the use of a specific Steam Play compatibility tool** unchecked. In **Properties → Controller**, the community tester selected **Disable Steam Input** for this shortcut.
- Launch from the Desktop Mode Steam client. If you need the bridge, start it first in Konsole.
- For optional fullscreen after aiming works, use KDE’s **Window Rules** and **Detect Window Properties** on the game window. Match Scarlet Dawn’s window class and set **Fullscreen** to **Force Temporarily → Yes** for a test. Keep `Display=Windowed` in Scarlet Dawn so it still starts as in the reported setup. [KDE Window Rules](https://docs.kde.org/stable_kf6/en/kwin/kcontrol/windowspecific/window-specific.html)

The report used the keyboard’s **Left** and **Right** arrows for level and weapon selection. Test the lightgun during gameplay when checking for aiming problems. If you report an issue, include the gun model, SteamOS version, whether you used the bridge, and the error or log from `Local/Logs`.
