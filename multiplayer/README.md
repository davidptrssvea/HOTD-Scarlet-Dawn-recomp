# Scarlet Dawn Online Co-op • Beta 01

Two players share a single game running on P1's Windows PC. The game decides enemy positions, hits, damage, each player's score and random events once. P2 sees a delayed, compressed view of that game. The two players can earn different scores and take different damage.

## Before you start

- Both players need Windows x64, the same beta and their own supported Scarlet Dawn (2018) Export installation. Use [the stable builder](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases/tag/v1.0.28) and launch the game normally once with the lightgun controls enabled. Close the game.
- On both PCs, extract the **entire** online ZIP into a separate folder. Keep the EXE, DLL and _internal folder together. Do not copy the online DLL into the normal game installation.
- P1 needs a Direct3D 11 hardware GPU and **16 GiB free on the Windows temporary drive**. P1 uses a temporary copy and a fresh Free Play profile. Preparing that copy can take several minutes per room. Online progress is discarded at the end.
- Both players need internet access. Video can use substantial upload bandwidth and metered data. Try a wired connection. P2 receives 960 × 540 JPEG video without audio. Sound stays on P1's PC.

## Play with a friend

1. Run **Scarlet Dawn Online.exe** on both PCs. Browse to the installed folder containing **Play Scarlet Dawn.exe** and the **Game** subfolder.
2. P1 selects **Host & share game**. Wait until **Copy invite** becomes available. Send the full code privately to one trusted friend.
3. P2 copies the code and selects **Paste & join** within 10 minutes. The game starts on P1's PC after the connection succeeds. Keep the game visible at its default 1280 × 720 window size.
4. Click inside the game view. P1 presses **Enter** at the title screen, then P2 presses **Enter** to join. Use the mouse to aim, left button to fire, right button to change weapons and middle button to reload. P2 can press **F11** for fullscreen and **Esc** to leave fullscreen.
5. Choose **End session** to finish. Disconnecting either player closes the shared game. Allow time for temporary files to be removed. Create a new room to play again.

## Privacy and troubleshooting

The invitation is a single-session credential. Do not post it or include it in bug reports. It can remain in clipboard history. The launcher uses Iroh with public n0 relays and may connect directly, exposing your IP address to your friend. P1 sends the game render surface only. Anything drawn into the game itself may appear in the video. Desktop capture and microphone audio are not used. P2 sends gun input and frame acknowledgements. No Steam account or manual port forwarding is required by this launcher.

- **Missing files or unsupported build** — select the installed game folder on both PCs. Check that the stable launcher generated Game/Hodzero/Binaries/Win64/Hodzero-Win64-Shipping-ScarletLightgun.exe and that Game/Hodzero/Content/Paks/Hodzero-WindowsNoEditor.pak exists.
- **No video** — restore the host game window. If it stays blank, close the room and retry with default window settings. Minimized windows can time out.
- **Connection ended** — copy a fresh invitation and check that both players use this release. Large delays can affect aim. A stalled connection releases held buttons. Release and press again to resume.
- **Security warning** — stop and report the exact filename, detection and hash. Leave protection enabled.

Report the two Windows versions, GPUs, Direct/Relay status, displayed latency and last working scene in [Issues](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/issues). Omit personal data, invite codes and game files.

## Building the preview

Use the MP tag, 64-bit Python 3.14 with Tk and MinGW-w64 GCC. In a clean virtual environment, from the multiplayer directory, run the following commands. The tests use the network.

```text
python -m pip install iroh==2.0.0 pillow==12.3.0 pyinstaller==6.22.3
python build.py
python test_link.py -v
python -m PyInstaller --noconfirm --clean --onedir --windowed --noupx --name "Scarlet Dawn Online" --collect-binaries iroh online.py
python package.py
```

For maintainers, the packaged EXE accepts `--test-pair <installed-folder>` on a dedicated HOTDSD-QA- desktop only. It runs both interfaces, uses synthetic controls, substitutes an in-memory clipboard and launches one muted game. Test logs go to a new Scarlet-Pair-QA- directory under the temporary directory. The regular launcher does not run this test.
