# Add a label to a numbered equation afterwards

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261212-label-addition
- Branch: agents/label-addition

---

## 1. Objective

A label can only be given when the equation is converted (`\label{…}` in the LaTeX). Once converted, the LaTeX is
gone, so an equation converted without a label cannot be referenced unless it is written and converted again.
After this change the Labels window also lists the numbered rows that have no label and adds a label to one of them.
The result is the same as if the label had been in the LaTeX: `\ref`/`\eqref` to it work, renumbering updates them,
and it survives saving.

Decided with the human (2026-12-12): extend the existing Labels window (not a new button); adding only (no renaming
or removing); an equation without a number cannot get a label (message). The rule for parenthesized numbers (3.2,
E8) was left to Claude by the human.

Experiments in Word (2026-12-12, Release build of `main` at 0baf21f, harness; `$CLAUDE_JOB_DIR` probes):

| ID | Experiment | Result |
|----|------------|--------|
| E1 | Bookmark of a converted `\label` on an automatic number | Covers the whole `SEQ` field: from the field's begin character (`Field.Code.Start - 1`) to just after its end character (`Field.Result.End + 1`); its `Range.Text` is the result (`1`) |
| E2 | Bookmark of a converted `\tag{B}\label{…}` / `\tag*{D}\label{…}` | Covers the tag text inside the parentheses (`𝐵`) / the text after `#` up to the row's end (`𝐷`) |
| E3 | Rows of a converted equation | The `OMath` has one top-level function of type `wdOMathFunctionEqArray` (6), also for a one-row equation. `EqArray.e(i).Range` is each row; a numbered row contains `#` followed by the number. `\[u\]` has no equation array. An `align` with `a \\ b\notag \\ c` has three rows, rows 1 and 3 numbered, each with its own `SEQ` field |
| E4 | `Document.Bookmarks.Add("CEq_…", range)` with the ranges of E1 and E2 on equations converted without labels | The bookmark text is the number (`1`, `3`, `𝐶`); converting `\eqref{…}` / `\ref{…}` to it shows `(1)`, `(3)`, `𝐶`; inserting a new numbered equation before them renumbers the references; saved and reopened, bookmarks and references are kept |
| E5 | E4's `Bookmarks.Add` inside `UndoRecord.StartCustomRecord` / `EndCustomRecord`, then `Undo(1)`, `Redo(1)` | One undo removes the bookmark, redo restores it |
| E6 | `Range.Text` of an equation row, compared with document positions | Field codes are not in `Text`, so text indexes do not match document positions |
| E7 | `x#(1)` and `x#1` built by Word (`OMaths.Add` + `BuildUp`), in the main text and in a comment | An equation array (`wdOMathFunctionEqArray`) with one row. `x#(1)` (main text): the row's functions are text (`wdOMathFunctionText`, 20) and a delimiter (`wdOMathFunctionDelim`, 5) holding `1`; the parentheses are not characters. `x#1` (comment): one text function, row text `𝑥#1` |
| E8 | `\[ y \tag{A} \]` and `\[ y \tag*{(A)} \]` converted, and both with `\label`; compared fresh and after saving and reopening | Without labels the two are identical: one text function `𝑦#(𝐴)`, the same characters, one run `y#(A)` in the XML. With labels they differ only by the bookmark: `\tag{A}` covers `𝐴`, `\tag*{(A)}` covers `(𝐴)` |

## 2. Requirements

- R1: The Labels window lists every numbered row of the equations at the cursor or in the selection, in document
  order: rows with a label as today (`(2)  eq:energy`), rows without one as `(2)  (ラベルなし)` / `(2)  (no label)`.
- R2: For a row without a label, the user can enter a label. A valid label is added as a bookmark covering the same
  range a converted `\label` would cover (E1, E2), with the name `EquationLabels.TryGetBookmarkName` gives.
  Afterwards the row shows the label, and references to it behave exactly as references to a converted `\label`.
- R3: An invalid label (rules in 3.3) is refused with a message; the document does not change and the user can
  correct the entry.
- R4: Adding a label is one undo step that removes only that bookmark. The selection does not change.
- R5: When the equations at the cursor have no numbered row, a message says so; nothing opens.
- R6: Everything else of the Labels window stays as it is (copying, Esc, the no-equation message, nothing written
  when no label is added).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 API

Core (`CorrectEqn.Core/EquationReference.cs`, class `EquationLabels`):

