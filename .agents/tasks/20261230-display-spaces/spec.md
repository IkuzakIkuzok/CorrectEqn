# A display equation takes the plain white space left in its paragraph (issue #78)

- Status: Approved
- Task ID: 20261230-display-spaces
- Branch: agents/display-spaces

---

## 1. Objective

Display LaTeX selected without the white space around it in its paragraph becomes an inline equation (issue #78).
In a paragraph `  \[x\]  ` with only `\[x\]` selected, the conversion inserts the equation between the two pairs of
spaces, and Word makes it inline (`OMath.Type` 1). No message is shown. The selection counts as covering the whole
paragraph (`ConversionTarget.CoversWholeParagraphs`: only white space lies outside it), so the display reading is
accepted; but only the selected range is replaced, and the spaces left in the paragraph make the equation inline.

Probes in Word 16.0.20729 (`probes/display-spaces.ps1`, results `probes/result-current.txt` on main at d408a18 and
`probes/result-prototype.txt` on the prototype `probes/prototype.diff.txt`; Word was updated from 16.0.20625 during the
task, and the first prototype's results were the same on both versions, apart from the cases added after the update)
show the same for `$$x$$`, an equation
environment (numbered), a two-paragraph `align`, undelimited LaTeX, a tab and U+3000, the caret inside `\[x\]`,
Paste LaTeX and the editor's insertion, a table cell, a footnote and Track Changes. In each, the prototype gives the
display equation that selecting the paragraph's whole text gives (`docs/WORD-BEHAVIOR.md`, "Display LaTeX with white
space left in its paragraph").

Taking the paragraph's rest is the add-in's own choice, not the user's: what lies outside the selection must not be
lost by it. A first prototype that always took the rest (`probes/prototype-a.diff.txt`, results
`probes/result-prototype-a.txt`) removed what lay there: hidden text (H1, D11), bookmarks (B1, D1, D3, D4), a
comment (D5), a field without a visible result (D6), a tracked deletion for good when Track Changes was off (D7), a
content control (D8) and spaces that were a tracked insertion (D9). So
the rest is taken only when it is plain white space; otherwise the conversion is refused with the existing "select the
whole paragraph" message, and the user can select the paragraph to take it explicitly.

Success means: a conversion, paste or editor insertion whose result is a display equation, other than a replacement
of an existing equation, either replaces the paragraphs' whole text, so the equation is alone in its paragraph, when
the rest outside the selection is plain white space, or is refused and leaves the document unchanged.

An earlier spec lists this issue as a non-goal; this task resolves it:
- 20261230-selected-space, §5 Non-goals, the item "A display LaTeX selected without the white space around it in its
  paragraph (`  \[x\]  ` with only `\[x\]` selected) gives an inline equation between the spaces on main (probe case
  D2). That is not changed here.".

After the final validation, it gets a Later note right after its Non-goals list, naming that item (CLAUDE.md §8).

## 2. Requirements

Terms:
- **Display result**: the paragraph that `GetEquationParagraph` built is display (`IsDisplay(paragraph)`).
- **Replacement**: `ConvertOrPaste` runs with `replacing` true (an existing equation is replaced: Paste LaTeX with a
  whole equation selected, or the editor opened on an equation).
- **Paragraphs' text**: from the start of the first paragraph of `TrackedText.FinalParagraphs(range)` to the end of
  the last one, its paragraph mark excluded (`paragraphs.End - 1`).
- **Extended range**: from the start of the paragraphs' text to `Math.Max(range.End, paragraphs.End - 1)` (the end of
  the paragraphs' text, or the end of the selection when it reaches further: its paragraph mark selected).
- **Rest**: the parts of the extended range outside the selection: *before* (from the extended range's start to the
  selection's start) and *after* (from the selection's end to the extended range's end); either can be empty. For a
  caret (paste or editor insertion at the caret, conversion at the caret), the selection is the range the add-in
  resolved (the caret, or the LaTeX it found around the caret).
- **Plain**: the rest is plain when, in each non-empty part:
  - every position `p` gives a one-position `Range(p, p + 1).Text` that is not empty and is all white space
    (`string.IsNullOrWhiteSpace`): hidden characters that are not shown (empty) and field characters and codes are
    not plain;
  - no revision of the part's `Revisions` overlaps the part (start before the part's end and end after its start);
  - and no bookmark of the selection's story other than `_GoBack` (hidden ones included, whatever
    `Bookmarks.ShowHidden` is), no comment of the document's `Comments` whose `Scope` is in the
    selection's story (`StoryType`), and no content control of the paragraphs' `ContentControls` has its range's start
    or end in the extended range, both ends included, unless the item lies inside the selection (start at or after the
    selection's start and end at or before its end) and is not a point at one of the selection's ends. (The items are
    checked only when the rest is not empty: with no rest, nothing is extended.)

- R1: For a display result that is not a replacement (Paste LaTeX at the caret included), when the rest is plain, the
  replaced range is the extended range. This holds for the conversion of a selection, the conversion at the caret,
  Paste LaTeX and the editor's insertion.
- R2: The result of R1 (text, equation type and range, selection, revisions, one undo) equals that of the same
  operation with the paragraphs' text selected whole (probe controls A9, A12, C2, T3, X3).
- R3: For a display result that is not a replacement, when the rest is not plain, the operation is refused with the
  origin's existing message, shown alone (no LaTeX context line): conversion "Select the whole paragraph to convert a
  display equation.", Paste LaTeX "To paste a display equation, place the cursor in an empty paragraph or select the
  whole paragraph.", the editor "To insert a display equation, place the cursor in an empty paragraph or select the
  whole paragraph before opening the editor." (`UiStrings` `DisplayRequiresWholeParagraph`,
  `PasteDisplayRequiresWholeParagraph`, `EditorDisplayRequiresWholeParagraph`, in the UI language). The document,
  its revisions, bookmarks, comments and content controls, and the selection are unchanged; nothing is added to the
  undo list. Paste and the editor's insertion return false.
- R4: A replacement replaces the equation's range as today, also when its paragraph holds white space around the
  equation (Test-EditorConditions W4c, T52; probe cases R1, R2). The rest is not read for it.
- R5: Everything else is unchanged: inline results, references and logos (task 20261230-selected-space), the reading
  refusals (`CoversWholeParagraphs` and its message with the LaTeX context), the shape-anchor refusal, which is checked
  before the rest (`Test-CaretShapeAnchors.ps1`, `Test-PasteLatex.ps1` A28), the automatic-number refusal, the caret
  placement after a display equation, and Paste LaTeX at the caret in an empty paragraph or one of plain white space.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public change. Internal and private members:

```csharp
// ConversionTarget: true when the rest of start..end outside the selection is plain (section 2).
internal static bool OnlyWhiteSpaceOutside(Word.Range selection, int start, int end)

// LatexSelectionConverter: the origin's "display needs the whole paragraph" message (R3).
private static string WholeParagraphRefusal(LatexOrigin origin)
```

`LatexSelectionConverter.TryPrepareEquationRange` (private) gets the parameter `bool replacing` after `pasteAtCaret`;
`ConvertOrPaste` passes its `replacing`.

### 3.2 Behavioral contract

`TryPrepareEquationRange`, display branch, becomes (the existing `pasteAtCaret` branch before the shape-anchor
check is removed; the shape-anchor check is unchanged and now comes first):

```csharp
var paragraphs = TrackedText.FinalParagraphs(range);
if (paragraphs.ShapeRange.Count != 0)
{
    // unchanged: DebugLog, ShapeAnchorRefusal, automatic = false, return false
}
// <comment: the plain white space left in the paragraphs is replaced too, so the equation is alone in its paragraph;
//  anything else there would be lost, so the conversion is refused instead>
if (pasteAtCaret || !replacing)
{
    var end = Math.Max(range.End, paragraphs.End - 1);
    if (!ConversionTarget.OnlyWhiteSpaceOutside(range, paragraphs.Start, end))
    {
        DebugLog.Write(() => "Refused: more than white space outside the selection in the display paragraphs");
        Messages.ShowError(WholeParagraphRefusal(origin));
        automatic = false;
        return false;
    }
    range.SetRange(paragraphs.Start, end);
}
```

`WholeParagraphRefusal` maps `LatexOrigin.Clipboard` to `PasteDisplayRequiresWholeParagraph`, `LatexOrigin.Editor` to
`EditorDisplayRequiresWholeParagraph` and any other origin to `DisplayRequiresWholeParagraph`, in the form of the
existing `ShapeAnchorRefusal`.

`ConversionTarget.OnlyWhiteSpaceOutside(selection, start, end)` implements "plain" of section 2 with `selection`'s
start and end as the selection and `start`..`end` as the extended range:
- it returns true at once when both parts are empty;
- it reads positions and revisions only for non-empty parts, with ranges made by `TrackedText.Slice(selection, …)`;
- it names the bookmarks from the XML of the selection's whole story (a duplicate of `selection` after
  `WholeStory()`, its `WordOpenXML`, the distinct `w:name` of every `w:bookmarkStart`), skips `_GoBack`, and takes each
  one's range from `Document.Bookmarks.Item(name)`, keeping those whose `StoryType` equals `selection.StoryType`
  (a bookmark inside a tracked deletion is named and returned too, T76, T77). It
  never reads or sets `Bookmarks.ShowHidden`;
