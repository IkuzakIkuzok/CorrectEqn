# Check the desktop runner with Word closed. Run from the user's desktop.
$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot 'Invoke-OnOwnDesktop.ps1'
$folder = Join-Path $env:TEMP ('CorrectEqn Desktop ' + [guid]::NewGuid().ToString('N'))
$markers = Join-Path $env:TEMP 'CorrectEqnChecks'
$exit3 = Join-Path $folder 'exit3.ps1'
$ran = Join-Path $folder 'exit3-ran'
$sleep = Join-Path $folder 'sleep.ps1'
$wordSleep = Join-Path $folder 'word-sleep.ps1'
$wordFileSleep = Join-Path $folder 'word-file-sleep.ps1'
$wordQuit = Join-Path $folder 'word-quit.ps1'
$document = Join-Path $folder 'check.docx'
# Word's owner file, left behind when O4 ends the fixture's Word.
$owner = Join-Path $folder '~$check.docx'
$none = '[desktop] No Word is left on a check desktop.'
$failed = 0

function New-Fixtures {
    Set-Content -LiteralPath $exit3 -Encoding Ascii -Value @'
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'exit3-ran'), '')
'line one'
[string][char]0x00B6 + [char]0x3042
exit 3
'@
    Set-Content -LiteralPath $sleep -Encoding Ascii -Value @'
(@('args') + $args) -join ' '
Start-Sleep -Seconds 600
'@
    Set-Content -LiteralPath $wordQuit -Encoding Ascii -Value @'
$ErrorActionPreference = 'Stop'
$word = New-Object -ComObject Word.Application
$doc = $word.Documents.Add()
$doc.Close([ref]0)
$word.Quit([ref]0)
exit 0
'@

    $create = @'
$ErrorActionPreference = 'Stop'
Add-Type -Name WordWindow -Namespace Fixture -MemberDefinition '[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out int pid);'
$word = New-Object -ComObject Word.Application
$doc = $word.Documents.Add()
$doc.Content.Text = 'x'
'@
    $reopen = @'
$path = Join-Path $PSScriptRoot 'check.docx'
$doc.SaveAs2([string]$path, 16)
$doc.Close([ref]0)
$doc = $word.Documents.Open([string]$path)
'@
    $identify = @'
$wordId = 0
if (![Fixture.WordWindow]::GetWindowThreadProcessId([IntPtr]$word.ActiveWindow.Hwnd, [ref]$wordId)) {
    throw 'Cannot identify the Word window.'
}
"word $wordId"
'@
    $pause = 'Start-Sleep -Seconds 600'
    Set-Content -LiteralPath $wordSleep -Encoding Ascii -Value @($create, $identify, $pause)
    Set-Content -LiteralPath $wordFileSleep -Encoding Ascii -Value @($create, $reopen, $identify, '"file $($doc.FullName)"', $pause)
}

function Assert-True([bool]$Condition, [string]$Reason) {
    if (!$Condition) { throw $Reason }
}

function Wait-NoWord {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ([Diagnostics.Process]::GetProcessesByName('WINWORD').Count) {
        if ($clock.Elapsed.TotalSeconds -ge 60) { throw 'Word is still running after 60 s.' }
        Start-Sleep -Milliseconds 500
    }
}

function Test-Case([string]$Id, [scriptblock]$Body) {
    try {
        Wait-NoWord
        & $Body
        Write-Output "PASS: $Id"
    }
    catch {
        $script:failed++
        Write-Output "FAIL: ${Id}: $($_.Exception.Message)"
    }
}

# These arguments are paths and simple fixture switches. Capture both streams
# separately so a parameter binding error can be checked even on a localized OS.
function Start-ScriptProcess([string[]]$Parameters) {
    $command = '-NoProfile -ExecutionPolicy Bypass -File "' + ($Parameters -join '" "') + '"'
    $info = [Diagnostics.ProcessStartInfo]::new('powershell.exe', $command)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($info)
    [pscustomobject]@{
        Process = $process
        Start = $process.StartTime.ToUniversalTime()
        Errors = $process.StandardError.ReadToEndAsync()
    }
}

function Receive-Result($Child, [int]$WaitSeconds = 150) {
    $process = $Child.Process
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        if (!$process.WaitForExit(1000 * $WaitSeconds)) { throw 'Runner did not exit in time.' }
        $reader = [IO.StringReader]::new($output.GetAwaiter().GetResult())
        [pscustomobject]@{
            Code = $process.ExitCode
            Lines = [string[]]@(while ($null -ne ($line = $reader.ReadLine())) { $line })
            Errors = $Child.Errors.GetAwaiter().GetResult()
        }
    }
    finally {
        if (!$process.HasExited) { $process.Kill() }
        $process.Dispose()
    }
}

