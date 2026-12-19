# Edit numbered and labelled equations in the LaTeX editor (stage 2)

- Status: Approved (3.2: lone tagged row with `&` amended 2026-12-20, approved by the human)
- Task ID: 20261220-edit-numbered
- Branch: agents/edit-numbered

---

## 1. Objective

Stage 1 (task 20261220-edit-equation) opens the LaTeX editor on an existing equation and replaces it, but refuses
equations with equation numbers or labels. Stage 2 writes numbered and labelled display equations back as LaTeX
(automatic numbers, `\notag`, `\tag`, `\tag*`, `\label`) and replaces them so that numbers and references in the
document stay right: a kept label keeps its references, and a label that is referenced in the document cannot be
removed by a replacement.

## 2. Requirements

- R1: `OmmlLatexWriter.Write` writes display equations with equation numbers and labels (3.2).
- R2: **LaTeX Editor** opens on a numbered or labelled equation, also with the caret in its number (3.3).
- R3: Replacing keeps the equation's own labels usable, refuses to remove a referenced label, and leaves every
  equation number and reference in the document up to date, in one undo step (3.4).
- R4: The READMEs describe it (3.5).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

Word's shapes used below are recorded in docs/WORD-BEHAVIOR.md, "Replacing a numbered or labelled equation" (new)
and "Reading and replacing an existing equation" (stage 1).

### 3.1 Terms

- **Numbered equation**: a display equation whose `m:oMath` is one top-level `m:eqArr` with `m:eqArrPr` >
  `m:maxDist` 1 whose rows hold a `#` followed by a number, as `Convert` produces for `equation`, `align`, `gather`
  (and their starred forms with `\tag`) and for a lone row with `\tag`.
- **Automatic number**: in a row after `#`: `(`, the field `EquationFieldCodes.Sequence` (` SEQ Equation \* ARABIC `),
  `)`. **Tag**: after `#`, `(` text `)` (from `\tag{text}`) or text (from `\tag*{text}`).
- **Label**: a bookmark whose name `EquationLabels.LabelOf` decodes, in the shape `Convert` gives `\label` (around the
  field, or around the tag text; inside the parentheses).
- **Normalized OMML** (stage 1, 3.1) gains three rules, applied before rule 4:
  6. `w:bookmarkStart` / `w:bookmarkEnd` ids removed (names and positions kept);
  7. a field's instruction held as `w:instrText` or as `m:t` (Word's form) treated alike, and the field's result
     text (between `separate` and `end`) removed;
  8. `m:rPr` of runs that hold a `w:fldChar`, the field instruction or the field result removed (Word adds `m:sty` p).

### 3.2 Writing numbered equations (CorrectEqn.Core)

`OmmlLatexWriter.Write` keeps its signature and contract (stage 1, 3.2): what it returns converts back to the same
normalized OMML, else it throws `OmmlNotWritableException`. It now also writes numbered equations (Display mode):

- Environment: when any row has an automatic number, `equation` for one row without a top-level `&`, else `align`
  when any row has a top-level `&`, else `gather`. When no row has an automatic number: one row without a top-level `&`
  is written without an environment (`x\tag{A}`); otherwise `align*` when any row has a top-level `&`, else `gather*`. The same
  `align*` / `gather*` choice now applies to an unnumbered top-level display `m:eqArr` too
  (`\begin{gather*}a\\b\end{gather*}` is written back as `\begin{gather*}a\\b\end{gather*}`, not `align*`).
- Each row ends, in this order, with: `\tag{text}` or `\tag*{text}` for a tag; `\notag` for a row without a number
  in an environment with automatic numbers; `\label{label}` for a label. The field result (the number shown) is never
  written.
- Fields other than `EquationFieldCodes.Sequence`, bookmarks `LabelOf` does not decode, and labels or numbers in any
  other place still throw (`Construct` names the element, e.g. `w:fldChar`, `w:bookmarkStart`).

