# Scarlet Dawn v1.0.29 for Windows

- **Gamepad (XInput)** now supports independent **Invert Y axis** settings for P1 and P2 under **Settings → Controls**. Both sticks follow the selected direction. Menu navigation is unchanged.
- Choose **Advanced Settings → Chromatic aberration → Off** to disable color fringing. Select **Game default** to remove the override. Restart the game to apply.
- Setup checks for missing or empty `PxFoundation_x64.dll` files before copying a new dump and before installing the staged game.
- Improved Windows cursor hiding for custom and disabled crosshairs. Resume now refreshes its controller reference during scene changes.

The cursor and Resume changes target #23 and #25. Please report any remaining extra crosshair or crash, including the input mode and stage. The exact reported crash has not been reproduced. This update leaves cutscene framing unchanged.

Use **Updates → Download and install** in the launcher, or extract **ScarletDawn-Local-Builder-v1.0.29.zip** and run **Setup.cmd**. For a manual update, select your existing installation folder. A fresh installation requires your own complete, extracted Scarlet Dawn Export arcade dump.

No game assets are included.
