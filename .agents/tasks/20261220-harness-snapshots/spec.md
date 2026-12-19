# Read the Word checks' state snapshots inside Word

- Status: Approved
- Task ID: 20261220-harness-snapshots
- Branch: agents/harness-snapshots

---

## 1. Objective

The Word checks record the state of the document many times per case. Three readers make most of those object-model
calls from PowerShell, each crossing into Word's process: `Get-AllStories` and `Get-References` in
`tools/Test-StoryConversions.ps1`, `Get-Snapshot` in `tools/Test-TrackedRevisions.ps1`. A prototype ran the same reads
inside Word through the test automation entry and returned one string or array: over all cases (3372 readings) the
results were identical to the PowerShell readers, and the two scripts took 327 s and 231 s instead of 379 s and 292 s.

This task adds one generic test-automation member that runs a static method of a helper assembly inside Word, moves
the three readers into a C# helper in `tools/`, and keeps what the checks compare exactly as it is.

## 2. Requirements

- R1: `ITestAutomation` gains `Run`, which loads a helper assembly into Word's process and calls one of its public
  static methods (3.1). It exists only in `TEST_AUTOMATION` builds, like the rest of the entry.
- R2: `tools/HarnessSnapshots.cs` holds the three readers; the harness compiles it when it starts and calls them
  through `Run`.
- R3: `Get-AllStories`, `Get-References` and `Get-Snapshot` return exactly the values they return today (same keys,
  same order, same text, same `$null`s), now read by the helper; their PowerShell readers are removed.
- R4: All seven Word checks pass as before.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Add-in (`CorrectEqn/TestAutomation.cs`, inside the existing `#if TEST_AUTOMATION`)

```csharp
public interface ITestAutomation
{
    // existing members unchanged
    // Loads assemblyPath (Assembly.LoadFrom) into Word's process and calls the public static method
    // typeName.methodName with arguments; returns its result. Exceptions propagate to the caller.
    object Run(string assemblyPath, string typeName, string methodName, object[] arguments);
}
```

The name is `Run`, not `Invoke`: PowerShell cannot call a COM method named `Invoke` on a dispatch object (the
prototype failed with "does not contain a method named 'Invoke'"). `TestAutomation` implements it with
`Assembly.LoadFrom(assemblyPath).GetType(typeName, true).GetMethod(methodName, BindingFlags.Public | BindingFlags.Static)`
and `Invoke(null, arguments)`; a missing method throws `MissingMethodException` naming `typeName.methodName`.
No other add-in change. `tools/Test-TestAutomation.ps1` is unchanged (`Run` is part of the types it already checks).

### 3.2 Helper `tools/HarnessSnapshots.cs`

C# 5 (Windows PowerShell 5.1 `Add-Type`), namespace `CorrectEqnHarness`, `public static class Snapshots`, referencing
`Microsoft.Office.Interop.Word` only. Each argument arrives as `object` and is cast to the interop type. Numbers are
written with `CultureInfo.InvariantCulture`; enum values as their integer value (PowerShell's late binding gives
integers today).

| Method | Replaces | Returns |
|--------|----------|---------|
| `object[] AllStories(object document)` | `Get-AllStories` | key, text, key, text, …: for each `StoryRanges` item and its `NextStoryRange` chain, key `"<StoryType>.<index>"` (index from 1 within the chain), text `Range.Text` (may be `null`) |
| `string References(object document)` | `Get-References` | the code and result `"<Code.Text>=<Result.Text>"` of every field with `Type` 3 in every story instance (same traversal), joined with `" \| "` |
| `string TrackedSnapshot(object document)` | `Get-Snapshot` before `Format-StoryText` | `"<doc.Content.Text>\|<story.Text>\|<story.Paragraphs.Count>\|<math>\|<fields>\|<marks>\|<revisions>"` where story is `doc.Content` without footnotes, otherwise footnote 1's range expanded to its story (`wdStory`); math items `"<Type>:<Range.Text>"`, fields `"<Type>:<Code.Text>:<Result.Text>"`, marks (document bookmarks) `"<Name>:<Range.Start>-<Range.End>"`, revisions (of the story) `"<Type>:<Author>:<Date as yyyyMMddHHmm>:<Range.Start>-<Range.End>:<Range.Text>"`; each list joined with one space |

These are the PowerShell readers' current definitions (`Test-StoryConversions.ps1` `Get-AllStories`,
`Get-References`; `Test-TrackedRevisions.ps1` `Get-Story` and `Get-Snapshot`); where the table and the scripts
differ, the scripts win and the difference is reported.

### 3.3 Harness (`tools/ConversionHarness.ps1`)

