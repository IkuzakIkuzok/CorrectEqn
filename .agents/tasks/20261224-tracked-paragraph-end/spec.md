# Inserting at a paragraph's end with Track Changes on leaves no extra deleted mark and works at a note's end (issue #29)

- Status: Approved
- Task ID: 20261224-tracked-paragraph-end
- Branch: agents/tracked-paragraph-end

---

## 1. Objective

With Track Changes on, inserting an inline equation, a reference or a TeX logo at a caret at a paragraph's end has
two faults (issue #29):
- At the end of a paragraph that is not the main text's last (the main text's middle, a header, a text box, a display
  equation's paragraph), the insertion also leaves a deleted paragraph mark in All Markup.
- At the end of a note's text, pasting an inline equation fails with "An unexpected error occurred during
  conversion".

Probes (WORD-BEHAVIOR.md, "Inserting at a paragraph's end with Track Changes on") show the causes:
- `InsertXML` itself records the old mark as deleted there.
- `PrepareReplacement` reads revisions of a collapsed range and fails on them.

Fix both, so that such an insertion records only the insertion, as it does in the middle of a paragraph. Success:
every case in 7. gives exactly the listed revisions and one-step undo.

## 2. Requirements

- R1: An inline insertion at a caret (a collapsed range) at a paragraph's end with Track Changes on records only the
  insertion (and the formatting revisions a reference or a logo already has). The old paragraph mark stays, neither
  deleted nor re-inserted. The text is as today, and one undo removes the insertion.
- R2: At the end of a note's text (a footnote alone, a footnote followed by another, an endnote), with Track Changes
  on, pasting an inline equation succeeds as R1 describes. Other notes are unchanged.
- R3: A paragraph mark already deleted (tracked) before the insertion stays deleted.
- R4: Everything else is unchanged: insertions with Track Changes off, conversions of a selection (their deleted
  source and mark), display insertions, and every other revision.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API changes. Core is unchanged.

### 3.2 Behavioral contract

- `InsertionState.PrepareReplacement` returns at once when the range is collapsed (`range.Start == range.End`): a
  caret has nothing to replace. Its `Range.Revisions` can report a revision next to it, and `TrackedText.FinalPieces`
  of an empty range returns nothing.
- In the shared insertion steps (`InsertionState.InsertPackage`), take these steps around `InsertXML` only when all
  of the following hold:
  - the insertion is inline (`display` false);
  - the range the `InsertionState` was created for was collapsed (its recorded start equals its recorded end). A range
    that `PrepareReplacement` collapsed (a selection whose visible text was all removed) does not qualify, and takes
    today's steps;
  - `Document.TrackRevisions` is true when the insertion starts.

  The steps:
  1. Before `InsertXML`, read the position of the mark that ends the range's paragraph
     (`LastFinalParagraph(range).Range.End - 1`), whether that mark already has a deletion revision, and the story
     length.
  2. After `InsertXML`, if the mark had no deletion, look at the same mark shifted by the story's growth. If it is
     `"\r"` and has a deletion revision whose range is exactly that one character, `Reject()` that revision.
  3. `RemoveExtraParagraphMark` and the note's temporary paragraph then follow as today: they remove the mark that
     `InsertXML` inserted.

  No other revision is rejected. A deletion that covers more than the mark (for example one merged with a user's
  deletion) is left as it is.
- Non-collapsed ranges (conversions, replacements), display insertions and insertions with Track Changes off take
  exactly today's steps.
- Undo: the steps run inside the existing custom record, so one undo still removes the whole insertion.
- Exceptions, null handling, threading: unchanged. A failure is reported and rolled back as today.

### 3.3 Structure

- Add-in only: `CorrectEqn/Conversion/InsertionState.cs` (`PrepareReplacement`, `InsertPackage`, new private
  helpers).
- New Word check `tools/word-checks/Test-TrackedParagraphEnd.ps1`.
- Documentation:
  - `docs/DEVELOPMENT.md`:
    - Add `tools/word-checks/Test-TrackedParagraphEnd.ps1` to the list of Word checks, after
      `Test-PasteAfterMath.ps1`, in the same form.
    - Add a row to the tools table after `Test-PasteAfterMath.ps1`: "| `tools/word-checks/Test-TrackedParagraphEnd.ps1`
      | Checks insertions at a paragraph's end with Track Changes on (see Story conversion checks) |".
  - `docs/WORD-BEHAVIOR.md`: the probe rows are already added (Claude); no change.
  - No user document changes. The guide says that a paste with Track Changes on is recorded as an insertion, which is
    now true at a paragraph's end as well.

## 4. Constraints

- Compatibility: no change to any other path. Field codes, bookmarks, messages and revisions elsewhere are unchanged.
- Dependencies: none added.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files (`ThisAddIn.Designer.*`, `Properties/*`,
  signing settings in `CorrectEqn.csproj`), `docs/WORD-BEHAVIOR.md`, user documents, Core, existing Word checks.
- Conventions: `.editorconfig` and analyzers with `-warnaserror`; code and comments in English; no new add-in file.
- Design rules (docs/DEVELOPMENT.md):
  - Positions and ranges come from the story (`StoryRange`, `Duplicate` + `SetRange`), never document-level ranges.
  - To remove exactly a range, set `Range.Text = ""`, never `Range.Delete` (smart spacing; issue #21).
  - The add-in writes nothing to the document except its listed outputs. It rejects only the deletion that its own
    `InsertXML` has just made, never a revision that existed before.
  - In PowerShell checks, write LaTeX in single-quoted strings (`'\ref{eq:a}'`): the pre-commit hook reads a doubled
    backslash before a word as a UNC path.
  - Never read `WordOpenXML` of a range holding only a space (it ends Word in headers and footnotes).
  - The check never changes Word's view or global settings (`ReadingLayout`, `ShowFieldCodes` and the like). Such
    changes persist into later Word sessions.
  - Tracked files contain no absolute local paths.
- Existing tests whose expectations change: none. Core is not touched (its 4422 tests are unaffected). On the
  prototype (`probes/prototype.diff`, Debug build with test automation, 2026-12-24) these passed:
  - PasteAfterMath 18;
  - PasteLatex 37;
  - StoryConversions 315;
  - PrimeSpacing 16;
  - PageReferences 7;
  - TexLogo 10;
  - EditorReferences 6;
  - TrackedRevisions, 0 failures when run on its own.

  The other checks do not insert at a tracked paragraph's end and must pass unchanged.

## 5. Non-goals

- Conversions of a selection at a paragraph's end, whose deleted mark is merged with the deleted LaTeX (`𝑥¶` inserted,
  `$x$¶` deleted), and display equations pasted into an empty paragraph (an insertion plus a deleted mark, documented
  in "Inserting at a caret"). Both keep today's revisions.
- Any change with Track Changes off.
- The Reading Layout left on by `Test-PasteLatex.ps1` A37 (issue #31).
- Refactoring `InsertionState` beyond the new helpers.

## 6. Implementation freedom

- The names and signatures of the new private helpers, and DebugLog lines.
- The layout of `Test-TrackedParagraphEnd.ps1`: follow `Test-PasteAfterMath.ps1` for setup, snapshots and undo
  checks, and `Test-TexLogo.ps1` for `Test-Letters`.

## 7. Acceptance criteria

The Word cases are a new check, `tools/word-checks/Test-TrackedParagraphEnd.ps1`. It runs in hidden Word through
`tools/harness/ConversionHarness.ps1`, takes `-Configuration` and `-Case`, has one block per case, prints FAIL lines,
counts the failures on its last line and exits with code 1 on failure.

Each case starts as follows:
- Track Changes is off during setup and on before the paste.
- The case's setup is that of the named probe in `probes/`.
- Equations in the setup are converted by the add-in (`Invoke-Conversion`) while tracking is off.
- Cases with a reference start with a first paragraph `\begin{equation}x\label{eq:a}\end{equation}`, converted.

Terms used in the table:
- **Paste**: `Invoke-Paste` at the collapsed range at the named place.
- **⟨y⟩**: the equation `𝑦`, two UTF-16 characters (U+1D466).
- **Revisions exactly**: the story's revisions, by type and text, are exactly those listed. 1 is an insertion, 2 a
  deletion, 3 a formatting revision.
- **Undo check**: take snapshot S0 before the paste and S1 right after it. A snapshot holds the story text, the
  `OMaths.Count`, the paragraph count, the fields with code and result, the revisions with type and text, and
  `TrackRevisions`. Then `Selection.TypeText('Z')`: `Z` is right after the inserted result and outside math. One
  `Undo` gives exactly S1; a second `Undo` gives exactly S0.
- **Saved**: save as .docx to a folder under `GetTempPath()`, passing `[string]` and 16. Close, reopen, and check that
  the story text, `OMaths.Count` and revisions are as S1.

The expected values come from the prototype `probes/prototype.diff`:
`result-convert-end-proto.txt`, `result-notes-proto.txt`, `result-paste-full.txt`, `result-edge-proto.txt` and
`result-save-proto.txt`, all 2026-12-24. The prototype applied the mark step to any range that was collapsed after
`PrepareReplacement`, with or without tracking. 3.2 narrows it to ranges collapsed from the start with Track Changes
on, so the excluded cases take today's steps. T1–T11 are inline insertions at a range collapsed from the
start with tracking on, so the step applies as in the prototype. T12 converts a selection (not collapsed), and T13
inserts a display equation; both take today's path in the prototype and in 3.2 alike. The expected values are
therefore unaffected. Main at 0e483b0 gives the extra deletion `¶` in T1–T6 and the error in T7–T9
(`result-convert-end-main.txt`, `result-notes-main.txt`, `result-paste-extra.txt` of task
20261224-insert-after-math).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| T1 | Main text `anchor`, `see `, `next` (`paragraph-end.ps1`, main-middle); paste `$y$` at the end of `see ` | Result true; no message; story text `anchor¶see ⟨y⟩¶next¶`; 3 paragraphs; revisions exactly an insertion `⟨y⟩`; undo check; saved | R1 | Automated (Word) |
| T2 | Primary header `see ` (`paragraph-end.ps1`, header); paste `$y$` at its end | Header text `see ⟨y⟩¶`; 1 paragraph; revisions exactly an insertion `⟨y⟩`; undo check; saved | R1 | Automated (Word) |
| T3 | Text box `see ` (`paragraph-end.ps1`, textbox); paste `$y$` at its end | Text `see ⟨y⟩¶`; 1 paragraph; revisions exactly an insertion `⟨y⟩`; undo check | R1 | Automated (Word) |
| T4 | Text box `see $x$`, `$x$` converted (`paste-after-math.ps1`, textbox/parend); paste `\ref{eq:a}` at the equation's end | Text `see 𝑥1¶`; the field outside math; revisions exactly an insertion `1` and a type 3 on `1`; undo check | R1 | Automated (Word) |
| T5 | Primary header `see $x$`, converted (`paste-after-math.ps1`, header/parend); paste `\LaTeX` at the equation's end | Text `see 𝑥LATEX¶`; letters as `Test-TexLogo.ps1`'s `$latex`; revisions exactly an insertion `LATEX` and type 3 on `L`, `A`, `T`, `E`; undo check | R1 | Automated (Word) |
| T6 | Main text `\[x\]` converted, followed by the empty paragraph conversion adds (`paste-after-math.ps1`, main/display); paste `\eqref{eq:a}` at the equation's end | The paragraph reads `𝑥(1)`; the paragraph count unchanged (4); revisions exactly an insertion `(1)` and a type 3 on `1`; undo check | R1 | Automated (Word) |
| T7 | A footnote `see ` alone (`notes.ps1`, footnote-only); paste `$y$` at the end of its text | Result true; no message; note text `see ⟨y⟩`; one note, 1 paragraph; revisions exactly an insertion `⟨y⟩`; undo check; saved | R2 | Automated (Word) |
| T8 | A footnote `see ` followed by a footnote `later` (`notes.ps1`, footnote-of-two); paste `$y$` at the end of the first | First note `see ⟨y⟩`, revisions exactly an insertion `⟨y⟩`; second note `later` with no revision; undo check | R2 | Automated (Word) |
| T9 | An endnote `see ` (`notes.ps1`, endnote); paste `$y$` at its end | Note text `see ⟨y⟩`; revisions exactly an insertion `⟨y⟩`; undo check | R2 | Automated (Word) |
| T10 | A footnote `see $x$`, converted (`paste-after-math.ps1`, footnote/parend); paste `\TeX` at the equation's end | Note text `see 𝑥TEX`; letters as `$tex`; revisions exactly an insertion `TEX` and type 3 on `T`, `E`; undo check | R2 | Automated (Word) |
| T11 | Main text: the converted `eq:a` paragraph, `see `, `next`; with Track Changes on, the mark after `see ` set to `""` (a tracked deletion) before the paste (`edge.ps1`, main-deleted-mark); paste `$y$` at the end of `see ` | Revisions exactly a deletion `¶` (the user's) and an insertion `⟨y⟩`; undo check | R3 | Automated (Word) |
| T12 | Primary header `see $x$` (`paragraph-end.ps1`, convert-inline / header); select `$x$` and convert it with Track Changes on | Revisions exactly an insertion `𝑥¶` and a deletion `$x$¶` (today's result) | R4 | Automated (Word) |
| T13 | Main text `anchor`, an empty paragraph, `next` (`paragraph-end.ps1`, paste-display-empty / main-middle); paste `\[y\]` into the empty paragraph | Revisions exactly an insertion `⟨y⟩¶` and a deletion `¶` (today's result) | R4 | Automated (Word) |
| T14 | Every existing check in `tools/word-checks/` | Passes unchanged | R4 | Automated (Word) |
| M1 | See below | | R1 | Manual |

M1 (manual, the installed Release build of this branch, Word visible).

Start: close Word. Open Notepad, type `$y$`, press Ctrl+A and Ctrl+C, and close Notepad without saving. Open Word,
create a blank document, and check that Track Changes is off (校閲タブの **変更履歴の記録** is not highlighted).

Steps:
1. In the document, type `see`, press Enter, and type `next`.
2. On the Review tab (校閲タブ), turn **変更履歴の記録** on, set the display to **すべての変更履歴/コメント**, and open
   **[変更履歴] ウィンドウ**. The pane lists no change.
3. Click right after `see` on the first line, then press End.
4. Press **LaTeX → LaTeX を貼り付け** on the Insert tab (挿入タブ).

Expected:
- The first line reads `see𝑦`, and the second line still reads `next`.
- The 変更履歴 pane lists exactly one change, an insertion (挿入). There is no deletion (削除).
- Press Ctrl+Z once in the document: the first line reads `see`, and the pane lists no change.

Close the document without saving.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Word checks are run by Claude with Word closed:
1. Build with `-p:EnableTestAutomation=true` and run `Test-TestAutomation.ps1 -Expect Present`.
2. Run the new `Test-TrackedParagraphEnd.ps1` and every existing check in `tools/word-checks/`, one at a time, each
   after the previous Word has ended. Run TrackedRevisions before PasteLatex: PasteLatex A37 leaves Reading Layout on
   for later Word sessions (issue #31). After PasteLatex, turn it off again, and check that a reopened document
   is not in Reading Layout.
3. Do a normal Release build and run `-Expect Absent`.

## 9. Open questions

- (none)
