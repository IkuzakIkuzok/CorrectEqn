<#
Replaces %LOCALAPPDATA%\CorrectEqn\app with one test version, removes it (-Missing), or leaves a broken copy of a
version without its Application Files folder (-Broken). Removes app.old and app.new. Word must be closed.
#>
param([string]$Version, [switch]$Missing, [switch]$Broken)
. (Join-Path $PSScriptRoot 'Common.ps1')
Assert-WordClosed
foreach ($name in 'app', 'app.old', 'app.new') {
    $path = Join-Path $Root $name
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
}
if ($Missing) { Write-Log 'app removed'; return }
if ($Version -notin $Versions) { throw "Version must be one of $($Versions -join ', ')." }
New-Item -ItemType Directory -Force $Root | Out-Null
Copy-Item -LiteralPath (Get-BuildFolder $Version) -Destination $App -Recurse
Get-ChildItem -LiteralPath $App -Recurse -File | Unblock-File
if ($Broken) { Remove-Item -LiteralPath (Join-Path $App 'Application Files') -Recurse -Force }
Write-Log "app set to $Version$(if ($Broken) { ' without Application Files' })"
