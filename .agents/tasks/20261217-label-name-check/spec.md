# Check the bookmark name of each label before the "label already used" test

- Status: Approved
- Task ID: 20261217-label-name-check
- Branch: agents/label-name-check

---

## 1. Objective

Before inserting an equation, `LatexSelectionConverter.Convert` refuses labels that already have a bookmark
(`CorrectEqn/LatexSelectionConverter.cs:98`). It calls `EquationLabels.TryGetBookmarkName(label, out var name)` and
ignores the result, then passes `name` to `Bookmarks.Exists`. The result is always true today: `EquationLabels.Of`
returns only labels that `LabelOf` decoded, and `LabelOf` returns a label only when `TryGetBookmarkName` gives it back
its bookmark name (`CorrectEqn.Core/EquationReference.cs:137`). But a reader cannot see that, and if the two ever
diverged, `Bookmarks.Exists(null)` would fail with a COM error far from the cause. Success: the code states and checks
the guarantee, and conversions behave as before.

## 2. Requirements

- R1: The converter uses the result of `TryGetBookmarkName`. When it is false, the conversion stops before any change
  to the document with an `InvalidOperationException` whose message names the label and says that
  `EquationLabels.Of` returned a label without a bookmark name (3.2).
- R2: A Core test pins the guarantee: every label `EquationLabels.Of` returns has a bookmark name, including a label
  at the length limit (36 encoded characters).
- R3: No other behavior change.

## 3. Design

### 3.1 Public API

None.

### 3.2 Behavioral contract

- The new failure is an internal error, not a user mistake: it goes to the existing `catch (Exception)` of `Convert`,
  which logs it (Debug) and shows the unexpected-error message (`Messages.Unexpected`) after `ReportInsertionFailure`.
  Nothing has been inserted yet (`insertion` is null), so no rollback happens. No new user-facing string.
- It is not a refusal like `LabelTooLong` of the reference path: a too-long label in an equation is already rejected by
  the parser (`LatexErrorKind.LabelTooLong`, `LatexParser.Numbering.cs:56`) before this loop runs.

### 3.3 Structure

- `CorrectEqn/LatexSelectionConverter.cs`, the label loop:
  ```csharp
  foreach (var label in EquationLabels.Of(paragraph))
  {
      // EquationLabels.Of returns only labels whose bookmark name LabelOf has checked.
      if (!EquationLabels.TryGetBookmarkName(label, out var name))
          throw new InvalidOperationException($"EquationLabels.Of returned a label without a bookmark name: {label}");
      if (!range.Document.Bookmarks.Exists(name)) continue;
      ...unchanged
  }
  ```
- `CorrectEqn.Core.Tests/EquationReferenceTests.cs`: one new test (A2).
- README changes: none.

## 4. Constraints

- Do not modify: Core sources, other add-in files, the debug log calls, user-facing strings.
- Code and comments in English.
- `tools/Test-DebugLog.ps1` passes for both configurations.
- Existing tests whose expectations change: none.

## 5. Non-goals

- No change to `EquationLabels` (no new API returning bookmark names with labels).
- No change to the reference path or to `AddLabel` (both already use the result).

## 6. Implementation freedom

- The test's name and how it builds its inputs (converted LaTeX through the test file's `Convert` helper).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Code of the label loop | Uses the result as in 3.3 | R1 | Review |
| A2 | Core test: convert `\begin{align}a\label{eq:a}\\b\label{X.y-z_1}\\c\label{<L>}\end{align}` where `<L>` is a label of exactly 36 encoded characters (e.g. 36 lowercase letters); for each label of `EquationLabels.Of` | `TryGetBookmarkName` returns true and a name equal (ignoring case) to the `w:name` of the bookmark it came from; `Of` returns the three labels in order | R2 | Automated |
| A3 | `tools/Test-StoryConversions.ps1 -Configuration Release` (its `LabelTaken` case refuses a label already used) and `tools/Test-LabelAddition.ps1 -Configuration Release` | 0 failed | R3 | Automated (Claude, Word closed) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
```

The change is a few lines; Claude implements it directly (CLAUDE.md: Claude may write code when that gives a better
result). A3 runs with Word closed.

## 9. Open questions

- None.
