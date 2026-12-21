<#
.SYNOPSIS
Checks .githooks/commit-msg: messages with GitHub issue-closing keywords or absolute local paths are rejected,
others pass.

.DESCRIPTION
Runs the hook with Git for Windows' sh on sample messages written to temporary files, as git does before a commit,
and prints a FAIL line for each message the hook judges wrongly. The last line counts the failures, and the exit code
is 1 when there is any. Also checks that core.hooksPath of this clone points at .githooks.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/checks/Test-CommitMsgHook.ps1
#>

$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$hook = Join-Path $root '.githooks\commit-msg'
$git = (Get-Command git -ErrorAction Stop).Source
# git.exe is in Git\cmd, Git\bin or Git\mingw64\bin; sh.exe is in Git\bin or Git\usr\bin.
$sh = $null
for ($folder = Split-Path -Parent $git; $folder -and -not $sh; $folder = Split-Path -Parent $folder) {
    $sh = @((Join-Path $folder 'bin\sh.exe'), (Join-Path $folder 'usr\bin\sh.exe')) | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $sh) { throw "sh.exe of Git for Windows not found above $git." }

$nl = "`n"
$scissors = '# ------------------------ >8 ------------------------'
# Built at run time: written out, the path would itself be rejected by pre-commit.
$localPath = 'C' + ':\work'
$rejected = @(
    "Fixes #6",
    "Fix the parser${nl}${nl}fixes #12",
    "Closes: #8",
    "closed #1",
    "Resolve #3",
    "resolved owner/repo#3",
    "Fixed IkuzakIkuzok/CorrectEqn#9",
    "Closes https://github.com/IkuzakIkuzok/CorrectEqn/issues/8",
    "Subject${nl}${nl}Body text.${nl}FIXES #2",
    "Subject`r`n`r`nFixes #6`r`n",
    "Moved files from $localPath",
    "Subject${nl}${nl}Fixes #6, see $localPath\x"
)
$accepted = @(
    "Part of #8",
    "Issue #6. Records the probes.",
    "Fix the parser",
    "Fix #-escaped braces",
    "Refs #4",
    "Prefix #3 handling",
    "Fixes the layout of #notes",
    "See https://github.com/IkuzakIkuzok/CorrectEqn/pull/7",
    "Subject${nl}${nl}# Fixes #6 (a comment line)",
    "Subject${nl}${nl}$scissors${nl}diff --git a/x b/x${nl}+Fixes #6"
)

$failures = 0
$file = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqnCommitMsg-' + [guid]::NewGuid().ToString('N') + '.txt')
try {
    foreach ($expected in 'rejected', 'accepted') {
        $messages = if ($expected -eq 'rejected') { $rejected } else { $accepted }
        foreach ($message in $messages) {
            [IO.File]::WriteAllText($file, $message + $nl)
            $null = & $sh $hook $file 2>&1
            $exitCode = $LASTEXITCODE
            $ok = if ($expected -eq 'rejected') { $exitCode -eq 1 } else { $exitCode -eq 0 }
            if (-not $ok) {
                $failures++
                Write-Output "FAIL: expected $expected (exit code $exitCode): $($message -replace "`r", '\r' -replace "`n", '\n')"
            }
        }
    }
}
finally { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }

$hooksPath = & $git -C $root config --get core.hooksPath
if ($hooksPath -ne '.githooks') {
    $failures++
    Write-Output "FAIL: core.hooksPath is [$hooksPath], expected [.githooks] (git config core.hooksPath .githooks)"
}
Write-Output "== $($rejected.Count + $accepted.Count) messages, $failures failures"
if ($failures) { exit 1 }
