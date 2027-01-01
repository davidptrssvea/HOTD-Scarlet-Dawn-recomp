# The House of the Dead · Scarlet Dawn PC

[Downloads](DOWNLOAD.md) · [Code signing policy](CODE_SIGNING.md) · [Privacy and removal](PRIVACY.md) · [MIT license for original code](LICENSE)

This independent project is preparing an application to SignPath Foundation. Releases remain unsigned unless the release notes explicitly identify signed files. Setup builds a private, modified game copy from your own files. The menu checks GitHub for updates at startup. See the privacy notice for the manual-only option.

## Verifying Windows downloads

Microsoft Defender SmartScreen may warn about a new or unsigned build. Download from [this project's Releases](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases). In PowerShell, run `Get-FileHash .\YOUR-FILE -Algorithm SHA256` with the actual filename and compare it with the matching SHA-256 entry. If it differs, do not run the file.

For files with a GitHub build attestation, use `gh attestation verify .\YOUR-FILE -R davidptrssvea/HOTD-Scarlet-Dawn-recomp` and check the reported workflow and revision. Older releases may have checksums only. Neither check is a Windows publisher signature or a guarantee of safety.

## Support the project

Enjoying Scarlet Dawn? If you'd like to help me keep testing cabinet setups and improving controller support, you can [buy me a coffee on Ko-fi](https://ko-fi.com/sveakungen). Contributions are optional. Thanks for playing and sharing your feedback!

## Installera

1. Hämta **ScarletDawn-Local-Builder** som ZIP från [GitHub Releases](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases/latest) och packa upp.
2. Kör **Setup.cmd** och välj din egen uppackade **Scarlet Dawn (2018) Export**. Du kan välja dumpens huvudmapp eller **WindowsNoEditor**.
3. Öppna **ScarletDawn-PC → Play Scarlet Dawn.exe** när installationen är klar.

Du behöver Windows 10 eller 11 (64 bitar) och plats för en lokal kopia av spelet. Paketet innehåller startaren och kompatibilitetskod. Setup använder den befintliga Windows-versionen av spelet direkt, utan TeknoParrot eller JVSCD. Den stödda spelbinären har SHA-256 `0FDB745DBEA0E26521B1A624D9C289079B713EADE4842360CA36576E7C1E5AC0`.

Du kan också ange **-DumpPath** och **-InstallDir** till **setup.ps1**. Om den stödda spelkopian redan finns under **Game** i målmappen kan Setup installera programfilerna där.

## Launcher repair and build

If the launcher is missing, extract the current release to a separate folder. Run **Setup.cmd** and select your existing installation folder containing **Game** and **Local**. Keep the same Standard or No-Artwork edition. Leave antivirus protection enabled. If Windows reports a detection on the new package, stop and report the file name, SHA-256, detection name and security intelligence version.

To build the Windows launcher from the published source, run `.\.release\build-launcher.ps1` in a Visual Studio 2022 Developer PowerShell with the .NET Framework targeting tools. The launcher starts the adjacent menu or setup script using the system Windows PowerShell with RemoteSigned for that process.

## Spelbibliotek

Öppna **Game Library** i huvudmenyn för att välja mellan installerade exemplar av HOTD4, HOTD4 Special, HOTD EX och Scarlet Dawn. **Play** startar spelet med sparade inställningar, **Settings** öppnar spelets inställningar och **Menu** öppnar spelets vanliga startmeny. Använd **Locate installed game...** om en befintlig installation saknas.

## Uppdateringar

**Updates** i huvudmenyn visar installerad version och senaste ändringar från GitHub. Välj **Download and install** om en nyare version finns. Startaren verifierar ZIP-filen innan den byter programfiler och öppnar menyn igen. **Game** och **Local** med inställningar, profiler och lokala ljudfiler finns kvar efter uppdateringen.

## Attract-Mode and other frontends

These instructions are for an installed copy of [Scarlet Dawn](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases/latest). Open the regular launcher once to choose and save your controls. Both methods below apply those saved settings and load the input patch when starting the game.

### Quick launch

Set your frontend's executable to `Play Scarlet Dawn.exe` in the installation folder and its arguments to `--no-launcher`. This starts the game automatically. The launcher can reappear when you quit.

### Attract-Mode setup

Use the wrapper below to start the game without showing the launcher and keep Attract-Mode waiting until the game exits. Save it as `ScarletDawn-Frontend.ps1` in your installed game folder alongside `Play Scarlet Dawn.exe` and `scarlet-settings.ps1`.

```powershell
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scarlet-settings.ps1')

$lock = [IO.File]::Open((Join-Path $PSScriptRoot 'Local\Run.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
try {
    $launch = New-ScarletStartInfo $PSScriptRoot (Get-ScarletSettings $PSScriptRoot)
    if ($launch.AudioWarning) { Write-Warning "$($launch.AudioWarning) Starting with original audio. Details: $($launch.AudioLog)" }
    $game = [Diagnostics.Process]::Start($launch.Process)
    $game.WaitForExit()
    $code = $game.ExitCode
} finally {
    if ($game) { $game.Dispose() }
    $lock.Dispose()
}
exit $code
```

In Attract-Mode, create a dedicated Scarlet Dawn entry under **Configure → Emulators** and set these fields. Replace the example paths with your own paths.

| Field | Example value |
| --- | --- |
| Executable | `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` |
| Command Arguments | `-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "D:\Games\Scarlet Dawn\ScarletDawn-Frontend.ps1"` |
| Working Directory | `D:\Games\Scarlet Dawn` |

### Troubleshooting startup

If the game closes immediately or returns to Attract-Mode before starting, open PowerShell first and run the wrapper there. Replace the example path with your installation path. Check that `ScarletDawn-Frontend.ps1` is saved beside `Play Scarlet Dawn.exe`. This command keeps the error output visible in your open PowerShell window.

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "D:\Games\Scarlet Dawn\ScarletDawn-Frontend.ps1"
"Exit code: $LASTEXITCODE"
```

When reporting the problem, include your Scarlet Dawn builder version, any error text and the exit code. If a new `Hodzero-*.log` appeared in `Local\Logs` inside your installation folder, include the last few lines from it.

## RecompLauncher on Windows

The Windows Local Builder ZIP includes a RecompLauncher manifest. In RecompLauncher, use **Easy Setup** and select your own extracted Scarlet Dawn Export dump. Select the folder containing `Hodzero` or its extracted dump parent. Setup validates the game and prepares a local copy. The ZIP contains only the launcher and its compatibility code.

Use **Play** in RecompLauncher to start the game. Its **Game Settings** tab controls resolution, display mode, render scale, graphics quality, V-Sync, stereo audio, input mode and off-screen reload. The game's pause menu still offers the advanced settings. RecompLauncher manages updates and backs up `Settings.json` and any files the game creates under `recompdata/Local/Profile/Saved/SaveGames`. Keep the `recompdata` folder when moving a managed installation.

To add the game from a release ZIP, extract it, open **Settings → Developers** in RecompLauncher and enable **Developer tools**. Choose **Add a build** and select the extracted folder containing `recomplauncher.json` and `Play Scarlet Dawn.exe`.

## Grafik

- **Performance** använder utmatning i 1280 × 720, 75 % renderingsskala och låg grafikkvalitet. Spelets logg visar en intern 3D-upplösning på 960 × 540 och en texturpool på 512 MB.
- **Balanced** använder 1600 × 900, 85 % renderingsskala och medelkvalitet.
- **Quality** använder 1920 × 1080, 100 % renderingsskala och högsta kvalitet.

Upplösning, renderingsskala, kvalitet, fönsterläge och VSync kan också väljas var för sig. Inställningarna används nästa gång du startar spelet.

### CRT

Välj **640 × 480** eller **800 × 600** och **Borderless** i Scarlet Dawn. Använd samma upplösning i Windows eller ditt CRT-verktyg när du spelar på en CRT. Under **CRT image** behåller **Fit** 16:9-proportionerna med svarta fält över och under. **Stretch** fyller största möjliga 4:3-yta på den aktuella skärmen. På en bredare skärm blir det svarta fält på sidorna. Valet gäller nästa gång spelet startas.

### Advanced Settings

Choose **Chromatic aberration → Off** in **Settings → Advanced Settings** to disable color fringing. Select **Game default** to remove the override. Restart the game to apply changes.

Öppna **Settings → Advanced Settings** för att finjustera grafiken. Fältet **Preset** följer den valda grafikkvaliteten. **Reset to preset values** återställer avancerade val. Ändringarna gäller nästa gång du startar spelet.

- **Frame rate limit** har 30, 45, 60 (standard), 90, 120, 144 FPS och Unlimited (experimentellt). Prova 144 FPS för låg fördröjning. Unlimited stänger av motorns bildutjämning. V-Sync kan fortfarande begränsa bildfrekvensen. Upplösning och renderingsskala finns på huvudsidan för grafik.
- **Dynamic shadows**, **Volumetric fog** och **Screen-space reflections** påverkar GPU-belastningen i scener som använder effekterna.
- **Texture detail** styr texturernas detaljnivå. **Texture pool** styr Unreal Engines budget för strömmade texturer.
- **Anti-aliasing**, **Ambient occlusion**, **Effects quality**, **Bloom**, **Depth of field** och **Motion blur** kan justeras var för sig.

## Ljud

**Apply stereo sound fix** skapar nu den kompletta stereopatchen lokalt från din egen stödda originaldump eller den installerade spelkopian under **Game**. Du behöver inte hämta en separat patch eller leta efter extra ACF-filer. Setup och startaren extraherar de verifierade originalresurserna ur spelets PAK, tillämpar ljudroutingändringarna och sparar resultaten i **Local/Audio**. Alla källresurser och resultat kontrolleras med SHA-256 innan de används. Originaldumpen ändras inte.

När fixen aktiveras används tvåkanalig CRI/WASAPI med datorns standardenhet för ljud. När den stängs av återställs den verifierade originalkonfigurationen och vår hanterade stereo-PAK tas bort ur spelkopians Paks-mapp. Äldre verifierade patchar stöds och ersätts automatiskt av den portabla varianten när originalresurserna finns tillgängliga. Okända patchvarianter avvisas. Valet tillämpas nästa gång spelet startas. Inga spel- eller ljudassets följer med paketet eller laddas ned.

### Stereo fix: missing ACF files

Update the launcher, keep **Apply stereo sound fix** enabled, and start the game again. The launcher now generates the complete verified stereo patch and both ACF variants from your existing **Game** data. You do not need any additional downloads or prepatched ACF files. If the original game data is missing or unsupported, rerun **Setup.cmd** with your own supported Scarlet Dawn Export dump and select your existing installation folder. Your saved settings are retained.

### Stereo fix troubleshooting

Update to v1.0.14 or later first. The stereo fix now locates its source files by name inside `Hodzero-WindowsNoEditor.pak` and verifies their contents. An **“Unexpected size for the arcade sound export”** or **SHA-256 verification** error identifies a resource that differs from the supported contents.

1. On v1.0.13 or later, choose **Yes** when the launcher offers to start with original audio. This applies to the current session. Turn off **Apply stereo sound fix** in Settings if you want to use original audio by default. Stereo errors that can fall back to original audio are logged to `Local\Logs\ScarletAudio-*.log`.
2. To retry the fix, extract the [latest Windows Local Builder](https://github.com/davidptrssvea/HOTD-Scarlet-Dawn-recomp/releases/latest). Open PowerShell in the extracted builder folder and run the command below. Replace `-DumpPath` with the path to your original, unmodified **Scarlet Dawn (2018) Export** dump or its `WindowsNoEditor` folder. Use your existing installation for `-InstallDir` to keep your settings and saves.

   ```powershell
   .\Setup.cmd -DumpPath "D:\Dumps\Scarlet Dawn\WindowsNoEditor" -InstallDir "D:\Games\ScarletDawn-PC"
   ```

3. If you have the older standalone `Hodzero-StereoFix_P.pak`, move it out of the installation's `Game/Hodzero/Content/Paks` folder. Then turn **Apply stereo sound fix** back on, save, and launch the game.

If the error persists, share your launcher version, the full error, the original audio symptom, and the size or SHA-256 of `Hodzero\Content\Paks\Hodzero-WindowsNoEditor.pak` from the original dump. The reference archive is **7,847,593,660 bytes**. Compatibility depends on the verified contents of the required resources.

## Spelstyrning

- Tryck **1** eller **Enter** för att starta som spelare 1.
- Sikta med musen och skjut med vänster musknapp. Som standard växlar höger musknapp vapen. Under **Settings → Controls → Mouse** kan du välja **Reload** på höger musknapp, **Switch weapon** på mittenknappen och aktivera **Press R to reload**. Ändringarna gäller nästa gång spelet startas. **Game default** använder spelets befintliga bindningar.
- **Mouse bindings:** In **Settings → Controls**, select **Mouse**. Set **Right mouse button** to **Reload** and **Middle mouse button** to **Switch weapon**. Enable **Press R to reload** for keyboard reload. Save and restart the game. Lightgun settings are independent.
- **Local co-op with a mouse and one XInput controller:** In **Settings → Controls → Input mode**, select **P1 Mouse + P2 Gamepad** or **P1 Gamepad + P2 Mouse**, save and restart. Have P1 join first. Press **1** for the P1 mouse or **2** for the P2 mouse. The controller joins with **Menu / Start**. The first available controller is assigned to the selected gamepad player.
- The mouse defaults to left click to fire, right click to switch weapons and middle click to reload. Custom mouse bindings and optional **R** reload follow the mouse player. On the controller, aim with either stick, fire with **RT / A**, reload with **X / LB** and switch with **Y / RB**. **Esc** or **View / Back** pauses for both players.
- **Input Test** visar pekarrörelser och knapptryck i Windows. En ljuspistol i musläge använder samma pekaringång. Fysisk kalibrering återstår.

Menyerna räknar om pekarens position till den plats rutorna använder i sitt UI. Startaren skapar en verifierad, lokalt korrigerad spelkopia för detta. Den tidigare ljudpatchen kan fortfarande väljas i menyn.

Startaren fyller i saknade standardbindningar i **Local/Profile/Saved/Config/WindowsNoEditor/Input.ini** och behåller befintliga bindningar.

### Sikten

Under **Settings → Controls → Crosshair** kan du välja Original, Off, Dot, Cross, Ring, Ring + dot eller Open cross. De egna siktena stöder tre storlekar och fem färger. Vid tvåspelarläge får spelare 2 automatiskt en kontrasterande färg. Siktet följer musen eller den tilldelade ljuspistolen under spel och döljs utanför spelytan.

## Credits

Choose **Settings → Credits → Credit mode**, save and launch the game.

| Mode | How it works |
| --- | --- |
| **Free Play** | Unlimited starts and continues. This is the default for existing installations. |
| **Manual credits** | Start at zero. Press **5**, use an assigned Coin key in J-PAC mode, or click the **left stick (L3)** in Gamepad mode to add one credit. |
| **Fixed credit budget** | Choose **1–99 starting credits**. Both players share the balance, which resets when you relaunch the game. |

In the two credit modes, starting or continuing costs one credit per player. At zero, insert a credit in Manual credits mode or relaunch to reset a fixed budget.

## Handkontroll

Välj **Gamepad (XInput)** under **Settings → Controls** och spara. Läget stöder Xbox-kompatibla XInput-handkontroller och tilldelar upp till två handkontroller automatiskt. Tryck **Menu / Start** på din handkontroll för att gå med.

- **Vänster eller höger spak** siktar.
- **RT** eller **A** skjuter och väljer i spelets menyer.
- **X** eller **LB** laddar om.
- **Y** eller **RB** byter vapen.

In **Settings → Controls**, turn on **Absolute aim** for either gamepad player to map stick position directly to the screen. Release the stick to return to the centre. Either stick works. Aim speed affects relative aiming only. Both players keep relative aiming by default.

With **Absolute aim** enabled, you can select **Linear aim** separately for each player. This removes the launcher's deadzone and maps each axis directly. Half stick travel moves the sight halfway from the centre to that edge. Controller drift can move the sight, and sticks with a circular gate may have trouble reaching corners. Leave Linear aim off to keep the original deadzone and corner mapping.

Under **Manual credits**, choose **Coins per credit** (1–4). Both players share the credit balance and any partial credit for this session. Free Play and the starting credit budget are unaffected.

If the menu fails to load, look for a Launcher log in **Local/Logs** or **%LOCALAPPDATA%/Scarlet Dawn/Logs**. Check any log for personal paths before sharing it. If Windows Security reports a threat, keep protection enabled and leave the file blocked.

In **Settings → Controls → Gamepad (XInput)**, each player can independently invert vertical aim on both sticks. Menu navigation is unchanged.

Med siktet **Original** visar handkontrollsläget en ring med punkt. Du kan välja ett annat sikte eller stänga av det under **Crosshair**.

## J-PAC och två spelare på samma tangentbord

Välj **Settings → Controls → Input mode → J-PAC (2 players)**. Kör arkadkortet i tangentbordsläge. Du kan ändra alla tangenter i varsin kolumn för spelare 1 och 2. Spara och starta om spelet för att tillämpa ändringarna.

| Funktion | Spelare 1 | Spelare 2 |
| --- | --- | --- |
| Sikta upp, ned, vänster och höger | Piltangenterna | R, F, D, G |
| Skjut och välj | Vänster Ctrl | A |
| Ladda om | Vänster Alt | S |
| Byt vapen | Mellanslag | Q |
| Start | 1 | 2 |
| Coin | 5 | 6 |

Välj **Manual credits** för att använda Coin-knapparna. Båda lägger krediter i samma saldo. **Esc** öppnar pausmenyn.

## Paus

Tryck **Esc** eller **View / Back** på handkontrollen för att pausa. Välj **Resume** för att fortsätta eller **Settings** för att öppna inställningarna. Välj **Quit Game** för att avsluta omgången och återgå till launchern du startade spelet från. Du kan navigera i pausmenyn med styrkorset och välja med **A**. Siktesinställningar och **Gamepad aim speed** börjar gälla när du fortsätter. Övriga inställningar börjar gälla nästa gång du startar spelet.

## Sinden och andra ljuspistoler

Under **Settings → Controls** kan du också välja mus eller ljuspistol.

- **Mouse** använder den vanliga musstyrningen.
- **Sinden (Windows mouse)** använder pekaren från Sinden-programvaran för spelare 1. Starta och kalibrera pistolen i Sinden-programvaran. Använd vänster musknapp för avtryckaren på skärmen och höger musknapp för avtryckaren utanför skärmen i Sinden-programvaran.
- **Lightgun (Raw Input)** läser en separat Windows-enhet per spelare. **Auto** tilldelar absoluta enheter i den ordning de används. Välj en bestämd enhet för fast spelarordning. Spelare 2 är avstängd tills du väljer en enhet eller **Auto** för den platsen.

Vit **Sinden border** visas runt spelytan. Tjockleken kan ställas från 0,75 till 3 procent. Välj **Off** om en annan ram redan visas.

Med **Off-screen reload** aktiverat laddar spelet om när siktet rapporteras utanför spelytan. Läget tar också emot den högra musknapp som många ljuspistoler skickar när avtryckaren trycks utanför skärmen. Musens mittenknapp eller första sidoknapp växlar vapen i ljuspistollägena. Tryck **1 / Enter** för spelare 1 och **2** för en konfigurerad Raw Input-spelare 2. Den andra sidoknappen kan också starta respektive spelare.

I Sinden-läget kan du även slå på **Switch weapon on reload if an extra weapon has ammo**. Omladdningsrörelsen och pistolens högerklick växlar då vapen när ett extravapen har ammunition. När extravapnen är tomma eller saknas laddas standardvapnet om.

## Testat i spelet

Ett dolt speltest gick från attract-läget via spelarinträde och banval till första banan, med TeknoParrot och JVSCD avstängda. I Items följde markeringen pekaren mellan Machine Gun EX och Energy Cannon vid 1280 × 720. Klick valde båda rutorna. Machine Gun EX markerades och valdes även vid 1920 × 1080. Avfyrning verifierades på första banan efter menyfixen. Performance-profilen började rendera i 960 × 540 med en texturpool på 512 MB. Spelet använder även vissa egna renderingsmål i 1920 × 1080 när banan laddas.

Stereopatchen monterades under speltestet. Ljudutmatningen var avstängd, så patchens hörbara resultat ingick inte i testet.

## Game language (Windows)

In Settings, choose Game language and restart the game. Spanish, French, Italian, Portuguese, Turkish and English are available for the Windows Export build. Game default preserves the previous behavior.

This experimental option uses twelve text resources from your local game data. Some graphics, prompts and voices may stay in their original language. No arcade test menu is required. No game data is included in this download.

Selecting Game default removes the recognized local text overlay on the next launch. If the launcher finds an unknown Hodzero-CodexText_P.pak, move that file outside the Paks folder and retry. The main game PAK stays unchanged.

## Portable installation on Windows

Run **Setup.cmd**, select the extracted game dump and a writable destination, then check **Portable installation**. For unattended setup, pass `-Portable` with `-DumpPath` and `-InstallDir`. Keep the entire installation folder together, including `portable.flag` and `Local`. Start the installed launcher after moving the folder. The portable game library is separate from the Windows library. Use Locate again for games on other drives if their drive letters change.

Setup may use temporary files, logs and build tools on the host computer.


## License and rights

The MIT license below applies only to original project code that the maintainer has the right to license. Other authors retain their rights and any separate terms. The license grants no rights to the arcade game, game data, game-derived bytes in patch recipes, graphics, trademarks, third-party tools or user-provided files. This independent project is unaffiliated with the original publisher.

```text
MIT License

Copyright (c) 2026 Sveakungen (davidptrssvea)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
