# Paste LaTeX from the clipboard as an equation

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261218-paste-latex
- Branch: agents/paste-latex (the first draft is kept on archive/paste-latex)

---

## History

Put on hold on 2026-12-18 before approval: while a new modern comment is being written and not yet posted, the
add-in sees a collapsed main-text selection after the commented word, and the paste would have put the equation into
the main text. Resumed the same day: in that state reading `Document.TrackRevisions` raises Word error 4605, and
`Convert` now refuses on it (issue #3, task 20261218-comment-card-refusal). The paste makes the same check (3.2
step 2). The insertion probes in `probes/` were run again against the build of 3102279 with the same results as
before (docs/WORD-BEHAVIOR.md "Inserting at a caret").

---

## 1. Objective

Users who write LaTeX in an editor that closes brackets for them (VS Code and the like) currently paste it into Word,
select it, and press **LaTeX → Equation**. A new ribbon button, **Paste LaTeX**, takes the LaTeX from the clipboard
and inserts the converted equation at the cursor (or in place of the selection) in one step, as one undo step.
Success: everything a selection conversion accepts can be pasted, with the same refusals (comments included), the
same inline/display rules, the same caret placement and the same result in the document as typing that LaTeX there
and converting it.

## 2. Requirements

- R1: A ribbon button **Paste LaTeX** (JA 「LaTeX を貼り付け」) in the Insert tab's LaTeX group reads the clipboard's
  Unicode text and converts it as a selection conversion would convert that text.
- R2: With a caret, the result is inserted at the caret; with a non-empty selection, it replaces the selection.
- R3: Inline or display is decided by the LaTeX exactly as for a selection (delimiters, display environments).
  Undelimited LaTeX is a display equation when the target covers whole paragraphs: a caret in a paragraph that is
  empty or holds only whitespace, or a selection covering whole paragraphs; otherwise it is inline.
- R4: Display math whose target does not cover whole paragraphs is refused with a paste-specific message.
- R5: Every refusal of a selection conversion applies to the paste target, with the same message unless 3.2 names
  a paste-specific one: comments, Word refusing `TrackRevisions` (a new comment being written, Read Mode, editing
  restricted to filling in forms), Original view with Track Changes on, selections that are not plain text, tracked
  revisions in the selection, display math in a paragraph with a shape anchor, automatic numbers outside the main
  text, labels already used, undefined or too long references, conversion errors, declined approximations.
- R6: A caret inside an equation or inside a field is refused (3.2). A caret right before or after an equation is
  accepted, and the pasted inline math joins that equation, as a conversion of LaTeX typed there does.
- R7: The clipboard is read as plain text only, and never written or cleared. No text (or only whitespace) is
  refused with a message.
- R8: On any refusal or error the document is unchanged. A successful paste is one undo step, named like a
  conversion.
- R9: The existing **LaTeX → Equation** behaves exactly as before.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public API. Add-in internals that other code (the ribbon and the check script) relies on:

```csharp
namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    // Existing; behavior unchanged.
    internal static void Convert(Word.Application application);

    // Ribbon entry: reads the clipboard (3.2 step 1), then Paste(application, text).
    internal static void PasteClipboard(Word.Application application);

    // Pastes the given LaTeX at the current selection (3.2 steps 2 onwards). Called by tools/Test-PasteLatex.ps1
    // through reflection, so that checks never touch the user's clipboard. text is never null.
    internal static void Paste(Word.Application application, string text);
}
```

Ribbon (`LatexRibbon.GetCustomUI`): a new button right after `ConvertLatex`:

```xml
<button id="PasteLatex" label="{UiStrings.Current.PasteLabel}" size="large" imageMso="Paste"
  screentip="{UiStrings.Current.PasteScreenTip}" onAction="PasteLatex" />
```

with callback `public void PasteLatex(Office.IRibbonControl control)`, and the action passed in through the
`LatexRibbon` constructor from `ThisAddIn` like `convert`. No keyboard shortcut (no `KeyBindings`).

New strings in `UiStrings` (abstract property, Japanese, English):

