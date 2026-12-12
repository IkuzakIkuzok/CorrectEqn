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
| E11 | (found in manual check M5, 2026-12-12) Any conversion whose range reaches the end of the **last paragraph of a footnote or endnote** (`see $x^2$` as the whole note, `\[a+b\]` as its last paragraph), converted with the add-in | `InsertXML` places the result outside the note: right after it, `Footnotes(1).Range` no longer contains it. Saved and reopened, it is **lost** (one note) or **moved into the next note** (two notes); in the interactive Word the equation vanished and could not be undone. Word's own `OMaths.Add` + `InsertParagraphAfter` at the same place, and the add-in in the middle of a note, in text boxes, headers, comments and the main text, keep the result |
| E12 | Same, after first adding an empty paragraph after the note's last paragraph, then converting; for an inline equation, then deleting the converted paragraph's mark again | With `InsertBefore("\r")` right before the last paragraph's mark: saved and reopened, the result stays in its note, and a following note is unchanged (footnotes and endnotes, one and two notes, inline and display). With `InsertParagraphAfter` (on the story's or the note's paragraph): the same with one note, but with a following note the new paragraph goes to the start of the next note and the result still moves there (corrected 2026-12-12 with the human's approval; the first version of this row claimed two notes were checked) |
| E13 | (manual check M6) Conversion in a comment of Word's current ("modern") comments | While the comment is being edited, the selection the add-in sees is in the main text ("no equation at the cursor"). In a posted comment the conversion runs, but the comment card can no longer show the comment ("content not supported yet"); the equation is only visible in the Revisions pane |

Causes (code): `Document.Range(start, end)`, `Document.Paragraphs`, `Document.Fields` and
`Document.StoryRanges[type]` address the main text or the **first** story of a type, not the story being converted;
`Paragraph.Next()` crosses from one note or comment into the next; reference fields are updated in the main text only.

## 2. Requirements

- R1: A conversion changes only the story instance it runs in (the note, text box, or the header/footer of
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
- R7: Every successful conversion survives saving and reopening: the result stays in the note, box, header or
  footer it was converted in, with its tag, bookmark and reference fields. A conversion at the end of a footnote or
  endnote leaves no temporary paragraph behind, is undone by one undo together with everything it did, and on
  failure or refusal leaves no change. (Added with the human's approval on 2026-12-12, after M5.)
- R8: Conversion in comments is refused with a message; the document is not changed (E13).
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
- Whether the converted paragraph is the last of its note or comment is decided before the document is changed
  (after `InsertXML` at a note's end the result is no longer inside the note, E11; with 3.5 this no longer happens,
  but the decision stays before the change).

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

### 3.5 End of a footnote or endnote (R7, E11, E12)

- Condition: the converted range is in a footnote or endnote, and its last paragraph is the last paragraph of that
  note (decided before the document is changed, as in 3.1). Applies to equation conversion (`InsertXML`) only: a
  reference converted at a note's end keeps its field after saving and reopening (story check case ReferenceAtEnd,
  2026-12-12), so reference conversion is unchanged.
- Inside the conversion's custom undo record and before `InsertXML`: add an empty paragraph after that paragraph by
  inserting a paragraph mark right before the paragraph's own mark (`InsertBefore("\r")` on the collapsed range at
  the paragraph's `End - 1`; not `InsertParagraphAfter`, see E12): the temporary paragraph. If the story's paragraph
  count did not go up, throw: the existing failure path rolls the conversion back and shows the unexpected-error
  message.
- Display equation: the temporary paragraph is the paragraph after the equation; the caret goes to its start (R4).
  No further paragraph is added.
- Inline equation: after the insertion and the existing extra-paragraph-mark removal, delete the paragraph mark that
  ends the converted paragraph (the character right before the temporary paragraph), so the temporary paragraph
  merges back and the paragraph count equals the count before the conversion. This deletion is a document change:
  its failure goes to the existing failure path (rollback), like `InsertParagraphAfter` of R4.
- Refusals and parse errors happen before the undo record is opened, so no temporary paragraph is ever added for
  them. Any failure after it rolls back the whole custom record, temporary paragraph included.

### 3.6 Comments (R8)

- At the start of a conversion, when the selection is in `wdCommentsStory`: refuse before anything else is read or
  changed (no macro file, no parsing, no undo record).
- New string `ConversionInComment`, shown with `ShowError`:
  - Japanese: `コメント内では変換できません。`
  - English: `Conversion is not available in comments.`
- Debug log: `Refused: comment`.
- The note/comment code of 3.1 may keep its comment branch; it is no longer reached.

### 3.3 Reference update (R6)

- `UpdateEquationNumbers` still updates only `SEQ Equation` fields of the main text (numbers exist only there now).
- It then updates CorrectEqn's REF fields (same exact-code test as today) in every story: every entry of
  `Document.StoryRanges` and its `NextStoryRange` chain.

### 3.4 Structure

- Project: `CorrectEqn` (add-in): `LatexSelectionConverter` (and its nested `InsertionState`), `UiStrings` (two new
  strings, both languages).
- No change to Core, the OMML, field codes or bookmark names.
- `README.md` / `README.ja.md`:
  - Usage: conversion works in the main text, footnotes, endnotes, text boxes, headers and footers, not in comments;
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
linked to section 1); HeaderFirstPage. "Notes" = Footnote*, Endnote*. Comment* expect the R8 refusal in every case
(A16). For every case and kind unless stated: no story other than the converted one changes, the caret is in the
converted note/box/header, one undo restores every story, and (A13) the document saved as .docx and reopened keeps the
result.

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
| A13 | Every successful case of A1–A12, and again after the follow-ups of A8 and A10: save as .docx, reopen | Every story has the same text as before saving; the converted note (`Footnotes(1)` / `Endnotes(1)`) holds the equation (same equation count) and the sibling note holds none; the same bookmarks exist; REF fields keep their codes and results | R7 | Automated (script) |
| A14 | Notes: A2 (`see $x^2$` as the whole note) and A5; also `\[ y \tag{A}\label{eq:t} \]` as the note's last paragraph, then `\eqref{eq:t}` in the main text | A2: paragraph count unchanged (no temporary paragraph left). A5: exactly one new empty paragraph after the equation, inside the note. One undo restores every story (equation and paragraph steps together). Tagged: `(A)`, bookmark and main-text reference survive A13 | R4, R7 | Automated (script) |
| A15 | Notes, at the note's end: `see $\foo$` (error) and `see $a\shortmid b$` with the approximation declined | Message (and question) as in the main text; every story unchanged, no temporary paragraph | R7 | Automated (script) |
| A16 | Comment, Comment2: every case | The R8 message; nothing changes | R8 | Automated (script) |
| A17 | A failure after the temporary paragraph was added (cannot be forced from outside) | Code review: the temporary paragraph is added inside the custom undo record; every later failure reaches the rollback, whose change check sees the paragraph | R7 | Review (Claude) |
| M1 | `R:\word-is-incredible.docx`: convert the inline equation in the footnote | No paragraph break after the equation; typed text continues after it | R2 | Manual |
| M2 | In Word's UI: two text boxes; convert in the second (A3, A5) | As A3, A5 | R1, R2 | Manual |
| M3 | In Word's UI: two sections with a different header in section 2 (double-click into it); convert A1 and `\eqref{eq:m}` there | As A1, A9; section 1's header unchanged | R1, R2 | Manual |
| M4 | A footnote with `\begin{equation}…\end{equation}` in its second paragraph | The R3 message; the footnote unchanged | R3 | Manual |
| M5 | Labels window on a tagged equation with `\label` in a footnote | Shows `(A)  eq:t` | R2 | Manual |
| M6 | A posted comment: select `$x^2$` in it and convert | The R8 message; the comment unchanged | R8 | Manual |
| M7 | Steps in §7.1 | As stated there | R7 | Manual |

