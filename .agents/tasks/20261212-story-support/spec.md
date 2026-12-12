# Convert in footnotes, endnotes, text boxes, headers, footers and comments

- Status: Approved
- Task ID: 20261212-story-support
- Branch: agents/story-support

---

## 1. Objective

Conversion was written for the main text, but it already runs in every other kind of Word story (footnotes, endnotes,
text boxes, headers, footers, comments). There it misbehaves, and a reference conversion writes into the **main text**.
After this change, conversion in those stories is supported: every story gives the same results as the main text,
except for automatic equation numbers, which are refused outside the main text.

Current behavior, measured with `tools/Test-StoryConversions.ps1` (Debug build, 2026-12-12; each case in a new
document; "sibling" = a second footnote, comment, text box, or the header/footer of another section or of the first
page, holding other text):

| ID | Case | Observed |
|----|------|----------|
| E1 | `\ref` / `\eqref` in any non-main story, plain main text at the same positions | The REF field is added to the **main text** at the story's positions (`Body text` → `Body te1t`); the story gets the plain placeholder `(X)`. One undo restores both |
| E2 | Same, the main equation at those positions | Main equation's number became `(エラー! 参照元が見つかりません。)` (text box, header, footer); or an unexpected error (NullReference) and the selection jumped to the main text (footnote, endnote, comment) |
| E3 | Inline equation in the middle of a paragraph, any non-main story | Converted, but an extra paragraph mark is left after the equation (`see 𝑥² ¶ here`) |
| E4 | `see $\alpha+\beta+\gamma+\delta$ and $y$ end` with `$y$` already converted, convert the first; in the second text box, or the header/footer of section 2 | The caret lands after `𝑦`, not after the converted equation (correct in the first text box / section 1) |
| E5 | `\[a+b\]` as the last paragraph of a footnote, endnote or comment that has a sibling after it | No paragraph is added; the caret moves into the sibling note / comment |
| E6 | `\begin{equation}…\end{equation}` in a footnote, endnote, comment or text box | Numbered `(1)` independently of the main text's numbers (Word counts `SEQ` per story) |
| E7 | Same in a header or footer | The number shows `エラー! メイン文書しかありません。` (`SEQ` does not work there) |
| E8 | Display equation in the first paragraph of a footnote, endnote or comment | Refused: "Select the whole paragraph…" (the paragraph starts with the reference mark) |
| E9 | `\[ y \tag{A}\label{eq:t} \]` in a footnote, text box, header or comment | Converted; the bookmark is found by `Document.Bookmarks`, `\eqref{eq:t}` in the main text shows `(A)`, and the same label in the main text is refused as already used |
| E10 | Everything else (error messages, undo, linked headers, first-page headers) | Same as the main text |

Causes (code): `Document.Range(start, end)`, `Document.Paragraphs`, `Document.Fields` and
`Document.StoryRanges[type]` address the main text or the **first** story of a type, not the story being converted;
`Paragraph.Next()` crosses from one note or comment into the next; reference fields are updated in the main text only.

## 2. Requirements

