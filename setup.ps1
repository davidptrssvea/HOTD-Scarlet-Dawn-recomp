[CmdletBinding()]
param([string]$DumpPath, [string]$InstallDir, [switch]$RecompLauncher)

$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'scarlet-settings.ps1')
. (Join-Path $PSScriptRoot 'scarlet-update.ps1')
if ($RecompLauncher) {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $InstallDir = Get-ScarletRecompLauncherRoot
    $DumpPath = $env:SCARLET_PREPARE_DUMP
    Write-Output 'progress 0.05 Verifying Scarlet Dawn'
}
if (!$InstallDir) { $InstallDir=Join-Path $PSScriptRoot 'ScarletDawn-PC' }
$InstallDir=[IO.Path]::GetFullPath($InstallDir).TrimEnd([IO.Path]::DirectorySeparatorChar)
$tag=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'scarlet-version.txt')).Trim()
$files=@(Confirm-ScarletProgramPackage $PSScriptRoot $tag)
$files=@($files | Where-Object { $_ -ne 'scarlet-version.txt' })+'scarlet-version.txt'
$exe='Hodzero/Binaries/Win64/Hodzero-Win64-Shipping.exe'
$pak='Hodzero/Content/Paks/Hodzero-WindowsNoEditor.pak'
$acf='Hodzero/Content/Hodzero_V1/ADX/NewProject.acf'
$game=Join-Path $InstallDir 'Game'
$local=Join-Path $InstallDir 'Local'
$dump=$null
$expected=([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'scarlet-aim-patch.json')) | ConvertFrom-Json).SourceSHA256
function Confirm-ScarletSetupDump([string]$Path) {
    $source=Resolve-ScarletDumpPath $Path
    if ((Get-ScarletSHA256 (Join-Path $source $exe)) -ne $expected) {
        throw 'Select an extracted Scarlet Dawn Export dump with the supported Windows executable.'
    }
    if ((Get-ScarletSHA256 (Join-Path $source $acf)) -notin $ScarletOriginalAcf,$ScarletStereoAcf) {
        throw 'The dump contains an unsupported NewProject.acf.'
    }
    $source
}

