# Folders and namespaces by area

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261220-folder-layout
- Branch: agents/folder-layout

---

## 1. Objective

Every project keeps all its source files in one flat folder (Core 30, add-in 19 plus generated files, Core tests 46).
Group them into folders by area, with namespaces that follow the folders as `.editorconfig` already asks
(`dotnet_style_namespace_match_folder = true`). Success: the files are found by area, nothing behaves differently,
and every test, check script and document still finds what it names.

## 2. Requirements

- R1: The files of `CorrectEqn.Core`, `CorrectEqn` and `CorrectEqn.Core.Tests` are in the folders of 3.1–3.3.
- R2: Each moved file's namespace is its project's root namespace plus its folder path.
- R3: No behaviour changes: the same types, members, accessibility and code; only the namespace line and `using`
  directives of C# files change, plus the paths and type names that scripts, project files and documents use.
- R4: Every test still runs (the same number of tests as before), and every check script that names a moved type
  or reads moved files still works.
- R5: `docs/DEVELOPMENT.md` lists the new paths and states the folder rule.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 CorrectEqn.Core

The grouping follows what refers to what: the entry points and types the add-in and every stage use stay at the
root; each folder is one stage or one feature.

| Folder (namespace `CorrectEqn.Core…`) | Files | Area |
|---|---|---|
| (root) `CorrectEqn.Core` | `LatexInput.cs`, `EquationSource.cs`, `OmmlConverter.cs`, `ApproximateConversion.cs`, `OpenXmlNamespaces.cs` | Entry points and shared types: `MathMode`, `LatexConversionException`, `LatexErrorKind`, `LatexInput`, reading a text as an insertion does, conversion, approximation, OMML namespaces |
| `Latex/` `.Latex` | `LatexLexer.cs`, `LatexSymbols.cs`, `LatexMacros.cs`, `LatexColor.cs`, `LatexApproximations.cs`, `ArraySpecification.cs`, `LatexMathLocator.cs` | LaTeX knowledge: tokens, command tables, macros, colors, approximation table, `array` column specifications, locating delimited math in text |
| `Parsing/` `.Parsing` | `LatexParser.cs` and its eight `LatexParser.*.cs` parts, `OmmlNesting.cs` | The parser that produces OMML, with its nesting limits |
| `Writing/` `.Writing` | `OmmlLatexWriter.cs`, `.Layout.cs`, `.Numbering.cs`, `.Structures.cs` | Writing an equation back as LaTeX |
| `Numbering/` `.Numbering` | `EquationFieldCodes.cs`, `EquationReference.cs` | Equation number field codes, labels and references |
| `Editor/` `.Editor` | `BraceCompletion.cs`, `EditorIndent.cs` | Editing rules of the LaTeX editor |

### 3.2 CorrectEqn (add-in)

| Folder (namespace `CorrectEqn…`) | Files | Area |
|---|---|---|
| (root) `CorrectEqn` | `ThisAddIn.cs`, `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/`, `Resources/` | Generated or entry files; not moved |
| `Conversion/` `.Conversion` | `LatexSelectionConverter.cs`, `ConversionTarget.cs`, `InsertionState.cs`, `TrackedText.cs`, `LatexOrigin.cs`, `LatexErrorText.cs` | Converting and inserting into the document |
| `Commands/` `.Commands` | `LatexEditorCommand.cs`, `HelpCommand.cs`, `UpdateCommand.cs`, `MacroFile.cs` | The ribbon commands other than conversion and labels |
| `Numbering/` `.Numbering` | `EquationFields.cs`, `EquationLabelView.cs` | Equation fields, the Labels window |
| `UI/` `.UI` | `LatexRibbon.cs`, `Messages.cs`, `UiStrings.cs`, `WordDialog.cs`, `AppIcon.cs` | Ribbon, message boxes, strings, windows over Word, the icon |
| `Diagnostics/` `.Diagnostics` | `DebugLog.cs`, `TestAutomation.cs` | Debug log and the test automation entry |

