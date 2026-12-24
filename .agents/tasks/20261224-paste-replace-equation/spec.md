# Replace a selected equation with Paste LaTeX

- Status: Approved
- Task ID: 20261224-paste-replace-equation
- Branch: agents/paste-replace-equation

---

## 1. Objective

**Paste LaTeX** refuses a selected equation today (「文字列のみを選択してください。」), so replacing an equation with
LaTeX written elsewhere takes a delete and a paste, or a trip through the LaTeX editor. With this change, Paste LaTeX
with a whole equation selected replaces that equation, under the rules the LaTeX editor's **Replace** follows.
Only this kind of selection is newly accepted: a paste at a caret, over plain text, over part of an equation, or
over an equation together with other text behaves exactly as today. A selection that the person sees as the whole
equation is not refused because its range differs from the equation's internal range by a paragraph mark.

## 2. Requirements

- R1: Paste LaTeX with a whole equation selected (3.2) replaces that equation with the converted clipboard text,
  as one undo step, leaving the text and paragraph marks around it.
- R2: A whole equation is recognised however it was selected in the ways a person selects it (the handle at its
  left edge, a drag over exactly the equation, Shift+arrow keys, and, for an equation alone in its paragraph, a
  click in the left margin, a triple click or the whole paragraph or cell).
- R3: The replacement follows the editor's replacement rules: an equation with tracked changes, with a comment that
  the replacement would lose, or in a display paragraph of several equations is refused; labels are kept, a referenced
  label cannot be removed, numbers are updated; a reference or a TeX logo may replace the equation.
- R4: Every other paste (caret, plain-text selection, part of an equation, an equation with other text) behaves and
  refuses exactly as today.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

Nothing public. Internal members of the add-in (`CorrectEqn`):

```csharp
// CorrectEqn.Conversion.ConversionTarget
// The insertion target check of Paste LaTeX. Returns the refusal, or null; when the selection is a whole equation
// (3.2) it also returns that equation, and leaves the range as it is.
internal static string CheckPasteTarget(Word.Range range, out Word.OMath equation);
// The refusals for replacing an equation, shared by the editor (when it opens an equation) and Paste LaTeX, with the
// origin's messages; null when the equation may be replaced. Moved from LatexEditorCommand.ReadEquation and
// LatexEditorCommand.WouldCutComment, same checks, same order.
internal static string EquationReplacementRefusal(Word.OMath equation, LatexOrigin origin);
```