- `Start-ConversionHarness`, after `UseLanguage('en')`: compile `HarnessSnapshots.cs` with `Add-Type -Path …
  -ReferencedAssemblies <location of the loaded Microsoft.Office.Interop.Word> -OutputAssembly <path>`, where
  `<path>` is `%TEMP%\CorrectEqnHarness-<new GUID "N">.dll` (a new name per run: Word keeps a loaded assembly locked).
  A compile failure is a start failure (Word is quit, as for the other checks).
- New `Invoke-InWord([string]$Method, [object[]]$Arguments)`: returns
  `$script:HarnessAutomation.Run(<path>, 'CorrectEqnHarness.Snapshots', $Method, $Arguments)`.
- `Stop-ConversionHarness`: after Word has quit, deletes the compiled DLL (best effort).

### 3.4 Scripts

- `Test-StoryConversions.ps1` `Get-AllStories($doc)`: builds the same `[ordered]` dictionary from the pairs of
  `Invoke-InWord 'AllStories' @($doc)` (keys as strings, values as returned).
- `Test-StoryConversions.ps1` `Get-References($doc)`: returns `[string](Invoke-InWord 'References' @($doc))`.
- `Test-TrackedRevisions.ps1` `Get-Snapshot($doc)`: returns
  `Format-StoryText ([string](Invoke-InWord 'TrackedSnapshot' @($doc)))`.
- The old PowerShell bodies of these three functions are removed. `Get-Story`, `Get-NoteRange` and every other
  function stay as they are (`Get-NoteRange` was measured: 24.7 s in PowerShell, 20.1 s in Word, so it stays).

### 3.5 Documentation

`docs/DEVELOPMENT.md` file table: a row for `tools/HarnessSnapshots.cs` ("State readers the Word checks run inside
Word through the test automation entry"); the `CorrectEqn/TestAutomation.cs` row mentions that it can run a helper
assembly's static method in Word.

## 4. Constraints

- Compatibility: Windows PowerShell 5.1; C# 5 in `HarnessSnapshots.cs` (no pattern matching, no `$""`, no `?.`).
- Dependencies: none new.
- Do not modify: anything besides `CorrectEqn/TestAutomation.cs`, `tools/HarnessSnapshots.cs` (new),
  `tools/ConversionHarness.ps1`, the three functions named in 3.4, and `docs/DEVELOPMENT.md`; no check's cases or
  expectations; no add-in code outside `#if TEST_AUTOMATION`.
- Conventions: keep each file's encoding and line endings (the PowerShell files and `TestAutomation.cs` are CRLF);
  code and comments in English.
- Existing checks whose expectations change: none. Prototype (same design, plus `Get-NoteRange`): all cases of both
  scripts passed, and a comparison mode that ran both readers on every call found 0 differences in 1272
  `AllStories`, 336 `References` and 1226 `TrackedSnapshot` readings.

## 5. Non-goals

- No in-Word version of `Get-NoteRange`, `Get-Story`, the scripts' inline checks, or `EquationLabelView` calls.
- No comparison mode in the committed scripts (the comparison is a validation step, A2).
- No change to the dialog watcher, the waits, or `Test-TestAutomation.ps1`.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the interop assembly's location is found.
- Helper-internal structure (shared traversal code).
- Whether the harness caches the method lookups.

## 7. Acceptance criteria

All with Word closed. "Test build" = `MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true -warnaserror -nologo -v:m`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Normal build: `Test-TestAutomation.ps1 -Configuration Release -Expect Absent`; test build: `-Expect Present` | both exit 0 | R1 | Automated (script) |
| A2 | Comparison run (Claude, not committed): copies of the two scripts in a temporary folder outside the repository, where each of the three functions also runs its old PowerShell body from `main` (10aa853) on the same document and records any difference of the result (for `Get-AllStories`: every key, value and `$null`-ness in order); run both scripts completely with the test build | 0 differences; both scripts report 0 failures | R3 | Automated (temporary copies) |
| A3 | Test build; the seven Word checks, one PowerShell process each, waiting for WINWORD to exit between scripts; then the normal build | every script exits 0, no `STRAY:`; times recorded (prototype: StoryConversions 327 s, TrackedRevisions 231 s; today 379 s, 292 s) | R4 | Automated (scripts) |
| A4 | After A3: `%TEMP%\CorrectEqnHarness-*.dll` | no file of these runs remains | 3.3 | Automated (check) |
| A5 | With the test build, call `Run` from PowerShell with a method name that does not exist (in a short script that starts the harness, calls `$script:HarnessAutomation.Run(<compiled path>, 'CorrectEqnHarness.Snapshots', 'Missing', @())`, and stops it) | the call throws; the message contains `CorrectEqnHarness.Snapshots.Missing`; no WINWORD remains | 3.1 | Automated (script) |
| A6 | Review of the diff | the three readers in C# follow the scripts' definitions in 3.2; the PowerShell bodies are gone; nothing else changed | R3, 4 | Review |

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

Then A1, A5, A2, A3, A4 (Word closed), and the normal build at the end.

## 9. Open questions

-
