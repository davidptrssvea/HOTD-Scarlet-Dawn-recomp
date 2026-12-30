[CmdletBinding()]
param([string]$DumpPath, [string]$InstallDir, [switch]$RecompLauncher, [switch]$Portable)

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
function Select-BuilderSetupFolder([string]$Description,[string]$SelectedPath) {
    $picker=[Windows.Forms.FolderBrowserDialog]::new()
    try {
        $picker.Description=$Description;$picker.ShowNewFolderButton=$true
        if($SelectedPath -and [IO.Directory]::Exists($SelectedPath)){$picker.SelectedPath=$SelectedPath}
        if($picker.ShowDialog() -eq [Windows.Forms.DialogResult]::OK){return $picker.SelectedPath}
    } finally {$picker.Dispose()}
}

function New-BuilderPathDialog([string]$Edition,[string]$DumpPath,[string]$InstallDir) {
    Add-Type -AssemblyName System.Windows.Forms,System.Drawing
    $form=[Windows.Forms.Form]::new()
    $title=switch($Edition){Normal{'HOTD4'} Special{'HOTD4 Special'} EX{'HOTD EX'} Scarlet{'Scarlet Dawn'}}
    $form.Text="$title Setup - folders";$form.StartPosition='CenterScreen'
    $form.ClientSize=[Drawing.Size]::new(690,343);$form.MinimumSize=[Drawing.Size]::new(658,382)
    $form.AutoScaleMode='Dpi';$form.Font=[Drawing.Font]::new('Segoe UI',10)
    $intro=[Windows.Forms.Label]::new();$intro.Text=">>>  $title   /   SETUP"
    $form.BackColor=[Drawing.ColorTranslator]::FromHtml('#101114')
    $form.ForeColor=[Drawing.Color]::WhiteSmoke
    $accent=[Drawing.ColorTranslator]::FromHtml(@{Normal='#69E4BD';Special='#FFB14F';EX='#FF82BB';Scarlet='#FF695D'}[$Edition])
    $intro.Font=[Drawing.Font]::new('Segoe UI',14,[Drawing.FontStyle]::Bold)
    $intro.ForeColor=$accent
    $intro.SetBounds(18,16,650,28);$intro.Anchor='Top,Left,Right';$form.Controls.Add($intro)
    $controls=@{Form=$form}
    $browseFolder=${function:Select-BuilderSetupFolder}
    $row=0
    foreach($key in 'DumpPath','InstallDir') {
        $y=72+$row*72
        $label=[Windows.Forms.Label]::new();$label.Text=if($key -eq 'DumpPath'){'01    Extracted arcade dump   /   Drop a folder or browse'}else{'02    Installation folder'}
        $label.SetBounds(18,$y,640,23);$label.Anchor='Top,Left,Right';$form.Controls.Add($label)
        $text=[Windows.Forms.TextBox]::new();$text.Text=if($key -eq 'DumpPath'){$DumpPath}else{$InstallDir}
        $text.BackColor=[Drawing.ColorTranslator]::FromHtml('#25272E')
        $text.ForeColor=$form.ForeColor
        $text.AllowDrop=$true
        $text.Add_DragEnter({param($sender,$eventArgs)
            if($eventArgs.Data.GetDataPresent('FileDrop')){$eventArgs.Effect='Copy'}
        })
        $text.Add_DragDrop({param($sender,$eventArgs)
            $paths=$eventArgs.Data.GetData('FileDrop')
            if($paths.Count -eq 1 -and [IO.Directory]::Exists($paths[0])){$sender.Text=$paths[0]}
        })
        $text.SetBounds(18,($y+25),544,27);$text.Anchor='Top,Left,Right';$form.Controls.Add($text);$controls[$key]=$text
        $button=[Windows.Forms.Button]::new();$button.Text='Browse...';$button.SetBounds(572,($y+23),100,31);$button.Anchor='Top,Right'
        $description=$label.Text
        $button.Add_Click({$folder=& $browseFolder $description $text.Text;if($folder){$text.Text=$folder}}.GetNewClosure())
        $form.Controls.Add($button);$controls[$key+'Browse']=$button;$row++
    }
    $status=[Windows.Forms.Label]::new();$status.SetBounds(18,271,450,48);$status.Anchor='Bottom,Left,Right'
    $status.Text='Folders are remembered separately for each game after a successful install.'
    $form.Controls.Add($status);$controls.Status=$status
    $ok=[Windows.Forms.Button]::new();$ok.Text='Continue';$ok.SetBounds(478,287,94,31);$ok.Anchor='Bottom,Right'
    $ok.Add_Click({
        try {
            $dump=$controls.DumpPath.Text.Trim();$install=$controls.InstallDir.Text.Trim()
            if(!$dump -or ![IO.Directory]::Exists($dump)){throw 'Select an existing extracted arcade dump folder.'}
            if(!$install -or ![IO.Path]::IsPathRooted($install)){throw 'Select or enter an absolute installation folder.'}
            [void][IO.Path]::GetFullPath($install)
            $form.DialogResult=[Windows.Forms.DialogResult]::OK;$form.Close()
        } catch {$status.Text=$_.Exception.Message;$status.ForeColor=[Drawing.Color]::Salmon}
    }.GetNewClosure())
    $form.Controls.Add($ok);$form.AcceptButton=$ok;$controls.Continue=$ok
    $cancel=[Windows.Forms.Button]::new();$cancel.Text='Cancel';$cancel.DialogResult='Cancel';$cancel.SetBounds(580,287,92,31);$cancel.Anchor='Bottom,Right'
    $form.Controls.Add($cancel);$form.CancelButton=$cancel;$controls.Cancel=$cancel
    $portable=[Windows.Forms.CheckBox]::new()
    $portable.SetBounds(18,221,600,32)
    $portable.Text='Portable installation   /   Keep the game library in this folder'
    $portable.FlatStyle='Flat'
    $portable.ForeColor=$accent
    $form.Controls.Add($portable)
    $controls.Portable=$portable
    $syncMode={
        $locked=[IO.Directory]::Exists($controls.InstallDir.Text) -and [IO.File]::Exists([IO.Path]::Combine($controls.InstallDir.Text,'portable.flag'))
        $portable.Enabled=!$locked
        if($locked){$portable.Checked=$true}
    }.GetNewClosure()
    $controls.InstallDir.Add_TextChanged($syncMode)
    & $syncMode
    $portable.Add_CheckedChanged({
        $status.ForeColor=$form.ForeColor
        $status.Text=if($portable.Checked){'Move the entire folder to keep your data.'}else{'Choose a writable folder for the game.'}
    }.GetNewClosure())
    $status.Text=if($env:SVEAKUNGEN_MANUAL_UPDATES -eq '1'){
        'The menu checks for updates manually. Your files stay local.'
    }else{
        'The menu checks GitHub for updates at startup. See PRIVACY.md for manual checks.'
    }
    foreach($btn in $ok,$cancel,$controls.DumpPathBrowse,$controls.InstallDirBrowse){
        $btn.FlatStyle='Flat'
        $btn.FlatAppearance.BorderSize=0
        $btn.BackColor=[Drawing.ColorTranslator]::FromHtml('#343740')
    }
    $ok.BackColor=$accent
    $ok.ForeColor=$form.BackColor
    return $controls
}

