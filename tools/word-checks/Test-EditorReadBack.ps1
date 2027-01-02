<#
.SYNOPSIS
Checks that the LaTeX editor reads and replaces equations unchanged in hidden Word (R1-R145).

.DESCRIPTION
Creates every equation through InsertFromEditor with empty macros. Compares the equation and document
before and after replacing the text returned by ReadEquation. Close Word first. Message boxes are answered
automatically. Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorReadBack.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorReadBack.ps1 -Case R1,R10
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) { $script:failures += "$($what): [$actual], expected [$expected]" }
}

function New-Conditions([bool]$covers) {
    return $script:conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
}

function Invoke-EditorInsertion([string]$text, [bool]$replacing, $conditions) {
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take())
    if ($stray) { $script:failures += "messages before insertion: $($stray -join ' | ')" }
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, $conditions)
    $result = $script:InsertFromEditor.Invoke($null, $arguments)
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return @{ Result = $result; Messages = @([CorrectEqnHarness.DialogWatcher]::Take()) }
}

function Get-EquationState($doc) {
    if ($doc.OMaths.Count -ne 1) { throw "Expected one equation, found $($doc.OMaths.Count)" }
    $equation = $doc.OMaths.Item(1)
    $math = @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    if ($null -eq $math) { throw 'Missing m:oMath' }
    $paragraph = [Xml.Linq.XElement]::Parse($doc.Paragraphs.Item(1).Range.WordOpenXML)
    return @{
        Type = [int]$equation.Type
        MathPara = @($paragraph.Descendants($m + 'oMathPara')).Count -gt 0
        Text = $doc.Content.Text
        Math = $math
    }
}

function Test-ReadBack($doc, [string]$source, [string]$expected = $source, [switch]$Display) {
    if ($Display) {
        $doc.Content.Text = "`rend"
        $doc.Range(0, 0).Select()
        $delimiter = if ($source.StartsWith('\begin', [StringComparison]::Ordinal)) { '' } else { '$$' }
    }
    else {
        $doc.Content.Text = "see  here`rend"
        $doc.Range(4, 4).Select()
        $delimiter = '$'
    }
    $insertion = Invoke-EditorInsertion ($delimiter + $source + $delimiter) $false (New-Conditions $Display.IsPresent)
    if ($insertion.Result -ne $true -or $insertion.Messages) {
        throw "Setup: inserting [$source] returned $($insertion.Result), messages [$($insertion.Messages -join ' | ')]"
    }

    $before = Get-EquationState $doc
    $equation = $doc.OMaths.Item(1)
    $equation.Range.Select()
    $covers = $script:CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $conditions = New-Conditions $covers
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    $refusal = $script:ReadEquation.Invoke($null, $arguments)
    Test-Equal $refusal $null 'ReadEquation refusal'
    Test-Equal $arguments[2] $expected 'initial text'
    if ($null -ne $refusal -or $null -eq $arguments[2]) { return }

    $equation.Range.Select()
    $replacement = Invoke-EditorInsertion $arguments[2] $true $conditions
    Test-Equal $replacement.Result $true 'InsertFromEditor result'
    if ($replacement.Messages) { $script:failures += "replacement messages: $($replacement.Messages -join ' | ')" }
    $after = Get-EquationState $doc
    Test-Equal $after.Type $before.Type 'OMath.Type'
    Test-Equal $after.MathPara $before.MathPara 'm:oMathPara'
    Test-Equal $after.Text $before.Text 'document text'
    Test-Equal ([Xml.Linq.XNode]::DeepEquals($before.Math, $after.Math)) $true 'unchanged m:oMath'
}

