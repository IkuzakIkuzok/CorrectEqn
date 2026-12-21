# Windows PowerShell 5.1. Checks process detection without running the real installer.
param(
    [ValidateSet('Debug', 'Release')]
    [string]$Configuration = 'Release'
)

$ErrorActionPreference = 'Stop'
$assembly = Join-Path $PSScriptRoot "..\..\CorrectEqn.Update\bin\$Configuration\net472\CorrectEqn.Update.dll"
$null = [Reflection.Assembly]::LoadFrom($assembly)
if ([CorrectEqn.Update.VstoInstaller]::IsRunning()) {
    throw 'A11: a VSTOInstaller process is already running'
}

$folder = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))
$executable = Join-Path $folder 'VSTOInstaller.exe'
$process = $null
$null = New-Item -ItemType Directory -Path $folder
try {
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\PING.EXE') -Destination $executable
    $process = Start-Process -FilePath $executable -ArgumentList '-n 6 127.0.0.1' -WindowStyle Hidden -PassThru
    Start-Sleep -Seconds 1
    if ($process.HasExited -or ![CorrectEqn.Update.VstoInstaller]::IsRunning()) {
        throw 'A11: the running VSTOInstaller process was not detected'
    }
    if (!$process.WaitForExit(15000)) { throw 'A11: the test process did not exit' }
    if ([CorrectEqn.Update.VstoInstaller]::IsRunning()) { throw 'A11: VSTOInstaller still detected after exit' }
}
finally {
    if ($null -ne $process) {
        if (!$process.HasExited) {
            $process.Kill()
            $process.WaitForExit()
        }
        $process.Dispose()
    }
    if (Test-Path -LiteralPath $executable) { Remove-Item -LiteralPath $executable }
    Remove-Item -LiteralPath $folder
}
Write-Output 'PASS A11: VSTOInstaller detected only while running'
