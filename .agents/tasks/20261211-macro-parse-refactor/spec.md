# Split `LatexMacros.Parse` and `LatexMacros.Expand` into small steps

- Status: Approved
- Task ID: 20261211-macro-parse-refactor
- Branch: agents/macro-parse-refactor

---

## 1. Objective

`LatexMacros.Parse` (`CorrectEqn.Core/LatexMacros.cs`) is one 75-line method. It mixes the outer loop, the
declaration keyword, the name in braces or bare, the duplicate and built-in check, `[n]` and `[default]`, and the
body with `#n` parameters, and it nests up to five levels. Restructure it into short methods that each read one part
of a definition, with **no change in behavior**: the same definitions are accepted, the same errors are reported
at the same positions, and the same macros result.

`LatexMacros.Expand` (about 50 lines, four levels of nesting) has the same problem: one loop reads a call, collects
optional and mandatory arguments, substitutes `#n`, pushes the replacement back, and writes the output text with its
position map. Restructure it the same way, again with no change in behavior.

Success: `Parse` reads as the outline of a definition, `Expand` as the outline of "expand a call or copy a token",
every method involved is short and shallow (see 4), and all
existing tests plus the new characterization tests in 7 pass unchanged.

## 2. Requirements

- R1: Every input that `Parse` accepts today is accepted, and the resulting macros expand identically.
- R2: Every input that `Parse` rejects today is rejected with `InvalidMacroDefinition` at the same position. Where
  an input has several problems, the one reported is the same as today (the checks keep their current order).
- R3: For every input, `Expand` produces the same text, the same position map (so conversion errors keep their
  positions), the same expansion count and limit error, and the same approximation list in the same order.
- R4: The code meets the structure limits in 4.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `public static LatexMacros Parse(string definitions)` keeps its signature, its `ArgumentNullException`
for null, and returns `LatexMacros.Empty` when no macro is defined.

### 3.2 Behavioral contract

Unchanged in every respect (accepted language, error kind, error positions, check order, resulting definitions,
`\DeclareMathOperator` wrapping its body in `\operatorname{…}`, `WithApproximations` reusing `Parse`).
Thread safety: `Parse` keeps no shared mutable state (any reader object is local to one call).

The check order that must be kept, for one definition:

1. Declaration keyword (`\newcommand`, `\renewcommand`, `\DeclareMathOperator`), else error at the keyword.
2. Optional `*` (not for `\DeclareMathOperator`, where `*` is reported as a bad name at the `*`).
3. Name: `{\name}` or bare `\name` (`\DeclareMathOperator` requires braces); the name must be a control word; a
   braced name must be followed by `}`.
4. Duplicate or built-in name (not for `\renewcommand`): error at the **keyword**.
5. Parameters (not for `\DeclareMathOperator`): `[n]` with a single digit 1–9, then optional `[default]`
   (existing `ReadOptionalArgument` with `rejectParameters: true`).
6. Body in braces; `#` must be followed by a digit 1…n; unclosed body is reported at the end of the input.

Wherever the input ends where a token is required, the error is at `definitions.Length` (as today).

`Expand` contract that must be kept (internal, observed through `OmmlConverter`):

- With no definitions, the source is returned unchanged with the identity position map.
- A control word with a definition is expanded unless `HasUnsupportedForm` says otherwise. Each expansion counts
  toward the limit of 1000 per call; the 1001st throws `MacroExpansionLimit` at the call's position, before any
  argument is read.
- An approximation definition is added to the list on its first expansion only.
- After the name, trivia is skipped; then the optional argument (`[` → `ReadOptionalArgument`, unclosed →
  `UnclosedOptionalArgument` at the `[` with the call name as detail; no `[` → the default), then the mandatory
  arguments with `ReadArgument`.
- `#n` in the body is replaced by argument n; the replacement goes back to the front of the pending tokens, every
  token marked expanded and carrying the call's position.
- Output: a space is inserted between a control word and a following letter, mapped to the control word's position.
  Each character of an original token maps to its own position; each character of an expanded token maps to the
  token's (call) position. The final entry is the last token's position if that token was expanded, otherwise the
  source length.

### 3.3 Structure

