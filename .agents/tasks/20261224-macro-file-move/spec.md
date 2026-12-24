# Read the macro file from Conversion

- Status: Approved
- Task ID: 20261224-macro-file-move
- Branch: agents/macro-file-move

---

## 1. Objective

`CorrectEqn/Commands/MacroFile.cs` holds both the ribbon command that opens the macro file in Notepad (`Edit`) and the
reading of the file (`TryLoad`). Conversion reads it (`LatexSelectionConverter`), so Conversion depends on Commands
while Commands depends on Conversion. This task moves the reading to Conversion and keeps the command in Commands, so
that `CorrectEqn.Conversion` no longer uses `CorrectEqn.Commands` (item 3 of the 2026-12-24 refactoring review, first
half). Nothing observable changes.

## 2. Requirements

- R1: No file of `CorrectEqn/Conversion/` uses the namespace `CorrectEqn.Commands`.
- R2: Reading the macro file (path, messages, logs, return values) and opening it from the ribbon behave exactly as
  today.
- R3: The unused `TryLoadQuietly` (no caller since 67a036d) is removed with the move.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public API (the add-in has none). Internal types after the change:

```csharp
namespace CorrectEqn.Conversion;

// The per-user macro definition file (spec 20261209-user-macros).
internal static class MacroFile
{
    internal static string FilePath { get; }   // %APPDATA%\CorrectEqn\macros.tex, as today
    // Reads the definitions; a missing file means no macros. Shows the error and returns false when the file cannot be used.
    internal static bool TryLoad(out LatexMacros macros);
}
```

```csharp
namespace CorrectEqn.Commands;

// Opens the macro file in Notepad (ribbon: Macros).
internal static class MacroFileCommand
{
    internal static void Edit();   // the body of today's MacroFile.Edit, using MacroFile.FilePath
}
```

### 3.2 Behavioral contract

- `MacroFile.TryLoad` is today's private `TryLoad(out macros, showErrors: true)`, with the `showErrors` parameter
  and its branches removed (every caller shows errors): the same catch clauses in the same order, the same
  `DebugLog.Exception` calls, the same messages (`MacroErrorAtLine` with line, path and `LatexErrorText.ErrorContext`;
  `MacroCannotRead` with the exception message and path), the same return values (true for a missing file or
  directory, false after a shown error).
- `MacroFileCommand.Edit` is today's `MacroFile.Edit` unchanged apart from reading `MacroFile.FilePath`: it creates the
  folder, writes `UiStrings.Current.MacroTemplate` (UTF-8 without BOM) when the file does not exist, starts
  `notepad.exe "<path>"`, and on any exception logs it and shows `MacroCannotOpen` with the exception message.
- Callers: `LatexSelectionConverter` (two calls) and `LatexEditorCommand` call `MacroFile.TryLoad` as today;
  `ThisAddIn` passes `MacroFileCommand.Edit` to `LatexRibbon` in place of `MacroFile.Edit`.
- Thread safety, exceptions: unchanged (UI thread only; `TryLoad` lets unexpected exceptions through as today).

### 3.3 Structure

- New file `CorrectEqn/Conversion/MacroFile.cs` (namespace `CorrectEqn.Conversion`) and
  `CorrectEqn/Commands/MacroFileCommand.cs` (namespace `CorrectEqn.Commands`); `CorrectEqn/Commands/MacroFile.cs` is
  removed. The content moves as written above (Codex does no Git writes; Claude's commit records the move).
- `CorrectEqn/CorrectEqn.csproj` (legacy VSTO format: one-line items, no final newline): replace
  `<Compile Include="Commands\MacroFile.cs" />` with `<Compile Include="Conversion\MacroFile.cs" />` and add
  `<Compile Include="Commands\MacroFileCommand.cs" />` next to it, each on its own line; leave every other line and the
  missing final newline as they are.
- `LatexSelectionConverter.cs`: drop `using CorrectEqn.Commands;` (no other Commands type is used there).
- `ThisAddIn.cs`: `MacroFile.Edit` → `MacroFileCommand.Edit`; add `using CorrectEqn.Conversion;` only if the file does
  not already have it (it already does).
- `docs/DEVELOPMENT.md`, folder table: `CorrectEqn/Conversion/` becomes "Converting and inserting into the document,
  and reading the macro file"; `CorrectEqn/Commands/` keeps "…: editor, help, update, macro file" (the command that
  opens it). No file-table row is added (`MacroFile.cs` has none today). README and user guides: no change.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2 add-in; no new references or packages.
- Conventions: `.editorconfig`, analyzers and `-warnaserror`; English comments; keep today's comments of the moved
  members.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge stays in Core (the add-in only calls `LatexMacros.Parse`); the
  add-in csproj keeps the legacy one-line item format.
- Existing tests whose expectations change: none. No automated test reads `macros.tex`
  (`Test-EditorConditions.ps1` passes explicit conditions), so the file paths are covered by the manual cases below.

