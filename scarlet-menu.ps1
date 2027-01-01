[CmdletBinding()]
param([switch]$ValidateOnly, [switch]$PrepareOnly, [switch]$RecompLauncher,
      [ValidateSet('Menu','Settings','Play','PauseSettings')][string]$StartMode='Menu',
      [int]$PauseSession)
# HOTD Game Library

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scarlet-settings.ps1')
$fromPause = $StartMode -eq 'PauseSettings'
$managed = $RecompLauncher -or ($fromPause -and $env:RECOMPLAUNCHER -eq '1' -and $env:RECOMPLAUNCHER_DATA)
$root = if ($managed) { Get-ScarletRecompLauncherRoot } else { $PSScriptRoot }
if ($fromPause -and $PauseSession -le 0) { throw 'A valid pause session is required.' }

# The builder ships the same launcher as the installed copy.
if (!$managed -and [IO.File]::Exists((Join-Path $root 'Setup.cmd')) -and
    [IO.File]::Exists((Join-Path $root 'package-manifest.json')) -and
    !(Test-HotdLibraryData $root Scarlet)) {
    $installedRoot = Join-Path $root 'ScarletDawn-PC'
    $installedMenu = Join-Path $installedRoot 'scarlet-menu.ps1'
    if ([IO.File]::Exists($installedMenu) -and (Test-HotdLibraryData $installedRoot Scarlet)) {
        & $installedMenu @PSBoundParameters
        return
    }
}

if ($ValidateOnly -or $PrepareOnly) {
    $current = Get-ScarletSettings $root
    if ($PrepareOnly) {
        $launch = New-ScarletStartInfo $root $current $PSScriptRoot
        [pscustomobject]@{
            FileName=$launch.Process.FileName
            Arguments=$launch.Process.Arguments
            WorkingDirectory=$launch.Process.WorkingDirectory
            Log=$launch.Log
            AudioWarning=$launch.AudioWarning
            AudioLog=$launch.AudioLog
        } | ConvertTo-Json
    } else {
        $current | ConvertTo-Json
    }
    return
}
# Direct play must never construct the menu, including after the game exits.
if ($RecompLauncher -or $StartMode -eq 'Play') {
    [void][IO.Directory]::CreateDirectory((Join-Path $root 'Local'))
    $lock = [IO.File]::Open((Join-Path $root 'Local/Run.lock'),'OpenOrCreate','ReadWrite','None')
    try {
        $launch = New-ScarletStartInfo $root (Get-ScarletSettings $root) $PSScriptRoot
        if ($launch.AudioWarning) { Write-Warning "$($launch.AudioWarning) Details: $($launch.AudioLog)" }
        $child = [Diagnostics.Process]::Start($launch.Process)
        try {
            $child.WaitForExit()
            exit $child.ExitCode
        } finally { $child.Dispose() }
    } finally { $lock.Dispose() }
}
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# Enumerate mouse-class Raw Input devices; stable device paths are the saved IDs.
if (-not ('ScarletRawDevices' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class ScarletRawDevices {
    [StructLayout(LayoutKind.Sequential)] struct Device { public IntPtr Handle; public uint Type; }
    [DllImport("user32.dll")] static extern uint GetRawInputDeviceList([Out] Device[] devices, ref uint count, uint size);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern uint GetRawInputDeviceInfo(IntPtr device, uint command, StringBuilder data, ref uint size);
    public static string[] Paths() {
        uint count=0, size=(uint)Marshal.SizeOf(typeof(Device));
        if(GetRawInputDeviceList(null,ref count,size)==uint.MaxValue) throw new System.ComponentModel.Win32Exception();
        var devices=new Device[count];
        uint got=GetRawInputDeviceList(devices,ref count,size);
        if(got==uint.MaxValue) throw new System.ComponentModel.Win32Exception();
        var paths=new List<string>();
        for(int i=0;i<got;i++) if(devices[i].Type==0) {
            uint chars=0; GetRawInputDeviceInfo(devices[i].Handle,0x20000007,null,ref chars);
            if(chars==0)continue;
            var path=new StringBuilder((int)chars+1);chars++;
            if(GetRawInputDeviceInfo(devices[i].Handle,0x20000007,path,ref chars)!=uint.MaxValue)paths.Add(path.ToString());
        }
        return paths.ToArray();
    }
}
'@
}
function Get-ScarletRawDevices {
    $index=0
    foreach($path in [ScarletRawDevices]::Paths()) {
        $index++
        $parts=$path -split '#'
        $description='Mouse / Lightgun'
        if($parts.Length -ge 3) {
            $key='Registry::HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Enum\'+($parts[0] -replace '^\\\?\?\\','' -replace '^\\\\\?\\','')+'\'+$parts[1]+'\'+$parts[2]
            $value=Get-ItemProperty -LiteralPath $key -Name DeviceDesc -ErrorAction SilentlyContinue
            if($value.DeviceDesc){$description=($value.DeviceDesc -split ';')[-1]}
        }
        [pscustomobject]@{ Path=$path; Name="Device $index - $description" }
    }
}
[void][IO.Directory]::CreateDirectory((Join-Path $root 'Local'))

[xml]$xaml = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'scarlet-menu.xaml'))
$window = [Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($xaml))
$controls = @{}
foreach ($node in $xaml.SelectNodes('//*[@Name]')) {
    $controls[[string]$node.Name] = $window.FindName([string]$node.Name)
}
$workArea = [Windows.SystemParameters]::WorkArea
if ($workArea.Width -lt $window.MinWidth -or $workArea.Height -lt $window.MinHeight) {
    $window.MinWidth = [Math]::Min(440,$workArea.Width)
    $window.MinHeight = [Math]::Min(360,$workArea.Height)
    $window.Width = [Math]::Min($window.Width,$workArea.Width)
    $window.Height = [Math]::Min($window.Height,$workArea.Height)
    # Compact layout has no title column. Reserve a footer below the main menu.
    $row = [Windows.Controls.RowDefinition]::new()
    $row.Height = [Windows.GridLength]::Auto
    $controls.LauncherGrid.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
    $controls.LauncherGrid.RowDefinitions.Add($row)
    [Windows.Controls.Grid]::SetRow($controls.CoffeeLink, 1)
    [Windows.Controls.Grid]::SetColumn($controls.CoffeeLink, 1)
    $controls.CoffeeLink.HorizontalAlignment = 'Center'
    $controls.TitlePanel.Visibility = 'Collapsed'
    $controls.LauncherGrid.ColumnDefinitions[0].Width = [Windows.GridLength]::new(0)
    $controls.LauncherGrid.ColumnDefinitions[1].Width = [Windows.GridLength]::new(1,'Star')
    $controls.LauncherGrid.Margin = [Windows.Thickness]::new(16,12,16,12)
}
$settings = Get-ScarletSettings $root
$presets = Get-ScarletPresets
$controls.Resolution.ItemsSource = @(Get-ScarletResolutions)
$controls.Scale.ItemsSource = @(50,67,75,85,100)
$controls.Quality.ItemsSource = @('Low','Medium','High','Epic')
$controls.Language.ItemsSource = @((Get-ScarletLanguages).Keys)
$controls.Display.ItemsSource = @('Windowed','Borderless')
$controls.CrtAspect.ItemsSource = @('Fit','Stretch')
$updateCrtHint = {
    $controls.CrtPanel.Visibility = if (Test-ScarletCrtDisplay $controls.Resolution.SelectedItem $controls.Display.SelectedItem) {
        'Visible'
    } else { 'Collapsed' }
}
$controls.Resolution.Add_SelectionChanged($updateCrtHint)
$controls.Display.Add_SelectionChanged($updateCrtHint)
$controls.Preset.ItemsSource = @($presets.Keys)
$controls.Preset.SelectedIndex = 0

