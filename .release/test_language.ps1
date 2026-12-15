$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\scarlet-settings.ps1"
function Get-ScarletPatchedExecutable($program,$exe,$kind){$exe}
function Sync-ScarletStereo {}
function Sync-ScarletText {}
$root=Join-Path $env:TEMP ('sd-lang-'+[guid]::NewGuid())
foreach($p in 'Binaries/Win64/Hodzero-Win64-Shipping.exe','Content/Paks/Hodzero-WindowsNoEditor.pak'){New-Item "$root/Game/Hodzero/$p" -ItemType File -Force|Out-Null}
$s=Get-ScarletSettings $root
if($s.Language -ne 'Game default'){throw 'default'}
foreach($lang in (Get-ScarletLanguages).Keys){
 $s.Language=$lang
 Save-ScarletSettings $root $s
 $saved=Get-ScarletSettings $root
 $cmd=(New-ScarletStartInfo $root $saved).Process.Arguments
 $key=(Get-ScarletLanguages)[$lang]
 if($saved.Language -ne $lang -or ($key -and !$cmd.EndsWith("-culture=$key")) -or (!$key -and $cmd.Contains('-culture'))){throw $lang}
 "$lang OK"
}
$s.Language='es -other'
try{Assert-ScarletSettings $s;throw 'accepted'}catch{if($_.Exception.Message -eq 'accepted'){throw}}
