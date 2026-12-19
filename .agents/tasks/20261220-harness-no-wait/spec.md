# Replace the harness's fixed wait after each conversion with one watcher sweep

- Status: Approved
- Task ID: 20261220-harness-no-wait
- Branch: agents/harness-no-wait

---

## 1. Objective

`Invoke-Conversion` and `Invoke-Paste` in `tools/ConversionHarness.ps1` sleep 300 ms after every call so that the
dialog watcher can record message boxes. Every message box the add-in shows is modal and shown during the call
(`CorrectEqn/Messages.cs`), so the watcher has already recorded it when the call returns; the wait is about 885 × 0.3 s
≈ 265 s of the seven Word checks. Since task 20261219-harness-in-process the conversions run inside Word, and the wait
no longer helps Word (measured 2026-12-20: Story checks subset 127/126 s with the wait, 97/96 s without).

This task replaces the wait with "wait until the watcher has completed one full sweep after the call", reports
messages recorded before a call instead of dropping them, and adds a Word-free check of this handling. A prototype
passed all seven Word checks with 0 failures and no stray message in 758 s (978 s today).

## 2. Requirements

- R1: After the add-in call returns, `Invoke-Conversion` / `Invoke-Paste` wait until the watcher has started and
  finished at least one complete sweep after the return, at most 5 s; if none completes, they throw
  `The dialog watcher did not complete a sweep.`
- R2: Messages recorded before the add-in call (between calls) are no longer discarded: they are returned first,
  each prefixed `STRAY: `.
- R3: The watcher sweeps every 20 ms instead of every 100 ms.
- R4: `tools/Test-ConversionHarness.ps1` checks R1–R2 and the existing answering rules without Word.
- R5: All seven Word checks pass as before; what they check does not change.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Watcher (`CorrectEqnHarness.DialogWatcher` in `tools/ConversionHarness.ps1`)

- A sweep is one `EnumWindows` pass over all top-level windows. A counter is incremented after each completed pass;
  then the thread sleeps 20 ms.
- New `public static bool WaitForSweep(int timeoutMilliseconds)`: reads the counter, then waits (polling every 5 ms)
  until it has grown by at least 2, so that a whole sweep began after the call; returns false when that does not happen
  within the timeout.
- Everything else unchanged: which processes are watched (Word's and PowerShell's), which windows count (visible
  `#32770` with text in item 0xFFFF), the recorded text (`<title>: <text with line breaks as " / ">`, plus
  ` [answered No]` for a question), how boxes are answered, `Take()`, `Start(uint)`, `Stop()`.

### 3.2 `Invoke-Conversion` and `Invoke-Paste`

```text
$Range.Select()
$stray = every message Take() returns now, each as "STRAY: <message>"
call the add-in (as today)
  on an exception: return $stray followed by "THROWN: <inner exception message>"   (as today, with $stray first)
WaitForSweep(5000), or throw 'The dialog watcher did not complete a sweep.'
return $stray followed by Take()
```

The returned value is an array of strings as today; it is empty when there is nothing to report. `Invoke-Paste` still
sets `$script:HarnessPasteResult`. No `Start-Sleep` remains in either function.

### 3.3 Word-free check `tools/Test-ConversionHarness.ps1`

```text
powershell -ExecutionPolicy Bypass -File tools/Test-ConversionHarness.ps1
```