## 5. Non-goals

- The Editor ↔ Conversion dependency (`LastEditorInsertion` called from `ConvertOrPaste`), fixed by
  20261224-editor-source-restore §3.2: a separate task.
- UI → Commands (`LatexRibbon`) and the test-only Diagnostics → Conversion dependency.
- Any change to the macro file's location, template, messages or when it is read.

## 6. Implementation freedom

- Order of members within the two files.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `grep -rn "CorrectEqn.Commands" CorrectEqn/Conversion` | no line | R1 | Automated (review) |
| A2 | `grep -rn "TryLoadQuietly\|showErrors" CorrectEqn` | no line | R3 | Automated (review) |
| A3 | Review of the two new files against today's `Commands/MacroFile.cs` (main, c146fa4) | the same statements, catch order, messages and logs as 3.2; only `showErrors` removed | R2 | Review |
| A4 | All Word checks of DEVELOPMENT.md | pass with today's counts | R2 | Automated (validation) |
| M1 | Manual, below | — | R2 | Manual |
| M2 | Manual, below | — | R2 | Manual |
| M3 | Manual, below | — | R2 | Manual |
| M4 | Manual, below | — | R2 | Manual |

**Manual cases.** Each uses the task's Release build installed (registered) for Word, and the Japanese UI. "The
macro file" is `%APPDATA%\CorrectEqn\macros.tex`.

**Common start (every case):** close Word. In Explorer, open `%APPDATA%\CorrectEqn`. If `macros.tex.bak` already
exists there, stop: do not run the case, and report it (a backup from an earlier run is never overwritten or
deleted). Otherwise, if `macros.tex` exists, rename it to `macros.tex.bak`. **Common end (every case):** close Notepad and Word without saving; delete `macros.tex` from
`%APPDATA%\CorrectEqn`; if `macros.tex.bak` exists, rename it back to `macros.tex`.

- **M1 (opening a missing file):** with no `macros.tex`, start Word with a blank document. On the Insert tab, click
  「LaTeX」→「マクロ定義」. Expected: Notepad opens `macros.tex`, whose first line is
  `% CorrectEqn のマクロ定義ファイルです。`; the file now exists in `%APPDATA%\CorrectEqn`; no message box appears.
  Then, in that Notepad window, press Ctrl+End and Enter, type `\newcommand{\R}{\mathbb{R}}`, and press Ctrl+S. Click in the
  Word document, type `$\R$`, select it (Ctrl+A), and on the Insert tab click 「LaTeX」→「数式」. Expected: no message
  box appears; the document holds one inline equation showing a double-struck R (ℝ), and the text `$\R$` is gone.
- **M2 (convert with an error on line 2):** in Notepad, create `%APPDATA%\CorrectEqn\macros.tex` (UTF-8) with exactly
  two lines, `\newcommand{\R}{\mathbb{R}}` and `\foo`, and save. Start Word with a blank document, type `$x$`, select
  it (Ctrl+A), and on the Insert tab click 「LaTeX」→「数式」. Expected: an error message box whose first line is
  `マクロ定義ファイルの 2 行目に誤りがあります。` and whose second line is the full path of `macros.tex`; after OK, the
  document still contains the text `$x$` and no equation.
- **M3 (paste with an error on line 2):** create the same two-line `macros.tex` as in M2 (`\newcommand{\R}{\mathbb{R}}`
  and `\foo`, UTF-8, saved). Open a new Notepad window (Notepad's File → New window), type `x` in it,
  press Ctrl+A and Ctrl+C there, and close that window without saving. Start Word with a blank document. Click in the
  document, and on the Insert tab click 「LaTeX」→「LaTeX を貼り付け」. Expected: the
  same message box as M2 (first line `マクロ定義ファイルの 2 行目に誤りがあります。`, second line the path); after OK, the
  document is empty.
- **M4 (editor with an error on line 2):** create the same two-line `macros.tex` as in M2. Start Word with a blank
  document. On the Insert tab click 「LaTeX」→「LaTeX エディタ」. Expected: the same message box as M2; after OK, no
  editor window is open.

M1's result was taken from `EquationSource.Read("$\R$", …)` with `LatexMacros.Parse` of a comment line and
`\newcommand{\R}{\mathbb{R}}` on the current Core (c146fa4 build): kind `Equation`, one run `R` with
`m:scr` `double-struck`; without the macro the same text is `UnsupportedCommand`. The line number 2 was taken from `LatexMacros.Parse` of these two lines on the current Core (c146fa4 build:
`InvalidMacroDefinition` at position 28, which is on line 2); the template's first line is today's `MacroTemplate`.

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
```

Word checks (Claude, with the human's go-ahead): the test automation build and every script of DEVELOPMENT.md's
Word-check list; then the normal Release build and `-Expect Absent`. Manual cases M1–M4 by the human.

## 9. Open questions

- (none)