- R1: A conversion changes only the story instance it runs in (the note, comment, text box, or the header/footer of
  that section and kind). It never writes to the main text or to a sibling story, except for the reference updates
  of R6. A header or footer linked to the previous section is the same story as that section's, so both show the
  change (Word's own behavior).
- R2: In every story, inline equations, display equations, `\tag{…}`, labels on tagged rows, references and error
  messages behave as in the main text: same result, same caret placement (spec 20261211-caret-after-conversion), one
  undo step, and the document unchanged on errors.
- R3: Automatic equation numbers (`equation`, `align`, `gather` rows without `\notag`/`\nonumber`) are refused outside
  the main text with a message saying so; the document is not changed.
- R4: A display equation that is the last paragraph of its note or comment gets a new empty paragraph inside that note
  or comment, and the caret goes there; the caret never moves into another note or comment.
- R5: A display equation in the first paragraph of a footnote, endnote or comment stays refused with the existing
  "Select the whole paragraph…" message (E8).
- R6: When a conversion renumbers equations, CorrectEqn's reference fields are updated in every story of the document
  (main text, notes, comments, every text box, every header and footer), not only in the main text.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Story handling (externally observable)

- "Main text" is `WdStoryType.wdMainTextStory`. Every other story type is "outside the main text", including text
  boxes anchored in the main text.
- Every position-based range the conversion makes (placeholder of a reference, extra paragraph mark, rollback
  selection, change check, inserted range, story length, paragraph count) is made in the story of the converted range,
  from that range (`Duplicate` + `SetRange`, `Expand(wdStory)`), never through `Document.Range`,
  `Document.Paragraphs`, `Document.Fields` or `Document.StoryRanges[type]`.
- The next paragraph used for the caret after a display equation must be in the same container: same table cell
  (existing rule), and for footnotes, endnotes and comments the same note or comment. Otherwise the equation is the
  last paragraph and R4 applies (add the paragraph with `InsertParagraphAfter`, as today).
- If `InsertParagraphAfter` did not add a paragraph (the story's paragraph count did not go up; seen for the last
  paragraph of a comment followed by another comment), insert a paragraph mark at the end of the equation paragraph's
  content instead (collapsed range at the paragraph's `End - 1`, `InsertBefore("\r")`), inside the same undo record.
  (Amended with the human's approval on 2026-12-12, option A, after review.)
- Whether the converted paragraph is the last of its note or comment is decided before the document is changed:
  right after an edit, Word's `Footnote.Range` / `Endnote.Range` / `Comment.Range` can be wrong (a note's equation
  reported in the next note's range).

### 3.2 Automatic numbers outside the main text (R3)

- Condition: the converted range is outside the main text and the converted paragraph has an automatic number (the
  same test `UpdateEquationNumbers` uses: an `instrText` in the converted OMML).
- Checked after reading the equation (and after an approximation question, if any) and before the "label already
  used" check; nothing is written and no undo record is opened.
- New string `AutomaticNumberOutsideMainText`, shown with the existing error box (`ShowError`), without an error
  position:
  - Japanese: `自動の式番号は本文でのみ使えます。番号には \tag{…} を使うか、番号の付かない * 付きの環境を使ってください。`
  - English: `Automatic equation numbers can only be used in the main text. Use \tag{…} for a number, or a starred environment for none.`
- Debug log: `Refused: automatic number outside the main text` (like the other refusals).
- `\tag{…}`, `\tag*{…}`, labels on tagged rows, starred environments and rows that are all `\notag`/`\nonumber` stay
  allowed in every story (E9).

### 3.3 Reference update (R6)

- `UpdateEquationNumbers` still updates only `SEQ Equation` fields of the main text (numbers exist only there now).
- It then updates CorrectEqn's REF fields (same exact-code test as today) in every story: every entry of
  `Document.StoryRanges` and its `NextStoryRange` chain.

### 3.4 Structure

- Project: `CorrectEqn` (add-in): `LatexSelectionConverter` (and its nested `InsertionState`), `UiStrings` (one new
  string, both languages).
- No change to Core, the OMML, field codes or bookmark names.
- `README.md` / `README.ja.md`:
  - Usage: conversion works in the main text, footnotes, endnotes, text boxes, headers, footers and comments;
    automatic numbers only in the main text (use `\tag{…}` elsewhere).
  - Replace the sentence "fields in headers, footnotes or text boxes are not updated" (and its Japanese counterpart):
    reference fields are updated in every story; equation number fields only exist in the main text.
- `docs/DEVELOPMENT.md`:
  - Design rules: the field-update rule says REF fields are updated in every story; add the story rule of 3.1
    (positions only within the converted range's story).
  - Tools table: add `tools/ConversionHarness.ps1` and `tools/Test-StoryConversions.ps1`, and a short section on
    running the story check (Word must be closed; it starts its own hidden Word; message boxes are answered
    automatically and may flash on screen).
- `tools/Test-StoryConversions.ps1` and `tools/ConversionHarness.ps1`: maintained by Claude (expected results of §7),
  **not edited by Codex**.

## 4. Constraints

- Compatibility: results in the main text are unchanged (same OMML, fields, caret, undo).
- Dependencies: none added.
- Design rules (docs/DEVELOPMENT.md):
  - One conversion is one undo step (`UndoRecord` custom record); on failure the document is left unchanged.
  - The add-in writes nothing to the document except the converted equation, reference fields, and updated results of
    CorrectEqn's own fields (`SEQ Equation` in math zones of the main text, exact-form REF fields).
  - Do not change Word application-wide settings.
  - User-facing strings live in `UiStrings`, Japanese and English. Code and comments in English.
  - Debug log: every refusal writes `Refused: <reason>`; log message arguments avoid COM calls where possible and
    never let them throw into the conversion (they are inside the `DebugLog` lambdas).
- Conventions: follow `.editorconfig`; `dotnet format` reports no changes. Keep CRLF and each file's encoding.

## 5. Non-goals

- No automatic numbering outside the main text (no per-story numbering, no `SEQ` in headers).
- No change to E8 (first paragraph of a note or comment).
- No support work for footnote/endnote separator and continuation-notice stories, or for text inside drawing
  canvases / SmartArt; they are not tested.
- No change to the Labels window, macro file, update or help commands.
- No refactoring of unrelated code.

## 6. Implementation freedom

- How the story of the converted range is kept and re-measured (within 3.1), and how "the same note or comment" is
  tested.
- Helper names and splitting inside `LatexSelectionConverter`.

## 7. Acceptance criteria

The add-in has no automated test project. Cases A1–A12 are run by `tools/Test-StoryConversions.ps1` against the built
add-in in a hidden Word, and checked by the script against the expected results below (it reports each failure).
Story kinds: Main; Footnote, Endnote, Comment (with "2" variants that have a sibling after them); TextBox, TextBox2
(the second of two); Header, Footer (section 1); Header2, Footer2 (section 2, not linked); HeaderLinked (section 2,
linked to section 1); HeaderFirstPage. "Notes" = Footnote*, Endnote*, Comment*. For every case and kind unless stated:
no story other than the converted one changes, the caret is in the converted note/comment/box/header, and one undo
restores every story.

| ID | Case (story text; converted) | Expected result | Requirement | Verification |
|----|------------------------------|-----------------|-------------|--------------|
| A1 | `see $x^2$ here`; select `$x^2$`, and (separately) caret inside it | Inline equation; paragraph count unchanged (no extra paragraph mark); caret right after the equation | R1, R2 | Automated (script) |
| A2 | `see $x^2$` (ends the paragraph) | As A1 | R2 | Automated (script) |
| A3 | `see $\alpha+\beta+\gamma+\delta$ and $y$ end`, `$y$` converted first; convert the first | Caret right after the converted equation, before ` and` | R1, R2 | Automated (script) |
| A4 | `\[a+b\]` / `next` (first paragraph) | Main, text boxes, headers, footers: display equation, caret at the start of `next`. Notes: refused with "Select the whole paragraph…", nothing changes | R2, R5 | Automated (script) |
| A5 | `intro` / `\[a+b\]` (last paragraph) | Display equation; one new empty paragraph after it in the same note/comment/box/header; caret there; the sibling is unchanged | R2, R4 | Automated (script) |
| A5b | `intro` / `\[a+b\]` / `next` | Display equation; caret at the start of `next`; no paragraph added | R2, R4 | Automated (script) |
| A6 | `\begin{equation}\label{eq:s} y \end{equation}` / `next` | Main: `(1)`. Notes: refused with "Select the whole paragraph…". Others: refused with the R3 message. Refusals change nothing | R3, R5 | Automated (script) |
| A7 | `intro` / the same equation / `next`; also with a numbered equation `(1)` already in the main text | Main: `(1)` (and `(2)` after the existing one). All other kinds: refused with the R3 message, nothing changes | R3 | Automated (script) |
| A8 | `intro` / `\[ y \tag{A}\label{eq:t} \]` / `next`; then `\eqref{eq:t}` in the main text | Display equation with `(A)` in every kind; the main-text reference shows `(A)` | R2 | Automated (script) |
| A9 | Numbered `eq:m` (1) in the main text; `see \eqref{eq:m} here` in the story; also with the main text long enough to cover the story's positions | `see (1) here` with a REF field in the story; main text unchanged; caret right after `)` | R1, R2 | Automated (script) |
| A10 | A9, then a new numbered equation converted in the main text before `eq:m` | The story's reference shows `(2)` | R6 | Automated (script) |
| A11 | `see $\foo$ here` | Unsupported-command message; nothing changes | R2 | Automated (script) |
| A12 | Header2 / Footer2 / HeaderFirstPage: A1, A3, A5 | Section 1's (or the primary) header/footer text unchanged; HeaderLinked changes the one shared header | R1 | Automated (script) |
| M1 | `R:\word-is-incredible.docx`: convert the inline equation in the footnote | No paragraph break after the equation; typed text continues after it | R2 | Manual |
| M2 | In Word's UI: two text boxes; convert in the second (A3, A5) | As A3, A5 | R1, R2 | Manual |
| M3 | In Word's UI: two sections with a different header in section 2 (double-click into it); convert A1 and `\eqref{eq:m}` there | As A1, A9; section 1's header unchanged | R1, R2 | Manual |
| M4 | A footnote with `\begin{equation}…\end{equation}` in its second paragraph | The R3 message; the footnote unchanged | R3 | Manual |
| M5 | Labels window on a tagged equation with `\label` in a footnote | Shows `(A)  eq:t` | R2 | Manual |
| M6 | A comment (Word's comment card or the Reviewing Pane): select `$x^2$` in it and convert | Converted in the comment as A1; if Word does not give the add-in a selection inside the comment, nothing in the document changes | R1, R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here; Claude runs MSBuild (Release and Debug), `tools/Test-DebugLog.ps1` for both
builds, and `tools/Test-StoryConversions.ps1 -Configuration Release` (Word must be closed; the human is asked first).
M1–M6 are checked by the human in Word with the Debug build.

## 9. Open questions

(none; Q1–Q4 decided by the human on 2026-12-12: fix every story rather than refuse; refuse automatic numbers outside
the main text; keep E8; update references in every story. Also asked: cover sections and several text boxes.)
