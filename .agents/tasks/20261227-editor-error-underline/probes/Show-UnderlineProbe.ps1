# Starts a visible Word through the conversion harness (close Word first; build with -p:EnableTestAutomation=true),
# opens UnderlineProbe's window inside Word's process, waits until the human closes it, then quits Word.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string]$Log, [int]$Minutes = 30)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
if (-not $Log) { $Log = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqn-underline-probe.log' }
$helper = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqnUnderlineProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
Add-Type -Path (Join-Path $PSScriptRoot 'UnderlineProbe.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Core, Microsoft.CSharp -OutputAssembly $helper
Start-ConversionHarness -Configuration $Configuration
try {
    $script:HarnessWord.Visible = $true
    $document = $script:HarnessWord.Documents.Add()
    "Log: " + $script:HarnessAutomation.Run($helper, 'CorrectEqnProbe.Underline', 'Show', @($Log))
    $deadline = (Get-Date).AddMinutes($Minutes)
    while ($script:HarnessAutomation.Run($helper, 'CorrectEqnProbe.Underline', 'IsOpen', @())) {
        if ((Get-Date) -gt $deadline) { "Timed out after $Minutes minutes"; break }
        Start-Sleep -Seconds 2
    }
    if ($script:HarnessWord.Documents.Count -ne 1) { throw 'Other documents are open in the probe Word; quit it yourself.' }
}
finally {
    if ($script:HarnessWord -and $script:HarnessWord.Documents.Count -le 1) { Stop-ConversionHarness }
    Remove-Item -LiteralPath $helper -ErrorAction SilentlyContinue
}
Get-Content -LiteralPath $Log
