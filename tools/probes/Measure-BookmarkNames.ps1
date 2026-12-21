# Times and counts allocations of TryGetBookmarkName and LabelOf for a Core DLL. Run in a fresh process per DLL.
param([Parameter(Mandatory = $true)][string]$Dll, [int]$Calls = 1000000)
[AppDomain]::MonitoringIsEnabled = $true
Add-Type -Path $Dll
$labels = 'eq1', 'eq:navier-stokes', 'eq:E_field'
$names = foreach ($l in $labels) { $n = $null; [void][CorrectEqn.Core.Numbering.EquationLabels]::TryGetBookmarkName($l, [ref]$n); $n }
$code = @'
using System;
public static class BookmarkNameLoop {
    public static string Encode(string label, int calls) {
        string name = null; var before = AppDomain.CurrentDomain.MonitoringTotalAllocatedMemorySize;
        var watch = System.Diagnostics.Stopwatch.StartNew();
        for (var i = 0; i < calls; i++) CorrectEqn.Core.Numbering.EquationLabels.TryGetBookmarkName(label, out name);
        watch.Stop(); var bytes = AppDomain.CurrentDomain.MonitoringTotalAllocatedMemorySize - before;
        return string.Format("encode {0,-18} {1,7:F1} ns/call {2,6:F1} B/call", label, watch.Elapsed.TotalMilliseconds * 1e6 / calls, (double)bytes / calls);
    }
    public static string Decode(string name, int calls) {
        string label = null; var before = AppDomain.CurrentDomain.MonitoringTotalAllocatedMemorySize;
        var watch = System.Diagnostics.Stopwatch.StartNew();
        for (var i = 0; i < calls; i++) label = CorrectEqn.Core.Numbering.EquationLabels.LabelOf(name);
        watch.Stop(); var bytes = AppDomain.CurrentDomain.MonitoringTotalAllocatedMemorySize - before;
        return string.Format("decode {0,-18} {1,7:F1} ns/call {2,6:F1} B/call", name, watch.Elapsed.TotalMilliseconds * 1e6 / calls, (double)bytes / calls);
    }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies $Dll
foreach ($l in $labels) { [void][BookmarkNameLoop]::Encode($l, 10000) }   # warm-up
foreach ($l in $labels) { [BookmarkNameLoop]::Encode($l, $Calls) }
foreach ($n in $names) { [void][BookmarkNameLoop]::Decode($n, 10000) }
foreach ($n in $names) { [BookmarkNameLoop]::Decode($n, $Calls) }