- Only `CorrectEqn.Core/LatexMacros.cs` changes in production code.
- Expected shape (Codex may choose names and the exact split; this is the intent):
  - `Parse` validates the argument, loops over definitions, and builds the result; it does not read tokens itself
    beyond "is there another definition".
  - A private nested reader type (for example `DefinitionReader`) owns the token list and the input length, and
    offers `Required()` / `Invalid(position)` and one method per step in 3.2 (keyword, name, parameters, body).
    The local functions inside `Parse` go away.
  - Reading one definition returns the name and the `Definition` (a tuple or small private type).
- `Expand` keeps its signature. Expected shape: the loop decides "expand or copy"; reading the arguments of one
  call, substituting the parameters, and appending a token to the output (with the space rule and the position map)
  are separate methods. Output text, position list and the previous token may live in a small private type.
- `ReadOptionalArgument`, `ReadArgument`, `Tokenize`, `Take`, `Skip`, `IsBuiltIn`, `HasUnsupportedForm` and
  `WithApproximations` keep their behavior; change them only as far as the new structure needs (for example a
  signature that now takes the reader).

## 4. Constraints

- Compatibility: no behavior change (R1, R2). No public API change.
- Dependencies: none added.
- Do not modify: any production file other than `CorrectEqn.Core/LatexMacros.cs`; existing test files.
- Structure limits for `Parse`, `Expand` and every method added or changed in this task:
  - at most about 20 lines of body;
  - at most 2 levels of nesting of control blocks (`while`/`for`/`if` bodies inside one another);
  - one level of abstraction: `Parse` and `Expand` call the steps, the steps read tokens.
- Conventions: `.editorconfig` and analyzer settings; style of the existing file (expression-bodied members where
  short, `is`-patterns, `this.` for instance members).
- Design rules (docs/DEVELOPMENT.md): Core references only the BCL; code and comments in English.

## 5. Non-goals

- Refactoring the other helpers beyond what 3.3 allows.
- Changing error kinds, positions, messages, or the accepted language (for example accepting `[0]`, or `#` escapes).
- Performance work.

## 6. Implementation freedom

- Names and split of private types and methods; tuple versus small private type for the result of one definition.
- Whether the reader is a class or a struct (it must not be shared between calls).

## 7. Acceptance criteria

New test file `CorrectEqn.Core.Tests/MacroDefinitionErrorTests.cs` (`public sealed class MacroDefinitionErrorTests`).
These are characterization tests: they record today's exact positions, so they must pass on the **current** code
before the refactoring as well as after it.

| ID | Definitions | Position |
|---|---|---|
| A1 | `x` | 0 |
| A2 | `\def\x{y}` | 0 |
| A3 | `\newcommand` | 11 (end) |
| A4 | `\newcommand*` | 12 (end) |
| A5 | `\newcommand{\x}` | 15 (end) |
| A6 | `\DeclareMathOperator*{\x}{y}` | 20 (`*`) |
| A7 | `\DeclareMathOperator\x{y}` | 20 (bare name) |
| A8 | `\newcommand{x}{y}` | 12 |
| A9 | `\newcommand{\x y}{z}` | 15 (`y` where `}` is required) |
| A10 | `\newcommand\x{a}\newcommand\x{b}` | 16 (second keyword) |
| A11 | `\newcommand\x{a}\DeclareMathOperator{\x}{b}` | 16 |
| A12 | `\renewcommand*{\x}[1]{y}\newcommand{\x}{z}` | 24 |
| A13 | `\newcommand{\alpha}{x}` | 0 |
| A14 | `\newcommand{\x}[0]{y}` | 16 |
| A15 | `\newcommand{\x}[10]{y}` | 17 (`0` where `]` is required) |
| A16 | `\newcommand{\x}[a]{y}` | 16 |
| A17 | `\newcommand{\x}[1}{y}` | 17 |
| A18 | `\newcommand{\x}[1]` | 18 (end) |
| A19 | `\newcommand{\x}y` | 15 |
| A20 | `\newcommand{\x}*{y}` | 15 |
| A21 | `\newcommand{\x}{{y}` | 19 (end) |
| A22 | `\newcommand{\x}{#` | 16 (`#`) |
| A23 | `\newcommand{\x}{#}` | 16 |
| A24 | `\newcommand{\x}{#1}` | 16 |
| A25 | `\newcommand{\x}[1]{#2}`, `{#0}`, `{#a}` | 19 |
| A26 | `\newcommand\x[1]{##1}` | 17 |
| A27 | `\newcommand{\x}{a}\foo` | 18 |
| A28 | `\newcommand\x[1]{#1}junk` | 20 |
| A29 | `\newcommand{\x}{y}}` | 18 |
| A30 | `\newcommand{\x}[1][d` | 20 (end) |

