# Colours of a comment line broken by a lone CR and by CRLF, against a CorrectEqn.Core.dll.
param($Dll)
Add-Type -Path $Dll
foreach ($t in "%a`r%b", "%a`r`n%b") { ($t.Replace("`r",'<CR>').Replace("`n",'<LF>')) + ' => ' + ((@([CorrectEqn.Core.Editor.LatexHighlight]::Scan($t)) | ForEach-Object { "$($_.Kind) $($_.Start)+$($_.Length)" }) -join ', ') }
