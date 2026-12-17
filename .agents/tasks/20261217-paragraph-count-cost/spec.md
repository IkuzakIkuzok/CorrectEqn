# Keep the conversion time independent of tracked deletions elsewhere in the story

- Status: Approved
- Task ID: 20261217-paragraph-count-cost
- Branch: agents/paragraph-count-cost

---

## 1. Objective

With tracked deletions in the document, one conversion takes time proportional to their number, wherever they are:
measured with `tools/Measure-RevisionCost.ps1` (Release, hidden Word, Track Changes on, one deletion by another author
per paragraph), an inline conversion takes 0.5–0.9 s with none, 5.7–6.0 s with 100 and 12.9–13.1 s with 300; a display
conversion 1.2 s, 10.5–10.9 s and 26.0–26.8 s. Two places walk every revision of the story:

- `InsertionState.ParagraphCount` enumerates `whole.Revisions` of the story to subtract left-out paragraph marks. It is
  called 2 times per inline conversion and 3–4 times per display conversion (about 6 s per call at 300 deletions in the
  Debug log of `Measure-RevisionCost.ps1 -Configuration Debug`).
- `SelectNextParagraph` and `HasNextParagraphInSameContainer` call `TrackedText.FinalPieces` over the rest of the story
  (paragraph end to story end), which enumerates every revision there before yielding the first piece.

A throwaway prototype without these two walks (paragraph count without the revision loop; next-paragraph search over
40 characters) took 0.55–0.93 s at 0 deletions and 0.99–2.17 s at 1000, all conversions correct. Success: the conversion
reads revisions only near the converted range, with the results of every existing check unchanged.

## 2. Requirements

- R1: The paragraph counts that `InsertionState` compares are read from a window of paragraphs around the edited text,
  not from the whole story (3.3, D1–D2). Revisions outside the window are not enumerated for them.
- R2: The search for the first visible position after a paragraph (caret placement after a display equation, and the
  check whether a next paragraph exists in the same container) reads revisions only of a bounded slice that grows until
  a visible position or the story end is found (3.3, D3).
- R3: No behavior change: every conversion gives the same document, caret, revisions, undo record, messages and
  refusals as before, in every markup view and story. All checks of the scripts in §8 pass.
- R4: With 1000 tracked deletions (`Measure-RevisionCost.ps1 -Count 0,1000`), every case's time at 1000 is at most
  2.0 s above its time at 0 in the same run.

## 3. Design

### 3.1 Public API

None. All changes are private to `InsertionState` (add-in). No member of `TrackedText` changes its contract.

### 3.2 Behavioral contract

- Exceptions: unchanged. The two `InvalidOperationException`s of `Insert` (temporary paragraph inside a note could not
  be added / removed) keep their conditions, now evaluated on the window count.
- Debug log: every `DebugLog` call keeps its message text and its place in the order of steps. The `paragraphs` values
  in the `InsertionState:` and `Inserted:` entries now report the window count of D1 (only differences between calls
  were ever meaningful; see the existing comment on `ParagraphCount`).

### 3.3 Structure

Project `CorrectEqn` (add-in), file `CorrectEqn/InsertionState.cs`.

