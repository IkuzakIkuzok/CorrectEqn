# Optional first arguments with defaults in user macros

- Status: Approved
- Task ID: 20261211-optional-arguments
- Branch: agents/optional-arguments

---

## 1. Objective

The macro file accepts `\newcommand` / `\renewcommand` with `[1]`–`[9]` mandatory arguments, but not LaTeX's
optional first argument with a default (`\newcommand{\name}[n][default]{body}`). Support it so that every definition
and call gives the same expansion as LaTeX. An optional argument that is not closed gets its own error message that
explains how to write a bracket after such a macro.

LaTeX behavior was checked with pdfLaTeX (TeX Live 2024, 2026-12-11) for every case in the table of 3.3; the
"LaTeX result" column is what `\meaning` printed for the expanded body.

## 2. Requirements

- R1: `\newcommand` and `\renewcommand` (with or without `*`, name with or without braces) accept `[n][default]`
  with n = 1–9; `#1` is then the optional argument and `#2`–`#n` are mandatory.
- R2: A call expands exactly as LaTeX expands it (3.3).
- R3: A call whose optional argument is not closed fails with a new error kind whose message tells the user how to
  write a literal bracket after the macro (3.4).
- R4: Definitions and calls without an optional argument, `\DeclareMathOperator`, the approximate-conversion
  replacements (which still do not accept optional arguments or `*` forms), and everything else are unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
public enum LatexErrorKind
{
    // … existing members unchanged and in the same order …
    UnclosedOptionalArgument,   // new, appended last
}
```

No other public API change. `LatexMacros.Parse` and `OmmlConverter.Convert` / `ConvertApproximately` keep their
signatures.

### 3.2 Definitions (`LatexMacros.Parse`)

After `[n]` (n = 1–9) the next non-trivia token may be `[`. Then:

- The default value is the tokens after that `[` up to the first `]` that is not inside braces (`{…}`), the `]`
  excluded. Braces inside must balance: a `}` that has no matching `{` before the `]`, or the end of the file before
  that `]`, is `InvalidMacroDefinition`.
- Brace stripping, as TeX does for delimited arguments: if the tokens are exactly one braced group (the first token is
  `{`, its matching `}` is the last token, nothing else, no whitespace), the outer pair is removed. Otherwise they are
  kept verbatim, whitespace included.
- An empty default (`[]`) is allowed.
- A `#` anywhere in the default value is `InvalidMacroDefinition` (LaTeX rejects parameter tokens there).
- Then the body `{…}` follows as now; `#1`–`#n` are valid in the body.
- Without `[n]` a following `[` is invalid as now (the next token must be `{`). `\DeclareMathOperator` unchanged
  (no `[`).
- Error positions: as for the existing definition errors, the offending token (or the end of the file).

### 3.3 Calls (`Expand`, used by `Convert` and `ConvertApproximately`)

For a user macro defined with a default:

1. Skip trivia (whitespace and `%` comments) after the macro name, as for mandatory arguments.
2. If the next token is `[`: the optional argument is the tokens up to the first `]` that is not inside braces,
   the `]` excluded, with the same brace stripping as 3.2. Nested `[` are not counted (`\foo[[a]]` takes `[a`).
   Otherwise (any other token, or the end of the input): the default value.
3. Arguments 2…n are read exactly as mandatory arguments are now (braced group or one token, after skipping trivia;
   `MissingArgument` as now).
4. The body is substituted as now. Each call counts once toward the 1000-expansion limit; recursion through a default
   (`\newcommand{\r}[1][\r]{#1}` then `\r`) ends in `MacroExpansionLimit`.

A macro **without** an optional argument is unchanged: `[` after it is read as a one-token mandatory argument, as LaTeX
does.

Reference cases (definitions `\foo`: `[2][D]{(#1|#2)}`, `\q`: `[1][D]{<#1>}`; call → LaTeX result):