$fillCombo = {
    param($Control, $Choices)
    $Control.Items.Clear()
    foreach ($choice in $Choices) {
        $item = [Windows.Controls.ComboBoxItem]::new()
        $item.Tag=$choice.Code
        $item.Content=$choice.Label
        [void]$Control.Items.Add($item)
    }
}
$selectCombo = {
    param($Control, $Code)
    foreach ($item in $Control.Items) {
        if ($item.Tag -eq $Code) { $Control.SelectedItem=$item; return }
    }
}
$mouseActions = @(@{Code='Reload';Label='Reload'}, @{Code='Weapon';Label='Switch weapon'}, @{Code='None';Label='Disabled'})
& $fillCombo $controls.MouseRight (@(@{Code='Default';Label='Game default'}) + $mouseActions)
& $fillCombo $controls.MouseMiddle (@(@{Code='Default';Label='Game default'}) + $mouseActions)
$inputModes = [ordered]@{ Mouse='Mouse'; Gamepad='Gamepad (XInput)'; MouseGamepad='P1 Mouse + P2 Gamepad'; GamepadMouse='P1 Gamepad + P2 Mouse'; Sinden='Sinden (Windows mouse)'; RawInput='Lightgun (Raw Input)'; Jpac='J-PAC (2 players)' }
& $fillCombo $controls.InputMode @($inputModes.Keys | ForEach-Object { @{Code=$_;Label=$inputModes[$_]} })
$jpacActions = Get-ScarletJpacActions
$jpacKeys = Get-ScarletJpacKeyChoices
$jpacChoices = @($jpacKeys.Keys | ForEach-Object { @{Code=[int]$_;Label=$jpacKeys[$_]} })
$jpacCombos = @{}
foreach ($action in $jpacActions.Keys) {
    $label = [Windows.Controls.TextBlock]::new()
    $label.Text = $jpacActions[$action]
    $label.VerticalAlignment = 'Center'
    [void]$controls.JpacBindings.Children.Add($label)
    foreach ($player in 1,2) {
        $combo = [Windows.Controls.ComboBox]::new()
        $combo.Margin = [Windows.Thickness]::new(0,0,8,7)
        $combo.MaxDropDownHeight = 250
        [Windows.Automation.AutomationProperties]::SetName($combo,"Player $player $($label.Text)")
        & $fillCombo $combo $jpacChoices
        $jpacCombos["P$player$action"] = $combo
        [void]$controls.JpacBindings.Children.Add($combo)
    }
}
& $fillCombo $controls.GamepadSensitivity @(50,75,100,125,150,175 | ForEach-Object { @{Code=$_;Label=('{0}%' -f $_)} })
& $fillCombo $controls.CreditMode @(
    @{Code='FreePlay';Label='Free Play'}
    @{Code='Manual';Label='Manual credits'}
    @{Code='Budget';Label='Fixed credit budget'}
)
& $fillCombo $controls.CoinsPerCredit @(1..4 | ForEach-Object { @{Code=$_;Label=[string]$_} })
& $fillCombo $controls.CreditBudget @(1..99 | ForEach-Object { @{Code=$_;Label=[string]$_} })
$controls.CreditMode.Add_SelectionChanged({
    $mode=$controls.CreditMode.SelectedItem.Tag
    $controls.CoinRatePanel.Visibility=if ($mode -eq 'Manual') { 'Visible' } else { 'Collapsed' }
    $controls.CreditBudgetPanel.Visibility=if ($mode -eq 'Budget') { 'Visible' } else { 'Collapsed' }
    $controls.CreditHint.Text=switch ($mode) {
        'Manual' { 'Start at zero. Press 5, use your assigned Coin keys in J-PAC mode, or click the left stick in Gamepad mode.' }
        'Budget' { 'Both players share this budget. It resets when you relaunch the game.' }
    }
    $controls.CreditHint.Visibility=if ($controls.CreditHint.Text) { 'Visible' } else { 'Collapsed' }
})
if ($fromPause) { $controls.PauseHint.Visibility='Visible' }
& $fillCombo $controls.BorderWidth @(
    @{Code=0;Label='Off'}
    @{Code=25;Label='Extra Thin (0.75%)'}
    @{Code=50;Label='Thin (1.5%)'}
    @{Code=75;Label='Medium (2.25%)'}
    @{Code=100;Label='Original (3%)'}
)
$reticles = Get-ScarletReticleStyles
$reticleColors = Get-ScarletReticleColors
& $fillCombo $controls.ReticleStyle @($reticles.Keys | ForEach-Object { @{Code=$_;Label=$reticles[$_]} })
& $fillCombo $controls.ReticleColor @($reticleColors.Keys | ForEach-Object { @{Code=$_;Label=$_} })
& $fillCombo $controls.ReticleSize @(@{Code=1;Label='Small'},@{Code=2;Label='Medium'},@{Code=3;Label='Large'})
$reticleGeometry = @{
    Dot='M 3,1 A 2,2 0 1 0 3,5 A 2,2 0 1 0 3,1 Z'
    Cross='M 0,12 L 24,12 M 12,0 L 12,24'
    Ring='M 12,0 A 12,12 0 1 0 12,24 A 12,12 0 1 0 12,0 Z'
    RingDot='M 12,0 A 12,12 0 1 0 12,24 A 12,12 0 1 0 12,0 Z M 12,10 A 2,2 0 1 0 12,14 A 2,2 0 1 0 12,10 Z'
    OpenCross='M 0,12 L 8,12 M 16,12 L 24,12 M 12,0 L 12,8 M 12,16 L 12,24'
}
$updateReticlePreview = {
    $style=$controls.ReticleStyle.SelectedItem.Tag
    $show=$reticleGeometry.ContainsKey([string]$style)
    $controls.ReticleSize.IsEnabled=$controls.ReticleColor.IsEnabled=$show
    $controls.ReticlePreview.Visibility=if ($show) { 'Visible' } else { 'Collapsed' }
    $controls.ReticlePreviewText.Text=if (!$show) { [string]$style } else { '' }
    if (!$show) { return }
    $size=@(16,24,34)[[Math]::Max(0,[int]$controls.ReticleSize.SelectedItem.Tag-1)]
    $color=$controls.ReticleColor.SelectedItem.Tag
    if (!$color) { $color='White' }
    $brush=[Windows.Media.BrushConverter]::new().ConvertFromString($reticleColors[$color])
    $controls.ReticlePreview.Width=$controls.ReticlePreview.Height=if ($style -eq 'Dot') { [Math]::Max(4,$size/4) } else { $size }
    $controls.ReticlePreview.Data=[Windows.Media.Geometry]::Parse($reticleGeometry[$style])
    $controls.ReticlePreview.Stroke=$brush
    $controls.ReticlePreview.Fill=if ($style -eq 'Dot') { $brush } else { $null }
}
foreach ($field in 'ReticleStyle','ReticleSize','ReticleColor') {
    $controls[$field].Add_SelectionChanged({ & $updateReticlePreview })
}
$advanced = Get-ScarletAdvancedOptions
$advancedDefaults = Get-ScarletAdvancedDefaults
foreach ($field in $advanced.Keys) {
    $choices = $advanced[$field]
    & $fillCombo $controls["Adv$field"] @($choices.Keys | ForEach-Object { @{Code=[int]$_;Label=$choices[$_]} })
}
$loadGunDevices = {
    $devices = @(
        [pscustomobject]@{Path='auto';Name='Auto (absolute lightgun)'}
        [pscustomobject]@{Path='disabled';Name='Disabled'}
    )
    try { $devices += @(Get-ScarletRawDevices) }
    catch { $controls.Status.Text='Could not list Raw Input devices.' }
    foreach ($saved in $settings.Gun1,$settings.Gun2) {
        if ($saved -notin $devices.Path) {
            $devices += [pscustomobject]@{Path=$saved;Name='Saved device (disconnected)'}
        }
    }
    $choices = @($devices | ForEach-Object { @{Code=$_.Path;Label=$_.Name} })
    & $fillCombo $controls.Gun1 $choices
    & $fillCombo $controls.Gun2 $choices
    & $selectCombo $controls.Gun1 $settings.Gun1
    & $selectCombo $controls.Gun2 $settings.Gun2
}
$controls.InputMode.Add_SelectionChanged({
    $mode=$controls.InputMode.SelectedItem.Tag
    $mixed=$mode -in 'MouseGamepad','GamepadMouse'
    $controls.InvertY1.Visibility=if ($mode -eq 'MouseGamepad') { 'Collapsed' } else { 'Visible' }
    $controls.InvertY2.Visibility=if ($mode -eq 'GamepadMouse') { 'Collapsed' } else { 'Visible' }
    $controls.MouseBindings.Visibility=if ($mixed -or $mode -eq 'Mouse') { 'Visible' } else { 'Collapsed' }
    $controls.GunPanel.Visibility=if ($mode -eq 'RawInput') { 'Visible' } else { 'Collapsed' }
    $controls.LightgunPanel.Visibility=if ($mode -in 'Sinden','RawInput') { 'Visible' } else { 'Collapsed' }
    $controls.AbsoluteAim1.Visibility=$controls.InvertY1.Visibility
    $controls.LinearAim1.Visibility=$controls.InvertY1.Visibility
    $controls.AbsoluteAim2.Visibility=$controls.InvertY2.Visibility
    $controls.LinearAim2.Visibility=$controls.InvertY2.Visibility
    $controls.GamepadPanel.Visibility=if ($mixed -or $mode -eq 'Gamepad') { 'Visible' } else { 'Collapsed' }
    $controls.JpacPanel.Visibility=if ($mode -eq 'Jpac') { 'Visible' } else { 'Collapsed' }
    $controls.SindenSwitchWeaponOnReload.Visibility=if ($mode -eq 'Sinden') { 'Visible' } else { 'Collapsed' }
    $controls.ModeGuide.Text = if ($mode -eq 'RawInput') {
        'Auto assigns absolute guns in first-use order. For two players, select a second device and use 2 to join.'
    } elseif ($mode -eq 'Sinden') {
        'Start the Sinden software and calibrate with the border visible. Use 1 or Enter to join.'
    } elseif ($mixed) {
        $join=if ($mode -eq 'MouseGamepad') { 'P1 presses 1. P2 presses Menu / Start.' } else { 'P1 presses Menu / Start. P2 presses 2.' }
        "$join Use one XInput controller. RT or A fires, X reloads and Y switches weapons. Mouse defaults are left to fire, right to switch and middle to reload."
    } elseif ($mode -eq 'Gamepad') {
        'Either stick aims. RT or A shoots and selects items. X or LB reloads. Y or RB switches weapons. Menu joins. View or Esc pauses.'
    } elseif ($mode -eq 'Jpac') {
        'Use keyboard mode on your encoder. Assign a different key to each action. Coin keys add credits in Manual credits mode. Controls apply on the next launch.'
    } else { '' }
    $controls.ModeGuide.Visibility = if ($controls.ModeGuide.Text) { 'Visible' } else { 'Collapsed' }
})