- D1 — counting window of `Insert`. The constructor fixes a window around the converted range:
  - start: the start of the Word paragraph before the first paragraph of `TrackedText.FinalParagraphs(range)`, or the
    story start when there is none;
  - end: the end of the Word paragraph after the last paragraph of `TrackedText.FinalParagraphs(range)`, or the story
    end when there is none. It keeps the window start as a position and the end as its distance from the story end
    (`tail = storyLength - end`).
  - `ParagraphCount()` reads the window `[start, StoryLength() - tail]` from the converted range's own story
    (`StoryRange`) and returns its `Paragraphs.Count` minus the paragraph marks of left-out revisions
    (`TrackedText.LeftOut`) that lie inside the window: each such revision's range is clipped to the window before its
    `\r` characters are counted, so that a revision reaching outside the window (for example one Word joins with the
    conversion's own deletion) counts only its marks inside it.
  - This is valid because between the constructor and the end of `Insert` every edit lies inside the converted range's
    final paragraphs or at the end of the last of them (temporary note paragraph, `PrepareReplacement`, `InsertXML`,
    the extra or temporary mark removed after it, the note guard), so the text before the window start and the last
    `tail` characters of the story do not change between the counts that are compared.
- D2 — counting window of `PlaceCaretAfterEquation`. The two counts around `InsertParagraphAfter` (after
  `EquationFields.UpdateEquationNumbers`, which can edit fields anywhere) use a window fixed, by the rule of D1, around
  the equation's last final paragraph (`LastFinalParagraph(math.Range)`) right before the first of the two counts.
- D3 — first visible position after a paragraph. `SelectNextParagraph` and `HasNextParagraphInSameContainer` replace
  `TrackedText.FinalPieces(StoryRange(paragraph.Range.End, StoryLength()))` by a search over the slice
  `[paragraph.Range.End, min(paragraph.Range.End + k, StoryLength())]` with `k` = 64, doubled until `FinalPieces` of the
  slice yields a piece or the slice reaches the story end. The first piece found (or none) is used as before: its
  `Start` for the caret, and the piece for `ConversionTarget.CellAt`. For any document this gives the same `Start` as the
  first piece over the rest of the story, because `FinalPieces` clips omitted revisions to the slice.
- The constructor's other fields, `StoryLength`, `WholeStory`, `LastFinalParagraph` and all callers of
  `ParagraphCount` keep their logic; only what `ParagraphCount` counts changes.
- README changes: none.
- `docs/WORD-BEHAVIOR.md`: the revision-access timings that led to this design are recorded under "Tracked
  revisions" (written by Claude with this spec).

## 4. Constraints

- Compatibility: .NET Framework 4.7.2 add-in; C# as in the existing code.
- Dependencies: none added.
- Do not modify: `TrackedText.cs`, `ConversionTarget.cs`, `LatexSelectionConverter.cs`, Core, the generated files.
- Design rules (docs/DEVELOPMENT.md):
  - Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from the
    converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges or the
    first story of that type. The window of D1–D2 is built with `StoryRange` / `Duplicate` + `SetRange`.
  - The next paragraph for the caret must stay in the same table cell and, for footnotes, endnotes and comments, the same
    note or comment; otherwise add a paragraph there (unchanged by D3).
  - The add-in writes nothing to the document except the converted equation, reference fields, label bookmarks and
    updated results of its own fields (unchanged).
  - Code and comments in English.
- Debug log: `tools/Test-DebugLog.ps1` must pass for both configurations.
- Existing tests whose expectations change: none; all Core and Update tests and all checks of the Word scripts in §8
  pass unchanged (the prototype passed every `Measure-RevisionCost.ps1` case; the other scripts are run on the
  implementation).

## 5. Non-goals

- No change to `TrackedText.FinalPieces` itself, `FinalParagraphs`, the caret search (`ConversionTarget`), the revision
  refusal, or `IsPlainText`; their costs did not grow with the number of deletions outside the target in the
  measurements.
- No caching of revisions across calls or conversions.
- No change to when or how often `ParagraphCount` is called.
- No change to `tools/` scripts other than `Test-TrackedRevisions.ps1` (A5–A7).
- No README change.

## 6. Implementation freedom

- Names of private members; whether the window is two fields, a small private struct, or a method parameter.
- Whether D3 is a private method of `InsertionState` returning the piece or its start.
- How the window's neighbor paragraphs are reached (`Paragraph.Previous()` / `Next()` or ranges), as long as D1's rule
  holds in every markup view.

## 7. Acceptance criteria

The add-in has no unit tests; A1–A7 run in a hidden Word with the scripts of §8 (run by Claude, Word closed).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Measure-RevisionCost.ps1 -Count 0,1000` (6 cases: inline selection, inline caret, display selection; equation in the first or last paragraph) | Every try PASS; for each case, time at 1000 ≤ time at 0 + 2.0 s | R1, R2, R4 | Automated (script, Claude) |
| A2 | `Test-TrackedRevisions.ps1`, all views and cases | 0 failures (unchanged expectations) | R3 | Automated (script, Claude) |
| A3 | `Test-StoryConversions.ps1` (notes, comments, cells, text boxes, sections) | 0 failures; covers the temporary note paragraph of D1 and the container rules of D3 | R3 | Automated (script, Claude) |
| A4 | `Test-LabelAddition.ps1`, `Test-SidesetDialog.ps1`, `Test-CaretShapeAnchors.ps1` | 0 failures | R3 | Automated (script, Claude) |
| A5 | New case in `Test-TrackedRevisions.ps1`, `ParaDeletedAround-Inline-Selection`: paragraphs `p` (mark deleted by A), `q`, `x $a+b$ y`, `r` (mark deleted by A), `s`; `$a+b$` selected | Inline `a+b`, caret after it, in every view but Original; same checks as the other inline cases (reopen, reject only conversions, accept all vs untracked) | R1, R3 | Automated (script) |
| A6 | New case `ParaDeletedAround-Display-Selection`: `p` (mark deleted by A), `q`, `$$a+b$$`, `next` (mark deleted by A), `s`; the `$$a+b$$` paragraph selected | Display `a+b`; the caret at the start of `next`; the reject / accept checks of the other display cases. The next-paragraph check may find `next` by text for this case, since the text up to the story end differs by view | R1, R2, R3 | Automated (script) |
| A7 | New case `Display-LongHiddenNext`: `$$a+b$$`, then a paragraph whose first 300 characters are a deletion by A followed by `next` | Display `a+b`; the caret at the start of `next` (the search of D3 doubles past its first slices) | R2, R3 | Automated (script) |

A5–A7 were run on the current build (bc07209, cases added to a scratch copy of the script): all checks pass in All
Markup, Simple Markup and No Markup. A6 passed once its next-paragraph check found `next` by text; with the existing
check (text from `next` to the story end) it fails on the fixture, not on the behavior.

Each of A5–A7 must fail if its window or slice rule breaks: A5/A6 if a deleted mark next to the window is counted on
one side of a comparison only (an extra paragraph mark is kept or a wanted one removed); A7 if the search stops at the
first slice (the caret lands inside the hidden deletion or a paragraph is added).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here. Claude runs MSBuild (Release and Debug), `tools/Test-DebugLog.ps1` for both
builds, and with Word closed: `tools/Measure-RevisionCost.ps1 -Count 0,1000`, `tools/Test-TrackedRevisions.ps1`,
`tools/Test-StoryConversions.ps1`, `tools/Test-LabelAddition.ps1`, `tools/Test-SidesetDialog.ps1`,
`tools/Test-CaretShapeAnchors.ps1` (all `-Configuration Release`).

## 9. Open questions

- None.
