# Probe: for inline equations whose paragraph holds only white space besides them (Word keeps them inline, but
# CoversWholeParagraphs is true, so the editor's replacement reads its text as display), does the written LaTeX,
# converted in display mode, reproduce the inline equation? Also: can the writer write the inline OMML in display mode?
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'))
$ErrorActionPreference = 'Stop'
$core = (Resolve-Path $Dll).Path
$null = [Reflection.Assembly]::LoadFrom($core)
Add-Type -ReferencedAssemblies $core, System.Xml, System.Xml.Linq, System.Runtime, netstandard -TypeDefinition @'
using System;
using System.Linq;
using System.Xml.Linq;
using CorrectEqn.Core;
using CorrectEqn.Core.Writing;
public static class Mismatch
{
    static readonly XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    static XElement Math(XElement paragraph) { return paragraph.Descendants(m + "oMath").First(); }
    public static string Run(string source)
    {
        var inline = Math(OmmlConverter.Convert(new LatexInput(source, MathMode.Inline)));
        var written = OmmlLatexWriter.Write(inline, MathMode.Inline);
        var display = Math(OmmlConverter.Convert(new LatexInput(written, MathMode.Display)));
        string asDisplay;
        try { asDisplay = OmmlLatexWriter.Write(inline, MathMode.Display); }
        catch (OmmlNotWritableException e) { asDisplay = "not writable (" + e.Construct + ")"; }
        return string.Format("[{0}] written inline [{1}]; display conversion of it equals the inline OMML: {2}; written in display mode: [{3}]",
            source, written, XNode.DeepEquals(inline, display), asDisplay);
    }
}
'@
$out = foreach ($source in 'a+b', '\sum_{i}x_i', '\frac{a}{b}', '\lim_{n\to\infty}a_n') { [Mismatch]::Run($source) }
$out; $out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-mode-mismatch-core.txt')
