# A reference that replaces an equation from the editor stays outside math (issue #26)

- Status: Approved
- Task ID: 20261223-reference-replaces-math
- Branch: agents/reference-replaces-math

---

## 1. Objective

Replacing an equation from the LaTeX editor with `\ref{L}`, `\eqref{L}` or `\pageref{L}` puts the reference field
inside the equation's math zone and leaves a character of the equation (issue #26): `Range.Text` on a whole math
zone's range writes into the zone. Clear the replaced equation first, as the TeX logos already do, so that the
reference is plain text outside math, exactly as when `\ref{L}` typed in body text is converted. Success: every
replacement in 7. gives a field outside math and no equation left.

## 2. Requirements

- R1: When the editor replaces an equation (inline, display, numbered or labelled) with a reference, the equation is
  removed and the reference field is inserted where it was, outside any math zone, with its result as plain text;
  the caret, the undo step and the number update after it are as today.
- R2: With Track Changes on, the replaced equation is recorded as deleted and the reference stands outside it.
- R3: Every other reference insertion (converting `\ref{L}` in text, pasting at a caret) and the logo insertion
  behave as today. Pasting right after an inline equation (issue #27) is not changed.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API changes. Core is unchanged.

### 3.2 Behavioral contract

- `InsertionState.InsertReference`: right after `PrepareReplacement(range)`, when the range is not empty
  (`range.Start != range.End`) and holds math (`range.OMaths.Count > 0`), its text is set to `""` and the range is
  collapsed at its former start; the placeholder, the field and the caret then follow as today. `InsertLogo` takes
  the same step with the same condition; both use one private helper of `InsertionState` for it (replacing the
  inline block `InsertLogo` has today, whose condition lacks the emptiness test).
- An empty range is never cleared: the step exists to remove an equation being replaced. A collapsed range touching
  an equation also has `OMaths.Count` 1 (WORD-BEHAVIOR.md), and pasting at such a caret keeps today's behaviour
  (issue #27 stays as it is).
- The reference takes the formatting Word gives text at the cleared point (the preceding character's), not the math
  font. Messages, refusals (`RemovesReferencedLabel`, label checks) and `UpdateEquationNumbers` after a replacement
  are unchanged.
- Exceptions, null handling, threading: unchanged.

### 3.3 Structure

- Add-in only: `CorrectEqn/Conversion/InsertionState.cs` (`InsertReference`, `InsertLogo`, the new private helper).
- New Word check `tools/word-checks/Test-EditorReferences.ps1`.
- Documentation:
  - `docs/DEVELOPMENT.md`: add `tools/word-checks/Test-EditorReferences.ps1` to the list of Word checks (after
    `Test-TexLogo.ps1`, same form) and a row to the tools table after `Test-TexLogo.ps1`:
    "| `tools/word-checks/Test-EditorReferences.ps1` | Checks that replacing an equation with a reference from the
    LaTeX editor leaves the reference outside math (see Story conversion checks) |".
  - `docs/WORD-BEHAVIOR.md`: the probe rows are already added (Claude); no change.
  - No user document changes: the guide already says the editor replaces the equation, and nothing there describes
    the faulty result.

## 4. Constraints

- Compatibility: no change to any other path; field codes, bookmarks and messages are unchanged.
- Dependencies: none added.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files (`ThisAddIn.Designer.*`, `Properties/*`,
  signing settings in `CorrectEqn.csproj`), `docs/WORD-BEHAVIOR.md`, user documents, Core.
- Conventions: `.editorconfig` and analyzers with `-warnaserror`; code and comments in English; no new add-in file.
- Design rules (docs/DEVELOPMENT.md):
  - Conversion positions and ranges come from the converted range's own story (`Duplicate` + `SetRange`), never
    document-level ranges.
  - To remove exactly a range, set `Range.Text = ""`, never `Range.Delete` (smart spacing).
  - The add-in writes nothing to the document except its listed outputs; it updates only its exact field forms.
  - In PowerShell checks, write LaTeX in single-quoted strings (`'\ref{eq:a}'`): the pre-commit hook reads a doubled
    backslash before a word as a UNC path.
  - Never read `WordOpenXML` of a range holding only a space (it ends Word in headers and footnotes,
    WORD-BEHAVIOR.md); compare per-character formatting through `Font` if needed.
  - Tracked files contain no absolute local paths.
- Existing tests whose expectations change: none. Core is not touched (its 4422 tests are unaffected). No existing
  Word check replaces an equation with a reference from the editor (grep of `InsertFromEditor` in
  `tools/word-checks/`: EditorComments, EditorConditions, EditorReadBack replace with equations; PageReferences P7
  and TexLogo W8 as listed below). `Test-TexLogo.ps1` W8 (the logo replacing an equation) must pass unchanged. All
  other checks pass unchanged.

## 5. Non-goals

- Issue #27 (pasting right after an inline equation).
- Any change to the logo's behaviour, to references converted from text, or to the editor's refusals.
- Refactoring `InsertionState` beyond the shared helper.

## 6. Implementation freedom

- The helper's name and signature.
- The layout of `Test-EditorReferences.ps1` (follow `Test-TexLogo.ps1` W8 for the editor calls and
  `Test-PageReferences.ps1` for snapshots and failures).

## 7. Acceptance criteria

Word cases are a new check `tools/word-checks/Test-EditorReferences.ps1` (hidden Word through
`tools/harness/ConversionHarness.ps1`, `-Configuration`, `-Case`, one block per case, FAIL lines, the last line
counts failures, exit code 1 on failure). Each case: a new document whose first paragraph is
`\begin{equation}x\label{eq:a}\end{equation}`, converted; then the case's paragraphs, with the named LaTeX converted
by the add-in (`Invoke-Conversion`); "replace" means selecting the equation's `OMath.Range`, building
`EditorConditions` from `ConversionTarget.CoversWholeParagraphs` of that selection and empty macros, checking that
`LatexEditorCommand.ReadEquation` returns null, selecting the range again and calling `InsertFromEditor(application,
latex, true, conditions)`, then waiting for the dialog watcher as `Test-TexLogo.ps1` W8 does. "Exact REF code" is
` REF CEq_eq_ca \h \* CHARFORMAT `, "exact PAGEREF code" ` PAGEREF CEq_eq_ca \h \* CHARFORMAT `. A "snapshot" holds
each paragraph's text, `OMaths.Count`, fields with type, code and result, the bookmarks with their ranges, the
document's revisions (type and text) and `TrackRevisions`. "Undo check": take snapshot S0 before replacing and S1
right after it; `Selection.TypeText('Z')`; one `Undo` gives exactly S1 (only `Z` is undone); a second `Undo` gives
exactly S0. Expected values are from `probes/replace-probe.ps1` on the prototype of 3.2
(`probes/result-prototype-2.txt`, 2026-12-23); main at 0d48882 fails each case (`probes/result-main-0d48882.txt`).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| E1 | Paragraph 2 `see $b$ here`, `$b$` converted; replace it with `\ref{eq:a}` | Result true; no message; paragraph 2 reads `see 1 here`, `OMaths.Count` 0, one field, type 3, the exact REF code, result `1`, `Result.OMaths.Count` 0; `Selection.TypeText('Z')` gives `see 1Z here`; undo check passes | R1 | Automated (Word) |
| E2 | As E1 with `\eqref{eq:a}` | Paragraph 2 reads `see (1) here`; field as E1 (type 3, exact REF code, result `1`, outside math); typing `Z` gives `see (1)Z here`; undo check passes | R1 | Automated (Word) |
| E3 | As E1 with `\pageref{eq:a}` | Paragraph 2 reads `see 1 here`; one field, type 37, the exact PAGEREF code, result `1`, `Result.OMaths.Count` 0; typing `Z` gives `see 1Z here`; undo check passes | R1 | Automated (Word) |
| E4 | Paragraphs 2-4 `before`, `\[b\]`, `after`, `\[b\]` converted; replace it with `\ref{eq:a}` | Result true; no message; the document has 4 paragraphs; paragraph 3 reads `1`, `OMaths.Count` 0, one field with the exact REF code outside math; paragraphs 2 and 4 read `before` and `after`; typing `Z` gives paragraph 3 `1Z`; undo check passes | R1 | Automated (Word) |
| E5 | Paragraphs 2-3 `\begin{equation}y\label{eq:b}\end{equation}`, `see`, the equation converted; replace it with `\ref{eq:a}` | Result true; no message; paragraph 2 reads `1`, `OMaths.Count` 0, one field with the exact REF code outside math; the bookmarks are exactly `CEq_eq_ca`; the document's `OMaths.Count` is 1; undo check passes, so the second `Undo` brings back the equation and its bookmark `CEq_eq_cb` at its former range (41-69 in the run) | R1 | Automated (Word) |
| E6 | As E1, but Track Changes on before replacing | Result true; no message; paragraph 2 has one field with the exact REF code, `Result.OMaths.Count` 0, and its field end before the start of the paragraph's remaining `OMath` (the deleted equation); paragraph 2's revisions are exactly: insertion `1`, formatting (type 3) on `1`, deletion (type 2) of the equation's two UTF-16 characters (the math italic `b`); undo check passes, so the second `Undo` leaves no revision and `TrackRevisions` still true | R2 | Automated (Word) |
| E7 | `Test-TexLogo.ps1` W8 (the logo replacing an equation) | Passes unchanged | R3 | Automated (Word) |
| E8 | `Test-PasteLatex.ps1`, `Test-PageReferences.ps1`, `Test-StoryConversions.ps1` (references converted from text and pasted) | Pass unchanged | R3 | Automated (Word) |
| M1 | See below | | R1 | Manual |

M1 (manual, the installed Release build of this branch, Word visible). Start: close Word; open Word; create a blank
document; set Track Changes off. In the document, type `\begin{equation}E=mc^2\label{eq:e}\end{equation}`, press
Enter, and type `see $x$ here`. Select the first line from `\begin` to `\end{equation}` and press **LaTeX → Equation**
on the Insert tab (挿入タブの **LaTeX → 数式** in a Japanese UI). Select `$x$` and press the same button. Click on
the `𝑥` of the second line, then press **LaTeX Editor** on the Insert tab (挿入タブの **LaTeX エディター**).
In the editor's text box, press Ctrl+A, type `\eqref{eq:e}`, and press Ctrl+Enter.
Expected: the second line reads `see (1) here`. Click on the `1` of it: Word's ribbon shows no Equation tab
(数式タブ), which it shows whenever the cursor is in an equation. Then press
Ctrl+Z once: the second line shows the equation `𝑥` again (`see 𝑥 here`). Close the document without saving.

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

Word checks (Claude, Word closed, after a build with `-p:EnableTestAutomation=true` and `Test-TestAutomation.ps1
-Expect Present`; afterwards a normal Release build and `-Expect Absent`): the new `Test-EditorReferences.ps1` and all
existing checks in `tools/word-checks/` (StoryConversions, TrackedRevisions, LabelAddition, LabelRename,
SidesetDialog, CaretShapeAnchors, PasteLatex, UnavailableDocuments, EditorComments, EditorConditions, EditorReadBack,
PrimeSpacing, PageReferences, TexLogo).

## 9. Open questions

- (none)