```csharp
// True when \ref{label} reads back as exactly this label (EquationReference.TryRead), i.e. the label can be referenced.
public static bool IsReferable(string label);   // ArgumentNullException for null
```

Add-in (`CorrectEqn/EquationLabelView.cs`), internal so that the story check harness can call them by reflection:

```csharp
internal sealed class NumberedRow
{
    internal string Number { get; }      // text of the range a label covers (Range.Text): "1", "𝐶"
    internal string? Label { get; }      // decoded CorrectEqn label, null when the row has none
    internal Word.Range NumberRange { get; } // the range a label bookmark covers (3.2)
}

internal static class EquationLabelView
{
    internal static void Show(Word.Application application);                       // existing entry point
    // Numbered rows of the equations in the range (OMaths of the range), in document order.
    internal static IReadOnlyList<NumberedRow> ReadRows(Word.Range range);
    // Adds the label to the row. Returns null on success, otherwise the message to show (nothing changed).
    internal static string? AddLabel(Word.Application application, NumberedRow row, string label);
}
```

### 3.2 Numbered rows

- Equations: the `OMaths` of the range given (the selection's range for the window). An equation has numbered rows
  only if its top-level function is a single `wdOMathFunctionEqArray`; the rows are `EqArray.e(i)`.
- A row is numbered when it contains `#`. Its number is everything after the row's last `#`. Positions are found in
  the document (for example with `Find` in the row's range, or by walking characters), never by indexing
  `Range.Text` (E6).
- The range a label covers (`NumberRange`):
  - If the number contains a field: the row counts as numbered only when that is exactly one `wdFieldSequence` field
    with code exactly ` SEQ Equation \* ARABIC `; the range is from `Field.Code.Start - 1` to `Field.Result.End + 1`
    (E1). Any other field in the number: the row is not listed.
  - A number that contains a math object (delimiter, fraction, script, …; E7 `x#(1)`): the row is not listed.
  - Otherwise, when the number is the characters `(` + text + `)` with non-empty text: that inner text (E2, `\tag`).
    An unlabeled `\tag*{(A)}` cannot be told from `\tag{A}` (E8) and is treated as `\tag{A}`: `\eqref` to the added
    label shows `(A)` and `\ref` shows `A` (a converted `\tag*{(A)}\label{…}` gives `((A))` and `(A)`).
    Otherwise the whole number (E2, `\tag*`; also a plain number Word made, E7 `x#1`). An empty number: the row is
    not listed.
- Label of a row: a bookmark whose name `EquationLabels.LabelOf` decodes and whose range lies within the row's range.
  (Bookmarks that do not decode are ignored, as today.)
- `Number` is the `Text` of `NumberRange`, as the window shows it today for labeled rows.

### 3.3 Adding a label (`AddLabel`)

Checks in this order; the first failure returns its message and changes nothing:

1. The row is in the comments story (`wdCommentsStory`): `LabelInComment`.
2. The label is empty: `EmptyLabel`.
3. `EquationLabels.IsReferable(label)` is false (for example `{`, `}`): `LabelNotReferable` with the label.
4. `EquationLabels.TryGetBookmarkName` fails (too long): `LabelTooLong` with the label (existing string).
5. `Document.Bookmarks.Exists(name)` (anywhere in the document, every story): `LabelAlreadyUsed` with the label
   (existing string).

The label is used exactly as typed: no trimming, case and spaces kept, as for `\label{…}`.
Then: `UndoRecord.StartCustomRecord(LabelUndoEntry)`, `Document.Bookmarks.Add(name, row.NumberRange)`,
`EndCustomRecord` (in `finally`). The selection is not changed. An unexpected exception: the record is closed, and
the window shows `UnexpectedError` + the exception message (as the window does today).

### 3.4 Window

- `Show`: no equations in the selection: `NoEquationAtCursor` as today. `ReadRows` empty: new message
  `NoNumberedEquation` (information icon). It replaces `NoLabelsInEquation`, which is removed.
- List: one line per row, `({Number})  {Label}` or `({Number})  {NoLabel}`. The first row is selected.
- Buttons, in this order: Copy \eqref, Copy \ref, `AddLabelButton`, Close. The copy buttons are enabled only for a
  row with a label, `AddLabelButton` only for a row without one. Enter / double-click: copy `\eqref` (as today) for a
  row with a label; open the add dialog for a row without one.
- Add dialog (modal, owned by the window): title `AddLabelTitle`, the prompt `AddLabelPrompt` with the row's
  `Number` (two lines: what is labeled, then the field name), a text box, OK and
  Cancel (Enter / Esc). OK calls `AddLabel`. On a message: show it (`MessageBox`, error icon), keep the dialog open
  with the text selected. On success: close the dialog; the list shows the row with its label, still selected; the
  window stays open, so the new label can be copied at once.

### 3.5 Strings (UiStrings, both languages)

| Key | Japanese | English |
|-----|----------|---------|
| `LabelsScreenTip` (changed) | カーソル位置の数式のラベルを表示し、ラベルのない番号にラベルを付けます | Shows the labels of the equation at the cursor and adds labels to unlabeled numbers |
| `NoNumberedEquation` (new, replaces `NoLabelsInEquation`) | 番号の付いた数式がありません。ラベルは式番号に付けます。 | The equations have no numbers. Labels are attached to equation numbers. |
| `NoLabel` | (ラベルなし) | (no label) |
| `AddLabelButton` | ラベルを付ける... | Add Label... |
| `AddLabelTitle` | CorrectEqn - ラベルの追加 | CorrectEqn - Add Label |
| `AddLabelPrompt` ({0}: the row's `Number`) | 式({0})にラベルを付けます。⏎ラベル: | Adds a label to equation ({0}).⏎Label: |
| `Ok` | OK | OK |
| `Cancel` | キャンセル | Cancel |
| `LabelUndoEntry` | ラベルを付ける | Add Label |
| `EmptyLabel` | ラベルを入力してください。 | Enter a label. |
| `LabelNotReferable` | このラベルは \ref{…} で参照できません: {0} | This label cannot be referenced with \ref{…}: {0} |
| `LabelInComment` | コメント内の数式にはラベルを付けられません。 | Labels cannot be added to equations in comments. |

### 3.6 Documentation

- README (both): the Labels paragraph says that rows without a label are listed as `(no label)` and that
  **Add Label...** adds one (same rules as `\label`; one undo removes it). Replace "Viewing labels does not change the
  document or selection" with: only **Add Label...** changes the document; the selection never changes. Also say
  that a number in parentheses is labeled inside the parentheses, as for `\tag{…}`, so for an equation converted
  with `\tag*{(A)}` the added label's `\ref` shows `A` (E8).
- docs/DEVELOPMENT.md: the design rule "The add-in writes nothing to the document except …" adds "label bookmarks
  added from the Labels window". (Claude adds the tools table row for the new check script.)

## 4. Constraints

- Compatibility: existing behavior unchanged except as stated (R1, 3.4, 3.5). No change to conversion.
- Dependencies: none new; WinForms for the dialog.
- Design rules (docs/DEVELOPMENT.md):
  - Core must not reference Office or VSTO. Label rules (`IsReferable`, encoding) live in Core.
  - Positions and ranges come from the equation's own story (`Duplicate` + `SetRange`), never from document-level
    ranges (`Document.Range`) or the first story of a type: equations may be in footnotes, text boxes, headers.
  - Code and comments in English. User-facing strings only in `UiStrings`, Japanese and English.
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`).
  - Do not change Word application-wide settings (view options, `Bookmarks.ShowHidden`, etc.).
  - Debug log: guarded `DebugLog` calls only (Release must contain none; `tools/Test-DebugLog.ps1`).
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Do not edit `tools/` or `docs/WORD-BEHAVIOR.md` (Claude maintains them).

## 5. Non-goals

- Renaming or removing labels; updating references when a label would change.
- Adding a number to an unnumbered equation.
- A list of all labels in the document, a task pane, or labels for rows of inline equations.
- Changing conversion, `\label` parsing, or the bookmark name encoding.

## 6. Implementation freedom

- Names and layout of the dialog; control sizes (compact, readable at the default UI font).
- How rows and their numbers are found in the document, within 3.2.
- Debug log lines for the add path.

## 7. Acceptance criteria

Automated checks: Core tests (A1), and `tools/Test-LabelAddition.ps1` (written by Claude before implementation;
it calls `ReadRows` and `AddLabel` by reflection in a hidden Word, as `tools/Test-StoryConversions.ps1` does).
"Unchanged" means: every story's text, the bookmark names and ranges, and REF field codes and results.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `IsReferable`: `eq:a`, `式1`, ` a b ` → true; `a{b`, `a}b`, `` (empty), a label with U+FFFC → false; null → ArgumentNullException | as stated | 3.1 | Automated (Core) |
| A2 | `\begin{equation} y \end{equation}` converted; `ReadRows` on it; `AddLabel(row, "eq:y")` | One row, Number `1`, Label null; then null returned, bookmark `CEq_eq_cy` with the same range as E1 (field begin to after field end); `ReadRows` shows Label `eq:y`; converting `\eqref{eq:y}` shows `(1)` | R1, R2 | Automated (script) |
| A3 | After A2: one undo; then redo | Undo: the bookmark is gone, every story's text unchanged, the equation still numbered; redo: the bookmark is back | R4 | Automated (script) |
| A4 | After A2 and the reference: a new numbered equation converted before it; then save as .docx and reopen | The reference shows `(2)`; after reopening the bookmark and the reference (`2`) are kept | R2 | Automated (script) |
| A5 | `\begin{align}a\label{x}\\b\notag\\c\\d\end{align}` converted; add `eq:d` to the last row | `ReadRows`: three rows (`x`, null, null); the bookmark covers only the last row's field; the second row's label stays null | R1, R2 | Automated (script) |
| A6 | `\[ w \tag{C} \]`, `\[ v \tag*{E} \]` and `\[ u \tag*{(F)} \]` converted; add `eq:w`, `eq:e`, `eq:u` | Bookmarks cover `𝐶` (inside the parentheses) and `𝐸`, the same ranges as converting `\tag{C}\label{…}` / `\tag*{E}\label{…}`, and `𝐹` inside the parentheses (E8); `\eqref{eq:w}` shows `(𝐶)`, `\ref{eq:u}` shows `𝐹` | R2, 3.2 | Automated (script) |
| A7 | `\[ u \]`, `\begin{equation*} u \end{equation*}`, inline `$u$` converted; and `\begin{aligned}…\end{aligned}` inside `\[ … \]` | `ReadRows` empty | R5 | Automated (script) |
| A8 | On A2's equation (no label yet): `""`, `a{b`, a 37-character label, `eq:m` (used by a main-text equation), `eq:f` (used in a footnote) | `EmptyLabel`, `LabelNotReferable`, `LabelTooLong`, `LabelAlreadyUsed` ×2; the document unchanged | R3 | Automated (script) |
| A9 | `\[ y \tag{A} \]` converted in a footnote, an endnote, a text box, a header, a footer; add `eq:t` in each (separate documents); `\eqref{eq:t}` in the main text | Added; the reference shows `(𝐴)`; saved and reopened, kept in the same note/box/header/footer | R2 | Automated (script) |
| A10 | `x#1` built by Word in a comment (E7); `ReadRows`, then `AddLabel(row, "eq:c")` | One row, Number `1`; `AddLabel` returns `LabelInComment`; nothing changes | 3.2, 3.3 | Automated (script) |
| A10b | `x#(1)` built by Word in the main text (E7) | `ReadRows` empty | 3.2 | Automated (script) |
| A11 | A selection over A5's and A6's equations | `ReadRows` lists all their numbered rows in document order | R1 | Automated (script) |
| A12 | Existing tests | All pass | R6 | Automated |
| M1 | Caret in a converted unlabeled `\begin{equation} y \end{equation}`; press Labels | `(1)  (ラベルなし)` selected; copy buttons disabled, "ラベルを付ける..." enabled. Press it, type `eq:y`, OK: the line becomes `(1)  eq:y`, copy buttons enabled. Press Enter: `\eqref{eq:y}` copied, window closed. Paste in a text line and convert: `(1)` | R1, R2 | Manual |
| M2 | In the add dialog: OK with an empty box; then `eq:y` again on another equation | The message; the dialog stays open with the text selected; Cancel closes it without change | R3 | Manual |
| M3 | After M1: Ctrl+Z once | The label is gone (Labels shows `(ラベルなし)` again); the equation and the rest unchanged | R4 | Manual |
| M4 | Caret in `\[ u \]` converted; caret in a paragraph without equations | The "no numbered equation" message (information); the "no equation" message (error) | R5, R6 | Manual |
| M5 | An `align` with a labeled and an unlabeled row; Enter / double-click on each | Labeled: copies `\eqref`; unlabeled: opens the add dialog | 3.4 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here; Claude runs those. M1–M5 are checked by the human in Word.

## 9. Open questions

(none)

(Amended 2026-12-12 at the human's request after the manual checks: the add dialog's title and prompt say what is
labeled, 3.4 and 3.5; ⏎ in 3.5 is a line break.)
