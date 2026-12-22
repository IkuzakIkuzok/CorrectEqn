# Probe: can LaTeX that passes the editor's opening check (OmmlLatexWriter.Write re-converts it without macros in the
# equation's own mode) fail the editor's live check (EquationSource.Read with the user's macros and the selection's
# paragraph coverage)? Converts sample LaTeX to OMML, writes it back, then reads the written text as the live check does.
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
public static class Paths
{
    public static string Run(string mode, bool covers, string macros, string source)
    {
        var mathMode = (MathMode)Enum.Parse(typeof(MathMode), mode);
        XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
        var paragraph = OmmlConverter.Convert(new LatexInput(source, mathMode));
        var written = OmmlLatexWriter.Write(paragraph.Descendants(m + "oMath").First(), mathMode);
        var reading = EquationSource.Read(written, () => covers, LatexMacros.Parse(macros));
        var result = reading.Error == null ? "no error (" + reading.Kind + ")" : "error " + reading.Error.Kind + " (" + reading.Kind + ")";
        return string.Format("{0} equation, covers {1}, macros [{2}]: [{3}] written [{4}] -> live check {5}", mode, covers, macros, source, written.Replace("\n", "\\n"), result);
    }
}
'@
$out = New-Object System.Collections.Generic.List[string]
$cases = @(
    @('Inline', $false, '', 'a+\alpha^{2}'),
    @('Display', $true, '', '\begin{align}a&=b\\c&=d\end{align}'),
    @('Display', $true, '', 'a=b\tag{A}'),
    @('Display', $false, '', 'a=b\tag{A}'),
    @('Display', $false, '', 'x+y'),
    @('Inline', $true, '', 'x+y'),
    @('Inline', $false, '\renewcommand{\vec}[1]{\mathbf{#1}}', '\vec{a}'),
    @('Inline', $false, '\renewcommand{\alpha}{\nosuchcommand}', 'a+\alpha'),
    @('Inline', $false, '\renewcommand{\frac}[3]{#1#2#3}', '\frac{a}{b}'))
foreach ($case in $cases) { $line = [Paths]::Run($case[0], $case[1], $case[2], $case[3]); $out.Add($line); $line }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-initial-check-paths.txt')
