# `\DeclareMathOperator*` in the macro file

- Status: Approved
- Task ID: 20261213-declare-operator-star
- Branch: agents/declare-operator-star

---

## 1. Objective

Task 20261213-limit-functions added `\operatorname*{…}`, a function whose limits go below and above its name in
display style and beside it otherwise. amsmath declares such operators with `\DeclareMathOperator*{\name}{text}`
(amsopn.sty: `\@ifstar{\@declmathop m}{\@declmathop o}`), which users commonly put in their preamble for `\argmax`,
`\argmin`, `\esssup` and similar. The macro file (`%APPDATA%\CorrectEqn\macros.tex`) rejects it today, and the README
says so. Success: `\DeclareMathOperator*{\name}{text}` in the macro file defines `\name` as `\operatorname*{text}`,
exactly as the unstarred form defines it as `\operatorname{text}`.

## 2. Requirements

- R1: `\DeclareMathOperator*{\name}{text}` is accepted in the macro file and `\name` expands to `\operatorname*{text}`.
- R2: The starred form follows every rule of the unstarred form (braced name, no parameters, known names rejected,
  replaceable with `\renewcommand`, errors as `InvalidMacroDefinition`).
- R3: Everything else keeps today's behavior; only the existing tests named in 4 change.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Reading a definition (changes `LatexMacros.DefinitionReader`).**
- After `\DeclareMathOperator`, the next non-trivia token may be `*`, exactly as after `\newcommand` /
  `\renewcommand` today (whitespace and `%` comments before it are skipped, as `Required` does). It is consumed and
  marks the definition as starred; the name follows with the unstarred form's rules (braces required).
- The body of a starred definition is wrapped like the unstarred one, but in `\operatorname*{` … `}` instead of
  `\operatorname{` … `}` (`WrapOperator`). No other change to the stored definition.
- A second `*` is not accepted: it is read as the name and rejected (not braced).
- Expansion, approximation handling and the parser are unchanged: `\name` produces exactly what writing
  `\operatorname*{text}` produces, in strict and approximate conversion, in display and inline math.

Resulting behavior ("today" from the current build, "new" from a prototype of this design; positions are
`InvalidMacroDefinition` positions in the definition text):

| Definitions | Today | New |
|---|---|---|
| `\DeclareMathOperator*{\argmax}{arg\,max}`; body `\argmax_x f` | error at 20 | same output as `\operatorname*{arg\,max}_x f` (D: limit below; I: beside), no approximation entries |
| `\DeclareMathOperator *{\x}{y}`; body `\x_n a` | error at 21 | same output as `\operatorname*{y}_n a` |
| `\DeclareMathOperator*{\x}{\mathrm{y}}`; body `\x_n a` | error at 20 | same output as `\operatorname*{\mathrm{y}}_n a` |
| `\DeclareMathOperator*{\x}{y}\renewcommand{\x}{z}`; body `\x` | error at 20 | same output as `z` |
| `\DeclareMathOperator*\x{y}`, `\DeclareMathOperator*`, `\DeclareMathOperator**{\x}{y}` | error at 20 | error at 21 |
| `\DeclareMathOperator*{x}{y}` | error at 20 | error at 22 |
| `\DeclareMathOperator*{\x}[1]{y}`, `\DeclareMathOperator*{\x}y`, `\DeclareMathOperator*{\x}` | error at 20 | error at 25 |
| `\DeclareMathOperator*{\sum}{y}` | error at 20 | error at 0 (known name) |
| `\newcommand\x{a}\DeclareMathOperator*{\x}{b}` | error at 36 | error at 16 (defined name) |
| `\DeclareMathOperator{\tr}{tr}`; body `\tr_n A` | same output as `\operatorname{tr}_n A` | unchanged |

