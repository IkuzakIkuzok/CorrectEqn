# Environment options and row breaks

- Status: Approved
- Task ID: 20261212-environment-options
- Branch: agents/environment-options

---

## 1. Objective

Task 2 of the plan in docs/OMML-COVERAGE.md. Two pieces of amsmath syntax are converted silently wrong today:
- the vertical alignment option of `aligned` / `gathered` (`\begin{aligned}[t]`);
- the row-break forms `\\[length]` and `\\*`.

`\begin{aligned}[t]a\\b\end{aligned}` shows a literal `[t]`, `a\\[2pt]b` shows `[2pt]` at the start of the second row,
and `a\\*b` shows `∗`. The alignment option maps to an OMML property. The row spacing does not (Word has one spacing
per array, not per row), so it follows the approximate conversion policy.

## 2. Requirements

- R1: `aligned` and `gathered` accept the option `[t]`, `[b]` or `[c]` and align the array with the surrounding math
  as LaTeX does.
- R2: `\\*` is a row break like `\\`.
- R3: `\\[length]` (also `\\*[length]`) is rejected by strict conversion and converted as `\\` by approximate
  conversion, which lists the substitution.
- R4: README.md and README.ja.md describe R1–R3.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public API change. The work is in `CorrectEqn.Core`'s internal parser (`LatexParser`).

### 3.2 Behavioral contract

**Alignment option (R1).** Directly after `\begin{aligned}` or `\begin{gathered}`, a `[…]` group is read as the option.
- "Directly" allows whitespace and comments, as LaTeX's `\@ifnextchar` does. So `\begin{aligned} [t]` is the option too.
- The option runs from `[` to the first `]` outside braces and is not parsed as math. The task-1 helper reads options
  this way.

| Option (surrounding whitespace ignored) | `m:eqArrPr` | Word renders (checked) |
|---|---|---|
| none, `[c]` | unchanged from today: no `m:baseJc` | Array centered on the math axis |
| `[t]` | `m:baseJc m:val="top"` | First row on the surrounding baseline, display and inline |
| `[b]` | `m:baseJc m:val="bottom"` | Last row on the surrounding baseline, display and inline |

- `m:baseJc` comes first in `m:eqArrPr` (schema order: `baseJc`, `maxDist`, …, `ctrlPr`). When no other property is
  present, `m:eqArrPr` contains only `m:baseJc` (plus `m:ctrlPr` when colored).
- Use `bottom`, not `bot`: Word drops `bot` and `center` from the stored file.
- Any other value (`[x]`, `[]`, `[top]`) raises `UnsupportedEnvironment` with detail `<name>[<value, trimmed>]` (e.g.
  `aligned[x]`), in strict and approximate conversion alike. An invalid option is an input error, like an invalid
  `\smash` option. LaTeX tests only a single `t` or `b` and centers anything else, so these inputs are almost certainly
  mistakes.
- An option without its closing `]` raises `UnclosedOptionalArgument`.
- Other environments keep reading a `[` after `\begin{…}` as content, as today and as in LaTeX (`split`, `align`,
  `gather`, matrices, `cases` take no such option; `array` is task 4).

**Row breaks (R2, R3).** These apply wherever `\\` ends a row today:
- `align`, `align*`, `gather`, `gather*`, `aligned`, `gathered`, `split`;
- the matrix environments and `cases`.

Right after a `\\` that ends a row:
1. An optional `*` is consumed. `\\*` asks LaTeX not to break the page there. Word never splits an equation array
   across pages (checked: an 80-row array moved whole to the next page), so `\\*` is reproduced exactly and is
   converted silently as `\\`.
2. An optional `[…]` group is then read, as for the alignment option: whitespace and comments may come before it, and
   its content is not parsed. This follows amsmath, where `\\ [2pt]` is also a length. README tells users to write
   `\\ {[}…` for a row that starts with a bracket.