$showPage = {
    param([string]$Name)
    foreach ($page in 'Main','Settings','Advanced','Input') {
        $controls[$page+'Page'].Visibility = if ($Name -eq $page) { 'Visible' } else { 'Collapsed' }
    }
    $controls.Status.Text = ''
}
$loadSettings = {
    $controls.Resolution.SelectedItem=$settings.Resolution
    $controls.Scale.SelectedItem=[int]$settings.Scale
    $controls.Quality.SelectedIndex=[int]$settings.Quality
    $controls.Language.SelectedItem=$settings.Language
    $controls.Display.SelectedItem=$settings.Display
    $controls.CrtAspect.SelectedItem=$settings.CrtAspect
    $controls.AbsoluteAim1.IsChecked=$settings.AbsoluteAim1
    $controls.LinearAim1.IsChecked=$settings.LinearAim1
    $controls.AbsoluteAim2.IsChecked=$settings.AbsoluteAim2
    $controls.LinearAim2.IsChecked=$settings.LinearAim2
    & $selectCombo $controls.CoinsPerCredit $settings.CoinsPerCredit
    $controls.InvertY1.IsChecked=$settings.InvertY1
    $controls.InvertY2.IsChecked=$settings.InvertY2
    $controls.VSync.IsChecked=$settings.VSync
    $controls.AudioFix.IsChecked=$settings.StereoFix
    $controls.MuteCreditSounds.IsChecked=$settings.MuteCreditSounds
    & $selectCombo $controls.CreditBudget $settings.CreditBudget
    & $selectCombo $controls.CreditMode $settings.CreditMode
    & $selectCombo $controls.InputMode $settings.InputMode
    foreach ($binding in $jpacCombos.Keys) { & $selectCombo $jpacCombos[$binding] $settings.JpacKeys[$binding] }
    & $selectCombo $controls.GamepadSensitivity $settings.GamepadSensitivity
    & $selectCombo $controls.BorderWidth ([int]$settings.BorderWidth)
    & $selectCombo $controls.MouseRight $settings.MouseRight
    & $selectCombo $controls.MouseMiddle $settings.MouseMiddle
    $controls.MouseReloadR.IsChecked=$settings.MouseReloadR
    $controls.OffscreenReload.IsChecked=$settings.OffscreenReload
    $controls.SindenSwitchWeaponOnReload.IsChecked=$settings.SindenSwitchWeaponOnReload
    & $selectCombo $controls.ReticleSize $settings.ReticleSize
    & $selectCombo $controls.ReticleColor $settings.ReticleColor
    & $selectCombo $controls.ReticleStyle $settings.ReticleStyle
    & $updateReticlePreview
    & $loadGunDevices
}
$controls.Options.Add_Click({ & $loadSettings; & $showPage 'Settings' })
$controls.AdvancedOpen.Add_Click({
    foreach ($field in $advanced.Keys) { & $selectCombo $controls["Adv$field"] $settings[$field] }
    & $showPage 'Advanced'
    [void]$controls.AdvFrameCap.Focus()
})
$controls.AdvancedBack.Add_Click({
    & $showPage 'Settings'
    [void]$controls.AdvancedOpen.Focus()
})
$controls.AdvancedReset.Add_Click({
    foreach ($field in $advanced.Keys) { & $selectCombo $controls["Adv$field"] $advancedDefaults[$field] }
})
$controls.AdvancedSave.Add_Click({
    try {
        $next=$settings.Clone()
        foreach ($field in $advanced.Keys) { $next[$field]=[int]$controls["Adv$field"].SelectedItem.Tag }
        Save-ScarletSettings $root $next
        foreach ($field in $advanced.Keys) { $settings[$field]=$next[$field] }
        & $showPage 'Settings'
        $controls.Status.Text='Advanced graphics saved'
        [void]$controls.AdvancedOpen.Focus()
    } catch { $controls.Status.Text=$_.Exception.Message }
})
$controls.Cancel.Add_Click({
    if ($fromPause) { $window.Close(); return }
    & $showPage 'Main'; [void]$controls.Options.Focus()
})
$controls.InputTest.Add_Click({ & $showPage 'Input' })
$controls.InputBack.Add_Click({ & $showPage 'Main'; [void]$controls.InputTest.Focus() })
$window.FindName('CoffeeLink').Add_Click({
    try {
        $link = [Diagnostics.ProcessStartInfo]::new('https://ko-fi.com/sveakungen')
        $link.UseShellExecute = $true
        [void][Diagnostics.Process]::Start($link)
    } catch { [void][Windows.MessageBox]::Show('Could not open Ko-fi in your browser.', 'Ko-fi') }
})
$controls.Quit.Add_Click({ $window.Close() })
$controls.ApplyPreset.Add_Click({
    $preset = $presets[[string]$controls.Preset.SelectedItem]
    $controls.Resolution.SelectedItem=$preset.Resolution
    $controls.Scale.SelectedItem=[int]$preset.Scale
    $controls.Quality.SelectedIndex=[int]$preset.Quality
    $controls.VSync.IsChecked=$preset.VSync
})
$controls.Save.Add_Click({
    try {
        $changes = @{
            Resolution=[string]$controls.Resolution.SelectedItem
            Scale=[int]$controls.Scale.SelectedItem
            Quality=[int]$controls.Quality.SelectedIndex
            Language=[string]$controls.Language.SelectedItem
            Display=[string]$controls.Display.SelectedItem
            CrtAspect=[string]$controls.CrtAspect.SelectedItem
            AbsoluteAim1=[bool]$controls.AbsoluteAim1.IsChecked
            LinearAim1=[bool]$controls.LinearAim1.IsChecked
            AbsoluteAim2=[bool]$controls.AbsoluteAim2.IsChecked
            LinearAim2=[bool]$controls.LinearAim2.IsChecked
            CoinsPerCredit=[int]$controls.CoinsPerCredit.SelectedItem.Tag
            InvertY1=[bool]$controls.InvertY1.IsChecked
            InvertY2=[bool]$controls.InvertY2.IsChecked
            VSync=[bool]$controls.VSync.IsChecked
            StereoFix=[bool]$controls.AudioFix.IsChecked
            MuteCreditSounds=[bool]$controls.MuteCreditSounds.IsChecked
            CreditMode=[string]$controls.CreditMode.SelectedItem.Tag
            CreditBudget=[int]$controls.CreditBudget.SelectedItem.Tag
            InputMode=[string]$controls.InputMode.SelectedItem.Tag
            GamepadSensitivity=[int]$controls.GamepadSensitivity.SelectedItem.Tag
            BorderWidth=[int]$controls.BorderWidth.SelectedItem.Tag
            MouseRight=$controls.MouseRight.SelectedItem.Tag
            MouseMiddle=$controls.MouseMiddle.SelectedItem.Tag
            MouseReloadR=[bool]$controls.MouseReloadR.IsChecked
            OffscreenReload=[bool]$controls.OffscreenReload.IsChecked
            SindenSwitchWeaponOnReload=[bool]$controls.SindenSwitchWeaponOnReload.IsChecked
            Gun1=[string]$controls.Gun1.SelectedItem.Tag
            Gun2=[string]$controls.Gun2.SelectedItem.Tag
            ReticleStyle=[string]$controls.ReticleStyle.SelectedItem.Tag
            ReticleColor=[string]$controls.ReticleColor.SelectedItem.Tag
            ReticleSize=[int]$controls.ReticleSize.SelectedItem.Tag
        }
        $next=$settings.Clone()
        foreach ($key in $changes.Keys) { $next[$key]=$changes[$key] }
        $next.JpacKeys = Get-ScarletJpacDefaults
        foreach ($binding in $jpacCombos.Keys) { $next.JpacKeys[$binding] = $jpacCombos[$binding].SelectedItem.Tag }
        Save-ScarletSettings $root $next
        if ($fromPause) {
            $style=[array]::IndexOf(@((Get-ScarletReticleStyles).Keys),$next.ReticleStyle)
            $color=[array]::IndexOf(@((Get-ScarletReticleColors).Keys),$next.ReticleColor)
            Set-ScarletFile (Join-Path $root "Local/.pause-controls-$PauseSession.ini") (@('[Controls]',"Style=$style",
                "Color=$color","Size=$($next.ReticleSize)","Sensitivity=$($next.GamepadSensitivity)",
                "AbsoluteAim1=$([int]$next.AbsoluteAim1)","AbsoluteAim2=$([int]$next.AbsoluteAim2)",
                "LinearAim1=$([int]$next.LinearAim1)","LinearAim2=$([int]$next.LinearAim2)",
                "InvertY1=$([int]$next.InvertY1)","InvertY2=$([int]$next.InvertY2)") -join "`r`n")
            $window.Close()
            return
        }
        foreach ($key in $next.Keys) { $settings[$key]=$next[$key] }
        & $showPage 'Main'
        $controls.Status.Text = 'Settings saved'
        [void]$controls.Options.Focus()
    } catch { $controls.Status.Text=$_.Exception.Message }
})
$controls.Target.Add_MouseMove({
    param($sender,$eventArgs)
    $position=$eventArgs.GetPosition($sender)
    $controls.InputStatus.Text='Pointer {0:0}, {1:0}' -f $position.X,$position.Y
})
$controls.Target.Add_MouseDown({
    param($sender,$eventArgs)
    $position=$eventArgs.GetPosition($sender)
    $controls.InputStatus.Text='{0} button at {1:0}, {2:0}' -f $eventArgs.ChangedButton,$position.X,$position.Y
    [Windows.Controls.Canvas]::SetLeft($controls.Dot,$position.X-6)
    [Windows.Controls.Canvas]::SetTop($controls.Dot,$position.Y-6)
    $controls.Dot.Visibility='Visible'
})
$run = @{ Child=$null; Lock=$null }
$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
    if (!$run.Child.HasExited) { return }
    $timer.Stop()
    $code=$run.Child.ExitCode
    $run.Child.Dispose()
    $run.Lock.Dispose()
    $run.Child=$run.Lock=$null
    $controls.Play.IsEnabled=$controls.Options.IsEnabled=$controls.GameLibrary.IsEnabled=$true
    $window.WindowState='Normal'
    [void]$window.Activate()
    $controls.Status.Text = if ($code) { "Game exited with code $code. See Local/Logs." } else { 'Game closed' }
    try {
        $saved=Get-ScarletSettings $root
        foreach ($key in $saved.Keys) { $settings[$key]=$saved[$key] }
    } catch { $controls.Status.Text=$_.Exception.Message }
})
$controls.Play.Add_Click({
    if ($run.Child) { return }
    try {
        $run.Lock = [IO.File]::Open((Join-Path $root 'Local/Run.lock'),'OpenOrCreate','ReadWrite','None')
        $launch = New-ScarletStartInfo $root $settings
        if ($launch.AudioWarning) {
            $message = "$($launch.AudioWarning)`n`nStart with original audio for this session? Your saved setting will stay enabled."
            $choice = [Windows.MessageBox]::Show($window,$message,'Scarlet Dawn audio','YesNo','Warning','Yes')
            if ($choice -ne 'Yes') {
                $run.Lock.Dispose()
                $run.Lock=$null
                $controls.Status.Text='Launch cancelled. Turn off Apply stereo sound fix in Settings to use original audio by default.'
                return
            }
        }
        $run.Child = [Diagnostics.Process]::Start($launch.Process)
        $controls.Play.IsEnabled=$controls.Options.IsEnabled=$controls.GameLibrary.IsEnabled=$false
        $window.WindowState='Minimized'
        $timer.Start()
    } catch {
        if ($run.Lock) { $run.Lock.Dispose(); $run.Lock=$null }
        $controls.Status.Text = $_.Exception.Message
    }
})
$window.Add_Closing({
    param($sender,$eventArgs)
    if ($run.Child) {
        $eventArgs.Cancel=$true
        $controls.Status.Text='Close Scarlet Dawn before exiting the launcher.'
    }
})
$window.Add_PreviewKeyDown({
    param($sender,$eventArgs)
    if ($eventArgs.Key -ne 'Escape' -or @($controls.Values | Where-Object {
        $_ -is [Windows.Controls.ComboBox] -and $_.IsDropDownOpen
    }).Count -or @($jpacCombos.Values | Where-Object IsDropDownOpen).Count) { return }
    if ($controls.MainPage.IsVisible) { $window.Close() }
    elseif ($controls.AdvancedPage.IsVisible) { & $showPage 'Settings'; [void]$controls.AdvancedOpen.Focus() }
    elseif ($fromPause) { $window.Close() }
    else { & $showPage 'Main' }
    $eventArgs.Handled=$true
})
if (!$fromPause -and !$managed) {
    . (Join-Path $PSScriptRoot 'scarlet-update.ps1')
    $controls.GameLibrary=Add-Hotd4GameSwitcher $window $controls.MainPage $root Scarlet $controls.Play $controls.Options
    Add-HotdUpdater $window $controls.MainPage $root
}
$window.Add_ContentRendered({
    if ($StartMode -in 'Settings','PauseSettings') { & $loadSettings; & $showPage 'Settings'; [void]$controls.Resolution.Focus() }
    else { [void]$controls.Play.Focus() }
})
function Set-ArcadeHome($Window) {
    # Keep launcher geometry independent of the game's display mode.
    $desk = [Windows.SystemParameters]::WorkArea
    $fit = [Math]::Min(1.0, [Math]::Min(($desk.Width - 48) / 1080, ($desk.Height - 84) / 694))
    $window.WindowStyle = 'SingleBorderWindow'
    $window.WindowState = 'Normal'
    $window.ResizeMode = 'CanMinimize'
    $window.Topmost = $false
    $window.MinWidth = $window.MinHeight = 0
    $window.ClearValue([Windows.Window]::LeftProperty)
    $window.ClearValue([Windows.Window]::TopProperty)
    $window.WindowStartupLocation = 'CenterScreen'
    $window.Content.Width = [Math]::Floor(1080 * $fit)
    $window.Content.Height = [Math]::Floor(694 * $fit)
    $window.SizeToContent = 'WidthAndHeight'
    $window.Background = '#0E0F1D'
    # Native Windows caption. Preserve the system menu, keyboard and Snap behavior.
    try {
        if(!('LauncherUI.SveaTitleBar' -as [type])){
            Add-Type -Name SveaTitleBar -Namespace LauncherUI -MemberDefinition @'
// Windows uses COLORREF (BGR). Keep native system buttons and hit testing.
[System.Runtime.InteropServices.DllImport("dwmapi.dll")]
private static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attribute, ref int value, int bytes);
public static int LastResult = int.MinValue;
public static void Apply(System.IntPtr hwnd, bool contrast)
{
    if (hwnd == System.IntPtr.Zero) return;
    try {
        int dark = contrast ? 0 : 1;
        int caption = contrast ? -1 : 0x140502;
        int text = contrast ? -1 : 0xFFFAF8;
        int border = contrast ? -1 : 0x543C26;
        DwmSetWindowAttribute(hwnd, 20, ref dark, 4);
        LastResult = DwmSetWindowAttribute(hwnd, 35, ref caption, 4)
                   | DwmSetWindowAttribute(hwnd, 36, ref text, 4)
                   | DwmSetWindowAttribute(hwnd, 34, ref border, 4);
    } catch (System.DllNotFoundException) {
    } catch (System.EntryPointNotFoundException) {}
}
'@
        }
        $window.Add_SourceInitialized({
            param($sender,$eventArgs)
            $handle=[Windows.Interop.WindowInteropHelper]::new($sender).Handle
            [LauncherUI.SveaTitleBar]::Apply($handle,[Windows.SystemParameters]::HighContrast)
        })
    } catch { Write-Verbose $_.Exception.Message }
    $panel=$Window.FindName('MainPage')
    $page=[Windows.Markup.XamlReader]::Parse(@'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="#0B0C18" TextElement.Foreground="#FAFAFC" TextElement.FontFamily="Segoe UI">
    <Grid.Resources>
        <Style x:Key="Action" TargetType="Button">
            <Setter Property="Background" Value="#292743"/>
            <Setter Property="Foreground" Value="#F6F6F8"/>
            <Setter Property="FontSize" Value="15"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="BorderBrush" Value="#555174"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Surface" Background="{TemplateBinding Background}" CornerRadius="8"
                                BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}">
                            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Center" RecognizesAccessKey="True"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Surface" Property="BorderBrush" Value="#FFA797"/>
                                <Setter TargetName="Surface" Property="Opacity" Value="0.84"/>
                            </Trigger>
                            <Trigger Property="IsKeyboardFocused" Value="True">
                                <Setter TargetName="Surface" Property="BorderBrush" Value="#FFF2E8"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Surface" Property="Opacity" Value="0.65"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Surface" Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="Nav" TargetType="Button" BasedOn="{StaticResource Action}">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="BorderBrush" Value="Transparent"/>
            <Setter Property="Foreground" Value="#D7D8E0"/>
            <Setter Property="FontWeight" Value="Normal"/>
        </Style>
        <Style x:Key="Key" TargetType="Border">
            <Setter Property="Background" Value="#1E2239"/>
            <Setter Property="BorderBrush" Value="#454865"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="7"/>
            <Setter Property="Padding" Value="16,0"/>
            <Setter Property="Height" Value="40"/>
            <Setter Property="TextElement.FontWeight" Value="SemiBold"/>
        </Style>
    </Grid.Resources>
    <Grid>
        <Viewbox x:Name="HomeContent" Stretch="Uniform">
            <Canvas Width="1080" Height="694" Background="#0B0C18">
                <Border Width="1080" Height="73" Background="#0E0F1D" BorderBrush="#34324C" BorderThickness="0,0,0,1"/>
                <StackPanel Canvas.Left="31" Canvas.Top="18" Orientation="Horizontal">
                    <Path Fill="#C12639" Margin="0,4,-7,0" Data="M0,0 H10 L21,15 10,30 H0 L11,15 Z"/>
                    <Path Fill="#FF695D" Margin="0,4,-7,0" Data="M0,0 H10 L21,15 10,30 H0 L11,15 Z"/>
                    <Path Fill="#FFA797" Margin="0,4,13,0" Data="M0,0 H10 L21,15 10,30 H0 L11,15 Z"/>
                    <StackPanel>
                        <TextBlock Text="SCARLET" FontSize="20" FontFamily="Segoe UI Black"/>
                        <TextBlock Text="A R C A D E" FontSize="11" Foreground="#FF695D"/>
                    </StackPanel>
                </StackPanel>
                <StackPanel x:Name="Navigation" Orientation="Horizontal" Canvas.Left="212" Canvas.Top="13" Height="47">
                    <TextBlock Text="&#9655;   Play" Width="100" TextAlignment="Center" FontSize="16" FontWeight="SemiBold" VerticalAlignment="Center" Foreground="#FF695D"/>
                </StackPanel>
                <Rectangle Canvas.Left="217" Canvas.Top="70" Height="3" Width="90" Fill="#FF695D"/>
                <StackPanel x:Name="Exit" Canvas.Right="28" Canvas.Top="13"/>
                <Grid Canvas.Left="32" Canvas.Top="95" Width="1016" Height="390">
                    <Grid.Clip><RectangleGeometry Rect="0,0,1016,390" RadiusX="17" RadiusY="17"/></Grid.Clip>
                    <Rectangle Fill="#252731"/>
                    <Image x:Name="BackgroundShot" Stretch="UniformToFill"/>
                    <Rectangle>
                        <Rectangle.Fill>
                            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                                <GradientStop Color="#FF23213E" Offset="0"/>
                                <GradientStop Color="#F318172D" Offset="0.30"/>
                                <GradientStop Color="#00191637" Offset="0.57"/>
                            </LinearGradientBrush>
                        </Rectangle.Fill>
                    </Rectangle>
                    <Border BorderBrush="#484563" BorderThickness="1" CornerRadius="17"/>
                    <Canvas>
                        <TextBlock Canvas.Left="29" Canvas.Top="29" Text="LOCAL PLAY" FontWeight="SemiBold" Foreground="#FF695D" FontSize="12"/>
                        <TextBlock Canvas.Left="27" Canvas.Top="50" Text="House of the Dead&#10;Scarlet Dawn" FontSize="26" FontFamily="Segoe UI Black" LineHeight="32" LineStackingStrategy="BlockLineHeight"/>
                        <Button x:Name="DisplayCard" Canvas.Left="29" Canvas.Top="116" Style="{StaticResource Action}" Width="306" Height="68" Background="#CC151429">
                            <Grid Width="266">
                                <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE7F4;" VerticalAlignment="Center" FontSize="22" Foreground="#FFA797"/>
                                <StackPanel Margin="38,0,18,0">
                                    <TextBlock Text="DISPLAY" Foreground="#FFA797" FontSize="11"/>
                                    <TextBlock x:Name="DisplaySummary" FontSize="15" TextTrimming="CharacterEllipsis" Margin="0,3,0,0"/>
                                </StackPanel>
                                <TextBlock Text="&#8250;" HorizontalAlignment="Right" VerticalAlignment="Center" FontSize="25"/>
                            </Grid>
                        </Button>
                        <TextBlock Canvas.Left="29" Canvas.Top="198" Text="Use Input Test to check your aim.&#10;Set the display and sound in Settings." FontSize="14" TextWrapping="Wrap" Width="350" Foreground="#D7D8E0" LineHeight="21"/>
                        <StackPanel Canvas.Left="29" Canvas.Top="252" x:Name="Start" Width="306"/>
                        <UniformGrid Canvas.Left="29" Canvas.Top="315" x:Name="Tools" Rows="1" Width="306" Height="44"/>
                    </Canvas>
                </Grid>
                <TextBlock Text="Quick guide" Canvas.Left="32" Canvas.Top="508" FontSize="20" FontWeight="SemiBold"/>
                <UniformGrid Rows="1" Canvas.Left="32" Canvas.Top="560" Width="1016" Height="40" TextElement.FontSize="14">
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="Tab" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Navigate" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="Enter" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Select" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="↑  ↓" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Move" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="Esc" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Back" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                </UniformGrid>
                <Rectangle Width="1016" Height="1" Canvas.Left="32" Canvas.Top="637" Fill="#373943"/>
                <TextBlock Canvas.Left="32" Canvas.Top="655" Text="HOUSE OF THE DEAD: SCARLET DAWN    /    ARCADE" FontSize="13" Foreground="#BBBDCA"/>
                <StackPanel x:Name="Support" Canvas.Right="32" Canvas.Top="643"/>
                <StackPanel x:Name="ArtActions" Canvas.Left="370" Canvas.Top="504" Orientation="Horizontal"/>
            </Canvas>
        </Viewbox>
    </Grid>