| Property | Japanese | English |
|---|---|---|
| `PasteLabel` | `LaTeX を貼り付け` | `Paste LaTeX` |
| `PasteScreenTip` | `クリップボードの LaTeX を Word の数式に変換して貼り付けます` | `Paste the LaTeX on the clipboard as a Word equation` |
| `NoClipboardText` | `クリップボードに貼り付けられるテキストがありません。` | `The clipboard holds no text to paste.` |
| `ClipboardUnreadable` | `クリップボードを読み取れませんでした。もう一度試してください。` | `Could not read the clipboard. Try again.` |
| `PasteInsideEquationOrField` | `数式やフィールドの中には貼り付けられません。` | `Cannot paste inside an equation or a field.` |
| `PasteDisplayRequiresWholeParagraph` | `別行立て数式は、空の段落にカーソルを置くか段落全体を選択してから貼り付けてください。` | `To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph.` |


### 3.2 Behavioral contract

`PasteClipboard`, in order; each refusal shows its message box and stops with the document unchanged:

1. Clipboard. If `Clipboard.ContainsText(TextDataFormat.UnicodeText)` is false, or the text is empty or only
   whitespace (`string.IsNullOrWhiteSpace`): `NoClipboardText`. If reading throws (`ExternalException`, the
   clipboard held by another program) after a bounded retry (implementation freedom, at most about 0.5 s in total):
   `ClipboardUnreadable`. Otherwise call `Paste(application, text)`.

`Paste(application, text)`. The target is `application.Selection.Range.Duplicate`. Steps 2–7 are the selection
conversion's checks with the same messages, applied to the target. Steps 2, 3, 5 and 6 are one call,
`ConversionTarget.CheckInsertionTarget(range)` (returns the refusal message or null; reads only and never changes the
document), meant for any later way of inserting at the selection too; step 4 comes after it (amended 2026-12-18 by the
human, before release, so that the target check is one call):

2. Comment story: `ConversionInComment` (as `Convert`). Then, before any other read from Word, the `TrackRevisions`
   read of `Convert`: Word error 4605 (`COMException` with `ErrorCode` `unchecked((int)0x800A11FD)`) shows
   `ConversionUnavailable`, with the same debug log line, and nothing more is read from Word. Other reads can close
   an unposted comment's card (docs/WORD-BEHAVIOR.md "Stories other than the main text"). Reading the clipboard in
   step 1 reads nothing from Word.