Dot-sources `ConversionHarness.ps1` and does not start Word. It sets `$script:HarnessAutomation` to a PowerShell
object whose `Convert()` and `Paste(text)` script methods act by a mode set by the test, passes a fake range whose
`Select()` does nothing, and starts the watcher with process id 0 (so only this process's windows are watched). It
checks, printing `PASS: <name>` or `FAIL: <name>: <actual>` for each, and exits 1 if any fails:

| Name | Action | Expected return of `Invoke-Conversion` (or `Invoke-Paste` where stated) |
|------|--------|-------------------------------------------------------------------------|
| none | `Convert()` does nothing | empty |
| ok | `Convert()` shows `MessageBox.Show('inside', 'Caption')` | exactly `Caption: inside` |
| question | `Convert()` shows a Yes/No box `ask?` / `Caption` | exactly `Caption: ask? [answered No]` |
| multi-line | `Convert()` shows `"one`r`ntwo"` / `Caption` | exactly `Caption: one / two` |
| stray | before the call, the script itself shows `MessageBox.Show('between', 'Caption')`; `Convert()` does nothing | exactly `STRAY: Caption: between` |
| stray-and-own | before the call a box `between`; `Convert()` shows `inside` | `STRAY: Caption: between`, then `Caption: inside` |
| throw | `Convert()` throws `boom` | exactly `THROWN: boom` |
| paste | `Invoke-Paste` with `Paste(text)` returning `$true` and showing `pasted <text>` for text `x` | exactly `Caption: pasted x`; `$script:HarnessPasteResult` is `$true` |
| stopped | after `DialogWatcher.Stop()` and a 200 ms pause, `Invoke-Conversion` | throws `The dialog watcher did not complete a sweep.` |

The prototype of this check (ok, question, stray, throw, stopped) ran in about 7 s.

### 3.4 Documentation

`docs/DEVELOPMENT.md`:

- "Validation": add `powershell -ExecutionPolicy Bypass -File tools/Test-ConversionHarness.ps1` after the
  `Test-TestAutomation.ps1` line (it needs no Word).
- "Story conversion checks": one sentence that a message shown outside a conversion or paste is reported with the
  next call as `STRAY: …`, so a check that does not expect it fails.
- File table: a row for `tools/Test-ConversionHarness.ps1` ("Checks the harness's dialog handling without Word").

## 4. Constraints

- Compatibility: Windows PowerShell 5.1 and the C# that its `Add-Type` compiles (no newer language features than the
  file uses today).
- Dependencies: none new (`System.Windows.Forms` for the check's message boxes is part of .NET Framework).
- Do not modify: anything outside `tools/ConversionHarness.ps1`, the new `tools/Test-ConversionHarness.ps1` and
  `docs/DEVELOPMENT.md`; in particular no `tools/Test-*.ps1` Word check, no add-in code.
- Conventions: keep `ConversionHarness.ps1`'s encoding and line endings; code and comments in English.
- Existing checks whose expectations change: none. The prototype (same design) passed all seven Word checks with
  0 failures and `STRAY:` in no output: PasteLatex 30 s, StoryConversions 376 s, TrackedRevisions 296 s,
  LabelAddition 25 s, SidesetDialog 7 s, CaretShapeAnchors 15 s, UnavailableDocuments 9 s (758 s).

## 5. Non-goals

- No change to the state snapshots of the Word checks (a separate candidate).
- No change to which windows the watcher reads or how it answers them.
- No change to `Start-ConversionHarness` / `Stop-ConversionHarness`.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the sweep counter is read and incremented (`Interlocked` / `Volatile`).
- How `Test-ConversionHarness.ps1` builds the fake objects and switches modes.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `tools/Test-ConversionHarness.ps1` | Every case of 3.3 prints `PASS`; exit 0 | R1, R2, R4, 3.1 | Automated (script) |
| A2 | Temporarily put `[void]` back in front of the first `Take()` of `Invoke-Conversion` (dropping strays) and run A1's script; restore | The `stray` and `stray-and-own` cases fail; exit 1 (the check detects the regression) | R4 | Automated (script, then restore) |
| A3 | Test build (`-p:EnableTestAutomation=true`), then the seven Word checks, one PowerShell process each, waiting for WINWORD to exit between scripts; then the normal build | Every script exits 0; no output contains `STRAY:`; the total time is recorded in the report (prototype 758 s) | R5 | Automated (scripts) |
| A4 | Review of the diff | No `Start-Sleep` left in `Invoke-Conversion` / `Invoke-Paste`; watcher interval 20 ms; nothing else in the harness changed | R1, R3, 5 | Review |

No manual checks.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A2 and A3 (A3 with Word closed).

## 9. Open questions

-
