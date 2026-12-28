# Record the add-in's messages in the Word checks instead of showing them

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261228-recorded-messages
- Branch: agents/recorded-messages

---

## 1. Objective

The checks take the keyboard focus away from whatever the human is doing in another application:

- In the Word checks, the add-in shows real message boxes, in the hidden Word and in the PowerShell process that loads
  the add-in by reflection. The harness's watcher answers each one within about 20 ms, but each box becomes the
  foreground window, and after it closes the hidden Word's document window can stay in the foreground.
- `Test-EditorWindow.ps1` creates the LaTeX editor window hidden. Each find-panel case (W11–W27, W32–W34, W37–W40,
  W47) moves the focus to a control in it, which makes the hidden window the active and foreground window.

Every message box goes through `CorrectEqn.UI.Messages`. In a test-automation build, the harness records what
`Messages` would show instead of showing it, and `Test-EditorWindow.ps1` runs its window on a desktop of its own.
Only the harness self-test still shows real message boxes; its purpose is to check the watcher on real ones.

Success: the 20 Word checks and `Test-EditorWindow.ps1` pass as before, and while they run no add-in message box
appears and no window of theirs becomes the foreground window.

Measured on main (b7807f0), 2026-12-28, with a scratch copy of the foreground logger of 3.4. Whether a background
process may take the foreground depends on Windows' foreground rules at the time, so counts vary between runs:

