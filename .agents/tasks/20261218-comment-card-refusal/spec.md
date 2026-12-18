# Refuse conversion while a comment card is selected (issue #3)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261218-comment-card-refusal
- Branch: agents/comment-card-refusal

---

## 1. Objective

Running **LaTeX → Equation** while a new comment is being written (opened with New Comment, not yet posted) shows
"An unexpected error occurred during conversion." followed by Word's internal message about `TrackRevisions`
(GitHub issue #3). The same happens in a document whose editing is restricted to filling in forms, and in Read Mode.
Success: in these states the conversion is refused with a plain message, nothing in the document changes, and the
unposted comment's card stays open; every other conversion behaves as today.

## 2. Requirements

- R1: While a comment card is selected and Word's selection is in the main text (a new comment being written, input
  empty or not), the conversion shows the message `ConversionUnavailable` (3.1) and changes nothing.
- R2: In a document with restricted editing set to filling in forms, and in Read Mode, the conversion shows the same
  message and changes nothing.
- R3: In the states of R1 the add-in reads nothing from Word before deciding to refuse except `Selection.Range`, its
  `Duplicate`, and the range's `Start`, `End`, `StoryType` and `Document`; after refusing it reads nothing more. Other
  reads can close an unposted comment's card (docs/WORD-BEHAVIOR.md).
- R4: While a posted comment is edited or replied to (selection in the comments story), the existing message
  `ConversionInComment` is shown, as today.
- R5: Every other state converts or refuses exactly as today; in particular `Document.TrackRevisions` gives the same
  answers to the Original-view check and to the revision check.
- R6: A COM error other than Word error 4605 from that read is reported as today (unexpected error with its message).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API changes. One new UI string, in `UiStrings` (abstract property plus the Japanese and English overrides,
placed right after `ConversionInComment`):

| Key | Japanese | English |
|---|---|---|
| `ConversionUnavailable` | コメントの入力中、閲覧モード、または編集の制限で「フォームへの入力」が設定された文書では変換できません。 | Conversion is not available while a comment is being written, in Read Mode, or in a document whose editing is restricted to filling in forms. |

### 3.2 Behavioral contract

`LatexSelectionConverter.Convert`, in this order:

1. As today: `range = application.Selection.Range.Duplicate`, the `WriteConversionStart` log line, the comments-story
   refusal (`ConversionInComment`).
2. New, immediately after step 1 and before `ConversionTarget.TrimEndOfCellMark`: read `range.Document.TrackRevisions`
   once.
   - A `System.Runtime.InteropServices.COMException` whose `ErrorCode` is `unchecked((int)0x800A11FD)` (Word error
     4605, "method or property is not available because …"): write the debug log line
     `Refused: Word refuses TrackRevisions (error 4605)`, show `ConversionUnavailable` with `Messages.ShowError`, and
     return. Nothing else is read from Word afterwards (no rollback, no undo record: none was started).
   - Any other exception propagates to the existing `catch (Exception)` of `Convert`, which reports it as today.
3. The existing Original-view check uses the value read in step 2 instead of reading `TrackRevisions` again:
   `if (tracking && TrackedText.IsOriginalView(range))`.
4. Everything after is unchanged, including `RevisionRefusal`, which keeps its own read of `TrackRevisions` (it is
   reached only when step 2 succeeded).

- Exceptions: none new; step 2 catches only the COM error named above.
- Thread safety: unchanged (ribbon callback on Word's UI thread).
- The message names three states because error 4605 at this read is given for all three and its text is localized,
  so the add-in does not tell them apart (docs/WORD-BEHAVIOR.md, "Stories other than the main text").

### 3.3 Structure

- Files: `CorrectEqn/LatexSelectionConverter.cs`, `CorrectEqn/UiStrings.cs`, new `tools/Test-UnavailableDocuments.ps1`,
  `docs/DEVELOPMENT.md`, `README.md`, `README.ja.md`.
- `tools/Test-UnavailableDocuments.ps1`: like `tools/Test-CaretShapeAnchors.ps1`, it dot-sources
  `tools/ConversionHarness.ps1`, takes `-Configuration Debug|Release` (default Release) and `-Case <names>`, builds each
  case in a new document of the harness's Word, converts with `Invoke-Conversion`, prints one block per case (messages,
  story text before and after, `OMaths.Count`, `Revisions.Count`), prints a `FAIL` line for each deviation, ends with
  the count of failures, and exits 1 when there is any. Cases are listed in 7.
