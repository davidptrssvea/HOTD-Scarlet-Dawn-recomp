# Scarlet Dawn PC v1.0.14

The built-in stereo fix now finds the required sound resources by name in the Unreal PAK index. It can generate the same stereo patch when a compatible archive uses different offsets, compression or a different overall size.

The launcher verifies the PAK index and checks the SHA-256 of every required sound resource and generated file. If stereo preparation still fails, the launcher can offer original audio for the session when it can restore it safely. [Stereo fix troubleshooting](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp#stereo-fix-troubleshooting)

If you installed the standalone `Hodzero-StereoFix_P.pak` workaround, move that file out of the installation's `Game/Hodzero/Content/Paks` folder before testing the built-in fix. Both patches override the same resources.

Update through **Updates → Download and install**, then restart the game. For a manual update, extract the new Local Builder ZIP, run **Setup.cmd**, and select your existing installation folder. The package uses your own supported Scarlet Dawn Export game data.
