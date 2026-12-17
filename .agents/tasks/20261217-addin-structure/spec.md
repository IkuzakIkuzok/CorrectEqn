# Split the add-in's conversion code by responsibility

- Status: Approved
- Task ID: 20261217-addin-structure
- Branch: agents/addin-structure

---

## 1. Objective

`CorrectEqn/LatexSelectionConverter.cs` (806 lines) holds six responsibilities: finding the target, reading text
without tracked deletions, refusal checks, insertion, equation fields and user messages. Other classes call it only to
show errors (`MacroFile`, `HelpCommand`, `EquationLabelView`). Constants are written more than once: the equation
number field code in three places across Core and the add-in, and the OMML / WordprocessingML namespace URIs in three
places in the add-in. Message boxes are shown in three different ways.
Success: each responsibility has its own file, each constant is defined once, all message boxes go through one
class, and the add-in behaves exactly as before.

## 2. Requirements

- R1 (no behavior change): every conversion, refusal, message text, message box caption, button set and icon, undo
  record, caret placement and debug-log call is the same as before the change. The only changes are where code lives
  and the names of private / internal members.
- R2 (one place per responsibility): the add-in's conversion code is split into the files of 3.3. Each file holds only
  the responsibility named there.
- R3 (one definition per constant):
  - the equation number field code ` SEQ Equation \* ARABIC ` is defined once, in Core, and used by the parser,
    the converter's field update and the Labels window;
  - the OMML and WordprocessingML namespace URIs are defined once, in Core, and used by Core's `Omml` helpers and by
    the add-in;
  - the REF field code parts (` REF ` and ` \h \* CHARFORMAT `) are defined once, in the add-in's `EquationFields`.
- R4 (one way to show messages): every `MessageBox.Show` call of the add-in is in `Messages`. The caption `CorrectEqn` is
  written once there. Callers that showed the unexpected-error text followed by the exception's message use one helper
  for that text.
- R5 (accurate comment): the comment of `InsertionState.ParagraphCount` states what the value is: Word's paragraph
  count minus the paragraph marks inside left-out revisions. In Simple and No Markup Word's count already leaves
  deleted marks out, so the value is meaningful only as the difference between two calls in the same view, which is
  how it is used. The code is unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

Core (`CorrectEqn.Core`), new public members:

```csharp
// The XML namespaces of Office Open XML used in converted output and read back by the add-in.
public static class OpenXmlNamespaces
{
    public static readonly XNamespace Math;            // "http://schemas.openxmlformats.org/officeDocument/2006/math"
    public static readonly XNamespace WordprocessingML; // "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
}

// Field codes written by the converter.
public static class EquationFieldCodes
{
    public const string Sequence = @" SEQ Equation \* ARABIC ";
}
```

- `Omml.M` and `Omml.W` stay (internal) and are initialized from `OpenXmlNamespaces`; their uses in Core are unchanged.
- The parser's `instrText` for the equation number uses `EquationFieldCodes.Sequence`.

Add-in (`CorrectEqn`), all `internal`:

```csharp
internal static class Messages
{
    internal const string Caption = "CorrectEqn";
    internal static void ShowError(string message);                        // OK, Error icon, caption Caption
    internal static void ShowInformation(string message);                  // OK, Information icon, caption Caption
    internal static bool Ask(string message);                              // Yes/No, Question icon, caption Caption; true for Yes
    internal static void Show(IWin32Window owner, string message, string caption, MessageBoxIcon icon); // OK, owned
    internal static string Unexpected(Exception exception);                // UiStrings.Current.UnexpectedError + "\n" + exception.Message
}
```

- `LatexSelectionConverter.Convert(Word.Application)` keeps its name, signature (`internal static void`) and type
  name: `tools/ConversionHarness.ps1` calls it by reflection.
- `EquationLabelView.ReadRows` and `EquationLabelView.AddLabel` keep their names and signatures:
  `tools/Test-LabelAddition.ps1` calls them by reflection. `UiStrings` (with its nested `Japanese` type, its `current`
  field and its properties) is unchanged: `tools/Test-SidesetDialog.ps1` reads it by reflection.

