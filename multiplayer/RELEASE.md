**Windows x64 • Experimental two-player online co-op • Separate download**

**P2 now gets stereo game audio. Install Beta 02 on both PCs.** Beta 01 cannot join a Beta 02 session.

- P1 can turn off **Host shares game audio** before opening a room. Sharing is enabled by default.
- P2 can adjust **P2 volume** in the launcher at any time. It starts at 70%. Set it to zero to mute the guest.
- The host uses [Windows process loopback](https://learn.microsoft.com/en-us/samples/microsoft/windows-classic-samples/applicationloopbackaudio-sample/) to capture only the game process and its children. This requires Windows build 20348 or later, including Windows 11. If unsupported, the session continues with video only. There is no microphone or desktop audio fallback.
- Stereo audio uses Opus at 48 kHz with a 96 kb/s target. Separate Iroh datagrams keep lost sound packets from blocking controls or video. Audio and video timing may differ on slower networks.

P1 still runs one game. Both players share enemy encounters, hits, damage, individual scores and random events. P2 sends gun input and receives a compressed 960 x 540 view.

### How to play

1. Both players need their own supported **Scarlet Dawn (2018) Export** installation. Run the [stable launcher](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases/tag/v1.0.28) once with lightgun controls, then close it.
2. Both players download **ScarletDawn-Online-v1.0.28-beta.2.zip** below. Extract into a separate folder. Open **Scarlet Dawn Online.exe** and select the installed folder containing **Play Scarlet Dawn.exe**.
3. P1 selects **Host & share game**. Allow several minutes for a temporary copy. **16 GiB free on the Windows temporary drive** and a Direct3D 11 hardware GPU are required on the host.
4. P1 uses **Copy invite** and sends the code privately to a trusted friend. P2 copies the code and selects **Paste & join** within 10 minutes.
5. Click in the game view. Press **Enter** for P1, then **Enter** on P2's PC. Aim with the mouse. Left fires, right changes weapon and middle reloads. P2 can press **F11** for fullscreen.

This preview uses a fresh Free Play profile. Ending the session or disconnecting closes the shared game and discards online progress. The stable launcher stays separate. No game files are included.

Iroh uses relays and can connect directly, which may expose your IP address to the other player. Keep invitations private. Video can use substantial bandwidth.

### Test coverage and feedback

The automated checks used distinct stereo test tones over Iroh and muted game playback. Listening tests on separate PCs are still needed. Tested with both interfaces on one Windows PC, including Stage 0 enemy activation, damage events, input from both players, matching transmitted and received video frames, and disconnect cleanup. Protocol tests include simulated latency and a temporary interruption. Full campaigns, physical lightguns and separate home networks still need testing.

[Setup and troubleshooting](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/blob/mp-v1.0.28-beta.2/multiplayer/README.md) · [Report a problem](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/issues)

Please include Windows versions, GPUs, Direct/Relay status, latency, the audio status shown on both PCs and the last working scene. Leave out the invitation, personal details and game data.
