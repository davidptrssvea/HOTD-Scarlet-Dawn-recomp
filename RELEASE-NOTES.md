# Scarlet Dawn PC v1.0.16

- Fixed stereo patch generation for Scarlet Dawn Export dumps whose `NewProject.uexp` contains the original audio routing. The recipe verifies both supported exports and generates the same stereo patch from either one.
- Existing installations keep their settings and saves. The stereo fix uses the game files in your local installation.

## Update

In the standalone launcher, open **Updates** and choose **Download and install**. If the stereo fix is off, enable it in Settings and start the game. If you use RecompLauncher, update the build there and keep your existing `recompdata` folder.

For a manual update, extract `ScarletDawn-Local-Builder-v1.0.16.zip`, run `Setup.cmd`, and select your existing installation. For a fresh install, select your extracted Scarlet Dawn Export dump.
