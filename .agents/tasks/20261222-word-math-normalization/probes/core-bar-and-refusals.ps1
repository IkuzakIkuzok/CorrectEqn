# Probe (Core): the writer's output for (a) the converter's \underline{x} and \overline{x} with m:barPr removed
# entirely, (b) a run whose m:t holds a~b (U+007E) or a^b (U+005E), with and without m:nor. Run on the current build
# and with the prototype of 20261222-word-math-normalization applied. Usage: -Dll <CorrectEqn.Core.dll> -ResultFile <name>
param([string]$Dll, [string]$ResultFile)
$core = (Resolve-Path $Dll).Path
$null = [Reflection.Assembly]::LoadFrom($core)
Add-Type -ReferencedAssemblies $core, System.Xml, System.Xml.Linq, System.Runtime, netstandard -TypeDefinition @'
using System; using System.Linq; using System.Xml.Linq; using CorrectEqn.Core; using CorrectEqn.Core.Writing;
public static class BarProbe {
  static readonly XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
  static string W(XElement e) { try { return "[" + OmmlLatexWriter.Write(e, MathMode.Inline) + "]"; } catch (OmmlNotWritableException x) { return "NOT WRITABLE (" + x.Construct + ")"; } }
  static XElement Math(string latex) { return OmmlConverter.Convert(new LatexInput(latex, MathMode.Inline)).Descendants(m + "oMath").First(); }
  public static string NoBarPr(string latex) {
    var math = Math(latex); math.Descendants(m + "barPr").Remove();
    return latex + " without m:barPr " + W(math);
  }
  public static string Text(string text, bool nor) {
    var math = Math(nor ? @"\text{x}" : "x");
    math.Descendants(m + "t").First().Value = text;
    return (nor ? "m:nor " : "math ") + "run [" + text + "] " + W(math);
  }
}
'@
$lines = @([BarProbe]::NoBarPr('\underline{x}'), [BarProbe]::NoBarPr('\overline{x}'),
    [BarProbe]::Text('a~b', $false), [BarProbe]::Text('a^b', $false), [BarProbe]::Text('a~b', $true), [BarProbe]::Text('a^b', $true))
$lines; $lines | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