Each: `LatexMacros.Parse` throws `LatexConversionException` with kind `InvalidMacroDefinition` and exactly that
position.

Accepted-input checks (R1), comparing `OmmlConverter.Convert` output with `XNode.DeepEquals` as in `MacroTests`:

| ID | Definitions | Source | Same as |
|---|---|---|---|
| A31 | `\renewcommand{\alpha}{x}` | `\alpha` | `x` |
| A32 | `\newcommand{\x}[1] [d]{#1}` | `\x` | `d` |
| A33 | `\newcommand*\x[2]{#2#1}` | `\x ab` | `ba` |
| A34 | `\DeclareMathOperator{\x}{op}` then `\renewcommand{\x}{y}` in the same text | `\x` | `y` |

New test file `CorrectEqn.Core.Tests/MacroExpansionTests.cs` (`public sealed class MacroExpansionTests`), also
characterization tests that must pass before and after. Convert in Display mode with `LatexMacros.Parse(definitions)`.
"Text" means the concatenated `m:t` values; for errors, compare kind, position and detail.

| ID | Definitions | Source | Expected |
|---|---|---|---|
| B1 | `\newcommand\x{a}` | `\text{\x y}` | Text `ay` (the space after the macro name is consumed) |
| B2 | `\newcommand\x{a}` | `\text{\x  y}` | Text `ay` |
| B3 | `\newcommand\x{\alpha}` | `\text{\x y}` | Text `\alpha y` (space inserted between a control word and a letter) |
| B4 | `\newcommand\x{\alpha}` | `\x x` | Text `αx` |
| B5 | `\newcommand\x{\frac{a}}` | `a+\x` | MissingArgument, 2, `\frac` (the end maps to the expanded call) |
| B6 | `\newcommand\x{a}` | `\x+\frac{b}` | MissingArgument, 11, `\frac` (the end maps to the source length) |
| B7 | `\newcommand\x{a}` | `\x\foo` | UnsupportedCommand, 2, `\foo` |
| B8 | `\newcommand\x{\alpha}` | `\x b\foo` | UnsupportedCommand, 4, `\foo` |
| B9 | `\newcommand\x[1]{#1}` | `\x{\foo}` | UnsupportedCommand, 0, `\foo` |
| B10 | `\newcommand\x[1]{#1}` | `ab\x{cd}\foo` | UnsupportedCommand, 8, `\foo` |
| B11 | `\newcommand\x[1]{#1}` | `\x  {a}`, and `\x %c` + newline + `{a}` | Text `a` |
| B12 | `\newcommand\x[2]{#2#1}` | `\x a\foo` | UnsupportedCommand, 0, `\foo` |
| B13 | `\newcommand\x{a}` | `\x}` | UnbalancedGroup, 2 |
| B14 | `\newcommand\x[1]{(#1)}` | `\x{a{b}c}` | Text `(abc)` |
| B15 | `\newcommand\x{\y}\newcommand\y[1]{#1}` | `\x b` | Text `b` |
| B16 | `\newcommand\x{x}` | `\xx` | UnsupportedCommand, 0, `\xx` |
| B17 | `\newcommand\x{\frac}` | `\x 12` | Text `12`, one `m:f` |
| B18 | `\newcommand\x{}` | `a\x b` | Text `ab` |
| B19 | `\newcommand\x{}` | `\x` | Empty, 2 |

A35: all existing tests (`MacroTests`, `OptionalMacroArgumentTests`, `ApproximateConversionTests` and the rest) pass
without modification.

A36 (review, Claude): `Parse`, `Expand` and each new or changed method meet the limits in 4.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it. Claude also runs the new tests against the
pre-refactoring `LatexMacros.cs` to confirm they characterize the old behavior.

## 9. Open questions

- (none)
