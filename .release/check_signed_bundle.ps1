# Run in Windows PowerShell on a fresh Windows test profile after shell extraction.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][ValidatePattern('^[0-9A-Fa-f]{40}$')][string]$Thumbprint
)
$ErrorActionPreference = 'Stop'
$Bundle = (Resolve-Path -LiteralPath $Bundle).Path
. (Join-Path $PSScriptRoot '../scarlet-update.ps1')
$tag = (Get-Content -Raw (Join-Path $PSScriptRoot '../scarlet-version.txt')).Trim()
$files = @(Confirm-ScarletProgramPackage $Bundle $tag)
$recipe = Get-Content -Raw (Join-Path $Bundle 'scarlet-lightgun-patch.json') | ConvertFrom-Json
if ((Get-HotdPackageSHA256 (Join-Path $Bundle 'ScarletLightgun.dll')) -ne $recipe.DllSHA256) {
    throw 'The packaged DLL differs from the patch recipe.'
}
Write-Output "Validated $($files.Count) manifest entries and the DLL recipe."
foreach ($name in ($files + 'setup.ps1')) {
    if ($name -notmatch '\.(ps1|exe|dll)$') { continue }
    $path = Join-Path $Bundle $name
    if (!(Get-Content -LiteralPath $path -Stream Zone.Identifier | Where-Object { $_ -eq 'ZoneId=3' })) {
        throw "Missing Internet zone marker on $name."
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $path
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Thumbprint -ne $Thumbprint -or
        !$signature.TimeStamperCertificate) {
        throw "Expected a trusted, timestamped signature from the specified publisher on $name. Windows returned $($signature.Status)."
    }
}
if ((Get-ExecutionPolicy) -notin 'RemoteSigned','AllSigned') {
    throw 'Run this test on a Windows profile with RemoteSigned or AllSigned.'
}
$menu = Join-Path $Bundle 'scarlet-menu.ps1'
& "$PSHOME\powershell.exe" -NoProfile -NonInteractive -STA -File $menu -ValidateOnly
if ($LASTEXITCODE -ne 0) { throw "Menu validation failed with code $LASTEXITCODE." }
Write-Output "Passed signed menu validation for $Bundle."