function Invoke-Runner([string[]]$Parameters) {
    Receive-Result (Start-ScriptProcess (@($runner) + $Parameters))
}

function Assert-Result($Result, [int]$Code, [string[]]$Lines) {
    Assert-True ($Result.Code -eq $Code) "Expected exit $Code, got $($Result.Code)."
    Assert-True (!$Result.Errors) 'Unexpected standard error.'
    Assert-True ($Result.Lines.Count -eq $Lines.Count) "Expected $($Lines.Count) lines, got $($Result.Lines.Count)."
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        Assert-True ($Result.Lines[$i] -ceq $Lines[$i]) "Output differs at line $($i + 1)."
    }
}

function Assert-Exit3($Result, [string[]]$Prefix = @()) {
    Assert-Result $Result 3 ($Prefix + $script:direct.Lines)
}

function Get-FixtureProcess([string]$Path) {
    Get-CimInstance -ClassName Win32_Process -Filter "Name = 'powershell.exe'" |
        Where-Object { $_.CommandLine -and $_.CommandLine.Contains($Path) }
}

function Get-WordFixture($Child) {
    $children = @(Get-FixtureProcess $wordSleep | Where-Object { $_.ParentProcessId -eq $Child.Process.Id })
    Assert-True ($children.Count -eq 1) 'Could not identify the fixture PowerShell process.'
    $candidate = Get-Process -Id $children[0].ProcessId
    $null = $candidate.Handle
    # Confirm the command line and parent while holding the process handle.
    $confirmed = @(Get-FixtureProcess $wordSleep | Where-Object {
        $_.ProcessId -eq $candidate.Id -and $_.ParentProcessId -eq $Child.Process.Id
    })
    Assert-True ($confirmed.Count -eq 1 -and !$candidate.HasExited -and
        $candidate.StartTime.ToUniversalTime() -ge $Child.Start) 'Unexpected fixture process.'
    return $candidate
}