- The embedded resource names stay as they are (`CorrectEqn.Resources.CorrectEqn.ico`): `Resources/` is not moved.
- `LatexRibbon` stays `[ComVisible(true)]` and public; Office reaches it through `ThisAddIn`, not by name.
- The `Compile` items of `CorrectEqn.csproj` get the folder paths (one-line items, as Visual Studio writes them).

### 3.3 CorrectEqn.Core.Tests

Tests of one Core component mirror its folder; tests that go through `OmmlConverter` are grouped by topic under
`Conversion/`. Namespaces are `CorrectEqn.Core.Tests` plus the folder path.

| Folder | Files |
|---|---|
| `Latex/` | `ArraySpecificationTests`, `LatexLexerTests`, `LatexMathLocatorTests`, `MathClassTests` |
| `Numbering/` | `BookmarkNameReferenceTests`, `EquationReferenceTests` |
| `Editor/` | `BraceCompletionTests`, `EditorIndentTests` |
| `Writing/` | `OmmlLatexWriterTests` |
| `Documentation/` | `DocumentLinksTests`, `ReferenceConsistencyTests` |
| `Conversion/` | `ConversionTests`, `CoverageTests`, `ParserGrammarTests`, `NestingLimitTests`, `ParagraphPackageTests`, `TableCellPackageTests`, `EquationSourceTests`, `ApproximateConversionTests`, `AutoBraceTests` |
| `Conversion/Symbols/` | `AmsSymbolTests`, `LatexSymbolTests`, `ExactCommandTests`, `LeafCommandTests`, `ExtensibleArrowTests`, `BoxedCancelNotTests`, `NullDelimiterTests`, `SidesetTests` |
| `Conversion/Spacing/` | `ExplicitSpacingTests`, `MathClassSpacingTests`, `PunctuationSpacingTests`, `FunctionOperandTests`, `NaryOperandTests`, `LimitFunctionTests` |
| `Conversion/Styles/` | `CfracStyleTests`, `StyleOperatorScopeTests`, `StyleSwitchTests`, `NestedFractionTests`, `ColorConversionTests` |
| `Conversion/Environments/` | `ArrayEnvironmentTests`, `EnvironmentOptionTests`, `MultlineApproximationTests` |
| `Conversion/Macros/` | `MacroTests`, `MacroExpansionTests`, `MacroDefinitionErrorTests`, `OptionalMacroArgumentTests` |

Tests that read repository files find the root by walking up to `CorrectEqn.slnx` (or the file itself); the deeper
folders do not change that.

### 3.4 Not moved

- `CorrectEqn.Update` (8 files) and `CorrectEqn.Update.Tests` (3 files): small enough to stay flat.
- `Compatibility/`, `tools/`, `docs/`.

### 3.5 Scripts and documents that name moved things

| File | Change |
|---|---|
| `tools/Compare-ConversionOutputs.ps1` | Reads the string literals of `CorrectEqn.Core.Tests` recursively (`-Recurse`; its comment says so). It finds `LatexMacros` by its type name in the loaded assembly, in either namespace, so that a baseline built from `main` (`CorrectEqn.Core.LatexMacros`) and a candidate from this branch (`CorrectEqn.Core.Latex.LatexMacros`) can be compared |
| `tools/Measure-BookmarkNames.ps1` | `CorrectEqn.Core.Numbering.EquationLabels` |
| `tools/ConversionHarness.ps1` | `CorrectEqn.Conversion.LatexSelectionConverter` |
| `tools/Test-DebugLog.ps1` | `CorrectEqn.Diagnostics.DebugLog` |
| `tools/Test-LabelAddition.ps1` | `CorrectEqn.Numbering.EquationLabelView` |
| `tools/Test-SidesetDialog.ps1`, `tools/Test-TestAutomation.ps1` | `CorrectEqn.UI.UiStrings`, `CorrectEqn.Diagnostics.TestAutomation`, `CorrectEqn.Diagnostics.ITestAutomation` |
| any other script or `tools/HarnessSnapshots.cs` | Whatever a full search for the moved type names finds |
| `docs/DEVELOPMENT.md` | "Project layout": the file table with the new paths, and a rule: a new file goes into the folder of its area, its namespace follows the folder, and a new area gets a folder only when it has at least two files |
| `docs/OMML-COVERAGE.md` | `CorrectEqn.Core/Parsing/LatexParser.cs`, `CorrectEqn.Core/OmmlConverter.cs` |

