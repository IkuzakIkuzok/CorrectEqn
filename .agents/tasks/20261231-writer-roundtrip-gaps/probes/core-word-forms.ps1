<#
Writes back hand-built m:oMath elements in forms Word stores (w:b / w:i with and without w:val on text runs, w:b on a
math run, w:bCs) with the given Core, in inline mode. Prints the case name, then the written text or the writer's
failure.
#>
param([string]$Dll)
Add-Type -Path $Dll
$ns = 'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math" xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
function Text-Run([string]$wrPr, [string]$text = 'ab') { "<m:r><m:rPr><m:nor/></m:rPr><w:rPr>$wrPr</w:rPr><m:t>$text</m:t></m:r>" }
$cases = [ordered]@{
    'F1 w:b' = Text-Run '<w:b/>'
    'F2 w:b val=1' = Text-Run '<w:b w:val="1"/>'
    'F3 w:b val=true' = Text-Run '<w:b w:val="true"/>'
    'F4 w:b val=0' = Text-Run '<w:b w:val="0"/>'
    'F5 w:b val=false' = Text-Run '<w:b w:val="false"/>'
    'F6 w:i val=on' = Text-Run '<w:i w:val="on"/>'
    'F7 w:i val=off' = Text-Run '<w:i w:val="off"/>'
    'F8 w:b w:i' = Text-Run '<w:b/><w:i/>'
    'F9 w:b w:i val=0' = Text-Run '<w:b/><w:i w:val="0"/>'
    'F10 w:b w:bCs w:rFonts' = Text-Run '<w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math"/><w:b/><w:bCs/>'
    'F11 w:b w:color' = Text-Run '<w:b/><w:color w:val="FF0000"/>'
    'F12 w:b on math run' = '<m:r><w:rPr><w:b/></w:rPr><m:t>x</m:t></m:r>'
    'F13 w:i on math run' = '<m:r><w:rPr><w:i/></w:rPr><m:t>x</m:t></m:r>'
    'F14 w:b on a text run next to a plain one' = (Text-Run '' 'a') + (Text-Run '<w:b/>' 'b')
}
foreach ($name in $cases.Keys) {
    $om = [Xml.Linq.XElement]::Parse("<m:oMath $ns>$($cases[$name])</m:oMath>")
    try { "$name -> [$([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, 'Inline'))]" }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "$name -> FAIL $($e.Message)" }
}
[Environment]::Exit(0)