With a `[…]` group present:
- Strict conversion raises `UnsupportedCommand` at the position of `\\`, with detail `\\[` + the group's raw content +
  `]` (e.g. `\\[2pt]`, also for `\\*[2pt]`). The detail is the form as written rather than only the command name,
  because `\\` itself is supported.
- Approximate conversion drops the group, so the result is identical to the input without it. It records one
  `Approximation` per conversion, however many groups occur: Command `\\`, Original `\\[…]` (`…` is U+2026),
  Replacement `\\`.
  - The entry joins the parser's existing approximation list (colors and task 1's options), ordered by position of
    its first occurrence.
- An unclosed group (`\\[2pt` at the end) raises `UnclosedOptionalArgument` in both modes.

A trailing break before `\end` stays as today: `a\\[2pt]\end{aligned}` (approximate) and `a\\*\end{aligned}` give
the same result as `a\\\end{aligned}`, without an extra empty row.

Numbering, `\tag`, `\notag` and `\label` of rows are unaffected by `*` and `[…]`.

`\\` outside these environments keeps today's behavior (`MisplacedToken`).

**Why row spacing is not mapped.** `m:eqArrPr` / `m:mPr` have `rSpRule` / `rSp`, but they set one spacing for every
row of the array, while `\\[length]` adds space after one row. An exact mapping would need Word's default row pitch
for the font and content, which the converter does not know. Even a uniform length on every row is therefore not
mapped (see 5. Non-goals).

**Other contracts.**
- Colors apply through the existing handling; `m:eqArrPr` keeps its order with `m:ctrlPr` last.
- The caret-based locator (`LatexMathLocator`) already reads `\\` as one token, so `\\[` inside `\[ … \]` does not
  start a display delimiter. A test pins this (A16).
- Thread safety, ownership, null handling: not affected.

### 3.3 Structure

- Project: `CorrectEqn.Core`, `LatexParser.cs` (`Environment`, the row loop, the approximation display in `Parse`);
  tests in `CorrectEqn.Core.Tests`.
- Reuse the task-1 option reader (`RawOptionalArgument`) and approximation recording (`parserApproximations`).

## 4. Constraints

- Compatibility: inputs that convert today without `[` after `\begin{aligned}` / `\begin{gathered}`, without `\\*`
  and without `[` after `\\` convert exactly as before. The changed inputs produced visibly wrong output before, and no
  existing test covers them (checked by grep).
- Dependencies: none new. Core depends only on the BCL; tests use xUnit only.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no change to the add-in project.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's built-in LaTeX build-up.
  - Code and comments in English. No user-facing strings in Core (approximation display strings are LaTeX).
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Do not edit `tools/`, `docs/` or `.agents/` (Claude maintains them). README.md and README.ja.md are edited by
  Codex (R4).

## 5. Non-goals

- Mapping `\\[length]` to `rSpRule` / `rSp`, even when every row has the same length.
- `\jot`, `\arraystretch`, `\setlength`, `\addlinespace`, `\vspace` inside environments (`\vspace` keeps its
  approximation).
- Options of other environments (`alignedat`, `array`, `pmatrix*`, `multlined`), and `\\` outside environments.
- Refactoring the environment parser beyond what this needs.

## 6. Implementation freedom

- Names and splitting of private methods.
- Test class placement and naming.
- Record each decision as one line in the final report under "Decisions".

## 7. Acceptance criteria

