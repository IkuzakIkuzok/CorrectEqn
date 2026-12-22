# Probe (prototype OmmlLatexWriter.Write(oMath, mode, macros), which converts the written LaTeX back with the macros):
# which equations does the writer refuse when macros.tex redefines a command, and with which construct? Each case
# converts the LaTeX without macros (as an equation already in the document), then writes it with and without the
# macros, and reads the macro-aware text as the editor's replacement does (EquationSource.Read with the macros).
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'))
$ErrorActionPreference = 'Stop'
$core = (Resolve-Path $Dll).Path
$null = [Reflection.Assembly]::LoadFrom($core)
Add-Type -ReferencedAssemblies $core, System.Xml, System.Xml.Linq, System.Runtime, netstandard -TypeDefinition @'
using System;
using System.Linq;
using System.Xml.Linq;
using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
public static class WithMacros
{
    static readonly XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    static string Write(XElement math, MathMode mode, LatexMacros macros)
    {
        try { return "[" + OmmlLatexWriter.Write(math, mode, macros).Replace("\n", "\\n") + "]"; }
        catch (OmmlNotWritableException e) { return "not writable (" + e.Construct + ")"; }
    }
    public static string Run(string mode, string macros, string source)
    {
        var mathMode = (MathMode)Enum.Parse(typeof(MathMode), mode);
        var math = OmmlConverter.Convert(new LatexInput(source, mathMode)).Descendants(m + "oMath").First();
        var parsed = LatexMacros.Parse(macros);
        var result = string.Format("{0} [{1}] macros [{2}]: without macros {3}; with macros {4}", mode, source, macros,
            Write(math, mathMode, LatexMacros.Empty), Write(math, mathMode, parsed));
        try
        {
            var text = OmmlLatexWriter.Write(math, mathMode, parsed);
            var reading = EquationSource.Read(text, () => mathMode == MathMode.Display, parsed);
            var same = reading.Paragraph != null && XNode.DeepEquals(
                new XElement(reading.Paragraph.Descendants(m + "oMath").First()), new XElement(math));
            result += string.Format("; replacement reading: {0}, same OMML {1}", reading.Error == null ? "no error" : "error " + reading.Error.Kind, same);
        }
        catch (OmmlNotWritableException) { }
        return result;
    }
}
'@
$cases = @(
    @('Inline', '\renewcommand{\vec}[1]{\mathbf{#1}}', '\vec{a}+b'),
    @('Inline', '\renewcommand{\vec}[1]{\mathbf{#1}}', 'a+b'),
    @('Inline', '\renewcommand{\alpha}{\nosuchcommand}', 'a+\alpha'),
    @('Inline', '\renewcommand{\frac}[3]{#1#2#3}', '\frac{a}{b}'),
    @('Inline', '\renewcommand{\leq}{<}', 'a\le b'),
    @('Inline', '\newcommand{\R}{\mathbb{R}}', 'x\in\mathbb{R}'),
    @('Display', '\renewcommand{\sum}{\prod}', '\sum_{i}x_{i}'),
    @('Display', '\renewcommand{\vec}[1]{\mathbf{#1}}', '\vec{a}+b'),
    @('Display', '\renewcommand{\vec}[1]{\mathbf{#1}}', '\begin{align}\vec{a}&=b\\c&=d\end{align}'))
$out = foreach ($case in $cases) { [WithMacros]::Run($case[0], $case[1], $case[2]) }
$out += try { [CorrectEqn.Core.Latex.LatexMacros]::Parse('\newcommand{\x}') | Out-Null; 'Parse [\newcommand{\x}]: accepted' } catch { 'Parse [\newcommand{\x}]: ' + $_.Exception.InnerException.GetType().Name + ' at ' + $_.Exception.InnerException.Position }
$out; $out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-writer-with-macros.txt')
