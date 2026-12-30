# Privacy policy and removal

This notice covers the project-maintained Scarlet Dawn PC Local Builder and launcher. The original game, optional external front ends and linked websites have their own behavior and policies.

## Before installation

Setup verifies your local arcade files and creates a separate working copy. Input, display and optional audio fixes can change that local copy. Keep the original files separate. The launcher stores preferences, logs and player data in Local. A non-portable installation can record its path in the shared %LOCALAPPDATA%\HOTD4-Launcher\game-library.json file.

## Network use and choices

Opening the game menu normally checks the latest public release on GitHub. To make checks manual, set the environment variable `SVEAKUNGEN_MANUAL_UPDATES` to `1` for the process before opening it. This option applies to builds containing this change. The update button remains available. Downloading an update requires your selection.

Update requests go to GitHub and its download infrastructure. They expose the client IP address, requested release path and normal HTTP headers. The update check does not send game files, profile contents, controller input, artwork or local logs. The project does not operate a separate analytics backend. Read [GitHub’s privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

The library can check other installed titles when you request it. Other projects have their own update behavior. Opening the optional support link takes you to [Ko-fi](https://more.ko-fi.com/privacy). Review logs for personal paths before posting an issue.

## Removing the software

Close setup, the launcher and the game. Back up profiles, saves and custom artwork. Confirm the exact dedicated installation folder before removing it. Keep your original arcade inputs and any unrelated files. If you registered this installation, remove only its Scarlet entry from the shared library after backing up the file. Other games may use the same library. You can also remove the downloaded setup package and its separate extraction folder.

Contact [the maintainer](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/issues) about project behavior. Never include private information or game data in a public report.
