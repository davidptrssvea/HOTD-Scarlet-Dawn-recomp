$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scarlet-settings.ps1')

function Assert($Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
}

$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$root = [IO.Path]::GetFullPath((Join-Path $temp ('Scarlet-credits-' + [guid]::NewGuid().ToString('N'))))
[void][IO.Directory]::CreateDirectory((Join-Path $root 'Local'))
try {
    [IO.File]::WriteAllText((Join-Path $root 'Local/Settings.json'), '{"InputMode":"Gamepad","GamepadSensitivity":125}')
    $settings = Get-ScarletSettings $root
    Assert ($settings.CreditMode -eq 'FreePlay' -and $settings.CreditBudget -eq 3) 'Legacy settings did not default to Free Play.'

    Assert (!$settings.LinearAim1 -and !$settings.LinearAim2) 'Linear aim must default off on upgrade.'
    foreach ($p in 1,2) {
        $settings.LinearAim1=($p -eq 1)
        $settings.LinearAim2=($p -eq 2)
        Save-ScarletSettings $root $settings
        $saved=Get-ScarletSettings $root
        Assert ($saved.LinearAim1 -eq ($p -eq 1) -and $saved.LinearAim2 -eq ($p -eq 2)) 'Linear aim was not saved per player.'
        Assert (!$saved.AbsoluteAim1 -and !$saved.AbsoluteAim2) 'Remembering a preference switched the aiming mode.'
    }
    $settings.LinearAim1='false'
    $failed=$false
    try { Save-ScarletSettings $root $settings } catch { $failed=$true }
    Assert $failed 'A string was accepted as a linear aim toggle.'
    $settings.LinearAim1=$false

    Assert ($settings.CoinsPerCredit -eq 1) 'Expected one coin per credit for legacy settings.'
    foreach ($rate in 1,2,3,4) {
        $settings.CoinsPerCredit=$rate
        Save-ScarletSettings $root $settings
        Assert ((Get-ScarletSettings $root).CoinsPerCredit -eq $rate) 'Coin ratio not preserved.'
    }
    foreach ($rate in 0,5,'2',2.5,$null) {
        $settings.CoinsPerCredit=$rate
        $failed=$false
        try { Save-ScarletSettings $root $settings } catch { $failed=$true }
        Assert $failed 'Invalid coin ratio accepted.'
    }
    $settings.CoinsPerCredit=1
    foreach ($case in @(
        @{ Mode='Manual'; Budget=3 },
        @{ Mode='Budget'; Budget=1 },
        @{ Mode='Budget'; Budget=99 },
        @{ Mode='FreePlay'; Budget=99 }
    )) {
        $settings.CreditMode = $case.Mode
        $settings.CreditBudget = $case.Budget
        Save-ScarletSettings $root $settings
        $saved = Get-ScarletSettings $root
        Assert ($saved.CreditMode -eq $case.Mode -and $saved.CreditBudget -eq $case.Budget) 'Credit settings did not survive a save and reload.'
        Assert ($saved.InputMode -eq 'Gamepad' -and $saved.GamepadSensitivity -eq 125) 'Gamepad settings changed.'
    }

    foreach ($invalid in 0,100,2.5,'5',$null) {
        $settings.CreditBudget = $invalid
        $failed = $false
        try { Save-ScarletSettings $root $settings } catch { $failed = $true }
        Assert $failed 'An invalid budget was accepted.'
    }
    $settings.CreditBudget = 3
    $settings.CreditMode = 'Unknown'
    $failed = $false
    try { Save-ScarletSettings $root $settings } catch { $failed = $true }
    Assert $failed 'An invalid credit mode was accepted.'
    $saved = Get-ScarletSettings $root
    Assert ($saved.CreditMode -eq 'FreePlay' -and $saved.CreditBudget -eq 99) 'Invalid changes overwrote saved settings.'
    Write-Output 'PASS: credit defaults, settings round trip, validation and gamepad settings preservation'
} finally {
    if ([IO.Path]::GetDirectoryName($root) -eq $temp.TrimEnd('\') -and [IO.Directory]::Exists($root)) {
        [IO.Directory]::Delete($root,$true)
    }
}

& "$PSScriptRoot/test_language.ps1"
