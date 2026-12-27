# Does main 044d8bf (-Main) give, for each source typed with the name's characters, the same OMML as the prototype
# (-New) gives for the spelling of the new reading? If so, Word probes through main's add-in (name-alignment.ps1,
# name-editing.ps1) cover the new names exactly. Text crosses processes as Base64 UTF-8.
param([string]$Main, [string]$New, [string]$Dll, [string]$Latex, [string]$Mode = 'Display')
if ($Dll) {
    Add-Type -AssemblyName System.Xml.Linq
    Add-Type -Path $Dll
    try {
        $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Latex)), $Mode), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
        [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($p.ToString([Xml.Linq.SaveOptions]::DisableFormatting)))
    } catch { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('error ' + $_.Exception.InnerException.Message)) }
    return
}
function Convert-With([string]$dll, [string]$latex, [string]$mode) {
    $b = powershell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Dll $dll -Mode $mode -Latex ([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($latex)))
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b))
}
$em = [string][char]0x2003; $thin = [string][char]0x2009
$pairs = @(
    @('\begin{aligned}\operatorname{a&b}x&=c\\d&=e\end{aligned}', '\begin{aligned}\operatorname{a\&b}x&=c\\d&=e\end{aligned}', 'Display'),
    @('\operatorname{a\b}x', '\operatorname{a\backslash b}x', 'Inline'),
    @('\operatorname{a b}x', '\operatorname{a\ b}x', 'Inline'),
    @("\operatorname{a${em}b}x", '\operatorname{a\quad b}x', 'Inline'),
    @("\operatorname{arg${thin}max}x", '\operatorname{arg\,max}x', 'Inline'),
    @('\operatorname*{a\b}_{n}y', '\operatorname*{a\backslash b}_{n}y', 'Display'))
foreach ($pair in $pairs) {
    $a = Convert-With $Main $pair[0] $pair[2]
    $b = Convert-With $New $pair[1] $pair[2]
    $name = [regex]::Match($b, 'fName>.*?<(?:\w+:)?t(?: [^>]*)?>([^<]*)<').Groups[1].Value
    $shown = ($name.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join ''
    '{0}: main {1} equals prototype {2}: {3}; name text {4}' -f $pair[2], $pair[0], $pair[1], ($a -ceq $b), $shown
}
