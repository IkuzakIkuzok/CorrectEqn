# Replace a display equation with Track Changes on (issues #71, #72)

- Status: Approved
- Task ID: 20261229-tracked-display-replace
- Branch: agents/tracked-display-replace

---

## 1. Objective

With Track Changes on, replacing a display equation from the LaTeX editor or by Paste LaTeX keeps the old equation
as a tracked deletion right after the new content. Two things then go wrong (probes on main, "Replacing a display
equation with Track Changes on" in docs/WORD-BEHAVIOR.md):

- **Issue #71:** when the new content is an equation, the add-in takes the deleted equation for the inserted one. It
  adds an empty paragraph at the end of the document (or of the following text) with the caret there, which stays
  after Accept All; in a table cell the replacement fails with an unexpected error.
- **Issue #72:** when the new content is a reference (`\ref`, `\eqref`, `\pageref`) or the TeX logo, the placeholder
  is written into the deleted equation's math zone: the field ends up inside math, a stray low surrogate (U+DC4B)
  follows it, the logo's letters become math italic, and after Accept All the paragraph is still a math zone.

Success means a tracked replacement of a display equation gives, after Accept All, the document of the same
replacement with Track Changes off, with the caret where writing continues and typed text outside every equation;
Reject All and one undo give the document from before.

Earlier specs: 20261229-tracked-label-replace lists both problems as Non-goals ("Replacing a display equation with
Track Changes on adds an empty paragraph …" (T13, T20) and "Pasting a reference over a labelled numbered equation with
Track Changes on leaves a character after the field" (T19)). They are resolved here.

## 2. Requirements

Terms. A *display equation* is one Word reports as `wdOMathDisplay`: a display equation as written in LaTeX, and also
`$…$` alone in its paragraph or in a table cell (WORD-BEHAVIOR.md, row "`OMath.Type` against
`ConversionTarget.CoversWholeParagraphs`"; decided by the human, 2026-12-29). A *tracked replacement* is the
replacement of an existing display equation (the equation selected whole, or
the editor opened on it) from the LaTeX editor's Replace or by Paste LaTeX, with `Document.TrackRevisions` true, in
All Markup, Simple Markup or No Markup. *The untracked result* is the document the same replacement gives with
Track Changes off.

- **R1 (equation, body):** after a tracked replacement by an equation in the main text, no paragraph is added unless
  the untracked replacement adds one (the equation was the story's last paragraph), and the caret is at the start
  of the paragraph after the deleted equation, or in the added paragraph. Text typed there is plain text, outside
  both equations. When the new equation is inline LaTeX (`$c$` over `$y$` alone in its paragraph), the caret is right
  after it, and typed text follows it as plain text, as with Track Changes off (E4, E6).
- **R2 (equation, cell):** the same in a table cell: no error; the caret is in the cell, at the start of the
  paragraph after the deleted equation, or in the paragraph the untracked replacement adds when the equation is
  alone in its cell. When `$…$` alone in its cell is replaced by inline LaTeX (`$c$` over `$y$`), the new and the
  deleted equation are one math zone in the cell's only paragraph, and the caret is right after that zone, where
  typed text is plain text after the deleted equation; Accept All leaves `c` alone in the cell (D47, the same on
  main; the untracked replacement in a cell was not probed).
- **R3 (equation, note's last paragraph):** when the replaced equation is the last paragraph of a footnote or
  endnote, a paragraph is added after the new equation and the caret goes there; typed text is plain text. After
  Accept All the note has one empty paragraph more than the untracked result (decided by the human, 2026-12-29: a
  paragraph of its own for the caret rather than relying on main's unexplained result). Probed in a footnote only;
  endnotes take the same code paths (`NeedsTemporaryParagraph` and `HasNextParagraphInNote`, which handle both note
  stories, and the check added to `HasNextParagraphInSameContainer` in 3.2, which tests no story type).
- **R4 (reference or logo):** after a tracked replacement by a reference or the TeX logo, the field or the logo is
  plain text outside math, in a paragraph of its own before the deleted equation (in a note's last paragraph, or in a
  cell whose only paragraph holds the equation, in that paragraph, before it); the caret is right after it; typed text joins it outside math.
- **R5 (accept, reject, undo, reopen):** for R1–R4, Accept All gives the untracked result (R3: as stated there);
  Reject All gives the document from before the replacement; one undo restores the document from before; saving and
  reopening keeps the document, and typing in it afterwards behaves as before saving.
- **R6 (unchanged):** these behave as today:
  - every replacement with Track Changes off;
  - a tracked replacement of an inline equation;
  - conversions of LaTeX and insertions from the editor or by pasting that do not replace an equation;
  - the refusals of task 20261229-tracked-label-replace and the other replacement refusals.

  One exception, Track Changes on or off (decided by the human, 2026-12-29): when a display equation is converted or
  inserted and the next paragraph's text in the same container starts right after a left-out equation (an equation
  that is wholly a tracked deletion, such as a deleted `$b$` at the start of `$b$ here`), an empty paragraph is added
  after the new equation and the caret goes there, as when there is no next paragraph. Before, the caret went right
  after the deleted equation, where typed text joined it (E1, E2 on main); after Accept All the empty paragraph stays.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public or internal API changes. The change is inside `CorrectEqn.Conversion.InsertionState` (internal sealed):
`InsertText`, `InsertedEquation`, `NextPieces` and `HasNextParagraphInSameContainer`.

### 3.2 Behavioral contract

The prototype `probes/prototype.diff.txt` gives the four changes in its `CorrectEqn/Conversion/InsertionState.cs` part;
implement them as given there, with the comments below in place of its `PROTOTYPE` comments. Its `docs/WORD-BEHAVIOR.md`
part is an earlier draft of the section already recorded there and is not applied (section 4).

- **`InsertText` (R4):** the text of a reference or logo is inserted as a `w:p` run package with `InsertPackage`, as
  after an inline equation at a caret, also when the range is not collapsed, Track Changes is on, and the range holds a
  display equation:

  ```csharp
  // With Track Changes on, a cleared display equation stays as a deletion, and text written next to it would join its
  // math zone.
  var trackedMath = this.start != this.end && this.Document.TrackRevisions
      && range.OMaths.Cast<Word.OMath>().Any(math => math.Type == Word.WdOMathType.wdOMathDisplay);
  var source = afterMath || trackedMath ? range.Paragraphs[1].Range.WordOpenXML : null;
  …
  if (!afterMath && !trackedMath)
  ```

  - `this.Document.TrackRevisions` and the `OMaths` read happen before `StartCustomRecord`, as the `afterMath` reads.
  - An inline equation (`wdOMathInline`) keeps the existing path (`PrepareReplacement`, `ClearReplacedMath`,
    `range.Text`), which the probes found correct (B10, B12).
- **`InsertedEquation` (R1–R3):** returns the last equation of the inserted range that is not wholly left out, or null:

  ```csharp
  // With Track Changes on, a replaced equation stays in the range as a deletion after the new one.
  for (var i = maths.Count; i >= 1; i--)
      if (TrackedText.FinalPieces(maths[i].Range).Any()) return maths[i];
  return null;
  ```

  Its callers (`PlaceCaretAfterEquation`, `LastEditorInsertion.Remember`) do not change.
- **`NextPieces` (R2):** in a table cell, the search for the next final piece stops at the end-of-cell mark, and when
  it finds none, yields the collapsed range at that mark:

  ```csharp
  // A range reaching the end-of-cell mark leaves out revisions from Range.Revisions (see WORD-BEHAVIOR.md).
  var cell = ConversionTarget.CellAt(paragraph.Range, paragraph.Range.Start);
  var length = cell is null ? StoryLength() : cell.End - 1;
  for (long size = 64; start < length; size *= 2)
  {
      …
      if (end == length) break;
  }
  if (cell is not null) yield return StoryRange(length, length);
  ```

  `HasNextParagraphInSameContainer` already returns early for a cell (`paragraph.Range.End < cell.End`) and does not
  use `NextPieces` there; `SelectNextParagraph` is the user that changes.
- **`HasNextParagraphInSameContainer` (R3):** returns false when a left-out equation ends where the next paragraph's
  text starts:

  ```csharp
  // A left-out equation that ends where the next paragraph's text starts, such as a deleted equation before a note's
  // final mark, would take typed text.
  if (StoryRange(next.Start, next.Start).OMaths.Cast<Word.OMath>().Any(math => math.Range.End == next.Start)) return false;
  ```

  It goes after the existing `next is null || …CellAt…` line and before `return this.hasNextParagraphInNote ?? true;`.
  The check reads positions, not `Range.Text`, since `Text` leaves out deleted text in Simple Markup and No Markup.
  It runs for every display conversion and insertion outside a table cell, with Track Changes on or off; this gives
  the exception in R6 (D40, D41).
- **Exceptions, undo, threading:** unchanged. The reads added to `InsertText` come before the custom undo record; the
  rest runs where the existing code runs, inside it or in `TryMoveCaret`.

Observed results that the Word check of section 7 pins are copied from the prototype's runs
(`probes/result-prototype-12-markup*.txt`, summarised in `probes/summary-prototype-12.txt`); main's are in `probes/result-current*.txt`
(`probes/summary-current.txt`).

### 3.3 Structure

- **Add-in:** `CorrectEqn/Conversion/InsertionState.cs` only.
- **Word check:** a new script `tools/word-checks/Test-TrackedDisplayReplace.ps1` with the cases of section 7, built
  like `tools/word-checks/Test-TrackedLabelReplace.ps1`:
  - comment-based help, synopsis "Checks replacements of display equations with Track Changes on in hidden Word
    (issues #71 and #72, D1-D57).", and an example line with `-Case D1,D2`;
  - `-Configuration` and `-Case`;
  - `ConversionHarness.ps1`; setup conversions with `Invoke-Conversion`; Paste LaTeX with `Invoke-Paste` on the
    equation's `OMath.Range`; the editor through a copy of the `Invoke-EditorReplacement` function of
    `Test-TrackedLabelReplace.ps1` (that script is not changed), with its `$addin`, `$flags` and
    `UiStrings.UseForTests($false)` set-up;
  - one new document per case, `FAIL:` lines, the closing count line and exit code 1 on failure;
  - the markup view is set with `ActiveWindow.View.RevisionsFilter.Markup` only around the replacement and the
    typing, and set back to the value read before it (WORD-BEHAVIOR.md: the view carries over to the next Word start).
- **`docs/DEVELOPMENT.md`:**
  - In "Story conversion checks", add
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TrackedDisplayReplace.ps1 -Configuration Release`
    to the command block, after the `Test-TrackedLabelReplace.ps1` line.
  - In "Project layout", add a row after the `Test-TrackedLabelReplace.ps1` row:
    `` | `tools/word-checks/Test-TrackedDisplayReplace.ps1` | Checks replacements of display equations with Track Changes on (see Story conversion checks) | ``
- **`docs/WORD-BEHAVIOR.md`:** the probes are already recorded ("Replacing a display equation with Track Changes on").
  Codex does not change it.
- **User guide, README:** no change. The guide already says where the caret goes after a conversion ("Converting",
  `docs/USAGE.md` line 23) and that a paste with Track Changes on is recorded as an insertion; the fix makes tracked
  replacements follow it.

## 4. Constraints

- **Compatibility:** no API, setting or message change.
- **Dependencies:** none added.
- **Do not modify:**
  - `CorrectEqn.Core`;
  - any file in `CorrectEqn/` other than `Conversion/InsertionState.cs`, and in it anything but the four members of 3.1;
  - the existing Word checks and the harness (`tools/harness/`);
  - `docs/WORD-BEHAVIOR.md`;
  - the probes and results under `.agents/tasks/` (this task's included);
  - past task specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
    or the first story of that type. The next paragraph for the caret must stay in the same table cell and, for
    footnotes, endnotes and comments, the same note or comment; otherwise add a paragraph there." The new reads use
    `StoryRange` and `ConversionTarget.CellAt`, as the existing code does.
  - "The add-in writes nothing to the document except the converted equation, the TeX and LaTeX logos converted from
    `\TeX` / `\LaTeX` outside math (…), reference fields, …": the change writes nothing new; it only changes where the
    reference or logo goes and where the caret goes.
  - "To remove exactly a given range in Word, text or paragraph marks, without changing the text around it, set
    `Range.Text = ""`. `Range.Delete` applies Word's smart spacing": the inline path keeps `ClearReplacedMath` as it is.
- **Existing tests whose expectations change:** none.
  - Every Word check of DEVELOPMENT.md "Story conversion checks" was run against test automation builds of the
    prototype on 2026-12-29 (logs `probes/suite-prototype-6.log` and `probes/suite-prototype-7.log`): the other 20 of the
    22 passed on an earlier prototype that differed only in the
    `HasNextParagraphInSameContainer` check (it read `Range.Text`; that version failed 7 cases of
    `Test-TrackedRevisions.ps1`, Coauthor-Display-Deleted, Display-LongHiddenNext and Footnote-Display, by adding a
    paragraph after display conversions whose deleted LaTeX stays, and `Test-StoryConversions.ps1` failed TextBox /
    ReferenceAfterText with the selection left in the main text, which passed on the rerun); `Test-TrackedRevisions.ps1` (0 failures) and
    `Test-StoryConversions.ps1` (315 cases, 0 failed) passed on the prototype as in `probes/prototype.diff.txt`. The
    full suite runs again on the implementation in section 8.
  - `Test-TrackedLabelReplace.ps1` L10–L12 replace a display equation with Track Changes on; they read bookmarks and
    `OMaths.Count`, not the paragraphs, and passed on the prototype.
  - Core and Update tests are unaffected (no change outside the add-in).

## 5. Non-goals

- The LaTeX editor's remembered source after Accept All: neither main nor the prototype restores it, since the
  equation's `m:oMath` changes when its insertion is accepted (A11, A15–A17). Not changed.
- A display equation alone in its table cell is replaced, with Track Changes on, as one math zone holding the new
  and the deleted equation (C8), as on main; Accept All gives the untracked result. Not changed.
- After a tracked replacement of an inline equation, the new and the deleted equation are one math zone and the
  caret is after the deleted part; in Simple Markup and No Markup, text typed there joins the math zone (A10 on main
  and on the prototype; WORD-BEHAVIOR.md). Separate problem; not changed here.
- Endnotes, comments, headers and footers and text boxes take the same code as footnotes and the main text; they
  are not probed or checked here.
- No change for inline equations, conversions of LaTeX and insertions that replace nothing (apart from the
  exception in R6, D40 and D41), or the Original view (which
  refuses conversions while Track Changes is on).
- No change to `TrackedText`, `ConversionTarget`, `PlaceCaretAfterEquation`, `SelectNextParagraph`, `LastEditorInsertion`
  or `LatexSelectionConverter`; no refactoring of `InsertText` beyond the lines in 3.2.
- No user guide or README change.

**Later note (2026-12-30)**: the item on typing after a tracked inline replacement (A10): with the view kept in Simple Markup or No Markup, typed text is plain text outside the math zone; it joins the zone only when the view is switched between the replacement and the typing, with or without Track Changes. Found in task 20261230-tracked-inline-replace (issue #75); nothing to change.

## 6. Implementation freedom

- Comment wording within 3.2's intent (the comments there may be used as given).
- The helpers of `Test-TrackedDisplayReplace.ps1` (document setup, snapshot, typing), within 3.3.

## 7. Acceptance criteria

Expected values are copied from the prototype's runs `probes/result-prototype-12-markup2.txt` (All Markup),
`-markup1.txt` (Simple Markup) and `-markup0.txt` (No Markup), summarised per case in
`probes/summary-prototype-12.txt`; the probe case is in parentheses. Main's results are in `probes/result-current*.txt`
(`probes/summary-current.txt`).

### Word check (Automated, `tools/word-checks/Test-TrackedDisplayReplace.ps1`, run by Claude)

**Cases follow the probe.** Each case builds the document of the probe case named in parentheses and performs its
operations in the same order, as `probes/tracked-display-replace.ps1` does (`New-Converted`, `New-NoteDoc`,
`New-CellDoc`, `Invoke-EditorReplace`, `Invoke-PasteReplace`, `Invoke-StoryReplace`, `Invoke-Reopen`), with these
differences: every case starts a new document in print layout; the editor and Paste LaTeX run as in
`Test-TrackedLabelReplace.ps1` (`Invoke-EditorReplacement`, `Invoke-Paste`); a setup conversion with any message, and
a replacement that returns False or shows any message, fail the case.

**Views.** The markup view is All Markup unless the row names another; the view named is set right before the
replacement and set back right after it, and again around the typing (3.3). Everything else is read in All Markup.

**Notation.**
- *Paragraphs* lists `Paragraph.Range` start, end and text of each paragraph of `Document.Content` in order (for a note
  case: of the footnote's story, `Footnotes.Item(1).Range`), separated by ` | `. Text is written with `<P>` for
  U+000D, `{U+XXXX}` for any code point outside U+0020–U+007E (surrogate pairs as one code point), other characters as
  they are. For example `{U+1D450}` is the math italic c, `{U+0007}` the end-of-cell mark.
- *Caret* is `Selection.Start`-`Selection.End`.
- *Typing* is `Selection.TypeText('Z')`, then reading *Paragraphs* and *Caret*, then `Selection.TypeBackspace()`; after
  it the snapshot (paragraphs with their texts, `OMaths.Count`, each revision's type, start, end and text) equals the
  one before typing. A plain `Z` in the text means the letter is outside math; in math it reads `{U+1D44D}`.
- *Accept* is `TrackRevisions = $false`, `Revisions.AcceptAll()` and `Fields.Update()` (for a note case, also on
  `StoryRanges.Item(2)`), then reading *Paragraphs* and `OMaths.Count` of `Document.Content`. *Reject* is the same
  with `RejectAll()`; it must give the snapshot from before the replacement (with `TrackRevisions` False).
- *Undo* is one `Document.Undo(1)`; it must give the snapshot from before the replacement.

Documents (from the probe): `N(x)` = `\begin{equation}x\end{equation}` converted; `L(a)` =
`\begin{equation}a\label{eq:a}\end{equation}` converted; `L(y)` = `\begin{equation}y\label{eq:b}\end{equation}`
converted.

| ID | Document and operation (probe case) | After the replacement: Caret; Paragraphs | After typing: Paragraphs | After accepting: Paragraphs; `OMaths.Count` | Req. |
|----|---|---|---|---|---|
| D1 | `N(a)`, `end`; editor `\begin{equation}c\end{equation}` (A1) | 72-72; `0-36 <P>{U+1D450}#(1)<P><P> \| 36-72 <P>{U+1D44E}#(1)<P><P> \| 72-76 end<P>`; `OMaths.Count` 2 | `… \| 72-77 Zend<P>`, Caret 73-73 | `0-36 <P>{U+1D450}#(1)<P><P> \| 36-40 end<P>`; 1 | R1, R5 |
| D2 | As D1, by Paste LaTeX (A2) | As D1 | As D1 | As D1 | R1, R5 |
| D3 | As D1, then Undo (A3) | As D1 | — | Undo restores | R5 |
| D4 | As D1, then Reject (A4) | As D1 | — | Reject restores: `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-40 end<P>`; 1 | R5 |
| D5 | `before`, `\[a\]` (written as the last paragraph and converted; the conversion adds an empty paragraph after it, `10-11 <P>`); editor `\[c\]` (A6) | 13-13; `0-7 before<P> \| 7-10 {U+1D450}<P> \| 10-13 {U+1D44E}<P> \| 13-14 <P>` | `… \| 13-15 Z<P>` | `0-7 before<P> \| 7-10 {U+1D450}<P> \| 10-11 <P>`; 1 (as D27) | R1, R5 |
| D6 | `\begin{align}a\\b\end{align}` (converted), `end`; editor `\begin{align}c\\d\end{align}` (A9) | 140-140; `0-70 <P>{U+1D450}#(1)<P>{U+1D451}#(2)<P><P> \| 70-140 <P>{U+1D44E}#(1)<P>{U+1D44F}#(2)<P><P> \| 140-144 end<P>` | `… \| 140-145 Zend<P>` | `0-70 <P>{U+1D450}#(1)<P>{U+1D451}#(2)<P><P> \| 70-74 end<P>`; 1 | R1 |
| D7 | `before`, `N(a)`, `end`; paste `\[c\]` over `OMaths.Item(1)` (A13) | 46-46; `0-7 before<P> \| 7-10 {U+1D450}<P> \| 10-46 <P>{U+1D44E}#(1)<P><P> \| 46-50 end<P>` | `… \| 46-51 Zend<P>` | `0-7 before<P> \| 7-10 {U+1D450}<P> \| 10-14 end<P>`; 1 | R1 |
| D8 | As D1, then save as .docx in a temporary folder, close, reopen, put the caret at the start of paragraph 3, and type (A14) | As D1 | After reopening, Paragraphs and revisions as before saving; typing gives `… \| 72-77 Zend<P>`, Caret 73-73 | — | R5 |
| D9 | `L(a)`, `\[y\]` (converted), `end`; paste `\ref{eq:a}` over `OMaths.Item(2)` (B1) | 73-73; `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-77 {U+1D466}<P> \| 77-81 end<P>`; the REF field's `Result.OMaths.Count` 0 | `… \| 36-75 1Z<P> \| …`, Caret 74-74 | `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-78 end<P>`; 1 | R4, R5 |
| D10 | As D9, then Reject (B2) | As D9 | — | Reject restores: `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-39 {U+1D466}<P> \| 39-43 end<P>`; 2 | R5 |
| D11 | As D9, then Undo (B3) | As D9 | — | Undo restores | R5 |
| D12 | `L(a)`, `L(y)`, `end`; editor `\ref{eq:a}` on `OMaths.Item(2)` (B4) | 73-73; `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-110 <P>{U+1D466}#(2)<P><P> \| 110-114 end<P>` | `… \| 36-75 1Z<P> \| …` | `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-78 end<P>`; 1 | R4 |
| D13 | As D9 with `\eqref{eq:a}` (B5) | 75-75; `… \| 36-76 (1)<P> \| 76-79 {U+1D466}<P> \| 79-83 end<P>` | `… \| 36-77 (1)Z<P> \| …` | `… \| 36-76 (1)<P> \| 76-80 end<P>`; 1 | R4 |
| D14 | As D9 with `\pageref{eq:a}`, no typing (B6) | 77-77; `… \| 36-78 1<P> \| 78-81 {U+1D466}<P> \| 81-85 end<P>` | — | `… \| 36-78 1<P> \| 78-82 end<P>`; 1 | R4 |
| D15 | `\[y\]` (converted), `end`; paste `\TeX` (B7) | 3-3; `0-4 TEX<P> \| 4-7 {U+1D466}<P> \| 7-11 end<P>`; `OMaths.Count` 1 | `0-5 TEXZ<P> \| …` | `0-4 TEX<P> \| 4-8 end<P>`; 0 | R4, R5 |
| D16 | As D15, then Undo (B8) | As D15 | — | Undo restores | R5 |
| D17 | `L(a)`, `\[y\]` (written as the last paragraph and converted; the conversion adds an empty paragraph after it, `39-40 <P>`); paste `\ref{eq:a}` over `OMaths.Item(2)` (B11) | 73-73; `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-77 {U+1D466}<P> \| 77-78 <P>` | `… \| 36-75 1Z<P> \| …` | `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-75 <P>`; 1 | R4 |
| D18 | As D9, then save, reopen, put the caret right after the REF field's result (`Fields.Item(2).Result.End + 1`, as the probe), and type (B13) | As D9 | After reopening as before saving; typing gives `… \| 36-75 1Z<P> \| …`, Caret 74-74 | — | R5 |
| D19 | Cell: `body`, then a 1×1 table whose cell holds `\[a\]` converted, the empty paragraph after it kept (`New-CellDoc` `trailing`); editor `\[c\]` (C4) | 11-11; `0-5 body<P> \| 5-8 {U+1D450}<P> \| 8-11 {U+1D44E}<P> \| 11-12 <P>{U+0007} \| 12-13 <P>{U+0007} \| 13-14 <P>`; no message | `… \| 11-13 Z<P>{U+0007} \| …` | `0-5 body<P> \| 5-8 {U+1D450}<P> \| 8-9 <P>{U+0007} \| 9-10 <P>{U+0007} \| 10-11 <P>`; 1 | R2 |
| D20 | As D19 with `tail` in the cell's last paragraph (`text`) (C9) | 11-11; `… \| 8-11 {U+1D44E}<P> \| 11-16 tail<P>{U+0007} \| …` | `… \| 11-17 Ztail<P>{U+0007} \| …` | `0-5 body<P> \| 5-8 {U+1D450}<P> \| 8-13 tail<P>{U+0007} \| 13-14 <P>{U+0007} \| 14-15 <P>`; 1 | R2 |
| D21 | As D19 with the display alone in the cell (`only`) (C8) | 10-10; `0-5 body<P> \| 5-10 {U+1D450}{U+1D44E}<P> \| 10-11 <P>{U+0007} \| …` | `… \| 10-12 Z<P>{U+0007} \| …` | `0-5 body<P> \| 5-8 {U+1D450}<P> \| 8-9 <P>{U+0007} \| 9-10 <P>{U+0007} \| 10-11 <P>`; 1 | R2 |
| D22 | As D19 with `\[y\]`; paste `\TeX` (C5) | 8-8; `0-5 body<P> \| 5-9 TEX<P> \| 9-12 {U+1D466}<P> \| 12-13 <P>{U+0007} \| …` | `… \| 5-10 TEXZ<P> \| …` | `0-5 body<P> \| 5-9 TEX<P> \| 9-10 <P>{U+0007} \| 10-11 <P>{U+0007} \| 11-12 <P>`; 0 | R4 |
| D23 | `L(a)`, `body`, then the cell of D19 with `\[y\]`; paste `\ref{eq:a}` over the cell's equation (C10) | 78-78; `… \| 36-41 body<P> \| 41-79 1<P> \| 79-82 {U+1D466}<P> \| 82-83 <P>{U+0007} \| …` | `… \| 41-80 1Z<P> \| …` | `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-41 body<P> \| 41-79 1<P> \| 79-80 <P>{U+0007} \| 80-81 <P>{U+0007} \| 81-82 <P>`; 1 | R4 |
| D24 | Note: body `body` with a footnote added as `New-NoteDoc` adds it (its reference mark lands between `bod` and `y`: body paragraph `bod{U+0002}y<P>`), holding `first`, `\[a\]` (converted, the note's last paragraph; no paragraph follows it in the note); editor `\[c\]` on the note's equation (C1) | 11-11; note `0-8 {U+0002} first<P> \| 8-11 {U+1D450}<P> \| 11-12 <P> \| 12-15 {U+1D44E}<P>` | note `… \| 11-13 Z<P> \| 13-16 {U+1D44E}<P>` | note `0-8 {U+0002} first<P> \| 8-11 {U+1D450}<P> \| 11-12 <P> \| 12-13 <P>` (one empty paragraph more than D30); 0 | R3 |
| D25 | Note: body `L(a)`, `body`, footnote as in D24 holding `first`, `\[y\]` (converted); paste `\ref{eq:a}` over the note's equation (C2) | 45-45; note `0-8 {U+0002} first<P> \| 8-48 1{U+1D466}<P>` | note `… \| 8-49 1Z{U+1D466}<P>` | note `0-8 {U+0002} first<P> \| 8-46 1<P>`; 1 | R4 |
| D26 | As D25 with the footnote `first`, `\[y\]`, `tail` (C3) | 45-45; note `… \| 8-46 1<P> \| 46-49 {U+1D466}<P> \| 49-54 tail<P>` | note `… \| 8-47 1Z<P> \| …` | note `0-8 {U+0002} first<P> \| 8-46 1<P> \| 46-51 tail<P>`; 1 | R4 |
| D27 | As D5, Track Changes off (A7) | 10-10; `0-7 before<P> \| 7-10 {U+1D450}<P> \| 10-11 <P>` | `… \| 10-12 Z<P>` | — | R6 |
| D28 | As D1, Track Changes off (A8) | 36-36; `0-36 <P>{U+1D450}#(1)<P><P> \| 36-40 end<P>` | `… \| 36-41 Zend<P>` | — | R6 |
| D29 | As D9, Track Changes off (B9) | 73-73; `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-78 end<P>` | `… \| 36-75 1Z<P> \| …` | — | R6 |
| D30 | As D24, Track Changes off (C12) | 11-11; note `0-8 {U+0002} first<P> \| 8-11 {U+1D450}<P> \| 11-12 <P>` | note `… \| 11-13 Z<P>` | — | R6 |
| D31 | `see $a+b$ here` (`$a+b$` converted); editor `$c$` (A10) | 11-11; `0-17 see {U+1D450}{U+1D44E}+{U+1D44F} here<P>`; `OMaths.Count` 1 | `0-18 see {U+1D450}{U+1D44E}+{U+1D44F}Z here<P>` | `0-12 see {U+1D450} here<P>`; 1 | R6 |
| D32 | `L(a)`, `see $b$ here` (`$b$` converted); editor `\ref{eq:a}` on `OMaths.Item(2)` (B10) | 77-77; `… \| 36-85 see 1{U+1D44F} here<P>` | `… \| 36-86 see 1Z{U+1D44F} here<P>` | `… \| 36-83 see 1 here<P>`; 1 | R6 |
| D33 | `see $y$ here` (`$y$` converted); paste `\TeX` (B12) | 7-7; `0-15 see TEX{U+1D466} here<P>` | `0-16 see TEXZ{U+1D466} here<P>` | `0-13 see TEX here<P>`; 0 | R6 |
| D34 | D1 in Simple Markup | As D1 | As D1 | As D1 | R1 |
| D35 | D1 in No Markup | As D1 | As D1 | As D1 | R1 |
| D36 | D9 in Simple Markup | As D9 | As D9 | As D9 | R4 |
| D37 | D19 in Simple Markup | As D19 | As D19 | As D19 | R2 |
| D38 | D24 in Simple Markup | As D24 | As D24 | As D24 | R3 |
| D39 | D25 in No Markup | As D25 | As D25 | As D25 | R4 |
| D40 | `\[a\]`, `$b$ here`; `$b$` converted; Track Changes on; the range of `OMaths.Item(1)` (`$b$`) cleared with `Range.Text = ''`; then paragraph 1 selected whole and converted with `Invoke-Conversion` (E1) | 3-3; `0-3 {U+1D44E}<P> \| 3-4 <P> \| 4-10 \[a\]<P> \| 10-18 {U+1D44F} here<P>` | `… \| 3-5 Z<P> \| …` | `0-3 {U+1D44E}<P> \| 3-4 <P> \| 4-10  here<P>`; 1 | R6 (exception) |
| D41 | As D40, with Track Changes turned off after clearing `$b$` (E2) | 3-3; `0-3 {U+1D44E}<P> \| 3-4 <P> \| 4-12 {U+1D44F} here<P>` | `… \| 3-5 Z<P> \| …` | `0-3 {U+1D44E}<P> \| 3-4 <P> \| 4-10  here<P>`; 1 | R6 (exception) |
| D42 | `L(a)`, `$y$`, `end`; `L(a)` and `$y$` converted; paste `\ref{eq:a}` over `OMaths.Item(2)` (E3) | 73-73; `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-77 {U+1D466}<P> \| 77-81 end<P>` | `… \| 36-75 1Z<P> \| …` | `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-78 end<P>`; 1 | R4 |
| D43 | `$y$`, `end`; `$y$` converted; editor `$c$` (E4) | 2-2; `0-3 {U+1D450}<P> \| 3-6 {U+1D466}<P> \| 6-10 end<P>` | `0-4 {U+1D450}Z<P> \| …` | `0-3 {U+1D450}<P> \| 3-7 end<P>`; 1 | R1 |
| D44 | As D42, Track Changes off (E5) | 73-73; `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-74 1<P> \| 74-78 end<P>` | `… \| 36-75 1Z<P> \| …` | — | R6 |
| D45 | As D43, Track Changes off (E6) | 2-2; `0-3 {U+1D450}<P> \| 3-7 end<P>` | `0-4 {U+1D450}Z<P> \| …` | — | R6 |
| D46 | `L(a)`, `body`, then the cell of D19 holding `$y$` (converted inline, so it is the cell's only paragraph); paste `\ref{eq:a}` over the cell's equation (E7) | 78-78; `… \| 36-41 body<P> \| 41-81 1{U+1D466}<P>{U+0007} \| 81-82 <P>{U+0007} \| 82-83 <P>` | `… \| 41-82 1Z{U+1D466}<P>{U+0007} \| …` | `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-41 body<P> \| 41-79 1<P>{U+0007} \| 79-80 <P>{U+0007} \| 80-81 <P>`; 1 | R4 |
| D47 | `body`, then the cell of D46; editor `$c$` on the cell's equation (E8) | 9-9; `0-5 body<P> \| 5-10 {U+1D450}{U+1D466}<P>{U+0007} \| 10-11 <P>{U+0007} \| 11-12 <P>` | `0-5 body<P> \| 5-11 {U+1D450}{U+1D466}Z<P>{U+0007} \| …` | `0-5 body<P> \| 5-8 {U+1D450}<P>{U+0007} \| 8-9 <P>{U+0007} \| 9-10 <P>`; 1 | R2 |
| D48 | As D19 without typing, then Reject (F1) | As D19 | — | Reject restores: `0-5 body<P> \| 5-8 {U+1D44E}<P> \| 8-9 <P>{U+0007} \| 9-10 <P>{U+0007} \| 10-11 <P>`; 1 | R5 |
| D49 | As D19 without typing, then Undo (F2) | As D19 | — | Undo restores | R5 |
| D50 | As D22 without typing, then Reject (F3) | As D22 | — | Reject restores: `0-5 body<P> \| 5-8 {U+1D466}<P> \| 8-9 <P>{U+0007} \| 9-10 <P>{U+0007} \| 10-11 <P>`; 1 | R5 |
| D51 | As D22 without typing, then Undo (F4) | As D22 | — | Undo restores | R5 |
| D52 | As D23 without typing, then Reject (F5) | As D23 | — | Reject restores: `0-36 <P>{U+1D44E}#(1)<P><P> \| 36-41 body<P> \| 41-44 {U+1D466}<P> \| 44-45 <P>{U+0007} \| 45-46 <P>{U+0007} \| 46-47 <P>`; 2 | R5 |
| D53 | As D23 without typing, then Undo (F6) | As D23 | — | Undo restores | R5 |
| D54 | As D24 without typing, then Reject (also on the notes story) (F7) | As D24 | — | Reject restores: note `0-8 {U+0002} first<P> \| 8-11 {U+1D44E}<P>`; 0 | R5 |
| D55 | As D24 without typing, then Undo (F8) | As D24 | — | Undo restores | R5 |
| D56 | As D25 without typing, then Reject (also on the notes story) (F9) | As D25 | — | Reject restores: note `0-8 {U+0002} first<P> \| 8-11 {U+1D466}<P>`; 1 | R5 |
| D57 | As D25 without typing, then Undo (F10) | As D25 | — | Undo restores | R5 |

- "…" stands for the other paragraphs of the row's previous column, with the same text; paragraphs after the shown
  ones have their start and end moved by the change before them (for example D9 after typing: `75-78 {U+1D466}<P> \|
  78-82 end<P>`). The check compares every paragraph, and the full lists are in `probes/summary-prototype-12.txt`.
- Each row with typing also checks that Backspace restores (Notation).
- *Caret* after typing is one past the caret after the replacement (`n+1`-`n+1`) in every row with typing, also where
  the row does not show it (for example D5: 14-14; D31: 12-12); D8 and D18 give it from the reopened document
  (`probes/summary-prototype-12.txt`, all three markup views).
- On main (`probes/summary-current.txt`, which holds several runs, some of the note cases failing in the probe's own
  set-up; every entry whose set-up succeeded gives the result named here): D1–D2, D5–D8 add a paragraph and put
  the caret there; D9–D18, D22–D23, D25–D26 put the field or logo inside math (the low surrogate U+DC4B after the field, math italic letters); D19–D20
  fail with the unexpected-error message; D24 leaves the caret at 14; D3, D4, D10, D11, D16 restore; D21, D27–D33
  give the values above.
- D40–D57 come from `probes/result-prototype-13.txt` (All Markup; summary in `probes/summary-prototype-13.txt`). On
  main (`probes/result-current-13.txt`): D40 and D41 leave the caret right after the deleted `$b$` (11-11, 5-5) and
  `Z` joins it; D42 and D46 put the field inside math as in issue #72; D43 leaves the caret after the deleted `y`
  (5-5); D48 and D49 fail with the unexpected-error message; D44, D45, D47 and D50–D57 give the values above.
- D31 is All Markup only: in Simple Markup and No Markup, `Z` typed there joins the math zone, on main as in the
  prototype (WORD-BEHAVIOR.md; Non-goals).

**Later note (2026-12-30)**: the D31 item: `Z` joined the math zone only because the probe switched the view before typing; with the view kept, Simple Markup and No Markup give plain text as well. Found in task 20261230-tracked-inline-replace (issue #75).

### Review case (Claude)

| ID | Check | Req. |
|----|-------|------|
| A1 | `InsertionState` has exactly the four changes of 3.2 and nothing else in `CorrectEqn/` changes; the DEVELOPMENT.md lines match 3.3 | R1–R6 |
| A2 | Every existing Word check of DEVELOPMENT.md "Story conversion checks" and the Core and Update tests pass unchanged in section 8 | R6 |

### Manual case

**Common start:** close Word. With the Office display language Japanese, start Word with a blank document. In the
ribbon, 「校閲」 tab, turn 「変更履歴の記録」 off if it is on, set the display for review box to
「すべての変更履歴/コメント」, and in 「変更履歴とコメントの表示」 → 「吹き出し」 choose 「すべての変更履歴を本文中に表示」. Set the input mode to half-width alphanumeric (any way).

**Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Req. | Verification |
|----|--------------------------------|-----------------|------|--------------|
| M1 | 1. In the document, type `\begin{equation}c\end{equation}`, press Shift+Home, then Ctrl+X. 2. Type `\begin{equation}a\end{equation}`, press Enter, and type `end`. 3. Triple-click the first paragraph. 4. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX → 数式」. 5. In the ribbon, 「校閲」 tab, click 「変更履歴の記録」 so that it is on. 6. Click the letter a of the equation, then click the handle at the left edge of the equation's frame. 7. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX を貼り付け」. 8. Type `Z`. 9. In the ribbon, 「校閲」 tab, click the arrow below 「承諾」, then 「すべての変更を承諾」. 10. Press Ctrl+End. | After step 7: no message box; the first line is the equation c with (1) at the right; the second line is the equation a with (1), struck through; the third line is `end`. After step 8: the third line reads `Zend`, and the Z is upright like `end`, not italic. After step 10: the document has two lines, the equation c with (1) and `Zend`, with nothing struck through or underlined, and the caret is right after `Zend` on its line. | R1, R5 | Manual |
| M2 | 1. In the document, type `\ref{eq:a}`, press Shift+Home, then Ctrl+X. 2. Type `\begin{equation}a\label{eq:a}\end{equation}`, press Enter, type `\[y\]`, press Enter, and type `end`. 3. Triple-click the first paragraph. 4. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX → 数式」. 5. Triple-click the second paragraph (`\[y\]`). 6. Click 「LaTeX → 数式」 again. 7. In the ribbon, 「校閲」 tab, click 「変更履歴の記録」 so that it is on. 8. Click the letter y of the second equation, then click the handle at the left edge of the equation's frame. 9. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX を貼り付け」. 10. Type `Z`. 11. Click between `1` and `Z` on the second line. 12. In the ribbon, 「校閲」 tab, click the arrow below 「承諾」, then 「すべての変更を承諾」. 13. Press Ctrl+End. | After step 9: no message box; the second line reads `1`, upright, in the same font as `end`; the third line is the equation y, struck through; the fourth line is `end`. After step 10: the second line reads `1Z`, both upright. After step 11: no equation frame is shown around `1Z` and the ribbon has no 「数式」 tab. After step 13: the document has three lines, the equation a with (1), `1Z` and `end`, with nothing struck through or underlined, and the caret is right after `end`. | R4, R5 | Manual |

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
# every command of DEVELOPMENT.md "Story conversion checks", Test-TrackedDisplayReplace.ps1 included
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`, and nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1` and the Word checks, Claude
  asks the human for a standing task not to type and not to start Word until Claude reports the end.
- The last two commands restore the normal add-in build.
- The manual cases are run by the human on the normal build, after the automated validation.

## 9. Open questions

- (none) Q1 (the note's last paragraph), Q2 (the scope of the new check) and Q3 (what counts as a display equation)
  were decided by the human on 2026-12-29, each as option A: R3, the exception in R6 and the Terms of section 2.