- `docs/DEVELOPMENT.md`: add the script's command line to the code block of "Story conversion checks" (after
  `Test-CaretShapeAnchors.ps1`), and a row to the tools table after the `tools/Test-CaretShapeAnchors.ps1` row:
  `| tools/Test-UnavailableDocuments.ps1 | Checks that conversion is refused in Read Mode and in documents restricted to filling in forms (see Story conversion checks) |`
  (with the path in backticks, like the other rows).
- README, "Usage" section, the sentence right after the list of stories where conversion works:
  - English: replace `Conversion is not available in comments.` with
    `Conversion is not available in comments, in Read Mode, or in documents whose editing is restricted to filling in forms.`
  - Japanese: replace `コメント内では変換できません。` with
    `コメント内、閲覧モード、および編集の制限で「フォームへの入力」が設定された文書では変換できません。`

## 4. Constraints

- Compatibility: .NET Framework 4.7.2 add-in; no change to `CorrectEqn.Core` or `CorrectEqn.Update`.
- Dependencies: none added.
- Do not modify: `tools/ConversionHarness.ps1`, the existing `tools/Test-*.ps1` scripts, `docs/WORD-BEHAVIOR.md`,
  `CorrectEqn.csproj` (no new add-in source file is needed; if one were, csproj items are one line each and the file has
  no final newline).
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes. Code comments and committed text in
  English.
- Design rules (docs/DEVELOPMENT.md):
  - Release builds contain no call to `DebugLog`; Debug builds contain the calls (`DebugLog.Write` is
    `[Conditional("DEBUG")]`; use it as the existing refusals do).
  - README wording: describe what users can do and what is limited, not how it works; one term per concept; both
    language versions say the same thing. The README text is fixed in 3.3.
  - Tools scripts that run Word: Word must not be running; the script starts its own hidden Word through the harness
    and closes it. Do not change global Word settings in that Word (no `Options.*`, no `ShowFieldCodes`); per-document
    and per-window settings (`Document.Protect`, `View.ReadingLayout`, `View.RevisionsFilter.View`,
    `Document.TrackRevisions`) are fine. Close every document without saving.
  - Script text is ASCII (Windows PowerShell 5.1 reads a BOM-less script as ANSI); write non-ASCII expectations as
    code points, as `ConversionHarness.ps1` does.
- Existing tests whose expectations change: none (the change is in the add-in, which the .NET tests do not cover).
  All Core and Update tests and the five existing Word scripts pass unchanged.

## 5. Non-goals

- Other kinds of restricted editing (tracked changes only, comments only, no changes) and Mark as Final: their
  behaviour is not changed here.
- The Labels window (`EquationLabelView.Show`) and the other ribbon commands: not changed.
- The paste feature on hold (task 20261218-paste-latex): not resumed here.
- No refactoring of `Convert` beyond the step and the reuse of the value in 3.2.

## 6. Implementation freedom

- Whether step 2 is inline in `Convert` or a private helper in `LatexSelectionConverter` (e.g. returning whether the
  conversion may go on and the value read), and its name.
- How the script builds its cases and formats its blocks, within 3.3.

## 7. Acceptance criteria