| # | Call or definition | LaTeX result |
|---|---|---|
| 1 | `\foo{a}` | `(D|a)` |
| 2 | `\foo[x]{a}`; `\foo [x] {a}`; `\foo` newline `[x]{a}`; `\foo%c` newline `[x]{a}`; `\foo[x] a` | `(x|a)` each |
| 3 | `\foo[{a]b}]{c}` | `(a]b|c)` |
| 4 | `\foo[[a]]{c}` | `([a|])` followed by `{c}` |
| 5 | `\foo[]{a}` | `(|a)` |
| 6 | `\foo[ {x}]{a}`; `\foo[{x}{y}]{a}`; `\foo[{x}]{a}` | `( {x}|a)`; `({x}{y}|a)`; `(x|a)` |
| 7 | `\foo b` | `(D|b)` |
| 8 | `\q[x]`; `\q x`; `\q[{x} ]` | `<x>`; `<D>` followed by `x`; `<{x} >` |
| 9 | Defaults: `[1][{a]b}]`, `[1][]`, `[1][{x}]`, `[1][ {x}]`, `[2] [ D ]` (spaces around) | `a]b`, empty, `x`, ` {x}`, ` D ` |

### 3.4 Unclosed optional argument

When step 2 of 3.3 finds `[` but no closing `]` outside braces before the end of the input, or meets a `}` that closes
a group opened before the `[` (e.g. `{\foo[a}]`):

- `LatexConversionException` with `Kind = UnclosedOptionalArgument`, `Detail` = the macro name (e.g. `\foo`),
  `Position` = the position of that `[` (for a `[` produced by another macro's expansion, the position that expansion
  maps to, as for other expansion errors).
- Approximate conversion is not offered for it beyond what the existing flow does (the retry also expands user macros
  and fails the same way).
- Message (add-in string table, error dialog with the existing context line):

| Language | Text shown (`{0}` = Detail) |
|---|---|
| Japanese | `{0} の省略可能な引数が ] で閉じられていません。{0} の直後に角括弧そのものを書くには {[} と書いてください。` |
| English | `The optional argument of {0} is not closed with ]. To write a bracket right after {0}, use {[}.` |

  The literal braces in `{[}` must be escaped for `string.Format` (`{{[}}`).

### 3.5 Structure

- Core: `LatexMacros.cs` (definition and expansion), `LatexInput.cs` (enum member).
- Add-in: `UiStrings.cs` (both languages), `LatexSelectionConverter.Describe` (new case).

## 4. Constraints

- Compatibility: net472, LangVersion 14; no new references or packages. Public API change only as in 3.1 (enum member
  appended at the end).
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), the signing
  settings in `CorrectEqn.csproj`, `LatexApproximations.cs`, `LatexParser.cs`; existing tests (add new ones only), with one exception (amended 2026-12-11, approved by the
  human): delete the line `[InlineData(@"\newcommand{\x}[2][a]{#1#2}")]` from `RejectsInvalidDefinitions` in
  `MacroTests.cs`, which this task makes valid; A2 and A3 cover accepting it.
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core; Core references no Office assemblies.
  - User-facing strings live in the add-in's string table (`UiStrings`), in Japanese and English, not in Core.
- Docs (`README.md`, `README.ja.md`, macro section):
  - Describe `[n][default]`: the first argument becomes optional, `\name[value]` supplies it, otherwise the default
    is used, as in LaTeX. A `[` right after such a macro always starts the optional argument; write `{[}` for a literal
    bracket.
  - Remove "optional-argument defaults" / 「省略可能な引数の既定値」 from the list of what the file does not accept.
  - The approximate-conversion sentence about optional arguments stays.

## 5. Non-goals

- Optional arguments anywhere but first, several optional arguments, `xparse` (`\NewDocumentCommand`), `\def`, `\let`.
- Optional arguments or `*` forms for the approximate-conversion replacements.
- Definitions inside a selection.
- Changing how mandatory arguments are read, or LaTeX differences that exist today (e.g. a blank line is skipped like
  any whitespace).
- Refactoring the macro code beyond what this needs.

## 6. Implementation freedom

