# Scarlet Dawn v1.0.32 for Windows

- **Linear gamepad aim (#29)** is available separately for each XInput player, including both mouse and gamepad co-op modes. Open Settings > Controls and enable Absolute aim, then Linear aim for the gamepad player. Each axis follows stick position directly without a launcher deadzone. The original mapping stays available and all existing aim choices are preserved.
- **Startup diagnostics (#28, #32)** now distinguish common PowerShell security errors from other access failures. The dialog shows more of the message and points to the log. When reporting an error, include the FullyQualifiedErrorId and remove private paths.

Linear aim can expose stick drift. A circular stick gate can limit corner reach. Turn Linear aim off if you prefer the original corner mapping. Testing used simulated XInput in both co-op player orders.

## Updating from v1.0.31

Choose **Updates > Download and install**. For a manual update, extract the matching Local Builder ZIP into a separate folder. Run Setup.cmd and select your existing installation containing Game and Local.

- **ScarletDawn-Local-Builder-v1.0.32.zip** includes the standard artwork.
- **No-Artwork-ScarletDawn-Local-Builder-v1.0.32.zip** is the custom artwork edition.

**Signing status** - This release is unsigned. Windows may still block Internet-marked scripts. Keep security protections enabled and leave flagged files blocked. See the [verification guide](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/blob/v1.0.32/DOWNLOAD.md).

A new installation requires your own complete, extracted Scarlet Dawn (2018) Export game data. No game assets are included.
