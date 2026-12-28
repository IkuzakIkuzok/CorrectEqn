# Exercise the harness's dialog handling in this PowerShell process without starting Word.
. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')
Add-Type -AssemblyName System.Windows.Forms

$range = [pscustomobject]@{}
$range | Add-Member ScriptMethod Select {}
$records = [Collections.Generic.List[string]]::new()
$script:HarnessAutomation = [pscustomobject]@{ Mode = 'none'; ExpectedAnswer = 'No'; DuringCall = @() }
$script:HarnessAutomation | Add-Member ScriptMethod Convert {
    foreach ($record in $this.DuringCall) { $script:records.Add($record) }
    $this.DuringCall = @()
    switch ($this.Mode) {
        'ok' { [void][System.Windows.Forms.MessageBox]::Show('inside', 'Caption') }
        'question' {
            $answer = [System.Windows.Forms.MessageBox]::Show('ask?', 'Caption', [System.Windows.Forms.MessageBoxButtons]::YesNo)
            if ($answer.ToString() -cne $this.ExpectedAnswer) { throw "Answered $answer" }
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

function Assert-Lines([string[]]$Actual, [string[]]$Expected) {
    $match = $Actual.Count -eq $Expected.Count
    for ($i = 0; $match -and $i -lt $Expected.Count; $i++) {
        $match = $Actual[$i] -ceq $Expected[$i]
    }
    if (!$match) { throw "Expected [$($Expected -join ', ')], got [$($Actual -join ', ')]" }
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
        Assert-Lines $actual $Expected
        Write-Output "PASS: $Name"
    }
    catch {
        Write-Output "FAIL: ${Name}: $_"
        $script:failed = $true
    }
}

function Test-WatcherCase([string]$Name, [scriptblock]$Check) {
    try {
        & $Check
        Write-Output "PASS: $Name"
    }
    catch {
        Write-Output "FAIL: ${Name}: $_"
        $script:failed = $true
    }
}

function Restart-Watcher {
    [CorrectEqnHarness.DialogWatcher]::Stop()
    Start-Sleep -Milliseconds 200
    [CorrectEqnHarness.DialogWatcher]::Start(0)
}

function Add-TestRecorder([Collections.Generic.List[string]]$Pending = $script:records) {
    [CorrectEqnHarness.DialogWatcher]::AddRecorder({
        $batch = $Pending.ToArray()
        $Pending.Clear()
        return $batch
    }.GetNewClosure())
}

function Assert-BadRecord([string]$Record) {
    Restart-Watcher
    Add-TestRecorder
    $script:records.Add($Record)
    try { [void][CorrectEqnHarness.DialogWatcher]::Take() }
    catch {
        $errorCause = $_.Exception.GetBaseException()
        if ($errorCause -is [FormatException] -and $errorCause.Message.Contains($Record)) { return }
        throw
    }
    throw "Accepted invalid record: $Record"
}

$failed = $false
$eventName = [CorrectEqnHarness.DialogWatcher]::AnswerEventName
[CorrectEqnHarness.DialogWatcher]::AnswerYesNext()
$signal = [Threading.EventWaitHandle]::OpenExisting($eventName)
try { $signaled = $signal.WaitOne(0) }
finally { $signal.Dispose() }
[CorrectEqnHarness.DialogWatcher]::Start(0)
try {
    Test-WatcherCase 'A1g' {
        Restart-Watcher
        if (!$signaled) { throw 'AnswerYesNext did not set the event before Start' }
        if ($eventName -cnotmatch '^Local\\CorrectEqnHarness-[0-9a-f]{32}$' -or
            $eventName -cne [CorrectEqnHarness.DialogWatcher]::AnswerEventName) {
            throw "Invalid or changed event name: $eventName"
        }
    }

    Test-HarnessCase 'none' 'none' @()
    Test-HarnessCase 'ok' 'ok' 'Caption: inside'
    Test-HarnessCase 'question' 'question' 'Caption: ask? [answered No]'
    Test-HarnessCase 'multi-line' 'multi-line' 'Caption: one / two'
    Test-HarnessCase 'stray' 'none' 'STRAY: Caption: between' -Stray
    Test-HarnessCase 'stray-and-own' 'ok' @('STRAY: Caption: between', 'Caption: inside') -Stray
    Test-HarnessCase 'throw' 'throw' 'THROWN: boom'
    Test-HarnessCase 'paste' 'paste' 'Caption: pasted x'

    Add-TestRecorder
    $now = [Diagnostics.Stopwatch]::GetTimestamp()
    $script:HarnessAutomation.DuringCall = @("$now`t`tCaption: recorded")
    Test-HarnessCase 'A1a' 'none' 'Caption: recorded'

    $now = [Diagnostics.Stopwatch]::GetTimestamp()
    $early = $now - 60 * [Diagnostics.Stopwatch]::Frequency
    $late = $now + 60 * [Diagnostics.Stopwatch]::Frequency
    $script:HarnessAutomation.DuringCall = @("$early`t`tCaption: early", "$late`t`tCaption: late")
    Test-HarnessCase 'A1b' 'ok' @('Caption: early', 'Caption: inside', 'Caption: late')

    $records.Add("$([Diagnostics.Stopwatch]::GetTimestamp())`tNo`tCaption: asked [answered No]")
    Test-HarnessCase 'A1c' 'none' 'STRAY: Caption: asked [answered No]'

    Test-WatcherCase 'A1d' {
        [void][CorrectEqnHarness.DialogWatcher]::TakeDefaults()
        $t = [Diagnostics.Stopwatch]::GetTimestamp()
        $records.Add("$t`tYes`tCaption: q1 [answered Yes]")
        $records.Add("$($t + 1)`tNo`tCaption: q2 [answered No]")
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::Take()) @('Caption: q1 [answered Yes]', 'Caption: q2 [answered No]')
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::TakeDefaults()) @('Yes', 'No')
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::TakeDefaults()) @()
    }

    Test-WatcherCase 'A1e' {
        [CorrectEqnHarness.DialogWatcher]::AnswerYesNext()
        $script:HarnessAutomation.ExpectedAnswer = 'Yes'
        $script:HarnessAutomation.Mode = 'question'
        Assert-Lines @(Invoke-Conversion $range) 'Caption: ask? [answered Yes]'
        $signal = [Threading.EventWaitHandle]::OpenExisting($eventName)
        try {
            if ($signal.WaitOne(0)) { throw 'Real question did not consume the event' }
        }
        finally { $signal.Dispose() }
    }
    Test-WatcherCase 'A1f' {
        [CorrectEqnHarness.DialogWatcher]::AnswerYesNext()
        [CorrectEqnHarness.DialogWatcher]::AnswerYesNext()
        $signal = [Threading.EventWaitHandle]::OpenExisting($eventName)
        try {
            if (!$signal.WaitOne(0) -or $signal.WaitOne(0)) { throw 'Expected one signal' }
        }
        finally { $signal.Dispose() }
    }

    Test-WatcherCase 'A1h' {
        [CorrectEqnHarness.DialogWatcher]::Stop()
        $records.Add("$([Diagnostics.Stopwatch]::GetTimestamp())`t`tCaption: removed")
        Start-Sleep -Milliseconds 200
        [CorrectEqnHarness.DialogWatcher]::Start(0)
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::Take()) @()
    }
    $records.Clear()
    Test-WatcherCase 'A1j' {
        Add-TestRecorder
        $records.Add("$([Diagnostics.Stopwatch]::GetTimestamp())`t`tCaption: kept")
        [CorrectEqnHarness.DialogWatcher]::AddRecorder({ throw 'boom' })
        $problem = ''
        try { [void][CorrectEqnHarness.DialogWatcher]::Take() }
        catch { $problem = $_.Exception.Message }
        finally { Restart-Watcher }
        if (!$problem.Contains('boom')) { throw "Expected boom, got [$problem]" }
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::Take()) 'Caption: kept'
    }
    Test-WatcherCase 'A1k' {
        $t = [Diagnostics.Stopwatch]::GetTimestamp()
        Add-TestRecorder
        $records.Add("$t`t`tCaption: z1")
        $records.Add("$t`t`tCaption: y2")
        $second = [Collections.Generic.List[string]]::new()
        $second.Add("$t`t`tCaption: a3")
        Add-TestRecorder $second
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::Take()) @('Caption: z1', 'Caption: y2', 'Caption: a3')
    }
    Test-WatcherCase 'A1l' {
        [CorrectEqnHarness.DialogWatcher]::AddRecorder({ return $null })
        Assert-Lines ([CorrectEqnHarness.DialogWatcher]::Take()) @()
        Assert-BadRecord "x`tCaption: bad"
        Assert-BadRecord "1`tMaybe`tCaption: bad"
        Assert-BadRecord "x`t`tCaption: bad"
    }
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
