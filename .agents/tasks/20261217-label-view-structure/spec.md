# Flatten EquationLabelView.ReadRows and share the dialogs' setup

- Status: Approved
- Task ID: 20261217-label-view-structure
- Branch: agents/label-view-structure

---

## 1. Objective

`EquationLabelView.ReadRows` (`CorrectEqn/EquationLabelView.cs:22`) reads every row of every equation array in one
method, four levels deep: finding the number after the last `#`, rejecting rows whose number overlaps a math object,
narrowing the number to its field or to the text inside parentheses, and finding the row's label bookmark. The two
dialogs of the file (`LabelsWindow`, `AddLabelDialog`) start with the same eight property assignments. Success: each step
of reading a row is its own method, the dialog setup is written once, and the Labels window lists, adds and copies
exactly as before.

## 2. Requirements

- R1: `ReadRows` keeps its signature and result. Its body only loops over the equations and their rows and adds each
  row that one new method reads (`if (ReadRow(...) is { } row) rows.Add(row);`); that method calls one method per step
  (3.3, D1). No helper exists only to move a condition out of a loop. Outside `ReadRows`, no method in the file nests
  deeper than two levels of loops and conditions. (Revised 2026-12-17 at the human's request: the first version set a
  two-level limit for every method, which made the implementation wrap the `if` of the row loop in `AddIfNumbered`.)
- R2: The shared dialog setup is one private static method that both dialog constructors call first (3.3, D2).
- R3: No behavior change: the same rows (number text, label, number range) in the same order, the same added bookmarks,
  messages and undo entries, and the same windows.

## 3. Design

### 3.1 Public API

None. `ReadRows`, `AddLabel`, `Show` and `NumberedRow` keep their signatures; new members are private.

### 3.2 Behavioral contract

- Exceptions: unchanged (COM exceptions propagate from `ReadRows` as now; `Show` catches them as now).
- The checks of a row run in the same order as now, and a row is left out under exactly the same conditions:
  1. no `#` in the row, or the last `#` is the row's last character;
  2. a non-text math function (`wdOMathFunctionText` excepted) of the row overlaps the range after the `#`;
  3. that range has fields and not exactly one, or its one field is not `EquationFields.IsEquationSequence`;
  4. it has no field and its text is null or empty.
  A field narrows the number to `field.Code.Start - 1` … `field.Result.End + 1`; text of more than two characters in
  `(` … `)` is narrowed by one character at each end. The label is the first bookmark inside the row's range whose
  name `EquationLabels.LabelOf` recognizes, in `rowRange.Bookmarks` order. The search for overlapping math objects may
  stop at the first one found.

### 3.3 Structure

File `CorrectEqn/EquationLabelView.cs` only.

- D1 — reading a row. `ReadRows` keeps the loop over `range.OMaths`, the single-`EqArray` check, the `OMathArgs` index
  loop (no enumerator in the interop assembly) and the final `OrderBy`; for each row it calls a private static method
  that returns the row's `NumberedRow` or `null`. That method calls, in order, one private static method per step:
  the range after the last `#` (or `null`), whether it overlaps a math object, the narrowing to the field or the
  parenthesized text (reporting whether the row is kept), and the label of the row. The existing comments ("OMathArgs
  has no enumerator…", "Use document positions: field codes are absent from Range.Text.") move with their code.
- D2 — dialog setup. `private static void SetUpDialog(Form dialog, string title, Size clientSize)` in
  `EquationLabelView` assigns, in this order: `Text`, `Font = SystemFonts.MessageBoxFont`,
  `AutoScaleMode = AutoScaleMode.Font`, `StartPosition = CenterParent`, `FormBorderStyle = FixedDialog`,
  `MinimizeBox = false`, `MaximizeBox = false`, `ShowInTaskbar = false`, `ClientSize`. `LabelsWindow` calls it with
  `UiStrings.Current.LabelsWindowTitle` and `540 × 220`; `AddLabelDialog` with `UiStrings.Current.AddLabelTitle` and
  `360 × 135`, keeping the comment `// two prompt lines` at its call. The rest of both constructors is unchanged.
- README changes: none.

## 4. Constraints

- C# as in the existing code (file-scoped namespace, `#nullable enable` in this file, `this.` qualification).
- Do not modify: any other file; `NumberedRow`, `AddLabel`, `Show`, `Copy`, the controls and layout code of both
  dialogs, and the user-facing strings.
- Design rules (docs/DEVELOPMENT.md): code and comments in English; user-facing strings stay in the string table.
- Debug log: no `DebugLog` call is added, removed or moved; `tools/Test-DebugLog.ps1` passes for both configurations.
- Existing tests whose expectations change: none; Core and Update tests and `tools/Test-LabelAddition.ps1` pass
  unchanged.

## 5. Non-goals

- No change to how a row is scanned for `#` (one `Range.Text` read per character); its cost is a separate question.
- No base class for the dialogs, no new files, no change to their layout or behavior.
- No change to the label checks of `AddLabel` (`TryGetBookmarkName` and the others) or to `LatexSelectionConverter`.

## 6. Implementation freedom

- Names of the new private methods and their parameter types (`Word.OMathArg` or its range), as long as D1's steps
  stay separate methods.
- Whether the step methods return `null`, a `bool`, or use an `out` parameter.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `tools/Test-LabelAddition.ps1 -Configuration Release` (its 10 cases call `ReadRows` and `AddLabel`: numbered and unnumbered rows, `\notag`, `\tag` / `\tag*` with and without parentheses, notes, comments, a number Word built in parentheses, labels before and after adding) | 10 cases, 0 failed | R1, R3 | Automated (script, Claude, Word closed) |
| A2 | Reading the new methods | `ReadRows` is the equation loop, the row loop and the `if` that adds a read row; no other method in `EquationLabelView.cs` nests more than two levels; each D1 step is its own method; no wrapper only for nesting | R1 | Review (Claude) |
| A3 | Search of the file for `FormBorderStyle.FixedDialog` and `SystemFonts.MessageBoxFont` | Each occurs once, in `SetUpDialog` | R2 | Automated (grep) |
| M1 | In Word with the built add-in (Japanese UI): a document with `\begin{align}a\label{eq:a}\\b\end{align}` converted; caret in it; **ラベル** (Labels) | The window shows `(1)  eq:a` and `(2)  (ラベルなし)`, titled CorrectEqn, centered on Word, no minimize/maximize buttons, not in the taskbar, same size and font as before. Select `(2)`, **ラベルを付ける...**: the dialog (two prompt lines, entry focused) adds `eq:b`; the list shows it; **\eqref をコピー** copies `\eqref{eq:b}` and closes the window | R2, R3 | Manual (human) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here. Claude runs MSBuild (Release and Debug), `tools/Test-DebugLog.ps1` for both
builds and, with Word closed, `tools/Test-LabelAddition.ps1 -Configuration Release`. M1 is checked by the human.

## 9. Open questions

- None.
