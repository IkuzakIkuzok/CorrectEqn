# Read LaTeX text in one place in Core

- Status: Approved
- Task ID: 20261224-latex-reading-unify
- Branch: agents/latex-reading-unify

---

## 1. Objective

Two Core readers of user text hold the same rules separately: `EquationSource.Read` (insertion and the editor's live
check) and `StructureReader` (structure mode of the editor's find and replace).
- Both normalise line breaks and tabs and read the delimiters (`LatexInputReader.Read`); `StructureReader.ReadText`
  does both again on the text `EquationSource.Read` has just read.
- Both try strict conversion, then approximate conversion unless the strict error is `NestingLimit`
  (`EquationSource.Read` and `StructureReader.TryRead`).
If one copy changes, structure mode and insertion disagree about which text can be read. This task puts the
normalisation and the strict-then-approximate rule in one internal place in Core, used by both, and lets
`ReadText` reuse what `EquationSource.Read` read. Nothing observable changes (item 2 of the 2026-12-24 refactoring
review).

## 2. Requirements

- R1: One internal method normalises user text; `EquationSource.Read` is its only caller of the replacements
  (`StructureReader` no longer normalises).
- R2: One internal method runs strict conversion and, unless the strict error is `NestingLimit`, approximate
  conversion; `EquationSource.Read` and `StructureReader.TryRead` both use it and no other Core code calls
  `OmmlConverter.ConvertApproximately` after a failed `OmmlConverter.Convert` itself.
- R3: `StructureReader.ReadText` takes the `LatexInput` and its offset from the `EquationReading` instead of reading
  the text a second time.
- R4: Every public result is unchanged: `EquationSource.Read` (kind, input, paragraph, approximation, error, error
  source and position), `LatexFind.Find` / `Replace` / `ReplaceAll` and every other public Core API.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public change. Internal additions in `CorrectEqn.Core` (namespace `CorrectEqn.Core`):

```csharp
// User text as every reader of it sees it: '\r' and '\v' become '\n' and '\t' becomes ' ', one character for one,
// so positions in the result are positions in the text.
internal static class LatexText
{
    internal static string Normalize(string text);
}

// Strict conversion of an input, then, unless the strict error is NestingLimit, approximate conversion.
// A readonly struct: the live check reads text on every pause in typing, so the attempt adds no heap allocation.
internal readonly struct ConversionAttempt
{
    // accept, when given, runs right after each successful conversion (false: strict, true: approximate) inside the
    // same try: a LatexConversionException from it counts as that conversion's failure.
    internal static ConversionAttempt Run(LatexInput input, LatexMacros macros, Action<bool>? accept = null);
    internal XElement? Strict { get; }                       // the strict paragraph; null when strict failed
    internal LatexConversionException? StrictError { get; }  // null when strict succeeded
    internal ApproximateConversion? Approximate { get; }     // null unless strict failed (not NestingLimit) and approximate succeeded
    internal LatexConversionException? ApproximateError { get; } // set only when approximate was tried and failed
}
```

`EquationReading` gains `internal int InputOffset { get; }`: the position of `Input.Body` in the text passed to
`EquationSource.Read` (the `offset` `LatexInputReader.Read` returns), 0 when `Input` is null.

### 3.2 Behavioral contract

- **`LatexText.Normalize`** is exactly today's `text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ')`;
  `ArgumentNullException` for null.
- **`ConversionAttempt.Run`**: `OmmlConverter.Convert(input, macros)`, then `accept?.Invoke(false)`, in one `try`;
  when both succeed `Strict` is the conversion's result and nothing else is tried. On a `LatexConversionException`
  from either: `Strict` is null, `StrictError` is it; when its kind is `NestingLimit`, the
  approximate conversion is **not** run (`Approximate` and `ApproximateError` null); otherwise
  `OmmlConverter.ConvertApproximately(input, macros)` then `accept?.Invoke(true)` run in one `try`, and `Approximate`
  is the conversion's result or, on a `LatexConversionException` from either, `ApproximateError` is it and
  `Approximate` null. Other exceptions propagate, as today. `ArgumentNullException` for null arguments.
- **`EquationSource.Read`** keeps its order (null checks, reference, logo, normalise, coverage, delimiters, then the
  attempt) and maps the attempt as today:
  - `Strict` → `Equation` with that paragraph;
  - `StrictError` of kind `NestingLimit` → `Error` with it (input and offset);
  - `Approximate` with at least one approximation → `Approximable` with `StrictError`;
  - `Approximate` with none → `Error` with `StrictError` (no approximation);
  - `ApproximateError` → `Error` with it.
  Every reading made from an input carries `InputOffset`; a delimiter error (`LatexInputReader.Read` throws) still
  quotes the normalised text with no input, as today.
- **`StructureReader.ReadText`**: after the failure mapping of today (reference or logo → `NotAnEquation`, error →
  `TextUnreadable`), it records `reading.Input` with offset `reading.InputOffset`, approximate when the reading is
  `Approximable`, exactly as today's second read gives (the same normalised text, the same coverage value, so the
  same input and offset). A `LatexConversionException` from recording is reported as today.
- **`StructureReader.TryRead`** (fragments) keeps today's behaviour exactly, including on an exception from
  recording: it calls `ConversionAttempt.Run(input, macros, accept)` with an `accept` that records the input
  (`Record(input, offset, macros, approximate, wrapped)`) and keeps the sequence. So, as today: a recording failure
  after a successful strict conversion is a strict failure (the error that goes out, and approximate conversion
  tried unless its kind is `NestingLimit`); a recording failure after a successful approximate conversion gives null.
  The sequence returned is the one recorded by the last successful `accept`; `error` is `StrictError`.
- `ReadFragment`'s wrapping in `aligned`, `Record`, `Builder` and everything else in `StructureReader` are unchanged.
- Thread safety, null handling and exceptions of public methods: unchanged.

### 3.3 Structure

- New files `CorrectEqn.Core/LatexText.cs` and `CorrectEqn.Core/ConversionAttempt.cs` (SDK project: no project-file
  edit).
- `CorrectEqn.Core/EquationSource.cs`: uses both; `EquationReading` gains `InputOffset` (constructors take the
  offset where they take the input).
- `CorrectEqn.Core/Editor/StructureReader.cs`: `ReadText` and `TryRead` as 3.2.
- `tools/compare/Compare-ConversionOutputs.ps1`: a new switch `-Readers` adds, for every input, the results of the
  public readers this task touches, compared the same way as the conversions (a case per input and reader):
  - `EquationSource.Read(input, () => covers, LatexMacros.Empty)` for covers false and true: the kind; the input's body
    and mode; the paragraph's OMML (unformatted); the approximation list; the error's kind, position and detail; the
    error source and error position (no internal member);
  - `LatexFind.Find(input, "x", options)` with `LatexFindOptions(Structure, false, covers, Empty)` for covers false
    and true (reads the input as text: `ReadText`): the failure, its position, the error's kind and position, and
    the matches (start, length);
  - `LatexFind.Find("x", input, options)` (covers false; reads the input as a fragment: `ReadFragment` / `TryRead`):
    the same fields.
  Without `-Readers` the script does what it does today. The comment-based help and DEVELOPMENT.md's tools-table
  line name the switch.
- No add-in change; no other documentation change (`docs/DEVELOPMENT.md` lists no Core file at this level; the README and
  user guides describe no internal step).

## 4. Constraints

- Compatibility: `CorrectEqn.Core` targets net472 and references only the BCL; no new packages.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; nullable annotations as the files use them; English
  comments.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge lives in Core; Core references no Office or VSTO
  assembly; tests use xUnit only.
- Existing tests whose expectations change: none (R4). `EquationSourceTests` and `LatexFindTests` (including
  `ExcessiveNestingIsAnError` and `NestingErrorsAreReported`) and every other test pass unchanged.

## 5. Non-goals

- Parsing the text once for both the conversion and the structure (`ReadText` still converts in
  `EquationSource.Read` and parses again to record): a larger change of `LatexParser` and `StructureRecorder`.
- `ReadFragment`'s wrapper rule, the add-in, other review items.
- Any change to which texts are accepted, approximated or refused, or to positions and messages.

## 6. Implementation freedom

- Private helpers inside the new files and `StructureReader`.
- Where in the files the new members sit.

## 7. Acceptance criteria

Core tests (xUnit, `CorrectEqn.Core.Tests`; new file `Conversion/ConversionAttemptTests.cs` or next to
`EquationSourceTests`). Inputs are `LatexInput(text, MathMode.Inline)` with `LatexMacros.Empty` unless stated.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | `LatexText.Normalize("a\rb\vc\td\r\n")` | `"a\nb\nc d\n\n"`, same length as the input | R1 | Automated |
| C2 | `ConversionAttempt.Run` on `x^2` | `Strict` not null, `StrictError`, `Approximate`, `ApproximateError` null | R2 | Automated |
| C3 | `ConversionAttempt.Run` on `\color{blah}{x}` | `Strict` null; `StrictError` `UnsupportedColor` at 0; `Approximate` with 1 approximation; `ApproximateError` null | R2 | Automated |
| C4 | `ConversionAttempt.Run` on `\foo` | `StrictError` `UnsupportedCommand` at 0; `Approximate` null; `ApproximateError` `UnsupportedCommand` at 0 | R2 | Automated |
| C5 | `ConversionAttempt.Run` on `\frac{` ×124, `x`, `}{2}` ×124 (as `ExcessiveNestingIsAnError`) | `StrictError` `NestingLimit` (position 744); `Approximate` and `ApproximateError` both null (approximate not tried) | R2 | Automated |
| C5a | `ConversionAttempt.Run` on `x^2` with an `accept` that throws `LatexConversionException(UnsupportedCommand, 0)` when given false and records the calls | calls false then true; `Strict` null; `StrictError` the thrown exception; `Approximate` not null; `ApproximateError` null | R2, 3.2 | Automated |
| C5b | The same with an `accept` that throws when given true | calls false only; `Strict` not null; `StrictError`, `Approximate`, `ApproximateError` null | R2 | Automated |
| C5c | `\color{blah}{x}` with an `accept` that throws `LatexConversionException(UnsupportedCommand, 0)` when given true | `StrictError` `UnsupportedColor`; `Approximate` null; `ApproximateError` the thrown exception | R2, 3.2 | Automated |
| C6 | `EquationSource.Read("  $\color{blah}{x}$", () => false, Empty)` and `EquationSource.Read("x^2", …)` and a reference `\ref{eq:a}` | `InputOffset` 3, 0 and 0 (no input) | R3 | Automated |
| C7 | All existing Core tests | Pass unchanged (4543) | R4 | Automated |
| C8 | Review of `StructureReader` and `EquationSource` | `ReadText` neither normalises nor calls `LatexInputReader.Read`; no Core file other than `LatexText` holds the three replacements; `ConvertApproximately` is called only by `ConversionAttempt` (and its own tests); `ReadFragment`, `Record`, `Builder` are unchanged | R1, R2, R3 | Review |
| C9 | `tools/compare/Compare-ConversionOutputs.ps1 -Readers` with the build of 52a5d26 (main) as baseline and the task build as candidate | no differing case, exit code 0; the summary counts the reader cases | R4 | Automated (validation) |

The C3–C5 results were taken from the current Core (`OmmlConverter.Convert` / `ConvertApproximately` on these
inputs, build of 52a5d26): strict `UnsupportedColor@0` and approximate success with 1 approximation; strict and
approximate `UnsupportedCommand@0`; strict `NestingLimit@744` (today's approximate on it would also fail with
`NestingLimit@744`, which is why it is skipped). `EquationSource.Read` of `  $…$` around them gives `Approximable`,
`Error` and `Error`.

No Word check is needed for R4, since the add-in calls only `EquationSource.Read`, whose results C7 and the existing
`EquationSourceTests` cover; the Word checks run anyway in Validation.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
# baseline: Core of main (52a5d26) built from a git archive in the scratchpad (see the script's help)
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/base/CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Word checks (Claude, with the human's go-ahead): the test automation build and every script of DEVELOPMENT.md's
Word-check list; then the normal Release build and `-Expect Absent`.

## 9. Open questions

- (none)