function Assert-ScarletSetupDirectory([string]$Directory) {
    if ([IO.Directory]::Exists($Directory) -and
        ([IO.File]::GetAttributes($Directory) -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Scarlet Dawn setup requires an ordinary directory: $Directory"
    }
}

function Remove-ScarletSetupDirectory([string]$Directory) {
    $target=[IO.Path]::GetFullPath($Directory)
    if ([IO.Path]::GetDirectoryName($target) -ine $InstallDir -or
        [IO.Path]::GetFileName($target) -notin '.scarlet-prepare','.scarlet-previous-game') {
        throw "Unexpected Scarlet Dawn staging directory: $target"
    }
    Assert-ScarletSetupDirectory $target
    if ([IO.Directory]::Exists($target)) { [IO.Directory]::Delete($target,$true) }
}

function Assert-ScarletOutsideDump([string]$Directory) {
    if ($Directory -and ($InstallDir+'\').StartsWith(
        ([IO.Path]::GetFullPath($Directory).TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Choose an installation folder outside the extracted dump.'
    }
}

if ($RecompLauncher -and $DumpPath) {
    try {
        $dump=Confirm-ScarletSetupDump $DumpPath
        Assert-ScarletOutsideDump $DumpPath
        Assert-ScarletOutsideDump $dump
    } catch {
        Write-Output "wrong-input game $($_.Exception.Message)"
        exit 1
    }
}
$lock=$null
$work=Join-Path $InstallDir ('.scarlet-setup-'+[guid]::NewGuid().ToString('N'))
$previous=Join-Path $InstallDir '.scarlet-previous-game'
$record=Join-Path $local 'dump-path.txt'
$stamp=Join-Path $local 'recomplauncher-build.txt'
$swap=$false
try {
    if ($RecompLauncher) {
        Assert-ScarletSetupDirectory $game
        Assert-ScarletSetupDirectory $local
        [void][IO.Directory]::CreateDirectory($local)
        $lock=[IO.File]::Open((Join-Path $local 'Run.lock'),'OpenOrCreate','ReadWrite','None')
        if (Test-ScarletGameRunning $InstallDir) { throw 'Close the running game before installing.' }
        $work=Join-Path $InstallDir '.scarlet-prepare'
        # A cancelled copy can leave the staging directory behind. Start the copy clean.
        Assert-ScarletSetupDirectory $previous
        if ([IO.Directory]::Exists($previous) -and ![IO.Directory]::Exists($game)) {
            [IO.Directory]::Move($previous,$game)
        }
        Remove-ScarletSetupDirectory $work
    }
    $installed=[IO.File]::Exists((Join-Path $game $exe))
    if ($installed) {
        $versionFile=Join-Path $InstallDir 'scarlet-version.txt'
        if ([IO.File]::Exists($versionFile) -and
            (ConvertTo-HotdVersion ([IO.File]::ReadAllText($versionFile).Trim())) -gt (ConvertTo-HotdVersion $tag)) {
            throw 'This package is older than the installed version.'
        }
        if ((Get-ScarletSHA256 (Join-Path $game $exe)) -ne $expected -or ![IO.File]::Exists((Join-Path $game $pak))) {
            if (!$RecompLauncher) { throw 'The existing game copy does not match the supported Scarlet Dawn export.' }
            $installed=$false
        }
    }
    if (!$installed) {
        if (!$RecompLauncher -and [IO.Directory]::Exists($game)) { throw 'Install to a new folder or repair the existing Game folder first.' }
        if (!$DumpPath -and $RecompLauncher) {
            Write-Output 'wrong-input game Select your extracted Scarlet Dawn Export folder.'
            exit 1
        }
        if (!$DumpPath) {
            Add-Type -AssemblyName System.Windows.Forms
            $picker=[Windows.Forms.FolderBrowserDialog]::new()
            try {
                $picker.Description='Select your extracted Scarlet Dawn Export folder or WindowsNoEditor folder.'
                if ($picker.ShowDialog() -ne 'OK') { return }
                $DumpPath=$picker.SelectedPath
            } finally { $picker.Dispose() }
        }
        if (!$dump) { $dump=Confirm-ScarletSetupDump $DumpPath }
        Assert-ScarletOutsideDump $dump
    }

    $replace=$RecompLauncher -and [IO.Directory]::Exists($game) -and $dump -and
        (!$installed -or ![IO.File]::Exists($record) -or [IO.File]::ReadAllText($record).Trim() -ne $dump)
    if ($RecompLauncher) {
        $signature=(Get-ScarletSHA256 (Join-Path $PSScriptRoot 'package-manifest.json')) +
            (Get-ScarletSHA256 $PSCommandPath)
        $ready=$installed -and !$replace -and
            [IO.File]::Exists((Join-Path $game 'Hodzero/Binaries/Win64/Hodzero-Win64-Shipping-ScarletLightgun.exe')) -and
            [IO.File]::Exists((Join-Path $game 'Hodzero/Binaries/Win64/ScarletLightgun.dll'))
        if ($ready -and [IO.File]::Exists($stamp) -and [IO.File]::ReadAllText($stamp) -ceq $signature) {
            Write-Output 'progress 1 Already built'
            return
        }
        [IO.File]::Delete($stamp)
    }

    function Copy-ScarletDirectory([string]$Source,[string]$Destination) {
        if (![IO.Directory]::Exists($Source)) { throw "Game data folder is missing: $Source" }
        & robocopy.exe $Source $Destination /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -gt 7) { throw "Could not copy game data: $Source (robocopy $LASTEXITCODE)" }
    }

    if (!$RecompLauncher -and $installed -and $DumpPath) {
        $dump=Resolve-ScarletDumpPath $DumpPath
        if ((Get-ScarletSHA256 (Join-Path $dump $exe)) -ne $expected) {
            throw 'Select an extracted Scarlet Dawn Export dump with the supported Windows executable.'
        }
    }
    if (!$RecompLauncher) {
        [void][IO.Directory]::CreateDirectory($local)
        $lock=[IO.File]::Open((Join-Path $local 'Run.lock'),'OpenOrCreate','ReadWrite','None')
        if (Test-ScarletGameRunning $InstallDir) { throw 'Close the running game before installing.' }
    }
    [void][IO.Directory]::CreateDirectory($work)
    try { Complete-ScarletStereoFiles $InstallDir @($dump) }
    catch { Write-Warning "Could not prepare optional stereo files during Setup: $($_.Exception.Message)" }
    if (!$installed -or $replace) {
        $serial=Get-ScarletSHA256 (Join-Path $dump $acf)
        if ($serial -eq $ScarletStereoAcf -and
            (![IO.File]::Exists((Join-Path $local ('Audio/'+$ScarletStereoName))) -or
             (Get-ScarletSHA256 (Join-Path $local ('Audio/'+$ScarletStereoName))) -notin $ScarletStereoHash,$ScarletLegacyStereoHash)) {
            throw 'The supplied stereo patch failed verification.'
        }
        $stagedGame=Join-Path $work 'Game'
        if ($RecompLauncher) { Write-Output 'progress 0.15 Copying your local game files' }
        Write-Host 'Copying the local game files...'
        foreach ($folder in 'Engine/Binaries','Hodzero/Content/Hodzero_V1') {
            Copy-ScarletDirectory (Join-Path $dump $folder) (Join-Path $stagedGame $folder)
        }
        foreach ($file in $exe,$pak) {
            $to=Join-Path $stagedGame $file
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
            [IO.File]::Copy((Join-Path $dump $file),$to)
        }
        if ($replace) {
            Remove-ScarletSetupDirectory $previous
            [IO.Directory]::Move($game,$previous)
            $swap=$true
        }
        [IO.Directory]::Move($stagedGame,$game)
    }
    if ($dump -and !$RecompLauncher) { Set-ScarletFile $record $dump }
    if (!$RecompLauncher) {
        $program=Join-Path $work 'program'
        [void][IO.Directory]::CreateDirectory($program)
        foreach ($file in $files) { [IO.File]::Copy((Join-Path $PSScriptRoot $file),(Join-Path $program $file)) }
        Install-HotdManagedFiles $program $InstallDir (Join-Path $work 'backup') $files
    } else {
        Write-Output 'progress 0.85 Preparing the game and profile'
    }
    $settings=Get-ScarletSettings $InstallDir
    $launch=New-ScarletStartInfo $InstallDir $settings $PSScriptRoot
    if ($launch.AudioWarning) { Write-Warning "$($launch.AudioWarning) The game can start with original audio. Details: $($launch.AudioLog)" }
    if ($RecompLauncher) {
        if (![IO.File]::Exists((Join-Path $local 'Settings.json'))) { Save-ScarletSettings $InstallDir $settings }
        [void][IO.Directory]::CreateDirectory((Join-Path $local 'Profile/Saved/SaveGames'))
        if ($dump) { Set-ScarletFile $record $dump }
        Set-ScarletFile $stamp $signature
        $swap=$false
        Remove-ScarletSetupDirectory $previous
        Write-Output 'progress 1 Scarlet Dawn is ready'
        return
    }
    try { Register-Hotd4Installation $InstallDir Scarlet }
    catch { Write-Warning 'The game was installed, but automatic library registration failed. Use Locate installed game in the Game Library.' }
    Write-Host "Installed $tag. Open $(Join-Path $InstallDir 'Play Scarlet Dawn.exe')."
} catch {
    if ($swap -and [IO.Directory]::Exists($previous)) {
        $failed=Join-Path $work 'Game'
        if ([IO.Directory]::Exists($game)) { [IO.Directory]::Move($game,$failed) }
        [IO.Directory]::Move($previous,$game)
    }
    throw
} finally {
    if ($lock) { $lock.Dispose() }
}
