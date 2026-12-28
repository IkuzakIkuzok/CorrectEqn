# Run the Word checks on a desktop of their own

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261228-word-checks-desktop
- Branch: agents/word-checks-desktop
- Issue: #51

---

## 1. Objective

The harness's Word is hidden, but it still becomes the foreground window whenever its active window changes:
`Test-EditorRestore.ps1` (E9 and E20, 8 times) and `Test-UnavailableDocuments.ps1` (ReadMode, once) take the keyboard
focus from the human (issue #51). The harness self-test `Test-ConversionHarness.ps1` still shows 9 real message boxes,
since it checks the watcher on real ones.

A process started on another desktop starts Word through COM on that desktop too, and nothing there can become the
foreground window of the human's desktop (`docs/WORD-BEHAVIOR.md`, "Word started from a process on another desktop").
A new runner starts a check on a desktop of its own, passes its output and exit code through, and afterwards makes sure
no Word of the check is left behind on that desktop, since a Word there would be invisible to the human.

Success: the 20 Word checks and the harness self-test, run through the runner, pass as before with no foreground change
and no dialog on the human's desktop; a Word left by a check that did not finish is ended and reported, and a Word the
human started is never touched.

## 2. Requirements

- R1: `tools/harness/Invoke-OnOwnDesktop.ps1` runs a script on a new desktop of its own and returns its output and exit
  code (3.1).
- R2: After the script ends, the runner ends a Word of the check that is still running, only under the conditions of
  3.2, and reports it and any document Word will offer to recover.
- R3: The runner has a timeout, ends the script when it expires or on Ctrl+C, and then cleans up as in R2 (3.1).
- R4: The runner names a Word left on a check desktop by an earlier run before it starts; `-CleanUp` ends such a Word
  (3.3). A Word already running on the user's desktop is no reason to stop: the cleanup never touches it (3.2).
- R5: `docs/DEVELOPMENT.md` runs the Word checks and the harness self-test through the runner (3.5).
- R6: `tools/harness/Test-OwnDesktop.ps1` checks the runner with Word (3.4).
- R7: `Test-ConversionHarness.ps1` case A1b passes on a desktop of its own (3.6).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

Terms used below:

- **Check desktop**: a desktop created by the runner with `CreateDesktop` in the current window station, named
  `CorrectEqnChecks-<runner pid>-<GUID>`: the runner's process id in decimal and a new GUID in "N" format.
  (`Test-EditorWindow.ps1` names its thread's desktop `CorrectEqnChecks-<GUID>`, without a process id and without a
  marker file; no Word runs there, and 3.3 never looks at it.)
- **Marker file**: `%TEMP%\CorrectEqnChecks\<desktop name>`, one line `<runner pid> <runner start time>`, the start
  time being the runner process's `StartTime` in UTC, written with the round-trip format `o` (for example
  `12345 2026-12-28T12:34:56.7890123Z`).
- **The user's desktop**: the desktop named `Default` of the current window station.
- **Has a window on a desktop**: `EnumDesktopWindows` of that desktop returns a top-level window whose
  `GetWindowThreadProcessId` is the process.
- **The runner of a marker still runs**: a process with the marker's pid exists and its `StartTime` in UTC equals the
  marker's start time exactly. (A reused pid has another start time.)
- **A Word left on a check desktop**: a running `WINWORD` process that has a window on a check desktop whose runner does
  not still run, and no window on the user's desktop. Probed: the human's Word, also one started while a check's Word
  is left behind, is a separate process with its windows on the user's desktop (`docs/WORD-BEHAVIOR.md`).
- **Fail safe**: whenever the runner cannot establish a fact it needs to end a process or delete a marker (an API call
  fails, a value cannot be read), it does neither, prints why, and counts a failure (exit code 1).

### 3.1 `tools/harness/Invoke-OnOwnDesktop.ps1`

```
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 [-Script] <path> [<argument> ...] [-TimeoutSeconds <n>]
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -CleanUp
```

