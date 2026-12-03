# Scarlet Dawn Proton preview

Extract the Proton package. It uses Python 3.11 or newer and [umu-launcher](https://github.com/Open-Wine-Components/umu-launcher) to run the Windows game with Proton. Use an extracted copy of the supported Scarlet Dawn Export game.

```sh
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" --dump "/path/to/WindowsNoEditor"
```

Run the same command without `--dump` next time. You can also point it at an existing builder installation with a `Game` and `Local` folder. The starter prepares the verified executable, input and sound patches locally, then launches through Proton. Use `--prepare-only` to prepare or validate the installation without starting the game.

The starter reads `Local/Settings.json`. To change settings from the terminal, pass one or more `--set` options.

```sh
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" --set InputMode=Gamepad --set CreditMode=Budget --set CreditBudget=3
```

Credit modes are `FreePlay`, `Manual` and `Budget`. Manual uses **5** on the keyboard or **L3** in Gamepad mode. View / Back or **Esc** opens the pause menu. Change settings between runs using the command line or JSON file. The game writes logs to `Local/Logs` and this starter keeps its default Wine prefix in `Local/ProtonPrefix`. Set `PROTONPATH` to select an installed Proton build for umu.

## Right-click reload in Mouse mode

Proton preview.2 adds `MouseRightClickReload`. With this option enabled, a right-click delivered to the game reloads Player 1 in Mouse mode. The lightgun or its bridge needs to send a standard right mouse button (`BTN_RIGHT`). Keep using your existing bridge and launch shortcut.

If your shortcut points to an earlier preview, replace the files in the extracted **Proton starter** folder with the new package. From that folder, run this once using the same installation path as your shortcut.

```sh
python3 scarlet-proton.py "$HOME/Games/Scarlet Dawn" --prepare-only --set MouseRightClickReload=true
```

Then launch as usual and test the button during gameplay. With `MouseRightClickReload=false`, right-click switches weapons as before. This option is separate from `OffscreenReload` in the dedicated lightgun modes.

The preview targets x86-64 Linux. The test environment uses Ubuntu 24.04 under WSL2, umu-launcher 1.4.4, GE-Proton11-16 and DXVK in X11. Steam Deck and physical lightgun coverage are pending.
