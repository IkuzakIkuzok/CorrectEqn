<#
Probe for 20261224-paste-replace-equation: which Selection ranges the object model gives when a whole equation is
selected in different ways, compared with OMath.Range. Equations are made with the add-in's Paste LaTeX
(tools/harness/ConversionHarness.ps1). Needs an EnableTestAutomation build; close Word first.
#>
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')

function Out([string]$text) { Write-Output "  $text" }

function Describe([string]$how) {
    $s = $script:HarnessWord.Selection
    $e = $script:doc.OMaths.Item(1).Range
    $p = $s.Paragraphs.Item(1).Range
    Out ("{0,-34} sel {1}-{2} eq {3}-{4} para {5}-{6} | OMaths {7} font [{8}] text [{9}]" -f $how, $s.Start, $s.End,
        $e.Start, $e.End, $p.Start, $p.End, $s.Range.OMaths.Count, $s.Font.Name, (Format-StoryText $s.Text))
}

function Paste([Microsoft.Office.Interop.Word.Range]$range, [string]$text) {
    $messages = @(Invoke-Paste $range $text)
    if ($messages -or -not $script:HarnessPasteResult) { throw "Paste [$text]: $($messages -join ' | ')" }
}

function Setup([string]$name) {
    switch ($name) {
        'inline middle' { $doc.Content.Text = 'p  q'; Paste $doc.Range(2, 2) '$a+b$' }
        'inline start' { $doc.Content.Text = ' q'; Paste $doc.Range(0, 0) '$a+b$' }
        'inline end' { $doc.Content.Text = 'p '; Paste $doc.Range(2, 2) '$a+b$' }
        'inline alone' { $doc.Content.Text = "before`r`rafter"; $p = $doc.Paragraphs.Item(2).Range.Start; Paste $doc.Range($p, $p) '$a+b$' }
        'display' { $doc.Content.Text = "before`r`rafter"; $p = $doc.Paragraphs.Item(2).Range.Start; Paste $doc.Range($p, $p) '\[a+b\]' }
        'numbered' { $doc.Content.Text = "before`r`rafter"; $p = $doc.Paragraphs.Item(2).Range.Start; Paste $doc.Range($p, $p) '\begin{equation}a+b\label{eq:a}\end{equation}' }
    }
}

$extend = 1 # wdExtend
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in 'inline middle', 'inline start', 'inline end', 'inline alone', 'display', 'numbered') {
        Write-Output "== $name"
        foreach ($method in 'OMath.Range.Select', 'Range(start,end).Select', 'paragraph with mark', 'paragraph without mark',
            'Shift+End from paragraph start', 'Shift+Right from equation start', 'Shift+Left from equation end', 'eq plus one each side') {
            $script:doc = $script:HarnessWord.Documents.Add(); $doc = $script:doc
            try {
                Setup $name
                $e = $doc.OMaths.Item(1).Range
                $p = $e.Paragraphs.Item(1).Range
                switch ($method) {
                    'OMath.Range.Select' { $e.Select() }
                    'Range(start,end).Select' { $doc.Range($e.Start, $e.End).Select() }
                    'paragraph with mark' { $p.Select() }
                    'paragraph without mark' { $doc.Range($p.Start, $p.End - 1).Select() }
                    'Shift+End from paragraph start' { $doc.Range($p.Start, $p.Start).Select(); $null = $script:HarnessWord.Selection.EndKey(5, $extend) }
                    'Shift+Right from equation start' {
                        $doc.Range($e.Start, $e.Start).Select()
                        $steps = @()
                        for ($i = 0; $i -lt 20 -and $script:HarnessWord.Selection.End -lt $e.End + 1; $i++) {
                            $null = $script:HarnessWord.Selection.MoveRight(1, 1, $extend)
                            $steps += "$($script:HarnessWord.Selection.Start)-$($script:HarnessWord.Selection.End)/$($script:HarnessWord.Selection.Range.OMaths.Count)"
                        }
                        Out "steps: $($steps -join ' ')"
                        # Back to the step that ends at the equation's end, the last one before passing it.
                        $doc.Range($e.Start, $e.Start).Select()
                        while ($script:HarnessWord.Selection.End -lt $e.End) { $null = $script:HarnessWord.Selection.MoveRight(1, 1, $extend) }
                    }
                    'Shift+Left from equation end' {
                        $doc.Range($e.End, $e.End).Select()
                        while ($script:HarnessWord.Selection.Start -gt $e.Start) { $null = $script:HarnessWord.Selection.MoveLeft(1, 1, $extend) }
                    }
                    'eq plus one each side' { $doc.Range([Math]::Max($p.Start, $e.Start - 1), [Math]::Min($p.End, $e.End + 1)).Select() }
                }
                Describe $method
            }
            catch { Out "ERROR $method : $($_.Exception.Message)" }
            finally { Close-HarnessDocument $doc }
        }
    }
}
finally { Stop-ConversionHarness }
