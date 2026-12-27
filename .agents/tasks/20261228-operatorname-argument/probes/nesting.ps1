# Nesting checks for 20261228-operatorname-argument: braces inside the argument of \operatorname against the parser's
# nesting limit (MaxNesting = 255), compared with plain groups. -Dll: the CorrectEqn.Core.dll to test.
param([Parameter(Mandatory = $true)][string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
function Braces([int]$n, [string]$inner) { ('{' * $n) + $inner + ('}' * $n) }
function Try-Convert([string]$label, [string]$latex) {
    $result = try { $null = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($latex, 'Inline'), $empty); 'converts' }
    catch { $e = $_.Exception.InnerException; '{0} at {1}' -f $e.Kind, $e.Position }
    $read = [CorrectEqn.Core.EquationSource]::Read($latex, { $true }, $empty)
    '{0,-48} {1}; Read: {2}, approximation {3}' -f $label, $result, $read.Kind, $(if ($read.Approximation) { 'yes' } else { 'none' })
}
Try-Convert 'groups 255' (Braces 255 'x')
Try-Convert 'groups 256' (Braces 256 'x')
Try-Convert '\operatorname{ + 254 braces' ('\operatorname{' + (Braces 254 'x') + '}y')
Try-Convert '\operatorname{ + 255 braces' ('\operatorname{' + (Braces 255 'x') + '}y')
Try-Convert '\operatorname{ + 300 braces' ('\operatorname{' + (Braces 300 'x') + '}y')
Try-Convert '200 groups, \operatorname{ + 54 braces' (Braces 200 ('\operatorname{' + (Braces 54 'x') + '}y'))
Try-Convert '200 groups, \operatorname{ + 55 braces' (Braces 200 ('\operatorname{' + (Braces 55 'x') + '}y'))
Try-Convert '255 groups, \operatorname{x}' (Braces 254 ('\operatorname{x}y'))
Try-Convert '\sin(\operatorname{ + 253 braces)' ('\sin(\operatorname{' + (Braces 253 'x') + '}y)')
Try-Convert '\sin(\operatorname{ + 254 braces)' ('\sin(\operatorname{' + (Braces 254 'x') + '}y)')