</Grid>
'@)
    if($Window.Resources.Contains("ManorPng")){
        $stream=$null
        try {
            $image=[Windows.Media.Imaging.BitmapImage]::new()
            $image.BeginInit()
            $image.CacheOption='OnLoad'
            $stream=[IO.MemoryStream]::new([Convert]::FromBase64String($Window.Resources["ManorPng"]))
            $image.StreamSource=$stream
            $image.EndInit()
            $page.FindName('BackgroundShot').Source=$image
        } catch {Write-Verbose $_.Exception.Message}
        finally {if($stream){$stream.Dispose()}}
    }
    # The optional launcher override is independent of the installed resources.
    $shot=$page.FindName('BackgroundShot')
    $dir=if($env:SVEA_ARTWORK){$env:SVEA_ARTWORK}else{Join-Path $env:LOCALAPPDATA 'Sveakungen Arcade\Artwork\scarlet'}
    $backdrop=$window.FindName('Backdrop')
    if(!$backdrop){$backdrop=[Windows.Controls.Border]::new()}
    $pictures=[Collections.Generic.List[Windows.Controls.Image]]::new()
    $original=$shot.Source
    $oldBrush=if($backdrop){$backdrop.Background}
    if($env:SVEA_HIDE_DEFAULTS -eq '1'){$original=$null;$oldBrush=$null}
    $reload={
        $override=$null
        $shot.Source=$original
        if($backdrop){$backdrop.Background=$oldBrush}
        foreach($key in @('launcher','settings')){
            $custom=Join-Path $dir ($key+'.png')
            if(![IO.File]::Exists($custom)){continue}
            try {
                $bmp=[Windows.Media.Imaging.BitmapImage]::new()
                $bmp.BeginInit()
                $bmp.CreateOptions='IgnoreImageCache'
                $bmp.CacheOption='OnLoad'
                $bmp.UriSource=[Uri]::new($custom)
                $bmp.EndInit()
                $bmp.Freeze()
                if($key -eq 'launcher'){$shot.Source=$bmp}
                elseif($backdrop){
                    $fill=[Windows.Media.ImageBrush]::new($bmp)
                    $fill.Stretch='UniformToFill'
                    $backdrop.Background=$fill
                    $override=$bmp
                }
            }catch{Write-Verbose $_.Exception.Message}
        }
        foreach($picture in $pictures){$picture.Source=if($override){$override}else{$shot.Source}}
    }.GetNewClosure()
    & $reload
    $artButton=[Windows.Controls.Button]::new()
    $artButton.Content='Artwork'
    $artButton.HorizontalAlignment='Right'
    $artButton.VerticalAlignment='Top'
    $artButton.Margin='0,14,16,0'
    $artButton.Width=112
    $artButton.Height=38
    $artButton.Background='#ED151822'
    $artButton.Foreground='White'
    $artButton.BorderBrush='#687180'
    $artButton.FontSize=15
    $artMenu=[Windows.Controls.ContextMenu]::new()
    $artMenu.PlacementTarget=$artButton
    $artMenu.Placement='Bottom'
    $artKeys=@('launcher')
    if($backdrop){$artKeys+='settings'}
    foreach($slot in $artKeys){
        foreach($remove in @($false,$true)){
            $item=[Windows.Controls.MenuItem]::new()
            $item.Header=if($remove){"Reset $slot image"}else{"Choose $slot image..."}
            $item.Add_Click({
                try{
                    $dest=Join-Path $dir ($slot+'.png')
                    if($remove){
                        if([IO.File]::Exists($dest)){[IO.File]::Delete($dest)}
                    }else{
                        $picker=[Microsoft.Win32.OpenFileDialog]::new()
                        $picker.Filter='Pictures|*.png;*.jpg;*.jpeg;*.bmp'
                        if(!$picker.ShowDialog($window)){return}
                        $photo=[Windows.Media.Imaging.BitmapImage]::new()
                        $photo.BeginInit()
                        $photo.CacheOption='OnLoad'
                        $photo.CreateOptions='IgnoreImageCache'
                        $photo.UriSource=[Uri]::new($picker.FileName)
                        $photo.EndInit()
                        $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
                        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($photo))
                        [void][IO.Directory]::CreateDirectory($dir)
                        $temp=$dest+'.'+[guid]::NewGuid().ToString('N')
                        try{
                            $fs=[IO.File]::Create($temp)
                            try{$encoder.Save($fs)}finally{$fs.Dispose()}
                            if([IO.File]::Exists($dest)){[IO.File]::Replace($temp,$dest,$temp+'.bak');[IO.File]::Delete($temp+'.bak')}
                            else{[IO.File]::Move($temp,$dest)}
                        }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
                    }
                    & $reload
                }catch{[void][Windows.MessageBox]::Show($_.Exception.Message,'Artwork')}
            }.GetNewClosure())
            [void]$artMenu.Items.Add($item)
        }
    }
    $artButton.ContextMenu=$artMenu
    $artButton.Add_Click({
        $artMenu.IsOpen=$true
    }.GetNewClosure())
    $resetArt=[Windows.Controls.Button]::new()
    $resetArt.Content='Reset art'
    $resetArt.Add_Click({
        $artMenu.Items[1].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
    }.GetNewClosure())
    $row=$page.FindName('ArtActions')
    foreach($choice in $artButton,$resetArt){
        $choice.Style=$page.FindResource('Action')
        $choice.Width=132
        $choice.Height=32
        $choice.Margin='0,0,10,0'
        $choice.FontSize=14
        $choice.Foreground='#DED5FA'
        $choice.Background='#201F36'
        $choice.BorderBrush='#494463'
        [void]$row.Children.Add($choice)
    }

    # Keep the original controls, keyboard handlers and dynamic updater labels.
    $buttons=@($panel.Children | Where-Object {$_ -is [Windows.Controls.Button]})
    foreach($btn in $buttons){
        if($btn.Name -and !$Window.FindName($btn.Name)){
            $Window.RegisterName($btn.Name,$btn)
        }
        $panel.Children.Remove($btn)
        $slot='Tools'
        $btn.Style=$page.FindResource('Action')
        $btn.Padding='6,0'
        $btn.Margin='2,0,2,0'
        $btn.Height=44
        $btn.MinWidth=0
        $btn.FontSize=15
        $btn.HorizontalAlignment='Stretch'
        if($btn.Name -in 'Play','Arcade'){
            $slot='Start'
            $btn.Height=53
            $btn.Margin='0'
            $btn.Content='▷   Play Arcade'
            $btn.Background='#FF695D'
            $btn.Foreground='#101114'
            $btn.FontSize=18
            $btn.BorderBrush='#FFA797'
        } elseif($btn.Name -in 'Options','Quit','Updates','Achievements','ModelViewer','PlayLogged'){
            $slot=if($btn.Name -eq 'Quit'){'Exit'}else{'Navigation'}
            $btn.Style=$page.FindResource('Nav')
            $btn.Height=46
            $btn.Margin='4,0'
            $btn.Padding='9,0'
            if($btn.Name -eq 'Options'){$btn.Content='⚙   Settings'}
            if($btn.Name -eq 'Quit'){$btn.Content='Quit    ×'}
            if($btn.Name -eq 'PlayLogged'){$btn.Content='Frame logging';$btn.ToolTip='Play with frame logging'}
        } elseif($btn.Name -eq 'GameLibrary'){$btn.Content='Game Library'}
        [void]$page.FindName($slot).Children.Add($btn)
    }
    $optionsButton=$Window.FindName('Options')
    $page.FindName('DisplayCard').Add_Click({
        $optionsButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    }.GetNewClosure())
    $summary=$page.FindName('DisplaySummary')
    $modeBox=$Window.FindName('Display')
    $resolutionBox=$Window.FindName('Resolution')
    $refreshSummary={
        $values=foreach($box in @($resolutionBox,$modeBox)){
            if($box -and $box.Text){$box.Text}
            elseif($box -and $box.SelectedItem){$box.SelectedItem.Content}
        }
        $summary.Text=if($values){$values -join '   /   '}else{'Resolution & window mode'}
    }.GetNewClosure()
    $page.Add_IsVisibleChanged({ & $refreshSummary }.GetNewClosure())
    & $refreshSummary
    $coffee=$Window.FindName('CoffeeLink')
    if($coffee){
        $coffee.Parent.Children.Remove($coffee)
        $coffee.Margin='0'
        [void]$page.FindName('Support').Children.Add($coffee)
    }
    $binding=[Windows.Data.Binding]::new('Visibility')
    $binding.Source=$panel
    [void]$page.SetBinding([Windows.UIElement]::VisibilityProperty,$binding)
    $frame=$Window.FindName('SindenFrame')
    [void]$Window.Content.Children.Add($page)
    # Reuse the game's live settings controls and navigation.
    $views=@(
        @{Node='SettingsPage';Title='Graphics';Links='AdvancedOpen';Actions='Cancel Save'}
        @{Node='AdvancedPage';Title='Advanced settings';Actions='AdvancedBack AdvancedReset AdvancedSave'}
    )
    foreach($view in $views){
        $skin=[Windows.Markup.XamlReader]::Parse(@'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="#0B0C18" TextElement.FontFamily="Segoe UI" TextElement.Foreground="White">
 <Grid.Resources>
  <Style x:Key="Command" TargetType="Button">
   <Setter Property="Background" Value="#292743"/><Setter Property="Foreground" Value="White"/>
   <Setter Property="FontFamily" Value="Segoe UI Semibold"/><Setter Property="FontSize" Value="16"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Button">
     <Border x:Name="Frame" CornerRadius="7" Background="{TemplateBinding Background}" BorderBrush="#41434D" BorderThickness="1" Padding="8,0">
      <Viewbox StretchDirection="DownOnly"><ContentPresenter RecognizesAccessKey="True"/></Viewbox>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="#FFA797"/></Trigger>
      <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="#FFA797"/><Setter TargetName="Frame" Property="BorderThickness" Value="2"/></Trigger>
      <Trigger Property="IsPressed" Value="True"><Setter Property="Opacity" Value=".72"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value=".45"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
 <Style TargetType="ComboBox">
            <Setter Property="Height" Value="44"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Margin" Value="0,4,0,12"/>
            <Setter Property="Padding" Value="12,0,6,0"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
            <Setter Property="Foreground" Value="#F0EFEB"/>
            <Setter Property="Background" Value="#25252D"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBox">
                        <Grid>
                            <ToggleButton Focusable="False" ClickMode="Press"
                                IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                                <ToggleButton.Template>
                                    <ControlTemplate TargetType="ToggleButton">
                                        <Border Background="#25252D" BorderThickness="1" BorderBrush="#80717A">
                                            <Path Data="M 0 0 L 5 5 L 10 0" Stroke="#F0EFEB" StrokeThickness="1.5"
                                                  HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,15,0"/>
                                        </Border>
                                    </ControlTemplate>
                                </ToggleButton.Template>
                            </ToggleButton>
                            <ContentPresenter x:Name="Selection" IsHitTestVisible="False" Margin="12,0,35,0" VerticalAlignment="Center"
                                Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
                            <TextBox x:Name="PART_EditableTextBox" Visibility="Collapsed" Margin="11,1,32,1" Padding="0"
                                     VerticalContentAlignment="Center" Background="Transparent" BorderThickness="0"
                                     Foreground="{TemplateBinding Foreground}" CaretBrush="#F0EFEB"
                                     IsReadOnly="{TemplateBinding IsReadOnly}"/>
                            <Border x:Name="FocusBorder" IsHitTestVisible="False" BorderBrush="Transparent" BorderThickness="1"/>
                            <Popup Name="PART_Popup" Placement="Bottom" AllowsTransparency="True"
                                   IsOpen="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}" Focusable="False">
                                <Border Background="#25252D" BorderBrush="#80717A" BorderThickness="1"
                                        MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}">
                                    <ScrollViewer MaxHeight="{TemplateBinding MaxDropDownHeight}">
                                        <ItemsPresenter KeyboardNavigation.DirectionalNavigation="Contained"/>
                                    </ScrollViewer>
                                </Border>
                            </Popup>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsEditable" Value="True">
                                <Setter TargetName="Selection" Property="Visibility" Value="Collapsed"/>
                                <Setter TargetName="PART_EditableTextBox" Property="Visibility" Value="Visible"/>
                            </Trigger>
                            <Trigger Property="IsKeyboardFocusWithin" Value="True">
                                <Setter TargetName="FocusBorder" Property="BorderBrush" Value="#FF695D"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="ComboBoxItem">
            <Setter Property="Foreground" Value="#F0EFEB"/>
            <Setter Property="Padding" Value="12,8"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBoxItem">
                        <Border x:Name="Item" Background="Transparent" Padding="{TemplateBinding Padding}">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="Item" Property="Background" Value="#185249"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
 </Grid.Resources>
 <Viewbox>
  <Canvas Width="1080" Height="694">
   <Border Width="1080" Height="73" Background="#0E0F1D" BorderBrush="#34324C" BorderThickness="0,0,0,1"/>
   <StackPanel Canvas.Left="31" Canvas.Top="22" Orientation="Horizontal">
    <Path Fill="#C12639" Margin="0,0,-6,0" Data="M0,0 H8 L18,14 8,28 H0 L10,14 Z"/>
    <Path Fill="#FF695D" Margin="0,0,-6,0" Data="M0,0 H8 L18,14 8,28 H0 L10,14 Z"/>
    <Path Fill="#FFA797" Data="M0,0 H8 L18,14 8,28 H0 L10,14 Z"/>
   </StackPanel>
   <TextBlock Canvas.Left="86" Canvas.Top="15" Text="SCARLET" FontFamily="Segoe UI Black" FontSize="18" Foreground="White"/>
   <TextBlock Canvas.Left="87" Canvas.Top="40" Text="A R C A D E" FontSize="11" Foreground="#FF695D"/>
   <Border Canvas.Left="228" Width="123" Height="73" BorderBrush="#FF695D" BorderThickness="0,0,0,3">
    <TextBlock Text="Settings" VerticalAlignment="Center" HorizontalAlignment="Center" FontFamily="Segoe UI Semibold" FontSize="17" Foreground="#FF695D"/>
   </Border>
   <Button x:Name="PickPicture" Canvas.Left="758" Canvas.Top="16" Width="150" Height="41" Content="Settings art" Style="{StaticResource Command}"/>
   <Button x:Name="ResetPicture" Canvas.Left="919" Canvas.Top="16" Width="129" Height="41" Content="Reset art" Style="{StaticResource Command}"/>
   <StackPanel x:Name="Rail" Canvas.Left="32" Canvas.Top="95" Width="274">
    <Grid Height="145" Background="#20212A" ClipToBounds="True">
     <Image x:Name="Picture" Stretch="UniformToFill"/>
     <Border><Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#00101114" Offset="0.2"/><GradientStop Color="#FA101114" Offset="1"/></LinearGradientBrush></Border.Background></Border>
     <TextBlock Text="Scarlet Dawn" Foreground="White" FontFamily="Segoe UI Black" FontSize="18" Margin="13,0,6,14" VerticalAlignment="Bottom"/>
    </Grid>
    <TextBlock Text="ARCADE   /   SETTINGS" Foreground="#FF695D" FontSize="12" FontWeight="SemiBold" Margin="0,20,0,12"/>
    <StackPanel x:Name="Links"/>
    <Viewbox x:Name="Tools" Width="274" MaxHeight="298" StretchDirection="DownOnly" Margin="0,8,0,0"/>
    <TextBlock x:Name="Feedback" TextWrapping="Wrap" Foreground="#CBD1E0" FontSize="14" Margin="0,12,0,0"/>
   </StackPanel>
   <Border x:Name="Card" Canvas.Left="330" Canvas.Top="95" Width="718" Height="511" CornerRadius="12" Background="#191A2B" BorderBrush="#383944" BorderThickness="1" Padding="22,16">
    <DockPanel>
     <TextBlock x:Name="Heading" DockPanel.Dock="Top" FontFamily="Segoe UI Semibold" FontSize="25" Foreground="White" Margin="0,0,0,14"/>
     <Grid x:Name="Body"/>
    </DockPanel>
   </Border>
   <Border x:Name="Divider" Canvas.Left="32" Canvas.Top="622" Width="1016" Height="1" Background="#383944"/>
   <StackPanel x:Name="Commands" Canvas.Left="32" Canvas.Top="637" Orientation="Horizontal"/>
  </Canvas>
 </Viewbox>
</Grid>
'@)
        [void]$pictures.Add($skin.FindName('Picture'))
        $skin.FindName('PickPicture').Add_Click({
            $artMenu.Items[2].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        }.GetNewClosure())
        $skin.FindName('ResetPicture').Add_Click({
            $artMenu.Items[3].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        }.GetNewClosure())
        $body=$skin.FindName('Body')
        $card=$skin.FindName('Card')
        $heading=$skin.FindName('Heading')
        $heading.Text=$view.Title
        $section=$Window.FindName($view.Node)
        $section.Parent.Children.Remove($section)
        $visibility=[Windows.Data.Binding]::new('Visibility')
        $visibility.Source=$section
        [void]$skin.SetBinding([Windows.UIElement]::VisibilityProperty,$visibility)
        if($view.Wide){
            $skin.FindName('Rail').Visibility='Collapsed'
            $skin.FindName('Divider').Visibility='Collapsed'
            $heading.Visibility='Collapsed'
            [Windows.Controls.Canvas]::SetLeft($card,32)
            $card.Width=1016
            $card.Height=575
            $card.Padding='0'
            $section.Margin='0'
            $section.Background='#191A2B'
            $section.BorderBrush='#383944'
            [void]$body.Children.Add($section)
        }else{
            $stack=if($section -is [Windows.Controls.ScrollViewer]){$section.Content}else{$section}
            foreach($item in $stack.Children){
                if($item -is [Windows.Controls.TextBlock] -and $item.FontSize -ge 21 -and !$item.Name){
                    $item.Visibility='Collapsed'
                    break
                }
            }
            foreach($group in 'Links','Actions'){
                if(!$view[$group]){continue}
                $side=$group -eq 'Links'
                $holder=if($side){$skin.FindName('Links')}else{$skin.FindName('Commands')}
                $choices=$view[$group].Split(' ')
                foreach($id in $choices){
                    $command=$Window.FindName($id)
                    $command.Parent.Children.Remove($command)
                    $command.Style=$skin.FindResource('Command')
                    $command.HorizontalAlignment='Stretch'
                    $command.Width=if($side){274}else{[math]::Floor(1028/$choices.Count)-12}
                    $command.Margin=if($side){'0,0,0,7'}else{'0,0,12,0'}
                    $command.Height=if($side){44}else{46}
                    $command.FontSize=16
                    $command.Background='#292743'
                    $command.Foreground='White'
                    if(!$side -and $choices.Count -gt 1 -and $id -eq $choices[-1]){
                        $command.Background='#FF695D'
                        $command.Foreground='#101114'
                    }
                    [void]$holder.Children.Add($command)
                }
            }
            if($view.Tools){
                $tool=$Window.FindName($view.Tools)
                $tool.Parent.Children.Remove($tool)
                $tool.Margin='0'
                $skin.FindName('Tools').Child=$tool
            }
            if($section -is [Windows.Controls.ScrollViewer]){
                [void]$body.Children.Add($section)
            }else{
                $scroll=[Windows.Controls.ScrollViewer]::new()
                $scroll.VerticalScrollBarVisibility='Auto'
                $scroll.HorizontalScrollBarVisibility='Disabled'
                $scroll.Focusable=$false
                $scroll.Content=$section
                [void]$body.Children.Add($scroll)
            }
        }
        $binding=[Windows.Data.Binding]::new('Text')
        $binding.Source=$Window.FindName('Status')
        [void]$skin.FindName('Feedback').SetBinding([Windows.Controls.TextBlock]::TextProperty,$binding)
        [Windows.Controls.Panel]::SetZIndex($skin,10)
        [void]$Window.Content.Children.Add($skin)
    }
    & $reload
    if($frame){[Windows.Controls.Panel]::SetZIndex($frame,100)}
}
if(!$fromPause){Set-ArcadeHome $window}
[void]$window.ShowDialog()