### 7.1 Manual check M7 (end of footnotes, save and reopen)

Debug build in Word. "Save, close, reopen" means: save as .docx, close the document, open it again.

1. New document, one footnote whose only text is `see $x^2$`. Caret inside `$x^2$`, convert. Type `Z`: it follows
   the equation in the same paragraph; the footnote has one paragraph (show ¶ marks). Ctrl+Z twice (once for `Z`,
   once for the conversion): `see $x^2$` is back, still one paragraph. Convert again, save, close, reopen: the
   equation is still in the footnote.
2. Same document, footnote 1 continued by a second paragraph `\[ y \tag{A}\label{eq:t} \]` (the footnote's last
   paragraph). Convert it: the equation shows `(A)` and the caret is in a new empty paragraph inside the footnote.
   Ctrl+Z once: `\[ y \tag{A}\label{eq:t} \]` is back and the empty paragraph is gone. Convert again. In the main
   text, convert `\eqref{eq:t}`: shows `(A)`. Save, close, reopen: the footnote still has the equation with `(A)`,
   the main-text reference still shows `(A)`, Labels window on the equation shows `(A)  eq:t`.
3. Add a second footnote after the first with any text. In footnote 1, after the equation, add a paragraph
   `see $w$` and convert it (end of footnote 1). Save, close, reopen: `w` is in footnote 1, footnote 2 unchanged.
4. Repeat step 1 in an endnote. (If step 2 is repeated there too, `eq:t` is refused as already used: labels are
   shared by the whole document. Use another label. Checked by the human on 2026-12-12.)
5. At the end of a footnote, convert `see $\foo$` (error) and `see $a\shortmid b$` answering No: the footnote is
   unchanged and has no extra paragraph.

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

(Amended 2026-12-12 with the human's approval after manual checks M4–M6: E11–E13, R7, R8, 3.5, 3.6, A13–A17, M7;
E8 stays refused.)

(none; Q1–Q4 decided by the human on 2026-12-12: fix every story rather than refuse; refuse automatic numbers outside
the main text; keep E8; update references in every story. Also asked: cover sections and several text boxes.)
