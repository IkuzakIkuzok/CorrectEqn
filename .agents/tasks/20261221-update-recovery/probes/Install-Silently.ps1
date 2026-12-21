<#
Runs VSTOInstaller /Silent /Install on the current app folder, as Deployment.Install does, and logs the exit code.
#>
. (Join-Path $PSScriptRoot 'Common.ps1')
$executable = foreach ($folder in $env:CommonProgramFiles, ${env:CommonProgramFiles(x86)}) {
    $path = Join-Path $folder 'Microsoft Shared\VSTO\10.0\VSTOInstaller.exe'
    if (Test-Path -LiteralPath $path) { $path; break }
}
$process = Start-Process -FilePath $executable -ArgumentList "/Silent /Install `"$App\CorrectEqn.vsto`"" -Wait -PassThru -WindowStyle Hidden
Write-Log "VSTOInstaller /Silent /Install $(Get-ManifestVersion $App): exit code $($process.ExitCode)"
