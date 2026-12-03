# Scarlet Dawn PC v1.0.13

If the stereo sound fix fails, the launcher now shows the cause and offers to start with original audio for that session. For example, an unexpected sound export size no longer blocks startup when the original audio configuration can be restored.

Your saved stereo setting stays enabled so you can retry it after repairing the game data. For repeated errors, turn off **Apply stereo sound fix** in Settings or follow the guide. [Stereo fix troubleshooting](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp#stereo-fix-troubleshooting)

Setup can finish with original audio when stereo generation fails and the original audio configuration is usable. Details are saved in `Local/Logs/ScarletAudio-*.log` when the launcher prepares an original-audio session after a stereo error.

Update through **Updates → Download and install**, then restart the game. For a manual update, extract the new Local Builder ZIP, run **Setup.cmd**, and select your existing installation folder. The package uses your own supported Scarlet Dawn Export game data.
