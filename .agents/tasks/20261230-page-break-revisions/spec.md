# Refuse to work on a document whose main text has a page break that ends its paragraph (issue #80)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261230-page-break-revisions
- Branch: agents/page-break-revisions

---

## 1. Objective

When plain text with a form feed (U+000C) followed by a line break is pasted into Word, Word ends a paragraph at the
page break, with no paragraph mark. In that state every `Revisions` read hangs Word, which then has to be ended, and
unsaved work is lost (issue #80). Word's own Accept All hangs too. The add-in reads revisions in every conversion, Paste
LaTeX, the editor's insertion and a label rename, so on main each of them hangs Word. Opening the LaTeX editor reads
them too, after its target check (`LatexEditorCommand.ReadConditions` → `ConversionTarget.CoversWholeParagraphs` →
`TrackedText.FinalParagraphs`, whose `OmittedMark` reads `Revisions` through `FinalPieces`); the probe on main
called only the target check (C4), so that hang is known from the code, not probed.

Probes in Word 16.0.20729: `probes/page-break.ps1` (Word only, P1–P78) and `probes/commands.ps1` (the add-in's
commands: C1–C7 on main at d408a18, C1–C19 on the prototype `probes/prototype.diff.txt`; paragraph counts over
structures X1–X46, field codes F1–F6); `docs/WORD-BEHAVIOR.md`,
"A page break that ends its paragraph".

Success means: these commands look for the state before their first `Revisions` read, refuse with a message that tells
the user to save, close and reopen the document (which repairs it), and change nothing; documents without the state
work as today.

Earlier specs list this as not handled (Later notes go there once this task is verified, CLAUDE.md §8):

- `20261230-display-spaces`, 3.2 (the paragraph on manual page breaks): "A document whose text was set with U+000C
  before a later paragraph mark (`Content.Text`) makes Word end a paragraph at the page break, and any `Revisions`
  read in it then hangs Word, on main too (`docs/WORD-BEHAVIOR.md`); that is not handled here."
- `20261230-display-spaces`, 5. Non-goals: "A document whose paragraph ends in a page break typed into `Content.Text`
  hangs Word on any `Revisions` read (3.2); not handled."
- `20261230-field-code-selection`, 5. Non-goals: "Issue #80 and the content-control issues (#65–#68)." (only the
  issue #80 part is resolved here).

## 2. Requirements

- R1: Converting (a selection or at the caret, in any story), Paste LaTeX, opening the LaTeX editor, inserting from
  the editor and renaming a label each refuse with the message of 3.2 when the main text story has an unstable page
  break (3.2), before any `Revisions` read or Find. The refusal changes nothing: text, equations, bookmarks and the
  selection stay as they are. The refusals that 3.2 places before the check keep their own messages: in
  `CheckSelectionStory`, a selection in a comment and a `TrackRevisions` read that Word refuses (error 4605: Read
  Mode, form filling, a comment being written); in `RenameLabel`, its checks up to and including Track Changes on
  (a rename to the label the row already has still returns null before any check and changes nothing).
- R2: After the document is saved, closed and reopened, the same command works (Word repairs the paragraph on
  opening).
- R3: A document whose main text has no unstable page break works as today: page breaks inserted with Ctrl+Enter
  (`InsertBreak(7)`), a page break inside a paragraph that ends with a paragraph mark (as read from a .docx), and
  section breaks (next page, continuous, also inside a paragraph) are not refused.
- R4: The check never changes the document, the selection or a Word setting, and stays fast: for a main text without
  U+000C it reads the story's text once; otherwise it looks at every U+000C that `MoveUntil` reaches in the story
  (3.2: not those in a hidden field code), each with a `MoveUntil`, a character read and a paragraph `Expand`, and a
  section `Expand` only for a break that ends its paragraph. It never skips a break on a count or an index (3.2).
- R5: The user guide (`docs/USAGE.md`, `docs/USAGE.ja.md`) describes the refusal under "Limitations" / 「制限事項」.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None public. Internal:

```csharp
// CorrectEqn/Conversion/ConversionTarget.cs
// True when the main text story has a page break that ends its paragraph and is not the end of a section.
internal static bool HasUnstablePageBreak(Word.Document document);

// CorrectEqn/UI/UiStrings.cs (abstract, with an English and a Japanese override)
internal abstract string UnstablePageBreak { get; }
```

### 3.2 Behavioral contract

**Unstable page break.** A U+000C character at position `p` of the main text story whose paragraph ends right after
it and whose section does not end there: `Range(p, p + 1)` after `Expand(wdParagraph)` has `End == p + 1`, and a new
`Range(p, p + 1)` after `Expand(wdSection)` has `End != p + 1`. A section break also ends its paragraph with U+000C but
ends its section, so it is not one. `Expand` gives the same ends as `Paragraphs[1]` and `Sections[1]` in a quarter of
the time (X30).

**`HasUnstablePageBreak(document)`**, in this order:

1. `story = document.StoryRanges[Word.WdStoryType.wdMainTextStory]`; on this range object set
   `TextRetrievalMode.IncludeHiddenText = true` and `TextRetrievalMode.IncludeFieldCodes = false`; `text = story.Text`
   (null read as empty).
2. If `text` has no U+000C: return false.
3. Otherwise walk the story from its start: a collapsed range at `story.Start`; `MoveUntil("\f")` on it; the
   position reached is `p`. When `p >= story.End`, or the character at `p` (`Range(p, p + 1).Text`) is not U+000C (no
   further break), return false. When the break at `p` is unstable (definition above), return true. Otherwise collapse
   the walker at `p + 1` and repeat this step. (`MoveUntil` from a position holding U+000C stays there, so breaks in a
   row are each reached; without a further U+000C it does not move: G1, G2.)

It reads only: no `Revisions`, no Find, no `WordOpenXML`, no setting outside the story range object of step 1. Every
read it makes was made in the state by the prototype without hanging (C1–C6, C12, C13, C15, C17, C18; X32–X40, each
read a step of its own); `docs/WORD-BEHAVIOR.md`, "Reads that do not hang", lists them.

**Why every break is looked at.** A count or an index cannot rule a break out:

- The paragraph count of the main text (paragraph marks of `text` plus `Sections.Count - 1`) is one more for each
  break in the state, but an IF field whose code holds a paragraph mark makes it one less, and numbered display
  equations and content controls move it too, so the state can leave it equal (X11, X14, X15, X18, X26, C17).
- An index in `text` is not a position: end-of-cell marks are two characters for one position and hidden field codes
  are positions without characters, and the two can make the text exactly as long as the story with the indexes
  still shifted (X28, C18).
- A U+000C that `text` does not show (in a hidden field code) cannot cause the state: written there with a paragraph
  mark in one call, it ends no paragraph and `Revisions` reads normally; `MoveUntil` skips it too (F1–F6, C19). Step 2
  may therefore stop on `text` alone.

**Where it runs.**

- `ConversionTarget.CheckSelectionStory(range, out tracking)`: right after `TryReadTrackRevisions` succeeds and before
  `TrimEndOfCellMark` and `TrimSectionBreak`: when `HasUnstablePageBreak(range.Document)` is true, write the debug log
  line `Refused: a page break that ends its paragraph` and return `UiStrings.Current.UnstablePageBreak`. This covers the
  conversion (`TryResolveConversionTarget`), Paste LaTeX and the editor's insertion (`CheckPasteTarget`,
  `CheckInsertionTarget`), and opening the editor (`CheckEditorTarget`), which all call it first. The comment and Read
  Mode checks before it stay first. The story of the selection does not matter: the main text is checked for a
  selection in a footnote too (a footnote range's `Revisions` hangs as well, P74).
- `EquationLabelView.RenameLabel`: right after the `document.TrackRevisions` check (`RenameWhileTracking`) and before
  `FindRenameTargets`: when `ConversionTarget.HasUnstablePageBreak(document)` is true, return
  `strings.UnstablePageBreak`. The labels window shows it as it shows the other rename refusals.
- Nothing else changes: `AddLabel` (bookmarks only; it added a label in the state without hanging, G5), the labels window's opening (`ReadRows`), the macro command and
  the help do not read revisions and are not changed.

**Message** (`UnstablePageBreak`), shown as the other refusals of each command: for the conversion, Paste LaTeX and
the editor through `Messages.ShowError` (prefixed `CorrectEqn: ` in the recorded messages); for a rename by the rename
dialog's message box, as `RenameLabel`'s other refusals:

- English: `This document has a page break that can make Word stop responding. Save the document, close it and open it again, then try again.`
- Japanese: `この文書には、Word が応答しなくなることのある改ページがあります。文書を保存して閉じ、開き直してから、もう一度実行してください。`

**A page break left by Find and Replace.** Replacing a character before a paragraph mark with `^m` gives the same
paragraph shape and XML without the hang (P7, P29, P32); it cannot be told apart and is refused too (C9). Saving,
closing and reopening repairs it as well (P53). The same holds for `x` U+000C U+000D inserted in one call inside a
hidden paragraph (K2): refused, though it does not hang.

- Exceptions: none new. `HasUnstablePageBreak` lets a COMException propagate like the reads around it.
- Null / empty: an empty main text gives false.
- Thread safety, ownership, async: Word's thread, as the callers.

### 3.3 Structure

- `CorrectEqn/Conversion/ConversionTarget.cs`: `HasUnstablePageBreak`, and its call in `CheckSelectionStory`.
- `CorrectEqn/Numbering/EquationLabelView.cs`: the call in `RenameLabel`.
- `CorrectEqn/UI/UiStrings.cs`: `UnstablePageBreak` with both texts of 3.2, next to `ConversionUnavailable`.
- New check `tools/word-checks/Test-PageBreakParagraph.ps1`, built like `tools/word-checks/Test-FieldCodeSelection.ps1`
  (the same `param` block, `ConversionHarness.ps1`, one new document per case, `FAIL:` lines, the summary line
  `== N cases, M failed`, exit code 1 on a failure, `UiStrings.UseForTests($false)`, reflection on the add-in assembly
  for `CheckEditorTarget`, `InsertFromEditor`, `EditorConditions`, `EquationLabelView.ReadRows` and `RenameLabel`,
  and for `ConversionTarget.HasUnstablePageBreak` in H15 and H16).
  Synopsis: `Checks that a page break ending its paragraph in the main text is refused before Word hangs, in hidden Word (H1-H21).`
  It runs every case in one harness Word, closing each case's documents (without saving) before the next: the
  probe ran C1–C10 and C12–C19 so in one Word with the same results as one Word each (O1).
  It holds the automated cases of section 7 (H1–H21) and never reads `Revisions` or runs a Find on a document in the state itself.
- `docs/DEVELOPMENT.md`:
  - "Story conversion checks": after the line of `Test-FieldCodeSelection.ps1`, add
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 600 tools/word-checks/Test-PageBreakParagraph.ps1 -Configuration Release`
    (a regression hangs Word; the timeout ends the check).
  - The file table: after the row of `Test-FieldCodeSelection.ps1`, add
    ``| `tools/word-checks/Test-PageBreakParagraph.ps1` | Checks that a page break ending its paragraph is refused before Word hangs (see Story conversion checks) |``.
- `docs/USAGE.md`, "Limitations": a new bullet after "Selections with non-text content" and its continuation lines,
  right before "Whole-document conversion":
  `- **A page break that ends its paragraph**: plain text with a page break (form feed) followed by a line break, pasted into the document, can leave a paragraph that ends at the page break. Word stops responding when it reads tracked changes in such a document, so CorrectEqn refuses to convert, paste, open the LaTeX editor, insert from it or rename labels in it. Save the document, close it and open it again: Word repairs the paragraph when it opens the document.`
- `docs/USAGE.ja.md`, 「制限事項」: the same place (after 「文字以外を含む選択」 and its continuation lines, right
  before 「文書全体の一括変換」):
  `- **段落の終わりになった改ページ**: 改ページ（フォーム フィード）と改行を含むプレーン テキストを貼り付けると、改ページで終わる段落ができることがあります。このような文書では Word が変更履歴を読み取るときに応答しなくなるため、CorrectEqn は変換、貼り付け、LaTeX エディタを開くこと、エディタからの挿入、ラベルの名前の変更を行いません。文書を保存して閉じ、開き直してください。Word は文書を開くときに段落を直します。`

## 4. Constraints

- **Compatibility:** no public API or setting change; one new message.
- **Dependencies:** none added.
- **Do not modify:** Core (`CorrectEqn.Core`, its tests); add-in files other than the three of 3.3, and in them
  anything but what 3.3 names; existing checks, the harness and their helpers (`tools/`), apart from the new file;
  in `docs/DEVELOPMENT.md` anything but the two lines of 3.3; in `docs/USAGE*.md` anything but the bullet of 3.3;
  the probes and results under `.agents/tasks/`, `docs/WORD-BEHAVIOR.md` and past specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep it ASCII; write U+000C as
  `[char]12`. Pass a negative number to a PowerShell function in parentheses.
- **Word settings:** the check sets no Word setting. The cases that save a file (H11, H13, H16) save it under `$env:TEMP`
  with `SaveAs2(path, 16)` and delete it in `finally`; they open it with `AddToRecentFiles` false. (In an early probe run whose output
  was not kept, `SaveAs2` with more arguments hung Word.)
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." The check is Word handling in the
    add-in.
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
    or the first story of that type." The check deliberately reads the main text story whatever the selection's story
    is (the hang is caused by the main text, P74). It is a deliberate exception to "never from document-level ranges":
    its walker and the ranges at `p` are made with `document.Range(...)`, as probed in the state (C1–C19); the main
    text story is the document range, so these positions are its own. None of them is used for the conversion.
  - "Code and comments are in English. User-facing strings live in the add-in's string table, in Japanese and English,
    not in Core." The new message is `UiStrings.UnstablePageBreak` (3.1).
- **Diagnostic log** (from DEVELOPMENT.md, "Diagnostic log"): "Release builds never log. After changing logging calls,
  check both builds" (`tools/checks/Test-DebugLog.ps1`; 3.2 adds a `DebugLog.Write` call in `CheckSelectionStory`,
  and 8. Validation runs both).
- **Existing tests whose expectations change:** none. Every Word check of DEVELOPMENT.md "Story conversion checks",
  `Test-EditorTextBox.ps1` and `Test-TestAutomation.ps1 -Expect Present` ran on a test automation build of the
  prototype (`probes/suite-prototype.log`, Word 16.0.20729): all passed. That build had an earlier wording of
  `UnstablePageBreak`, which no existing check reads, and an earlier `HasUnstablePageBreak` that skipped the walk when
  the paragraph counts matched and read `Paragraphs[1]` and `Sections[1]`. Both return false for every document
  without the state (`result-counts-5.txt`, X1–X22 alone), and no existing check makes the state (it would hang Word
  on main), so their results do not depend on the difference; the Validation reruns them on the implementation. `Test-EditorWindow.ps1`,
  `Test-ConversionHarness.ps1` and `Test-MessageRecorder.ps1` are not in that log; none of them calls the changed code
  in Word. Core is not changed.

## 5. Non-goals

- Repairing the paragraph for the user (the add-in does not change a document it refuses).
- Telling the Find and Replace state (P7) apart from the hanging one.
- Checking stories other than the main text: the hanging text in a text box, the primary header, a footnote, an
  endnote or a comment gives the same paragraph shape there, but no `Revisions` read hangs (P47, P48, S1–S12).
- Guarding Word's own commands (Accept All) or other add-ins.
- Commands that do not read revisions (`AddLabel`, the labels window's opening, macros, help, updates).
- Refusing before the rename dialog opens: the labels window's pre-check (`IsTracking`) stays as it is; the check
  runs only in `RenameLabel`.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Private helpers of `HasUnstablePageBreak` and their names; a short comment that names issue #80 and the Word
  behaviour.
- Helper functions inside the new check script, and their names.

## 7. Acceptance criteria

Expected values come from `probes/result-commands-prototype-final.txt` (the prototype as specified here; C-numbers),
`probes/result-more.txt` and `probes/result-hidden-stories.txt` (the same build; G-, K- and S-numbers, O1) and
`probes/result-commands-main.txt` (main), and from the Word-only probes (P-numbers, `probes/result-*.txt`). All
automated cases run in hidden Word through the harness (`Invoke-Conversion`, `Invoke-Paste`) or by reflection on the
add-in assembly, as 3.3 says.

Words used below:

- "Convert": `Invoke-Conversion` of the harness on `Selection.Range` (the selection or caret the case sets).
- "Paste LaTeX of `t`": `Invoke-Paste` of the harness on `Selection.Range` with the text `t`; "paste result" is
  `$script:HarnessPasteResult`.
- "`InsertBreak(n)` at `q`": `Range(q, q).Select()`, then `Selection.InsertBreak(n)` (as the probes did).
- "The hanging document": a new document; `Content.Text` set to `a` U+000D `x` U+000C U+000D followed by the text the
  case gives (for example `see $y$ here`). Assert in setup that `Paragraphs.Count` is 4 and that
  `Paragraphs(2).Range` is 2–4 (Word ended the paragraph at the page break), so that a change in Word fails the setup.
- "The message": exactly `CorrectEqn: This document has a page break that can make Word stop responding. Save the document, close it and open it again, then try again.`
- "Refused": the command's messages are exactly the message; `Content.Text` equals its value before the command;
  `OMaths.Count` is 0; the selection is unchanged.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| H1 | The hanging document with `see $y$ here`; `$y$` selected (paragraph 4, its start + 4 to + 7); convert | Refused (C1; main hangs) | R1 | Automated (Word) |
| H2 | The hanging document with `see $y$ here`; the caret inside `$y$` (start + 5); convert | Refused (C2; main hangs) | R1 | Automated (Word) |
| H3 | The hanging document with `see`; the caret at the end of the last paragraph; Paste LaTeX of `$z$` | Paste result false; refused (C3; main hangs) | R1 | Automated (Word) |
| H4 | The hanging document with `see`; the caret at the end; `CheckEditorTarget(Selection.Range.Duplicate, out equation)` | Returns the message without `CorrectEqn: `; no message shown; `equation` null (C4) | R1 | Automated (Word) |
| H5 | The setup and the `CheckEditorTarget` call of H4, in the same document; then `InsertFromEditor(Word, '$z$', false, EditorConditions(false, LatexMacros.Empty))` | Result false; refused (C4; main hangs) | R1 | Automated (Word) |
| H6 | A new document `see`; a footnote at 1 with text `n $y$`; then `InsertBefore` at 0 of `a` U+000D `x` U+000C U+000D; the footnote's `$y$` selected (footnote range start + 2 to + 5); convert | Refused; the footnote text stays `n $y$` (C5; main hangs) | R1 | Automated (Word) |
| H7 | A new document `see` U+000D; the caret in the empty last paragraph; Paste LaTeX of `\begin{equation}x\label{a}\end{equation}` (one numbered equation, bookmark `CEq_a`); then `InsertBefore` at 0 of `a` U+000D `x` U+000C U+000D; the equation selected; `ReadRows(Selection.Range)`, then `RenameLabel(Word, row, 'b')` | One row, label `a`; returns the message without `CorrectEqn: `; the bookmarks are exactly `CEq_a` (C6; main hangs) | R1 | Automated (Word) |
| H8 | A new document; `Content.Text` `a` U+000D `x` U+000D U+000C U+000D `see $y$ here` (a break right after a paragraph mark: five paragraphs, the third 4–5 being U+000C alone; assert); `$y$` selected; convert | Refused (C12) | R1 | Automated (Word) |
| H9 | A new document; `Content.Text` `a` U+000D `x` U+000C `y` U+000D `see $y$ here` (four paragraphs, the second 2–4; assert); `$y$` of the last paragraph selected; convert | Refused (C13) | R1 | Automated (Word) |
| H10 | A new document; `Content.Text` `a` U+000D `xq` U+000D `see $y$ here`; Find and Replace All of `q` with `^m` (the P7 state: four paragraphs, the second 2–4; assert); `$y$` selected; convert | Refused (C9) | 3.2 | Automated (Word) |
| H11 | The hanging document with `see $y$ here`, saved with `SaveAs2` to a .docx under `$env:TEMP`; `$y$` selected; convert (refused, as H1); `Save`, `Close`, `Documents.Open` of the file; `$y$` of the last paragraph selected; convert | After reopening: `Paragraphs.Count` 3, `Paragraphs(2).Range.Text` `x` U+000C U+000D; the conversion shows no message; one equation, type 1 (inline); `Revisions.Count` 0 (C7) | R2 | Automated (Word) |
| H12 | A new document; `Content.Text` `a` U+000D `x` U+000D `y` U+000D `see $y$ here`; `InsertBreak(7)` at 3; `InsertBreak(2)` at the end of the paragraph before the last (`Paragraphs(Count - 1).Range.End - 1`, read after the first break); `$y$` selected; convert | No message; one equation, type 1 (C8) | R3 | Automated (Word) |
| H13 | A new document; `Content.Text` `a` U+000D `x` U+000C `q` U+000D `see $y$ here`, saved to a .docx under `$env:TEMP`, closed and reopened (paragraph 2 is `x` U+000C `q` U+000D; assert); `$y$` selected; convert | No message; one equation, type 1 (C10) | R3 | Automated (Word) |
| H14 | A new document; `Content.Text` `a` U+000D `xy` U+000D `see $y$ here`; `InsertBreak(3)` (continuous section break) at 3; `$y$` selected; convert | No message; one equation, type 1; two sections (C14) | R3 | Automated (Word) |
| H15 | A new document; `Content.Text` `see  here` U+000D `hid den` U+000D `foot` U+000D `cell` U+000D `see $y$ here`; a `PAGE` field added at 4 (`Fields.Add(Range(4, 4), 33)`, codes hidden); the space of `hid den` hidden; a footnote at the end of paragraph 3 (before its paragraph mark); paragraph 4 made a 1-by-2 table; then `InsertBefore` of `x` U+000C U+000D at the start of the last paragraph (assert: the main story is 0–69 and its `Text`, with hidden text and without field codes, is shorter; nine paragraphs, the one two before the last (`Paragraphs(Count - 2)`, followed by an empty paragraph) is `x` U+000C, 53–55); `$y$` selected; convert | `HasUnstablePageBreak` true (it found the break through `MoveUntil`); refused (C15) | R1 | Automated (Word) |
| H16 | A new document; `Content.Text` `see  here` U+000D `hid den` U+000D `x` U+000C `q` U+000D `see $y$ here`, saved to a .docx under `$env:TEMP`, closed and reopened; a `PAGE` field added at 4; the space of `hid den` hidden; `$y$` selected; convert | `HasUnstablePageBreak` false; no message; one equation, type 1 (C16) | R3 | Automated (Word) |
| H17 | A new document; `Content.Text` `start` U+000D `middle` U+000D `see $y$ end`; `Fields.Add(Range(p, p), -1, 'IF 1 = 1 "yes` U+000D `yes" "no"', false)` at the start `p` of paragraph 2; then `InsertBefore` at 0 of `a` U+000D `x` U+000C U+000D (assert: `Paragraphs(2).Range` is 2–4; `Paragraphs.Count` 6 equals the U+000D count of the main story's `Text`, hidden text included and field codes not, plus `Sections.Count - 1`); `$y$` selected; convert | Refused (C17) | R1 | Automated (Word) |
| H18 | A new document; `Content.Text` `t` U+000D `mid` U+000D `tail here`; paragraph 1 made a 1-by-24 table; a `PAGE` field added at the start of the last paragraph + 4; ` $y$` inserted before the last paragraph mark; then `InsertBefore` of `x` U+000C U+000D at the start of the last paragraph (assert: the main story's `Text`, hidden text included and field codes not, is as long as the story, and the character at the story's start plus the index of U+000C in that text is not U+000C); `$y$` selected (the three characters before the last paragraph mark); convert | Refused (C18) | R1 | Automated (Word) |
| H19 | A new document; `Content.Text` `start` U+000D `middle` U+000D `see $y$ end`; `Fields.Add(Range(p, p), -1, 'IF 1 = 2 "yes" "no" x` U+000C U+000D `', false)` at the start `p` of paragraph 2 (assert: the field code holds U+000C; `Paragraphs.Count` 3; the main story's `Text` without field codes has no U+000C); `$y$` selected; convert | No message; one equation, type 1 (C19) | R3 | Automated (Word) |
| H20 | A new document; `Content.Text` `a` U+000D `x` U+000C U+000C U+000D `see $y$ here` (two breaks in a row: the second, 4–5, a paragraph of its own; assert); `$y$` selected; convert | Refused (G1) | R1 | Automated (Word) |
| H21 | The hanging document with `see $y$ here`; `Range(2, 5).Font.Hidden` set true (paragraph 2 and the empty paragraph after it hidden; assert `Paragraphs(2).Range` is still 2–4); `$y$` selected; convert | Refused (K1) | R1 | Automated (Word) |
| V1 | Review: `HasUnstablePageBreak` after the change | It follows the steps of 3.2 in that order; it sets nothing but the two `TextRetrievalMode` properties of the story range object of step 1, selects nothing, and reads no `Revisions`, no Find and no `WordOpenXML`; M2 (section 8) passes | R4 | Review (Claude) |
| V2 | Review: `docs/USAGE.md`, `docs/USAGE.ja.md` and `docs/DEVELOPMENT.md` after the change | Each holds the text of 3.3 character for character, at the place 3.3 names, and nothing else changed in them | R5, 3.3 | Review (Claude) |
| V3 | Review: `CheckSelectionStory` and `RenameLabel` after the change | Each calls `HasUnstablePageBreak` exactly where 3.2 places it: in `CheckSelectionStory` after the comment check and `TryReadTrackRevisions` and before `TrimEndOfCellMark`, with the debug log line of 3.2; in `RenameLabel` after the `TrackRevisions` check and before `FindRenameTargets`; nothing else in either method changed (the order of the refusals in R1) | R1 | Review (Claude) |

The fast path (R4) is checked by M2 (section 8, through V1); a document without U+000C is covered by every existing
check, which must pass unchanged.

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
# every command of DEVELOPMENT.md "Story conversion checks" (Test-PageBreakParagraph.ps1 included)
# M1: powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 2400 .agents/tasks/20261230-page-break-revisions/probes/commands.ps1 -Bin CorrectEqn/bin/Release -Case C1,C2,C3,C4,C5,C6,C7,C8,C9,C10,C11,C12,C13,C14,C15,C16,C17,C18,C19
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1`, the Word checks and M1,
  Claude asks the human for a standing task: do not type and do not start Word until Claude reports the end.
- M1 (Claude, hidden Word): only the C cases: the prototype's file holds C1–C19 alone (the X and F cases have result
  files of their own), and the X cases call `HasUnstablePageBreakByIndex` of an earlier prototype, which neither
  `probes/prototype.diff.txt` nor the implementation has.
  The probe's output equals the prototype's (`probes/result-commands-prototype-final.txt`)
  apart from the times (the `(N ms)` values, and the `in N ms` values of C11's lines); C11's `in N ms` times stay
  within twice the prototype's.
- M2 is C11 of M1: `HasUnstablePageBreak` on 1000 and 10000 paragraphs, with and without page breaks.
- The Debug build registers the Debug add-in (DEVELOPMENT.md, "Diagnostic log"); the test automation build after it
  registers Release again before the Word checks.
- The last two commands restore the normal add-in build.

## 9. Open questions

- None.
