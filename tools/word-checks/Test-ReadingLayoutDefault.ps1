<#
.SYNOPSIS
Reports whether Word opens a saved document in Read Mode, in a fresh hidden Word without the add-in.
Word keeps the last view a document was closed in for later sessions; a check that leaves Read Mode on makes the
human's Word and later checks open documents in Read Mode. Exits 1 when it does. Close Word first.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-ReadingLayoutDefault.ps1
#>
$folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-ReadingLayout-' + [guid]::NewGuid().ToString('N'))
$path = Join-Path $folder 'probe.docx'
$null = New-Item -ItemType Directory -Path $folder

function Invoke-WordSession([scriptblock]$body) {
    $word = New-Object -ComObject Word.Application
    try {
        $word.Visible = $false
        & $body $word
    }
    finally {
        $word.Quit([ref]0)
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
    }
}

try {
    # Creating and saving the document does not change any view.
    Invoke-WordSession {
        param($word)
        $doc = $word.Documents.Add()
        $doc.Content.Text = 'probe'
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
    }
    $script:reading = $null
    Invoke-WordSession {
        param($word)
        $doc = $word.Documents.Open([string]$path)
        $script:reading = $doc.ActiveWindow.View.ReadingLayout
        $doc.Close([ref]0)
    }
}
finally {
    if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    [IO.Directory]::Delete($folder)
}
Write-Output "Opened in Read Mode: $script:reading"
if ($script:reading) { exit 1 }
