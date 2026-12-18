$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\scarlet-settings.ps1"
function Get-ScarletPatchedExecutable($program,$exe,$kind){$exe}
function Sync-ScarletStereo {}
function Sync-ScarletText {}
function Sync-ScarletCreditSounds {}
$root=Join-Path $env:TEMP ('sd-fps-'+[guid]::NewGuid())
foreach($p in 'Binaries/Win64/Hodzero-Win64-Shipping.exe','Content/Paks/Hodzero-WindowsNoEditor.pak'){
    New-Item "$root/Game/Hodzero/$p" -ItemType File -Force | Out-Null
}
$s=Get-ScarletSettings $root
if($s.FrameCap -ne 60){throw 'Wrong default'}
$config=Join-Path $root 'Local/Profile/Saved/Config/WindowsNoEditor'
foreach($cap in 30,45,60,90,120,144,0,0,60){
    $s.FrameCap=$cap
    $s.VSync=($cap -eq 45)
    Save-ScarletSettings $root $s
    $saved=Get-ScarletSettings $root
    if($saved.FrameCap -ne $cap -or $saved.VSync -ne $s.VSync){throw "Settings changed at $cap"}
    $null=New-ScarletStartInfo $root $saved
    $engine=Get-Content "$config/Engine.ini"
    $video=Get-Content "$config/GameUserSettings.ini"
    if(@($engine -eq "t.MaxFPS=$cap").Count -ne 2 -or $video -notcontains "FrameRateLimit=$cap.000000"){throw "Wrong frame limit at $cap"}
    foreach($key in 'bSmoothFrameRate','bUseFixedFrameRate'){
        $lines=@($engine -match "^$key=")
        if($cap -eq 0){
            if($lines.Count -ne 1 -or $lines[0] -ne "$key=False"){throw "Unlimited failed for $key"}
        } elseif($lines.Count){throw "Unlimited overrides remained at $cap"}
    }
    if($engine -notcontains "r.VSync=$([int]$s.VSync)"){throw 'V-Sync changed'}
    "PASS $cap"
}
$s.FrameCap=-1
try{Assert-ScarletSettings $s;throw 'Invalid cap accepted'}catch{if($_.Exception.Message -notlike '*setting for FrameCap*'){throw}}