- it reads content controls from `TrackedText.FinalParagraphs(selection)`, and comments from
  `selection.Document.Comments`, keeping those whose `Scope.StoryType` equals `selection.StoryType`
  (`Range.Comments` of a range in the footnote story throws COMException "The range is not in the active document
  or story", probe on the prototype);
- it uses `Comment.Scope` and `ContentControl.Range` as the item's range.

- The check and the extension happen after `GetEquationParagraph` (so after every reading refusal) and after the
  shape-anchor check, and before the automatic-number check and the label checks. None of these depends on the
  range's extent (the automatic-number check reads the range's story type, the label checks its document). The LaTeX
  and the coverage given to the reader are read before, as today.
- Why ends rather than "removed with the range": the display insertion removes more than replacing the range's text
  does. A bookmark from the paragraph's start to after its mark, and a point at the end of the paragraph's text, are
  kept when the range's text is replaced (`probes/result-outside-data.txt`, K1) but removed by the first prototype's
  insertion (D3 in `probes/result-prototype-a.txt`); so is a bookmark over the paragraph with its mark when only the
  selection's end leaves white space (D15). Any item with an end in the extended range therefore refuses; an item that
  lies inside the selection would be removed with the selection anyway (D12), apart from a point at one of the
  selection's ends, which a selection-only replacement can keep and the extension removes (D4; in D16 main removes it
  too, so refusing there is conservative). An item with both
  ends outside the extended range is kept (D12's `all`, 0–13, becomes 0–6).
- `CoversWholeParagraphs` is not changed. It still decides the reading: hidden characters that are not shown, and a
  field without a visible result, are left out of `Range.Text` and count as white space for it, so the display reading
  is accepted (H1, D6), and the rest check then refuses. With hidden text shown, `CoversWholeParagraphs` is false and
  the reading refusal (with the LaTeX context) is shown as today (H3). Its other callers (the editor's conditions,
  `LastEditorInsertion`, the editor's find) only read; none replaces a paragraph.
- Why the story's XML: hidden bookmarks (names starting with `_`, such as `_Ref…`, the target of a cross-reference)
  are not in `Range.Bookmarks` or `Document.Bookmarks` while `Bookmarks.ShowHidden` is false (K2), and
  `ShowHidden` is a Word-wide setting (K7), so reading them through it would make the result depend on the setting or
  change it. The XML of a range names only bookmarks that start and end inside it (a hidden bookmark crossing the
  paragraph is missing from the paragraph's XML), but the whole story's XML names every bookmark of the story, in the
  main text, a footnote and a text box alike, and `Bookmarks.Item(name)` returns a hidden one whatever `ShowHidden`
  is (`docs/WORD-BEHAVIOR.md`). The story's XML is read only when the rest is not empty; in a main text of 267,000
  characters with 300 equations and 300 bookmarks it took about 0.35 s from another process. It is read before
  `InsertionState` starts the undo record (reading `WordOpenXML` inside the record would split the undo step).
- Why `_GoBack` is skipped: it is Word's mark of the last edit at the previous save, not the user's data. Word
  16.0.20729 does not write it (saves through COM and from the UI, `docs/WORD-BEHAVIOR.md`), but a document saved by an
  older Word may carry one in the paragraph just typed, and refusing for it would only make the user select the
  whole paragraph, which removes it anyway.
- A manual page break is not taken by the extension. Word's own page break (`InsertBreak(7)`, Insert → Page Break)
  gets a paragraph of its own (20261229-section-break K17; probe F1: `\[x\]` before it gives the same display
  equation on main and the prototype, the page break kept in its paragraph). A page break with other text after it in
  the paragraph makes `CoversWholeParagraphs` false, and the conversion is refused as today. A document whose text was
  set with U+000C before a later paragraph mark (`Content.Text`) makes Word end a paragraph at the page break, and any
  `Revisions` read in it then hangs Word, on main too (`docs/WORD-BEHAVIOR.md`); that is not handled here.
- After an unexpected failure that is rolled back, the extended range is selected (the range `InsertionState`
  recorded), as for a whole-paragraph selection.
- Exceptions, null handling, threading: unchanged.

**Later note (2026-12-31)**: the bullet on manual page breaks above: a main text with a page break that ends its paragraph is now refused with a message before any `Revisions` read in task 20261230-page-break-revisions (issue #80).

### 3.3 Structure

- `CorrectEqn/Conversion/LatexSelectionConverter.cs`: `TryPrepareEquationRange`, its call, and `WholeParagraphRefusal`
  (3.1, 3.2) only.
- `CorrectEqn/Conversion/ConversionTarget.cs`: `OnlyWhiteSpaceOutside` (3.1, 3.2) and its private
  helpers (section 6) only, placed before `CoversWholeParagraphs`.
- `tools/word-checks/Test-SelectedSpace.ps1`: add cases T33–T78 of section 7 after T32, in that order, with the
  existing helpers (adding helpers is fine). Change the synopsis line to
  `Checks that white space selected around LaTeX survives conversion, and that a display equation takes the plain white space left in its paragraph and refuses anything else there, in hidden Word (T1-T78).`
- `tools/word-checks/Test-EditorConditions.ps1`: add cases W10 and W11 of section 7 after W9, with the existing helpers
  (`New-Conditions`, `Invoke-EditorInsertion`). Change the synopsis line to
  `Checks the LaTeX editor's opening and insertion conditions in hidden Word (W1-W11).`
- `docs/DEVELOPMENT.md`, file table: the row of `Test-SelectedSpace.ps1` becomes
  ``| `tools/word-checks/Test-SelectedSpace.ps1` | Checks that white space selected around the LaTeX stays after conversion, and that a display equation takes the plain white space left in its paragraph and refuses anything else there (see Story conversion checks) |``.
  The command lines of "Story conversion checks" are unchanged.
- `docs/USAGE.md`, section "Inline and display equations": after the paragraph "A display equation occupies its own
  paragraph, so it must be converted by selecting the whole paragraph (or paragraphs). The paragraph's style and
  formatting are kept.", add a new paragraph:
  "A display equation also replaces the spaces, tabs and line breaks left in its paragraph outside the selection, so
  that the equation is alone in its paragraph. This holds for converting, pasting and inserting from the LaTeX
  editor. When anything else is left there, such as hidden text, a
  field, a bookmark, a comment or a tracked change, the display equation is not inserted and a message asks you to
  select the whole paragraph."
  The paragraph "Spaces, tabs and line breaks selected before or after the LaTeX stay in the document; …" of
  "Converting LaTeX in the document" is unchanged.
- `docs/USAGE.ja.md`, the same section: after the paragraph 「別行立て数式は 1 つの段落を占めるので、段落全体（式が複数の段落に
  わたる場合はそれらの段落全体）を選択して変換してください。段落のスタイルと書式はそのまま残ります。」, add a new paragraph:
  「別行立て数式は、段落内で選択範囲の外に残った空白・タブ・改行も一緒に置き換え、数式だけの段落になります。変換、貼り付け、LaTeX エディタからの挿入のいずれでも同じです。そこに隠し文字、フィールド、ブックマーク、コメント、変更履歴などが残っている場合は、別行立て数式を挿入せず、段落全体を選択するよう求めるメッセージを表示します。」
  The paragraph 「LaTeX の前後に選択した空白・タブ・改行は文書に残り、…」 is unchanged.

## 4. Constraints

- **Compatibility:** no public API, setting or message text change; existing messages are reused (R3).
- **Dependencies:** none added.
- **Do not modify:**
  - Core (`CorrectEqn.Core`, its tests);
  - add-in files other than `LatexSelectionConverter.cs` and `ConversionTarget.cs`, and in them anything but 3.3;
  - the existing cases and helpers of the checks and the harness (`tools/`), apart from the two synopsis lines of 3.3; in
    `docs/DEVELOPMENT.md`, `docs/USAGE.md` and `docs/USAGE.ja.md`, anything but the changes of 3.3;
  - the probes and results under `.agents/tasks/` (this task's included), `docs/WORD-BEHAVIOR.md` and past specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: write non-ASCII characters in it
  as code points (`[char]0x3000`, `[char]::ConvertFromUtf32(0x1D465)`), as the existing cases do. Pass a negative
  number to a PowerShell function in parentheses (`(-1)`): written bare, it is passed as a string.
- **Diagnostic log** (from DEVELOPMENT.md, "Diagnostic log"): "Release builds never log. After changing logging calls,
  check both builds" (`Test-DebugLog.ps1`; 3.2 adds a `DebugLog.Write` call, and 8. Validation runs both).
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." Which range is replaced is selection
    handling, so the change is in the add-in; what is read stays in Core, unchanged.
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
    or the first story of that type." The range is extended with `SetRange` to positions of `FinalParagraphs`, which
    slices the same story, and the rest is read with `TrackedText.Slice(selection, …)`. The document-level
    collections read are `Comments` and `Bookmarks.Item(name)` (for names taken from the selection's own story); only
    items whose range has the selection's `StoryType` are kept (T47, T64 and T73 are in a footnote, T46 in a table
    cell).
  - "A LaTeX editor session reads its conversion conditions once, when the editor opens: the macros and whether the
    selection covers whole paragraphs (`EditorConditions`). [...] nothing in a session reads `macros.tex` or the
    coverage again. Explicit delimiters still decide the mode." The extension reads only the paragraphs' bounds
    (`FinalParagraphs`), never `CoversWholeParagraphs`; for an editor insertion the mode still comes from the
    session's `EditorConditions` (W10 passes them explicitly).
  - From "User documentation": each language version stands on its own and describes the same behaviour; describe
    the current behaviour without release-note wording. "Keep one feature per paragraph; start a new paragraph rather
    than appending to an existing one." (3.3 adds a new paragraph.)
- **Existing tests whose expectations change:** none.
  - `Test-EditorTextBox.ps1`, `Test-TestAutomation.ps1 -Expect Present` and every Word check of DEVELOPMENT.md
    "Story conversion checks" ran on a test automation build of the prototype `probes/prototype.diff.txt` (log
    `probes/suite-prototype.log`, Word 16.0.20729): all passed. `Test-EditorWindow.ps1`,
    `Test-ConversionHarness.ps1` and `Test-MessageRecorder.ps1` are not in that log; none of the three runs the
    add-in's conversion in Word.
  - Earlier prototypes: one that extended the range for a replacement too failed `Test-EditorConditions.ps1` W4c (the
    inline equation became display; `probes/suite-prototype-first.log`); one that checked the rest before the
    shape-anchor check (where the old `pasteAtCaret` extension was) failed `Test-CaretShapeAnchors.ps1` (DisplayCaret, DisplaySelectionText,
    DisplayEnvironment) and `Test-PasteLatex.ps1` A28, which expect the shape-anchor message (seen in a suite run on
    2026-12-30 whose log was overwritten by the next run). The prototype of `probes/prototype.diff.txt` has neither.
  - Core is not changed.

## 5. Non-goals

- Replacing an existing equation with display LaTeX when its paragraph holds white space around it: Paste LaTeX of
  `\[y\]` over the inline equation of `  𝑥  ` keeps it inline on main and on the prototype (probe R1). Telling
  explicit display delimiters apart from the editor's covers-based reading (W4c) is a separate change.
- No change to `CoversWholeParagraphs`, to what counts as white space for it, or to its refusal message.
- `_GoBack` is not checked and may be removed with the rest (3.2). A collapsed bookmark at the paragraph's
  start, with white space left before the selection, refuses although the first prototype's insertion kept it (D2 in
  `probes/result-prototype-a.txt`); a point at one of the selection's ends next to white space left in the paragraph
  refuses (D4: the first prototype removed it). The check is conservative.
- White space that is itself a revision (spaces typed with Track Changes on) refuses (D9), although accepting or
  rejecting it later would be possible: any revision in the rest refuses.
- A document whose paragraph ends in a page break typed into `Content.Text` hangs Word on any `Revisions` read
  (3.2); not handled.
- Inline results, references and logos: unchanged (20261230-selected-space).
- Content controls (#65–#68) and other open issues. Comments cannot be added in a footnote or a text box
  (`Comments.Add` throws "comments, footnotes and endnotes can only be added in the main text", D13, K8), so the
  comment check matters for the main text; it reads the document's comments so that it does not throw for other
  stories.

**Later note (2026-12-31)**: the Non-goals item on a paragraph that ends in a page break: such a main text is now refused with a message before any `Revisions` read in task 20261230-page-break-revisions (issue #80).

## 6. Implementation freedom

- How the new cases share helpers within the two check scripts (new helpers are fine; existing ones are not changed).
- The order of the reads inside `OnlyWhiteSpaceOutside` (positions, revisions, items), as long as the result is that of
  section 2.
- The wording of the code comment of 3.2.
- Splitting `OnlyWhiteSpaceOutside` into local functions or private methods of `ConversionTarget` used only by it
  (for example one that names the story's bookmarks), and their names.

## 7. Acceptance criteria

Expected values are copied from `probes/result-prototype.txt`; `𝑥` is U+1D465 and `𝑦` U+1D466 (two UTF-16 units in
`Range.Text`, two positions in Word). Probe cases: T33 A1, T34 A3, T35 A2, T36 A4, T37 A6, T38 A7, T39 A5, T40 A8,
T41 A10, T42 A11, T43 C1, T44 T1, T45 T4, T46 X1, T47 X2, T48 H1, T49 B1, T50 P1, T51 P2, T52 R1, T53 D1, T54 D3,
T55 D4, T56 D5, T57 D6, T58 D7, T59 D8, T60 D9, T61 D10, T62 D11, T63 D12, T64 D14, T65 D15, T66 D16, T67 D17,
T68 D18, T69 D19, T70 D20, T71 D21, T72 D22, T73 D23, T74 D24, T75 D25, T76 D26, T77 D27, T78 D28, W10 E1,
W11 E2. "Main" values
are from the same cases in `probes/result-current.txt`.

"Refused" in a row means: `Invoke-Conversion` gives exactly the message `CorrectEqn: Select the whole paragraph to
convert a display equation.` (the existing helper `Test-Refusal`: one message, `Content.Text` unchanged, no equation,
the selection unchanged), unless the row names another operation and message.

"Both settings" in a row (T68–T73) means: save `Bookmarks.ShowHidden` when the case starts and restore it when it
ends, failed or not (it is a Word-wide setting); run the row once with `ShowHidden` false and once with it true, in
that order, from the same document (after a conversion, one Undo returns to it); each run expects the same result and
that `ShowHidden` still has the value it was set to after the conversion. Hidden bookmarks are read with
`Bookmarks.Exists(name)` and `Bookmarks.Item(name).Range`, which do not depend on `ShowHidden` (K9 in
`probes/result-outside-data.txt`).

Notation in the table: `¶` is U+000D (paragraph mark), `¤` U+0007 (end-of-cell mark), `<TAB>` U+0009, `{U+XXXX}` the
character with that code point.

Unless the row says otherwise, each case of `Test-SelectedSpace.ps1`:
1. creates a new document with `Content.Text` set to *Document*;
2. builds the selection from *Selected*, given as a range of positions;
3. converts it with `Invoke-Conversion` and expects no message;
4. compares `Content.Text`, the paragraph count, the equations (`OMaths.Count` 1, its `Type` and `Range`
   start–end) and the selection (start–end);
5. undoes once (`Undo(1)`) and compares `Content.Text` with its value read just before the conversion.

"Tracked" means `TrackRevisions` is set to true right after step 1, before any edit the row lists and before the
selection is made. For tracked cases that convert, the check also compares `Revisions` as `type@start-end[text]` in
document order, the text after `Revisions.AcceptAll()` (then undone), and `Revisions.Count` after the Undo of step 5
(the existing helper `Test-Result` with `-Revisions`, `-Accepted`, `-UndoRevisions`). For refused rows (tracked or
not) that list revisions, only `Revisions` in that form is compared after the refusal; there is no accept or Undo step.

"Hidden text not shown": as T30–T32 (save `View.ShowHiddenText` and `View.ShowAll`, set both false, restore them when
the case ends, failed or not); "with hidden text shown" is `Content.Text` read with `ShowHiddenText` true for that
read only.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| T33 | Document `a¶  \[x\]  ¶b`; selected 4–9 (`\[x\]`) | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5. (Main: `a¶  𝑥  ¶b¶`, type 1, 4–6, selection 9–9.) The same as the existing T22, which selects 2–12 of the same document | R1, R2 | Automated (Word) |
| T34 | Document `a¶<TAB>{U+3000}\[x\]¶b`; selected 4–9 | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T35 | Document `a¶\[x\] ¶b`; selected 2–7 | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T36 | Document `a¶  $$x$$  ¶b`; selected 4–9 | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T37 | Document `a¶  x  ¶b`; selected 4–5 (`x`, no delimiters) | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5. (Main: type 1 between the spaces) | R1 | Automated (Word) |
| T38 | Document `a¶  \[x\]¶b`; selected 4–10 (`\[x\]` and the paragraph mark) | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T39 | Document `a¶  \begin{equation}x\end{equation}  ¶b`; selected 4–35 | Text `a¶¶𝑥#(1)¶¶b¶`; paragraphs 3; type 0, 2–37; selection 38–38; `Fields.Count` 1. The same as the paragraph's text selected whole (probe A12) | R1, R2 | Automated (Word) |
| T40 | Document `a¶  \begin{align}¶x\\¶y¶\end{align}  ¶b`; selected 4–35 (from `\begin` to the end of `\end{align}`) | Text `a¶¶𝑥#(1)¶𝑦#(2)¶¶b¶`; paragraphs 3; type 0, 2–71; selection 72–72; `Fields.Count` 2 | R1 | Automated (Word) |
| T41 | Document `  \[x\]  ¶b`; selected 2–7 | Text `𝑥¶b¶`; paragraphs 2; type 0, 0–2; selection 3–3 | R1 | Automated (Word) |
| T42 | Document `a¶  \[x\]  `; selected 4–9 | Text `a¶𝑥¶¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T43 | Document `a¶  \[x\]  ¶b`; caret at 6 (range 6–6) | Text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T44 | Tracked. Document `a¶  \[x\]  ¶b`; selected 4–9 | Text `a¶𝑥¶  \[x\]  ¶b¶`; paragraphs 4; type 0, 2–4; selection 15–15; revisions `1@2-5[𝑥¶],2@5-15[  \[x\]  ¶]`; accepted `a¶𝑥¶b¶`; revisions after Undo 0 | R1, R2 | Automated (Word) |
| T45 | Tracked. Document `a¶\[x\] old¶b`; `Range(7, 11).Delete()` (` old` becomes a tracked deletion); selected 2–7 | Refused; `Content.Text` `a¶\[x\] old¶b¶`; revisions `2@7-11[ old]`; selection 2–7. (Main: converts and makes the deletion part of its own) | R3 | Automated (Word) |
| T46 | New document; `Tables.Add(Range(0, 0), 1, 2)`; cell (1, 1) text ` \[x\] `; selected 1–6 | Text `𝑥¶¶¤¶¤¶¤¶`; paragraphs 5; type 0, 0–2; selection 3–3. The same as `\[x\]` alone in the cell (probe X3) | R1, R2 | Automated (Word) |
| T47 | Document `body`; a footnote at 4–4 (`Footnotes.Add`) with text `a¶  \[x\]  ¶b`; selected from the footnote's start + 4 to start + 9 (a range of the footnote story) | The footnote's `Range.Text` is `a¶𝑥¶b`; its `OMaths.Count` 1, type 0, from start + 2 to start + 4; selection start + 5 (both ends). One Undo restores the footnote's `Range.Text` | R1 | Automated (Word) |
| T48 | Document `a¶\[x\] h ¶b`; hidden text not shown; `Range(8, 9).Font.Hidden` true (the `h`); selected 2–7 | Refused; `Content.Text` (hidden text not shown) `a¶\[x\]  ¶b¶`; with hidden text shown `a¶\[x\] h ¶b¶`; selection 2–7. (Main: inline equation, `h` kept; first prototype: `h` removed) | R3 | Automated (Word) |
| T49 | Document `a¶\[x\]  ¶b`; `Bookmarks.Add('spaces', Range(7, 9))`; selected 2–7 | Refused; bookmark `spaces` exists at 7–9. Then one Undo (`Undo(1)` returns true) undoes the `Bookmarks.Add`, the last edit before the conversion: `spaces` no longer exists and `Content.Text` is `a¶\[x\]  ¶b¶` (the refusal added nothing to the undo list) | R3 | Automated (Word) |
| T50 | Document `a¶  x  ¶b`; selected 4–5; `Invoke-Paste` with `\[y\]` (not `Invoke-Conversion`) | No message; paste result true; text `a¶𝑦¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| T51 | Document `a¶  x  ¶b`; selected 4–5; `Invoke-Paste` with `$y$` | No message; paste result true; text `a¶  𝑦  ¶b¶`; paragraphs 3; type 1, 4–6; selection 6–6 (as main) | R5 | Automated (Word) |
| T52 | Document `a¶  $x$  ¶b`; setup: `Invoke-Conversion` of 4–7 (`$x$`), which gives `a¶  𝑥  ¶b¶` with the inline equation at 4–6 and no message; then `Invoke-Paste` with `\[y\]` on the equation's range (`OMaths.Item(1).Range`, 4–6) | No message; paste result true; text `a¶  𝑦  ¶b¶`; paragraphs 3; type 1, 4–6; selection 9–9 (as main). One Undo restores `a¶  𝑥  ¶b¶` (the text read just before the paste) | R4 | Automated (Word) |
| T53 | Document `a¶\[x\]  ¶b`; bookmarks `span` 2–9, `para` 2–10, `sel` 3–5, `end` 9–9; selected 2–7 | Refused; the four bookmarks unchanged (names and ranges) | R3 | Automated (Word) |
| T54 | Document `a¶  \[x\]  ¶b`; bookmarks `para` 2–12, `sel` 5–7, `end` 11–11; selected 4–9 | Refused; the three bookmarks unchanged. (First prototype: converted and removed all three) | R3 | Automated (Word) |
| T55 | Document `a¶\[x\]  ¶b`; bookmark `edge` 7–7 (a point at the selection's end); selected 2–7 | Refused; `edge` at 7–7 | R3 | Automated (Word) |
| T56 | Document `a¶\[x\]  ¶b`; `Comments.Add(Range(7, 9), 'note')`; selected 2–7 | Refused; `Comments.Count` 1 | R3 | Automated (Word) |
| T57 | Document `a¶\[x\]  ¶b`; `Fields.Add(Range(8, 8), -1, 'SET v 1', $false)`; selected 2–7 | Refused; `Content.Text` `a¶\[x\]  ¶b¶`; `Fields.Count` 1. (Main: inline equation; first prototype: the field removed) | R3 | Automated (Word) |
| T58 | Document `a¶\[x\] old¶b`; `TrackRevisions` true, `Range(7, 11).Delete()`, `TrackRevisions` false; selected 2–7 | Refused; revisions `2@7-11[ old]` | R3 | Automated (Word) |
| T59 | Document `a¶\[x\]¶b`; `ContentControls.Add(1, Range(7, 7))` and its `Range.Text` set to two spaces (content 8–10); selected 2–7 | Refused; `ContentControls.Count` 1 | R3 | Automated (Word) |
| T60 | Tracked. Document `a¶\[x\]¶b`; `Range(7, 7).InsertAfter('  ')` (a tracked insertion); selected 2–7 | Refused; revisions `1@7-9[  ]` | R3 | Automated (Word) |
| T61 | Document `a¶  ¶b`; caret at 3 (range 3–3); `Invoke-Paste` with `\[y\]` | No message; paste result true; text `a¶𝑦¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5 (as main) | R1, R5 | Automated (Word) |
| T62 | Document `a¶ h ¶b`; hidden text not shown; `Range(3, 4).Font.Hidden` true; caret at 2 (range 2–2); `Invoke-Paste` with `\[y\]` | Paste result false; exactly the message `CorrectEqn: To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph.`; `Content.Text` `a¶  ¶b¶`; no equation; selection 2–2. (Main: pasted over the paragraph's whole text, the hidden `h` included) | R3 | Automated (Word) |
| T63 | Document `a¶  \[x\]  ¶b`; bookmarks `all` 0–13, `latex` 4–9 (the selection itself); selected 4–9 | Converted: text `a¶𝑥¶b¶`; paragraphs 3; type 0, 2–4; selection 5–5; bookmarks after: only `all`, at 0–6 | R1 | Automated (Word) |
| T64 | Document `body`; a footnote at 4–4 with text `a¶\[x\]  ¶b`; then `Comments.Add(Range(0, 2), 'body note')` (the order of probe D14); selected from the footnote's start + 2 to start + 7 | No message; the footnote's `Range.Text` `a¶𝑥¶b`; its `OMaths.Count` 1, type 0, from start + 2 to start + 4; `Comments.Count` 1 | R1 | Automated (Word) |
| T65 | Document `a¶\[x\]  ¶b`; bookmark `para` 2–10 (the paragraph with its mark), no other; selected 2–7 | Refused; `para` at 2–10. (Main: inline, `para` 2–7; first prototype: converted, `para` removed) | R3 | Automated (Word) |
| T66 | Document `a¶  \[x\]¶b`; bookmark `end` 9–9 (a point at the selection's end, no white space after it); selected 4–9 | Refused; `end` at 9–9. (Main: inline, `end` removed too; first prototype: converted, `end` removed) | R3 | Automated (Word) |
| T67 | Document `a¶\[x\]  ¶b`; `ContentControls.Add(0, Range(2, 9))` (a rich text control around the paragraph's text; its content is 3–10); selected from the control's content start to start + 5 (3–8) | Refused; `ContentControls.Count` 1; `Content.Text` `a¶\[x\]  ¶b¶`. (First prototype: converted, the control removed) | R3 | Automated (Word) |
| T68 | Document `a¶\[x\]  ¶b`; hidden bookmark `_Ref1` 7–9 (the two spaces); selected 2–7; both settings | Refused; `_Ref1` at 7–9 | R3 | Automated (Word) |
| T69 | Document `a¶\[x\]  ¶b`; bookmark `_GoBack` 9–9 (a point at the end of the paragraph's text); selected 2–7; both settings | `Content.Text` `a¶𝑥¶b¶`; one equation, type 0, at 2–4; `Bookmarks.Exists("_GoBack")` false. One Undo: `Content.Text` `a¶\[x\]  ¶b¶`, `_GoBack` at 9–9 | R1 | Automated (Word) |
| T70 | Document `a¶\[x\]  ¶b`; hidden bookmark `_Ref2` 1–8 (from the first paragraph's mark into the spaces); selected 2–7; both settings | Refused; `_Ref2` at 1–8 | R3 | Automated (Word) |
| T71 | Document `a¶\[x\]  ¶b`; hidden bookmark `_Ref3` 8–11 (from the spaces into the last paragraph); selected 2–7; both settings | Refused; `_Ref3` at 8–11 | R3 | Automated (Word) |
| T72 | Document `a¶\[x\]  ¶b`; hidden bookmark `_Ref4` 0–11 (both ends outside the extended range 2–9); selected 2–7; both settings | `Content.Text` `a¶𝑥¶b¶`; one equation, type 0, at 2–4; `_Ref4` at 0–6. One Undo: `_Ref4` at 0–11 | R1 | Automated (Word) |
| T73 | Document `body text`; a footnote at 4 whose text is `a¶\[x\]  ¶b`; hidden bookmark `_Ref5` over the footnote's two spaces (footnote start + 7 to + 9); the footnote's `\[x\]` selected (start + 2 to + 7); both settings | Refused; the footnote's text `a¶\[x\]  ¶b`; `_Ref5` at the same positions | R3 | Automated (Word) |
| T74 | Document `a¶\[x\]  ¶b`; `ContentControls.Add(0, Range(0, 9))` (a rich text control over the first two paragraphs; its range is 1–10); selected 3–8 (`\[x\]`, found in its paragraph's text) | Refused; `ContentControls.Count` 1, the control at 1–10; `Content.Text` `a¶\[x\]  ¶b¶` | R3 | Automated (Word) |
| T75 | Document `a¶\[x\]  ¶b`; `ContentControls.Add(0, Range(2, 11))` (over the last two paragraphs; its range is 3–12); selected from the control's start to start + 5 (3–8) | Refused; `ContentControls.Count` 1, the control at 3–12 | R3 | Automated (Word) |
| T76 | Document `a¶\[x\]  ¶b c`; bookmark `gone` 12–13 (`c`); Track Changes on, `Range(12, 13).Delete()`, Track Changes off; selected 2–7 | `Content.Text` `a¶𝑥¶b c¶`; one equation, type 0, at 2–4; one revision, a deletion of `c` at 7–8; `gone` at 7–8 (a bookmark in a tracked deletion elsewhere in the story does not stop the check) | R1 | Automated (Word) |
| T77 | As T76 with the hidden bookmark `_Ref9` instead of `gone` | As T76, with `_Ref9` at 7–8 | R1 | Automated (Word) |
| T78 | Document `a¶\[x\]  ¶b`; bookmark `gone` 7–9 (the two spaces); Track Changes on, `Range(7, 9).Delete()`, Track Changes off; selected 2–7 | Refused; `gone` at 7–9; `Content.Text` `a¶\[x\]  ¶b¶` | R3 | Automated (Word) |
| W10 | In `Test-EditorConditions.ps1`. Document `a¶  x  ¶b`; selected 4–5; `Invoke-EditorInsertion '\[y\]' $false (New-Conditions $true '')` | Result true, no messages; text `a¶𝑦¶b¶`; `OMaths.Count` 1, type 0, 2–4; selection 5–5 | R1 | Automated (Word) |
| W11 | In `Test-EditorConditions.ps1`. Document `a¶  x  ¶b`; `Bookmarks.Add('lead', Range(2, 4))`; selected 4–5; `Invoke-EditorInsertion '\[y\]' $false (New-Conditions $true '')` | Result false; exactly the message `CorrectEqn: To insert a display equation, place the cursor in an empty paragraph or select the whole paragraph before opening the editor.`; `Content.Text` `a¶  x  ¶b¶`; no equation; selection 4–5; bookmark `lead` at 2–4 | R3 | Automated (Word) |
| M1 | Claude, hidden Word: the probe `probes/display-spaces.ps1` on a test automation build of the implementation | Its output equals `probes/result-prototype.txt`, apart from the `(N ms)` lines and the first line (Word's version) | R1–R5 | Manual (Claude) |
| M2 | Tester, Word with the add-in (normal build), UI in Japanese. Close Word; start Word with a blank document; on 校閲, 変更履歴の記録 off; input mode 半角英数. "Type" means pressing the keys without clicking first. Type `a`, **Enter**, two spaces, `\[x\]`, two spaces, **Enter**, `b`. Press **↑**, then **Home**, then **→** 2 times, then **Shift+→** 5 times (`\[x\]` selected). Click **挿入 → LaTeX → LaTeX → 数式** (the button 「LaTeX → 数式」 in the LaTeX group of the 挿入 tab). After checking the result, close Word without saving | The second line holds only the equation `𝑥`, centred between the page margins (on main it sits near the left margin, after the two spaces). The first line reads `a` (Word may have capitalized it `A`), the third `b`. No message box. (Typing and selecting were checked in Word with the input mode off on 2026-12-30 with `probes/m2-keys.ps1`, which sends these keys: the text was `a¶  \[x\]  ¶b¶` and the selection 4–9) | R1 | Manual |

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
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Debug
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release
# every command of DEVELOPMENT.md "Story conversion checks" (Test-SelectedSpace.ps1 and Test-EditorConditions.ps1 included)
# M1: powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 900 .agents/tasks/20261230-display-spaces/probes/display-spaces.ps1 -Bin CorrectEqn/bin/Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1`, the Word checks and M1,
  Claude asks the human for a standing task: do not type and do not start Word until Claude reports the end.
- The Debug build registers the Debug add-in (DEVELOPMENT.md, "Diagnostic log"); the test automation build after it
  registers Release again before the Word checks.
- The last two commands restore the normal add-in build.
- M2 is run by the human on the normal build, after the automated validation.

## 9. Open questions

- Q1 (hidden text outside the selection) was decided on 2026-12-30: refuse, together with every other kind of
  data outside the selection (option C).
- Q2 (added by the spec review; decided by the human on 2026-12-30): hidden bookmarks are always checked, whatever
  `Bookmarks.ShowHidden` is and without reading or changing it, except `_GoBack` (3.2). Earlier options were A: let
  the result follow `ShowHidden` (it then refused `_Ref…` targets only with the setting on); B: skip every name
  starting with `_` (a cross-reference target could be removed); C: read with `ShowHidden` set false (the same as B,
  and it changes a Word-wide setting, K7). Probes for the decision (`probes/hidden-bookmarks.ps1`,
  `probes/result-hidden-bookmarks.txt`, `docs/WORD-BEHAVIOR.md`): Word 16.0.20729 writes no `_GoBack` on any save,
  through COM or from its UI; `_Ref…` and `_Toc…` lie on the heading they mark. Probes D18–D23 check the result with
  `ShowHidden` false and true, and that the conversion leaves the setting as it was.
- Q3 (added by the spec review; decided by the human on 2026-12-30: option B, written into 3.3): the user guide change (3.3) is only in "Converting LaTeX in the document". Paste
  LaTeX and the editor follow the same rule (R1, R3), but their sections link to "Inline and display equations",
  whose paragraph "A display equation occupies its own paragraph, so it must be converted by selecting the whole
  paragraph (or paragraphs)." says nothing about the white space taken or the refusal. DEVELOPMENT.md also says
  "Keep one feature per paragraph; start a new paragraph rather than appending to an existing one". Options: A: as
  3.3 (two sentences in the conversion paragraph); B: put the rule (white space taken, anything else refused) in a
  paragraph of "Inline and display equations", which the paste and editor sections already link to, and leave the
  conversion paragraph as it is or point to it; C: A plus one sentence in "Pasting LaTeX". Recommendation: B, as a new
  paragraph after "A display equation occupies its own paragraph, …", so that the rule is stated once for all three
  operations.
- Q4 (added by the spec review; decided by the human on 2026-12-30): option B. The first version of "plain" checked
  only items with an end in a non-empty part of the rest, and missed a bookmark over the paragraph with its mark when
  only the selection's end left white space (D15) and a point at the selection's end with no white space after it
  (D16). Items with an end anywhere in the extended range now refuse (section 2, 3.2).
- Q5 (added by the spec review; decided by the human on 2026-12-30: option B, written into 3.3 without naming the
  selection's content): the new user-guide paragraph of 3.3 opens with "When only the LaTeX is selected, or
  the cursor is in it" (「LaTeX だけを選択した場合や、カーソルを LaTeX の中に置いた場合も」) and then says "This holds for
  converting, pasting and inserting from the LaTeX editor". For a paste or an editor insertion the selection is not
  LaTeX: it is the text being replaced (`x` in `  x  `, T50, W10) or a caret in a paragraph of white space (T61, T62).
  Also, "Pasting LaTeX" still says "a display equation needs the cursor in an empty paragraph or the whole paragraph
  selected", while T50 and W10 now give a display equation with only part of the paragraph selected (main already
  read them as display, but inserted them inline). Options: A: keep 3.3 as written; B: word the condition for all three
  operations, e.g. "When the selection, or the LaTeX found around the cursor, leaves only white space in its
  paragraph, …" (and the same in Japanese); C: B plus a clause in "Pasting LaTeX" (and its Japanese section) that
  points to the new paragraph.