- `-Script` is the first positional parameter. Every argument not bound to the runner's own parameters is forwarded to
  the script in order (`ValueFromRemainingArguments`). `-TimeoutSeconds`: integer, default 1800.
- Steps, in this order:
  1. Print one line per Word left on a check desktop (3.3), if any, and go on. (The Word checks that start Word
     through `Start-ConversionHarness`, all but `Test-ReadingLayoutDefault.ps1`, refuse to start while Word runs;
     `Test-ReadingLayoutDefault.ps1` only says "Close Word first" in its help. The runner does not refuse, so that
     scripts that start no Word, such as `Test-ConversionHarness.ps1`, run while the human uses Word.)
  2. Read the runner's start time, create a check desktop, write its marker file (creating the folder if needed; if
     the marker cannot be written, print why, close the desktop and exit with code 1 without starting the script), and
     start
     `powershell.exe -NoProfile -ExecutionPolicy Bypass -File <Script> <arguments>` with `CreateProcess`,
     `STARTUPINFO.lpDesktop` = `WinSta0\<desktop name>` (the current window station's name in place of `WinSta0`
     if it differs), no console window, and standard output and standard error redirected to one pipe.
  3. Print every line of the script's output as it arrives, unchanged, through the runner's `Console.Out`. The pipe is
     decoded with the system's OEM code page (`GetOEMCP`), the code page of the console the script gets with no
     console window, so the lines read as they do when the script runs directly in a console with the default code
     page. (A console switched to another code page, for example by `chcp 65001`, is not supported.)
  4. Wait for the script's process to exit, or for the timeout, or for Ctrl+C (`Console.CancelKeyPress`, cancelled so
     that the runner continues). On a timeout print `[desktop] <Script> did not finish within <n> s; ended it.`; on
     Ctrl+C print `[desktop] Interrupted; ended <Script>.`; in both cases end the script's process with
     `TerminateProcess` (its handle from `CreateProcess`; no other process of the script is ended by this step).
  5. Clean up as in 3.2.
  6. Delete the marker file only if `EnumDesktopWindows` of the check desktop succeeds and shows no window; otherwise
     keep it, so that a later run finds the desktop (3.3). Close the desktop handle and exit (3.2 gives the exit code).
- The runner prints nothing else on success: no line starting with `[desktop]` when the script ends by itself and
  nothing is left.

### 3.2 Cleaning up after the script

