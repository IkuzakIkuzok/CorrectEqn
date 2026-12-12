<#
.SYNOPSIS
Checks the sideset approximation dialog (M3 of task 20261212-sideset) with the built add-in in hidden Word.
.DESCRIPTION
Word must be closed. Prints each dialog; the harness answers No, then dismisses the strict error.
Exits 1 for a missing expected line or an unexpected dialog. Uses Japanese UI strings explicitly because the
add-in is loaded outside its VSTO host, where UiStrings cannot obtain Globals.ThisAddIn.Application.
.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-SidesetDialog.ps1 -Configuration Release
#>
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')

$failed = $false
try {
    Start-ConversionHarness -Configuration $Configuration
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $strings = $addin.GetType('CorrectEqn.UiStrings')
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $japanese = [Activator]::CreateInstance($strings.GetNestedType('Japanese', $flags), $true)
    $lazy = $strings.GetField('current', $flags).GetValue($null)
    # Initialize the existing Lazy with the test language before conversion asks for Current.
    $factoryField = $lazy.GetType().GetField('m_valueFactory', $flags)
    if ($null -eq $factoryField) { throw 'Expected the .NET Framework Lazy value factory.' }
    $factoryType = $factoryField.FieldType
    $factory = { $japanese }.GetNewClosure() -as $factoryType
    $factoryField.SetValue($lazy, $factory)

    $source = '$\sideset{}{''}\sum_i a$'
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = $source
    # Invoke-Conversion also passes on the converter's null return value; keep only the dialog texts.
    $messages = @(Invoke-Conversion $doc.Range(0, $source.Length) | Where-Object { $_ })
    foreach ($message in $messages) { Write-Output $message }
    $expected = '\sideset ' + [char]0x2192 + ' ' + $strings.GetProperty('ApproximationOperatorSizeNotApplied', $flags).GetValue($japanese)
    $strictError = $strings.GetProperty('UnsupportedCommand', $flags).GetValue($japanese) -f '\sideset'
    if ($messages.Count -ne 2 -or -not $messages[0].Contains($expected) -or
        -not $messages[0].EndsWith('[answered No]') -or -not $messages[1].Contains($strictError) -or
        $messages[1].Contains('[answered No]')) {
        Write-Output 'FAIL: expected one sideset question followed by the original strict error.'
        $failed = $true
    }
}
catch { Write-Output "FAIL: $_"; $failed = $true }
finally { Stop-ConversionHarness }
if ($failed) { exit 1 }
Write-Output 'PASS: sideset dialog'
