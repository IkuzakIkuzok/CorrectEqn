<#
.SYNOPSIS
Builds the release zip of the CorrectEqn add-in (spec 20261209-release-packaging).

.DESCRIPTION
Runs the tests, publishes the add-in with ClickOnce, and packs the publish output together with install.cmd into
artifacts/CorrectEqn-<version>.zip. It does not create tags, push, or upload; it prints those steps instead.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/release/New-Release.ps1 -Version 1.0.0
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Version
)

$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$artifacts = Join-Path $repository 'artifacts'

function Exit-Release([string]$message) {
    Write-Host "New-Release: $message" -ForegroundColor Red
    exit 1
}

function Invoke-Native([string]$description, [scriptblock]$command) {
    & $command
    if ($LASTEXITCODE -ne 0) { Exit-Release "$description failed (exit code $LASTEXITCODE)." }
}

function Get-ReleaseVersion([string]$text) {
    # Three non-negative integers; ClickOnce allows at most 65535 per part.
    if ($text -notmatch '^(\d+)\.(\d+)\.(\d+)$') { return $null }
    $parts = $Matches[1..3] | ForEach-Object { [int64]$_ }
    if ($parts | Where-Object { $_ -gt 65535 }) { return $null }
    return [System.Version]::new([int]$parts[0], [int]$parts[1], [int]$parts[2])
}

function Find-MSBuild {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) { Exit-Release 'Visual Studio was not found (vswhere.exe is missing).' }
    $path = & $vswhere -latest -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' | Select-Object -First 1
    if (-not $path) { Exit-Release 'MSBuild of Visual Studio was not found.' }
    return $path
}

function Test-CleanWorkingTree {
    $status = git -C $repository status --porcelain
    if ($LASTEXITCODE -ne 0) { Exit-Release 'git status failed.' }
    return -not $status
}

# 1. Checks: version format, clean working tree, version above every released tag.
$release = Get-ReleaseVersion $Version
if (-not $release) { Exit-Release "Version must be <major>.<minor>.<patch> (each 0-65535): '$Version'." }
if (-not (Test-CleanWorkingTree)) { Exit-Release 'The working tree has uncommitted changes. Commit them first.' }

$tags = git -C $repository tag --list 'v*'
if ($LASTEXITCODE -ne 0) { Exit-Release 'git tag failed.' }
foreach ($tag in $tags) {
    $tagged = Get-ReleaseVersion ($tag -replace '^v', '')
    if ($tagged -and $tagged -ge $release) {
        Exit-Release "Tag $tag already exists; the version must be higher than every released version."
    }
}

# 2. Tests.
Invoke-Native 'dotnet test' { dotnet test (Join-Path $repository 'CorrectEqn.Core.Tests\CorrectEqn.Core.Tests.csproj') -c Release --nologo }
Invoke-Native 'dotnet test updates' { dotnet test (Join-Path $repository 'CorrectEqn.Update.Tests\CorrectEqn.Update.Tests.csproj') -c Release --nologo }

# 3. ClickOnce publish into a fresh folder, so that no files of an earlier publish are packed.
$publish = Join-Path $artifacts 'publish'
$stage = Join-Path $artifacts 'stage'
foreach ($folder in @($publish, $stage)) {
    if (Test-Path $folder) { Remove-Item -Recurse -Force $folder }
}
$msbuild = Find-MSBuild
$project = Join-Path $repository 'CorrectEqn\CorrectEqn.csproj'
Invoke-Native 'MSBuild publish' {
    & $msbuild $project -restore -t:Publish -p:Configuration=Release -p:EnableTestAutomation=false "-p:ApplicationVersion=$release.0" `
        "-p:PublishDir=$publish/" -warnaserror -nologo -v:m
}
$versionFolder = 'CorrectEqn_' + ($release.ToString() -replace '\.', '_') + '_0'
$publishedDll = Join-Path $publish "Application Files\$versionFolder\CorrectEqn.dll.deploy"
Invoke-Native 'Test automation check' {
    powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\checks\Test-TestAutomation.ps1') `
        -Configuration Release -Expect Absent -AssemblyPath $publishedDll
}
Invoke-Native 'Scratch template check' {
    powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\checks\Test-ScratchTemplate.ps1') `
        -Case Manifest -AssemblyPath $publishedDll
}

# 4. Zip: install.cmd next to the publish output in app\.
New-Item -ItemType Directory -Path $stage | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'install.cmd') $stage
Copy-Item $publish (Join-Path $stage 'app') -Recurse
$zip = Join-Path $artifacts "CorrectEqn-$release.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip)
Remove-Item -Recurse -Force $stage

if (-not (Test-CleanWorkingTree)) { Exit-Release 'The build changed tracked files; check git status.' }

# 5. Next steps for the human.
Write-Host ''
Write-Host "Created $zip" -ForegroundColor Green
Write-Host 'Next steps:'
Write-Host "  git tag v$release"
Write-Host "  git push origin v$release"
Write-Host "  gh release create v$release `"$zip`""
