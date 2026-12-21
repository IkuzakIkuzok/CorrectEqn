<#
First installation, as install.cmd does it: copies a test version to %LOCALAPPDATA%\CorrectEqn\app, unblocks it and
runs its setup.exe. setup.exe asks whether to install from an unknown publisher: the tester chooses Install.
#>
param([string]$Version = '1.17.101')
. (Join-Path $PSScriptRoot 'Common.ps1')
& (Join-Path $PSScriptRoot 'Set-AppFolder.ps1') -Version $Version
$process = Start-Process -FilePath (Join-Path $App 'setup.exe') -Wait -PassThru
Write-Log "setup.exe of ${Version}: exit code $($process.ExitCode)"
