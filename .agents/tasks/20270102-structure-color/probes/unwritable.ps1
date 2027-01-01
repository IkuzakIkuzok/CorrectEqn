# Probe for 20270102-structure-color. # Converts a source, applies an edit that imitates a change made in Word, then writes it with the given Core.
param([string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
$w = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
function Conv($s) { @(([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($s, [CorrectEqn.Core.MathMode]::Inline)))).Descendants($m + 'oMath'))[0] }
function Show($label, $math) {
  try { "$label`t" + [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]::Inline) } catch { "$label`tERR " + $_.Exception.InnerException.Message }
}
function CtrlRed() { New-Object Xml.Linq.XElement(($m + 'ctrlPr'), (New-Object Xml.Linq.XElement(($w + 'rPr'), (New-Object Xml.Linq.XElement(($w + 'color'), (New-Object Xml.Linq.XAttribute(($w + 'val'), 'FF0000'))))))) }
# U1: a red fraction whose numerator is set back to automatic colour.
$x = Conv '\textcolor{red}{\frac{a}{b}}'; $c = @(@($x.Descendants($m + 'num'))[0].Descendants($w + 'color')); foreach ($e in $c) { $e.Remove() }; Show 'U1 red frac, black numerator' $x
# U2: the fraction bar coloured only (runs black).
$x = Conv '\frac{a}{b}'; $fPr = New-Object Xml.Linq.XElement(($m + 'fPr'), (CtrlRed)); @($x.Descendants($m + 'f'))[0].AddFirst($fPr); Show 'U2 red bar only' $x
# U3: runs coloured inside an arrow without control colour.
Show 'U3 arrow, blue label' (Conv '\xrightarrow{\color{blue}x}:=b')
Show 'U3b arrow, blue label alone' (Conv '\xrightarrow{\color{blue}x}')
# U4: a coloured equation whose box also has a control colour (as Word may write).
$x = Conv '\color{red}a:b'; foreach ($b in @($x.Descendants($m + 'box'))) { $b.AddFirst((New-Object Xml.Linq.XElement(($m + 'boxPr'), (CtrlRed)))) }; Show 'U4 box control colour' $x
# U5: red fraction, inner radical with no control colour (runs red).
$x = Conv '\textcolor{red}{\frac{\sqrt{a}}{b}}'; @($x.Descendants($m + 'radPr'))[0].Elements($m + 'ctrlPr').Remove(); Show 'U5 red frac, radical sign black' $x
# U6: sSup with control colour but base black.
$x = Conv '\textcolor{red}{x^{2}}'; $c = @(@($x.Descendants($m + 'e'))[0].Descendants($w + 'color')); foreach ($e in $c) { $e.Remove() }; Show 'U6 red script, black base' $x
# U7: red fraction, inner superscript with no control colour (runs red; the superscript draws nothing).
$x = Conv '\textcolor{red}{\frac{x^{2}}{b}}'; @($x.Descendants($m + 'sSupPr'))[0].Elements($m + 'ctrlPr').Remove(); Show 'U7 red frac, superscript uncoloured' $x
# U8: red \sideset whose left corner is set back to automatic colour (the n-ary symbol stays red). \sideset needs display.
$x = @(([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput('\textcolor{red}{\sideset{_a}{_b}\sum}', [CorrectEqn.Core.MathMode]::Display)))).Descendants($m + 'oMath'))[0]
$c = @(@($x.Descendants($m + 'sPre'))[0].Element($m + 'sub').Descendants($w + 'color')); foreach ($e in $c) { $e.Remove() }
try { "U8 red sideset, black left corner`t" + [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($x, [CorrectEqn.Core.MathMode]::Display) } catch { "U8 red sideset, black left corner`tERR " + $_.Exception.InnerException.Message }
# U9: red \underbrace whose limit holds a radical set back to automatic colour (its run stays red).
$x = Conv '\textcolor{red}{\underbrace{x}_{\sqrt{n}}}'; @($x.Descendants($m + 'radPr'))[0].Elements($m + 'ctrlPr').Remove(); Show 'U9 red underbrace, black radical in the limit' $x
# U10: red \sideset whose left corner holds a radical set back to automatic colour (its run stays red). Display.
$x = @(([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput('\textcolor{red}{\sideset{_{\sqrt{a}}}{_b}\sum}', [CorrectEqn.Core.MathMode]::Display)))).Descendants($m + 'oMath'))[0]
@($x.Descendants($m + 'radPr'))[0].Elements($m + 'ctrlPr').Remove()
try { "U10 red sideset, black radical in the left corner`t" + [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($x, [CorrectEqn.Core.MathMode]::Display) } catch { "U10 red sideset, black radical in the left corner`tERR " + $_.Exception.InnerException.Message }