### 3.2 Behavioral contract

- Every message keeps its exact text, including the line separator it used before: `UpdateCommand` joins with
  `Environment.NewLine`, the other callers with `"\n"`. `Messages.Unexpected` is used only where the text was
  `UnexpectedError + "\n" + exception.Message`.
- `UpdateCommand.Show(message, icon)` becomes calls to `Messages.ShowError` / `Messages.ShowInformation` with the same
  icon; its update question uses `Messages.Ask`.
- The Labels window's message boxes keep their owner and their caption (`LabelsWindowTitle`, or the dialog's own
  title) through `Messages.Show(owner, …)`.
- Exceptions, null handling and threading are as before. No new exception is thrown.

### 3.3 Structure

New and changed files in `CorrectEqn/` (namespace `CorrectEqn`):

| File | Holds |
|---|---|
| `LatexSelectionConverter.cs` | `Convert` (the order of steps and refusals), `RevisionRefusal`, `ReadEquation`, `IsDisplay`, `HasAutomaticNumber`, `ReportInsertionFailure`, `CloseRecord` |
| `TrackedText.cs` | Reading without left-out text: `LeftOut`, `IsOriginalView`, `Slice`, `FinalPieces`, `FinalText`, `FinalParagraphs` |
| `ConversionTarget.cs` | Finding and checking the target: `FindMathAtCaret`, `IsPlainText`, `TrimEndOfCellMark`, `IsInsideOneCell`, `CellAt`, `CoversWholeParagraphs` |
| `InsertionState.cs` | The former nested `InsertionState`, as a top-level `internal sealed class` |
| `EquationFields.cs` | `UpdateEquationNumbers`, `ReferenceCode`, `IsReferenceCode`, `IsEquationSequence(Word.Field)` (type `wdFieldSequence` and code `EquationFieldCodes.Sequence`), the REF code parts |
| `LatexErrorText.cs` | `Describe(LatexConversionException, string)`, `ErrorContext(string, int)`, and the approximation question text built by `ConfirmApproximation` (which then calls `Messages.Ask`) |
| `Messages.cs` | 3.1 |

- `CellAt` is used by both `ConversionTarget` and `InsertionState`; it lives in `ConversionTarget` and is `internal`.
- Callers change only their references: `MacroFile`, `HelpCommand`, `EquationLabelView` and `UpdateCommand` call
  `Messages` and `LatexErrorText` instead of `LatexSelectionConverter` and `MessageBox`.
- `EquationLabelView.ReadRows` uses `EquationFields.IsEquationSequence` instead of its own type and code check.
- The add-in's local `XNamespace` declarations (`IsDisplay`, `HasAutomaticNumber`, `IsPlainText`) use
  `OpenXmlNamespaces`.
- `docs/DEVELOPMENT.md`, table "File": replace the row of `CorrectEqn/LatexSelectionConverter.cs` with one row per
  file of the table above, using its "Holds" text in short form, and add `CorrectEqn/Messages.cs`. No other
  documentation changes. README unchanged.

## 4. Constraints

- Compatibility: no change visible to users or to the documents the add-in writes. .NET Framework 4.7.2 / `net472`.
- Dependencies: none added.
- Do not modify: `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`, signing settings in
  `CorrectEqn.csproj` (docs/DEVELOPMENT.md, Design rules). `UiStrings.cs` text unchanged. Core's parser logic unchanged
  beyond using the new constants. No test expectation changes.
- Conventions: `.editorconfig` and analyzers; `dotnet format` must report no change. The add-in project is not
  SDK-style: add each new file to `CorrectEqn.csproj` as a `Compile` item.