1. Wait until no process has a window on the check desktop, checking every 500 ms, for at most 60 s. (Word's `Quit`
   can finish after the script's process has ended.)
2. For each process that still has a window on the check desktop after the wait:
   - If it is a `WINWORD` process: end it by 3.2b, with the runner's start time as the bound; on success print
     `[desktop] Ended Word (<pid>) left on the check's desktop.`
   - Otherwise: print `[desktop] <process name> (<pid>) is still on the check's desktop; not ended.` and leave it.
   If `EnumDesktopWindows` of the check desktop fails during the wait or here, print
   `[desktop] Cannot list the windows of <desktop name> (error <n>); nothing ended.` and count a failure.
3. If any Word was ended in 2: for each subkey of `HKCU\Software\Microsoft\Office\<version>\Word\Resiliency\DocumentRecovery`
   (every `<version>` key under `HKCU\Software\Microsoft\Office` that has one) whose last write time
   (`RegQueryInfoKey`) is not earlier than the earliest start time of an ended Word, print
   `[desktop] Word will offer to recover <document> in its next session.`, where `<document>` is the document path
   read from the subkey's values (3.2a), or the subkey's name when no path can be read. The runner never changes or
   deletes these keys. The report can also name a document of a Word the human started during the check; the line
   says only what Word will offer, not whose document it is.
4. Exit code of the runner: the script's exit code if the script ended by itself, nothing was ended in 2 and no
   failure was counted; otherwise 1 (also when the script's own code was 0).
5. Privacy: the recovery line prints a full path, which can be the human's document. It is printed to the console
   only; records of runs kept in the repository leave these lines out (section 8).

3.2b Ending a Word `P` found on check desktop `D`, with a start-time bound `T`. Each condition must be established, not
assumed:

1. `P` has a window on `D` (from a successful `EnumDesktopWindows` of `D`).
2. `EnumDesktopWindows` of the user's desktop succeeds, and `P` has no window there.
3. `P`'s `StartTime` can be read and is not earlier than `T`.

If 1–3 hold, call `TerminateProcess`, then wait up to 10 s for `P` to exit (`WaitForSingleObject` on its handle). The
Word counts as ended only if it has exited. If a condition cannot be established, print
`[desktop] Cannot check Word (<pid>) on <D>: <reason>; not ended.`; if a condition is established false, print
`[desktop] Word (<pid>) on <D> is not the check's (<reason>); not ended.`; if `TerminateProcess` fails or `P` has not
exited after 10 s, print `[desktop] Could not end Word (<pid>): <reason>.`. Each of these counts a failure.

3.2a The document path of a `DocumentRecovery` subkey: its values are read in order of name, and the first that yields a
path gives it (probed: one binary value, named as the subkey). A value yields a path as follows: the value is binary;
bytes 8–11 are a little-endian count `n`,
and bytes 12 to 12 + 2n are the path in UTF-16LE (probed: `04000000 BC900000 3D000000` followed by 61 characters
of the path). If the value is shorter than that, or the path does not start with a drive letter and `:\` or with
`\\`, no path can be read.

### 3.3 Words left on a check desktop and `-CleanUp`

Check desktops are found through their marker files, not by enumerating desktops: probed, `EnumDesktops` does not list
a check desktop that only a left Word still uses, while `OpenDesktop` by its name opens it; `OpenDesktop` of a desktop
that no longer exists fails with error 2 (`ERROR_FILE_NOT_FOUND`) (`docs/WORD-BEHAVIOR.md`).

Each file in `%TEMP%\CorrectEqnChecks\` whose name has the form `CorrectEqnChecks-<decimal digits>-<32 lowercase hex
digits>` is examined (other files are ignored and kept):

1. If its content is not one line of the marker form, or the pid in it differs from the one in its name: print
   `[desktop] Cannot read the marker <file name>; kept.` (a failure).
2. Else if its runner still runs: skip it silently (a check in progress). If the start time of the process with that
   pid cannot be read: print `[desktop] Cannot tell whether the runner of <desktop name> still runs; skipped.`
   (a failure).
3. Else `OpenDesktop` by its name (`DESKTOP_READOBJECTS | DESKTOP_ENUMERATE`):
   - fails with error 2: the desktop is gone;
   - fails with another error: print `[desktop] Cannot open <desktop name> (error <n>); its marker is kept.`
     (a failure);
   - opens: `EnumDesktopWindows` of it (if it fails: the line of 3.2 step 2, a failure); its Words left on a check
     desktop are the `WINWORD` processes with a window on it; other processes with a window on it are reported with the
     "is still on the check's desktop; not ended" line of 3.2.

In step 1 of 3.1 the runner only reports: one line `Word (<pid>) is left on the check desktop <desktop name>; run
Invoke-OnOwnDesktop.ps1 -CleanUp.` per left Word, and the lines of the failures above. It ends nothing, deletes no
marker, and goes on whatever it found (its exit code is not affected).

`-CleanUp` is a parameter set of its own: with `-Script`, `-TimeoutSeconds` or any other argument, PowerShell's
parameter binding fails with its own error and `powershell -File` exits with code 1. It examines the markers as above
and then, per marker:

- ends each left Word by 3.2b with the marker's start time as the bound, printing
  `[desktop] Ended Word (<pid>) left on the check desktop <desktop name>.` on success;
- reports recovery offers as in 3.2 step 3, with the earliest start time of the Words it ended;
- deletes the marker only when the desktop is gone (error 2), or when a new `EnumDesktopWindows` of it succeeds and
  shows no window; it then prints `[desktop] Removed the marker of <desktop name>.`

If it ended no Word, removed no marker and counted no failure, it prints `[desktop] No Word is left on a check
desktop.` It exits with code 0, or 1 if it counted a failure.

A Word that has any window on the user's desktop is never ended, by `-CleanUp` or by 3.2 (3.2b condition 2).

### 3.4 `tools/harness/Test-OwnDesktop.ps1`

A check of the runner that needs Word closed and any build (it starts Word with
`New-Object -ComObject Word.Application`, not through the harness). Each case prints `PASS: <id>` or
`FAIL: <id>: <reason>`; the script exits 0 only if all pass. Fixture scripts are written by the check to a new folder
under `$env:TEMP` and removed at the end; temporary documents likewise. Before each case it waits up to 60 s until no
`WINWORD` process runs and fails the case if one still does. It ends only processes it started, directly or through
the runner (the runner's process, a fixture's `powershell` process and the fixture's Word in O6 and O9, its own Words), or
that the runner reports having ended. Cases are those of O1–O13 in section 7.

### 3.5 Documentation (`docs/DEVELOPMENT.md`)

- Validation, the command list: `powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1`
  becomes `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1`.
- Validation, the paragraph after the list: "`Test-ConversionHarness.ps1` shows real message boxes for a few seconds and
  may take the keyboard focus; do not type while it runs. `Test-EditorWindow.ps1` runs its window on a desktop of its
  own." becomes "`Test-ConversionHarness.ps1` shows real message boxes; `Invoke-OnOwnDesktop.ps1` runs it on a desktop
  of its own, where they cannot take the keyboard focus. `Test-EditorWindow.ps1` runs its window on a desktop of its own."
- Story conversion checks, the code block of the 20 checks: each line `powershell -ExecutionPolicy Bypass -File
  tools/word-checks/<name>.ps1 <arguments>` becomes `powershell -ExecutionPolicy Bypass -File
  tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/<name>.ps1 <arguments>`.
- Story conversion checks, a new paragraph directly after that code block:
  "`Invoke-OnOwnDesktop.ps1` starts each check on a desktop of its own, so neither its Word nor a message box can take
  the keyboard focus; a check run without it still can. When the check ends, the runner waits up to 60 s for the check's
  Word to quit, then ends a Word still left on that desktop and reports it, with any document Word will offer to recover
  in its next session; the check then counts as failed. It never ends a Word that has a window on the user's desktop.
  If the runner itself was stopped, the next run names the Word left behind; `Invoke-OnOwnDesktop.ps1 -CleanUp` ends it.
  When the runner cannot tell for certain that a Word is the check's, it leaves it running and reports why. The recovery
  line shows a document's full path, which can be one of yours: leave it out of issues and records.
  The runner itself starts even while Word runs, so scripts that start no Word, such as `Test-ConversionHarness.ps1`,
  run through it while Word is open. `tools/harness/Test-OwnDesktop.ps1` checks the runner (Word closed)."
- Project layout, the file table, directly after the `tools/harness/Test-ConversionHarness.ps1` row, these two rows
  (paths in backticks, as in the other rows):

  ```
  | `tools/harness/Invoke-OnOwnDesktop.ps1` | Runs a check on a desktop of its own and ends a Word it leaves behind (see Story conversion checks) |
  | `tools/harness/Test-OwnDesktop.ps1` | Checks `Invoke-OnOwnDesktop.ps1` with Word (Word closed) |
  ```

### 3.6 `tools/harness/Test-ConversionHarness.ps1`

Case A1b uses records one minute (`60 * Stopwatch.Frequency` ticks) before and after the call instead of one second: on
a desktop of its own, a real box stayed open about 2 s in 2 of 4 tries (`docs/WORD-BEHAVIOR.md`), and the watcher
stamps a box's record when it first reads it, so the record of the box can be later than one second after the call
starts.
Nothing else in the script changes.

## 4. Constraints

- Compatibility: Windows PowerShell 5.1; no add-in, Core or Word check (`tools/word-checks/`) change.
- Dependencies: none added.
- Do not modify: `.githooks/`, `.claude/`, the add-in and Core projects, `tools/word-checks/`, `tools/probes/`,
  `ConversionHarness.ps1`, `HarnessSnapshots.cs`, `FlatOpc.ps1`, `Test-EditorWindow.ps1`, `docs/WORD-BEHAVIOR.md`.
- Conventions: scripts ASCII only (non-ASCII as code points); comments in English; no absolute local path in any
  tracked file.
- Safety: the runner and `Test-OwnDesktop.ps1` end only processes identified as in 3.2 and 3.3 or started by
  themselves (for `Test-OwnDesktop.ps1`, also through the runner, 3.4); they change no registry value and no Word
  setting (no `Options`, view or global setting); they write no registry value themselves. The Words they start
  write Word's own state as any automated Word session does (for example recovery entries while a file is open); O4
  ends with that file opened and closed again, which removes its `DocumentRecovery` entry (probed).
- Design rules (docs/DEVELOPMENT.md): check scripts live under `tools/`; a check that switches a document to Read Mode
  closes it with `Close-HarnessDocument` (unchanged here).
- Existing tests whose expectations change: none; `Test-ConversionHarness.ps1` A1b changes its input times only (3.6).
  The Word checks are unchanged; all 20 passed through a prototype runner (`probes/result-all-checks.log`).
  `Test-ConversionHarness.ps1` through the prototype runner (4 runs, 2026-12-28): every case passed except A1b, which
  failed each time with `Caption: early, Caption: late, Caption: inside` (the reason for 3.6).

## 5. Non-goals

- Changing the harness (`ConversionHarness.ps1`, `HarnessSnapshots.cs`, `FlatOpc.ps1`), the add-in or any Word check;
  changing `Test-ConversionHarness.ps1` beyond 3.6; running `Test-EditorWindow.ps1` through the runner.
- Running any other script that starts Word (`tools/render/`, `tools/probes/`, `tools/demo/`) through the runner, or
  changing its documentation.
- Deleting or rewriting Word's `DocumentRecovery` entries, or any other cleanup of Word's state beyond ending a Word left
  on a check desktop.
- Ending a Word on the user's desktop, or any process other than the script's own and a Word left on a check desktop.
- Making the runner switch desktops for the human (`SwitchDesktop`) or show the check desktop.

## 6. Implementation freedom

- The helper types (embedded C#), how the pipe is read and how Ctrl+C is handled, within 3.1.
- How the fixture scripts of `Test-OwnDesktop.ps1` are written, within 3.4 and section 7.

## 7. Acceptance criteria

O1–O13 are the cases of `Test-OwnDesktop.ps1` (R6). W1 and W2 are runs of existing scripts and D1 a review of the diff;
they need no new test.

Fixture scripts (written by `Test-OwnDesktop.ps1`, 3.4):

- `exit3`: first creates a file named `exit3-ran` in the check's temporary folder (O5; not the runner's marker file
  of 3.1), then prints `line one`, then a line with
  the characters U+00B6 and U+3042 (written as code points), then exits with code 3.
- `sleep`: prints `args` followed by each of its arguments, separated by single spaces (O8), then sleeps 600 s.
- `word-sleep`: creates Word with `New-Object -ComObject Word.Application`, adds a document with text `x`, prints
  `word <pid>` (the new `WINWORD` process), then sleeps 600 s.
- `word-file-sleep`: as `word-sleep`, but saves the document to a new `.docx` file under the check's temporary folder,
  closes it, opens the file again, prints `word <pid>` and `file <path>` (`<path>`: the reopened document's
  `FullName`, not the path given to `SaveAs2`, which can differ in form, e.g. an 8.3 `%TEMP%`), then sleeps 600 s.
- `word-quit`: creates Word, adds a document, closes it without saving, calls `Quit`, and exits at once with code 0.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| O1 | Runner with `exit3`; then `exit3` run directly (`powershell -File`) in the same process | runner exit code 3; its output lines equal the direct run's lines; no line starting with `[desktop]` | R1, R6 | Automated (Claude) |
| O2 | Runner with `sleep -TimeoutSeconds 5` | `[desktop] <path> did not finish within 5 s; ended it.`; exit code 1; within 70 s of the start no `powershell` process with the fixture's path in its command line runs | R3, R6 | Automated (Claude) |
| O3 | Runner with `word-sleep -TimeoutSeconds 30`; 10 s after the runner started, the check starts another Word from its own process on the user's desktop (`New-Object -ComObject Word.Application`) | timeout line; `[desktop] Ended Word (<pid>) left on the check's desktop.` with the pid the fixture printed; no recovery line; exit code 1; afterwards the fixture's Word is gone and the check's own Word still runs (the check then quits it) | R2, R3, R6 | Automated (Claude) |
| O4 | Runner with `word-file-sleep -TimeoutSeconds 30` | timeout and ended lines as O3; `[desktop] Word will offer to recover <path> in its next session.` with the path the fixture printed; exit code 1. Afterwards the check opens and closes that file in a new automated Word and checks that no `DocumentRecovery` subkey names the path (probed: this removes the entry), then deletes the file | R2, R6 | Automated (Claude) |
| O5 | The check deletes `exit3-ran` if present (O1 leaves it), starts Word from its own process (user's desktop), then runs the runner with `exit3` | exit code 3; output as in O1, no line starting with `[desktop]`; `exit3-ran` exists; the check's Word still runs (then quit) | R2, R4, R6 | Automated (Claude) |
| O6 | Runner with `word-sleep` (no timeout) started as a separate process; after `word <pid>` appears, the check ends the runner's process and then the fixture's `powershell` process (`Stop-Process` by id; the fixture's process is the `powershell` process with the fixture's path in its command line, as in O2); then the runner with `exit3`; then `-CleanUp` twice; then `-CleanUp -TimeoutSeconds 5` | the Word stays running after both are ended; the `exit3` run prints first `Word (<pid>) is left on the check desktop CorrectEqnChecks-<runner pid>-<32 hex digits>; run Invoke-OnOwnDesktop.ps1 -CleanUp.` with the ended runner's id, then the lines of O1, and exits 3; before the `exit3` run the marker file `%TEMP%\CorrectEqnChecks\<that name>` holds `<ended runner's pid> <its start time>` (the check read the start time before ending it); the first `-CleanUp` prints `[desktop] Ended Word (<pid>) left on the check desktop CorrectEqnChecks-<runner pid>-<32 hex digits>.` (the same name) and `[desktop] Removed the marker of <that name>.`, exits 0, the Word is gone and the marker file is gone; the second prints `[desktop] No Word is left on a check desktop.` and exits 0; the last exits 1 with a PowerShell parameter error | R4, R6 | Automated (Claude) |
| O7 | Runner with `word-quit` | exit code 0; no line starting with `[desktop]`; within 60 s after the runner exits, no `WINWORD` process runs (the check waits, polling every 500 ms) | R2, R6 | Automated (Claude) |
| O8 | Runner with `sleep -TimeoutSeconds 2 -Extra a` | the fixture receives `-Extra a` (it prints its arguments first: `args -Extra a`); the runner does not take `-Extra` | R1, R6 | Automated (Claude) |
| D3 | The fail-safe paths of 3.2b and 3.3 that need a failing API (`EnumDesktopWindows`, `OpenDesktop` other than error 2, `StartTime`, `TerminateProcess`, an exit wait) | each prints its line, ends nothing, deletes no marker and counts a failure; checked by review of the code | 3.2b, 3.3 | Review (Claude) |
| D2 | Ctrl+C handling of 3.1 step 4 | the handler cancels the default exit, prints the line, ends the script's process and runs 3.2; checked by review of the code (no automated case: `GenerateConsoleCtrlEvent` reaches only processes sharing the sender's console) | R3 | Review (Claude) |
| W1 | `powershell -ExecutionPolicy Bypass -File tools/probes/Watch-Foreground.ps1 -Script tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1` | every case `PASS` (A1b included); no `dialog` line naming a `powershell` process (`Watch-Foreground.ps1` counts only windows of its child, the runner, and of a new Word as the check's, and logs a box of the runner's script as `dialog other powershell(<pid>) [#32770]`); last line `0 foreground changes, 0 dialogs of the check`; exit code 0 | R5, R7 | Automated (Claude) |
| W2 | Each of the 20 Word checks, with the command line of "Story conversion checks", run through `Watch-Foreground.ps1` as in W1 (test-automation build) | every check passes; no `dialog` line naming a `powershell` process (as in W1); last line `0 foreground changes, 0 dialogs of the check` each time; no line starting with `[desktop] Ended` | R5 | Automated (Claude, Word closed) |
| O9 | Runner with `word-sleep` (no timeout) started as a separate process; after `word <pid>` appears, the check runs `-CleanUp`; then it ends the runner's process and the fixture's `powershell` process (`Stop-Process` by id, found as in O6) and runs `-CleanUp` again | the first `-CleanUp` prints `[desktop] No Word is left on a check desktop.`, exits 0, and the fixture's Word still runs (its runner is running); the second ends that Word as in O6 | R4, R6 | Automated (Claude) |
| O10 | The check writes a marker `CorrectEqnChecks-<pid of an exited process of its own>-<new GUID>` holding that pid and that process's start time, for a desktop that was never created; `-CleanUp` | `[desktop] Removed the marker of <name>.`; exit code 0; the file is gone | R4, R6 | Automated (Claude) |
| O11 | The check writes a marker `CorrectEqnChecks-1-<new GUID>` with content `x`; `-CleanUp`; then the runner with `exit3` | `-CleanUp` prints `[desktop] Cannot read the marker <name>; kept.` and exits 1, and the file still exists; the `exit3` run prints the same line first, then the lines of O1, and exits 3; the check deletes the file | R4, R6 | Automated (Claude) |
| O12 | The check writes a marker `CorrectEqnChecks-<its own pid>-<new GUID>` holding its own pid and start time (a runner that still runs) for a desktop that was never created; `-CleanUp` | `[desktop] No Word is left on a check desktop.`; exit code 0; the file still exists (skipped, not examined); the check deletes it | R4, R6 | Automated (Claude) |
| O13 | The check writes a marker `CorrectEqnChecks-<its own pid>-<new GUID>` holding its own pid and a start time one hour earlier than its real one (a reused pid), for a desktop that was never created; `-CleanUp` | the runner is treated as not running; `[desktop] Removed the marker of <name>.`; exit code 0; the file is gone | R4, R6 | Automated (Claude) |
| D1 | `docs/DEVELOPMENT.md` after the change | the lines and paragraphs of 3.5 written exactly as quoted, at the places named; no other line changed | R5 | Review (Claude, diff) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

O1–O13, W1, W2 and D1–D3 are run (D1–D3 reviewed) by Claude. Codex runs none of the scripts that start Word or show windows:
`Test-OwnDesktop.ps1`, `Invoke-OnOwnDesktop.ps1`, `Test-ConversionHarness.ps1`, `Test-EditorWindow.ps1`.
Before O1–O13, W1 and W2, Claude asks the human for a standing task not to start Word and not to type until it reports
the end, waits for Wilco, and reports the end. W2 needs a Release build with `-p:EnableTestAutomation=true`, rebuilt
without it afterwards, then `Test-TestAutomation.ps1 -Expect Absent`.

Records of these runs kept in the repository (under `.agents/tasks/20261228-word-checks-desktop/probes/`) leave out
every `[desktop] Word will offer to recover` line and every window title of a process other than the check's
(`Watch-Foreground.ps1` prints none); a recovery path is reported to the human in the conversation only.

## 9. Open questions

-
