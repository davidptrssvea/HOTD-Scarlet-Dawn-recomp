# Run from a Visual Studio Developer PowerShell with Roslyn csc.exe.
[CmdletBinding()]
param([string]$Compiler='csc.exe')
$ErrorActionPreference='Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $version=(Get-Content -Raw scarlet-version.txt).Trim().TrimStart('v')+'.0'
    $output='Play Scarlet Dawn.exe'
    & $Compiler /nologo /target:winexe /platform:anycpu /deterministic+ /optimize+ /debug- /warnaserror+ /reference:System.Windows.Forms.dll "/out:$output" Launcher.cs
    if ($LASTEXITCODE) {throw 'Failed to build the Windows launcher.'}
    if ((Get-Item -LiteralPath $output).VersionInfo.FileVersion -ne $version) {
        throw 'Update the launcher file version to match scarlet-version.txt.'
    }
    Get-FileHash -LiteralPath $output -Algorithm SHA256
} finally {Pop-Location}