3. Non-empty target: `ConversionTarget.TrimEndOfCellMark`.
4. `MacroFile.TryLoad` (macros apply as in a conversion); refusal as `Convert`. Made after steps 5 and 6.
5. Track Changes on (the value read in step 2) and Original view: `RevisionsInOriginalView`.
6. Target checks.
   - Non-empty target: `ConversionTarget.IsPlainText`, else `SelectionNotPlainText`; then the revision refusal of
     `Convert` (`RevisionsWithTrackingOff` / `RevisionsNotSupported`).
   - Caret (collapsed target): refused with `PasteInsideEquationOrField` when the caret is inside an equation
     (an `OMath` of the caret's paragraph with `Start < caret < End`; at `Start` or `End` the paste goes ahead and
     Word joins the result into that equation, as for a conversion), inside a field (a field
     of the caret's paragraph with `Code.Start - 1 < caret < Result.End + 1`, as `IsPlainText` delimits fields), or
     at a table's end-of-row mark (`ConversionTarget.CellAt` returns null while `wdWithInTable` is true). A collapsed
     `Range.Fields` is empty inside a field result (docs/WORD-BEHAVIOR.md "Inserting at a caret"), so the fields
     are taken from the paragraph.
7. Text. The text is normalized as `ReadEquation` normalizes a selection (`\r` and `\v` to `\n`, `\t` to a space;
   a `\r\n` becomes two `\n`, which keeps positions for the error context). It is the error context of every
   conversion error message (`LatexErrorText.Describe`), so `⟨here⟩` points into the clipboard text.
   - A reference (`EquationReference.TryRead`): the label checks of `Convert` (`LabelTooLong`,
     `ReferenceUndefined`), then `InsertionState.InsertReference` at the target. The caret ends after the field as
     after a converted reference.
   - Otherwise `LatexInputReader.Read(text, ConversionTarget.CoversWholeParagraphs(target))`. A
     `DisplayRequiresWholeParagraph` error shows `PasteDisplayRequiresWholeParagraph` (with the usual error
     context); every other error kind shows the message `Convert` shows. Approximation is offered and declined as
     in `ReadEquation`.
   - Display math at a caret in a paragraph holding only whitespace: the target is widened to the paragraph's
     content (`TrackedText.FinalParagraphs(target)`, from its `Start` to `End - 1`) before insertion, so the
     whitespace is replaced. Without widening Word keeps the spaces and makes the equation inline
     (docs/WORD-BEHAVIOR.md "Inserting at a caret"). In an empty paragraph the target stays collapsed.
   - Then the display checks of `Convert` in order: shape anchor (`DisplayWithShapeAnchor`), automatic numbers
     outside the main text (`AutomaticNumberOutsideMainText`), labels already used (`LabelAlreadyUsed`).
8. Insertion as `Convert`: `FlatOpcPackage.Create(paragraph, target.Paragraphs[1].Range.WordOpenXML)`,
   `InsertionState.Insert`, `EquationFields.UpdateEquationNumbers`, `PlaceCaretAfterEquation`, `EndRecord`. The undo
   entry is `UndoEntry` (“LaTeX → 数式” / “LaTeX → Equation”). Failure handling and rollback as `Convert`
   (`ReportInsertionFailure`, `CloseRecord`).

Results (all from the probes in docs/WORD-BEHAVIOR.md "Inserting at a caret"):

- The document after a paste is the document after typing the same text at the target (or over the selection) and
  converting it, apart from Track Changes. Caret placement is that of a conversion: after an inline equation or
  reference; at the start of the next paragraph after a display equation, adding an empty paragraph (in the same
  cell, note) when there is none.
- With Track Changes on, the equation (or reference) is recorded as an insertion and a replaced selection as a
  deletion; no LaTeX deletion is recorded. A display equation pasted into an empty or whitespace-only paragraph also
  records the replaced paragraph mark (and the whitespace) as deleted, so All Markup shows one deleted paragraph
  mark; this is the same kind of revision a conversion of `$$…$$` leaves.
- In a note's or comment's first paragraph the note's reference mark precedes the caret, so the target never covers
  the whole paragraph there and display math is refused, as for a selection.

Other contract points:

- Exceptions: none escape the ribbon callbacks; unexpected exceptions are reported as in `Convert`.
- Null / empty: `Paste` is never called with null; empty or whitespace-only text never reaches it from the ribbon.
  When called with such text it reports the `Empty` conversion error as `Convert` does for an empty selection.
- Thread safety: Office calls the ribbon on Word's STA thread, which `System.Windows.Forms.Clipboard` requires. No
  other threads.
- Ownership / lifetime: nothing is kept between calls; the clipboard is only read.
- Logging: Debug builds log the steps like `Convert` (`DebugLog.WriteConversionStart` with "Paste: …", a
  `"Refused: …"` line per refusal, and the LaTeX as in "Resolved: … LaTeX: …"); Release builds have no `DebugLog`
  calls.

### 3.3 Structure

- Project / namespace: `CorrectEqn` (add-in) only. No change to `CorrectEqn.Core` or `CorrectEqn.Update`.
- Relationship to existing code: `ThisAddIn` passes `() => LatexSelectionConverter.PasteClipboard(this.Application)` to
  `LatexRibbon`. `Convert` and `Paste` share the checks of steps 2–8; how they share them (extracted private
  methods, a target type) is implementation freedom, but the checks are not duplicated.
- `tools/ConversionHarness.ps1` (its only change; the other `tools/` scripts are not changed): a new function `Invoke-Paste -Range <range> -Text <string>` that selects the range
  (collapsed or not) and calls `LatexSelectionConverter.Paste` through reflection, returning the messages like
  `Invoke-Conversion`. Existing functions unchanged.
- `tools/Test-PasteLatex.ps1` (new): the automated cases of section 7, written like `Test-CaretShapeAnchors.ps1`
  (one FAIL line per deviation, a count on the last line, exit code 1 on any failure, `-Configuration`, `-Case`).
  Listed in docs/DEVELOPMENT.md: in the "Story conversion checks" command list and in the file table
  (`Checks pasting LaTeX at the cursor or over a selection (see Story conversion checks)`).
- docs/DEVELOPMENT.md file table: the `CorrectEqn/LatexSelectionConverter.cs` row becomes
  `Coordinates conversion and pasting, refusal checks and undo records`.
- README changes (English `README.md`, Japanese `README.ja.md`), in the Usage section, a new paragraph right after
  the paragraph that starts "With nothing selected, …" / 「何も選択していない場合は、…」:

  EN:
  > To insert LaTeX written elsewhere, copy it and press **Insert → LaTeX → Paste LaTeX**. The LaTeX on the clipboard
  > is converted and inserted at the cursor, or replaces the selected text. It is read as plain text, and the
  > clipboard is left as it is. Everything that can be converted from a selection can be pasted, including
  > `\ref{…}` / `\eqref{…}`, where conversion is possible, with the same rules for inline and display equations
  > (below): a display equation needs the cursor in an empty paragraph or the whole paragraph selected. The cursor
  > cannot be inside an equation or a field. A paste is one undo step, and with Track Changes on the equation is
  > recorded as an insertion.

  JA:
  > 別の場所で書いた LaTeX は、コピーしてから **挿入 → LaTeX → LaTeX を貼り付け** を押すと、クリップボードの
  > LaTeX を数式に変換してカーソル位置に挿入します（文字列を選択している場合は、選択範囲と置き換えます）。
  > クリップボードの内容は書式なしのテキストとして読み取り、変更しません。選択して変換できるもの（`\ref{…}` /
  > `\eqref{…}` を含む）はすべて、変換できる場所であれば貼り付けられます。インライン数式と別行立て数式の規則も
  > 変換と同じで（下記）、別行立て数式は空の段落にカーソルを置くか、段落全体を選択して貼り付けます。数式や
  > フィールドの中には貼り付けられません。1 回の貼り付けは元に戻す操作 1 回分で、変更履歴の記録がオンのときは
  > 数式が挿入として記録されます。

  In "Inline and display equations", after the table, a new paragraph:
  EN: `When pasting, a cursor in an empty paragraph counts as the whole paragraph selected.`
  JA: `貼り付けでは、空の段落に置いたカーソルは段落全体の選択と同じに扱います。`
  In "Inline and display equations", after that paragraph, another new paragraph:
  EN: `An inline equation converted or pasted right next to another equation, with nothing between them, joins it:
  Word makes the two one equation. Word also joins two equations when the text between them is deleted later. Leave
  a space or other text between equations that should stay separate.`
  JA: `ほかの数式のすぐ前後に、間に何もない状態でインライン数式を変換または貼り付けると、Word が二つを一つの数式に
  まとめます。後から間の文字を削除した場合も、Word は二つの数式をまとめます。別々にしておきたい数式の間には、空白
  などの文字を入れてください。`

## 4. Constraints

- Compatibility: net472, LangVersion as in the project; no new references or packages (`System.Windows.Forms` is
  already referenced). No change to the existing command's behavior, strings or ribbon controls.
- Do not modify: `CorrectEqn.Core` and its tests, `CorrectEqn.Update` and its tests, generated files
  (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings in `CorrectEqn.csproj`,
  `docs/WORD-BEHAVIOR.md` and `.agents/`. `CorrectEqn.csproj` changes only if a new `.cs` file is added, and then in
  its existing format (one-line `<Compile Include=… />` items, no final newline: Visual Studio rewrites it so).
- Conventions: `.editorconfig` and analyzers; English code and comments; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; the add-in reads the clipboard and the selection, inserts,
    handles undo, fields and messages. Inline/display, delimiters and references are decided only by
    `LatexInputReader.Read` and `EquationReference.TryRead`.
  - The add-in writes nothing to the document except the converted equation, reference fields and updated results of
    its own fields. The paste writes no LaTeX text to the document at any point.
  - Positions, inserted ranges and rollback selections come from the target's own story (`Duplicate` +
    `SetRange`, `Expand(wdStory)`), never from document-level ranges (the widened range of 3.2 step 7 included).
  - User-facing strings live in `UiStrings`, in Japanese and English.
  - README wording rules: user-facing, each language complete on its own, the same functionality in both, current
    behavior only, one feature per paragraph. `ReadmeConsistencyTests` must stay green (the new text names no
    command in the Supported / Approximate / Not supported sections).
  - Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
  - Word checks: the scripts start their own hidden Word and need Word closed.
- Existing tests whose expectations change: none. No Core code changes, so the Core and Update test suites run
  unchanged; the existing Word check scripts (`Test-StoryConversions`, `Test-TrackedRevisions`, `Test-LabelAddition`,
  `Test-SidesetDialog`, `Test-CaretShapeAnchors`) must pass unchanged, which guards R9.

## 5. Non-goals

- Auto-closing brackets while typing, keyboard shortcuts, `KeyBindings`, or changes to Word's own Paste (Ctrl+V).
- Reading rich text, HTML or other clipboard formats; converting a clipboard of prose with several `$…$` pieces.
- Writing to or clearing the clipboard.
- Changing `Convert`'s behavior, messages or caret rules, or refactoring beyond sharing the checks of 3.2.
- Changes to `CorrectEqn.Core` (including `LatexInputReader` and its whitespace rules).
- Pasting inside an equation (into Word's equation editor) or into a field result.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private / internal types and methods; how `Convert` and `Paste` share their checks.
- The clipboard retry (count and wait, within about 0.5 s).
- The helper that finds an equation or field around a caret (positions as in 3.2 step 6).
- The layout of `Test-PasteLatex.ps1` and its case table.

## 7. Acceptance criteria

> Define test cases **before implementation**. Codex implements these as tests.
> Each case must fail if the behavior it covers breaks.
> For things that are hard to test automatically (GUI, etc.), set Verification to "Manual" and write the steps.

Automated cases are rows of `tools/Test-PasteLatex.ps1` (hidden Word, `Invoke-Paste`). `|` marks the caret and
`[…]` a selection; paragraphs are separated by `¶`. Unless stated, every case also checks: the messages shown (none
for a success); on a refusal, the story text and `OMaths.Count` unchanged; on a success, one `Document.Undo(1)`
restores the story text exactly. "Same as conversion" means: a second document built with the LaTeX typed at the
target (over the selection) and converted with `Invoke-Conversion` has the same story text, `OMath` types, paragraph
count and selection start/end.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `ab |cd`, text `$x^2$` | One inline `OMath` between `ab ` and `cd`, 1 paragraph, caret right after the equation; same as conversion | R1, R2, R3 | Automated |
| A2 | `ab |cd`, text `x^2` (undelimited) | Inline; same as conversion | R3 | Automated |
| A3 | `p1¶|¶p3`, text `\frac{a}{b}` | Display `OMath` (`Type` 0) as paragraph 2, 3 paragraphs, caret at the start of `p3`; same as conversion | R3 | Automated |
| A4 | `p1¶|` (empty last paragraph), text `$$a$$` | Display; an empty paragraph added after it holds the caret; same as conversion | R3 | Automated |
| A5 | `p1¶  |  ¶p3` (only spaces), text `\frac{a}{b}` | Display; paragraph 2 holds the equation only (no spaces left); same as conversion of `p1¶[  \frac{a}{b}  ]¶p3` | R3, 3.2 step 7 | Automated |
| A6 | `ab |cd`, text `$$a$$` | Refused: `PasteDisplayRequiresWholeParagraph` text, followed by an error context containing `⟨here⟩` (JA marker as in the string table) | R4 | Automated |
| A7 | `ab [XY] cd`, text `$y$` | `XY` replaced by an inline equation; `ab ` and ` cd` kept; same as conversion of `ab [$y$] cd` | R2 | Automated |
| A8 | `p1¶[XY]¶p3` (whole paragraph content selected), text `a+b` | Display equation as paragraph 2 | R2, R3 | Automated |
| A9 | Caret in a comment (`Comments.Add` with text `note`, caret after `no`), text `$y$` | Refused: `ConversionInComment`; the comment's text unchanged | R5 | Automated |
| A10 | `see $x+y$ end` converted first, caret strictly inside the equation (`OMath.Range.Start + 1`), text `$z$` | Refused: `PasteInsideEquationOrField`; one `OMath` with its text unchanged | R6 | Automated |
| A11 | `a ` + field `QUOTE "xyz"` + ` b`, caret inside the result (`Result.Start + 1`), text `$z$` | Refused: `PasteInsideEquationOrField` | R6 | Automated |
| A12 | Caret at the end-of-row mark of a 1×2 table, text `$z$` | Refused: `PasteInsideEquationOrField`; table unchanged | R6 | Automated |
| A13 | Caret right after, then right before, an equation converted from `see $x$ end` (also at the caret the conversion left), text `$y$` | One `OMath` holding both contents (joined); same as conversion of `see $x$$y$ end` / `see $y$$x$ end` with the new LaTeX selected | R6 | Automated |
| A14 | `ab |cd`, text `$\foo$` | Refused: the `UnsupportedCommand` message for `\foo`; the error context is built from the clipboard text, with the marker (`⟨here⟩`, JA as in the string table) right before `\foo` | R5, R8 | Automated |
| A15 | `ab |cd`, text `$a\shortmid b$` (the harness answers No to the approximation question) | The approximation question shown, then refused; document unchanged | R5 | Automated |
| A16 | `p1¶|¶p3`, text `\begin{equation}`CRLF`a=1\label{eq:p}`CRLF`\end{equation}`; then `see | here` in a new last paragraph, text `\eqref{eq:p}` | First: display with number `(1)` (a `SEQ Equation` field with result `1`). Second: `see (1) here` with one REF field `REF CEq_eq_cp \h \* CHARFORMAT`, caret right after `)` | R1, R5 | Automated |
| A17 | `see | here`, text `\eqref{eq:none}` | Refused: `ReferenceUndefined` for `eq:none` | R5 | Automated |
| A18 | Document holding A16's labeled equation; `p1¶|¶p3` after it, text `\[ y \tag{B}\label{eq:p} \]` | Refused: `LabelAlreadyUsed` for `eq:p` | R5 | Automated |
| A19 | Footnote with text `note¶` + empty second paragraph, caret there, text `$$y$$` | Display in the note's second paragraph, caret in an empty paragraph added inside the note; the footnote count and the note's text before it unchanged; same as conversion | R3, R5 | Automated |
| A20 | Footnote `note`, caret right after `note` (first paragraph), text `y` | Inline (the reference mark precedes the caret); the equation stays inside the note after save and reopen | R3 | Automated |
| A21 | Footnote: caret in an empty second paragraph, text `\begin{equation} y \end{equation}` | Refused: `AutomaticNumberOutsideMainText` | R5 | Automated |
| A22 | Empty cell (1,1) of a 1×2 table, caret in it, text `$$a$$` | Display in cell (1,1); the caret paragraph is added inside the same cell; same as conversion | R3 | Automated |
| A23 | Header `h|d`, text `$y$` | Inline in the header; main text unchanged | R5 | Automated |
| A24 | Track Changes on: `ab |cd`, text `$x^2$` | `Revisions` lists exactly one insertion and no deletion; one undo leaves no revision | R8, 3.2 | Automated |
| A25 | Track Changes on: `p1¶|¶p3`, text `$$a$$` | Revisions: one insertion and one deletion whose text is a paragraph mark only; one undo leaves no revision | 3.2 | Automated |
| A26 | Track Changes off, `ab [XY] cd` with `XY` a tracked insertion (made with tracking on, then tracking off), text `$y$` | Refused: `RevisionsWithTrackingOff` | R5 | Automated |
| A27 | Track Changes on, Original view (`View.RevisionsFilter.View = wdRevisionsViewOriginal`), `ab |cd`, text `$y$` | Refused: `RevisionsInOriginalView` | R5 | Automated |
| A28 | Display `\[a\]` at a caret in an empty paragraph holding a text box anchor (`Shapes.AddTextbox` anchored there) | Refused: `DisplayWithShapeAnchor` | R5 | Automated |
| A29 | `Paste` with text `   ` | Refused: the `Empty` conversion message | 3.2 | Automated |
| A30 | `p1¶|¶p3`, text `\begin{align*}`CRLF`a&=1\\`CRLF`b&=2`CRLF`\end{align*}` | One display equation as paragraph 2, 3 paragraphs | R1, 3.2 step 7 | Automated |
| A31 | Save as .docx and reopen after A1 and A3 | The same story text and `OMath` types | R1 | Automated |
| A32 | Copy `$\frac{a}{b}$` from Notepad, put the caret in a Word paragraph, press **LaTeX を貼り付け** | The fraction is inserted at the caret; pasting with Ctrl+V into Notepad again gives `$\frac{a}{b}$` (clipboard unchanged); Ctrl+Z once removes the equation and the undo list shows 「LaTeX → 数式」 | R1, R7, R8 | Manual: installed build, Japanese Office |
| A33 | Copy only an image (e.g. a screenshot with Win+Shift+S), press **LaTeX を貼り付け** | Message 「クリップボードに貼り付けられるテキストがありません。」; document unchanged | R7 | Manual |
| A34 | Insert tab | The LaTeX group shows **LaTeX を貼り付け** (large, paste icon) right after **LaTeX → 数式**, with the screen tip of 3.1 | R1 | Manual |
| A35 | Human's Word, `$y$` on the clipboard: select a word, **New Comment**, leave the input empty, press **LaTeX を貼り付け**; then type `abc` in it and press it again; then post the comment | Each time only the message `コメントの入力中、閲覧モード、または編集の制限で「フォームへの入力」が設定された文書では変換できません。`; after OK the card is still on screen with its input (empty, then `abc`); the main text is unchanged; posting works | R5 | Manual |
| A36 | Human's Word: edit a posted comment with its pen button, press **LaTeX を貼り付け**; then write a reply and press it again | `コメント内では変換できません。` each time; the main text is unchanged | R5 | Manual |
| A37 | `ab |cd` with `Document.Protect(2)` (editing restricted to filling in forms), then a new document with `ab |cd` in Read Mode (`ActiveWindow.View.ReadingLayout = $true`), text `$y$` | Refused: `ConversionUnavailable` (one message); story text unchanged, `OMaths.Count` 0 | R5 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
# Word closed (the scripts start their own hidden Word); one powershell process per script:
powershell -ExecutionPolicy Bypass -File tools/Test-PasteLatex.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-SidesetDialog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-CaretShapeAnchors.ps1 -Configuration Release
```

Also the Debug build check (`-p:Configuration=Debug`, then `tools/Test-DebugLog.ps1 -Configuration Debug`), then
the Release build again. No UI tests (`Category=UI`) are affected. A32–A36 are checked by the human with the
Release build registered (restart Word after the build).

## 9. Open questions

- Q1 (decided 2026-12-18): a caret right before or after an inline equation is accepted; the result joins that
  equation, as a conversion does, and the README says so (3.3). Decided by the human to match the existing command.
- Q2 (decided 2026-12-18): modern comments. Editing a posted comment or writing a reply puts the selection in the
  comments story, refused by `ConversionInComment` (3.2 step 2). A new comment being written leaves the selection in
  the main text, but Word then refuses `TrackRevisions` with error 4605, refused by `ConversionUnavailable` (3.2 step 2;
  issue #3). The paste uses the conversion's messages, which say "変換できません" / "Conversion is not available", as
  it already does for comments (R5).
