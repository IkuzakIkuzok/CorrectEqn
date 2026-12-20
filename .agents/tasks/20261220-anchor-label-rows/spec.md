# List numbered equations whose math zone holds a shape anchor (issue #6)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261220-anchor-label-rows
- Branch: agents/anchor-label-rows

---

## 1. Objective

GitHub issue #6: when a floating shape (text box) is anchored in a converted numbered equation's paragraph, the
Labels window no longer lists the equation, so its label cannot be copied, added or renamed. Word puts the anchor
inside the math zone as an extra top-level text function, and `EquationLabelView.ReadRows` takes only an equation
whose single top-level function is an equation array. After this change such an equation is listed as it is without
the anchor; nothing else changes.

Word behaviour this relies on (docs/WORD-BEHAVIOR.md, "Shapes and their anchors", 2026-12-20, probed with the
Release build of 2060a44 in a hidden Word):

| ID | Finding |
|----|---------|
| W1 | An anchor added at the paragraph, the equation's start or its end (`\begin{equation}x\label{eq:a}\end{equation}`, `\[ x \tag{A} \]`, a two-row `align`) makes `OMath.Functions` hold a `wdOMathFunctionText` (20) function before and/or after the `wdOMathFunctionEqArray` (6). Its `Range.Text` is null and its `Range.ShapeRange.Count` equals its number of positions, one per anchor (two anchors at the start: one function of two positions, `ShapeRange.Count` 2; one at the start and one at the end: two functions of one position, 1 each). The same in the primary header (`\[ x \tag{H} \]`, story 7). The equation array, its rows and their functions are unchanged |
| W2 | An anchor inside a row leaves `OMath.Functions` as the equation array alone: `ReadRows` already lists it |
| W3 | A text function made by a letter typed into the math zone before the equation array has that letter as its `Range.Text` |
| W4 | After saving as .docx and reopening, the anchor is outside the math zone: `ReadRows` already lists the rows |
| W6 | Not known: whether a top-level text function with a null `Range.Text` can come from something other than a shape anchor. Hence 3.2 requires positive evidence (`ShapeRange.Count`) rather than a null text alone |
| W7 | `Range.ShapeRange.Count` on ranges with no shape returns 0 without an error: equation-array function ranges in the main text, a footnote, an endnote, a text box, the primary header and a comment; collapsed ranges at a function's start and an equation's end; the text function of a typed letter. Not known: whether it can throw on some other range |
| W8 | From the UI: a gallery text box inserted with the caret at the end of the equation's paragraph puts the anchor inside the math zone (as W1), and clicking the equation frames the text box with it; a drawn text box anchors to the previous paragraph, and dragging its anchor to the equation's line puts it before the math zone (listed today) |
| W5 | `AddLabel` and `RenameLabel` on the row of an anchored equation (row built by hand) succeed; `\eqref` to the new label shows `(1)`; the text box stays |

## 2. Requirements

- R1: `ReadRows` lists the rows of an equation whose top-level functions are one equation array plus text functions
  that hold only shape anchors (W1), exactly as it lists them for the same equation without the anchors: the same
  numbers, labels and number ranges; the equation range is the whole `OMath.Range` (anchors included).
- R2: Every other equation is treated as today. In particular an equation with a top-level text function that has
  text (W3), with two equation arrays, or with any other top-level function is not listed.
- R3: Labels can be added and renamed on such a row (W5); the text box stays.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None changed. `ReadRows`, `NumberedRow`, `AddLabel`, `RenameLabel` and `Show` keep their signatures.

### 3.2 Behavioral contract

- Equation selection in `ReadRows`, in place of `Functions.Count != 1` / `Functions[1]`: walk `equation.Functions`;
  skip each function of type `wdOMathFunctionText` that holds only shape anchors: with
  `length = Range.End - Range.Start`, its `Range.Text` is null, `length > 0`, and `Range.ShapeRange.Count == length`
  (every position is an anchor, W1, W6). Evaluate in that order (short-circuit), so `ShapeRange` is read only for a
  non-empty range with a null text. The equation is read only if exactly one function remains and it is of type
  `wdOMathFunctionEqArray`. A text function with non-null text (including empty), with no positions, or with fewer
  shapes than positions is not skipped.
