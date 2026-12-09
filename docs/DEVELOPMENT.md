# CorrectEqn developer guide

## Prerequisites

- Windows with Word 2013 or later (desktop) for running the add-in.
- Visual Studio 2026 with the *Office/SharePoint development* workload (VSTO tooling, MSBuild).
- .NET SDK for `dotnet format` and `dotnet test`.

## Building

- The add-in manifest must be signed. Create a certificate in the CorrectEqn project's **Properties → Signing**
  (a test certificate is enough for local use). Certificate files (`*.pfx`) are ignored by Git and must not be committed.
- Building the solution registers the add-in for the current user (HKCU), so Word loads it at its next start.

```sh
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
```

Use the MSBuild installed with Visual Studio
(`C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe`), which has the VSTO build
targets.

## Validation

Run these before committing; all must pass.

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

The tests cover `CorrectEqn.Core` only. Behavior inside Word (insertion, undo, paragraph handling, equation numbers,
rendering) is checked by hand in Word; the manual checks of each task are listed in its spec under `.agents/tasks/`.

## Project layout

| Project | Contents |
|---|---|
| `CorrectEqn.Core` | LaTeX parser and OMML generator. SDK-style, `net472`, nullable enabled. |
| `CorrectEqn.Core.Tests` | xUnit tests for the converter. SDK-style, `net472`, nullable enabled. |
| `CorrectEqn` | VSTO Word add-in (.NET Framework 4.7.2): ribbon button, selection handling, insertion, undo, equation-number update. |

| File | Role |
|---|---|
| `CorrectEqn.Core/LatexInput.cs` | Public types and `LatexInputReader` (delimiters, inline/display decision) |
| `CorrectEqn.Core/LatexParser.cs` | Recursive-descent parser that produces OMML elements |
| `CorrectEqn.Core/LatexSymbols.cs` | Lookup tables of supported commands, symbols and environments |
| `CorrectEqn.Core/OmmlConverter.cs` | `OmmlConverter`, OMML helpers, `FlatOpcPackage` for `Range.InsertXML` |
| `CorrectEqn/LatexRibbon.cs` | Ribbon XML and button callback |
| `CorrectEqn/LatexSelectionConverter.cs` | Reads the selection, inserts the result, undo record, field update, error messages |
| `CorrectEqn/ThisAddIn.cs` | Add-in entry point; returns the ribbon |

## Design rules

- `CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in only
  handles the selection, insertion, undo, field update, and messages.
- The add-in writes nothing to the document except the converted equation (and updates `SEQ Equation` field results).
- No third-party LaTeX/MathML libraries, pandoc, Office's MML2OMML.XSL, or Word's built-in LaTeX build-up.
  Core depends only on the BCL; tests use xUnit only.
- Code and comments are in English. Japanese is used only in user-facing strings (messages, ribbon labels), which
  live in the add-in, not in Core.
- In lookup tables, write characters that cannot be told apart by eye (combining marks, look-alikes of other entries
  or of ASCII) as `\uXXXX` escapes with the Unicode name in a trailing comment.
- Do not edit generated files: `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`, and the signing
  settings in `CorrectEqn.csproj`.
- Check OMML output by rendering it in a working Word installation, compared with what Word itself produces for the
  same construct. Valid OMML is not always laid out as expected.

## Workflow

Development follows `CLAUDE.md` (design and review) and `AGENTS.md` (implementation). Specs and task records are in
`.agents/tasks/`.