| Check | Foreground changes to a window of the check | Window |
|---|---|---|
| `Test-ConversionHarness.ps1` | 7 | PowerShell `#32770` "Caption" (the self-test's own boxes) |
| `Test-EditorTextBox.ps1` | 0 | |
| `Test-EditorWindow.ps1` (5 runs) | 0, 33, 31, 29, 30 | PowerShell WinForms "LaTeX Editor", during the find-panel cases |
| `Test-UnavailableDocuments.ps1` | 4 + 4 | WINWORD `#32770` "CorrectEqn", then WINWORD `OpusApp` after 4 of them |
| `Test-PageReferences.ps1` | 3 | WINWORD `#32770` "CorrectEqn" (2), PowerShell `#32770` "CorrectEqn" (1, case P7) |

A prototype of 3.3 (the check's thread on a desktop of its own) ran `Test-EditorWindow.ps1` 3 times: 62 passed,
0 failed, 0 foreground changes each time, while the unchanged script made 31, 29 and 30 in runs between them.

## 2. Requirements

- R1: In a build with `EnableTestAutomation=true`, once recording is started in a process, every `Messages` method
  that shows a message box records the message instead and shows nothing (3.1).
- R2: The harness starts recording in Word and in its own PowerShell process; the watcher's API used by the checks
  (`Take`, `TakeDefaults`, `AnswerYesNext`, `WaitForSweep`, `Start`, `Stop`) returns the recorded messages in the
  same text, order and answers as it returned for the real boxes (3.2). The watcher keeps reading and answering real
  dialogs, so a dialog shown outside `Messages` (Word's own, or a direct `MessageBox` call) is still reported.
- R3: A build without `EnableTestAutomation` contains no recording code; `Test-TestAutomation.ps1` checks the
  recorder's absence and presence with the rest of the automation entry.
- R4: `Test-EditorWindow.ps1` runs its checks on a thread attached to a new desktop of its own and fails after a
  timeout instead of hanging (3.3).
- R5: `tools/probes/Watch-Foreground.ps1` runs a script and logs foreground changes and new dialog windows (3.4).
- R6: `docs/DEVELOPMENT.md` describes the new behaviour (3.5).
- R7: `tools/checks/Test-MessageRecorder.ps1` checks the recorder of a test-automation build without Word (3.1).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 The add-in's recorder (`TEST_AUTOMATION` only)

```csharp
// CorrectEqn/Diagnostics/MessageRecorder.cs, entire file inside #if TEST_AUTOMATION
namespace CorrectEqn.Diagnostics;

internal static class MessageRecorder
{
    // Opens the named auto-reset event (EventWaitHandle.OpenExisting(answerEventName)); from then on, Messages
    // records instead of showing. A question is answered Yes when it consumes the event (WaitOne(0)), otherwise No.
    // Calling Start again replaces the event and keeps the records.
    internal static void Start(string answerEventName);

    // Messages shows real message boxes again; the records stay until taken.
    internal static void Stop();

    // Returns the records since the last Take, oldest first, and clears them.
    internal static string[] Take();
}

// CorrectEqn/Diagnostics/TestAutomation.cs: ITestAutomation and TestAutomation gain
void RecordMessages(string answerEventName);   // MessageRecorder.Start in Word
string[] TakeMessages();                       // MessageRecorder.Take in Word
```

Record format, one string per message: `<ticks>\t<default>\t<line>`.

- `<ticks>`: `Stopwatch.GetTimestamp()` when the message was recorded, in invariant decimal digits. The counter is
  the system-wide performance counter, so values from Word and PowerShell on the same PC compare directly.
- `<default>`: for a question, the default button, `Yes`, `No` or `Unknown` (see the table below); for any other
  message, empty.
- `<line>`: `<caption>: <text>` followed by ` [answered Yes]` or ` [answered No]` for a question, where `<text>` is
  the message with every `\r` removed and every `\n` replaced by ` / `. This is the line the watcher builds from a
  real box (`ConversionHarness.ps1`, `DialogWatcher.Loop`), without its buffer limits (`StringBuilder(4096)` for
  the text, which keeps at most 4,095 characters, and `StringBuilder(256)` for the caption).
- A reader splits a record at its first two tabs only: `<line>` is everything after the second tab and may itself
  contain tabs (a message can quote LaTeX source).

What each `Messages` method records while recording is on (the caption and the text are the arguments the method
would pass to `MessageBox.Show`):

| Method | Caption | Question | Default | Returns |
|---|---|---|---|---|
| `ShowError(message)`, `ShowInformation(message)` | `Messages.Caption` | no | | (void) |
| `Ask(message, defaultButton)` | `Messages.Caption` | yes | `Button1` → `Yes`, `Button2` → `No`; any other value → `Unknown` | the answer |
| `Ask(owner, message)` | `Messages.Caption` | yes | `No` | the answer |
| `Show(owner, message, caption, icon)` | `caption` | no | | (void) |

`Unknown` is what the watcher records for a real question without a Yes or No default; the add-in passes only
`Button1` and `Button2`. `Messages.Unexpected` is unchanged. While recording is off, every method behaves as on main.

Contract:

- Thread safety: `Start`, `Stop`, `Take` and the recording methods may run on any thread; the records are guarded by a
  lock. (In Word they all run on Word's main thread: `TestAutomation` is a `StandardOleMarshalObject`.)
- Exceptions: `Start` with a null name throws `ArgumentNullException`, with an empty name `ArgumentException`
  (exactly that type); with a name of no existing event it lets
  `WaitHandleCannotBeOpenedException` propagate. In both cases recording (on or off, and the event held) stays as it
  was before the call (A9e).
- Lifetime: the recorder holds the opened event until `Stop` or the next `Start`, and disposes it then.

A new script `tools/checks/Test-MessageRecorder.ps1 -Configuration <Debug|Release>` checks the recorder without Word:
it loads `bin\<Configuration>\CorrectEqn.dll` of a test-automation build by reflection (and exits 1 with a message
naming `-p:EnableTestAutomation=true` if `MessageRecorder` is missing), creates its own auto-reset event with a new
name, calls the `Messages` methods through reflection while recording, and prints `PASS: <id>` / `FAIL: <id>: <reason>`
per case of A9, then exits 0 only if all pass. It never shows a message box: every call it makes is while recording,
except `Start` calls expected to throw, made while recording is already on.

`tools/checks/Test-TestAutomation.ps1` adds the part `CorrectEqn.Diagnostics.MessageRecorder` (present when the
assembly declares that type) to its checked parts, so `-Expect Absent` names it among the found parts and
`-Expect Present` among the missing ones, as for the existing parts.

### 3.2 The harness

`DialogWatcher` (in `tools/harness/ConversionHarness.ps1`) changes as follows; its other behaviour stays as on main.

```csharp
// The name of the auto-reset event behind AnswerYesNext ("Local\CorrectEqnHarness-" + a new GUID in "N" format).
// The event is created when the type is initialized and kept for the process, so AnswerEventName and AnswerYesNext
// work before Start, as AnswerYesNext does on main.
public static string AnswerEventName { get; }

// Adds a source of records in the format of 3.1; Take and TakeDefaults read every source on each call.
public static void AddRecorder(Func<string[]> take);
```

- `AnswerYesNext()` sets the event. The watcher answers a real question Yes when it consumes the event
  (`WaitOne(0)`), so the next question answers Yes whether it is a real box or a recorded one, in either process, and
  only that one. Setting it twice before a question still answers only one question Yes, as on main.
- `Take()` returns the lines of real dialogs and of every source's records since the last `Take`, ordered by time
  (a real dialog's time is `Stopwatch.GetTimestamp()` when the watcher first read it); records with the same time keep
  the order: real dialogs, then the sources in the order they were added, each in its own order.
- `TakeDefaults()` returns the default buttons of the questions among those records, ordered as `Take`. `Take` and
  `TakeDefaults` read the sources once per call, as on main each clears only its own list: records read by one stay
  available to the other. (On main the watcher adds a real box to both lists at once; a source's record is likewise
  kept for both until each has taken it.)
- `Stop()` also removes the sources.
- If a source throws in `Take` or `TakeDefaults`, the exception propagates; the records already read in that call,
  from real dialogs and other sources, are kept for the next call. A source that returns null gives no records. A
  record not in the form of 3.1 (fewer than two tabs, `<ticks>` not decimal digits, `<default>` other than empty,
  `Yes`, `No` or `Unknown`) makes the call throw `FormatException` naming the record, handled as a source that
  throws.
- `Start-ConversionHarness`, after the checks that Word loaded the same build and before `DialogWatcher.Start`:
  calls `RecordMessages(AnswerEventName)` on the automation entry, `MessageRecorder.Start(AnswerEventName)` on the
  PowerShell copy of the add-in (by reflection), and adds both as sources (PowerShell first, then Word).
  `Stop-ConversionHarness` calls `MessageRecorder.Stop()` in PowerShell before it quits Word, only if
  `Start-ConversionHarness` started recording there. (`Start-ConversionHarness` calls `Stop-ConversionHarness` when a
  check fails, for example on a build without test automation, whose PowerShell copy has no `MessageRecorder`; the
  start's own error and the quitting of Word stay as on main.)
- `Invoke-Conversion`, `Invoke-Paste`, the `STRAY: ` prefix and `WaitForSweep` are unchanged; a record taken before
  the call is reported with `STRAY: `, as a real box is on main.

### 3.3 `Test-EditorWindow.ps1`

- The script creates a desktop with `CreateDesktop` named `CorrectEqnChecks-` + a new GUID in "N" format, in the
  current window station, and runs `EditorWindowCheck.Run` on a new background STA thread whose first action is
  `SetThreadDesktop` to that desktop. The script's own thread creates no window.
- A parameter `-TimeoutSeconds` (integer, default 120). If the thread has not finished by then, the script prints
  `Test-EditorWindow did not finish within <n> s.` and exits with code 1. Otherwise it prints what it prints on main
  and exits with `Run`'s result. An exception from `Run` or from creating or attaching the desktop is printed and
  exits with code 1.
- A switch `-SimulateHang`, for checking the timeout: the thread attaches to the desktop as above, then waits on an
  event that is never set instead of calling `Run`, so the timeout always fires. Without the switch the script
  behaves as above.
- The desktop handle is closed after the thread ends (not after a timeout, when the process exits instead).
- The cases and their expectations are unchanged.

### 3.4 `tools/probes/Watch-Foreground.ps1`

```
powershell -ExecutionPolicy Bypass -File tools/probes/Watch-Foreground.ps1 -Script <path> [<argument> ...]
```

- Every argument after those bound to `-Script` is forwarded to the child in order (`ValueFromRemainingArguments`),
  for example `Watch-Foreground.ps1 -Script tools/checks/Test-EditorWindow.ps1 -Configuration Release`.
- Runs `powershell -NoProfile -ExecutionPolicy Bypass -File <Script> <arguments>` as a child process with its output
  passed through, prints `child <id>` first, and polls every 5 ms until the child exits, then once more after 1 s.
- The check's processes are the child and every WINWORD process that was not running when the child started.
- Prints one line each time the foreground window changes and each time a visible `#32770` window of any process
  appears (once per window handle), kind `foreground` or `dialog`:
  - a window of the check's processes: `HH:mm:ss.fff <kind> check <process name>(<id>) [<class>] [<title>]`;
  - any other window: `HH:mm:ss.fff <kind> other <process name>(<id>) [<class>]`. Its title is never read or
    printed: the human may be using mail or a browser meanwhile, and the output may be quoted in task records;
  - no foreground window: `HH:mm:ss.fff foreground other Idle(0) []`.
- Ends with `<n> foreground changes, <m> dialogs of the check`, counting only `check` lines (the first foreground
  line, the state at the start, is not counted), and exits with the child's exit code.

### 3.5 Documentation (`docs/DEVELOPMENT.md`)

- Story conversion checks: replace "It answers message boxes automatically in both Word and PowerShell. They may
  flash on screen." with: "The add-in's messages are recorded instead of shown, in both Word and PowerShell, and
  the harness answers them: OK, or No unless `AnswerYesNext` was called. It still reads and answers any real dialog
  in either process."
- Validation: after the command list (the code block), before the paragraph "The tests cover `CorrectEqn.Core` and
  `CorrectEqn.Update`. …", add: "`Test-ConversionHarness.ps1` shows real message boxes for a few
  seconds and may take the keyboard focus; do not type while it runs. `Test-EditorWindow.ps1` runs its window on a
  desktop of its own."
- Story conversion checks: in the code block after the build command, add after the `Test-TestAutomation.ps1 …
  -Expect Present` line: `powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release`;
  and change the sentence before the block, "Check that the build contains the automation entry before running the
  scripts.", to: "Check that the build contains the automation entry and that its message recorder
  works before running the scripts."
- Project layout: a new row for `tools/checks/Test-MessageRecorder.ps1`, directly after the
  `tools/checks/Test-TestAutomation.ps1` row ("Checks the test automation build's message recorder without Word (see
  Story conversion checks)"). The `tools/checks/Test-EditorWindow.ps1` row's description, which ends "… in a hidden
  window of the built add-in", gains ", on a desktop of its own" at its end. The `tools/harness/ConversionHarness.ps1`
  row's description becomes "Runs the built converter in a hidden Word, records the add-in's messages and answers
  message boxes". A new row for `tools/probes/Watch-Foreground.ps1`, directly after the
  `tools/probes/Watch-WordFocus.ps1` row: "Runs a script and logs foreground changes and dialog windows, to find a
  check that takes the focus".

## 4. Constraints

- Compatibility: the add-in stays net472; no change to the add-in's behaviour in a build without
  `EnableTestAutomation` (`Messages` compiles to the same calls as on main there).
- Dependencies: none added.
- Do not modify: `.githooks/`, `.claude/`, generated files (`ThisAddIn.Designer.*`, `Properties/*`, the signing
  settings in `CorrectEqn.csproj`). `CorrectEqn.csproj` gets one `<Compile Include="Diagnostics\MessageRecorder.cs" />`
  line next to `Diagnostics\TestAutomation.cs`, in the same one-line item form (the csproj is a legacy VSTO project
  with no final newline; keep it so).
- The Word checks under `tools/word-checks/` are not changed; their expected messages must come out unchanged.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; code and comments in English; scripts ASCII only
  (Windows PowerShell 5.1 reads a script without a BOM as ANSI), non-ASCII characters as code points.
- Design rules (docs/DEVELOPMENT.md): the add-in handles messages; `CorrectEqn.Core` gets no change. Test-only code in
  the add-in is compiled only with `TEST_AUTOMATION` (as `TestAutomation.cs`, `UiStrings.UseForTests`,
  `LastEditorInsertion.FailNextRemember`).
- Existing tests whose expectations change: none intended. The recorder is not prototyped; A2 (all Word checks, with
  their expectations unchanged) is where this is confirmed. `Test-ConversionHarness.ps1` keeps its cases and gains
  those of A1.

## 5. Non-goals

- Changing the add-in's real message boxes, their text, owners or default buttons.
- Recording or suppressing Word's own dialogs, or the add-in's windows (LaTeX editor, Labels window).
- Moving the Word checks or the harness self-test to another desktop, or locking the foreground
  (`LockSetForegroundWindow`).
- Changing `Test-EditorTextBox.ps1` or any other check that does not take the focus.
- Changing past task probes under `.agents/tasks/`, or the existing scripts under `tools/probes/` (those that use the
  harness get recording through `Start-ConversionHarness` unchanged).

## 6. Implementation freedom

- How `Messages` reaches the recorder (a check at the top of each method, a private helper).
- How the harness calls the PowerShell copy of the recorder (reflection details) and wraps the sources as
  `Func<string[]>`.
- The internal storage of records in the watcher, and how the sources' records are kept for `Take` and
  `TakeDefaults`.
- The helper types in `Test-EditorWindow.ps1`, `Watch-Foreground.ps1` and `Test-MessageRecorder.ps1`.

## 7. Acceptance criteria

A1 cases are added to `tools/harness/Test-ConversionHarness.ps1`, which runs without Word and without the add-in; a
"source" there is a script block added with `AddRecorder` that returns given records once. Records are written as
`<ticks>\t<default>\t<line>` with ticks taken from `Stopwatch.GetTimestamp()` around the real box (1 s is
`Stopwatch.Frequency` ticks). "Added during the call"
means the fake `Convert` gives the records to the source, so the `Take` of `Invoke-Conversion` before `Convert` does
not see them; "returned before `Invoke-Conversion`" means they are given before the call, so that `Take` does.
A case that calls `Stop()` and then `Start(0)` (A1g, A1h, A1j) waits 200 ms between them, as the existing `stopped`
case waits after `Stop()`: `Stop` only clears the loop's flag and does not wait for its thread (unchanged from main),
so a `Start` within one sweep could leave two loops answering the same dialogs.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1a | A source returns one record `<now>\t\tCaption: recorded`; `Invoke-Conversion` with mode `none` | `Caption: recorded` (the record was added during the call) | R2 | Automated |
| A1b | Mode `ok` (real box `Caption: inside`); a source returns a record with ticks 1 s before the call and one with ticks 1 s after it, lines `Caption: early` and `Caption: late`, both added during the call | `Caption: early`, `Caption: inside`, `Caption: late` | R2 | Automated |
| A1c | A record `<now>\tNo\tCaption: asked [answered No]` is returned by the source before `Invoke-Conversion` (mode `none`) | `STRAY: Caption: asked [answered No]` | R2 | Automated |
| A1d | After a `TakeDefaults()` that discards the defaults of earlier cases (the self-test never takes them on main, so the `question` case's `Yes` and any earlier question's default are still listed), a source returns `<t1>\tYes\tCaption: q1 [answered Yes]` and `<t2>\tNo\tCaption: q2 [answered No]` (t1 < t2); `Take()`, then `TakeDefaults()` | `Take` returns both lines in that order; `TakeDefaults` returns `Yes`, `No`; a second `TakeDefaults` returns nothing | R2 | Automated |
| A1e | Mode `question` with a real YesNo box after `AnswerYesNext()` | `Caption: ask? [answered Yes]`; the script's check that the answer is No is changed for this case to expect Yes; afterwards `EventWaitHandle.OpenExisting(AnswerEventName).WaitOne(0)` is false | R2 | Automated |
| A1f | `AnswerYesNext()` twice, then `OpenExisting(AnswerEventName)`: `WaitOne(0)` twice | true, then false | R2 | Automated |
| A1g | `AnswerEventName` read before the self-test's first `Start(0)`, then again after `Stop()` and another `Start(0)`; `AnswerYesNext()` before the first `Start(0)`, then `OpenExisting(AnswerEventName).WaitOne(0)` | the same non-empty string starting with `Local\CorrectEqnHarness-` each time; `WaitOne(0)` is true | R2 | Automated |
| A1h | After `Stop()`, a source added before it returns a record; `Start(0)`, `Take()` | nothing | R2 | Automated |
| A1j | A source that throws `boom` when called, added after a source that returns `<now>\t\tCaption: kept`; `Take()`, then remove the throwing source by `Stop()`, `Start(0)`, and `Take()` | the first `Take` throws an exception whose message contains `boom`; the second returns `Caption: kept` | R2 | Automated |
| A1k | Two sources added in this order, all records with the same ticks `<t>`: the first returns `<t>\t\tCaption: z1` and `<t>\t\tCaption: y2`, the second `<t>\t\tCaption: a3`; `Take()` | `Caption: z1`, `Caption: y2`, `Caption: a3` (equal times keep the sources' order and each source's own order) | R2 | Automated |
| A1l | Sources returning null, then (after `Stop()`, 200 ms, `Start(0)`) one returning `x\tCaption: bad`, then (after the same restart) one returning `1\tMaybe\tCaption: bad`; `Take()` each time | nothing for the null source; `FormatException` whose message contains the record for each of the other two | R2 | Automated |
| A1i | Every existing case (`none` … `paste`, `stopped`) | unchanged results | R2 | Automated |
| A2 | Build with `-p:EnableTestAutomation=true`, then every Word check of "Story conversion checks" | every check passes; no file under `tools/word-checks/` changed | R1, R2 | Automated (Claude, Word closed) |
| A3 | Each Word check of A2 run as `Watch-Foreground.ps1 -Script <check> -Configuration Release` (`Test-ReadingLayoutDefault.ps1` without `-Configuration`) | the last line is `0 foreground changes, 0 dialogs of the check` for every check; any `check` line is reported with its check | R1, R2 | Automated (Claude, Word closed) |
| A4 | `Test-TestAutomation.ps1 -Expect Present` after the test-automation build, `-Expect Absent` after the normal build | both pass; the checked parts include `CorrectEqn.Diagnostics.MessageRecorder` (verified by making the Absent check run against the test-automation build: it names `MessageRecorder` among the found parts) | R3 | Automated (Claude) |
| A5 | `Watch-Foreground.ps1 -Script tools/checks/Test-EditorWindow.ps1 -Configuration Release`, 3 runs | `62 passed, 0 failed` each time; last line `0 foreground changes, 0 dialogs of the check` each time | R4, R5 | Automated (Claude) |
| A6 | `Test-EditorWindow.ps1 -Configuration Release -TimeoutSeconds 1 -SimulateHang` | prints `Test-EditorWindow did not finish within 1 s.` and exits with code 1; no powershell process of it remains afterwards | R4 | Automated (Claude) |
| A7 | `Watch-Foreground.ps1 -Script tools/harness/Test-ConversionHarness.ps1` | the self-test's output is passed through; the first line is `child <id>`; at least one `dialog check` line of process `powershell(<id>)` with title `Caption`; the last line has the form `<n> foreground changes, <m> dialogs of the check` with m ≥ 1; exit code 0 | R5 | Automated (Claude) |
| A8 | `docs/DEVELOPMENT.md` after the change | the two sentences and the command line of "Story conversion checks", the Validation paragraph and the four Project layout rows (two new, two changed) written exactly as quoted in 3.5, at the places 3.5 names; no other line of the file changed | R6 | Review (Claude, diff) |

A9 cases are run by `tools/checks/Test-MessageRecorder.ps1 -Configuration Release` after the test-automation build
(3.1); "the event" is the script's own auto-reset event, created unset, and recording is started with
`Start(<its name>)` before A9a. Each expected line is the `<line>` part of one record; `<default>` is given in brackets.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A9a | `ShowError("e1\nline")`, `ShowInformation("i1")`, `Show(null, "s1", "Title", MessageBoxIcon.Error)`, then `Take()` | `CorrectEqn: e1 / line` [empty], `CorrectEqn: i1` [empty], `Title: s1` [empty], in that order, each with ticks not decreasing | R1, R7 | Automated (Claude) |
| A9b | `Ask("q1")`, `Ask("q2", Button2)`, `Ask(null, "q3")`, all with the event unset, then `Take()` | returns false three times; `CorrectEqn: q1 [answered No]` [Yes], `CorrectEqn: q2 [answered No]` [No], `CorrectEqn: q3 [answered No]` [No] | R1 | Automated (Claude) |
| A9c | Set the event twice, then `Ask("q4")` and `Ask("q5")`, then `Take()` | true, then false; `CorrectEqn: q4 [answered Yes]` [Yes], `CorrectEqn: q5 [answered No]` [Yes] | R1 | Automated (Claude) |
| A9d | `Take()` right after A9c's | no records | R1 | Automated (Claude) |
| A9e | `Start(null)`, `Start("")`, then `Start("Local\CorrectEqnNoSuchEvent-" + a new GUID)`; then set the event and `Ask("q6")`, `Take()` | `ArgumentNullException`, then `ArgumentException` (exact types), then `WaitHandleCannotBeOpenedException`; `Ask` returns true and records `CorrectEqn: q6 [answered Yes]` [Yes] (recording and the event are as before the failed calls) | 3.1 | Automated (Claude) |
| A9f | `ShowError("x\ty")`, `Stop()`, then `Take()` | `CorrectEqn: x\ty` (the tab kept) [empty]: records stay after `Stop` | 3.1 | Automated (Claude) |
| A9g | `Start(<the event's name>)`, `ShowInformation("k1")`; create a second auto-reset event, unset, and `Start(<its name>)`; set the first event, `Ask("q7")`; set the second event, `Ask("q8")`; `Take()`, then `Stop()` | `Ask` returns false, then true; `CorrectEqn: k1` [empty], `CorrectEqn: q7 [answered No]` [Yes], `CorrectEqn: q8 [answered Yes]` [Yes]: a second `Start` replaces the event and keeps the records | 3.1 | Automated (Claude) |

The script calls no `Messages` method while recording is off (A9g starts recording again before its first call). That
`Messages` shows real boxes again after `Stop` is checked by review only.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A10 | `Test-MessageRecorder.ps1 -Configuration Release` after the normal build (without `EnableTestAutomation`) | exits with code 1; the output contains `-p:EnableTestAutomation=true` and no `PASS: ` or `FAIL: ` line | R7 | Automated (Claude) |

The recorder's format and answers are covered through A2 by existing Word-check expectations:
`Test-PasteLatex.ps1` A15 (a message with blank lines, ` /  / `), A38 (`TakeDefaults` = `No`), the accepted
corrections (`AnswerYesNext` with a question in Word), `Test-EditorRestore.ps1` (`AnswerYesNext` with a question in
the PowerShell copy) and `Test-PageReferences.ps1` P7 (an error in the PowerShell copy).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

A2–A10 are run (A8 reviewed) by Claude. A2 and A3 need Word closed (Claude runs them only after the human confirms) and a Release
build with `-p:EnableTestAutomation=true`, rebuilt without it afterwards, then `Test-TestAutomation.ps1 -Expect
Absent`. A9 and the `-Expect Present` half of A4 also run against that test-automation build; A10 and the
`-Expect Absent` half of A4 against the normal build. Codex does not run them.

Runs that may take the keyboard focus are announced first: before each run of `Test-ConversionHarness.ps1` (in the
validation commands above and in A7) and of `Test-EditorWindow.ps1` (in the validation commands and A5), and before
the Word checks of A2 and A3, Claude asks the human for a standing task not to type (and, for Word, not to start
Word) until it reports the run finished, waits for Wilco, and reports the end. Codex does not run these two scripts
either; it runs the rest of the validation commands it can.

## 9. Open questions

-