- The rows are read from that function as today (`EqArray.E`, `ReadRow`); `equationRange` stays `equation.Range`.
- Exceptions: unchanged (COM exceptions propagate from `ReadRows`; `Show` catches them and shows the unexpected-error
  message). `ShapeRange` is not wrapped in a catch: no range is known on which it throws (W7), and it is read only in
  the anchor case, where today the equation is not listed at all.
- Null / empty, thread safety, ownership: unchanged.

### 3.3 Structure

- Project / namespace: `CorrectEqn/Numbering/EquationLabelView.cs` only.
- The selection of the equation array may move into a private helper (for example one returning the
  `Word.OMathFunction` or null); `ReadRows` stays the equation loop, the row loop and the `if` that adds a read row
  (rule of 20261217-label-view-structure R1: no other method in the file nests more than two levels).
- README: no change.

## 4. Constraints

- Compatibility: no change to conversion, the editor, `AddLabel`, `RenameLabel`, messages or `UiStrings`.
- Dependencies: none new.
- Design rules (docs/DEVELOPMENT.md):
  - Core must not reference Office or VSTO (the change is in the add-in only).
  - Code and comments in English. No new user-facing strings.
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`).
  - Do not change Word application-wide settings.
  - Debug log: guarded `DebugLog` calls only, if any (Release must contain none; `tools/Test-DebugLog.ps1`).
  - Detect the anchor only as 3.2 says (`Range.Text` then `Range.ShapeRange.Count` of the function's range); no
    `WordOpenXML`, no `Paragraph.Range.ShapeRange`.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes. The legacy `CorrectEqn.csproj` is not
  touched (no new files).
- Do not edit `tools/` or `docs/` (Claude maintains them; the check below is written by Claude).
- Existing tests: the change is in add-in code only; Core and Update tests are unaffected and pass unchanged. All
  existing cases of `tools/Test-LabelAddition.ps1` and `tools/Test-LabelRename.ps1` pass unchanged.

## 5. Non-goals

- The editor's refusal of an anchored equation (Word makes it inline; "cannot be written as LaTeX (w:bookmarkStart)")
  and conversion next to anchors: separate matters, not changed here.
- Moving the anchor out of the math zone, or changing the document in any way when reading rows.
- Accepting equations with other extra top-level content (typed text, a second equation array).
- Changing the workaround in `tools/Test-LabelRename.ps1` (its text box anchored in the last paragraph).
- Equations in footnotes, endnotes, comments and text boxes with anchors: Word does not anchor floating shapes there
  (docs/WORD-BEHAVIOR.md).

## 6. Implementation freedom

- Name and shape of the private helper, if any; loop style over `Functions` (the interop `OMathFunctions` supports
  `foreach`).

## 7. Acceptance criteria

Automated checks: a new case `Anchors` in `tools/Test-LabelAddition.ps1` (A1–A7, A9) and a new case `Anchor` in
`tools/Test-LabelRename.ps1` (A10), both written by Claude before implementation; they call `ReadRows`, `AddLabel`
and `RenameLabel` by reflection in a hidden Word. Each text box gets the text `box`; "the text box stays" means
`Shapes.Count` is unchanged, the shape's `TextFrame.TextRange.Text` is still `box`, and its `Anchor` is still in the
equation's paragraph. Each anchor is added with
`Shapes.AddTextbox(1, …, anchor)` after the conversion; "the same rows" means the same count, numbers, labels and
number-range positions relative to the equation array's start as `ReadRows` gave before the shape was added.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\begin{equation}x\label{eq:a}\end{equation}` converted as paragraph 2 of `intro` / LaTeX / `end`; anchor = the whole paragraph 2; `ReadRows` on the document and on the equation's range | Before the anchor the equation has one function; after it two (types 20, 6) (setup check). One row `1`, label `eq:a`, the same rows; `EquationRange` equals the `OMath.Range` | R1 | Automated (script) |
| A2 | As A1 with `\[ x \tag{A} \]` | One row, number `𝐴` (math italic), label null, the same rows | R1 | Automated (script) |
| A3 | As A1 with `\begin{align}a\label{x}\\b\end{align}` | Two rows `1` (`x`) and `2` (null), the same rows | R1 | Automated (script) |
| A4 | As A1 with two anchors: one at the equation's start and one at its end (collapsed ranges) | Setup: three functions (20, 6, 20). One row `1`, `eq:a` | R1 | Automated (script) |
| A5 | As A1 with two anchors at the equation's start | Setup: two functions, the first spanning two positions. One row `1`, `eq:a` | R1 | Automated (script) |
| A6 | `\begin{equation}x\end{equation}` as A1 (anchor = paragraph 2); `AddLabel(row, "eq:n")`; `\eqref{eq:n} ` inserted at the start of paragraph 3 and converted | `AddLabel` returns null; bookmark `CEq_eq_cn` over the number's field; paragraph 3 reads `(1) end` (the reference typed before `end`); the text box stays; `ReadRows` gives label `eq:n` | R3 | Automated (script) |
| A7 | `\begin{equation}x\label{eq:a}\end{equation}` converted, no shape; the letter `q` inserted at the equation's start (W3) | Setup: functions 20 (text `𝑞`, U+1D45E: Word makes the letter math italic) and 6. `ReadRows` empty | R2 | Automated (script) |
| A9 | `\[ x \tag{H} \]` converted as paragraph 2 of `intro` / LaTeX / `end` in the primary header; a text box added to the header's `Shapes`, anchor = that paragraph | Setup: functions 20 and 6. One row, number `𝐻`, label null | R1 | Automated (script) |
| A10 | `\begin{equation}x\label{eq:a}\end{equation}` as paragraph 2 of `intro` / LaTeX / `see \eqref{eq:a}`; both converted; then anchor = the whole paragraph 2; `RenameLabel(row of eq:a, "eq:c")`; then `Fields.Update()` on every story; then save as .docx and reopen; separately (fresh document, same setup) the rename followed by one undo | Rename returns null; bookmark `CEq_eq_ca` gone, `CEq_eq_cc` with `CEq_eq_ca`'s old range; the reference's code ` REF CEq_eq_cc \h \* CHARFORMAT `, paragraph 3 reads `see (1)` before and after the field update and after reopening; `ReadRows` gives `eq:c`; the text box stays (also after reopening). After the undo: the document snapshot of `Test-LabelRename.ps1` equals the one before the rename, and the text box stays | R3 | Automated (script) |
| A8 | Existing checks: all other cases of `tools/Test-LabelAddition.ps1` and `tools/Test-LabelRename.ps1`; Core and Update tests | All pass unchanged | R2 | Automated |

