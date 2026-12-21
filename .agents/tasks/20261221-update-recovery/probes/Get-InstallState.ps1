<#
Prints, and appends to results.md, what tells the installed version: the Windows Apps entries (Uninstall keys) whose
DisplayName contains CorrectEqn, the Word add-in registration, and the folders under %LOCALAPPDATA%\CorrectEqn.
#>
param([string]$Label = 'state')
. (Join-Path $PSScriptRoot 'Common.ps1')
$entries = Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall' -ErrorAction SilentlyContinue |
    ForEach-Object { Get-ItemProperty $_.PSPath } | Where-Object { $_.DisplayName -like '*CorrectEqn*' }
$apps = if ($entries) { ($entries | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion) [$($_.PSChildName)]" }) -join '; ' } else { '(none)' }
$manifest = (Get-ItemProperty 'HKCU:\Software\Microsoft\Office\Word\Addins\CorrectEqn' -ErrorAction SilentlyContinue).Manifest
$folders = foreach ($name in 'app', 'app.old', 'app.new') {
    $path = Join-Path $Root $name
    if (Test-Path -LiteralPath $path) { "$name=$(Get-ManifestVersion $path)" + $(if (Test-Path -LiteralPath (Join-Path $path 'Application Files')) { '' } else { ' (no Application Files)' }) }
}
Write-Log "[$Label] Apps: $apps | Word Manifest: $(if ($manifest) { $manifest } else { '(none)' }) | Folders: $(if ($folders) { $folders -join ', ' } else { '(none)' })"
