# Content controls: refusals, the caret, the Labels window and controls covered by the selection

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261231-content-controls
- Branch: agents/content-controls

---

## 1. Objective

Four issues found while following up the exploratory test of 2026-12-29 (internal investigation
`artifacts/investigations/20261229-d2a-content-controls/report.md`), probed again for this task
(`docs/WORD-BEHAVIOR.md` "Content controls"; `probes/controls.ps1`, results `probes/result-main.txt` and
`probes/result-main-extra.txt` on main e5e6139; `probes/result-prototype.txt` and `probes/result-prototype-extra.txt`
on a first prototype, `probes/result-prototype-2.txt` and `result-prototype-3.txt` on a second one that left covered
controls to Word, and `probes/result-prototype-4.txt` on the final prototype `probes/prototype.diff.txt`, which adds
the Track Changes rule of 3.2; `probes/result-main-3.txt` and `result-prototype-3b.txt` compare Track Changes on main
and the second prototype):

- Issue #65: where Word allows no equation (plain text, combo box, date controls, locked contents, a group control,
  comments-only and read-only protection), conversion, Paste LaTeX and the editor's Insert / Replace show
  "An unexpected error occurred during conversion." and Word's own text. The document is unchanged.
- Issue #66: with the caret in `$x+1$` and nothing selected, conversion finds nothing whenever the caret's paragraph
  holds a content control.
- Issue #67: the Labels window lists no row for a numbered equation in a content control.
- Issue #68: converting a range that holds a content control's start and end (a paragraph whose text is in a control,
  a paste over a control with its ends, the editor's replacement of a numbered equation whose paragraph is in a
  control) removes the control without a word.

Success: Word's refusals are reported as refusals; the caret finds the LaTeX; the Labels window lists the row; a
selection covering a control converts into the control or is refused, and never removes it.

Earlier specs: `20261218-comment-card-refusal` lists comments-only and read-only protection among its Non-goals
("Other kinds of restricted editing (tracked changes only, comments only, no changes) and Mark as Final: their
behaviour is not changed here."); this task gives them the refusal message of R1 (tracked-changes-only protection and
Mark as Final are not probed and stay as they are).

Earlier specs list these issues as non-goals; this task resolves them:
- `20261229-section-break`, §5 Non-goals, the item "Issue #61 (a space selected with the LaTeX is deleted) and issues
  #65–#68 (content controls).": the #65–#68 part (the #61 part was resolved in `20261230-selected-space`);
- `20261230-display-spaces`, §5 Non-goals, the item "Content controls (#65–#68) and other open issues. …": the
  content-control part only;
- `20261230-field-code-selection`, §5 Non-goals, the item "Issue #80 and the content-control issues (#65–#68).": the
  #65–#68 part;
- `20261231-script-letter-number`, §5 Non-goals, the item "Issues #34, #44, #62, #64–#68.": #65–#68 only.

## 2. Requirements

