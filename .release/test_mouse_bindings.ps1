$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scarlet-settings.ps1')
$test=Join-Path ([IO.Path]::GetTempPath()) ('ScarletMouse-'+[guid]::NewGuid().ToString('N'))
$local=Join-Path $test 'Local'
$file=Join-Path $local 'Settings.json'
[void][IO.Directory]::CreateDirectory($local)
try {
    [IO.File]::WriteAllText($file,'{"InputMode":"Sinden","SindenSwitchWeaponOnReload":true,"OffscreenReload":false}')
    $s=Get-ScarletSettings $test
    if ($s.MouseRight -ne 'Default' -or $s.MouseMiddle -ne 'Default' -or $s.MouseReloadR) { throw 'Legacy defaults changed' }
    $s.InputMode='Mouse'
    foreach ($value in 'None','Default','Weapon','Reload') {
        $s.MouseRight=$value
        $s.MouseMiddle='Weapon'
        $s.MouseReloadR=($value -eq 'Reload')
        Save-ScarletSettings $test $s
        $read=Get-ScarletSettings $test
        foreach ($k in 'MouseRight','MouseMiddle','MouseReloadR','OffscreenReload','SindenSwitchWeaponOnReload','InputMode') {
            if ($s[$k] -ne $read[$k]) { throw "Setting lost: $k" }
        }
    }
    foreach ($mode in 'MouseGamepad','GamepadMouse') {
        $s.InputMode=$mode
        $s.InvertY1=$true
        $s.GamepadSensitivity=125
        Save-ScarletSettings $test $s
        $read=Get-ScarletSettings $test
        foreach ($k in 'InputMode','MouseRight','MouseMiddle','MouseReloadR','InvertY1','GamepadSensitivity') {
            if ($s[$k] -ne $read[$k]) { throw "Mixed controls lost $k" }
        }
    }
    foreach ($field in 'MouseRight','MouseMiddle','MouseReloadR') {
        $invalid=$s.Clone()
        $invalid[$field]='bad'
        $accepted=$false
        try { Assert-ScarletSettings $invalid; $accepted=$true } catch {}
        if ($accepted) { throw "Invalid value accepted: $field" }
    }
    'PASS mouse binding defaults, persistence, lightgun isolation and validation'
} finally {
    [IO.Directory]::Delete($test,$true)
}
