# Shared paths of the update-recovery probes (task 20261221-update-recovery).
$ErrorActionPreference = 'Stop'
$Repository = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$Builds = Join-Path $Repository 'artifacts\update-recovery'
$Root = Join-Path $env:LOCALAPPDATA 'CorrectEqn'
$App = Join-Path $Root 'app'
$Versions = @('1.17.101', '1.17.102', '1.17.103')
$Log = Join-Path $PSScriptRoot 'results.md'

# The log is committed: it names the user's folders by %LOCALAPPDATA% and the repository by <repository>.
function Hide-LocalPath([string]$text) {
    $local = $env:LOCALAPPDATA
    foreach ($pair in @(@($Repository, '<repository>'), @($Repository.Replace('\', '/'), '<repository>'), @($local, '%LOCALAPPDATA%'), @($local.Replace('\', '/'), '%LOCALAPPDATA%'))) {
        $text = $text.Replace($pair[0], $pair[1])
    }
    return $text
}

function Write-Log([string]$line) {
    $stamped = "- $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $(Hide-LocalPath $line)"
    Add-Content -LiteralPath $Log -Value $stamped -Encoding UTF8
    Write-Host $stamped
}

function Assert-WordClosed {
    if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Word is running. Close every Word window first.' }
}

function Get-BuildFolder([string]$version) { Join-Path $Builds $version }

function Get-ManifestVersion([string]$folder) {
    $path = Join-Path $folder 'CorrectEqn.vsto'
    if (-not (Test-Path -LiteralPath $path)) { return '(no CorrectEqn.vsto)' }
    try {
        $xml = [xml](Get-Content -LiteralPath $path -Raw -Encoding UTF8)
        return $xml.assembly.assemblyIdentity.version
    } catch { return '(unreadable CorrectEqn.vsto)' }
}