if (!$RecompLauncher -and !$DumpPath -and ![IO.Directory]::Exists((Join-Path $InstallDir 'Game'))) {
    $ui=New-BuilderPathDialog Scarlet '' $InstallDir
    try {
        $ui.Portable.Checked=$Portable -or $ui.Portable.Checked
        if($ui.Form.ShowDialog() -ne [Windows.Forms.DialogResult]::OK){return}
        $InstallDir=$ui.InstallDir.Text.Trim()
        $DumpPath=$ui.DumpPath.Text.Trim()
        $Portable=$ui.Portable.Checked
    } finally {$ui.Form.Dispose()}
}
$Portable=$Portable -or [IO.File]::Exists((Join-Path $InstallDir 'portable.flag'))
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
function Assert-ScarletPhysics([string]$Root) {
    $relative='Engine/Binaries/ThirdParty/PhysX/Win64/VS2015/PxFoundation_x64.dll'
    $file=Join-Path $Root $relative
    if (![IO.File]::Exists($file) -or [IO.FileInfo]::new($file).Length -eq 0) {
        throw "PxFoundation_x64.dll is missing or empty at $file. Select a complete extracted Export dump including Engine/Binaries."
    }
}

function Confirm-ScarletSetupDump([string]$Path) {
    $source=Resolve-ScarletDumpPath $Path
    Assert-ScarletPhysics $source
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
        Assert-ScarletPhysics $stagedGame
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
        # Windows can briefly keep the freshly copied game files open.
        for ($attempt=0; ; $attempt++) {
            try {
                [IO.Directory]::Move($stagedGame,$game)
                break
            } catch {
                $code=$_.Exception.GetBaseException().HResult -band 0xffff
                if ($code -notin 5,32,33 -or $attempt -ge 30 -or
                    [IO.Directory]::Exists($game) -or ![IO.Directory]::Exists($stagedGame)) { throw }
                Start-Sleep -Milliseconds 400
            }
        }
    }
    if ($dump -and !$RecompLauncher -and !$Portable) { Set-ScarletFile $record $dump }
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
    if ($Portable) {Set-ScarletFile (Join-Path $InstallDir 'portable.flag') '1'}
    else {
        try {Register-Hotd4Installation $InstallDir Scarlet}
        catch { Write-Warning 'The game was installed, but automatic library registration failed. Use Locate installed game in the Game Library.' }
    }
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