Exact examples (input converted in Display mode, then written):

| `Convert` input | `Write` output |
|---|---|
| `\begin{equation}a=b\label{eq:a}\end{equation}` | `\begin{equation}a=b\label{eq:a}\end{equation}` |
| `\begin{equation}a=b\end{equation}` | `\begin{equation}a=b\end{equation}` |
| `\begin{align}a&=b\label{eq:a}\\c&=d\nonumber\end{align}` | `\begin{align}a&=b\label{eq:a}\\c&=d\notag\end{align}` |
| `\begin{gather}a\notag\\b\label{eq:b}\end{gather}` | `\begin{gather}a\notag\\b\label{eq:b}\end{gather}` |
| `x\tag*{B}` | `x\tag*{B}` |
| `x\tag{A}\label{eq:x}` | `x\tag{A}\label{eq:x}` |
| `\begin{equation*}a\tag{A}\end{equation*}` | `a\tag{A}` |
| `\begin{align*}a&=b\tag{1a}\\c&=d\end{align*}` | `\begin{align*}a&=b\tag{1a}\\c&=d\end{align*}` |
| `\begin{gather*}a\\b\end{gather*}` | `\begin{gather*}a\\b\end{gather*}` |
| `\begin{align*}a&=b\tag{1}\end{align*}` | `\begin{align*}a&=b\tag{1}\end{align*}` |

(Checked with the current converter: `x\tag{A}` and `\begin{equation*}x\tag{A}\end{equation*}`, `\begin{equation}a\end{equation}`
and `\begin{gather}a\end{gather}`, `\notag` and `\nonumber` give the same OMML; `x\tag*{(A)}\label{eq:x}` puts the
bookmark around `(A)`, `x\tag{A}\label{eq:x}` around `A`. A label added with **Labels → Add Label...** to a
`\tag*{(A)}` number is inside the parentheses, so it is written as `\tag{A}\label{…}`.)

### 3.3 Opening (add-in)

The refusal 「番号やラベルの付いた数式は、エディタで編集できません。」 / "Equations with numbers or labels cannot be
edited in the editor." is removed (with its string). A numbered or labelled equation opens like any other (stage 1,
3.4), also with the caret anywhere in its number (`Range.OMaths` has the equation there). The other refusals are
unchanged; an equation whose fields or bookmarks `Write` cannot write is refused by the existing 「この数式は LaTeX
に戻せません（{0}）。」.

### 3.4 Replacing (add-in)

On **Ctrl+Enter** / **Replace** of an equation opened for editing, as stage 1 (3.5), with these changes. "The old
labels" are the labels of the bookmarks inside the equation's range when the editor opened (read again at replace
time from the same range).

1. **Own labels are free.** The existing check "label already used in the document" (`LabelAlreadyUsed`: 「ラベルは既に使われています: {0}」 /
   "Label already used: {0}") skips the old labels. A label used by another bookmark in the
   document is refused as today.
2. **Referenced labels stay.** When an old label is not a label of the new text and a CorrectEqn reference field
   (` REF <bookmark> \h \* CHARFORMAT `, recognised as `EquationFields` does) in any story of the document refers to
   it, the replacement is refused before any change, with the message box (title `CorrectEqn`)
   「参照されているラベル {0} がなくなるため、置き換えられません。」 / "Cannot replace: the label {0} is referenced in
   the document.", `{0}` the first such label in the old equation's order. The editor stays open with its text.
