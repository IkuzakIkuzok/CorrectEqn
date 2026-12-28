# Prototype checks for 20261228-operatorname-argument. -Old: main's CorrectEqn.Core.dll; -New: the prototype's.
# Part 1 converts each source with -New and shows the operator name's text (or the error); part 3 does the same with
# approximate conversion.
# Part 2 converts each source with -Old (an equation already in a document) and with -New, writes each OMML back
# with -New's OmmlLatexWriter, and reports whether the written text converts (with -New) to the same OMML.
# Characters above U+007E are shown as <U+XXXX>. Text crosses processes as Base64 UTF-8.
param([string]$Old, [string]$New, [string]$Step, [string]$Dll, [string]$Mode, [string]$Source, [string]$Xml)
function Show-Chars([string]$text) { ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
function To64([string]$t) { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($t)) }
function From64([string]$t) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($t)) }
if ($Step) {
    Add-Type -AssemblyName System.Xml.Linq
    Add-Type -Path $Dll
    $m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
    $empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
    $src = From64 $Source
    if ($Step -in 'convert', 'approximate') {
        try {
            $in = [CorrectEqn.Core.LatexInput]::new($src, $Mode)
            $p = if ($Step -eq 'approximate') { [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($in, $empty).Paragraph } else { [CorrectEqn.Core.OmmlConverter]::Convert($in, $empty) }
            To64 $p.ToString([Xml.Linq.SaveOptions]::DisableFormatting)
        }
        catch { $e = $_.Exception.InnerException; To64 ("error {0} at {1}{2}" -f $e.Kind, $e.Position, $(if ($e.Detail) { ', ' + $e.Detail } else { '' })) }
        return
    }
    $text = From64 $Xml
    $p = [Xml.Linq.XElement]::Parse($text)
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::$Mode)
        $again = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($back, $Mode), $empty).ToString([Xml.Linq.SaveOptions]::DisableFormatting)
        To64 ($back + "`t" + ($again -eq $text))
    } catch { To64 ('not writable: ' + $_.Exception.Message + "`t") }
    return
}
function Invoke-Step([string]$step, [string]$dll, [string]$mode, [string]$source, [string]$xml = '') {
    From64 (powershell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Step $step -Dll $dll -Mode $mode -Source (To64 $source) -Xml $(if ($xml) { To64 $xml } else { 'AA==' }))
}
function Name-Text([string]$xml) {
    if ($xml.StartsWith('error')) { return $xml }
    $x = [xml]$xml; $ns = New-Object Xml.XmlNamespaceManager($x.NameTable); $ns.AddNamespace('m', 'http://schemas.openxmlformats.org/officeDocument/2006/math')
    '[' + (Show-Chars (($x.SelectNodes('//m:fName//m:t', $ns) | Select-Object -First 1).InnerText)) + ']'
}
$thin = [string][char]0x2009
"== Part 1: name text (prototype, inline)"
foreach ($s in '\operatorname{tr}A', '\operatorname*{arg\,max}_x f', '\operatorname{a b}x', '\operatorname{a\ b}x', '\operatorname{a~b}x', '\operatorname{a\:b}x', '\operatorname{a\;b}x',
    '\operatorname{a\!b}x', '\operatorname{a\quad b}x', '\operatorname{a\qquad b}x', '\operatorname{a\enspace b}x', '\operatorname{a\nobreakspace b}x', '\operatorname{a\thinspace b}x',
    "\operatorname{a${thin}b}x", '\operatorname{a-b*c''d.e/f:g}x', '\operatorname{\{x\}\#\%\&\_\$}y', '\operatorname{\alpha\Delta}x', '\operatorname{\tcohm}x', '\operatorname{\backslash}x',
    '\operatorname{a\backslash b}x', '\operatorname{a{b}c}x', '\operatorname{a{}b}x', '\operatorname{a^b}x', '\operatorname{a_b}x', '\operatorname{a&b}x', '\operatorname{a#b}x', '\operatorname{\mathrm{y}}x',
    '\operatorname{\frac12}x', '\operatorname{\alhpa}x', '\operatorname{\sum}x', '\operatorname{\text{a}}x', '\operatorname{a', '\operatorname x', '\operatorname*{x', '\operatornamewithlimits{arg\,max}_x f',
    '\operatorname{\varinjlim}x', '\operatorname{\color{red}a}x', '\operatorname{\rm a}x', '\operatorname{a\\b}x', '\operatorname{\limits}x', '\operatorname{\@}x',
    "\operatorname{a$([char]::ConvertFromUtf32(0x1D538))b}x", "\operatorname{a%c`nb}x", '\operatorname{a''''b}x', '\operatorname{}x', '\operatorname{a\,\,b}x', '\operatorname{a$b}x', '\operatorname{a\$b}x') {
    "{0,-44} {1}" -f (Show-Chars $s), (Name-Text (Invoke-Step convert $New Inline $s))
}
"== Part 3: name text (prototype, approximate, inline)"
foreach ($s in '\operatorname{\varinjlim}x', '\operatorname{\alhpa}x', '\operatorname{\mathrm{y}}x', '\operatorname{arg\,max}x') {
    "{0,-44} {1}" -f (Show-Chars $s), (Name-Text (Invoke-Step approximate $New Inline $s))
}
"== Part 2: read-back (written with the prototype)"
foreach ($s in '\operatorname*{arg\,max}_x f', '\operatorname{a b}x', '\operatorname{a\ b}x', '\operatorname{a~b}x', '\operatorname{a\quad b}x', '\operatorname{a\quad1}x', '\operatorname{a\qquad b}x',
    '\operatorname{a\enspace b}x', '\operatorname{a\:b\;c}x', '\operatorname{\{x\}\#\%\&\_\$}y', '\operatorname{a-b*c''d}x', '\operatorname{\alpha}x', '\operatorname{\backslash}x', '\operatorname{a\backslash b}x',
    '\operatorname{a\backslash,b}x', '\operatorname*{\mathrm{y}}_n a', '\operatorname{a^b}x', '\operatorname{a\alpha}x', '\operatorname{\Delta\ldots}x', '\operatorname{a\alpha b}x', '\operatorname{\tcohm}x', '\operatorname{a\%b}x', '\operatorname{\backslash backslash}x',
    "\operatorname{a$([char]::ConvertFromUtf32(0x1D538))b}x", '\operatorname{a\nobreakspace b}x', '\operatorname{a\ \ b}x', '\operatorname{\backslash\ }x', '\operatorname{a:b|c/d<e\colon f\vert g}x') {
    foreach ($which in 'old', 'new') {
        $xml = Invoke-Step convert $(if ($which -eq 'old') { $Old } else { $New }) Inline $s
        if ($xml.StartsWith('error')) { "{0,-40} {1}: {2}" -f (Show-Chars $s), $which, $xml; continue }
        $r = (Invoke-Step write $New Inline $s $xml).Split("`t")
        "{0,-40} {1}: name {2,-22} -> {3}  same OMML: {4}" -f (Show-Chars $s), $which, (Name-Text $xml), (Show-Chars $r[0]), $r[1]
    }
}
