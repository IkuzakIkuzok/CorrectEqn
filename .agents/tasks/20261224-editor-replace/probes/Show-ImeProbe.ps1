# Starts a visible Word through the conversion harness (close Word first; build with -p:EnableTestAutomation=true),
# opens ImeProbe's modal window inside Word's process, owned by Word's window as the LaTeX editor is, waits until the
# human closes it (the log's last line is "closed"), then quits Word. COM calls are not made while the modal window is
# open, since Word may refuse them then; the script watches the log file instead.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string]$Log, [int]$Minutes = 30)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
if (-not $Log) { $Log = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqn-ime-probe.log' }
$helper = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqnImeProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
Add-Type -Path (Join-Path $PSScriptRoot 'ImeProbe.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing -OutputAssembly $helper
Start-ConversionHarness -Configuration $Configuration
try {
    $script:HarnessWord.Visible = $true
    $document = $script:HarnessWord.Documents.Add()
    $owner = [long]$script:HarnessWord.ActiveWindow.Hwnd
    "$(Get-Date -Format HH:mm:ss) Log: " + $script:HarnessAutomation.Run($helper, 'CorrectEqnProbe.Ime', 'Show', @($owner, $Log))
    $deadline = (Get-Date).AddMinutes($Minutes)
    $closed = $false
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        if ((Test-Path -LiteralPath $Log) -and ((Get-Content -LiteralPath $Log -Tail 1) -match ' closed$')) { $closed = $true; break }
    }
    if (-not $closed) { throw "The probe window was not closed within $Minutes minutes; close it and quit Word yourself." }
    if ($script:HarnessWord.Documents.Count -ne 1) { throw 'Other documents are open in the probe Word; quit it yourself.' }
}
finally {
    if ($closed -and $script:HarnessWord -and $script:HarnessWord.Documents.Count -le 1) { Stop-ConversionHarness }
    Remove-Item -LiteralPath $helper -ErrorAction SilentlyContinue
}
Get-Content -LiteralPath $Log -Encoding UTF8
