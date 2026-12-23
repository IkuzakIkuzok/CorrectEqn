# A reference or a TeX logo inserted right after an inline equation stays outside it (issue #27)

- Status: Approved
- Task ID: 20261224-insert-after-math
- Branch: agents/insert-after-math

---

## 1. Objective

Pasting `\ref{L}`, `\eqref{L}`, `\pageref{L}`, `\TeX` or `\LaTeX` (or inserting it from the editor) at a caret right
after an inline equation puts the field or the letters inside the equation's math zone (issue #27). This is the
caret Word leaves after a conversion, so the common flow "convert `$x$`, then paste `\eqref{…}`" fails. Word writes
text at that caret into the zone however it is written, except through `InsertXML` (WORD-BEHAVIOR.md, "Text right
after an inline equation"). There, write the text through `InsertXML`, as the add-in already inserts inline
equations. Success: every case in 7. gives the result outside math, right after the equation, with every
surrounding character kept.

## 2. Requirements

- R1: A reference or a logo inserted at a collapsed range at the end of an equation (`OMath.Range.End`) stands
  outside any math zone, right after the equation. The text before and after it is unchanged, spaces included. The
  equation keeps its range and content. Typing after the result goes after it, outside math. One undo removes the
  insertion. The result survives save and reopen.
- R2: This holds in every story where pasting is allowed today, with Track Changes off and on. With tracking, the
  revisions are those of the same insertion at the equation's start. Excluded: the two pre-existing effects listed in
  3.2 (with Track Changes on, the extra deleted mark at the end of a paragraph that is not the main text's last, and
  the failure at the end of a footnote's text). They are not required here and are not tested by 7.
- R3: Every other insertion is unchanged: at the equation's start, anywhere else at a caret, over a selection
  (converting or replacing), and the editor's replacement of an equation (issue #26).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API changes. Core is unchanged.

### 3.2 Behavioral contract

- "After an equation": the range is collapsed (`range.Start == range.End`) and one of `range.OMaths` has
  `Range.End == range.Start`. A collapsed range at an equation's start also reports the equation in `Range.OMaths`;
  it is not "after", and keeps today's path.
- `InsertionState.InsertReference` and `InsertLogo` decide "after an equation" **before**
  `UndoRecord.StartCustomRecord`. When it holds, they also read `range.Paragraphs[1].Range.WordOpenXML` there:
  reading it inside the record splits the add-in's undo step (WORD-BEHAVIOR.md).
- Inside the record, where today `range.Text = text` writes the placeholder (`X` or `(X)`) or the logo's letters, an
  "after an equation" insertion instead does the following:
  - It inserts a paragraph holding one run with that text and no run properties, `<w:r><w:t
    xml:space="preserve">text</w:t></w:r>`. The package comes from `FlatOpcPackage.Create(paragraph, xml)` with the
    XML read before the record.
  - The insertion goes through the steps `InsertionState.Insert` takes for an inline equation (not display, not
    split): the temporary paragraph at a note's end, `InsertXML`, `RemoveExtraParagraphMark` with `Text = ""` (never
    `Range.Delete`), and removal of the temporary paragraph.
  - `Insert` and the new path share those steps through one private method. The equation insertion's behaviour does
    not change.
  - The text then occupies `[start, start + text.Length)`. The field, the logo formatting and the caret follow as
    today from there.
- Formatting: the inserted text has the paragraph style's formatting. Direct formatting of the surrounding text (for
  example a bold paragraph) is not taken, as for an inserted equation.