- R1 (#65): when Word refuses the add-in's insertion with 0x800A1801, 0x800A17EC or 0x800A11FD, conversion, Paste
  LaTeX and the editor's Insert / Replace show the message `InsertionRefused` (3.2) instead of the unexpected-error
  message, and the document is left as it was.
- R2 (#66): at the caret, the start and end of a content control count as a boundary, like a field or an equation:
  LaTeX between them, or on either side of them, is found as without the control. LaTeX that a boundary cuts in two
  is not found.
- R3 (#67): the Labels window lists a numbered equation whose `OMath` holds, besides its equation array, only text
  functions made of content control boundaries.
- R4 (#68): a range that holds both ends of a content control and, besides the control, at most the paragraph's
  mark ("covered control", 3.2) is never converted by removing the control: the result goes into the control, or the
  conversion is refused (3.2), and the document is left as it was.
- R5: a display equation is never placed alone in a control that holds only its paragraph, unless it
  replaces a display equation that control already holds (3.2, Q1).
- R6: the user guide says where content controls accept conversion (3.3).
- R8: with Track Changes on, a covered control is refused before any change (3.2), so that Reject All and Accept All
  never meet a tracked replacement of a control's whole contents made through a covered range.
- R7: everything else is unchanged; the existing tests and Word checks keep their expectations apart from those
  listed in section 4.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None (the add-in has no public API). New string-table entries (3.2) and one new internal exception type:

```csharp
// CorrectEqn/Conversion/InsertionRefusedException.cs
// Word refuses the insertion at this place; Message is the text shown to the user.
internal sealed class InsertionRefusedException(string message, Exception? inner = null) : Exception(message, inner);
```

(The add-in project has no nullable context (`CorrectEqn.csproj` sets no `Nullable`): either start the file with
`#nullable enable`, as `Conversion/EditorConditions.cs` does, or write `Exception inner = null`. `Exception?` in a
file without it is warning CS8632, an error under `-warnaserror`.)

### 3.2 Behavioral contract

**Messages** (new `UiStrings` entries, shown by the existing `Messages.ShowError` path in a message box captioned
`CorrectEqn`; the Word checks' message recorder records them as `CorrectEqn: ` + text):

| Entry | English | Japanese |
|---|---|---|
| `InsertionRefused` | `Word does not allow inserting here: the place is in a content control that does not accept it, or editing of the document is restricted.` | `Word がこの場所への挿入を許可していません。受け付けないコンテンツ コントロールの中か、編集が制限された文書です。` |
| `CoveredControlTracked` | `A range that covers a whole content control cannot be converted while Track Changes is on. Turn Track Changes off and try again.` | `変更履歴の記録中は、コンテンツ コントロール全体を囲む範囲を変換できません。変更履歴の記録をオフにしてから、もう一度実行してください。` |
| `DisplayInContentControl` | `A display equation cannot be placed in a content control that holds only its paragraph: Word reads it as an inline equation when the document is opened again. Remove the content control, or write the LaTeX as an inline equation.` | `段落 1 つだけを囲むコンテンツ コントロールの中には、別行立て数式を置けません。Word は文書を開き直したときにインライン数式として読み込みます。コンテンツ コントロールを削除するか、インライン数式として書いてください。` |

**Word's refusals (R1).** `InsertionState.Insert`, `InsertReference` and `InsertLogo` catch a `COMException` whose
`ErrorCode` is 0x800A1801, 0x800A17EC or 0x800A11FD, raised by any Word call they make, and throw
`InsertionRefusedException(UiStrings.Current.InsertionRefused, exception)`. `LatexSelectionConverter.ConvertOrPaste`
catches `InsertionRefusedException` before its general `Exception` handler, writes the exception to the debug log,
rolls the insertion back exactly as for any other insertion failure (`insertion?.Rollback`, which undoes only when the
document changed) and shows `exception.Message` as an error in place of the unexpected-error message (a rollback
failure's text is appended to it as for other insertion failures). Nothing else of the failure path changes. Other
exceptions, and these codes raised outside the three methods, keep the unexpected-error message.

**The caret (R2).** `ConversionTarget.FindMathAtCaret` adds, for every content control in the caret's paragraph
(`paragraph.ContentControls`, which also lists a control around the paragraph and one in a table cell of it), two
obstacles: its start mark `(Range.Start - 1, Range.Start)` and its end mark `(Range.End, Range.End + 1)`, where
`Range` is the control's `Range` (its contents). They are merged and mapped like the other obstacles. Results
(prototype): K2–K4 convert, K5, K8, K9 and E14 reach Word and are refused (R1), K7, K10, K11 still find nothing.

**The Labels window (R3).** `EquationLabelView.FindEquationArray` also skips a text function
(`wdOMathFunctionText`) whose range holds no text (`Range.Text` null or empty), is not empty, and consists only of the
start and end marks of the content controls in that range (`Range.ContentControls`, marks as above). The existing
skip for shape anchors stays. Results (prototype): L2–L5 list their rows; renaming and adding a label work (L6–L8).

**Covered controls (R4, R5).** Before the insertion of an equation (`LatexSelectionConverter.InsertEquation`) and of
a reference or a TeX logo (`InsertReferenceOrLogo`), after every existing check and before
`new InsertionState(range)` (so the insertion state, its rollback and its caret use the narrowed range), the target
range is examined. A content control is *covered* when it is in the range's `ContentControls`, its start mark is the
range's first
position (`control.Range.Start - 1 == range.Start`), its end mark is in the range (`control.Range.End + 1 <=
range.End`), and the range's text after the end mark is empty or exactly the paragraph mark `"\r"`. Only the first
covered control found in `range.ContentControls` order (the outermost) counts.

| Covered control | Result | Message |
|---|---|---|
| None | as now | — |
| Any type, the result is a display equation, and the control does not hold a display equation (`control.Range.OMaths` empty, or its first `OMath.Type` is not `wdOMathDisplay`) | refused before any change, no undo entry (Q1) | `DisplayInContentControl` |
| Track Changes on (`range.Document.TrackRevisions`), checked after the row above | refused before any change, no undo entry (Q3) | `CoveredControlTracked` |
| Otherwise (an inline equation, a reference, a TeX logo; a display equation replacing the display equation the control holds) | the target range is set to the control's contents (`control.Range.Start`, `control.Range.End`) and the insertion proceeds unchanged from there. Word decides as for a selection of the contents: a rich text control takes the result and stays with its `ID`, `Tag` and other properties; where Word refuses (plain text with an equation or a `\ref`, drop-down list, `LockContents`, …) the refusal is reported as in R1 | — or `InsertionRefused` |

Both refusals are raised as `InsertionRefusedException` with their message, so they go through the handler above.
A selection from a control's start mark to after its end mark around inline LaTeX, `\TeX` or `\ref` is first narrowed
by the existing target resolution to the source text, which is the control's contents; that range covers no control,
so it converts as on main, also with Track Changes on (B3, B16, B17; Q1, Q5 of `probes/result-prototype-4.txt`; its
Reject All result is issue #86). With Track Changes on, the covered cases are a paste over the control with its
marks and the editor's replacement of an equation whose `OMath.Range` holds the marks (Q2, Q3); a display conversion
of the control's paragraph gets `DisplayInContentControl` first (Q4).
The add-in does not look at a covered control's type or locks: a plain text control takes a TeX logo (plain letters)
as when its contents are selected (R1 of `probes/result-prototype-2.txt`). `LockContentControl` alone does not refuse:
the control is not removed, as when typing. A control that lies wholly
inside a range with other text (B12) is not covered and is removed with the LaTeX, as now.

**Later note (2027-01-01)**: In the paragraph starting "Both refusals are raised as `InsertionRefusedException`", the Reject All result of a tracked conversion of a control's whole contents (issue #86) was resolved in task 20270101-inline-control-insertion (issue #86): the deletion now stays in the control and Reject All restores it; `CoveredControlTracked` is unchanged.

### 3.3 Structure

- Project / namespace: the add-in only (`CorrectEqn/`). Core is unchanged.
- Files: `CorrectEqn/Conversion/InsertionRefusedException.cs` (new; add it to `CorrectEqn.csproj` as a one-line
  `<Compile Include="Conversion\InsertionRefusedException.cs" />` before `Conversion\InsertionState.cs`, keeping the
  file's legacy layout and its missing final newline), `InsertionState.cs`, `LatexSelectionConverter.cs`,
  `ConversionTarget.cs`, `Numbering/EquationLabelView.cs`, `UI/UiStrings.cs` (the abstract entries next to
  `UnstablePageBreak`, and both languages).
- New Word check `tools/word-checks/Test-ContentControls.ps1` (section 7), added to `docs/DEVELOPMENT.md`:
  - "Story conversion checks": a new line after the line of `Test-PageBreakParagraph.ps1`:
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-ContentControls.ps1 -Configuration Release`.
  - The file table: a new row after the row of `Test-PageBreakParagraph.ps1`, as every other Word check has:
    ``| `tools/word-checks/Test-ContentControls.ps1` | Checks conversion, paste, editor insertion and the Labels window with content controls (see Story conversion checks) |``.
- `tools/word-checks/Test-UnavailableDocuments.ps1`: section 7 (U1, U2).
- User guide, section "Where you can convert" (`docs/USAGE.md`) / 「変換できる場所」 (`docs/USAGE.ja.md`): a new
  paragraph after the paragraph that ends "use `\tag{…}` elsewhere." / 「それ以外では `\tag{…}` を使ってください。」:
  - English: "In content controls, equations can be placed only in rich text content controls whose contents can be
    edited. Elsewhere (plain text, drop-down list, date and other controls, locked contents) and in documents whose
    editing is restricted to comments or allows no changes, Word does not allow the insertion and a message says so.
    A selection that covers a whole rich text content control is converted into the control, which stays. A display
    equation cannot be placed in a content control that holds only its paragraph, because Word reads it as an inline
    equation when the document is opened again; a control over several paragraphs can hold display equations. While
    Track Changes is on, Paste LaTeX and the LaTeX Editor do not replace a selection that covers a whole content
    control."
  - Japanese: 「コンテンツ コントロールの中では、内容を編集できるリッチ テキスト コンテンツ コントロールにだけ数式を置けます。それ以外
    （プレーン テキスト、ドロップダウン リスト、日付などのコントロールや、内容の編集が禁止されたコントロール）と、編集の制限でコメントだけ、
    または変更不可が設定された文書では、Word が挿入を許可しないため、メッセージが表示されます。リッチ テキスト コンテンツ コントロール全体を
    囲む選択範囲は、コントロールの中に変換され、コントロールは残ります。段落 1 つだけを囲むコンテンツ コントロールの中には別行立て数式を置け
    ません。Word が文書を開き直したときにインライン数式として読み込むためです。複数の段落を囲むコントロールには別行立て数式を置けます。変更履歴の記録中は、「LaTeX を貼り付け」と LaTeX エディタで、コンテンツ コントロール全体を囲む選択範囲を置き換えられません。」
  (separated from the neighbouring paragraphs by blank lines; line breaks inside the paragraph as in each file: in
  `docs/USAGE.md` wrapped at about 120 characters as the paragraphs after it are, in `docs/USAGE.ja.md` one line, as
  most of its paragraphs are).
- README: no change.

## 4. Constraints

- **Compatibility:** no setting, file format or public API change. New messages only as 3.2.
- **Dependencies:** none added.
- **Do not modify:** Core (`CorrectEqn.Core/`), its tests, `tools/harness/`, other Word checks than the two named in
  3.3 and section 7, `docs/WORD-BEHAVIOR.md`, the probes and results under `.agents/tasks/`, past specs, README files.
  In the two user guides only the paragraph of 3.3; in `docs/DEVELOPMENT.md` only the line and the table row of 3.3.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-ContentControls.ps1`
  ASCII (build any non-ASCII expectation in code: U+1D465 and U+1D466 are outside the BMP, so use
  `[char]::ConvertFromUtf32(0x1D465)` as `Test-UnavailableDocuments.ps1` does, not `[char]`). `CorrectEqn.csproj` is a
  legacy VSTO project: one-line items, no final newline.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "The add-in writes nothing to the document except the converted equation, the TeX and LaTeX logos …, reference
    fields, label bookmarks …". The covered-control rule only moves where these go; it writes nothing else and does
    not add, remove or change content controls.
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, …)". The narrowed range is the same `Range` object set
    with `SetRange`; the text after the end mark is read from a `Duplicate` of it.
  - "User-facing strings live in the add-in's string table, in Japanese and English, not in Core."
  - "Code and comments are in English."
- **Diagnostic log** (from DEVELOPMENT.md, "Diagnostic log"): "Release builds never log. After changing logging calls,
  check both builds" (`tools/checks/Test-DebugLog.ps1`; 3.2 adds a debug log call in `ConvertOrPaste`, and 8.
  Validation runs both).
- **Existing tests whose expectations change:**
  - `Test-UnavailableDocuments.ps1` case `CommentsProtected`: expected "an unexpected error followed by the Word
    message"; now `CorrectEqn: ` + `InsertionRefused` (U1).
  - Every other test is unchanged: the full Core suite (6447 tests) passed against the first prototype, and every
    Word check of DEVELOPMENT.md "Story conversion checks" ran on a test automation build of it
    (`probes/suite-prototype.log`, Word 16.0.20729): all passed apart from `CommentsProtected` (which then got an
    earlier wording of `InsertionRefused`). The second prototype changes only covered controls and the wording;
    `Test-SelectedSpace.ps1` (its content control cases), `Test-PasteLatex.ps1`, `Test-TexLogo.ps1` and
    `Test-UnavailableDocuments.ps1` ran again on the second prototype with the same results. The final prototype adds
    only the Track Changes refusal for covered controls, which no existing check makes (the Track Changes checks use
    no content control: `grep` of `tools/word-checks` for `ContentControls` finds only `Test-SelectedSpace.ps1`). The Update tests, `Test-EditorTextBox.ps1`,
    `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1` and `Test-MessageRecorder.ps1` are not in that log; none of
    them calls the changed code in Word (`Test-EditorTextBox.ps1` reads `UiStrings` entries by name, none of them
    new), and 8. Validation runs them on the implementation.

## 5. Non-goals

- Re-adding a content control around a display equation (Q1 option A), or changing the content control in any way.
- Tracked-changes-only protection, and any other refusal than the three error codes.
- The Labels window's own refusals (adding or renaming a label in a protected document) and its error messages.
- A range that holds both marks of a control but has other text than the paragraph mark after the end mark (spaces,
  a second control), or anything before the start mark: the control is not covered, as now.
- A content control inside the LaTeX at the caret (K7, K10, K11 keep "No equation to convert was found at the
  cursor.").
- The message for a display conversion that selects only a control's contents (B6, "Select the whole paragraph to
  convert a display equation."): as now.
- Issue #86 (Reject All after a tracked conversion of a control's whole contents), and issues #34, #44, #62, #64.

**Later note (2026-12-31)**: In the item "Issue #86 (…), and issues #34, #44, #62, #64.", issue #44 was resolved and the inputs listed in issue #62 read back, in task 20261231-writer-roundtrip-gaps (issues #44 and #62); the inputs listed in its §5 Non-goals still do not.

**Later note (2027-01-01)**: In the item "Issue #86 (…), and issues #34, #44, #62, #64.", issue #34 was resolved in task 20270101-amsmath-dots (issue #34).

**Later note (2027-01-01)**: In the item "Issue #86 (…), and issues #34, #44, #62, #64.", issue #86 was resolved in task 20270101-inline-control-insertion (issue #86).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Naming and placement of private helpers (finding the covered control, the marks of a control, the error-code list).
- How the three insertion methods share the error mapping.
- The structure of `Test-ContentControls.ps1` (helpers, how cases are listed), within section 7.

## 7. Acceptance criteria

> Expected values are copied from `probes/result-prototype.txt` and `probes/result-prototype-extra.txt` (first
> prototype; E15–E19, F1–F3 are in the extra file), and for C21, C37–C41, C26's field count (R3) and the undo checks from
> `probes/result-prototype-2.txt` (second prototype, which also repeats B1, B8–B10, B13, B15, E4, E15, E16, E18, F1, F2
> with the same results apart from B2 and the wording), for C42–C45 from `probes/result-prototype-4.txt` (final
> prototype, which repeats B3, B8, B10 and R1 with the same results), for C46–C48 and U2's order from
> `probes/result-prototype-5.txt` (final prototype, V1–V9) and, where stated, `probes/result-main.txt` and `probes/result-main-extra.txt`
> (main); the probe case is named in each row. Positions are document positions in the main story; a control's
> positions are those of its `Range` (its contents) after it is added (`see $x+1$ here` with a control around
> `$x+1$`: start mark 4, contents 5–10, end mark 10).

### Word check `tools/word-checks/Test-ContentControls.ps1` (Automated, Codex)

The script follows `Test-FieldCodeSelection.ps1`: `param([ValidateSet('Debug','Release')] $Configuration = 'Release',
[string[]] $Case = @())`, dot-sources the harness, sets English messages with `UiStrings.UseForTests(false)` (by
reflection, as that script does), runs each case in a new document (`Documents.Add()`, closed with
`Close-HarnessDocument` in `finally`), prints `== <id>` and a `FAIL:` line per failed check, ends with
`== <n> cases, <f> failures` and exits 1 on any failure. Setup:

- *Add control* `(type, range[, LockContents][, LockContentControl])`: `$doc.ContentControls.Add(type, range)`, then
  the locks. A combo box (3) or drop-down list (4) gets one list entry (`DropdownListEntries.Add('item')`) before the locks. A group
  control (7) is added by selecting `Paragraphs(1).Range` (with its mark; in every group case here) and calling
  `$HarnessWord.Selection.Range.ContentControls.Add(7)` (`ContentControls.Add(7, range)` fails, G1/G2); for
  `see $x+1$ here` the group's `Range` is 1–15.
- *Around its paragraph* (a rich text control, C7–C9, C27, C28, C43): `Paragraphs(1).Range`, with its mark, passed
  to *Add control* (as the probes L2, B8 and Q3 do).
- *Convert R* / *paste T on R*: `Invoke-Conversion R` / `Invoke-Paste R T`; the messages are those the call returns.
- *Caret in*: the position of the first character of the found text plus one.
- *Numbered equation*: an empty document, `Range(0,0)` selected, `LatexSelectionConverter.InsertFromEditor` (by
  reflection, as `Test-EditorReadBack.ps1` does) with `\begin{equation}a\label{a}\end{equation}` (or the `align` of L5),
  `replacing` false, `EditorConditions(true, LatexMacros.Empty)`.
- *conditions* (C16, C27, C28, C43, C47): with the target range selected,
  `EditorConditions(ConversionTarget.CoversWholeParagraphs(Selection.Range.Duplicate), LatexMacros.Empty)` (by
  reflection, as `Test-EditorReadBack.ps1` and the probe's `Editor-Range` do).
- *Unchanged*: `Content.Text`, `OMaths.Count` and each control's type, `Range.Start`, `Range.End` equal what they were
  before the operation.
- *Refused with M*: exactly one message, `CorrectEqn: ` + M (English strings), and *Unchanged*.

Each row checks every value it lists.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | `see $x+1$ here`, rich text control around `$x+1$` (5–10); `Invoke-Conversion` at a caret in `x+1` (K2) | no message; one inline `OMath` (`Type` 1) at 5–9 whose `Range.ParentContentControl` is the control; one control, rich text, at 5–9; `Content.Text` = `see ` + U+1D465 + `+1 here` + CR | R2 | Automated |
| C2 | `name see $x+1$ here`, plain text control around `name` (1–5); caret in `x+1` (K3) | no message; one inline `OMath` at 11–15; the control still plain text at 1–5 with text `name` | R2 | Automated |
| C3 | `see $x+1$ here name`, rich text control around `name`; caret in `x+1` (K4) | no message; one inline `OMath` at 4–8; the control at 15–19 with text `name` | R2 | Automated |
| C4 | `see $x+1$ here`, group control around the paragraph's text; caret in `x+1` (K5) | Refused with `InsertionRefused` | R1, R2 | Automated |
| C5 | `see $x+1$ here`, rich text control around `+1$ he` (7–13); caret in `x+1` (K7) | Refused with `No equation to convert was found at the cursor.` | R2 | Automated |
| C6 | `see \ref{a} here` (no label `a`), rich text control around `see`; caret in `ref` (K12) | Refused with `Label not found: a` (main: `No equation to convert was found at the cursor.`) | R2 | Automated |
| C7 | Numbered equation; rich text control around its paragraph (L2); separately around `OMaths(1).Range` (L3); a group control around the paragraph (L4) | `EquationLabelView.ReadRows(Paragraphs(1).Range)` returns 1 row in each (main: 0) | R3 | Automated |
| C8 | `\begin{align}a\label{a}\\b\label{b}\end{align}` inserted as the numbered equation; rich text control around its paragraph (L5) | `ReadRows` returns 2 rows | R3 | Automated |
| C9 | Numbered equation; rich text control around its paragraph, with `LockContents` (L8); `EquationLabelView.RenameLabel(app, row, "b")` on the one row | returns null; bookmarks are exactly `CEq_b`; one control | R3 | Automated |
| C10 | `see $x+1$ here`, plain text control around `$x+1$`; `Invoke-Conversion` on the control's `Range` (E1) | Refused with `InsertionRefused` | R1 | Automated |
| C11 | `see $x+1$ here`, rich text control with `LockContents` around `$x+1$`; convert its `Range` (E2) | Refused with `InsertionRefused` | R1 | Automated |
| C12 | `see $x+1$ here`, group control around the paragraph's text; convert the range of `$x+1$` (E3) | Refused with `InsertionRefused` | R1 | Automated |
| C13 | Numbered equation, then `see \ref{a} here` inserted at the end of the last paragraph (`Range(e, e).InsertAfter`, `e` = `Content.End - 1`); plain text control around `\ref{a}`; convert its `Range` (E19) | Refused with `InsertionRefused` | R1 | Automated |
| C14 | `see  here`, plain text control at 4–4 (placeholder text); `Invoke-Paste` of `$x$` on its `Range` (E8) | Refused with `InsertionRefused` | R1 | Automated |
| C15 | Same with a rich text control with `LockContents` (E9) | Refused with `InsertionRefused` | R1 | Automated |
| C16 | Same as C14 with `InsertFromEditor(app, "$x$", false, conditions)` on the control's `Range` selected (E10) | returns false; Refused with `InsertionRefused` | R1 | Automated |
| C17 | `see $x+1$ here`, date control (6) around `$x+1$`; convert its `Range` (E11); separately a combo box (3) with one list entry (E12) | Refused with `InsertionRefused` in each | R1 | Automated |
| C18 | `see $x+1$ here`, plain text control around `$x+1$`; caret in `x+1` (E14) | Refused with `InsertionRefused` | R1, R2 | Automated |
| C19 | `see \TeX here`, plain text control around `\TeX`; convert its `Range` (E13) | no message; `Content.Text` = `see TEX here` + CR; the control at 5–8 | R7 | Automated |
| C20 | `x+1`, rich text control around `x+1`; convert `Paragraphs(1).Range` (B1); separately with a second paragraph `next` (B13); in the first, then `$doc.Undo(1)` (R11) | Refused with `DisplayInContentControl` (main: converted, control removed); after the undo no control (no undo entry left by the refusal) | R4, R5 | Automated |
| C21 | `x+1`, plain text control around `x+1`; convert `Paragraphs(1).Range` (B2, prototype 2), then `$doc.Undo(1)` (R9) | Refused with `DisplayInContentControl` (main: converted, control removed); after the undo no control (the undo takes back the setup's `ContentControls.Add`: the refusal left no undo entry) | R4, R5 | Automated |
| C22 | `x+1`, rich text control with `LockContentControl` around `x+1`; convert `Paragraphs(1).Range` (E4) | Refused with `DisplayInContentControl` | R4, R5 | Automated |
| C23 | `see $x+1$ here`, rich text control around `$x+1$`; convert from its start mark to after its end mark (B3) | no message; one inline `OMath` at 5–9 in the control; the control at 5–9 (as main) | R4 | Automated |
| C24 | `see x+1 here`, rich text control around `x+1` (5–8); `Invoke-Paste` of `$y$` on 4–9 (B10) | no message; one inline `OMath` at 5–7 whose parent control is the control; the control at 5–7 (main: control removed) | R4 | Automated |
| C25 | `see \TeX here`, rich text control around `\TeX`; convert from its start mark to after its end mark (B16) | no message; `Content.Text` = `see TEX here` + CR; the control at 5–8 | R4 | Automated |
| C26 | Numbered equation, then `see \ref{a} here` inserted as in C13; rich text control around `\ref{a}`; convert from its start mark to after its end mark (B17; field count: R3 of prototype 2) | no message; one control whose `Range.Text` is `1` and whose `Range.Fields.Count` is 1 | R4 | Automated |
| C27 | Numbered equation; rich text control around its paragraph; `InsertFromEditor(app, "\begin{equation}b\label{a}\end{equation}", true, conditions)` with `OMaths(1).Range` selected (B8) | returns true; no message; one `OMath`, `Type` 0; one control at 1–36 (main: control removed) | R4 | Automated |
| C28 | Same with the control's `LockContents` set (B9), then `$doc.Undo(1)` (R12) | returns false; Refused with `InsertionRefused` (main: replaced, control removed); after the undo the control's `LockContents` is false (the undo takes back the setup) | R4 | Automated |
| C29 | `see $x+1$ here`, rich text control with `LockContentControl` around `$x+1$`; convert from its start mark to after its end mark (E16) | no message; one inline `OMath` at 5–9 in the control; the control at 5–9, `LockContentControl` still true (as main) | R4 | Automated |
| C30 | `see x+1 here`, rich text control with `LockContentControl` around `x+1` (5–8); `Invoke-Paste` of `$y$` on 0–9 (E15) | Refused with `InsertionRefused` (main: unexpected error) | R1 | Automated |
| C31 | `see x+1 here`, rich text control around `x+1` (5–8), its `ID` noted; `Invoke-Paste` of `$y$` on 4–9, then `$doc.Undo(1)` (E18) | after the paste: the control at 5–7 holding the equation; after the undo: `Content.Text` = `see x+1 here` + CR, no equation, one control at 5–8 with the noted `ID` | R4 | Automated |
| C32 | `x+1 y`, rich text control around `x+1`; convert `Paragraphs(1).Range` (B12) | no message; one display `OMath`; no control (as main) | R4 | Automated |
| C33 | `before`, `x+1`, `after` as three paragraphs, one rich text control over all three texts (`Range(0, Paragraphs(3).Range.End - 1)`, as X17 does); convert `Paragraphs(2).Range`; save as .docx, close and reopen as `Test-PasteAfterMath.ps1`'s `Test-Saved` does (a new folder under the temp path, `SaveAs2([string]path, 16)`, `Close([ref]0)`, `Documents.Open([string]path)`; the reopened document closed and the file and folder deleted in `finally`) (X17) | after conversion and after reopening: one `OMath`, `Type` 0, whose parent control is the control; one control | R5, R7 | Automated |
| C34 | `body` with a footnote at 4 whose text is `see x+1 here`; rich text control (`$doc.ContentControls.Add(0, r)`, `r` the footnote's `x+1`); `Invoke-Paste` of `$y$` on a `Duplicate` of the footnote range set from the control's start mark to after its end mark (F1) | no message; the footnote's text is `see ` + U+1D466 + ` here`; one equation and one control in the footnote, the control holding the equation (main: control removed) | R4 | Automated |
| C35 | A 1×2 table; cell (1,1) text `x+1`, rich text control around it (1–4); convert 0–5, the cell's text with the control's marks (F2) | Refused with `DisplayInContentControl` (main: converted, control removed) | R4, R5 | Automated |
| C36 | A 1×2 table; cell (1,1) text `see $x+1$ here`, rich text control around `$x+1$`; caret in `x+1` (F3) | no message; one inline `OMath` at 5–9 in the control (main: `No equation to convert was found at the cursor.`) | R2 | Automated |
| C37 | `see \TeX here`, plain text control around `\TeX`; convert from its start mark to after its end mark (R1) | no message; `Content.Text` = `see TEX here` + CR; the plain text control at 5–8 | R4 | Automated |
| C38 | Numbered equation, then `see \ref{a} here` inserted as in C13; plain text control around `\ref{a}`; convert from its start mark to after its end mark (R2) | Refused with `InsertionRefused` | R1, R4 | Automated |
| C39 | `see x+1 here`, plain text control around `x+1`; `Invoke-Paste` of `$y$` from its start mark to after its end mark, then `$doc.Undo(1)` (R10) | Refused with `InsertionRefused` (main, not probed for this paste: a conversion of the same range, B15, gives the unexpected error); after the undo no control | R1, R4 | Automated |
| C40 | `see $x+1$ here`, drop-down list control (4) with one list entry around `$x+1$`; convert its `Range` (R5); separately from its start mark to after its end mark (R6) | Refused with `InsertionRefused` in each | R1, R4 | Automated |
| C41 | `see $x+1$ here`, rich text control with `LockContents` around `$x+1$`; convert from its start mark to after its end mark (R7) | Refused with `InsertionRefused` | R1, R4 | Automated |
| C42 | `see x+1 here`, rich text control around `x+1` (5–8); `TrackRevisions` true; `Invoke-Paste` of `$y$` on 4–9 (Q2) | Refused with `CoveredControlTracked`; `Revisions.Count` 0 | R8 | Automated |
| C43 | `\begin{equation}a\end{equation}` inserted as the numbered equation; rich text control around its paragraph; `TrackRevisions` true; `InsertFromEditor(app, "\begin{equation}b\end{equation}", true, conditions)` with `OMaths(1).Range` selected (Q3) | returns false; Refused with `CoveredControlTracked`; `Revisions.Count` 0 | R8 | Automated |
| C44 | `x+1`, rich text control around `x+1`; `TrackRevisions` true; convert `Paragraphs(1).Range` (Q4) | Refused with `DisplayInContentControl`; `Revisions.Count` 0 | R5, R8 | Automated |
| C45 | `see $x+1$ here`, plain text control around `$x+1$`; `TrackRevisions` true; convert from its start mark to after its end mark (Q6) | Refused with `InsertionRefused`; `Revisions.Count` 0 | R1 | Automated |
| C46 | `see x+1 here`, rich text control around `x+1` (5–8); `Invoke-Paste` of `$y$` on 4–9; then `$HarnessWord.Selection.TypeText('z')` (V1) | after the paste: `Selection` at 7–7 with the control as its `Range.ParentContentControl`; after typing: `Content.Text` = `see ` + U+1D466 + `z here` + CR, the `OMath` still at 5–7, the control at 5–8 | R4 | Automated |
| C47 | `see x+1 here`, rich text control with `LockContentControl` around `x+1`; `Invoke-Paste` of `$y$` on 4–9 (V6); separately `InsertFromEditor(app, "$y$", false, conditions)` with 4–9 selected (V7) | no message (the editor returns true); one inline `OMath` at 5–7 in the control; the control at 5–7, `LockContentControl` still true | R4 | Automated |
| C48 | The result of C24 saved as .docx (as in C33), closed and reopened (V5) | one inline `OMath` at 5–7 whose parent control is the control; one control at 5–7 | R4 | Automated |

### `Test-UnavailableDocuments.ps1` (Automated, Codex)

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| U1 | Case `CommentsProtected` (existing) | one message, exactly `CorrectEqn: ` + `InsertionRefused`; text unchanged; no equation | R1 | Automated |
| U2 | New case `ReadOnlyProtected`: `$doc.Protect(3)`, set after the target is selected as the script's other cases do (E7; V8) | the same as U1 | R1 | Automated |

### Documents (Review, Claude)

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| D1 | `docs/USAGE.md`, `docs/USAGE.ja.md`, `docs/DEVELOPMENT.md` | The paragraphs of 3.3, word for word, after the named paragraph in each guide; the line and the table row of 3.3 after those of `Test-PageBreakParagraph.ps1` in DEVELOPMENT.md; nothing else changed in the three files | R6, 3.3 | Review (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Debug
```

Word checks (Claude, Word closed, after the human's go-ahead): build with `-p:EnableTestAutomation=true`, run
`Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1`, then every script of DEVELOPMENT.md "Story
conversion checks" (27 with the new one), then rebuild the normal Release and run `Test-TestAutomation.ps1 -Expect
Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word (the other scripts read the
  MSBuild output, which Codex cannot build).
- The block holds every command of DEVELOPMENT.md "Validation" plus both `Test-DebugLog.ps1` runs.
  Claude runs the rest with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Before
  `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1` and the Word checks, Claude asks the
  human for a standing task: do not type and do not start Word until Claude reports the end.
- The Debug build registers the Debug add-in (DEVELOPMENT.md, "Diagnostic log"); the test automation build of the
  Word checks registers Release again before they run.

## 9. Open questions

- None. Decided by the human on 2026-12-31:
  - Q1 B: a display equation into a control holding only its paragraph is refused with `DisplayInContentControl`,
    rather than re-adding the control or removing it.
  - Q2 A: a covered control of any type is narrowed to its contents and Word decides.
  - Q3 A: with Track Changes on, a covered control is refused with `CoveredControlTracked`; the pre-existing Reject All
    result of a tracked conversion of a control's whole contents is issue #86.
  - The user guide's sentence on Track Changes (third review's question) names only Paste LaTeX and the LaTeX Editor
    (option A): **LaTeX → Equation** narrows a selection of LaTeX, `\TeX` or `\ref` with its control's marks to the
    control's contents first (`TrackedText.ExcludeOuterWhiteSpace` reads a mark as an empty outer position), so it is
    not covered (Q1, Q5 of `probes/result-prototype-4.txt`).
  The probes behind each are in `docs/WORD-BEHAVIOR.md` "Content controls".

**Later note (2027-01-01)**: In the item "Q3 A: … the pre-existing Reject All result of a tracked conversion of a control's whole contents is issue #86.", issue #86 was resolved in task 20270101-inline-control-insertion (issue #86); the Q3 A refusal stays.
