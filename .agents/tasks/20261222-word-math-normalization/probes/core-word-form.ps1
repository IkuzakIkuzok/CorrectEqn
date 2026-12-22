# Probe (Core, run with the prototype of 20261222-word-math-normalization applied; the patch is not committed): the
# writer's output for the converter's OMML and for the same OMML in Word's stored form (WordForm below, from
# result-read-back-sweep.txt). Usage: -Dll <path to CorrectEqn.Core.dll>
param([string]$Dll)
$null = [Reflection.Assembly]::LoadFrom($Dll)
Add-Type -ReferencedAssemblies $Dll, System.Xml, System.Xml.Linq, System.Runtime, netstandard -TypeDefinition @'
using System; using System.Linq; using System.Xml.Linq; using CorrectEqn.Core; using CorrectEqn.Core.Writing;
public static class X {
  static readonly XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
  // Word's stored form: U+2212/U+2217/U+2032 in math runs (not m:nor, not in m:fName) become -, *, '; m:pos bot and m:vertJc top dropped.
  public static XElement WordForm(XElement math) {
    var w = new XElement(math);
    foreach (var t in w.Descendants(m + "t")) {
      var r = t.Parent; if (r.Element(m + "rPr") != null && r.Element(m + "rPr").Element(m + "nor") != null) continue;
      if (t.Ancestors(m + "fName").Any()) continue;
      t.Value = t.Value.Replace('\u2212','-').Replace('\u2217','*').Replace('\u2032','\'');
    }
    foreach (var p in w.Descendants(m + "pos").Where(p => (string)p.Attribute(m + "val") == "bot" && (p.Parent.Name == m + "barPr" || p.Parent.Name == m + "groupChrPr")).ToList()) p.Remove();
    foreach (var p in w.Descendants(m + "vertJc").Where(p => (string)p.Attribute(m + "val") == "top" && p.Parent.Name == m + "groupChrPr").ToList()) p.Remove();
    return w;
  }
  public static string Run(string body, string mode) {
    var mm = (MathMode)Enum.Parse(typeof(MathMode), mode);
    var math = OmmlConverter.Convert(new LatexInput(body, mm)).Descendants(m + "oMath").First();
    Func<XElement,string> w = e => { try { return "[" + OmmlLatexWriter.Write(e, mm).Replace("\n","\\n") + "]"; } catch (OmmlNotWritableException x) { return "NOT WRITABLE (" + x.Construct + ")"; } };
    return mode + " [" + body + "] converter " + w(math) + " | Word form " + w(WordForm(math));
  }
}
'@
foreach ($c in @(@('a-b','Inline'),@('-1','Inline'),@('x^{-1}','Inline'),@('a*b','Inline'),@('a\ast b','Inline'),@("f'",'Inline'),@("f'''",'Inline'),@('f^{\prime}','Inline'),@('\mathrm{a-b}','Inline'),@('\text{e-mail}','Inline'),@('\text{a*b}','Inline'),@("\text{it's}",'Inline'),@('\operatorname{a-b}x','Inline'),@('a\xrightarrow{f}b','Inline'),@('a\xleftarrow{f}b','Inline'),@('\underline{x}','Inline'),@('\overline{x}','Inline'),@('\underline{\underline{x}_2}_2','Display'),@('\overrightarrow{ab}','Inline'),@('\underrightarrow{ab}','Inline'),@('\overbrace{a+b}^{n}','Inline'),@('\underbrace{a+b}_{n}','Inline'),@("x^{-1}+a*b+f'",'Display'),@("x^{-1}+a*b+f'",'Inline'),@('\sum_{i}(-1)^i a_i','Display'),@('a-b','Display'),@('a^b','Inline'),@('a~b','Inline'))) { [X]::Run($c[0], $c[1]) }
