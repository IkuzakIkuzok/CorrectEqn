<#
Publishes the test versions 1.17.101-103 into artifacts\update-recovery\<version>, each checking for updates every
time the add-in loads (UpdateInterval=0, which writes <vstav3:update enabled="true" /> without an expiration).
Installs nothing.
#>
. (Join-Path $PSScriptRoot 'Common.ps1')
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$msbuild = & $vswhere -latest -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
$project = Join-Path $Repository 'CorrectEqn\CorrectEqn.csproj'
foreach ($version in $Versions) {
    $folder = Get-BuildFolder $version
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
    & $msbuild $project -restore -t:Publish -p:Configuration=Release -p:EnableTestAutomation=false `
        "-p:ApplicationVersion=$version.0" -p:UpdateInterval=0 "-p:PublishDir=$folder\" -nologo -v:m | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Publishing $version failed (exit code $LASTEXITCODE)." }
    $manifest = Get-ChildItem -LiteralPath (Join-Path $folder 'Application Files') -Recurse -Filter 'CorrectEqn.dll.manifest' | Select-Object -First 1
    $update = Select-String -LiteralPath $manifest.FullName -Pattern '<vstav3:update[^>]*>' | Select-Object -First 1
    Write-Log "Published $version to $folder; manifest version $(Get-ManifestVersion $folder); update element: $($update.Matches[0].Value)"
}
