# Split ConvertOrPaste and log replacement refusals in one place

- Status: Approved
- Task ID: 20261224-conversion-path-cleanup
- Branch: agents/conversion-path-cleanup

---

## 1. Objective

`LatexSelectionConverter.ConvertOrPaste` (about 150 lines) decides the target, runs every check, reads and checks
labels, inserts references, logos and equations, and records the editor's text, all in one body. Its reference and
logo branches repeat the same steps, and the label reads and checks are written inline. Separately, the refusal of
`ConversionTarget.EquationReplacementRefusal` is written to the debug log only by the Paste LaTeX caller, not by the
editor's. This task splits the method into steps with one level of abstraction each and logs the refusal where it is
decided. Nothing a person or a check can observe changes (items 1 and 7 of the 2026-12-24 refactoring review).

## 2. Requirements

- R1: Conversion of a selection, Paste LaTeX and insertion from the editor behave exactly as before: the same checks
  in the same order, the same messages, the same document changes, undo records, caret, field updates and the same
  calls of `LastEditorInsertion`.
- R2: The reference and logo insertions share one method for their common steps; the reading of the replaced
  equation's labels and the check of new labels against the document are methods of their own.
- R3: `EquationReplacementRefusal` writes its refusal to the debug log itself, for both of its callers; the caller
  in `LatexSelectionConverter` no longer does.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change to any public, internal or test-automation member's signature or behaviour outside
`LatexSelectionConverter`'s private members and the body of `ConversionTarget.EquationReplacementRefusal`.
`Convert`, `Paste`, `InsertFromEditor`, `ConvertOrPaste`'s parameters, `EquationReplacementRefusal`'s signature and
return values stay as they are. New members are private to `LatexSelectionConverter`.

### 3.2 Behavioral contract

What must stay exactly as today (`ConvertOrPaste` at 8336649):

- **Order.** The steps run in today's order: resolving the target (`TryResolvePasteTarget` /
  `TryResolveConversionTarget`); for a pasted whole equation, `EquationReplacementRefusal`, then the range set to the
  equation and `replacing` true; the context text; `EquationSource.Read`; reading the old labels (bookmarks inside the
  range, in document order) and whether old numbers need updating (`updateOld`) — both **before** the branch on the
  reading's kind, as today; then:
  - reference: label too long → undefined reference → `RemovesReferencedLabel` (no new labels) → insertion;
  - logo: `RemovesReferencedLabel` (no new labels) → insertion;
  - equation: input mode, approximation confirmation, conversion error, display checks (paragraph range for a paste
    at a caret, shape anchor), automatic number outside the main text, new labels already used (skipping labels the
    replaced equation had), `RemovesReferencedLabel`, then the package, insertion, number update, caret, end of the
    record.
- **Reference and logo insertion** (the shared method): create the `InsertionState` on the range, insert (reference
  or logo), update the equation numbers when `updateOld`, `EndRecord`, then, for `LatexOrigin.Editor` only,
  `LastEditorInsertion.Forget()`, then return true. Nothing between `EndRecord` and `return true` other than that
  call (spec 20261224-editor-source-restore, 3.2).
- **Equation insertion end.** `LastEditorInsertion.Remember(insertion, pastedText, conditions, reading)` stays right
  after `EndRecord`, before `return true`, for `LatexOrigin.Editor` only.
- **Failure handling.** An exception from any step after an `InsertionState` exists reaches `ConvertOrPaste`'s
  `catch` blocks and `finally` with that `InsertionState`, as today: `ReportInsertionFailure(application, insertion,
  exception)` and `CloseRecord(application, insertion)` receive it, and `LatexConversionException` is reported with
  the same context text. No new `try`/`catch` is added on the insertion path.
- **Messages.** Every refusal shows the same text through `Messages.ShowError` at the same point; the label checks
  write the same debug-log lines (`Refused: label already used: …`, `Refused: referenced label would be removed: …`,
  and so on).
- **Word calls.** Every read of a Word property (`range.Bookmarks`, `range.Fields`, `Document.Bookmarks`,
  `Paragraphs`, `ShapeRange`, …) stays at the same point of the sequence above; none is added, removed, or moved
  across a refusal or an insertion.
- **Refusal log (R3).** `EquationReplacementRefusal` writes `Refused: <the returned message>` with `DebugLog.Write`
  when it returns a refusal, nothing when it returns null; `LatexSelectionConverter` drops its own line. The editor's
  path now writes that line too (Debug builds only; Release has no `DebugLog` calls).

### 3.3 Structure