Manual case. "Convert" means: select the text given (exactly those characters) and press
**挿入 → LaTeX → LaTeX → 数式**.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Close every Word window, start Word, open a new blank document. Type `intro`, Enter, `\begin{equation}a=b\label{eq:a}\end{equation}`, Enter, `end`. Convert `\begin{equation}a=b\label{eq:a}\end{equation}`. Click at the start of the `end` line and press ← once (the caret is at the end of paragraph 2, after the equation). Press **挿入 → テキスト ボックス** and click any built-in text box in the gallery. Click on the `a` of the equation. Then press **挿入 → LaTeX → ラベル** | After clicking the `a`, the frame drawn around the equation also encloses the inserted text box (the anchor is inside the math zone, W8); if it does not, the case is void. The Labels window opens (no message box 「番号の付いた数式がありません。ラベルは式番号に付けます。」) and lists `(1)  eq:a`. With the build before the fix (2060a44) the same steps show that message instead (checked 2026-12-20) | R1 | Manual |

Not covered by a test (W6): a top-level text function with a null text and no shape. No way to build one is known;
the `ShapeRange` condition of 3.2 keeps such a function from being skipped. Likewise a zero-length text function
(the `length > 0` condition) and a range on which `ShapeRange` throws (W7).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelRename.ps1 -Configuration Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
```

Codex cannot run MSBuild or Word here; Claude runs those (Word closed). M1 is checked by the human in Word.

## 9. Open questions

(none)