Specs and notes of earlier tasks under `.agents/tasks/` keep their old paths (history).

## 4. Constraints

- Move files with `git mv` so history follows them.
- In C# files, change only the `namespace` line and `using` directives. No renames, no member or accessibility
  changes, no reformatting. Fully qualified names in code are not introduced; use `using` directives.
- `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*` and the signing settings of `CorrectEqn.csproj`
  are not edited (DEVELOPMENT.md: do not edit generated files).
- `CorrectEqn.csproj` is a legacy VSTO project: change only the `Include` paths of the moved `Compile` items, one line
  each, and keep the file without a final newline.
- Keep each file's encoding, BOM and line endings.
- `dotnet format --severity info` passes (no unused or missing `using`s).
- Existing tests whose expectations change: none. Only namespaces of the test classes change; every test passes
  unchanged, and the counts stay 4122 (Core) and 77 (Update).

## 5. Non-goals

- Splitting files or types (e.g. moving `MathMode` out of `LatexInput.cs`), renaming types, changing visibility.
- Reorganizing `CorrectEqn.Update`, `tools/` or `docs/`.
- Editing `CLAUDE.md`, `AGENTS.md`, the spec template, or earlier task files.

## 6. Implementation freedom

- The order of `using` directives (as `dotnet format` sorts them).
- How the namespace and folder checks of A2–A3 are scripted.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Format, Release build with `-warnaserror`, Core and Update tests | All pass; 4122 Core tests and 77 Update tests, as before | R3, R4 | Automated |
| A2 | Every `.cs` file of the three projects (except `Properties/` and the designer file) | Its namespace is the project's root namespace plus its folder path; every file is in the folder 3.1–3.3 give | R1, R2 | Automated (script) |
| A3 | `git diff -M main` of the moved C# files, ignoring `namespace` and `using` lines | No other changed line; every file is reported as a rename | R3 | Automated (script) |
| A4 | A search of the repository (outside `.agents/tasks/`, `bin/`, `obj/`) for the old type names `CorrectEqn.<Type>` / `CorrectEqn.Core.<Type>` of moved types and for the old file paths | No hit | R4, R5 | Automated (script) |
| A5 | `Test-TestAutomation.ps1 -Expect Absent` (Release), `Test-DebugLog.ps1` (Release and Debug), `Test-WindowIcon.ps1`, `Test-ConversionHarness.ps1`; `Compare-ConversionOutputs.ps1` with a baseline `CorrectEqn.Core.dll` built from `main` and the candidate from this branch | The checks pass; the comparison reports no differing case and reads the same number of inputs from the tests as on `main` | R3, R4 | Automated |
| A6 | Build with `EnableTestAutomation=true`; `Test-TestAutomation.ps1 -Expect Present`; the Word checks of DEVELOPMENT "Story conversion checks" (hidden Word, after the human has closed Word) | Pass | R4 | Automated (Word) |
| A7 | Manual, see below | As below | R3 | Manual |

A7, starting from scratch: close Word. Build the add-in normally (Release, without test automation) and start Word
with a new blank document (Office in Japanese).
1. The **挿入** tab shows the LaTeX group with all its buttons.
2. Type `$x^2$`, select it, press **LaTeX → 数式**: it becomes an equation.
3. With the caret in that equation, press **LaTeX エディタ**: the editor opens with `x^{2}` (arguments are always braced, spec 20261220-edit-equation) and the CorrectEqn icon.
   Press Esc.
4. Press **マクロ定義**: Notepad opens `macros.tex`. Close Notepad.

Expected: every step behaves as described, and no error message appears.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A2–A5 (scripts), A6 after the human closes Word (and the normal Release build again afterwards), A7 by the human.

## 9. Open questions

- (none)
