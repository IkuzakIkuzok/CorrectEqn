# Probe for issue #60 (task 20261231-script-letter-number): which math runs Word returns for a numbered display
# equation whose last character before the number has a math font (m:scr or m:sty), and for inline equations
# (inputs starting with inline:), and what the LaTeX editor's ReadEquation gives for it. Each input is inserted through InsertFromEditor into an empty paragraph of a new
# document, read back (WordOpenXML), saved as .docx, reopened and read again. Run with Word closed on a test
# automation build:
#   powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 900 <this> -Configuration Release
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string[]]$Input = @())

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$w = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/wordprocessingml/2006/main')

$inputs = @(
    'x\in\mathbb{R}\tag{1}', 'x\in\mathbb{R}^{n}\tag{1}', '\mathcal{L}=0\tag{1}', 'x\in\mathbb{R},\tag{1}',
    '\begin{equation}x\in\mathbb{R}\label{e:1}\end{equation}', '\mathcal{L}\tag*{(A)}', '\mathfrak{g}\tag{B}',
    '\mathbb{R}\tag{1}', 'x\in\mathsf{R}\tag{1}', 'x\in\mathtt{R}\tag{1}', 'x\in\mathbf{R}\tag{1}', 'x\in\mathrm{R}\tag{1}',
    'x\in\mathit{R}\tag{1}', 'x\in\boldsymbol{R}\tag{1}', 'x\in\boldsymbol{\mathcal{R}}\tag{1}', 'x\in\mathbb{RC}\tag{1}',
    'x\in\mathbb{R}\tag{$\mathbb{A}$}', 'x\in\mathbb{R}\tag{(1)}', 'x\in\mathbb{R}\tag*{}', 'x=\text{a}\tag{1}',
    'x\in\mathbb{1}\tag{1}', 'x\in\mathbb{R}\notag',
    '\begin{align}x&\in\mathbb{R}\label{a:1}\\y&\in\mathbb{C}\label{a:2}\end{align}',
    '\begin{align}x&\in\mathbb{R}\\y&=1\end{align}',
    '{\color{red}x}\tag{1}', 'x\in\textcolor{red}{\mathbb{R}}\tag{1}', '\mathbb{A+B}\tag{1}', '\mathcal{L}(x)\tag{1}',
    'x\in\mathbb{R}', '\mathbb{\Gamma}\tag{1}', 'x\in\mathbb{R}\label{q}\tag{1}',
    'inline:x\in\mathbb{R}', 'inline:\mathcal{L}(x)', 'inline:a,\mathbb{R},b', 'inline:\mathbb{R}^n\to\mathbb{R}',
    '\mathcal{L}2\tag{1}', '\mathbb{R}\alpha\tag{1}', '\mathbb{R}x\tag{1}', 'inline:\mathcal{L}2', 'inline:\mathfrak{g}\beta', 'inline:2\mathbb{R}', 'inline:\alpha\mathbb{R}',
    'inline:\mathbb{1.5}', '\mathtt{3.14}\tag{1}', '\mathbb{1}.\tag{1}', 'inline:\mathbb{1}.x', 'inline:\mathbb{.5}'
)
if ($Input) { $inputs = @($Input | ForEach-Object { $_ -split ';;' }) }

function Show-Runs($math) {
    (@($math.Descendants($m + 'r')) | ForEach-Object {
        $p = @()
        $mp = $_.Element($m + 'rPr'); $wp = $_.Element($w + 'rPr')
        if ($mp) { $p += @($mp.Elements() | ForEach-Object { $_.Name.LocalName + $(if ($_.Attribute($m + 'val')) { '=' + $_.Attribute($m + 'val').Value }) }) }
        if ($wp) { $p += @($wp.Elements() | Where-Object { $_.Name.LocalName -notin 'rFonts', 'lang' } | ForEach-Object { 'w:' + $_.Name.LocalName }) }
        $f = $_.Element($w + 'fldChar'); $t = $_.Element($w + 'instrText')
        $text = if ($f) { "<fld:$($f.Attribute($w + 'fldCharType').Value)>" } elseif ($t) { "<instr:$($t.Value)>" } else { $_.Element($m + 't').Value }
        "[$($p -join ',')]$text"
    }) -join ' '
}

function Read-Equation($doc) {
    $equation = $doc.OMaths.Item(1)
    $math = @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    $equation.Range.Select()
    $covers = $CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $arguments = [object[]]@($equation, $conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty)), $null, $false)
    $null = $Forget.Invoke($null, @())
    $refusal = $ReadEquation.Invoke($null, $arguments)
    "    runs: $(Show-Runs $math)`n    read: $(if ($refusal) { "REFUSED [$refusal]" } else { "[$($arguments[2])]" })"
}

Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $Forget = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags)
    $n = 0
    foreach ($source in $inputs) {
        $n++
        Write-Output "== N$n $source"
        $doc = $script:HarnessWord.Documents.Add()
        $path = Join-Path $env:TEMP "number-runs-$n.docx"
        try {
            $inline = $source.StartsWith('inline:')
            if ($inline) { $doc.Content.Text = 'see  here'; $doc.Range(4, 4).Select(); $text = '$' + $source.Substring(7) + '$' }
            else { $doc.Range(0, 0).Select(); $text = if ($source.StartsWith('\begin')) { $source } else { '$$' + $source + '$$' } }
            $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $false, $conditionsConstructor.Invoke(@((-not $inline), [CorrectEqn.Core.Latex.LatexMacros]::Empty)))
            $result = $InsertFromEditor.Invoke($null, $arguments)
            [void][CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
            $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
            Write-Output "  insert: $result $(if ($messages) { "[$($messages -join ' | ')]" })"
            if ($doc.OMaths.Count -ne 1) { Write-Output "  equations: $($doc.OMaths.Count)"; continue }
            Write-Output "  after insertion:"; Read-Equation $doc
            $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0); $doc = $null
            $doc = $script:HarnessWord.Documents.Open([string]$path, $false, $false, $false)
            Write-Output "  after reopening:"; Read-Equation $doc
        }
        catch { Write-Output "  ERROR: $($_.Exception.InnerException.Message) $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally {
            if ($doc) { $doc.Close([ref]0) }
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        }
    }
}
finally { Stop-ConversionHarness }
'done'
