# Probe (Core, current build): the writer's output for the converter's \operatorname{a-b}x, and for the same OMML
# with the operator name's U+002D changed to U+2212 (spec 20261222-word-math-normalization, N5).
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'))
$core = (Resolve-Path $Dll).Path
$null = [Reflection.Assembly]::LoadFrom($core)
Add-Type -ReferencedAssemblies $core, System.Xml, System.Xml.Linq, System.Runtime, netstandard -TypeDefinition @'
using System; using System.Linq; using System.Xml.Linq; using CorrectEqn.Core; using CorrectEqn.Core.Writing;
public static class OperatorMinus {
  static readonly XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
  static string Show(string s) { return string.Concat(s.Select(c => c > 126 ? string.Format("<U+{0:X4}>", (int)c) : c.ToString())); }
  public static string Run() {
    var math = OmmlConverter.Convert(new LatexInput(@"\operatorname{a-b}x", MathMode.Inline)).Descendants(m + "oMath").First();
    var name = math.Descendants(m + "fName").Descendants(m + "t").First();
    var original = Show(name.Value);
    var written = OmmlLatexWriter.Write(math, MathMode.Inline);
    name.Value = name.Value.Replace('-', '\u2212');
    string changed;
    try { changed = Show(OmmlLatexWriter.Write(math, MathMode.Inline)); } catch (OmmlNotWritableException e) { changed = "NOT WRITABLE (" + e.Construct + ")"; }
    return "fName text [" + original + "] written [" + Show(written) + "]; with U+2212 in the name: [" + changed + "]";
  }
}
'@
$line = [OperatorMinus]::Run(); $line; $line | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-operator-name-minus.txt')