`CheckInsertionTarget(Word.Range, LatexOrigin)` stays for the other callers. New strings in `UiStrings` (both
languages, next to the editor's three):

| Member | Japanese | English |
|---|---|---|
| `PasteMultipleEquations` | 複数の数式からなる段落の数式は、貼り付けで置き換えられません。 | An equation in a paragraph of several equations cannot be replaced by pasting. |
| `PasteTrackedEquation` | 変更履歴のある数式は、貼り付けで置き換えられません。 | Equations with tracked changes cannot be replaced by pasting. |
| `PasteCommentedEquation` | コメントが付いた数式は、貼り付けで置き換えられません。 | Equations with comments cannot be replaced by pasting. |

### 3.2 Behavioral contract

- **Whole equation.** For Paste LaTeX (`LatexOrigin.Clipboard`) with a non-empty selection, after the existing story
  and view checks of `CheckInsertionTarget` (including `TrimEndOfCellMark`, which takes a cell's end mark off a
  selection of a whole cell), the selection is a whole equation when, for one `OMath` of the selection's first
  paragraph (`range.Paragraphs[1].Range.OMaths`, as the editor's check reads it):
  1. the selection's start and end equal the equation's range; or
  2. the equation is alone in that paragraph (its range starts at the paragraph's start and ends one character before
     the paragraph's end, i.e. only the paragraph mark or a cell's end mark follows it) and the selection is that
     whole paragraph (the selection's start and end equal the paragraph range's).
  A numbered equation's range holds its number (`#(1)`), so both forms cover it. No other selection is a whole
  equation: an equation with a space or other text beside it, part of an equation, two equations, or a paragraph
  that holds text besides the equation go on to `SelectionRefusal` as today and are refused with
  「文字列のみを選択してください。」 / "Select text only.". Observed selections: WORD-BEHAVIOR.md, "Selecting a whole
  equation".
- **Refusals for the equation.** For a whole equation, `EquationReplacementRefusal(equation, LatexOrigin.Clipboard)`
  runs after the macro file is loaded (where `TryResolvePasteTarget` loads it today) and before the clipboard text
  is read as LaTeX. It refuses, in this order, as the editor does today when it opens an equation:
  1. display, and its paragraph's `m:oMathPara` holds more than one `m:oMath`: `PasteMultipleEquations`;
  2. `range.Revisions.Count != 0`: `PasteTrackedEquation`;
  3. in the main text, a comment whose scope the replacement would cut or lose (`CommentScope.IsCutByReplacing` with
     the equation's range, as `WouldCutComment` does): `PasteCommentedEquation`.
  With `LatexOrigin.Editor` it returns the editor's three messages unchanged; the editor calls it in place of its own
  checks, at the same point of `ReadEquation`. Each refusal shows the message and changes nothing.
- **Replacement.** For a whole equation that passes, the paste's range is set to the equation's range (so the
  paragraph or cell mark in a selection of form 2 is never replaced) and the paste continues as the editor's
  replacement does: `ConvertOrPaste` with `replacing` true. Everything after that is today's code: the reading mode
  from `ConversionTarget.CoversWholeParagraphs` of that range, the approximation confirmation, labels kept and
  `RemovesReferencedLabel` (「参照されているラベル {0} がなくなるため、置き換えられません。」), new labels checked
  against the document, the display and shape-anchor rules with Paste LaTeX's messages (display LaTeX over an inline
  equation inside text is refused with `PasteDisplayRequiresWholeParagraph`,
  「別行立て数式は、空の段落にカーソルを置くか段落全体を選択してから貼り付けてください。」, as for a paste into text), the reference and logo paths, the number update, the caret after the new equation, one
  undo record, and with Track Changes on a tracked deletion of the old equation and insertion of the new one.
- **Writing back is not a condition.** The replacement never writes the old equation as LaTeX: the editor's
  refusals for an equation it cannot write back (`EditorNotWritable`, `EditorMacroNotWritable`) are not part of
  `EquationReplacementRefusal` and do not apply to a paste (E21, E22).
- **Not remembered.** A paste never records text for the editor's restore (`LastEditorInsertion`); replacing the
  equation the editor remembered makes the editor write the new equation back, as today for any change (E19).
- **Logging.** One debug-log line when a paste replaces an equation, with the range; one per refusal, as today.
- Exceptions, null handling and threading are as in today's paste path; nothing new is thrown.

### 3.3 Structure

- `CorrectEqn/Conversion/ConversionTarget.cs`: `CheckPasteTarget` (the private `CheckInsertionTarget` gains the
  form-2 match for `LatexOrigin.Clipboard` only; the editor's matches are unchanged) and
  `EquationReplacementRefusal` (with the comment check moved from `LatexEditorCommand`).
- `CorrectEqn/Conversion/LatexSelectionConverter.cs`: `TryResolvePasteTarget` uses `CheckPasteTarget` for the
  clipboard and passes the equation out; `ConvertOrPaste` runs the refusals, sets the range and `replacing`.
- `CorrectEqn/Commands/LatexEditorCommand.cs`: `ReadEquation` calls `EquationReplacementRefusal(equation,
  LatexOrigin.Editor)` instead of its three checks; `WouldCutComment` moves out.
- `CorrectEqn/UI/UiStrings.cs`: the three strings.
- `docs/USAGE.md`, section "Pasting LaTeX", after the sentence ending "…or the whole paragraph selected.": "With a
  whole equation selected (for example with the handle at its left edge, or the whole paragraph of an equation that
  stands alone), the pasted LaTeX replaces it, under the rules for replacing an equation from the editor
  ([Editing an existing equation](#editing-an-existing-equation)): labels are kept, and equations with tracked
  changes or comments, or in a paragraph of several equations, cannot be replaced. Part of an equation, or an
  equation selected together with other text, cannot be pasted over."
- `docs/USAGE.ja.md`, section 「LaTeX を貼り付ける」, after 「…段落全体を選択して貼り付けます。」: 「数式全体を選択している
  場合（数式の左端のつまみをクリックした場合や、数式だけの段落全体を選択した場合など）は、エディタで数式を置き換える
  ときと同じ規則で（[既存の数式の編集](#既存の数式の編集)）、貼り付けた LaTeX で数式を置き換えます。ラベルは
  引き継ぎ、変更履歴やコメントのある数式、複数の数式からなる段落の数式は置き換えられません。数式の一部や、数式と
  ほかの文字をまとめて選択した場合は、貼り付けられません。」
- `docs/DEVELOPMENT.md`: the new check script in the Word-check list and in the tools table.
- `tools/word-checks/Test-PasteReplace.ps1` (new): the E cases of section 7, through `ConversionHarness.ps1`
  (`Invoke-Paste`), on a test automation build.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2, C# as the project sets it; no new packages.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files (`ThisAddIn.Designer.*`, `Properties/*`,
  signing settings in `CorrectEqn.csproj`). Legacy project file: one-line `Compile` items, no final newline.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`.
- Design rules (docs/DEVELOPMENT.md):
  - User-facing strings live in `UiStrings`, Japanese and English; code and comments in English.
  - Conversion positions, inserted ranges and paragraph counts come from the converted range's own story
    (`Duplicate` + `SetRange`), never from document-level ranges.
  - The add-in writes nothing to the document except the converted equation, logos, reference fields and labels as
    listed there; a refused paste changes nothing.
  - To remove exactly a range, `Range.Text = ""`, never `Range.Delete` (today's insertion path already does this).
- Existing tests whose expectations change: none. The editor's messages and order are unchanged
  (`Test-EditorComments.ps1`, `Test-EditorConditions.ps1`, `Test-EditorReadBack.ps1` keep their expectations);
  `Test-PasteLatex.ps1` has no case that pastes over a whole equation (A10–A12 put the caret inside one, still
  refused); `Test-CaretShapeAnchors.ps1` cases are conversions, not pastes. Every Word check of DEVELOPMENT.md's list,
  `Test-EditorWindow.ps1` (31) and `Test-EditorTextBox.ps1` (107) passed unchanged against the prototype's test
  automation build (StoryConversions 315, TrackedRevisions 0 failures, LabelAddition 11, LabelRename 12,
  PageReferences 7, SidesetDialog, CaretShapeAnchors 21, PasteLatex 37, UnavailableDocuments 6, EditorComments 5,
  EditorConditions 11, EditorReadBack 12, EditorRestore 21, PrimeSpacing 16, TexLogo 10, EditorReferences 6,
  PasteAfterMath 18, TrackedParagraphEnd 13, ReadingLayoutDefault). The prototype changes only the add-in, so the
  Core and Update tests are not affected.

## 5. Non-goals

- Pasting over part of an equation, an equation with the text beside it, or several equations.
- Converting (**LaTeX → 数式**) with an equation selected; the editor's opening and its selection rules.
- Display paragraphs of several equations (stage 3 of editing equations).
- Remembering pasted text for the editor's restore.
- Any change to the clipboard reading, the approximation dialog, or messages other than the three new ones.

## 6. Implementation freedom

- Private helpers and their names inside `ConversionTarget` and `LatexSelectionConverter`.
- The debug-log wording.
- The structure of `Test-PasteReplace.ps1` (helpers, case table), as long as every row below is a case.

## 7. Acceptance criteria

Word checks (`tools/word-checks/Test-PasteReplace.ps1`, hidden Word, test automation build). Each case builds a new
document, makes its equations with Paste LaTeX (`Invoke-Paste`), selects the target with `Range.Select`, pastes the
LaTeX given, and checks the messages, the result of `Paste`, the story text, each equation's range, type and text
(math letters as code points), and, where the row says so, one `Undo`. Messages are compared in English, as the
harness shows them in `Test-PasteLatex.ps1`. "Unchanged" means the same text, equations,
revisions and bookmarks as before the paste. "Alone" means paragraphs `before`, (empty), `after` with the LaTeX pasted
into the empty paragraph.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| E1 | `p  q`, `$a+b$` pasted at 2; select the equation's range (2–7); paste `$c^2$` | true, no message; one inline equation (type 1) at 2–8 holding c²; text around it `p ` / ` q`; one Undo gives `p a+b q` with the equation at 2–7 | R1 | Automated |
| E2 | `p `, `$a+b$` at 2; select the equation (2–7); paste `\[c\]` | false, the message `To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph. / \[⟨here⟩c\]` (Paste LaTeX's existing message with its position marker, as `Test-PasteLatex.ps1` A6 builds it); unchanged | 3.2 | Automated |
| E3 | Alone `\[a+b\]` (equation 7–12, paragraph 7–13); select the paragraph with its mark (7–13); paste `\[c\]` | true, no message; text `before`, c, `after`, 3 paragraphs; display (type 0) at 7–9; caret at the start of `after` (10); one Undo restores a+b at 7–12 | R1, R2 | Automated |
| E4 | Alone `\[a+b\]`; select the equation (7–12); paste `$c$` | true; 3 paragraphs; c at 7–9, type 0; one Undo restores | R1 | Automated |
| E5 | Alone `$a+b$` (inline alone, shown as display); select the paragraph with its mark (7–13); paste `$c$` | true; 3 paragraphs; c at 7–9; one Undo restores | R2 | Automated |
| E6 | Alone `\begin{equation}a\label{eq:a}\end{equation}` (equation 7–42); select the paragraph with its mark (7–43); paste `\begin{equation}c\label{eq:a}\end{equation}` | true; 3 paragraphs; one equation 7–42 showing `(1)`; bookmark `CEq_eq_ca` 12–40; one Undo restores a | R1, R3 | Automated |
| E7 | As E6's setup, then `\eqref{eq:a}` pasted at the end of `after`; select the numbered paragraph with its mark; paste `\[c\]` | false, 「Cannot replace: the label eq:a is referenced in the document.」; unchanged | R3 | Automated |
| E8 | A 1×2 table; `$a+b$` pasted into cell (1,1) (equation 0–5, cell 0–6); select the cell's first paragraph (0–6); paste `$c$`; Undo; select the whole cell (`Cell.Range`); paste `$c$` | both: true; c at 0–2, the table and its other cell unchanged; Undo restores a+b at 0–5 | R2 | Automated |
| E9 | A text box with paragraphs `x`, (empty), `y`; `\[a\]` pasted into the empty one (equation 2–4); select that paragraph with its mark (2–5); paste `\[c\]` | true; the text box holds `x`, c, `y`, equation 2–4 holding c; Undo restores a | R2 | Automated |
| E10 | E1's setup; select 1–8 (the equation with both spaces); paste `$c$` | false, 「Select text only.」; unchanged | R4 | Automated |
| E11 | E1's setup; caret at 3 (inside the equation); paste `$c$` | false, 「Cannot paste inside an equation or a field.」; unchanged | R4 | Automated |
| E12 | E1's setup; select 2–4 (part of the equation); paste `$c$` | false, 「Select text only.」; unchanged | R4 | Automated |
| E13 | `p  q`, Track Changes on, `$a+b$` pasted at 2 (a tracked insertion); select the equation; paste `$c$` | false, 「Equations with tracked changes cannot be replaced by pasting.」; unchanged | R3 | Automated |
| E14 | `p  q`, `$a+b$` at 2, then Track Changes on; select the equation; paste `$c$` | true; c at 2–4; revisions: an insertion of c and a deletion of a+b; one Undo (Track Changes off) restores a+b with no revision | R1, R3 | Automated |
| E15 | `see p  q`, `$a+b$` at 6 (6–11); a comment on 6–11; select the equation; paste `$c$` | false, 「Equations with comments cannot be replaced by pasting.」; unchanged | R3 | Automated |
| E16 | E15's text and equation, the comment on 0–3 instead; select the equation; paste `$c$` | true; c at 6–8; the comment on `see` kept | R3 | Automated |
| E17 | Alone `\begin{equation}a\label{eq:a}\end{equation}`, then paragraph `p  q` with `$x$` at 2 of it; select `$x$`'s equation; paste `\eqref{eq:a}` | true; the paragraph reads `p (1) q` with no equation in it; fields: the number's SEQ and ` REF CEq_eq_ca \h \* CHARFORMAT ` | R3 | Automated |
| E18 | Alone `\[a+b\]`; select the paragraph with its mark; paste `\[c\]`; `Selection.TypeText("z")`; save as .docx, close and reopen | after typing: `before`, c, `zafter`; after reopening the same text, display c at 7–9, 3 paragraphs | R1 | Automated |
| E19 | `ab cd`, caret at 2; insert `x  +y` with `InsertFromEditor`; select that equation; paste `x  +y`; open it with `LatexEditorCommand.ReadEquation` | the paste: true, no message; opening: no refusal, not restored, text `x+y` | 3.2 | Automated |
| E20 | Review of `ConversionTarget` and `LatexEditorCommand` | The editor calls `EquationReplacementRefusal(…, LatexOrigin.Editor)` at the point of its former three checks; the clipboard's form-2 match is not reachable for `LatexOrigin.Editor`; the refusal for several equations is the shared code (no Word case builds such a paragraph) | R3, R4 | Review |
| E21 | `p ^ q`; `OMaths.Add` on 2–3 without `BuildUp` (one `m:t` holding `^`, which `OmmlLatexWriter` cannot write); `LatexEditorCommand.ReadEquation` on it with conditions (false, no macros); then select the equation (2–3); paste `$c$` | opening: the refusal `This equation cannot be written as LaTeX (U+005E in m:t).`; the paste: true, no message; c at 2–4, type 1, text `p ` / ` q`; one Undo restores `^` at 2–3 | R3, 3.2 | Automated |
| E22 | Review of `ConversionTarget` and `LatexSelectionConverter` | Nothing on the paste path calls `OmmlLatexWriter` or reads the equation's LaTeX: whether the old equation can be written back (`EditorNotWritable`) or written back with the macro file's definitions (`EditorMacroNotWritable`, which a Word check cannot set up, since Paste LaTeX reads the user's `macros.tex`) is not a condition of the replacement | R3, 3.2 | Review |

Manual check (common start: close Word; start Word with a new blank document; the add-in's UI in Japanese).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | In the document type `x^2`, select those three characters with Shift+Home and press Ctrl+C. Press End, then Enter twice. Type `\[a+b\]`, select it with Shift+Home and press **挿入 → LaTeX → LaTeX → 数式**. Click inside the new equation `a+b`, then click the handle at the left edge of its frame. Press **挿入 → LaTeX → LaTeX を貼り付け**. | The equation that showed a+b now shows x² on its own line; the first paragraph still reads `x^2`; no message appeared. Press Ctrl+Z once: the equation shows a+b again. | R1, R2 | Manual |

Where the expected values come from: E1–E19 were run against a prototype (`probes/prototype.diff`, reverted;
`probes/prototype-rows.ps1`, `result-prototype-rows.txt`, cases P1–P19 in the same order, and E21 as P20) on the test automation
build of 81b9179 plus the prototype, which returned placeholder messages for E13 and E15 (`PROTO tracked`,
`PROTO comment`) at the points where 3.2 shows the new strings. The selections are in WORD-BEHAVIOR.md, "Selecting
a whole equation" (`probes/selection-ranges.ps1`, `mouse-selection.ps1`).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Word checks (Claude, with the human's go-ahead): the test automation build and every script of DEVELOPMENT.md's
Word-check list, including `Test-PasteReplace.ps1`; then the normal build and `-Expect Absent`.

## 9. Open questions

- (none)
