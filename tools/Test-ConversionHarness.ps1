# Exercise the harness's dialog handling in this PowerShell process without starting Word.
. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')
Add-Type -AssemblyName System.Windows.Forms

$range = [pscustomobject]@{}
$range | Add-Member ScriptMethod Select {}
$script:HarnessAutomation = [pscustomobject]@{ Mode = 'none' }
$script:HarnessAutomation | Add-Member ScriptMethod Convert {
    switch ($this.Mode) {
        'ok' { [void][System.Windows.Forms.MessageBox]::Show('inside', 'Caption') }
        'question' {
            $answer = [System.Windows.Forms.MessageBox]::Show('ask?', 'Caption', [System.Windows.Forms.MessageBoxButtons]::YesNo)
            if ($answer -ne [System.Windows.Forms.DialogResult]::No) { throw "Answered $answer" }
        }
        'multi-line' { [void][System.Windows.Forms.MessageBox]::Show("one`r`ntwo", 'Caption') }
        'throw' { throw 'boom' }
    }
}
$script:HarnessAutomation | Add-Member ScriptMethod Paste {
    param($text)
    [void][System.Windows.Forms.MessageBox]::Show("pasted $text", 'Caption')
    return $true
}

function Test-HarnessCase {
    param([string]$Name, [string]$Mode, [string[]]$Expected, [switch]$Stray)
    $script:HarnessAutomation.Mode = $Mode
    try {
        if ($Stray) { [void][System.Windows.Forms.MessageBox]::Show('between', 'Caption') }
        if ($Mode -eq 'paste') {
            $actual = @(Invoke-Paste $range 'x')
            if ($script:HarnessPasteResult -isnot [bool] -or !$script:HarnessPasteResult) {
                throw "HarnessPasteResult = $script:HarnessPasteResult"
            }
        }
        else {
            $actual = @(Invoke-Conversion $range)
        }
        $match = $actual.Count -eq $Expected.Count
        for ($i = 0; $match -and $i -lt $Expected.Count; $i++) {
            $match = $actual[$i] -ceq $Expected[$i]
        }
        if (!$match) { throw "[$($actual -join ', ')]" }
        Write-Output "PASS: $Name"
    }
    catch {
        Write-Output "FAIL: ${Name}: $_"
        $script:failed = $true
    }
}

$failed = $false
[CorrectEqnHarness.DialogWatcher]::Start(0)
try {
    Test-HarnessCase 'none' 'none' @()
    Test-HarnessCase 'ok' 'ok' 'Caption: inside'
    Test-HarnessCase 'question' 'question' 'Caption: ask? [answered No]'
    Test-HarnessCase 'multi-line' 'multi-line' 'Caption: one / two'
    Test-HarnessCase 'stray' 'none' 'STRAY: Caption: between' -Stray
    Test-HarnessCase 'stray-and-own' 'ok' @('STRAY: Caption: between', 'Caption: inside') -Stray
    Test-HarnessCase 'throw' 'throw' 'THROWN: boom'
    Test-HarnessCase 'paste' 'paste' 'Caption: pasted x'
}
finally { [CorrectEqnHarness.DialogWatcher]::Stop() }

Start-Sleep -Milliseconds 200
$script:HarnessAutomation.Mode = 'none'
try {
    $actual = @(Invoke-Conversion $range)
    Write-Output "FAIL: stopped: returned [$($actual -join ', ')]"
    $failed = $true
}
catch {
    if ($_.Exception.Message -ceq 'The dialog watcher did not complete a sweep.') {
        Write-Output 'PASS: stopped'
    }
    else {
        Write-Output "FAIL: stopped: $_"
        $failed = $true
    }
}
if ($failed) { exit 1 }
exit 0
