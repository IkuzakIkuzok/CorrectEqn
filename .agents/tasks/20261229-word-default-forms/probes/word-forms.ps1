# Word probe for task 20261229-word-default-forms. For each case: inserts the equation with Paste LaTeX, prints the
# m:oMath WordOpenXML returns (formatting and m:ctrlPr left out), compares it with the simulated Word form of
# writer-sweep.ps1, reads it as the LaTeX editor does (ReadEquation), replaces it unedited (InsertFromEditor) and
# compares, then saves, reopens and reads it again.
#
# Loads CorrectEqn.Core.dll and CorrectEqn.dll from -Bin into this process; Word is started with /a (no add-ins, no
# global templates) and quit at the end. Run it with tools/harness/Invoke-OnOwnDesktop.ps1, with Word closed.
param([Parameter(Mandatory = $true)][string]$Bin, [Parameter(Mandatory = $true)][string]$Work, [string[]]$Only = @())
$ErrorActionPreference = 'Stop'
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Word is running; close it first.' }
Add-Type -AssemblyName 'Microsoft.Office.Interop.Word', 'System.Xml.Linq'
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class ProbeWindows {
  delegate bool P(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(P p, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, P p, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder t, int n);
  [DllImport("oleacc.dll")] static extern int AccessibleObjectFromWindow(IntPtr h, uint id, ref Guid iid, [MarshalAs(UnmanagedType.IDispatch)] out object o);
  public static object WordWindow(int pid) {
    object found = null;
    EnumWindows((h, l) => { int p; GetWindowThreadProcessId(h, out p); if (p != pid) return true;
      EnumChildWindows(h, (c, m) => { var s = new StringBuilder(64); GetClassName(c, s, 64);
        if (s.ToString() == "_WwG") { var iid = new Guid("00020400-0000-0000-C000-000000000046"); object o;
          if (AccessibleObjectFromWindow(c, 0xFFFFFFF0, ref iid, out o) == 0) found = o; return found == null; } return true; }, IntPtr.Zero);
      return found == null; }, IntPtr.Zero);
    return found; } }
'@
$Bin = (Resolve-Path $Bin).Path
New-Item -ItemType Directory -Force $Work | Out-Null
$Work = (Resolve-Path $Work).Path
[void][Reflection.Assembly]::LoadFrom("$Bin\CorrectEqn.Core.dll")
$addin = [Reflection.Assembly]::LoadFrom("$Bin\CorrectEqn.dll")
$bf = [Reflection.BindingFlags]'NonPublic,Public,Static'
$converter = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter')
$editor = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand')
$recorder = $addin.GetType('CorrectEqn.Diagnostics.MessageRecorder')
# The recorder answers each message box and signals this event, which must exist before Start.
$eventName = 'Local\CEqWordForms-' + [guid]::NewGuid().ToString('N')
$recorded = New-Object Threading.EventWaitHandle($false, 'AutoReset', $eventName)
$recorder.GetMethod('Start', $bf).Invoke($null, @($eventName))
$addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $bf).Invoke($null, @($false))
$m = [CorrectEqn.Core.OpenXmlNamespaces]::Math
$w = [CorrectEqn.Core.OpenXmlNamespaces]::WordprocessingML

. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'word-form.ps1')

function Get-Messages { ($recorder.GetMethod('Take', $bf).Invoke($null, $null) | ForEach-Object { ($_ -split "`t", 3)[2] }) -join ' || ' }
function Get-Math($doc) { @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
# The m:oMath without formatting, m:ctrlPr, xml:space and namespace declarations, for printing and comparing.
function Get-Bare($math) {
    $x = New-Object Xml.Linq.XElement($math)
    @($x.Descendants($w + 'rPr')) | ForEach-Object { $_.Remove() }
    @($x.Descendants($m + 'ctrlPr')) | ForEach-Object { $_.Remove() }
    @($x.DescendantsAndSelf().Attributes() | Where-Object { $_.IsNamespaceDeclaration -or $_.Name -eq [Xml.Linq.XNamespace]::Xml + 'space' }) | ForEach-Object { $_.Remove() }
    @($x.Descendants() | Where-Object { $_.Name.LocalName.EndsWith('Pr') -and -not $_.HasElements -and -not $_.HasAttributes }) | ForEach-Object { $_.Remove() }
    # Adjacent runs with the same m:rPr are merged, as the writer's normalization does; Word merges them too.
    foreach ($run in @($x.Descendants($m + 'r'))) {
        $previous = $run.PreviousNode
        if ($previous -is [Xml.Linq.XElement] -and $previous.Name -eq $m + 'r' -and $null -ne $previous.Parent -and
            [Xml.Linq.XNode]::DeepEquals($previous.Element($m + 'rPr'), $run.Element($m + 'rPr')) -and $previous.Element($m + 't') -and $run.Element($m + 't')) {
            $previous.Element($m + 't').Value += $run.Element($m + 't').Value; $run.Remove()
        }
    }
    $x
}
function Show-Bare($x) {
    $s = $x.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -replace ' xmlns(:\w+)?="[^"]*"', '' -replace '<(/?)m:', '<$1' -replace ' m:val=', ' val='
    -join ($s.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { $_ } })
}
function Read-Equation($doc, $application) {
    $equation = $doc.OMaths.Item(1); $equation.Range.Select()
    $script:conditions = $editor.GetMethod('ReadConditions', $bf).Invoke($null, [object[]]@($application))
    $arguments = [object[]]@($equation, $script:conditions, $null, $null)
    $refusal = $editor.GetMethod('ReadEquation', $bf).Invoke($null, $arguments)
    if ($refusal) { "REFUSED: $refusal" } else { $arguments[2] }
}

