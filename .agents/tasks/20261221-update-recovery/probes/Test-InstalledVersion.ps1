<#
A19: reads the installed version from the real Windows Apps entry and the completeness of the real app folder, with
the built CorrectEqn.Update.dll (internal members through reflection).
#>
param([string]$Label = 'A19')
. (Join-Path $PSScriptRoot 'Common.ps1')
$dll = Join-Path $Repository 'CorrectEqn.Update\bin\Release\net472\CorrectEqn.Update.dll'
$assembly = [System.Reflection.Assembly]::LoadFrom($dll)
$flags = [System.Reflection.BindingFlags]'Static, NonPublic, Public'
$read = $assembly.GetType('CorrectEqn.Update.InstalledVersion').GetMethod('Read', $flags)
$complete = $assembly.GetType('CorrectEqn.Update.Deployment').GetMethod('CompleteVersion', $flags)
$installed = $read.Invoke($null, @([System.IO.Path]::GetFullPath($App)))
$folder = $complete.Invoke($null, [object[]]@([string]$App))
Write-Log "${Label}: InstalledVersion.Read = $(if ($installed) { $installed } else { 'null' }); CompleteVersion(app) = $(if ($folder) { $folder } else { 'null' })"
