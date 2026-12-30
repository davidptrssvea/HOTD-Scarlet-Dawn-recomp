# Scarlet Dawn v1.0.31 for Windows

- **Launcher diagnostics (#28)** — If the menu script fails to start, the standalone launcher now reports the failure and saves details in Local/Logs, with a fallback under %LOCALAPPDATA%/Scarlet Dawn/Logs. This helps diagnose a silent exit. It cannot restore quarantined files or resolve every startup failure.
- **Absolute gamepad aim (#29)** — In Settings → Controls, enable Absolute aim independently for each XInput player. Either stick works. Release it to centre the crosshair. This also works in both mouse + gamepad co-op modes. Relative aim remains the default.
- **Coins per credit (#19)** — Select Manual credits and choose 1–4 coins per shared credit. The default is one. Free Play and the fixed credit budget are unchanged.
- Both editions include the native Windows title bar styling from Sveakungen Arcade 0.2.3.

## Updating from v1.0.30

Choose **Updates → Download and install**. If the launcher will not open, extract the matching Local Builder ZIP into a separate folder. Run Setup.cmd and select your existing installation folder containing Game and Local. Keep the same edition to preserve your choice of menu style.

- **ScarletDawn-Local-Builder-v1.0.31.zip** includes the standard artwork.
- **No-Artwork-ScarletDawn-Local-Builder-v1.0.31.zip** is the custom artwork edition.

If Windows Security flags a file, keep it blocked and report the exact filename and detection name in #24. Do not disable protection. See the [verification instructions](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/blob/v1.0.31/README.md) for checksums and GitHub build attestations.

A fresh installation requires your own complete, extracted Scarlet Dawn (2018) Export game data. No game assets are included.