3. **Numbers and references are updated.** After the replacement, when the old or the new equation has an automatic
   number or a label, the equation number fields and the CorrectEqn reference fields are updated as a conversion with
   automatic numbers updates them today (`EquationFields.UpdateEquationNumbers`'s two loops), inside the same undo
   record. (Today the update runs only when the new equation has an automatic number; WORD-BEHAVIOR.md shows the
   stale `(2)` and the stale `A` this leaves.)
4. The existing refusal of automatic numbers outside the main text is unchanged.

One undo restores the old equation, its number field and its bookmarks, and the numbers and references shown before.

### 3.5 README

`README.md`, in the LaTeX Editor paragraph, replace

> Equations with numbers or labels, with tracked changes, or with
> parts that cannot be written as LaTeX cannot be edited this way.

with

> Equation numbers, `\tag` and `\label` are written back too, and a replacement keeps references to the labels it
> keeps; it cannot remove a label that is referenced in the document. Equations with tracked changes, or with parts
> that cannot be written as LaTeX, cannot be edited this way.

`README.ja.md`, replace 「番号やラベルの付いた数式、変更履歴のある数式、LaTeX に戻せない部分を含む数式は、この方法では
編集できません。」 with

> 式番号、`\tag`、`\label` も LaTeX に戻り、置き換えても残したラベルへの参照はそのまま使えます。文書中で参照されている
> ラベルは、置き換えでなくすことはできません。変更履歴のある数式、LaTeX に戻せない部分を含む数式は、この方法では編集
> できません。

## 4. Constraints

- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Core` must not reference Office or VSTO assemblies; all LaTeX
  knowledge lives in Core, the add-in only handles the selection, insertion, undo, field update and messages. Core
  depends only on the BCL; tests use xUnit only. No third-party LaTeX/MathML libraries, pandoc, Office's MML2OMML.XSL,
  or Word's built-in LaTeX build-up (or build-down). Code and comments in English; user-facing strings in the add-in's
  string table, Japanese and English.
- Reuse the existing tables and helpers: `EquationFieldCodes.Sequence`, `EquationLabels.LabelOf` /
  `TryGetBookmarkName`, `EquationFields` (reference-code recognition, the update loops); no copies.
- Do not modify: generated files, signing settings; the converter's output for any input (all converter tests keep
  passing unchanged).
- Conventions: keep encodings and line endings; `CorrectEqn.csproj` legacy format (one-line items, no final newline).
- Existing tests whose expectations change: `OmmlLatexWriterTests.NumberedEquationsAreOutsideStageOne` (its three
  inputs become writable: replace it with round-trip tests of the same inputs); the README test
  `ReadmeDescribesReplacementAfterKeyboardNavigation` (new sentences, 3.5); any writer test expecting `align*` for rows
  without `&` (3.2). All other tests pass unchanged.

## 5. Non-goals

- Tracked revisions, paragraphs of several equations, constructs CorrectEqn does not generate (stage 3).
- Paste LaTeX replacing a selected equation.
- Renaming a label and updating its references (a referenced label is kept or the replacement is refused).
- Equation numbers made by Word itself or by other tools (they stay refused through `Write`).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the writer finds rows, numbers and labels; how normalization rules 6–8 are implemented.
- How the editor passes the old labels to the replacement (re-read from the range, or carried from opening).
- How `UpdateEquationNumbers` is made to run for 3.4 item 3 (a parameter, a second entry point).

## 7. Acceptance criteria

Automated (xUnit, `OmmlLatexWriterTests`):

- A1: every row of the 3.2 examples table, exact output, through the existing `RoundTrip` helper (converter output
  and its normalized form).
- A2: the Word form of a numbered labelled equation (WORD-BEHAVIOR.md: `a=b#(` merged in one run, the instruction as
  an `m:t` in an `m:r` with `m:sty` p, every field run with `m:sty` p, bookmark id 0, a field result other than the
  converter's) writes `\begin{equation}a=b\label{eq:a}\end{equation}`; likewise `\tag{A}\label{eq:t}` in Word's form
  (`a#(`, bookmark around `A`, `)`).
- A3: a field with another instruction (` PAGE `) in a row, and a bookmark named `MyMark` around a number, throw
  `OmmlNotWritableException` naming `w:fldChar` / `w:bookmarkStart`.
- A4: the three inputs of the former `NumberedEquationsAreOutsideStageOne` round-trip.

Manual cases. Every manual case starts the same way: close every Word window, start Word, open a new blank document.
"Convert" means: select the text given (exactly those characters) and press **挿入 → LaTeX → LaTeX → 数式**.
"Open the editor" means: press **挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing keys without clicking first;
keys after the editor opens go to the editor's text box. "Paragraph 1" and "paragraph 2" are typed as the first and
second paragraphs (Enter between them).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A5 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; click on the `a` of the equation; open the editor | The editor's title is 「LaTeX エディタ - 数式の編集」 and its text is `\begin{equation}a=b\label{eq:a}\end{equation}` | R1, R2 | Manual |
| A6 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; click on the `1` of the equation's number `(1)`; open the editor | The editor's text is `\begin{equation}a=b\label{eq:a}\end{equation}` | R2 | Manual |
| A7 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see \eqref{eq:a}.` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; convert `\eqref{eq:a}`; click on the `a` of the equation; open the editor; in the editor's text, place the caret just after `\begin{equation}` (any way) and type `x+`; press Ctrl+Enter; press Ctrl+A in the document, press F9 | After Ctrl+Enter the editor is closed, the equation reads `𝑥+𝑎=𝑏` with the number `(1)`, and paragraph 2 reads `see (1).`. After F9 paragraph 2 still reads `see (1).` (no 「エラー!」 text) | R3 | Manual |
| A7b | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see \eqref{eq:a}.` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; convert `\eqref{eq:a}`; click on the `a` of the equation; open the editor; in the editor's text, place the caret just after `\begin{equation}` (any way) and type `x+`; press Ctrl+Enter; press Ctrl+Z once in the document | After Ctrl+Z the equation reads `𝑎=𝑏` with the number `(1)` and paragraph 2 reads `see (1).` | R3 | Manual |
| A8 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see \eqref{eq:a}.` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; convert `\eqref{eq:a}`; click on the `a` of the equation; open the editor; in the editor's text, select `\label{eq:a}` (any way) and press Delete; press Ctrl+Enter | Before Ctrl+Enter the editor's text is `\begin{equation}a=b\end{equation}`. After Ctrl+Enter a message box titled 「CorrectEqn」 reads 「参照されているラベル eq:a がなくなるため、置き換えられません。」; after OK the editor is still open with the text `\begin{equation}a=b\end{equation}`, and the document is unchanged (equation `𝑎=𝑏` with `(1)`, paragraph 2 `see (1).`) | R3 | Manual |
| A9 | Type `\begin{equation}a\end{equation}` as paragraph 1 and `\begin{equation}b\end{equation}` as paragraph 2; convert `\begin{equation}a\end{equation}`; convert `\begin{equation}b\end{equation}`; click on the `a` of the first equation; open the editor; in the editor's text, type `*` just after each of the two `equation` words (any way of placing the caret); press Ctrl+Enter | Before Ctrl+Enter the editor's text is `\begin{equation*}a\end{equation*}`. After Ctrl+Enter the first equation reads `𝑎` with no number, and the second reads `𝑏` with the number `(1)` | R3 | Manual |
| A10 | Type `x\tag{A}\label{eq:x}` as paragraph 1 and `see \ref{eq:x}.` as paragraph 2; convert `x\tag{A}\label{eq:x}`; convert `\ref{eq:x}`; click on the `x` of the equation; open the editor; in the editor's text, select the `A` (any way) and type `C`; press Ctrl+Enter | When the editor opens its text is `x\tag{A}\label{eq:x}`; before Ctrl+Enter it is `x\tag{C}\label{eq:x}`. After Ctrl+Enter the equation reads `𝑥` with the number `(𝐶)`, and paragraph 2 reads `see 𝐶.` | R3 | Manual |
| A11 | README sentences of 3.5 present in both files (the existing README test, updated) | — | R4 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A5–A10 (with A7b) by the human.

## 9. Open questions

- (none)