- Design rules from docs/DEVELOPMENT.md that apply:
  - `CorrectEqn.Core` must not reference Office or VSTO assemblies; the new Core types use only `System.Xml.Linq`.
  - All LaTeX knowledge lives in Core; the add-in handles the selection, insertion, undo, field update and messages.
  - The add-in updates only main-text `wdFieldSequence` fields with code exactly ` SEQ Equation \* ARABIC ` inside
    math zones, then `wdFieldRef` fields in every story with code exactly ` REF <name> \h \* CHARFORMAT ` whose name
    `EquationLabels.LabelOf` recognizes (unchanged by this task).
  - Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts come from the
    converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`); keep every such call as it is.
  - Code and comments in English; user-facing strings stay in the add-in's string table.
- Debug log: every `DebugLog` call keeps its message and its place in the order of steps;
  `tools/Test-DebugLog.ps1` must pass for both configurations.
- Existing tests whose expectations change: none; all Core and Update tests pass unchanged.

## 5. Non-goals

- No change to the algorithms, the order of COM calls, or the conditions of any check, even where they could be faster
  (the cost of `FinalPieces` on documents with many revisions is a separate question).
- No split of `LatexParser.cs` (a separate task: partial classes by feature).
- No change to `EquationLabelView.ReadRows`'s structure beyond the field check, and none to its dialogs' layout code.
- No change to the `tools/` scripts (the duplicated Flat OPC builders stay).
- No change to the label check that ignores `TryGetBookmarkName`'s result (`LatexSelectionConverter.cs:104`).
- No new abstraction layers (interfaces, dependency injection) and no renaming of public Core members.

## 6. Implementation freedom

- Names of private members and of local functions; whether a moved method stays private to its new class or becomes
  internal, when only one other class uses it.
- Order of members within each new file.
- Whether `Slice` / `StoryRange` / `Select` share one helper, as long as each call keeps its story (`Duplicate` +
  `SetRange` on the same range).

## 7. Acceptance criteria

The add-in has no automated test project; A1–A3 are checked by Claude, A4–A6 by the existing scripts in a hidden Word.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `rg -n "schemas.openxmlformats.org/(officeDocument/2006/math\|wordprocessingml/2006/main)" CorrectEqn CorrectEqn.Core --glob "*.cs"` | Exactly one hit for each URI, both in Core's `OpenXmlNamespaces` | R3 | Automated (Claude) |
| A2 | `rg -n "SEQ Equation" CorrectEqn CorrectEqn.Core --glob "*.cs"` and `rg -n "MessageBox\.Show\|\"CorrectEqn\"" CorrectEqn --glob "*.cs"` | `SEQ Equation` once, in `EquationFieldCodes`; `MessageBox.Show` only in `Messages.cs`; the string literal `"CorrectEqn"` only as `Messages.Caption`, apart from the folder names in `DebugLog.cs` and `MacroFile.cs` and the window titles in `UiStrings.cs`, which stay | R3, R4 | Automated (Claude) |
| A3 | Review of the diff | Each moved method's body is unchanged apart from references to its new class and to the shared constants; `ParagraphCount`'s comment as R5; every message call keeps text, caption, buttons and icon | R1, R2, R5 | Code review (Claude) |
| A4 | `dotnet format`, MSBuild Release and Debug with `-warnaserror`, Core and Update tests, `tools/Test-DebugLog.ps1` both configurations | All pass; test counts as before (Core 3064, Update 70) | R1 | Automated |
| A5 | `tools/Test-StoryConversions.ps1`, `tools/Test-TrackedRevisions.ps1`, `tools/Test-LabelAddition.ps1`, `tools/Test-SidesetDialog.ps1`, `tools/Test-CaretShapeAnchors.ps1`, Release | All pass unchanged (Story 300 cases, Tracked 148 combinations) | R1 | Automated (script, Claude after Word is closed) |
| A6 | Core test: the parser's equation number field code | `ConversionTests` line 383 compares with `EquationFieldCodes.Sequence`'s literal value as before (the literal stays in the test, so a changed constant fails it) | R3 | Automated |
| M1 | Word UI, Debug build: convert `$a+\foo$` (error), Insert → LaTeX → Check for Updates, the Labels window with no equation at the caret | The same messages, captions and icons as in the release 1.12.0 | R1, R4 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
```

Word checks (Claude, with Word closed; after the solution build of the same configuration):

```sh
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-SidesetDialog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-CaretShapeAnchors.ps1 -Configuration Release
```

## 9. Open questions

- None.
