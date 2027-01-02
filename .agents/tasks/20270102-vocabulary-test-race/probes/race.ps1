param([string]$Dll)
Add-Type -Path $Dll
$code = @'
using System; using System.Threading; using CorrectEqn.Core.Editor; using CorrectEqn.Core.Latex;
public static class Race {
  public static string Run(int rounds, bool other) {
    var stop = false; int otherCalls = 0;
    var t = new Thread(() => { while (!Volatile.Read(ref stop)) { if (other) { LatexVocabulary.Build(LatexMacros.Empty); otherCalls++; } } });
    t.Start();
    int fails = 0;
    for (int i = 0; i < rounds; i++) {
      var macros = LatexMacros.Parse(@"\newcommand\myop{x}");
      var first = LatexVocabulary.Build(macros);
      var reparsed = LatexMacros.Parse(@"\newcommand\myop{x}");
      var second = LatexVocabulary.Build(reparsed);
      if (!ReferenceEquals(first, second)) fails++;
    }
    Volatile.Write(ref stop, true); t.Join();
    return "rounds=" + rounds + " other=" + other + " fails=" + fails + " otherCalls=" + otherCalls;
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies $Dll
[Race]::Run(200, $false)
[Race]::Run(200, $true)