- Exceptions: only `LatexConversionException` (`InvalidMacroDefinition`), as today; no new kinds or details.
- Null / empty, thread safety, ownership, async: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/LatexMacros.cs`: `DefinitionReader.ReadDefinition`, `ReadName`, `WrapOperator` only.
- README changes (keep everything else in the lines):
  - Macros section, the paragraph that starts with `The file accepts whitespace` (README.md line 162) /
    `ファイルには空白` (README.ja.md line 156): its first sentence becomes
    - EN: `` The file accepts whitespace, `%` comments, `\newcommand`, `\renewcommand`, and `\DeclareMathOperator` (with `*`, the operator takes limits like `\lim`: below and above in display style, beside it otherwise). ``
    - JA: `` ファイルには空白、`%` コメント、`\newcommand`、`\renewcommand`、`\DeclareMathOperator` を書けます（`*` 付きの演算子は `\lim` と同様に、ディスプレイスタイルでは上下限を下と上に、それ以外では横に置きます）。 ``
  - Same section, the last paragraph (README.md lines 176–177 / README.ja.md lines 170–171): remove
    `\DeclareMathOperator*` from the list, which becomes
    - EN: `` `\def`, `\let`, and `\newenvironment` are not accepted in the file. ``
    - JA: `` 定義ファイルでも `\def`、`\let`、`\newenvironment` は使えません。 ``

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project (including the macro-file template in `UiStrings.cs`),
  `CorrectEqn.Update`, `LatexParser`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no Office/VSTO references there.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's LaTeX build-up.
  - `ReadmeConsistencyTests` (C1–C6) must stay green; EN and JA name the same commands.
- Existing tests that change (a prototype of 3.2 fails exactly these 2 rows; every other test passes unchanged):
  - `MacroDefinitionErrorTests.cs:14` (`\DeclareMathOperator*{\x}{y}` rejected at 20): replace the row by
    `\DeclareMathOperator*\x{y}` at 21.
  - `MacroTests.cs:53` (`\DeclareMathOperator*{\x}{y}` in `RejectsInvalidDefinitions`): replace the row by
    `\DeclareMathOperator*{\x}[1]{y}`.

## 5. Non-goals

- `\operatorname*` itself, the parser and limit placement (done by 20261213-limit-functions).
- `\DeclareMathOperator` with an optional argument or parameters, `\newcommand` / `\renewcommand` behavior.
- The commented examples in the macro-file template (`UiStrings.cs`).
- `\DeclareMathOperator*` inside a selection (definitions in selections stay unsupported).
- Refactoring `DefinitionReader` beyond what the change needs.

## 6. Implementation freedom

- How the starred flag is passed between `ReadName`, `ReadDefinition` and `WrapOperator`.
- Where the tests go (the existing `MacroTests` / `MacroDefinitionErrorTests` theories are expected to take new rows).

## 7. Acceptance criteria

"Same output as X" means: the paragraph converted from the body with the parsed definitions is `XNode.DeepEquals` to
the paragraph converted from X with no macros, in the named modes.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\DeclareMathOperator*{\argmax}{arg\,max}`, body `\argmax_x f`, display and inline | same output as `\operatorname*{arg\,max}_x f`; in display the paragraph's `m:fName` holds an `m:limLow`, in inline an `m:sSub`; approximate conversion (display) returns the same paragraph with no entries | R1 | Automated |
| A2 | `\DeclareMathOperator *{\x}{y}`, body `\x_n a`; `\DeclareMathOperator*{\x}{\mathrm{y}}`, body `\x_n a` (display) | same output as `\operatorname*{y}_n a` / `\operatorname*{\mathrm{y}}_n a` | R1 | Automated |
| A3 | `\DeclareMathOperator*{\x}{y}\renewcommand{\x}{z}`, body `\x` (display) | same output as `z` | R2 | Automated |
| A4 | `\DeclareMathOperator*\x{y}` (21), `\DeclareMathOperator*` (21), `\DeclareMathOperator**{\x}{y}` (21), `\DeclareMathOperator*{x}{y}` (22), `\DeclareMathOperator*{\x}[1]{y}` (25), `\DeclareMathOperator*{\x}y` (25), `\DeclareMathOperator*{\x}` (25), `\DeclareMathOperator*{\sum}{y}` (0), `\newcommand\x{a}\DeclareMathOperator*{\x}{b}` (16) | `LatexMacros.Parse` throws `InvalidMacroDefinition` at the given position | R2 | Automated |
| A5 | `\DeclareMathOperator{\tr}{tr}`, body `\tr_n A` (display) | same output as `\operatorname{tr}_n A` (unstarred unchanged) | R3 | Automated |
| A6 | Existing test suites | pass; only the rows named in 4 change (README consistency included) | R3 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. No render check is needed: the output is that of `\operatorname*`, rendered in the M1
check of 20261213-limit-functions.

## 9. Open questions

-