function Invoke-WithWord([scriptblock]$Body) {
    $before = @([Diagnostics.Process]::GetProcessesByName('WINWORD') | ForEach-Object { $_.Id })
    $word = New-Object -ComObject Word.Application
    try {
        $new = @([Diagnostics.Process]::GetProcessesByName('WINWORD') | Where-Object { $_.Id -notin $before })
        Assert-True ($new.Count -eq 1) 'Could not identify the new Word on the user desktop.'
        $own = $new[0]
        $null = $own.Handle
        & $Body $word $own
        Assert-True (!$own.HasExited) 'The Word on the user desktop was ended.'
    }
    finally {
        try { $word.Quit([ref]0) }
        finally { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
    }
}

function Assert-WordTimeout($Result, [string]$Path, [switch]$Saved) {
    Assert-True ($Result.Lines[0] -cmatch '^word ([0-9]+)$') 'Missing fixture Word pid.'
    $wordId = [int]$Matches[1]
    $expected = @("word $wordId")
    if ($Saved) {
        Assert-True ($Result.Lines[1] -cmatch '^file (.+)$') 'Missing reopened document name.'
        $file = $Matches[1]
        Assert-True ([IO.File]::Exists($file)) 'Reopened file does not exist.'
        $expected += "file $file"
    }
    $expected += "[desktop] $Path did not finish within 30 s; ended it."
    $expected += "[desktop] Ended Word ($wordId) left on the check's desktop."
    $running = [Diagnostics.Process]::GetProcessesByName('WINWORD') | Where-Object { $_.Id -eq $wordId }
    Assert-True (!$running) 'Fixture Word still runs.'
    if ($Saved) {
        $expected += "[desktop] Word will offer to recover $file in its next session."
    }
    Assert-Result $Result 1 $expected
}

# Check the registry independently of the runner's choice of path and time filter.
function Assert-NoRecovery([string]$Path) {
    $office = 'HKCU:\Software\Microsoft\Office'
    foreach ($version in Get-ChildItem -LiteralPath $office) {
        $root = Join-Path $version.PSPath 'Word\Resiliency\DocumentRecovery'
        if (!(Test-Path -LiteralPath $root)) { continue }
        foreach ($key in Get-ChildItem -LiteralPath $root) {
            foreach ($name in $key.GetValueNames()) {
                $bytes = $key.GetValue($name)
                if ($bytes -is [byte[]]) {
                    $text = [Text.Encoding]::Unicode.GetString($bytes)
                    Assert-True ($text.IndexOf($Path, [StringComparison]::OrdinalIgnoreCase) -lt 0) 'Recovery entry remains.'
                }
            }
        }
    }
}

function Stop-TestProcess([Diagnostics.Process]$Process) {
    if (!$Process.HasExited) {
        Stop-Process -Id $Process.Id -Force
        Assert-True ($Process.WaitForExit(10000)) 'A test process did not exit.'
    }
}

function Test-LeftWord([switch]$WhileRunning) {
    $child = Start-ScriptProcess @($runner, $wordSleep)
    $parent = $child.Process
    $fixture = $null
    $word = $null
    try {
        $line = $parent.StandardOutput.ReadLineAsync()
        Assert-True ($line.Wait(60000)) 'Timed out waiting for the Word pid.'
        Assert-True ($line.Result -cmatch '^word ([0-9]+)$') 'Missing fixture Word pid.'
        $wordId = [int]$Matches[1]
        $word = Get-Process -Id $wordId
        $null = $word.Handle
        Assert-True ($word.ProcessName -eq 'WINWORD' -and $word.StartTime.ToUniversalTime() -ge $child.Start) 'Unexpected Word process.'

        $fixture = Get-WordFixture $child

        if ($WhileRunning) {
            Assert-Result (Invoke-Runner '-CleanUp') 0 @($none)
            Assert-True (!$parent.HasExited -and !$word.HasExited) 'Cleanup interfered with a live check.'
        }
        Stop-TestProcess $parent
        Stop-TestProcess $fixture
        Assert-True (!$word.HasExited) 'Word did not survive the stopped check.'

        $names = @([IO.Directory]::GetFiles($markers) | ForEach-Object { [IO.Path]::GetFileName($_) } |
            Where-Object { $_ -cmatch "^CorrectEqnChecks-$($parent.Id)-[0-9a-f]{32}$" })
        Assert-True ($names.Count -eq 1) 'Expected one marker for the stopped runner.'
        $name = $names[0]
        $marker = Join-Path $markers $name
        $lines = [IO.File]::ReadAllLines($marker)
        Assert-True ($lines.Count -eq 1 -and $lines[0] -ceq "$($parent.Id) $($child.Start.ToString('o'))") 'Wrong marker contents.'
        if (!$WhileRunning) {
            $notice = "Word ($wordId) is left on the check desktop $name; run Invoke-OnOwnDesktop.ps1 -CleanUp."
            Assert-Exit3 (Invoke-Runner $exit3) @($notice)
            Assert-True (!$word.HasExited -and [IO.File]::Exists($marker)) 'Reporting changed the leftover Word or marker.'
        }
        Assert-Result (Invoke-Runner '-CleanUp') 0 @(
            "[desktop] Ended Word ($wordId) left on the check desktop $name."
            "[desktop] Removed the marker of $name."
        )
        Assert-True ($word.HasExited) 'Cleanup left the fixture Word running.'
        Assert-True (![IO.File]::Exists($marker)) 'Cleanup left the marker.'
        if (!$WhileRunning) {
            Assert-Result (Invoke-Runner '-CleanUp') 0 @($none)
            $bad = Invoke-Runner @('-CleanUp', '-TimeoutSeconds', '5')
            Assert-True ($bad.Code -eq 1 -and $bad.Errors -match 'ParameterBindingException|AmbiguousParameterSet') 'Expected a parameter binding error.'
        }
    }
    finally {
        Stop-TestProcess $parent
        if (!$fixture -and (Get-FixtureProcess $wordSleep | Where-Object { $_.ParentProcessId -eq $parent.Id })) {
            $fixture = Get-WordFixture $child
        }
        if ($fixture) { Stop-TestProcess $fixture }
        if (!$word -or !$word.HasExited) {
            # Retry through the runner's desktop checks. Never kill Word by pid.
            $null = Invoke-Runner '-CleanUp'
        }
        $parent.Dispose()
        if ($fixture) { $fixture.Dispose() }
        if ($word) { $word.Dispose() }
    }
}

function Test-Marker([int]$RunnerId, [string]$Content, [string]$Expected) {
    $name = "CorrectEqnChecks-$RunnerId-$([guid]::NewGuid().ToString('N'))"
    $path = Join-Path $markers $name
    [void][IO.Directory]::CreateDirectory($markers)
    [IO.File]::WriteAllText($path, $Content + [Environment]::NewLine)
    try {
        $result = Invoke-Runner '-CleanUp'
        switch ($Expected) {
            'Removed' {
                Assert-Result $result 0 @("[desktop] Removed the marker of $name.")
                Assert-True (![IO.File]::Exists($path)) 'Marker was not removed.'
            }
            'Skipped' {
                Assert-Result $result 0 @($none)
                Assert-True ([IO.File]::Exists($path)) 'Marker of a live runner was removed.'
            }
            'Invalid' {
                $message = "[desktop] Cannot read the marker $name; kept."
                Assert-Result $result 1 @($message)
                Assert-True ([IO.File]::Exists($path)) 'Cleanup removed an invalid marker.'
                Assert-Exit3 (Invoke-Runner $exit3) @($message)
                Assert-True ([IO.File]::Exists($path)) 'Reporting removed an invalid marker.'
            }
        }
    }
    finally {
        [IO.File]::Delete($path)
    }
}

[void][IO.Directory]::CreateDirectory($folder)
try {
    New-Fixtures
    Test-Case 'O1' {
        $result = Invoke-Runner $exit3
        $script:direct = Receive-Result (Start-ScriptProcess $exit3)
        Assert-True ($direct.Code -eq 3 -and $direct.Lines.Count -eq 2 -and $direct.Lines[0] -ceq 'line one') 'Direct run failed.'
        Assert-True (!$direct.Lines.Where({ $_.StartsWith('[desktop]') }).Count) 'Unexpected desktop output.'
        Assert-Exit3 $result
    }
    Test-Case 'O2' {
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $result = Receive-Result (Start-ScriptProcess @($runner, $sleep, '-TimeoutSeconds', '5')) 70
        Assert-Result $result 1 @('args', "[desktop] $sleep did not finish within 5 s; ended it.")
        while (@(Get-FixtureProcess $sleep).Count) {
            if ($clock.Elapsed.TotalSeconds -ge 70) { throw 'Sleep fixture is still running.' }
            Start-Sleep -Milliseconds 500
        }
        Assert-True ($clock.Elapsed.TotalSeconds -le 70) 'Could not confirm fixture exit within 70 s.'
    }
    Test-Case 'O3' {
        $child = Start-ScriptProcess @($runner, $wordSleep, '-TimeoutSeconds', '30')
        Start-Sleep -Seconds 10
        Invoke-WithWord {
            param($word, $own)
            Assert-True (!$child.Process.HasExited) 'Runner already exited.'
            $result = Receive-Result $child
            Assert-WordTimeout $result $wordSleep
        }
    }
    Test-Case 'O4' {
        $result = Invoke-Runner @($wordFileSleep, '-TimeoutSeconds', '30')
        try {
            Assert-WordTimeout $result $wordFileSleep -Saved
        }
        finally {
            if ([IO.File]::Exists($document)) {
                Wait-NoWord
                $fullName = Invoke-WithWord {
                    param($word, $own)
                    $doc = $word.Documents.Open([string]$document)
                    $fullName = $doc.FullName
                    $doc.Close([ref]0)
                    $fullName
                }
                Assert-NoRecovery $fullName
                [IO.File]::Delete($document)
            }
        }
    }
    Test-Case 'O5' {
        [IO.File]::Delete($ran)
        Invoke-WithWord {
            param($word, $own)
            Assert-Exit3 (Invoke-Runner $exit3)
            Assert-True ([IO.File]::Exists($ran)) 'exit3 did not run.'
        }
    }
    Test-Case 'O6' { Test-LeftWord }
    Test-Case 'O7' {
        $result = Invoke-Runner $wordQuit
        Assert-Result $result 0 @()
        Wait-NoWord
    }
    Test-Case 'O8' {
        $result = Invoke-Runner @($sleep, '-TimeoutSeconds', '2', '-Extra', 'a')
        Assert-Result $result 1 @('args -Extra a', "[desktop] $sleep did not finish within 2 s; ended it.")
    }
    Test-Case 'O9' { Test-LeftWord -WhileRunning }
    Test-Case 'O10' {
        $child = Start-ScriptProcess $exit3
        $id = $child.Process.Id
        $null = Receive-Result $child
        Test-Marker $id "$id $($child.Start.ToString('o'))" 'Removed'
    }
    Test-Case 'O11' { Test-Marker 1 'x' 'Invalid' }
    $start = (Get-Process -Id $PID).StartTime.ToUniversalTime()
    Test-Case 'O12' { Test-Marker $PID "$PID $($start.ToString('o'))" 'Skipped' }
    Test-Case 'O13' { Test-Marker $PID "$PID $($start.AddHours(-1).ToString('o'))" 'Removed' }
}
finally {
    foreach ($file in @($exit3, $ran, $sleep, $wordSleep, $wordFileSleep, $wordQuit, $document, $owner)) {
        [IO.File]::Delete($file)
    }
    [IO.Directory]::Delete($folder)
}
if ($failed) { exit 1 }
exit 0