"Strict" is `OmmlConverter.Convert`; "approximate" is `OmmlConverter.ConvertApproximately`. Assertions are structural
(element names, `m:val`, run texts) or `XNode.DeepEquals` against another conversion.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\begin{aligned}[t]a&=b\\c&=d\end{aligned}`, inline and display | `m:eqArr` whose `m:eqArrPr` holds `m:baseJc` = `top`; run texts contain no `[`, `t`, `]` | R1 | Automated |
| A2 | Same with `[b]` | `m:baseJc` = `bottom` | R1 | Automated |
| A3 | `[c]`, `[ t ]`, `\begin{aligned} [t]`, `\begin{aligned}%c` + newline + `[t]` | `[c]` deep-equals no option; the others deep-equal `[t]` | R1 | Automated |
| A4 | `\begin{gathered}[t]a\\b\end{gathered}`, `[b]`, `[c]` | As A1–A3 for `gathered` | R1 | Automated |
| A5 | `\begin{aligned}[x]a\end{aligned}`, `[]`, `[top]`, strict and approximate | `UnsupportedEnvironment`, detail `aligned[x]` / `aligned[]` / `aligned[top]` | R1 | Automated |
| A6 | `\begin{aligned}[t a\end{aligned}` | `UnclosedOptionalArgument` | R1 | Automated |
| A7 | `\begin{align}x=\begin{aligned}[t]a\\b\end{aligned}\end{align}` (display) | Outer `m:eqArr` keeps `maxDist` and its number; inner `m:eqArrPr` is exactly `baseJc` = `top` | R1 | Automated |
| A8 | `\textcolor{red}{\begin{aligned}[b]a\\b\end{aligned}}` | `m:eqArrPr` children in order `baseJc`, `ctrlPr` | R1 | Automated |
| A9 | `\begin{split}[t]a\end{split}`, `\begin{pmatrix}[t]\end{pmatrix}` | Unchanged: `[t]` is content, as today | R1 | Automated |
| A10 | `\\*` in `aligned`, `align`, `gather`, `split`, `pmatrix`, `cases`; also `\\ *` | Deep-equals the same input with `\\` | R2 | Automated |
| A11 | Strict: `a\\[2pt]b`, `a\\*[2pt]b`, `a\\ [2pt]b` in `aligned`; `a\\[1ex]b` in `pmatrix` | `UnsupportedCommand`, detail `\\[2pt]` (`\\[1ex]`), position of the `\\` | R3 | Automated |
| A12 | Approximate: each input of A11, plus `cases`, `align`, `gather`, `split`, `gathered`, and `\\[{]}]` | Deep-equals strict conversion of the input with the group removed; one entry (`\\`, `\\[…]`, `\\`) | R3 | Automated |
| A13 | Approximate: `\begin{aligned}a\\[2pt]b\\[3pt]c\end{aligned}` | One `\\` entry | R3 | Automated |
| A14 | Approximate: `\begin{aligned}a\\[2pt]\end{aligned}`; strict: `a\\*\end{aligned}` | Deep-equal `\begin{aligned}a\\\end{aligned}` (no empty row) | R2, R3 | Automated |
| A15 | `\begin{aligned}a\\[2pt` | `UnclosedOptionalArgument`, strict and approximate | R3 | Automated |
| A16 | `LatexMathLocator` on `x \[ \begin{aligned}a\\[2pt]b\end{aligned} \] y` with the caret inside | Finds the whole `\[ … \]` | 3.2 | Automated |
| A17 | Approximate: `\begin{align}a\\[2pt]b\label{x}\end{align}` (display) | Two rows, both numbered; the label bookmark on the second row as without the group | R3 | Automated |
| A18 | Approximate: `\color{red!50}x\begin{aligned}a\\[2pt]b\end{aligned}` and the reverse order | Entries ordered `\color`, `\\` and `\\`, `\color` | R3 | Automated |
| M1 | Render check in Word | `[t]` / `[b]` aligned and gathered, inline and display, next to `x=` and inside a numbered `align`: first / last row on the baseline. Approximated `\\[2pt]` renders as `\\` | R1, R3 | Claude (hidden Word) |
| M2 | Approximate dialog in Word | `\[ \begin{aligned}a\\[2pt]b\end{aligned} \]`: the dialog lists `\\[…] → \\`; Yes inserts two rows | R3 | Manual: convert in Word, answer Yes |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here; Claude runs those and M1. M2 is checked by the human in Word.

## 9. Open questions

-
