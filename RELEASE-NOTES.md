# Scarlet Dawn v1.0.30 for Windows

## Local co-op with a mouse and a gamepad

Choose **Settings → Controls → Input mode** and select **P1 Mouse + P2 Gamepad** or **P1 Gamepad + P2 Mouse**. Save and restart the game. P1 joins first.

- **Mouse** — Press **1** for P1 or **2** for P2. Left click fires, right click switches weapons and middle click reloads by default. Your custom buttons and optional R reload follow the mouse player.
- **XInput controller** — Press **Menu / Start** to join. Aim with either stick, fire with **RT / A**, reload with **X / LB** and switch weapons with **Y / RB**. The assigned player keeps the controller slot after a reconnect.

## Windows launcher repair

The launcher was rebuilt from the included C# source after Microsoft Defender flagged the previous executable. It now requests RemoteSigned instead of Bypass for its PowerShell process and reports a missing menu or setup script. This does not change system-wide policy.

Use **Updates → Download and install**. If the previous launcher was quarantined, extract the new ZIP to a separate folder, run **Setup.cmd** and select the existing installation folder containing **Game** and **Local**. Keep the same edition to preserve your artwork preference. Leave antivirus protection enabled. If the new file is flagged, please report the detection name and security intelligence version.

Choose **ScarletDawn-Local-Builder-v1.0.30.zip** for Standard or **No-Artwork-ScarletDawn-Local-Builder-v1.0.30.zip** for the custom artwork edition. A fresh installation requires your own complete, extracted Scarlet Dawn (2018) Export dump. No game assets are included.
