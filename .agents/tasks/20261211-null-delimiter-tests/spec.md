# Tests for null delimiters (`\left.`, `\right.`, `\middle.`)

- Status: Approved
- Task ID: 20261211-null-delimiter-tests
- Branch: agents/null-delimiter-tests

---

## 1. Objective

`\left.`, `\right.` and `\middle.` (the null delimiter `.`) already convert correctly, but only two tests touch them:
`\left. x \right\vert` (ConversionTests A18) and `\left\backslash x \right.` (LatexSymbolTests). Both null at once,
`\middle.`, `.` after `\bigl` and friends, nesting, macros, the approximate-conversion path, and errors are untested.
This task adds Core tests so that the current behavior cannot regress unnoticed. No production code changes.

## 2. Requirements

- R1: A null delimiter at `\left`, `\right` or `\middle` produces an `m:d` whose `begChr` / `endChr` / `sepChr`
  element is present with `m:val` equal to the empty string (an absent element would make Word draw parentheses or `|`).
- R2: The `.` is consumed as the delimiter and never appears in the output text, including when a digit follows
  (`\left.5` is a null delimiter followed by `5`, not the number `.5`).
- R3: After `\big`, `\bigl`, `\bigr`, `\bigm` and their `\Big…`, `\bigg…`, `\Bigg…` forms, `.` produces no visible character.
- R4: The null delimiter behaves the same through user macros, in nesting, and in approximate conversion.
- R5: Errors involving null delimiters are reported as for any other delimiter.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

Unchanged; the tests record the current behavior:

- `\left.` / `\right.` / `\middle.` → `m:begChr` / `m:endChr` / `m:sepChr` with `m:val=""`.
- `\bigl.` etc. → a run with empty text (no character).
- Unclosed `\left.` → `UnbalancedGroup`, like `\left(`.
- `\right.` / `\middle.` without a matching `\left` → the same error kind and position as `\right)` / `\middle|` in the same place.

### 3.3 Structure

- Project: `CorrectEqn.Core.Tests` only. New file `CorrectEqn.Core.Tests/NullDelimiterTests.cs`
  (`public sealed class NullDelimiterTests`, namespace `CorrectEqn.Core.Tests`).

## 4. Constraints

- Compatibility: no production code changes. If a test reveals a behavior different from 3.2, do not change
  production code: stop and report it.
- Dependencies: xUnit only; no new packages.
- Do not modify: anything outside `CorrectEqn.Core.Tests/NullDelimiterTests.cs`. Existing tests stay as they are.
- Conventions: follow `.editorconfig` and the analyzer settings; style of the existing test files (verbatim strings
  for LaTeX, `[Theory]` + `[InlineData]`, `XNamespace M` for the math namespace, small private helpers in the class).
- Design rules: code and comments in English; tests use xUnit only.

## 5. Non-goals

- Changing parser behavior, error messages, or the OMML for null delimiters.
- Refactoring or moving existing delimiter tests.
- Tests for non-null delimiters beyond what a case below needs.

## 6. Implementation freedom

- Helper methods and how the cases are grouped into `[Theory]` / `[Fact]` methods.
- How element text is read (concatenating `m:t` values is fine).

## 7. Acceptance criteria

Convert with `OmmlConverter.Convert(new LatexInput(source, MathMode.Display))` unless noted. "begChr ''" means the
`m:begChr` element exists and its `m:val` is the empty string (assert presence, not just a null attribute value).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\left. x \right.` | Exactly one `m:d`; begChr '' and endChr ''; no `sepChr`; one `m:e` with text `x` | R1 | Automated |
| A2 | `\left . x \right .` (space before the dot) | Same as A1 | R1 | Automated |
| A3 | `\left( a \middle. b \right)` | begChr `(`, sepChr '', endChr `)`; two `m:e` with texts `a`, `b` | R1 | Automated |
| A4 | `\left. a \middle\vert b \right.` | begChr '', sepChr `\|`, endChr ''; two `m:e` `a`, `b` | R1 | Automated |
| A5 | `\left.\frac{a}{b}\right\vert_{0}^{1}` | One `m:d` (begChr '', endChr `\|`) with an `m:f` inside its `m:e`, and the `m:d` is the base of an `m:sSubSup` with sub `0`, sup `1` | R1 | Automated |
| A6 | `\left.5\right.` and `\left.5.5\right.` | The `m:e` text is `5` and `5.5` respectively; the whole equation's text contains no `.` other than in `5.5` | R2 | Automated |
| A7 | `\left. \left( x \right) \right.` | Outer `m:d` begChr ''/endChr ''; its `m:e` holds the inner `m:d` with `(` / `)` and text `x` | R1, R4 | Automated |
| A8 | `\bigl. x \bigr\vert`, `\Bigl. x \Bigr\vert`, `\biggl. x \biggr\vert`, `\Biggl. x \Biggr\vert`, `\big. x`, `\bigm. x` | Equation text is `x\|` (or `x` for the last two); no `.` anywhere; no `m:d` | R3 | Automated |
| A9 | Macro `\newcommand\eval[1]{\left.#1\right\vert}`, source `\eval{x}` | `XNode.DeepEquals` with the conversion of `\left.x\right\vert` | R4 | Automated |
| A10 | `OmmlConverter.ConvertApproximately` on `\left. x \right.` and on `\left( a \middle. b \right)` | `XNode.DeepEquals` with `Convert` of the same source | R4 | Automated |
| A11 | `\left. x` | `LatexConversionException`, kind `UnbalancedGroup`, same position as for `\left( x` | R5 | Automated |
| A12 | `x \right.` and `x \middle.` | Same `Kind`, `Position` and `Detail` as `x \right)` and `x \middle\vert` respectively | R5 | Automated |
| A13 | `\left. x \right` (nothing after `\right`) | Same `Kind` and `Position` as `\left( x \right` | R5 | Automated |

Every case must fail if the behavior it covers breaks (for example, if `.` were emitted as a run, if `begChr` were
omitted, or if `.5` were read as a number).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it.

## 9. Open questions

- (none)
