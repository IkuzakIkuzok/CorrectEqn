# Write a diagnostic log in Debug builds

- Status: Approved
- Task ID: 20261211-debug-log
- Branch: agents/debug-log

---

## 1. Objective

The M3 failure of 20261211-caret-after-conversion ("値が有効範囲を超えています") could only be located by calling the
add-in's private methods one by one through reflection against a copy of the document. A Debug build should instead
write a log that shows where an exception was thrown and the document positions the conversion worked with, so a
failure seen in Word can be diagnosed from the log alone. Release builds must behave exactly as before.

## 2. Requirements

- R1: A Debug build (`-p:Configuration=Debug`) appends diagnostic lines to a log file (3.2).
- R2: A Release build writes no log, creates no file or folder, and its behavior and messages are unchanged.
  The log calls are removed at compile time, including the evaluation of their arguments.
- R3: Every exception the add-in catches is logged with its full text (`Exception.ToString()`: type, message, stack
  trace, inner exceptions), including the ones that are deliberately ignored today.
- R4: Each conversion logs the positions it works with (3.3), enough to tell which step went wrong.
- R5: Logging never changes the outcome: a failure to write the log is ignored, and nothing is shown to the user.
- R6: Several Word processes may write at the same time without losing the ability to log in any of them.
- R7: Logging must not add failure points. Log messages are built from values the code already holds wherever
  possible; a value that needs a COM call only for the log is read inside the guarded message function (3.1), so a
  COM exception from it is caught by `DebugLog` and never reaches the conversion.
- R8: The log is local only. Nothing in the add-in sends, uploads or copies it anywhere.
- R9: Of the document's content, only the LaTeX text of the range being converted is logged. No surrounding text,
  paragraph text, `WordOpenXML`, document name or path is logged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 API

```csharp
// CorrectEqn/DebugLog.cs
internal static class DebugLog
{
    // The message is built inside DebugLog's guard: an exception from building it (for example from a COM
    // property read only for the log) is caught there and only noted as "(message failed: <type>)".
    [Conditional("DEBUG")] internal static void Write(Func<string> message);
    // The first entry of a conversion; the only entry that may rotate the file (3.2).
    [Conditional("DEBUG")] internal static void WriteConversionStart(Func<string> message);
    // where: a short fixed name of the catch site, e.g. "Convert", "Rollback", "TryMoveCaret".
    [Conditional("DEBUG")] internal static void Exception(string where, Exception exception);
}
```

- Call sites pass a lambda: `DebugLog.Write(() => $"inserted {start}-{end}")`. `[Conditional]` removes the call and
  the lambda in Release.
- Prefer locals already computed for the logic. COM reads only for the values in 3.3 that the code does not hold
  otherwise (for example `OMath.Type`, the final selection, field ranges), and only inside the lambda.

### 3.2 File

- Path: `%LOCALAPPDATA%\CorrectEqn\debug.log` (the folder `install.cmd` already uses; created when missing).
- UTF-8 without BOM, CRLF. One entry per call:
  `2026-12-11T14:03:12.345+09:00 [pid 1234] <message>`; an exception entry is
  `... [pid 1234] Exception in <where>:` followed by `exception.ToString()` on the next lines.