$cases = @(
    @('I', '\sin^{-1}x'), @('I', '\log_{-1}x'), @('I', '\lim_{x\to-1}f(x)'), @('D', '\lim_{x\to-1}f(x)'),
    @('I', '\lim_{x\to0^{-}}f'), @('I', '\max_{x^{*}}f'), @('I', "\inf_{x'}f"), @('D', "\inf_{x'}f"),
    @('D', '\operatorname*{arg\,max}_{x\ge-1}f'), @('I', '\sin^{-1}_{-2}x'), @('I', '\operatorname{a-b}x'),
    @('I', '\operatorname{a-b}^{-1}x'), @('I', '\sin^{\operatorname{a-b}}x'), @('I', '\sin_{\text{e-mail}}x'),
    @('I', '\sin x-\cos x'), @('I', '\underbrace{a+b}'), @('I', '\underbrace{a+b}_{2}'), @('D', '\underbrace{a+b}_{n}'),
    @('I', '\overbrace{a+b}^{n}'), @('I', '\left(a\middle|b\right)'), @('I', '\left\{x\,\middle|\,y\right\}'),
    @('D', '\left(a\middle|b\middle|c\right)'), @('I', '\left.a\middle|b\right.'), @('I', '\left(a\middle/b\right)'),
    @('I', '\left[a\middle\|b\right]')
)

$psi = New-Object Diagnostics.ProcessStartInfo((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe').'(default)', '/a /q /w')
$psi.UseShellExecute = $false
$process = [Diagnostics.Process]::Start($psi)
$window = $null
for ($i = 0; $i -lt 80 -and -not $window; $i++) { Start-Sleep -Milliseconds 500; $window = [ProbeWindows]::WordWindow($process.Id) }
if (-not $window) { throw 'No Word window object.' }
$word = $window.Application
$word.DisplayAlerts = 0
"Word $($word.Build), bin $(Split-Path -Leaf $Bin)"
$index = 0
try {
    foreach ($case in $cases) {
        $index++
        $mode, $source = $case
        if ($Only -and "$index" -notin $Only) { continue }
        $started = Get-Date
        "== $index $mode $source"
        try {
            $doc = $word.Documents.Add()
            if ($mode -eq 'D') { $doc.Range(0, 0).Select(); $text = "`$`$$source`$`$" } else { $doc.Content.Text = 'see  here'; $doc.Range(4, 4).Select(); $text = "`$$source`$" }
            [void]$converter.GetMethod('Paste', $bf).Invoke($null, [object[]]@($word.psobject.BaseObject, $text))
            $messages = Get-Messages; if ($messages) { "   insertion messages: $messages" }
            if ($doc.OMaths.Count -ne 1) { "   SETUP: $($doc.OMaths.Count) equations"; continue }
            $math = Get-Math $doc
            "   word:      $(Show-Bare (Get-Bare $math))"
            $mm = if ($mode -eq 'D') { 1 } else { 0 }
            $own = @(([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($source, $mm)))).Descendants($m + 'oMath'))[0]
            $simulated = Get-Bare (Get-WordForm $own)
            $same = [Xml.Linq.XNode]::DeepEquals($simulated, (Get-Bare $math))
            "   simulated form equal: $same"
            if (-not $same) { "   simulated: $(Show-Bare $simulated)" }
            $read = Read-Equation $doc $word.psobject.BaseObject
            "   read: $read"
            if (-not $read.StartsWith('REFUSED')) {
                $textBefore = $doc.Content.Text
                $doc.OMaths.Item(1).Range.Select()
                $inserted = $converter.GetMethod('InsertFromEditor', $bf).Invoke($null, [object[]]@($word.psobject.BaseObject, $read, $true, $script:conditions))
                $messages = Get-Messages
                $after = Get-Math $doc
                "   replace unedited: returned $inserted, messages [$messages], m:oMath equal $([Xml.Linq.XNode]::DeepEquals($math, $after)), text equal $($doc.Content.Text -eq $textBefore)"
            }
            $path = Join-Path $Work "case$index.docx"
            $doc.SaveAs2([string]$path, 16) # wdFormatXMLDocument; $doc.Close([ref]0)
            $doc = $word.Documents.Open($path)
            $reopened = Get-Math $doc
            "   reopened: m:oMath equal (bare) $([Xml.Linq.XNode]::DeepEquals((Get-Bare $math), (Get-Bare $reopened))), read: $(Read-Equation $doc $word.psobject.BaseObject)"
        }
        catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "   EXCEPTION $($e.Message)" }
        finally {
            foreach ($d in @($word.Documents)) { $d.Close([ref]0) }
            "   ($([int]((Get-Date) - $started).TotalMilliseconds) ms)"
        }
    }
}
finally {
    $word.Quit([ref]0); [void]$process.WaitForExit(30000); "word exited: $($process.HasExited)"
}