function Test-FormattedReadBack($doc, [string]$source, [string]$action, $expected, $refusal) {
    $doc.Content.Text = "see  here`rend"
    $doc.Range(4, 4).Select()
    $insertion = Invoke-EditorInsertion ('$' + $source + '$') $false (New-Conditions $false)
    if ($insertion.Result -ne $true -or $insertion.Messages) {
        throw "Setup: inserting [$source] returned $($insertion.Result), messages [$($insertion.Messages -join ' | ')]"
    }
    $math = $doc.OMaths.Item(1).Range
    $start = $math.Text.IndexOf('ab')
    $characters = $doc.Range($math.Start + $start, $math.Start + $start + 2)
    switch ($action) {
        '+bold' { $characters.Font.Bold = -1 }
        '+italic' { $characters.Font.Italic = -1 }
        '+bolditalic' { $characters.Font.Bold = -1; $characters.Font.Italic = -1 }
    }
    $equation = $doc.OMaths.Item(1)
    $equation.Range.Select()
    $arguments = [object[]]@($equation, (New-Conditions $false), $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    $actual = $script:ReadEquation.Invoke($null, $arguments)
    Test-Equal $actual $refusal 'ReadEquation refusal'
    Test-Equal $arguments[2] $expected 'initial text'
}

$cases = [ordered]@{
    R1 = { Test-ReadBack $doc 'a-b' }
    R2 = { Test-ReadBack $doc 'x^{-1}' }
    R3 = { Test-ReadBack $doc 'a*b' }
    R4 = { Test-ReadBack $doc "f'" }
    R5 = { Test-ReadBack $doc "f'''" }
    R6 = { Test-ReadBack $doc '\mathrm{a-b}' }
    R7 = { Test-ReadBack $doc '\text{e-mail}' }
    R8 = { Test-ReadBack $doc '\operatorname{a-b}x' }
    R9 = { Test-ReadBack $doc 'a\xrightarrow{f}b' }
    R10 = { Test-ReadBack $doc '\underline{\underline{x}_2}_2' '\underline{\underline{x}_{2}}_{2}' -Display }
    R11 = { Test-ReadBack $doc '\sum_{i}(-1)^i a_i' '\sum_{i}(-1)^{i}a_{i}' -Display }
    R12 = { Test-ReadBack $doc "x^{-1}+a*b+f'" -Display }
    R13 = { Test-ReadBack $doc '\sin^{-1}x' }
    R14 = { Test-ReadBack $doc '\lim_{x\to-1}f(x)' -Display }
    R15 = { Test-ReadBack $doc '\max_{x^{*}}f' }
    R16 = { Test-ReadBack $doc "\inf_{x'}f" }
    R17 = { Test-ReadBack $doc '\operatorname{a-b}^{-1}x' }
    R18 = { Test-ReadBack $doc '\underbrace{a+b}' }
    R19 = { Test-ReadBack $doc '\underbrace{a+b}_{n}' -Display }
    R20 = { Test-ReadBack $doc '\left(a\middle|b\right)' }
    R21 = { Test-ReadBack $doc '\left\{x\,\middle|\,y\right\}' }
    R22 = { Test-ReadBack $doc 'x\in\mathbb{R}\tag{1}' -Display }
    R23 = { Test-ReadBack $doc '\mathcal{L}\tag*{(A)}' -Display }
    R24 = { Test-ReadBack $doc '\mathfrak{g}\tag{B}' -Display }
    R25 = { Test-ReadBack $doc 'x\in\mathbb{R},\tag{1}' -Display }
    R26 = { Test-ReadBack $doc 'x\in\mathtt{R}\tag{1}' -Display }
    R27 = { Test-ReadBack $doc 'x\in\mathbb{1}\tag{1}' -Display }
    R28 = { Test-ReadBack $doc 'x\in\mathbb{R}\tag{$\mathbb{A}$}' -Display }
    R29 = { Test-ReadBack $doc 'x\in\mathbb{R}\tag*{}' -Display }
    R30 = { Test-ReadBack $doc '\begin{equation}x\in\mathbb{R}\label{e:1}\end{equation}' "\begin{equation}`n  x\in\mathbb{R}\label{e:1}`n\end{equation}" -Display }
    R31 = { Test-ReadBack $doc '\begin{align}x&\in\mathbb{R}\\y&=1\end{align}' "\begin{align}`n  x &\in \mathbb{R}\\`n  y &= 1`n\end{align}" -Display }
    R32 = { Test-ReadBack $doc '\mathbb{A+B}\tag{1}' '\mathbb{A}+\mathbb{B}\tag{1}' -Display }
    R33 = { Test-ReadBack $doc '\mathcal{L}(x)\tag{1}' -Display }
    R34 = { Test-ReadBack $doc 'x\in\mathbb{R}' }
    R35 = { Test-ReadBack $doc '\mathcal{L}(x)' }
    R36 = { Test-ReadBack $doc 'a,\mathbb{R},b' }
    R37 = { Test-ReadBack $doc '\mathbb{R}^{n}\to\mathbb{R}' }
    R38 = { Test-ReadBack $doc '\mathbb{\in}x' '\in x' }
    R39 = { Test-ReadBack $doc '\mathcal{L}2\tag{1}' -Display }
    R40 = { Test-ReadBack $doc '\mathbb{R}\alpha\tag{1}' -Display }
    R41 = { Test-ReadBack $doc '\mathbb{R}x\tag{1}' -Display }
    R42 = { Test-ReadBack $doc '\mathcal{L}2' }
    R43 = { Test-ReadBack $doc '\mathfrak{g}\beta' }
    R44 = { Test-ReadBack $doc '2\mathbb{R}' }
    R45 = { Test-ReadBack $doc '\alpha\mathbb{R}' }
    R46 = { Test-ReadBack $doc 'x\in\mathbb{R}' -Display }
    R47 = { Test-ReadBack $doc '\mathbb{1.5}' }
    R48 = { Test-ReadBack $doc '\mathtt{3.14}\tag{1}' -Display }
    R49 = { Test-ReadBack $doc '\mathbb{1}.\tag{1}' -Display }
    R50 = { Test-ReadBack $doc '\mathbb{1}.x' }
    R51 = { Test-ReadBack $doc '\mathbb{.5}' '.\mathbb{5}' }
    R52 = { Test-ReadBack $doc 'X_n \underset{n\to\infty}{\xrightarrow{d}} X' 'X_{n}\underset{n\to\infty}{\xrightarrow{d}}X' }
    R53 = { Test-ReadBack $doc '\boldsymbol{x := -1}' '\boldsymbol{x\;}\boldsymbol{:=-}\boldsymbol{1}' }
    R54 = { Test-ReadBack $doc '\mathbf{x \xrightarrow{T} -x}' '\mathbf{x\;}\mathbf{\xrightarrow{\mathbf{T}}-}\mathbf{x}' }
    R55 = { Test-ReadBack $doc 'A \xrightarrow{f}^{x} = B' 'A\xrightarrow{f}^{x}=B' }
    R56 = { Test-ReadBack $doc 'A \xrightarrow{f}_{*} \cong B' 'A\xrightarrow{f}_{*}\cong B' }
    R57 = { Test-ReadBack $doc 'A \xrightarrow[b]{a}^{x} = B' 'A\xrightarrow[b]{a}^{x}=B' -Display }
    R58 = { Test-ReadBack $doc '\mathbf{\det \mathcal{A}}' '\mathbf{\det\mathcal{A}}' }
    R59 = { Test-ReadBack $doc '\mathcal{\sin}' }
    R60 = { Test-ReadBack $doc '\mathbb{\limsup x}' '\mathbb{\limsup\mathbb{x}}' }
    R61 = { Test-ReadBack $doc '\boldsymbol{\mathit{\sin x}}' '\boldsymbol{\mathit{\sin\boldsymbol{x}}}' }
    R62 = { Test-ReadBack $doc '\boldsymbol{\sin x}' '\boldsymbol{\sin\boldsymbol{x}}' }
    R63 = { Test-ReadBack $doc '\textbf{ab}' }
    R64 = { Test-ReadBack $doc '\textit{ab}' }
    R65 = { Test-ReadBack $doc '\text{a}\textbf{b}' }
    R66 = { Test-ReadBack $doc '\color{red}\textbf{ab}' '\color[HTML]{FF0000}\textbf{ab}' }
    R67 = { Test-FormattedReadBack $doc 'x\text{ab}y' '+bold' 'x\textbf{ab}y' $null }
    R68 = { Test-FormattedReadBack $doc 'x\text{ab}y' '+italic' 'x\textit{ab}y' $null }
    R69 = { Test-FormattedReadBack $doc 'x\text{ab}y' '+bolditalic' $null 'This equation cannot be written as LaTeX (w:i).' }
    R70 = { Test-ReadBack $doc '\mathit{\sin \mathrm{\liminf}}' '\mathit{\sin\mathrm{\liminf}}' }
    R71 = { Test-ReadBack $doc '\mathit{\sin \mathbb{=^{x}}}' '\mathit{\sin{=^{\mathbb{x}}}}' }
    R72 = { Test-ReadBack $doc '\mathnormal{\operatorname{foo}\mathfrak{\,:}}' '\mathit{\operatorname{foo}{\,:}}' }
    R73 = { Test-ReadBack $doc '\mathbf{\sin \mathbb{+} x}' '\mathbf{\sin\mathit{+}\mathbf{x}}' }
    R74 = { Test-ReadBack $doc '\mathit{\sin x}' }
    R75 = { Test-ReadBack $doc '\mathbf{\sin\mathit{x}}' }
    R76 = { Test-ReadBack $doc '\mathcal{\sin \mathit{x}}' '\mathcal{\sin\mathit{x}}' }
    R77 = { Test-ReadBack $doc '\mathbf{A\xrightarrow{f}^{x}=B}' '\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathbf{x}}=}\mathbf{\;B}' }
    R78 = { Test-ReadBack $doc '{\color{blue}:}\xleftarrow{x}' '{\color[HTML]{0000FF}:}\xleftarrow{x}' }
    R79 = { Test-ReadBack $doc '{\color{blue}\le \xleftarrow{x}}:\cong' '{\color[HTML]{0000FF}\leq\xleftarrow{\color[HTML]{0000FF}x}}:\cong' }
    R80 = { Test-ReadBack $doc '\textcolor{blue}{\xrightarrow{x}}\mathfrak{:}' '{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}\mathbb{:}' }
    R81 = { Test-ReadBack $doc '\mathbf{\begin{aligned}x&=y\end{aligned}}' '\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}' }
    R82 = { Test-ReadBack $doc '\textcolor{red}{\begin{aligned}x&=y\end{aligned}}' '\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}x & \color[HTML]{FF0000}=y\end{aligned}' }
    R83 = { Test-ReadBack $doc '\mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}}' '\mathbf{\begin{aligned}\mathbf{a} & \mathbf{=b}\tag{1}\end{aligned}}' -Display }
    R84 = { Test-ReadBack $doc '\color{red}\begin{aligned}a&=b\tag{1}\end{aligned}' "\color[HTML]{FF0000}\begin{align*}`n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\tag{1}`n\end{align*}" -Display }
    R85 = { Test-ReadBack $doc '\begin{smallmatrix}a\begin{smallmatrix}b\end{smallmatrix}\end{smallmatrix}' }
    R86 = { Test-ReadBack $doc '\scriptstyle a\begin{smallmatrix}b\end{smallmatrix}' }
    R87 = { Test-ReadBack $doc 'a+\ldots+b' }
    R88 = { Test-ReadBack $doc 'a_1+\dots+a_n' 'a_{1}+\cdots+a_{n}' }
    R89 = { Test-ReadBack $doc 'x_1,\dots,x_n' 'x_{1},\dots,x_{n}' }
    R90 = { Test-ReadBack $doc '{a\dots}+b' 'a\ldots+b' }
    R91 = { Test-ReadBack $doc 'a\ldots\boldsymbol{+}b' }
    R92 = { Test-ReadBack $doc '\operatorname{a\ldots+b}x' }
    R93 = { Test-ReadBack $doc '\mathrm{a\ldots=b}' }
    R94 = { Test-ReadBack $doc '\ldots\sum_i b' '\ldots\sum_{i}b' }
    R95 = { Test-ReadBack $doc 'a\ldots-b' }
    R96 = { Test-ReadBack $doc 'a\And b' }
    R97 = { Test-ReadBack $doc 'a=\And b' }
    R98 = { Test-ReadBack $doc 'a+\And b' }
    R99 = { Test-ReadBack $doc 'x^{a\And b}' }
    R100 = { Test-ReadBack $doc '\begin{aligned}a\And b&=c\\d&=e\end{aligned}' "\begin{align*}`n  a\And b &= c\\`n  d &= e`n\end{align*}" -Display }
    R101 = { Test-ReadBack $doc 'a\And b\tag{1}' -Display }
    R102 = { Test-ReadBack $doc '\color{red}a\And b' '\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b' }
    R103 = { Test-ReadBack $doc 'a\ldots\And b' }
    R104 = { Test-ReadBack $doc 'a\dots\DOTSB b' 'a\cdots b' }
    R105 = { Test-ReadBack $doc '\textcolor{red}{a:b}' '\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b' }
    R106 = { Test-ReadBack $doc 'a\textcolor{red}{:}b' 'a{\color[HTML]{FF0000}:}b' }
    R107 = { Test-ReadBack $doc '\textcolor{red}{a\And b}' '\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b' }
    R108 = { Test-ReadBack $doc '\textcolor{red}{\scriptstyle a}' '\scriptstyle\color[HTML]{FF0000}a' }
    R109 = { Test-ReadBack $doc '\textcolor{red}{x:=y}' '\color[HTML]{FF0000}x\color[HTML]{FF0000}:=\color[HTML]{FF0000}y' }
    R110 = { Test-ReadBack $doc '\textcolor{red}{\frac{a}{b}}' '\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}' }
    R111 = { Test-ReadBack $doc 'a\textcolor{red}{\frac{a}{b}}c' 'a{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}c' }
    R112 = { Test-ReadBack $doc '\textcolor{red}{\frac{\textcolor{blue}{a}}{\textcolor{blue}{b}}}' '\color[HTML]{FF0000}\frac{\color[HTML]{0000FF}a}{\color[HTML]{0000FF}b}' }
    R113 = { Test-ReadBack $doc '\textcolor{red}{\sqrt{x}}' '\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}' }
    R114 = { Test-ReadBack $doc '\textcolor{red}{\sqrt[3]{x}}' '\color[HTML]{FF0000}\sqrt[\color[HTML]{FF0000}3]{\color[HTML]{FF0000}x}' }
    R115 = { Test-ReadBack $doc '\textcolor{red}{\left(x\right)}' '\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\right)' }
    R116 = { Test-ReadBack $doc '\textcolor{red}{\left(x\middle|y\right)}' '\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\middle|\color[HTML]{FF0000}y\right)' }
    R117 = { Test-ReadBack $doc '\textcolor{red}{\sum_{i}x_i}' '\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}\color[HTML]{FF0000}x_{\color[HTML]{FF0000}i}' }
    R118 = { Test-ReadBack $doc '\textcolor{red}{\hat{x}}' '\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}' }
    R119 = { Test-ReadBack $doc '\textcolor{red}{\overline{x}}' '\color[HTML]{FF0000}\overline{\color[HTML]{FF0000}x}' }
    R120 = { Test-ReadBack $doc '\textcolor{red}{\overbrace{x}}' '\color[HTML]{FF0000}\overbrace{\color[HTML]{FF0000}x}' }
    R121 = { Test-ReadBack $doc '\textcolor{red}{\boxed{x}}' '\color[HTML]{FF0000}\boxed{\color[HTML]{FF0000}x}' }
    R122 = { Test-ReadBack $doc '\textcolor{red}{\begin{pmatrix}a&b\end{pmatrix}}' '\color[HTML]{FF0000}\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}' }
    R123 = { Test-ReadBack $doc '\textcolor{red}{\frac{\sqrt{a}}{b}}' '\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{\color[HTML]{FF0000}b}' }
    R124 = { Test-ReadBack $doc '\color{red}\frac{a}{b}' '\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}' }
    R125 = { Test-ReadBack $doc '\genfrac{}{}{0pt}{}{a}{b}' }
    R126 = { Test-ReadBack $doc 'a\atop b' '\genfrac{}{}{0pt}{}{a}{b}' }
    R127 = { Test-ReadBack $doc 'n\brack k' '\genfrac{[}{]}{0pt}{}{n}{k}' }
    R128 = { Test-ReadBack $doc '\genfrac{.}{.}{0pt}{}{a}{b}' }
    R129 = { Test-ReadBack $doc '\genfrac{}{}{0pt}{1}{a}{b}' -Display }
    R130 = { Test-ReadBack $doc '\textcolor{red}{a\atop b}' '\color[HTML]{FF0000}\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}' }
    R131 = { Test-ReadBack $doc '\left[\genfrac{}{}{0pt}{}{a}{b}c\right]' }
    R132 = { Test-ReadBack $doc '\root 3\of x' '\sqrt[3]{x}' }
    R133 = { Test-ReadBack $doc 'a\over b' '\frac{a}{b}' }
    R134 = { Test-ReadBack $doc '\sum_{\substack{i<n\\j>0}}a' }
    R135 = { Test-ReadBack $doc '\sum_{\begin{subarray}{c}i<n\\j>0\end{subarray}}a' '\sum_{\substack{i<n\\j>0}}a' }
    R136 = { Test-ReadBack $doc '\sum_{\begin{subarray}{l}i<n\\j>0\end{subarray}}a' "\sum_{\begin{subarray}{l}`n  i<n\\`n  j>0`n\end{subarray}}a" -Display }
    R137 = { Test-ReadBack $doc 'x\begin{subarray}{l}ab\\c\end{subarray}' "x\begin{subarray}{l}`n  ab\\`n  c`n\end{subarray}" }
    R138 = { Test-ReadBack $doc 'x_{\begin{matrix}a\\b\end{matrix}}' 'x_{\substack{a\\b}}' }
    R139 = { Test-ReadBack $doc 'a\mspace{3mu}b\mspace{18mu}c' 'a\,b\quad c' }
    R140 = { Test-ReadBack $doc '\begin{alignat*}{2}a&=b&cc&=d\\aaa&=bbb&c&=ddd\end{alignat*}' "\begin{alignat*}{2}`n  a &= b & cc &= d\\`n  aaa &= bbb & c &= ddd`n\end{alignat*}" -Display }
    R141 = { Test-ReadBack $doc 'x+\begin{alignedat}{2}a&=b&c&=d\end{alignedat}' 'x+\begin{alignedat}{2}a &= b & c &= d\end{alignedat}' }
    R142 = { Test-ReadBack $doc 'x+\begin{alignedat}[t]{2}a&=b&c&=d\\e&=f\end{alignedat}' "x+\begin{alignedat}[t]{2}`n  a &= b & c &= d\\`n  e &= f`n\end{alignedat}" }
    R143 = { Test-ReadBack $doc '\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\tag{1}' '\begin{alignedat}{2}a &= b & c &= d\end{alignedat}\tag{1}' -Display }
    R144 = { Test-ReadBack $doc '\begin{alignat*}{2}a&=b\quad&c&=d\\e&=f&g&=h\end{alignat*}' "\begin{alignat*}{2}`n  a &= b\quad & c &= d\\`n  e &= f & g &= h`n\end{alignat*}" -Display }
    R145 = { Test-ReadBack $doc '\begin{xalignat}{2}a&=b&c&=d\end{xalignat}' "\begin{align}`n  a &= b & c &= d`n\end{align}" -Display }
}

# powershell -File passes "-Case R1,R2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $doc = $script:HarnessWord.Documents.Add()
        try { & $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
