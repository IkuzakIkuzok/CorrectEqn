<#
Uninstalls the test add-in with the UninstallString of its Windows Apps entry (VSTOInstaller may ask to confirm),
then removes %LOCALAPPDATA%\CorrectEqn\app, app.old and app.new. Word must be closed.
#>
. (Join-Path $PSScriptRoot 'Common.ps1')
Assert-WordClosed
$entry = Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall' |
    ForEach-Object { Get-ItemProperty $_.PSPath } | Where-Object { $_.DisplayName -like '*CorrectEqn*' } | Select-Object -First 1
if (-not $entry) { Write-Log 'No CorrectEqn entry in Windows Apps'; return }
# The UninstallString is "<VSTOInstaller.exe> /Uninstall <manifest URI>" with an unquoted path that contains spaces.
if ($entry.UninstallString -notmatch '^(?<exe>.+?VSTOInstaller\.exe)\s+(?<arguments>.+)$') { throw "Unexpected UninstallString: $($entry.UninstallString)" }
Write-Log "Uninstalling: $($entry.UninstallString)"
$process = Start-Process -FilePath $Matches.exe -ArgumentList $Matches.arguments -Wait -PassThru
Write-Log "Uninstall exit code $($process.ExitCode)"
if ($process.ExitCode -ne 0) { throw 'Uninstall failed; the folders are kept.' }
foreach ($name in 'app', 'app.old', 'app.new') {
    $path = Join-Path $Root $name
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force }
}