- `CorrectEqn/Conversion/LatexSelectionConverter.cs`: `ConvertOrPaste` keeps its `try` / `catch` / `finally`, the
  `InsertionState` variable those blocks use, and the top-level sequence; the bodies move into private methods:
  - reading the old labels of the range (the LINQ over `range.Bookmarks`), returning `string[]`;
  - the check of new labels against the document (the loop over `EquationLabels.Of(paragraph)`), returning whether
    it refused;
  - the shared reference/logo insertion, which receives what differs (the insertion action) and gives the
    `InsertionState` back to `ConvertOrPaste` in a way that keeps the failure handling above (for example an `out`
    parameter assigned before the first Word call on it);
  - the equation branch may become one or more methods as well.
- `CorrectEqn/Conversion/ConversionTarget.cs`: `EquationReplacementRefusal` logs its refusal.
- No other file changes. No documentation change (the user guide describes no internal step;
  `docs/DEVELOPMENT.md`'s file table describes `LatexSelectionConverter.cs` by role, which does not change).

## 4. Constraints

- Compatibility: .NET Framework 4.7.2, the project's C# version; no new packages.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files, `CorrectEqn.csproj` (no new file).
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; comments in English; the style of the existing code
  (expression-bodied members where the file uses them, `DebugLog.Write(() => …)` lambdas).
- Design rules (docs/DEVELOPMENT.md):
  - Release builds never log: every `DebugLog` call stays a `DebugLog` call (removed from Release by the build);
    after changing logging calls, `Test-DebugLog.ps1` passes for Release and Debug.
  - Conversion positions and ranges come from the converted range's own story; no document-level ranges.
  - The add-in writes nothing to the document except what it writes today.
- Existing tests whose expectations change: none. This is the requirement itself (R1): every existing test and check
  passes unchanged.

## 5. Non-goals

- Items 2–6 and 8–10 of the refactoring review (Core reading, namespaces, message selection per origin, field ranges,
  `EquationLabelView`, IME constants, write-back causes, settings folders).
- Moving `LastEditorInsertion` out of the conversion path (fixed by spec 20261224-editor-source-restore).
- Changing `TryResolvePasteTarget`, `TryResolveConversionTarget`, `RemovesReferencedLabel`, `InsertionState`,
  messages or log wording other than R3.
- New tests beyond section 7; renaming public or internal members.

## 6. Implementation freedom

- Names, parameters and number of the new private methods, as long as 3.2 holds.
- Whether the equation branch is one method or several.
- How the shared method receives the reference or logo insertion (a delegate, or the reading).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Every Word check of DEVELOPMENT.md's list on the test automation build (StoryConversions, TrackedRevisions, LabelAddition, LabelRename, PageReferences, SidesetDialog, CaretShapeAnchors, PasteLatex, PasteReplace, UnavailableDocuments, EditorComments, EditorConditions, EditorReadBack, EditorRestore, PrimeSpacing, TexLogo, EditorReferences, PasteAfterMath, TrackedParagraphEnd, ReadingLayoutDefault) | All pass with today's counts (315, 0 failures, 11, 12, 7, PASS, 21, 37, 20, 6, 5, 11, 12, 21, 16, 10, 6, 18, 13, Read Mode False), unchanged | R1 | Automated |
| A2 | Core, Update, `Test-EditorWindow.ps1`, `Test-EditorTextBox.ps1`, `Test-DebugLog.ps1` (Release and Debug) | All pass unchanged | R1, R3 | Automated |
| A3 | Review of `ConvertOrPaste` against 8336649 | The order of 3.2 holds step by step; old labels and `updateOld` are read before the branch on the reading's kind; each refusal's message and log line are the same | R1 | Review |
| A4 | Review of the shared reference/logo method | Its steps are those of 3.2, `Forget` only for the editor, nothing between `EndRecord` and `return true` but that call; neither branch repeats them | R1, R2 | Review |
| A5 | Review of failure handling | An exception thrown after the `InsertionState` is created (inside the shared method or the equation steps) reaches `ReportInsertionFailure` and `CloseRecord` with that object; no new `try`/`catch` | R1 | Review |
| A6 | Review of `EquationReplacementRefusal` and its callers | It logs `Refused: <message>` exactly when it returns non-null; `LatexSelectionConverter` has no line for it; `LatexEditorCommand` is unchanged | R3 | Review |
| A7 | Review of `ConvertOrPaste`'s size and shape | The body reads as a sequence of named steps (one level of abstraction): no inline LINQ over bookmarks, no label loop, no repeated insert/update/end-record block | R2 | Review |

No manual check: nothing a person sees changes, and A1 covers the paths a person uses.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Debug
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
```

Word checks (Claude, with the human's go-ahead): the test automation build and every script of DEVELOPMENT.md's
Word-check list; then the normal Release build and `-Expect Absent`.

## 9. Open questions

- (none)