- How the definition stores the optional flag and default; helper names and splitting.
- Test names and organization (new test file or new tests in a new class).

## 7. Acceptance criteria

"A ≡ B" means: `OmmlConverter.Convert(new LatexInput(A, Display), LatexMacros.Parse(definitions))` is deep-equal to
`OmmlConverter.Convert(new LatexInput(B, Display))`. To make braces and spaces observable, A1, A2, A6, A7 and A9 put
the bodies in `\text{…}`, which keeps its content verbatim: `\foo` = `\newcommand{\foo}[2][D]{\text{(#1|#2)}}`,
`\q` = `\newcommand{\q}[1][D]{\text{<#1>}}`; the expected value is the LaTeX result of 3.3 inside `\text{…}`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Every call of 3.3 rows 1–8 | ≡ the LaTeX result in `\text{…}`, e.g. row 6: `\text{( {x}|a)}`, `\text{({x}{y}|a)}`, `\text{(x|a)}`; row 4: `\text{([a|])}{c}`; row 8: `\text{<x>}`, `\text{<D>}x`, `\text{<{x} >}` | R2 | Automated |
| A2 | Each default of 3.3 row 9 as `\x` with body `\text{<#1>}` (the last one with body `\text{(#1|#2)}`, called as `\x{a}`), called without `[` | ≡ `\text{<a]b>}`, `\text{<>}`, `\text{<x>}`, `\text{< {x}>}`, `\text{( D |a)}` | R1, R2 | Automated |
| A3 | `\renewcommand*\foo[2][D]{(#1|#2)}` over an earlier `\newcommand{\foo}{z}`; `\newcommand*{\y}[1][d]{<#1>}`; name without braces `\newcommand\w[1][d]{<#1>}` | `\foo{a}` ≡ `(D|a)`; `\y` ≡ `<d>`; `\w[e]` ≡ `<e>` | R1 | Automated |
| A4 | Math bodies `\newcommand{\fa}[2][D]{(#1|#2)}`, `\newcommand{\qa}[1][D]{<#1>}`, `\newcommand{\pa}[1][\qa]{#1}`: `\fa[\qa]{\qa[y]}`; `\pa` | ≡ `(<D>|<y>)`; ≡ `<D>` | R2 | Automated |
| A5 | Definition errors: `\newcommand{\x}[1][a{]{}` (unbalanced), `\newcommand{\x}[1][#1]{}` , `\newcommand{\x}[1][a` (end of file), `\newcommand{\x}[1][a}]{}` | `InvalidMacroDefinition` each, at the offending token or the end | R1 | Automated |
| A6 | `\foo[x` (end of input); `{\foo[a}]{b}`; `a+\foo[x` | `UnclosedOptionalArgument`, Detail `\foo`, Position = index of that `[` (4; 5; 6) | R3 | Automated |
| A7 | `\q[x` via `ConvertApproximately` | `UnclosedOptionalArgument`, Detail `\q`, Position 2 | R3 | Automated |
| A8 | `\newcommand{\r}[1][\r]{#1}` then `\r` | `MacroExpansionLimit` | R2 | Automated |
| A9 | Macro without optional argument: `\newcommand{\f}[1]{\text{<#1>}}`, `\f[x]` | ≡ `\text{<[>}x]` (unchanged, as LaTeX) | R4 | Automated |
| A10 | Existing tests (except the one line deleted per section 4); build | pass unchanged; compile with `-warnaserror` | R4 | Automated |
| A11 | Word: macro file with `\newcommand{\vb}[2][\mathbf]{#1{#2}}`; convert `$\vb{x}$` and `$\vb[\mathit]{x}$` | bold x; italic x | R1, R2 | Manual |
| A12 | Word: with `\newcommand{\sn}[1][n]{S_{#1}}`, convert `$\sn [0,1)$`; then `$\sn{[}0,1)$` | the 3.4 message (Japanese, and English in an English Office) with the context marker at the `[`; the second converts to S with subscript n followed by [0,1) | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A11–A12 by hand in Word.

## 9. Open questions

- (none)