- Each call opens the file for append with `FileShare.ReadWrite | FileShare.Delete`, writes, and closes it.
- Size limit: only the first entry of a conversion (`DebugLog.WriteConversionStart`) checks the size. When the file is
  larger than 1 MiB then, it is moved to `debug.log.old` (replacing it), and the entry goes to a new `debug.log`.
  Other entries never rotate, so one conversion's entries stay in one file and the file may grow somewhat past
  1 MiB. A failed move is ignored (the entry is still appended). (Amended with the human's approval on 2026-12-11.)
- Any exception inside `DebugLog` is caught and ignored (R5).

### 3.3 What is logged

| Where | Entry |
|-------|-------|
| `LatexSelectionConverter.Convert` start | Selection start/end and story type |
| After the range is resolved | Range start/end, its text (the LaTeX), how it was found (selection / caret) |
| `ReadEquation` | Mode (inline / display) and whether approximation was offered and accepted |
| `InsertionState` constructor | start, end, story type, story length, paragraph count |
| After `InsertXML` + `RemoveExtraParagraphMark` | Story length, paragraph count, the inserted range |
| `PlaceCaretAfterEquation` | Number of OMaths in the inserted range, the chosen OMath's range and `Type`, the branch taken (inline / next paragraph / added paragraph), and the final selection start/end |
| `InsertReference` | Bookmark name, style, field code/result ranges, caret position |
| `Rollback` | Whether an undo was done |
| Every early return of `Convert` that refuses without an exception (macro file not usable, no math at the caret, selection not plain text, label too long, undefined reference, label already used) | `Refused: <reason>` with the label where there is one (amended with the human's approval on 2026-12-11, found in M2) |
| Every `catch` in the add-in (`EquationLabelView`, `HelpCommand`, `LatexSelectionConverter`, `MacroFile`, `UiStrings`, `UpdateCommand`) | `DebugLog.Exception(<where>, exception)` |

The LaTeX text of the range being converted is written to the log; nothing else of the document's content (R9).
It is written on one line: paragraph marks (\r, \n) as `¶`, line breaks (\v) as `↵`, tabs as `→`, other control
characters as `U+XXXX` (amended with the human's approval on 2026-12-11, after a multi-paragraph `align` split the log).
The log stays on the user's PC (R8).

### 3.4 Structure

- Project: `CorrectEqn` (add-in) only. New file `CorrectEqn/DebugLog.cs` (added to `CorrectEqn.csproj`).
- `docs/DEVELOPMENT.md`: a short section "Diagnostic log": build with `-p:Configuration=Debug`, the log path, that
  a Debug build registers `bin\Debug\CorrectEqn.vsto` (build Release again to switch back), and that Release builds
  never log. Add `DebugLog.cs` to the file table.
  State plainly that the log contains the LaTeX of converted ranges, so formulas of unpublished work can end up in
  it; that the add-in never sends it anywhere; and that it should be checked before sharing (for example in an
  issue) and deleted when no longer needed. README is not changed (Debug builds only).

## 4. Constraints

- Compatibility: Release output unchanged in behavior (R2). No change to messages, document changes or settings.
- Dependencies: none added (BCL `System.Diagnostics.ConditionalAttribute`, `System.IO`).
- Design rules (docs/DEVELOPMENT.md):
  - Code and comments in English; log text in English. No new `UiStrings`.
  - The add-in writes nothing to the document; logging only reads positions already in hand or cheap COM properties.
  - Do not change Word application-wide settings.
  - Do not edit generated files.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes. Keep CRLF and file encodings.

## 5. Non-goals

- No logging in Release builds, no setting or registry switch to turn logging on in Release.
- No logging in `CorrectEqn.Core` or `CorrectEqn.Update` (their exceptions are logged where the add-in catches them).
- No log viewer, upload, or ribbon button.
- No change to how errors are handled or shown.
- No sending or uploading of the log, and no README change.

## 6. Implementation freedom

- Exact wording of the trace messages (they must contain the values in 3.3); `where` names.
- Helpers for formatting ranges.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Release build: search `CorrectEqn/bin/Release/CorrectEqn.dll` call sites with reflection/IL (`tools/Test-DebugLog.ps1`, kept in the repository at the human's request): no method outside `DebugLog` calls `DebugLog.Write` / `WriteConversionStart` / `Exception` | No calls | R2 | Automated (script) |
| A2 | Debug build: same script | Calls present | R1 | Automated (script) |
| M1 | Debug build in Word: convert `see $x^2$ here` | `debug.log` has the start, range, mode, insertion and caret entries for this conversion, each with timestamp and pid | R1, R4 | Manual |
| M2 | Debug build: convert an unsupported command (error message as usual) and a `\ref` to an undefined label | Usual messages; log has the conversion entries (no exception entry for an expected conversion error is required) | R4 | Manual |
| M3 | Debug build: make the log file read-only, convert | Conversion works as usual, no extra message | R5 | Manual |
| M4 | Debug build: two Word processes (`winword /x`), convert in both | Both conversions are in the log | R6 | Manual |
| M5 | Release build: convert, check `%LOCALAPPDATA%\CorrectEqn` | No `debug.log` (folder absent or unchanged) | R2 | Manual |
| M7 | Debug build: after M1 and M2, read `debug.log` | Apart from the converted LaTeX (`$x^2$`, the unsupported command, the `\ref{…}`), no document text appears (`see`, `here` absent) | R9 | Manual |
| A3 | Review: every `DebugLog.Write` argument is a lambda; COM reads in it are only for 3.3 values; no network API in `DebugLog` | Holds | R7, R8 | Review (Claude) |
| M6 | Rotation: Claude fills `debug.log` past 1 MiB, then one conversion in the Debug build | `debug.log.old` holds the old content; `debug.log` is small and holds the new entries | 3.2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

The last MSBuild run decides which build Word loads; for M5 build Release last. M1–M6 are checked by the human in
Word, with Claude preparing builds and files.

## 9. Open questions

(none; Q1 %LOCALAPPDATA%\CorrectEqn\debug.log, Q2 exceptions and conversion trace, Q3 LaTeX included, all approved with the additions R7–R9)