- Known effects of the shared steps, the same as pasting an inline equation at that place today (pre-existing, out of
  scope, issue #29):
  - With Track Changes on, at the end of a paragraph that is not the main text's last, an extra deleted paragraph
    mark appears in All Markup.
  - At the end of a footnote's text, with Track Changes on, the insertion fails with "An unexpected error occurred
    during conversion" and is rolled back. Today the reference goes into the math zone there.
- Messages, refusals, `UpdateEquationNumbers` and the caret rules are unchanged. Exceptions, null handling and
  threading are unchanged: a failure is reported and rolled back as today.

### 3.3 Structure

- Add-in only: `CorrectEqn/Conversion/InsertionState.cs` (`Insert`, `InsertReference`, `InsertLogo`, and new private
  members).
- New Word check `tools/word-checks/Test-PasteAfterMath.ps1`.
- Documentation:
  - `docs/DEVELOPMENT.md`:
    - Add `tools/word-checks/Test-PasteAfterMath.ps1` to the list of Word checks, after `Test-EditorReferences.ps1`,
      in the same form.
    - Add a row to the tools table after `Test-EditorReferences.ps1`: "| `tools/word-checks/Test-PasteAfterMath.ps1`
      | Checks that a reference or a TeX logo pasted right after an inline equation stays outside it (see Story
      conversion checks) |".
  - `docs/WORD-BEHAVIOR.md`: the probe rows are already added (Claude); no change.
  - No user document changes. The guide says nothing about this place, and the logos are undocumented.

## 4. Constraints

- Compatibility: no change to any other path. Field codes, bookmarks, messages and the logo's letter formatting are
  unchanged.
- Dependencies: none added.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files (`ThisAddIn.Designer.*`, `Properties/*`,
  signing settings in `CorrectEqn.csproj`), `docs/WORD-BEHAVIOR.md`, user documents, Core.
- Conventions: `.editorconfig` and analyzers with `-warnaserror`; code and comments in English; no new add-in file.
- Design rules (docs/DEVELOPMENT.md):
  - Conversion positions and ranges come from the converted range's own story (`Duplicate` + `SetRange`), never
    document-level ranges.
  - To remove exactly a range, set `Range.Text = ""`, never `Range.Delete`. Smart spacing would change the adjacent
    spaces (issue #21: the space after a prime was lost).
  - The add-in writes nothing to the document except its listed outputs; it updates only its exact field forms.
  - A note's last paragraph needs the temporary paragraph that `Insert` adds for `InsertXML`. Reuse that step; do not
    write a second version of it.
  - In PowerShell checks, write LaTeX in single-quoted strings (`'\ref{eq:a}'`): the pre-commit hook reads a doubled
    backslash before a word as a UNC path.
  - Never read `WordOpenXML` of a range holding only a space. It ends Word in headers and footnotes
    (WORD-BEHAVIOR.md). The paragraph read here always holds an equation.
  - Tracked files contain no absolute local paths.
- Existing tests whose expectations change: none. Core is not touched (its 4422 tests are unaffected). No existing
  Word check inserts a reference or a logo at an equation's end. A grep of `Invoke-Paste` and `InsertFromEditor` in
  `tools/word-checks/` finds:
  - PasteLatex's reference cases at `see | here`;
  - TexLogo W5 between letters;
  - the editor checks, which replace selections.

  All checks pass unchanged.

## 5. Non-goals

- The pre-existing effects in 3.2 (the extra deleted mark, the footnote failure). They are also hit by pasting an
  inline equation and are issue #29.
- Taking the surrounding direct formatting.
- Pasting an equation next to an equation (they join, as documented).
- Any change at an equation's start, over a selection, or in the editor's replacement.
- Refactoring `InsertionState` beyond sharing the insertion steps.

## 6. Implementation freedom

- The names and signatures of the new private members, and how the run's paragraph `XElement` is built (in the
  add-in).
- The layout of `Test-PasteAfterMath.ps1`: follow `Test-EditorReferences.ps1` for snapshots and undo checks, and
  `Test-TexLogo.ps1` for `Test-Letters`.

## 7. Acceptance criteria

The Word cases are a new check, `tools/word-checks/Test-PasteAfterMath.ps1`. It runs in hidden Word through
`tools/harness/ConversionHarness.ps1`, takes `-Configuration` and `-Case`, has one block per case, prints FAIL lines,
counts the failures on its last line and exits with code 1 on failure.

Each case starts with:
1. A new document whose first paragraph is `\begin{equation}x\label{eq:a}\end{equation}`, converted.
2. A second paragraph `anchor`.
3. The case's target text in the named story. In the main text, it is a new last paragraph.
4. The target's LaTeX equation converted by the add-in (`Invoke-Conversion` on its exact range).
5. For the footnote, the note is added after `anchor`. For the header, the target is the primary header's text. For
   the text box, it is `AddTextbox(1, 300, 60, 120, 40, <paragraph 2>)` with the target as its text. For the cell,
   it is cell (1,1) of a 1×2 table added as the last paragraph, with `z` in cell (1,2).

Terms used in the table:
- **Paste**: `Invoke-Paste` of the case's LaTeX at the collapsed range at the converted equation's `Range.End` (its
  `Range.Start` for P17).
- **⟨m⟩**: the equation's text, which stays unchanged.
- **Text check**: the story text (the cell's text for P9) equals the expected text. The story's `OMaths.Count` and
  paragraph count equal those before the paste, and the equation's range and text are unchanged (P17 only: its text
  and length are unchanged and it moves back, see P17). A range over the
  inserted text has `OMaths.Count` 0. For references, there is one new field with the exact code and
  `Result.OMaths.Count` 0.
- **Exact code**: ` REF CEq_eq_ca \h \* CHARFORMAT `, or ` PAGEREF CEq_eq_ca \h \* CHARFORMAT ` for `\pageref`.
- **Undo check**: take snapshot S0 before the paste and S1 right after it. A snapshot holds the story text, the
  `OMaths.Count`, the paragraph count, the fields with code and result, and the revisions with type and text. Then
  `Selection.TypeText('Z')`: the text equals the expected text with `Z` right after the result, and `Z` has
  `OMaths.Count` 0. One `Undo` gives exactly S1; a second `Undo` gives exactly S0.
- **Saved**: save as .docx to a folder under `GetTempPath()`, passing `[string]` and 16. Close, reopen, and check that
  the story text, `OMaths.Count` and fields are as S1; for a logo, also that each letter's formatting is as before
  saving (the same `Test-Letters` values).

The expected values come from `probes/paste-after-math.ps1` on the prototype `probes/prototype.diff`
(`probes/result-paste-full.txt`, `probes/result-paste-display.txt`, `probes/result-paste-letters.txt` for the letters,
`probes/result-paste-saved-start.txt` for P5's reopened letters and P17's positions, 2026-12-24). Main at c9edd64 puts the result
inside the equation in P1–P16 and P18 (WORD-BEHAVIOR.md, the 2026-12-23 row of "Reading and replacing", E5).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| P1 | Main text `see $x$ here`; paste `\ref{eq:a}` | Result true; no message; text check with `see ⟨m⟩1 here`; undo check | R1 | Automated (Word) |
| P2 | As P1 with `\eqref{eq:a}` | `see ⟨m⟩(1) here`; text check; undo check; saved | R1 | Automated (Word) |
| P3 | As P1 with `\pageref{eq:a}` | `see ⟨m⟩1 here`; the field has the exact PAGEREF code; text check; undo check | R1 | Automated (Word) |
| P4 | As P1 with `\TeX` | `see ⟨m⟩TEX here`; letters as `Test-TexLogo.ps1`'s `$tex` (10.5 pt); text check; undo check | R1 | Automated (Word) |
| P5 | As P1 with `\LaTeX` | `see ⟨m⟩LATEX here`; letters as `$latex`; text check; undo check; saved, with the reopened letters still as `$latex` | R1 | Automated (Word) |
| P6 | Main text `see $x$here`; paste `\eqref{eq:a}` | `see ⟨m⟩(1)here`; text check; undo check | R1 | Automated (Word) |
| P7 | Main text `see $x$` (the paragraph's end); paste `\ref{eq:a}` | `see ⟨m⟩1`; text check; undo check | R1 | Automated (Word) |
| P8 | Main text `see $f'$ here`; paste `\eqref{eq:a}` | `see ⟨m⟩(1) here`, where ⟨m⟩ is `𝑓′` and the space after `(1)` is kept; text check; undo check | R1 | Automated (Word) |
| P9 | Cell (1,1) `see $x$` (the cell's end); paste `\ref{eq:a}` | Cell text `see ⟨m⟩1` and its end-of-cell mark; cell (1,2) still `z`; text check; undo check | R2 | Automated (Word) |
| P10 | Footnote `see $x$ here`; paste `\eqref{eq:a}` | Note text `see ⟨m⟩(1) here`; one note; text check; undo check | R2 | Automated (Word) |
| P11 | Footnote `see $x$` (the note's end); paste `\TeX` | Note text `see ⟨m⟩TEX`; one note, one paragraph (the temporary paragraph removed); letters as `$tex`; text check; undo check | R2 | Automated (Word) |
| P12 | Primary header `see $x$ here`; paste `\LaTeX` | Header text `see ⟨m⟩LATEX here`; letters as `$latex`; text check; undo check | R2 | Automated (Word) |
| P13 | Text box `see $x$` (the end); paste `\ref{eq:a}` | Text `see ⟨m⟩1`; text check; undo check | R2 | Automated (Word) |
| P14 | As P1 with `\eqref{eq:a}`, Track Changes on before the paste | `see ⟨m⟩(1) here`; the story's revisions are exactly an insertion `(1)` and a formatting revision (type 3) on `1`; text check; undo check (S0 has no revisions, and `TrackRevisions` is still true) | R2 | Automated (Word) |
| P15 | As P1 with `\LaTeX`, Track Changes on | `see ⟨m⟩LATEX here`; revisions exactly an insertion `LATEX` and type 3 on `L`, `A`, `T`, `E` (one each); text check; undo check | R2 | Automated (Word) |
| P16 | Main text `\[x\]` converted (a display equation, followed by the empty paragraph conversion adds); paste `\ref{eq:a}` at its end | The paragraph reads `⟨m⟩1`, the field outside math; the paragraph count unchanged; undo check | R1 | Automated (Word) |
| P17 | As P2, but the paste is at the equation's start | `see (1)⟨m⟩ here`; text check, except that the equation moves back: its text and length (2) are unchanged and its `Range.Start` is the field's `Result.End + 2` (after the field's end mark and `)`); undo check (today's path, unchanged) | R3 | Automated (Word) |
| P18 | As P2, with the target paragraph made bold (`Font.Bold`) before `$x$` is converted | `see ⟨m⟩(1) here`; the field result's `Font.Bold` is 0 and `see`'s is -1; text check; undo check | 3.2 (formatting) | Automated (Word) |
| P19 | `Test-PasteLatex.ps1`, `Test-PageReferences.ps1`, `Test-TexLogo.ps1`, `Test-EditorReferences.ps1`, `Test-StoryConversions.ps1`, `Test-PrimeSpacing.ps1` | Pass unchanged | R3 | Automated (Word) |
| M1 | See below | | R1 | Manual |

M1 (manual, the installed Release build of this branch, Word visible).

Start: close Word. Open Notepad, type `\eqref{eq:e}`, press Ctrl+A and Ctrl+C, and close Notepad without saving.
Open Word, create a blank document, and set Track Changes off.

Steps:
1. In the document, type `\begin{equation}E=mc^2\label{eq:e}\end{equation}`, press Enter, and type `see $x$ here`.
2. Select the first line from `\begin` to `\end{equation}`, and press **LaTeX → 数式** on the Insert tab
   (挿入タブ).
3. Select `$x$` and press the same button. Do not click in the document afterwards.
4. Press **LaTeX → LaTeX を貼り付け** on the Insert tab.

Expected:
- The second line reads `see 𝑥(1) here`.
- Click on the `1`: Word's ribbon shows no Equation tab (数式タブ), which it shows whenever the cursor is in an
  equation.
- Press Ctrl+Z once: the second line reads `see 𝑥 here`.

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
2. Run the new `Test-PasteAfterMath.ps1` and every existing check in `tools/word-checks/`: StoryConversions,
   TrackedRevisions, LabelAddition, LabelRename, SidesetDialog, CaretShapeAnchors, PasteLatex, UnavailableDocuments,
   EditorComments, EditorConditions, EditorReadBack, PrimeSpacing, PageReferences, TexLogo, EditorReferences.
3. Do a normal Release build and run `-Expect Absent`.

## 9. Open questions

- (none.) Decided by the human on 2026-12-24: the inserted text takes the paragraph style's formatting, not the
  surrounding direct formatting (P18); the pre-existing effects of 3.2 are out of scope (issue #29).
