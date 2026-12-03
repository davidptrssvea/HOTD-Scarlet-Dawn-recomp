# Scarlet Dawn Proton preview

Download and extract [ScarletDawn-Proton-proton-preview.2.zip](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases/tag/proton-preview.2). The launcher uses Python 3.11 or newer and [umu-launcher](https://github.com/Open-Wine-Components/umu-launcher) to run the Windows game with Proton. Use an extracted copy of the supported Scarlet Dawn Export game.

For the community-reported USB lightgun setup, see the [Steam Deck lightgun guide](STEAM-DECK-LIGHTGUN.md).

## Required arcade dump

Use the extracted **Scarlet Dawn (2018) Export** build. Point `--dump` at the `WindowsNoEditor` directory and keep the game’s original folder structure intact. These are the paths to check before running the launcher.

```text
WindowsNoEditor/
├── Engine/
│   └── Binaries/
└── Hodzero/
    ├── Binaries/
    │   └── Win64/
    │       └── Hodzero-Win64-Shipping.exe
    └── Content/
        ├── Hodzero_V1/
        │   └── ADX/
        │       └── NewProject.acf
        └── Paks/
            └── Hodzero-WindowsNoEditor.pak
```

Use the original Shipping executable. The launcher checks its SHA-256, the size of the PAK, and the ACF checksum. It prepares the input and audio patches locally. [Supported Scarlet Dawn executable checksum](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/blob/proton-preview.2/scarlet-aim-patch.json)

## Find the Proton launcher

`scarlet-proton.py` stays in the extracted Proton preview folder, `$HOME/Downloads/Scarlet Dawn Proton` in these examples. `$HOME/Games/Scarlet Dawn` is the game installation folder in this example. The `.cmd` files are Windows launchers.

```sh
cd "$HOME/Downloads/Scarlet Dawn Proton"
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" --dump "/path/to/WindowsNoEditor"
```

Run the same command without `--dump` next time. You can also point it at an existing builder installation with a `Game` and `Local` folder. The starter prepares the verified executable, input and sound patches locally, then launches through Proton. Use `--prepare-only` to prepare or validate the installation without starting the game.

## Right-click reload in Mouse mode

With `MouseRightClickReload=true`, a right-click delivered to the game reloads Player 1 in Mouse mode. The lightgun or its bridge needs to send a standard right mouse button (`BTN_RIGHT`). Keep using your existing bridge and launch shortcut.

If the shortcut uses preview.1, extract the preview.2 files over the old **Proton starter** files. From the starter folder, run this once using the same game installation path as your shortcut.

```sh
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" --prepare-only --set MouseRightClickReload=true
```

Launch as usual and test the button during gameplay. With `MouseRightClickReload=false`, right-click switches weapons as before. This option is separate from `OffscreenReload` in the dedicated lightgun modes.

## Add the game to Steam

First run the terminal command above once to prepare the installation and confirm the game launches. Then create a file named `Play Scarlet Dawn` inside the game installation folder with the contents below. Adjust both paths if you used different folders.

```sh
#!/bin/sh
exec python3 "$HOME/Downloads/Scarlet Dawn Proton/scarlet-proton.py" "$HOME/Games/Scarlet Dawn"
```

Make the new launcher executable.

```sh
chmod +x "$HOME/Games/Scarlet Dawn/Play Scarlet Dawn"
```

1. In the Steam desktop client on Linux, open **Games → Add a Non-Steam Game to My Library → Browse**.
2. Select `Play Scarlet Dawn` inside your game installation folder. The script has no filename extension. If the file picker filters it out, enter the full path to the script.
3. Click **Add Selected Programs**. Leave **Force the use of a specific Steam Play compatibility tool** unchecked in the shortcut’s **Properties → Compatibility**. The Linux script starts Proton through `umu-launcher`.

If Steam cannot find `umu-run`, use `command -v umu-run` in your terminal and add `--runner "/absolute/path/to/umu-run"` to the `exec` line, using the path that command prints.

[Steam's guide to adding non-Steam games](https://help.steampowered.com/en/faqs/view/4B8B-9697-2338-40EC)

## Controls and settings

The starter reads `Local/Settings.json`. To change settings from the terminal, pass one or more `--set` options.

```sh
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" --set InputMode=Gamepad --set CreditMode=Budget --set CreditBudget=3
```

Credit modes are `FreePlay`, `Manual` and `Budget`. Manual uses **5** on the keyboard or **L3** in Gamepad mode. View / Back or **Esc** opens the pause menu. Change settings between runs using the command line or JSON file. The game writes logs to `Local/Logs` and this starter keeps its default Wine prefix in `Local/ProtonPrefix`. Set `PROTONPATH` to select an installed Proton build for umu.

The preview targets x86-64 Linux. The test environment uses Ubuntu 24.04 under WSL2, umu-launcher 1.4.4, GE-Proton11-16 and DXVK in X11. Project testing on Steam Deck hardware is pending.
