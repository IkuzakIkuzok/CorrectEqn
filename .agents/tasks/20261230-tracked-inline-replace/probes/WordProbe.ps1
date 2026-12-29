# Probe helpers for task 20261230-tracked-inline-replace (copied from 20261229-tracked-display-replace). Dot-source, then call Start-Probe with the folder that holds
# CorrectEqn.dll and CorrectEqn.Core.dll. Loads the add-in into this process (its messages are recorded, not shown)
# and starts a private Word with /a (no add-ins, no global templates). Run probes through
# tools/harness/Invoke-OnOwnDesktop.ps1, with Word closed.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName 'Microsoft.Office.Interop.Word', 'System.Xml.Linq'
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class LabelProbeWindows {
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

function Start-Probe([string]$Bin) {
    if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Word is running; close it first.' }
    $Bin = (Resolve-Path $Bin).Path
    [void][Reflection.Assembly]::LoadFrom("$Bin\CorrectEqn.Core.dll")
    $script:Addin = [Reflection.Assembly]::LoadFrom("$Bin\CorrectEqn.dll")
    $script:BF = [Reflection.BindingFlags]'NonPublic,Public,Static'
    $script:Converter = $Addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter')
    $script:Target = $Addin.GetType('CorrectEqn.Conversion.ConversionTarget')
    $script:EditorCommand = $Addin.GetType('CorrectEqn.Commands.LatexEditorCommand')
    $script:Recorder = $Addin.GetType('CorrectEqn.Diagnostics.MessageRecorder')
    # The recorder answers each message box and signals this event, which must exist before Start.
    $eventName = 'Local\CEqLabelProbe-' + [guid]::NewGuid().ToString('N')
    $script:Recorded = New-Object Threading.EventWaitHandle($false, 'AutoReset', $eventName)
    $Recorder.GetMethod('Start', $BF).Invoke($null, @($eventName))
    $Addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $BF).Invoke($null, @($false))
    $path = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe').'(default)'
    $psi = New-Object Diagnostics.ProcessStartInfo($path, '/a /q /w')
    $psi.UseShellExecute = $false
    $script:WordProcess = [Diagnostics.Process]::Start($psi)
    $window = $null
    for ($i = 0; $i -lt 80 -and -not $window; $i++) { Start-Sleep -Milliseconds 500; $window = [LabelProbeWindows]::WordWindow($WordProcess.Id) }
    if (-not $window) { throw 'No Word window object.' }
    $script:Word = $window.Application
    $Word.DisplayAlerts = 0
    "Word $($Word.Build)"
}
function Stop-Probe {
    foreach ($d in @($Word.Documents)) { $d.Close([ref]0) }
    $Word.Quit([ref]0); [void]$WordProcess.WaitForExit(30000); "word exited: $($WordProcess.HasExited)"
}
function Get-Messages { ($Recorder.GetMethod('Take', $BF).Invoke($null, $null) | ForEach-Object { ($_ -split "`t", 3)[2] }) -join ' || ' }
function Invoke-Convert { [void]$Converter.GetMethod('Convert', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject)); "msg: [$(Get-Messages)]" }
function Invoke-Paste([string]$Text) { $r = $Converter.GetMethod('Paste', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $Text)); "paste returned $r, msg: [$(Get-Messages)]" }
# Reads the editor's conditions from the current selection, as the editor does when it opens, then inserts.
function Invoke-EditorInsert([string]$Text) {
    $conditions = $EditorCommand.GetMethod('ReadConditions', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject))
    $r = $Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $Text, $false, $conditions))
    "editor insert returned $r, covers $($conditions.CoversWholeParagraphs), msg: [$(Get-Messages)]"
}
function Get-Covers($range) { $Target.GetMethod('CoversWholeParagraphs', $BF).Invoke($null, [object[]]@($range)) }
function New-Doc([string]$Text = '') { $script:Doc = $Word.Documents.Add(); if ($Text) { $Doc.Content.Text = $Text }; $Doc }
function Show($r) {
    $t = $r.Text -replace "`r", '<P>' -replace "`v", '<BR>' -replace "`a", '<C>' -replace [string][char]12, '<FF>' -replace [string][char]14, '<COL>'
    -join ($t.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '?' } else { $_ } })
}
function Get-Sections {
    $items = foreach ($s in @($Doc.Sections)) {
        $h = $s.Headers.Item(1).Range.Text -replace "`r", ''
        "[$($s.Range.Start)-$($s.Range.End) start=$($s.PageSetup.SectionStart) orient=$($s.PageSetup.Orientation) header=$h]"
    }
    "sections=$($Doc.Sections.Count) $($items -join ' ')"
}
function Get-State {
    $types = (@($Doc.OMaths) | ForEach-Object { [int]$_.Type }) -join ','
    "text=[$(Show $Doc.Content)] maths=$($Doc.OMaths.Count) types=$types paras=$($Doc.Paragraphs.Count) sel=$($Word.Selection.Start)-$($Word.Selection.End)"
}
function Get-Fingerprint { "$(Show $Doc.Content)|$($Doc.OMaths.Count)|$(Get-Sections)" }
function Invoke-Case([string]$Name, [scriptblock]$Body) {
    $started = Get-Date
    "== $Name"
    try { & $Body | ForEach-Object { "   $_" } }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "   EXCEPTION $($e.Message) @ $($_.InvocationInfo.ScriptLineNumber)" }
    finally {
        try { foreach ($d in @($Word.Documents)) { $d.Close([ref]0) } } catch { "   close: $($_.Exception.Message)" }
        "   ($([int]((Get-Date) - $started).TotalMilliseconds) ms)"
    }
}
