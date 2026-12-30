# Keep white space selected around the LaTeX (issue #61)

- Status: Approved
- Task ID: 20261230-selected-space
- Branch: agents/selected-space

---

## 1. Objective

When the selection holds white space before or after the LaTeX, the conversion deletes that white space (issue #61).
For example, in `see $x$ here` with `$x$ ` selected, the equation ends up touching `here`; `see \ref{a} here` with
`\ref{a} ` selected becomes `see 1here`. No message is shown. The reader trims the selected text before reading it
(`LatexInputReader.Read`, `TexLogo.TryRead` and `EquationReference.TryRead` call `Trim()`), but the add-in replaces the
whole selected range.

Probes in Word (`probes/selected-space.ps1`, results `probes/result-current.txt` on main at 4809db1 and
`probes/result-prototype.txt` on the prototype `probes/prototype.diff.txt`) show the same loss for:
- tabs, U+3000 and U+00A0;
- a manual line break;
- a paragraph mark before the LaTeX, where the equation moves into the previous paragraph;
- text in a footnote;
- Track Changes, where the white space is marked as deleted.

The prototype keeps all of these and changes nothing for display equations.

Success means: after a conversion of a selection whose result is not a display equation, white space selected around
the LaTeX is still in the document, as if only the LaTeX had been selected.

Earlier specs list this issue as a non-goal; this task resolves it:
- 20261229-section-break, §5 Non-goals, the item "Issue #61 (a space selected with the LaTeX is deleted) and issues
  #65–#68 (content controls).": the #61 part only;
- 20261230-empty-output, §5 Non-goals, the item "Issue #61 (a space selected with the LaTeX is deleted).".

After the final validation, each gets a Later note right after its Non-goals list, naming that item (CLAUDE.md §8).

## 2. Requirements

Terms:

- *White space*: a character for which `char.IsWhiteSpace` is true, the characters that `string.Trim()` removes.
  Among them: space, tab, U+00A0, U+3000, the manual line break (U+000B), the paragraph mark (U+000D) and U+000C.
- *Final text* of a range: `TrackedText.FinalText`, the range's text without tracked deletions and moved-from text.
- *Outer position*: a position in the final text of the selection (outside tracked deletions) whose one-position range
  (`Range(p, p + 1).Text`) is empty or all white space. The text is empty for a hidden character while hidden text is
  not shown (probe S21b: `Range(8, 9).Text` of a hidden `h` is empty), and `Range.Text` of a longer range leaves it
  out, so the readers never see it.
- *Core*: the part of the selection from its first position that is not an outer position to just after its last
  such position.
- *Outer white space*: the parts of the selection before and after its core: white space, hidden characters that are
  not shown, and tracked deletions among them.
- *Display result*: the conversion inserts an `m:oMathPara`, that is `IsDisplay(paragraph)` in
  `LatexSelectionConverter`. Examples: `\[…\]`, `$$…$$`, display environments, and undelimited LaTeX that covers
  whole paragraphs.

Requirements:

- R1: Converting a selection (LaTeX → Equation with text selected) whose result is an inline equation, a reference
  (`\ref`, `\eqref`, `\pageref`) or a logo (`\TeX`, `\LaTeX`) replaces only the core. The outer white space stays in
  the document as it was: its characters (hidden ones included), its formatting, and its tracked state. That state is an insertion, a
  deletion, or neither, and an adjacent tracked deletion stays as it is.
- R2: The caret after such a conversion is where it is when only the core is selected: right after the inserted
  equation, reference or logo, so before the kept trailing white space.
- R3: A conversion with a display result replaces the selection as today.
- R4: Everything else is unchanged:
  - what is read: the LaTeX text, `CoversWholeParagraphs` decided on the whole selection, the error context and
    positions;
  - messages and refusals; the selection after a LaTeX error or a refusal (after an unexpected failure that is
    rolled back, the core is selected: `InsertionState` keeps the narrowed range, §9);
  - conversion at the caret;
  - Paste LaTeX and insertion from the LaTeX editor, which replace the selection as a paste does;
  - one undo step that gives the original text back.
- R5: `TrackedText.FinalPieces` ignores a revision that Word reports for the range but that does not overlap it. Such
  a revision ends at or before the range's start, or starts at or after its end. Word reports one: after the
  prototype narrowed `$x$ z` (z a tracked deletion) to `$x$`, `PrepareReplacement` read the deletion of `z` from
  `Range.Revisions` of the narrowed range. `FinalPieces` then returned a piece that reached past the range's end
  (4–8 for the range 4–7), and the space was replaced too (prototype before the fix, probe case S16).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API change. One internal add-in method is added:

```csharp
// CorrectEqn/Conversion/TrackedText.cs
// Narrows the range to its core: from its first position that is not an outer position to just after its last one.
// Leaves the range unchanged when it has no such position.
internal static void ExcludeOuterWhiteSpace(Word.Range range)
```

### 3.2 Behavioral contract

- `ExcludeOuterWhiteSpace`:
  - Takes the final pieces of the range (`FinalPieces`), in document order.
  - The new start: walking the pieces' positions forward from the first piece's start, the first position that is
    not an outer position (its one-position range's `Text` is neither empty nor all white space).
  - The new end: walking backward from the last piece's end, one past the last position that is not an outer
    position.
  - Each step reads the text of one position, so a hidden character that `Range.Text` leaves out is skipped where
    it is, not counted at another position. Only the outer positions and the first character of the core on each
    side are read; the selection is plain text (`SelectionRefusal` refuses anything else).
  - A tracked deletion between the outer white space and the LaTeX stays outside the new range.
  - Throws only what Word throws.
- `LatexSelectionConverter.ConvertOrPaste` calls it only for `LatexOrigin.Selection` (the "LaTeX → Equation" button).
  It calls it on the resolved range after the reading is accepted: after the approximation question and the
  correction offer, before any label check or insertion. Specifically:
  - for a reference or logo reading, just before `InsertReferenceOrLogo`;
  - for an equation, right after `GetEquationParagraph` returns a paragraph, and only when `IsDisplay(paragraph)` is
    false.
  - These calls apply to a selection-origin conversion at the caret too. The range that `FindMathAtCaret`
    returns starts and ends with a character of the LaTeX that is not white space (a math delimiter, the `\` and `}`
    of a reference, or the `\` and last letter or `}` of a logo), so it does not change.
- `TrackedText.FinalPieces`: skip a revision from `range.Revisions` whose range ends at or before the range's start or
  starts at or after its end. Revisions that overlap the range are handled as now.
- No other change in `ConversionTarget`, `InsertionState` or the readers. `CoversWholeParagraphs` and the context text
  are read from the whole selection, before the call.
- Thread safety, ownership: as for the existing Word calls (UI thread, no state kept).

### 3.3 Structure

- `CorrectEqn/Conversion/TrackedText.cs`: `ExcludeOuterWhiteSpace` (new) and the skip in `FinalPieces`.
- `CorrectEqn/Conversion/LatexSelectionConverter.cs`: the two calls of 3.2. Adding braces around the reference or
  logo branch is fine.
- `tools/word-checks/Test-SelectedSpace.ps1` (new): the Word check of section 7, cases T1–T32.
  - It follows the form of `tools/word-checks/Test-SectionBreaks.ps1`: synopsis, `-Configuration`, `-Case`, an
    ordered case table, one new document per case, FAIL lines, and the summary line
    `== N cases, F failed[: names]`.
  - It uses `ConversionHarness.ps1` (`Start-ConversionHarness`, `Invoke-Conversion`, `Format-StoryText`).
- `docs/DEVELOPMENT.md`:
  - section "Story conversion checks": add
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-SelectedSpace.ps1 -Configuration Release`
    after the `Test-TrackedDisplayReplace.ps1` line;
  - the file table: add, after the `Test-TrackedDisplayReplace.ps1` row,
    ``| `tools/word-checks/Test-SelectedSpace.ps1` | Checks that white space selected around the LaTeX stays after conversion (see Story conversion checks) |``.
- `docs/USAGE.md`, section "Converting LaTeX in the document": a new paragraph after the paragraph "After a
  conversion the caret is placed where you continue writing: … (an empty paragraph is added when there is none).":
  "Spaces, tabs and line breaks selected before or after the LaTeX stay in the document; only the LaTeX is replaced.
  A display equation takes its whole paragraph, so for one the whole selection is replaced."
- `docs/USAGE.ja.md`, section 「文書中の LaTeX を変換する」: a new paragraph after the paragraph 「変換後、カーソルは
  インライン数式や参照の直後、…空の段落を追加します。」:
  「LaTeX の前後に選択した空白・タブ・改行は文書に残り、置き換わるのは LaTeX だけです。別行立て数式は段落全体を占めるので、
  その場合は選択範囲全体が置き換わります。」

## 4. Constraints

- **Compatibility:** no public API, setting or message change; one new internal method (3.1).
- **Dependencies:** none added.
- **Do not modify:**
  - Core (`CorrectEqn.Core`, its tests);
  - add-in files apart from the two of 3.3. In `TrackedText.cs`, change only `FinalPieces` and add the new method.
    In `LatexSelectionConverter.cs`, change only the two calls;
  - the existing checks and the harness (`tools/`), apart from adding the new check of 3.3; in `docs/DEVELOPMENT.md`,
    `docs/USAGE.md` and `docs/USAGE.ja.md`, anything but the additions of 3.3;
  - the probes and results under `.agents/tasks/` (this task's included), `docs/WORD-BEHAVIOR.md` and past specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: write non-ASCII characters in it
  as code points (`[char]0x3000`, `[char]::ConvertFromUtf32(0x1D465)`), as `Format-StoryText` does.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." Which range is replaced is selection
    handling, so the change is in the add-in; what is read stays in Core, unchanged.
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
    or the first story of that type." `ExcludeOuterWhiteSpace` narrows the given range with `SetRange` and reads its
    pieces from `FinalPieces` (which slices the same story); it never builds a range from `Document.Range` (T20 is in a
    footnote).
  - From "User documentation": each language version stands on its own and describes the same behaviour; one feature
    per paragraph; describe the current behaviour without release-note wording.
  - Not a written rule, but every existing Word check follows it: a new Word check is listed in "Story conversion
    checks" and in the file table of "Project layout" (3.3).
- **Existing tests whose expectations change:** none.
  - `Test-EditorTextBox.ps1`, `Test-TestAutomation.ps1 -Expect Present` and every Word check of DEVELOPMENT.md
    "Story conversion checks" ran on a test automation build of the prototype (log `probes/suite-prototype.log`,
    2026-12-30): all passed. `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1` and `Test-MessageRecorder.ps1` are
    not in that log; none of the three starts Word or runs the add-in's conversion (`Test-ConversionHarness.ps1`
    drives a stand-in automation object, `Test-MessageRecorder.ps1` only the message recorder).
  - That run used the first prototype, which counted the characters of `Range.Text` instead of walking positions
    (3.2). The current `probes/prototype.diff.txt` differs from it only inside `ExcludeOuterWhiteSpace`; the probe
    gives the same results as the first prototype for every case without hidden text. The final validation runs every
    Word check again on the implementation.
  - Core is not changed.

## 5. Non-goals

- Display results: the selection is replaced as today, white space included (D1, D3, D4).
- A display LaTeX selected without the white space around it in its paragraph (`  \[x\]  ` with only `\[x\]`
  selected) gives an inline equation between the spaces on main (probe case D2). That is not changed here.
- Paste LaTeX and the LaTeX editor: their LaTeX does not come from the selection, and they replace the selection as a
  paste does.
- No change to what the readers trim. White space inside the LaTeX, and the error positions, stay as they are.
- No other use of the `FinalPieces` fix: callers keep their logic.
- Hidden text inside the LaTeX, or hidden text shown on screen: the readers see what `Range.Text` gives, as today.

**Later note (2026-12-30)**: The item "A display LaTeX selected without the white space around it in its paragraph" is resolved: a display equation now takes the plain white space left in its paragraph, and the conversion is refused when anything else lies there, in task 20261230-display-spaces (issue #78).

## 6. Implementation freedom

- The form of the loops in `ExcludeOuterWhiteSpace`, whether it logs (`DebugLog.Write`), and how the two calls are
  placed in `ConvertOrPaste` (within 3.2).
- The helper functions of the new check, and how it builds each document (within the case table below).

## 7. Acceptance criteria

Expected values are copied from `probes/result-prototype.txt`; `𝑥` is U+1D465 (two UTF-16 units in `Range.Text`,
two positions in Word). Probe cases: T1–T11 are S1–S11, T12 S12, T13 S12c, T14 S13, T15 S14, T16 S15, T17 S16,
T18 S17, T19 S18, T20 S19, T21 S20, T22 D1, T23 D3, T24 D4, T25 S16e, T26 S16f, T27 S22, T28 S23, T29 S24, T30 S21, T31 S21b and T32 S21c. "Main" values are from the same
cases in `probes/result-current.txt`.

Notation in the table: `¶` is U+000D (paragraph mark), `¤` U+0007 (end-of-cell mark, as `Format-StoryText` writes
them), `<TAB>` U+0009, `<U+000B>` and `{U+XXXX}` the character with that code point.

Every case is in `Test-SelectedSpace.ps1`. Unless the row says otherwise, each case:
1. creates a new document with `Content.Text` set to *Document*;
2. builds the selection from *Selected*, given as a range of positions;
3. converts it with `Invoke-Conversion` and expects no message;
4. compares `Content.Text`, the equations (`OMaths.Count`, each `Type` and `Range` start–end) and the selection
   (start–end);
5. undoes once (`Undo(1)`) and compares `Content.Text` with its value read just before the conversion (for T1
   `see $x$ here¶`: *Document* plus the final paragraph mark). For T20 it compares the footnote's `Range.Text` the
   same way.

"Tracked" means `TrackRevisions` is set to true right after step 1 (so the document's text is not a tracked
insertion), before any edit the row lists and before the selection is made. For tracked cases the check also compares:
- `Revisions` as `type@start-end[text]`, in document order;
- the text after `Revisions.AcceptAll()`, which it then undoes;
- after the Undo of step 5, `Revisions.Count`.

"Hidden text not shown" means: after step 1, the check saves the active window's `View.ShowHiddenText` and
`View.ShowAll`, sets both to false, and sets them back to the saved values when the case ends, failed or not (they are
Word settings that last beyond the document). "With hidden text shown" is `Content.Text` read with
`ShowHiddenText` set to true for that read only. In these cases `Content.Text` before the conversion, which step 5
compares with, is read with hidden text not shown.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| T1 | Document `see $x$ here`; selected 4–8 (`$x$ `) | Text `see 𝑥 here¶`; one equation, type 1 (inline), 4–6; selection 6–6 | R1, R2 | Automated |
| T2 | Document `see $x$ here`; selected 3–7 (` $x$`) | Text `see 𝑥 here¶`; inline 4–6; selection 6–6 | R1, R2 | Automated |
| T3 | Document `see $x$ here`; selected 3–8 (` $x$ `) | Text `see 𝑥 here¶`; inline 4–6; selection 6–6 | R1 | Automated |
| T4 | Document `see  $x$  here` (two spaces each side); selected 3–10 | Text `see  𝑥  here¶`; inline 5–7; selection 7–7 | R1 | Automated |
| T5 | Document `see<TAB>$x$<TAB>here`; selected 3–8 | Text `see<TAB>𝑥<TAB>here¶`; inline 4–6; selection 6–6 | R1 | Automated |
| T6 | Document `see{U+3000}$x${U+3000}here`; selected 3–8 | Text `see{U+3000}𝑥{U+3000}here¶`; inline 4–6; selection 6–6 | R1 | Automated |
| T7 | Document `see{U+00A0}$x${U+00A0}here`; selected 3–8 | Text `see{U+00A0}𝑥{U+00A0}here¶`; inline 4–6; selection 6–6 | R1 | Automated |
| T8 | Document `see $x$<U+000B>here` (manual line break); selected 4–8 (`$x$` and the break) | Text `see 𝑥<U+000B>here¶`; inline 4–6; selection 6–6 | R1 | Automated |
| T9 | Document `see $x$¶next`; selected 4–8 (`$x$` and the paragraph mark) | Text `see 𝑥¶next¶`; 2 paragraphs; inline 4–6; selection 6–6 (unchanged from main) | R1 | Automated |
| T10 | Document `first¶$x$ next`; selected 5–9 (the first paragraph's mark and `$x$`) | Text `first¶𝑥 next¶`; 2 paragraphs; inline 6–8; selection 8–8. (Main: `first𝑥¶ next¶`, the equation moved into the first paragraph) | R1 | Automated |
| T11 | Document `see x here`; selected 4–6 (`x `, undelimited) | Text `see 𝑥 here¶`; inline 4–6; selection 6–6 | R1 | Automated |
| T12 | Document `a¶$x$ ¶b`; selected 2–6 (`$x$ `, the paragraph's whole text) | Text `a¶𝑥 ¶b¶`; 3 paragraphs; inline 2–4; selection 4–4. (Main: `a¶𝑥¶b¶`, type 0; selecting only `$x$` gives the new result on main too, probe S12b) | R1 | Automated |
| T13 | Document `a¶$x$ ¶b`; selected 2–7 (the whole paragraph with its mark) | Text `a¶𝑥 ¶b¶`; 3 paragraphs; inline 2–4; selection 4–4. (Main: `a¶𝑥¶b¶`, type 0) | R1 | Automated |
| T14 | Document `see \TeX here`; selected 4–9 (`\TeX `) | Text `see TEX here¶` (the logo's letters as Word gives them in `Content.Text`); no equation; selection 7–7 | R1, R2 | Automated |
| T15 | Document `\begin{equation}\label{a}x\end{equation}¶see \ref{a} here`; the first paragraph converted (whole paragraph selected); then the 8 positions from the second paragraph's start + 4 (`\ref{a} `) selected and converted | `Content.Text` ends with `¶see 1 here¶`; one equation, type 0; selection 73–73. After one Undo `Content.Text` ends with `¶see \ref{a} here¶` | R1 | Automated |
| T16 | Tracked; document `see $x$ here`; selected 4–8 | Text `see 𝑥$x$ here¶`; inline 4–6; selection 6–6; revisions `1@4-6[𝑥]`, `2@6-9[$x$]`; accepted `see 𝑥 here¶`; after Undo 0 revisions. (Main: `2@6-10[$x$ ]`, accepted `see 𝑥here¶`) | R1 | Automated |
| T17 | Tracked; document `see $x$ zhere`; `Range(8, 9).Delete()` (z tracked as deleted); selected 4–9 (`$x$ ` and the deleted z) | Text `see 𝑥$x$ zhere¶`; inline 4–6; selection 6–6; revisions `1@4-6[𝑥]`, `2@6-9[$x$]`, `2@10-11[z]`; accepted `see 𝑥 here¶`; after Undo 1 revision. (Main, `result-current.txt` S16: `2@6-11[$x$ z]`, accepted `see 𝑥here¶`; the prototype without the `FinalPieces` fix also deleted the space, WORD-BEHAVIOR.md) | R1, R5 | Automated |
| T18 | Tracked; document `see $x$here`; `Range(7, 7).InsertAfter(' ')` (tracked insertion); selected 4–8 | Text `see 𝑥$x$ here¶`; inline 4–6; selection 6–6; revisions `1@4-6[𝑥]`, `2@6-9[$x$]`, `1@9-10[ ]`; accepted `see 𝑥 here¶`; after Undo 1 revision | R1 | Automated |
| T19 | New empty document; a 1×2 table at `Range(0, 0)`; cell (1,1) text ` $x$ `; the cell's whole range selected | Text ` 𝑥 ¶¤¶¤¶¤¶` as `Format-StoryText` writes it, that is the cell, the second cell, the row end and the final mark; inline 1–3; selection 3–3. (Main: `𝑥¶¤…`, type 0) | R1 | Automated |
| T20 | Document `body`; a footnote at `Range(4, 4)` with text `see $x$ here`; the footnote's positions start + 4 to start + 8 (`$x$ `) selected | The footnote's `Range.Text` is `see 𝑥 here`; 1 equation in it; selection 8–8 | R1, R2 | Automated |
| T25 | Tracked; document `see $x$z here`; `Range(7, 8).Delete()` (z tracked as deleted, between the LaTeX and the space); selected 4–9 (`$x$`, the deleted z and the space) | Text `see 𝑥$x$z here¶`; inline 4–6; selection 6–6; revisions `1@4-6[𝑥]`, `2@6-10[$x$z]` (Word reports the two adjacent deletions as one); accepted `see 𝑥 here¶`; after Undo 1 revision. (Main: `2@6-11[$x$z ]`, accepted `see 𝑥here¶`) | R1, 3.2 | Automated |
| T26 | Tracked; document `see z$x$ here`; `Range(4, 5).Delete()` (z tracked as deleted); selected 4–8 (the deleted z and `$x$`, no white space) | Text `see z𝑥$x$ here¶`; inline 5–7; selection 7–7; revisions `2@4-5[z]`, `1@5-7[𝑥]`, `2@7-10[$x$]`; accepted `see 𝑥 here¶`; after Undo 1 revision (the same on main) | R1, 3.2 | Automated |
| T21 | Document `see $x^^$ here`; selected 4–10 (`$x^^$ `) | One message, as the harness records it (lines joined by ` / `, as in `Test-PasteLatex.ps1`, with the `CorrectEqn: ` prefix): `CorrectEqn: Missing argument: ^ / x^⟨here⟩^`; text unchanged; no equation; selection 4–10. Step 5 is not run: the conversion adds no undo record (in the probe, `Undo(1)` undid setting the document's text instead) | R4 | Automated |
| T27 | Document `see $x$ here`; `Range(7, 8).Font.Bold = $true` (the space after `$x$` bold); selected 4–8 | Text `see 𝑥 here¶`; inline 4–6; selection 6–6; `Range(6, 7)` is ` ` with `Font.Bold` -1 (true). (Main: `see 𝑥here¶`, the bold space gone) | R1 | Automated |
| T28 | Document `see \ref{zz} here` (no label `zz` in the document); selected 4–13 (`\ref{zz} `) | One message `CorrectEqn: Label not found: zz`; text unchanged; no equation; selection 4–13 (the whole original selection). Step 5 is not run (no undo record, as T21) | R4 | Automated |
| T29 | Tracked; document `first¶$x$ next`; selected 5–9 (the first paragraph's mark and `$x$`) | Text `first¶𝑥$x$ next¶`; 2 paragraphs; inline 6–8; selection 8–8; revisions `1@6-8[𝑥]`, `2@8-11[$x$]`; accepted `first¶𝑥 next¶`; after Undo 0 revisions. (Main: `first𝑥¶¶$x$ next¶`, 3 paragraphs, revisions `1@5-8[𝑥¶]`, `2@8-12[¶$x$]`, accepted `first𝑥¶ next¶`) | R1 | Automated |
| T30 | Hidden text not shown (see above); document `see  h $x$ here` with `Range(5, 6)` (`h`) hidden; selected 4–10 (space, hidden `h`, space, `$x$`) | `Content.Text` `see   𝑥 here¶` (the hidden `h` left out); inline 7–9; selection 9–9; with hidden text shown, `Content.Text` `see  h 𝑥 here¶`. (Main: `see 𝑥 here¶`, both spaces and the `h` replaced) | R1 | Automated |
| T31 | Hidden text not shown; document `see $x$ h here` with `Range(8, 9)` hidden; selected 4–10 (`$x$`, space, hidden `h`, space) | `Range(8, 9).Text` empty before the conversion; `Content.Text` `see 𝑥  here¶`; inline 4–6; selection 6–6; with hidden text shown `see 𝑥 h here¶`. (Main: `see 𝑥here¶`) | R1 | Automated |
| T32 | Hidden text not shown; document `see h$x$ here` with `Range(4, 5)` hidden; selected 4–8 (hidden `h` and `$x$`) | `Content.Text` `see 𝑥 here¶`; inline 5–7; selection 7–7; with hidden text shown `see h𝑥 here¶`. (Main: inline 4–6, the `h` replaced) | R1 | Automated |
| T22 | Document `a¶  \[x\]  ¶b`; selected 2–12 (the paragraph with its mark) | Text `a¶𝑥¶b¶`; one equation, type 0, 2–4; selection 5–5 (as main) | R3 | Automated |
| T23 | Document `a¶\[x\] ¶b`; selected 2–8 (`\[x\] `) | Text `a¶𝑥¶b¶`; type 0, 2–4; selection 5–5 (as main) | R3 | Automated |
| T24 | Document `a¶x ¶b`; selected 2–4 (`x `, undelimited, covers the paragraph) | Text `a¶𝑥¶b¶`; type 0, 2–4; selection 5–5 (as main) | R3 | Automated |
| M1 | Claude, hidden Word: the probe `probes/selected-space.ps1` on a test automation build of the implementation | Its output equals `probes/result-prototype.txt`, apart from the `(N ms)` lines and the first line (Word's version) | R1–R5 | Manual (Claude) |
| M2 | Tester, Word with the add-in (normal build), UI in Japanese. Common start: close Word; start Word with a blank document; on 校閲, 変更履歴の記録 off; input mode 半角英数. "Type" means pressing the keys without clicking first. Type `see $x$ here` in the document. Press **Home**, then **→** 4 times, then **Shift+→** 4 times (`$x$ ` selected). Click **挿入 → LaTeX → LaTeX → 数式** (the button 「LaTeX → 数式」 in the LaTeX group of the 挿入 tab). Close Word without saving | The line reads `see 𝑥 here`: the equation, then a space, then `here` (Word may have capitalized `See`). No message box | R1 | Manual |

Notes on T15: the first conversion inserts the numbered equation; its `Content.Text` and positions are those of the
probe (S14). T15 checks the reference conversion only through the end of `Content.Text`, the equation count and type,
and the selection.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release
# every command of DEVELOPMENT.md "Story conversion checks", Test-SelectedSpace.ps1 included
# M1: tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 600 .agents/tasks/20261230-selected-space/probes/selected-space.ps1 -Bin CorrectEqn/bin/Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1`, the Word checks and M1,
  Claude asks the human for a standing task: do not type and do not start Word until Claude reports the end.
- The last two commands restore the normal add-in build.
- M2 is run by the human on the normal build, after the automated validation.

## 9. Open questions

- None.

Decided on 2026-12-30 by the human:
- Q1 of the draft (a paragraph or cell whose whole text is the LaTeX plus white space, T12, T13, T19): option A, keep
  the white space there too. The equation is then inline, as on main when only the LaTeX is selected; on main the
  whole selection was replaced and Word showed the lone equation as a display equation (type 0).
- Q2 of the spec review (the selection after an unexpected insertion failure that is rolled back): option A.
  `InsertionState` keeps the narrowed range, so after `Rollback` the core is selected, not the whole original
  selection. R4's "selection after an error or refusal" means a LaTeX error or a refusal, not an unexpected failure.