Automated cases are in `tools/Test-UnavailableDocuments.ps1` (Release build, Word closed). In each, the document holds
the single paragraph `see $x$ here` and `$x$` (characters 4–7) is selected before the state is set up, unless stated.
English UI strings are expected, as in the other scripts.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Plain`: no protection, Print Layout | No message; one inline equation `x`; text `see x here` (math italic `x`) | R5 | Automated |
| A2 | `FormsProtected`: `Document.Protect(2)` (`wdAllowOnlyFormFields`) after selecting | The messages shown (ignoring empty entries of `Invoke-Conversion`'s result) are exactly one, `CorrectEqn: ` followed by the English `ConversionUnavailable`; text still `see $x$ here`; `OMaths.Count` 0; `Revisions.Count` 0 | R2 | Automated |
| A3 | `ReadMode`: `ActiveWindow.View.ReadingLayout = $true` after selecting | Same as A2 | R2 | Automated |
| A4 | `TrackingOn`: `Document.TrackRevisions = $true` | No message; one inline equation; `Revisions.Count` greater than 0 (the story text then also holds the deleted `$x$`, as with the build of e8ce5a6) | R5 | Automated |
| A5 | `TrackingOnOriginal`: Track Changes on and `ActiveWindow.View.RevisionsFilter.View = 1` (Original) | One message, `CorrectEqn: ` followed by the English `RevisionsInOriginalView` (as with the build of e8ce5a6); text unchanged; `OMaths.Count` 0 | R5 | Automated |
| A6 | `CommentsProtected`: `Document.Protect(1)` (`wdAllowOnlyComments`) | One message starting with `CorrectEqn: An unexpected error occurred during conversion.` followed by Word's message (as with the build of e8ce5a6, where Word says the selection is protected); it does not contain `ConversionUnavailable`; text unchanged | R5, R6 | Automated |
| A7 | The five existing Word scripts (`Test-StoryConversions`, `Test-TrackedRevisions`, `Test-LabelAddition`, `Test-SidesetDialog`, `Test-CaretShapeAnchors`) | Pass unchanged; in particular the comment cases still give `ConversionInComment` | R4, R5 | Automated |
| A8 | Debug build: `tools/Test-DebugLog.ps1` for Release and Debug | Release has no `DebugLog` call; Debug has them | 4 | Automated |
| A9 | Human's Word (Japanese UI): a document with text; select a word, **New Comment**, leave the input empty, press **LaTeX → 数式** | The message `コメントの入力中、閲覧モード、または編集の制限で「フォームへの入力」が設定された文書では変換できません。` only; after OK the new comment's card is still on screen with its input empty, and the main text is unchanged | R1, R3 | Manual |
| A10 | As A9, with `abc` typed in the input, then press **LaTeX → 数式**; after OK post the comment | The same message; after OK the card still shows `abc`; posting it works and the comment appears with `abc` | R1, R3 | Manual |
| A11 | Cancel that new comment, type `$y$` in the main text, select it, press **LaTeX → 数式** | Converted to an inline equation, no message | R5 | Manual |
| A12 | Edit a posted comment with its pen button, press **LaTeX → 数式**; then write a reply and press it again | `コメント内では変換できません。` each time | R4 | Manual |
| A13 | Debug build, A9 once more, then read `%LOCALAPPDATA%\CorrectEqn\debug.log` | The conversion's entries are the start line and `Refused: Word refuses TrackRevisions (error 4605)`, nothing after it | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-UnavailableDocuments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-SidesetDialog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-CaretShapeAnchors.ps1 -Configuration Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
```

The `MSBuild` commands and the Word scripts are run by Claude (the add-in build needs the certificate store; the
scripts need Word, with Word closed). The last command registers the Release build again.

## 9. Open questions

- Q1 (decided 2026-12-18 by the human: the single message of 3.1): The message. The spec uses one new message naming the three states, because the add-in cannot tell them apart
  without further reads, and further reads may close the unposted comment's card. Alternatives: show
  `ConversionInComment` for error 4605 (wrong for forms and Read Mode), or probe whether `Document.ProtectionType` and
  `View.ReadingLayout` can be read safely while a new comment is open and give each state its own message.
