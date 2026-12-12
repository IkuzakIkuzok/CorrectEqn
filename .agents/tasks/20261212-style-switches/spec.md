# Math style switches

- Status: Approved
- Task ID: 20261212-style-switches
- Branch: agents/style-switches

---

## 1. Objective

Task 3 of the plan in docs/OMML-COVERAGE.md. LaTeX's math style switches change how the rest of a group is set:
- `\scriptstyle` and `\scriptscriptstyle` are rejected today;
- `\displaystyle` and `\textstyle` are silently ignored;
- `smallmatrix` is rejected;
- the style option of `\mathrlap` / `\mathllap` / `\mathclap` is dropped.

OMML has one related property, `m:argSz` on a `m:box`'s argument, which changes only the size level. Where size is all
that a switch changes in Word's rendering, the switch is converted exactly. Where it is not (fractions and large
operators, whose layout Word decides from the equation mode), the converter applies the size and follows the
approximate conversion policy, instead of ignoring the switch silently.

## 2. Requirements

- R1: `\displaystyle`, `\textstyle`, `\scriptstyle`, `\scriptscriptstyle` switch the style for the rest of the
  enclosing group, as in LaTeX. The converter emits the size change as `m:argSz`.
- R2: A switch whose effect Word cannot reproduce (3.2, "Reproducibility") is rejected by strict conversion. Approximate
  conversion applies the size change and lists the switch once.
- R3: `\dfrac`, `\tfrac`, `\dbinom`, `\tbinom` set the style of the fraction itself and follow R1/R2.
- R4: `smallmatrix` is supported: a matrix whose cells are in script style.
- R5: A style command given as the option of `\mathrlap` / `\mathllap` / `\mathclap` applies to the argument.
- R6: The approximation dialog shows style entries with their own wording; README.md and README.ja.md describe R1–R5.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

One addition to `CorrectEqn.Core`, so the dialog can tell how much of a style switch was kept:

```csharp
public enum ApproximationKind
{
    Replacement,      // Original is replaced by Replacement (every entry outside 3.2's style rules)
    StyleSizeOnly,    // the size change is applied, the layout change is not
    StyleSizePartly,  // only part of the size change is applied
    StyleNotApplied,  // nothing of the switch is applied
}

public sealed class Approximation
{
    public ApproximationKind Kind { get; }  // new; the internal constructor takes it, defaulting to Replacement
    // Command, Original, Replacement unchanged
}
```

The rest is in `CorrectEqn.Core`'s internal parser (`LatexParser`), the approximation table (`LatexApproximations`),
and two places in the add-in (`UiStrings`, `LatexSelectionConverter.ConfirmApproximation`).

### 3.2 Behavioral contract

**Styles and size levels.** The parser tracks LaTeX's current style: D (display), T (text), S (script),
SS (scriptscript). Size level: D and T are 0, S is 1, SS is 2. Cramped styles are not distinguished.

| Position | Style |
|---|---|
| Start of display math | D |
| Start of inline math | T |
| Sub/superscripts (`_`, `^`), limits of large operators and of `\lim`-type functions, `\prescript` scripts, labels of `\overset` / `\underset` / `\stackrel`, `\overbrace` / `\underbrace` (and bracket/paren variants), `\xrightarrow` / `\xleftarrow` | D, T → S; S, SS → SS |
| Numerator and denominator of `\frac`, `\binom`, `\sfrac`, `\nicefrac` | D → T; T → S; S, SS → SS |
| Numerator and denominator of `\dfrac` / `\dbinom` | T (the fraction itself is in D) |
| Numerator and denominator of `\tfrac` / `\tbinom` | S (the fraction itself is in T) |
| Numerator and denominator of `\cfrac` | D |
| Index of `\sqrt[n]` | SS |
| Cells of `matrix`, `pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`, `cases` | T |
| Cells of `smallmatrix` | S |
| Rows of `aligned`, `gathered`, `split`, `align(*)`, `gather(*)`, `equation(*)` | D |
| Content of `\boxed` | D |
| Everything else (`\sqrt` radicand, accents, `\left … \right`, `\textcolor`, `\phantom`, `\smash`, `\mathrlap`, …) | Unchanged |

**Switch scope.** A switch applies from its position to the end of the enclosing group, as in LaTeX:
- the group is `{…}`, a command argument, a matrix cell, an environment row, or the whole equation;
- in `aligned`, `align`, `split` rows, `&` also ends it: the text after `&` is back in the row's style (LaTeX sets each
  cell in its own group);
- in `\left … \middle … \right`, the switch continues after `\middle` up to `\right`; each later segment gets its own
  box (a box cannot span segments);
- a later switch in the same scope starts a new, nested scope.

**Output.** For a switch from current style C to target style X:
- argSz = level(C) − level(X) (for example T → S is −1, S → T is +1, T → SS is −2);
- if argSz ≠ 0, the scope's content is wrapped in
  `<m:box><m:e><m:argPr><m:argSz m:val="…"/></m:argPr>…</m:e></m:box>`;
- if argSz = 0 or the scope is empty, nothing is emitted for the switch itself;
- C = X is a no-op: no box and no approximation, whatever the scope contains, fractions and large operators
  included (`\[\displaystyle\frac ab\]`, `$\textstyle\sum_i a$`, `x_{\scriptstyle\frac ab}`, `\displaystyle` in
  `aligned` rows). The rules below apply only when C ≠ X.

Inside the scope the current style is X, so nested switches, scripts and fractions compute from X.

**Reproducibility.** Word's own rendering of content in a given style is the standard: the converter already maps
display math to Word display mode, inline math to inline mode, scripts to Word scripts, and so on, and accepts Word's
layout there. A switch is reproduced when Word renders the boxed scope as it renders the same content natively in
style X. Checked in Word (probe; see docs/WORD-BEHAVIOR.md after this task):
- Reproduced:
  - glyph size, including `\text`;
  - spacing around binary operators and relations: Word drops it at reduced size and restores it with +1, as LaTeX
    does in S/SS;
  - sub/superscript size and position (Word does not distinguish D and T scripts natively either);
  - radicals, accents, delimiters, `\lim` limits (Word always puts them below), phantoms;
  - two levels down (−2), and one level up (+1).
- Not reproduced:
  - fractions: a boxed fraction is drawn raised and with other part sizes than a native one, and +1 does not enlarge an
    inline fraction;
  - large operators: limit placement and symbol size follow the equation mode, not the box;
  - matrices, `cases`, the `aligned` family and `\boxed`: their content has a fixed style in LaTeX, but the box
    resizes it in Word;
  - +2: Word enlarges by at most one level (from SS, +1 and +2 both give S size).
  - A matrix in SS with +1 jumps to full size, not to S.

So a switch from C to X (C ≠ X) is **not reproducible** when any of these holds:
1. its scope contains a fraction or a binomial coefficient: `\frac`, `\dfrac`, `\tfrac`, `\cfrac`, `\binom`,
   `\dbinom`, `\tbinom`, `\sfrac`, `\nicefrac`;
2. D-ness changes (exactly one of C and X is D), and the scope contains a large operator (`\sum`, `\int`, … — the `m:nary`
   commands);
3. argSz ≠ 0, and the scope contains a matrix environment other than `smallmatrix`, `cases`, `aligned` / `gathered` /
   `split`, or `\boxed` (`smallmatrix` sets its own style from the tracked one; see below);
4. argSz = +2.

How much the approximate output keeps, recorded as the entry's `Kind`:
- argSz = 0 (D ↔ T): nothing is emitted, so `StyleNotApplied`;
- argSz = −2, −1 or +1: the box gives the size, so `StyleSizeOnly`;
- argSz = +2: Word applies one level, so `StyleSizePartly`.

"Contains" means anywhere inside the scope, at any depth. This is conservative: for example, a fraction inside a
matrix cell counts. A false positive costs one dialog entry; a false negative would ignore part of the switch silently.

Elements not listed are reproduced by the box. In particular, `$\displaystyle x^2$` and `$\displaystyle\lim_{n\to\infty} a_n$`
convert exactly (Word renders them as in display math), while `$\displaystyle\sum_{i=1}^n a_i$` and
`$\displaystyle\frac{a}{b}$` are not reproducible.

**Strict and approximate conversion.** For a switch that is not reproducible:
- strict conversion raises `UnsupportedCommand` at the position of the switch, with detail the command (`\scriptstyle`,
  `\dfrac`, …); when several are not reproducible, it reports the one that starts first in the source, even if a
  nested one is detected earlier;
- approximate conversion emits the same output as a reproducible switch (box with argSz when ≠ 0) and records one
  `Approximation` per command and kind: Command and Original = the command (e.g. `\displaystyle`), Replacement =
  `""`, Kind as above;
- entries join the parser's approximation list, ordered by first position. They are deduplicated by command and kind,
  so `$\displaystyle\frac ab + x_{\displaystyle\frac ab}$` lists `\displaystyle` twice: not applied, size only. Other
  entries keep deduplication by command.

**Fraction variants (R3).**
- `\dfrac{a}{b}` behaves as `{\displaystyle\frac{a}{b}}`, and `\tfrac` as `{\textstyle\frac{a}{b}}`; `\dbinom` /
  `\tbinom` likewise with `\binom`.
- Their content always contains a fraction (rule 1), so they are reproducible only when they do not change the style:
  `\dfrac` in D and `\tfrac` in T give the same XML as `\frac`.
- Otherwise:
  - strict conversion raises `UnsupportedCommand` with detail `\dfrac` / `\tfrac` / `\dbinom` / `\tbinom`;
  - approximate conversion gives `\frac` / `\binom` wrapped in the box when argSz ≠ 0 (e.g. `\dfrac` in S), and records
    the command with Original = the command.
  - When argSz = 0 (`\dfrac` in T, `\tfrac` in D), the entry is Kind `Replacement` with Replacement `\frac` / `\binom`,
    which says exactly what was converted. Otherwise Kind and an empty Replacement follow the switch rules.
- `\cfrac` keeps today's output (see 5. Non-goals).

**smallmatrix (R4).**
- `\begin{smallmatrix}…\end{smallmatrix}` parses like `matrix` (cells, `&`, row breaks and their task-2 options) and
  gives the same `m:m`.
- amsmath sets every cell in `\scriptstyle`, an absolute style. Word sizes a matrix's cells like the position the
  matrix is in (checked: in a subscript, the cells are at script size). So the cells are a switch from C, the style
  at `\begin{smallmatrix}` as tracked (outer switches included), to S, with the same rules:

| C | Output | Reproducible |
|---|---|---|
| D | `m:m` in box(−1) | Unless a cell has a fraction (rule 1) or a large operator (rule 2) |
| T | `m:m` in box(−1) | Unless a cell has a fraction (rule 1) |
| S | `m:m`, no box | Always (no-op): same as `matrix` there |
| SS | `m:m`, no box | Never: +1 on a matrix in SS gives full size in Word (checked), so no box is emitted and the cells stay at SS; Kind `StyleNotApplied` |

- When not reproducible:
  - strict conversion raises `UnsupportedEnvironment` at `\begin`, detail `smallmatrix`;
  - approximate conversion records Command and Original `\begin{smallmatrix}`, Replacement `""`, with Kind
    `StyleSizeOnly` (C = D, T) or `StyleNotApplied` (C = SS).
- It takes no option. Its column and row spacing are Word's matrix defaults: amsmath's tighter spacing is not mapped.
- Since its size comes from the tracked style, rule 3 does not count it: `\scriptstyle\begin{smallmatrix}a\end{smallmatrix}`
  in inline math gives the box of the switch around an unboxed `m:m`, both reproducible.

**Style option of `\mathrlap` / `\mathllap` / `\mathclap` (R5).** mathtools sets the argument as `#1{#2}`, so the
option is placed before the argument:
- `\mathrlap[opt]{x}`, with `opt` trimmed equal to `\displaystyle`, `\textstyle`, `\scriptstyle` or
  `\scriptscriptstyle`, converts as `\mathrlap{opt x}`: the switch applies to the argument by the rules above, and no
  `\mathrlap` approximation is recorded.
- An empty or whitespace-only option `[]` converts as no option.
- Any other option keeps today's behavior: dropped, with the `\mathrlap[…]{x}` approximation.
- `\mathllap` / `\mathclap` stay approximations. Their `LatexApproximations` definition becomes `[2][]{{#1{#2}}}`, so the
  option text is typeset before the argument, as in mathtools, and a style command in it switches the style. The
  approximation entry is unchanged (`\mathllap{x}` → `x`).

**Dialog wording (R6).**
- `ConfirmApproximation` shows `Original → <text>`, where the text depends on Kind:

| Kind | Text | Japanese | English |
|---|---|---|---|
| `Replacement` | as today: Replacement, or `ApproximationRemoved` when empty | | |
| `StyleSizeOnly` | new `UiStrings.ApproximationStyleSizeOnly` | `（文字の大きさだけ反映）` | `(text size only)` |
| `StyleSizePartly` | new `UiStrings.ApproximationStyleSizePartly` | `（文字の大きさの変化を一部だけ反映）` | `(text size change partly applied)` |
| `StyleNotApplied` | new `UiStrings.ApproximationStyleNotApplied` | `（反映されません）` | `(not applied)` |

**Other contracts.**
- `\scriptstyle` and `\scriptscriptstyle` become built-in, so `\newcommand` rejects them.
- Colors: a box is a structure the existing color handling already knows; `\color` and switches are independent.
- Number runs are not merged across a box boundary.
- Thread safety, ownership, null handling: not affected.

### 3.3 Structure

- `CorrectEqn.Core/ApproximateConversion.cs`: `ApproximationKind` and `Approximation.Kind`.
- `CorrectEqn.Core/LatexParser.cs`: style state, switch handling in the sequence loop (like `\color`), style
  transitions at the constructs in the table, the reproducibility checks, display strings.
- `CorrectEqn.Core/LatexSymbols.cs`: `smallmatrix` in the environment list.
- `CorrectEqn.Core/LatexApproximations.cs`: the `\mathllap` / `\mathclap` definitions.
- `CorrectEqn/UiStrings.cs`, `CorrectEqn/LatexSelectionConverter.cs`: the dialog wording.
- Tests in `CorrectEqn.Core.Tests`.

## 4. Constraints

- Compatibility: `Approximation` gains a property only; existing entries are Kind `Replacement`. Inputs without `\displaystyle`, `\textstyle`, `\dfrac`, `\dbinom`, `\mathrlap[`, `\mathllap[`,
  `\mathclap[` convert exactly as before.
  - `\tfrac` / `\tbinom` in inline math and `\dfrac` / `\dbinom` in display math are unchanged.
  - Existing test lines that change (checked by grep):
    - `ConversionTests.cs:63`: `\dfrac12`, inline, becomes an approximation;
    - `ExactCommandTests.cs:15` and `:33`: `\dbinom`, inline, likewise;
    - `LeafCommandTests.cs:144–148`: the `\mathrlap` / `\mathllap` / `\mathclap` style options.
  - Update these to the new contract. `ConversionTests.cs:198` (`\displaystyle a\textstyle\label{test}`, inline) and
    `ExactCommandTests.cs:16`, `:34` (`\tbinom`, inline) keep passing unchanged.
- Dependencies: none new. Core depends only on the BCL; tests use xUnit only.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; the add-in change is limited to the dialog wording.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's built-in LaTeX build-up.
  - Code and comments in English. User-facing strings live in `UiStrings` (Japanese and English).
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Do not edit `tools/`, `docs/` or `.agents/` (Claude maintains them). README.md and README.ja.md are edited by
  Codex (R6).

## 5. Non-goals

- `\cfrac`'s own style (its numerator and denominator are D; Word's nested display fractions already resemble it), and
  `\cfrac`'s alignment option.
- Emulating a D or T fraction with boxed numerator and denominator (possible follow-up; needs its own Word probe).
- `\mathchoice`, `\mathpalette`, `\boxed`'s own D style, `\text` with nested math.
- `psmallmatrix` and the other mathtools small matrices; amsmath's smallmatrix spacing.
- Font size commands (`\tiny`, `\large`, …) and `\big`-family sizes.
- Refactoring the parser beyond what this needs.

## 6. Implementation freedom

- How the style state, scope and "contains" checks are kept (fields, parameters, flags collected while parsing).
- Names and splitting of private methods; test class placement and naming.
- Record each decision as one line in the final report under "Decisions".

## 7. Acceptance criteria

"Strict" is `OmmlConverter.Convert`; "approximate" is `OmmlConverter.ConvertApproximately`. "box(n)[…]" is the box
of 3.2 with argSz n. Assertions are structural or `XNode.DeepEquals` against another conversion.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Inline `a+\scriptstyle b+c`; display same | `a`, `+`, then box(−1) holding `b+c` | R1 | Automated |
| A2 | Inline `\scriptscriptstyle x`; `x_{\scriptscriptstyle y}`; `x_{\textstyle y}`; `x_{\displaystyle y}` | box(−2)[x]; box(−1)[y] in the subscript; box(+1)[y]; box(+1)[y] | R1 | Automated |
| A3 | No-ops: display `\displaystyle x`; inline `\textstyle x`; `x_{\scriptstyle y}`; `\begin{aligned}\displaystyle a\end{aligned}` | Deep-equal the input without the switch; no approximation | R1 | Automated |
| A3b | No-ops with fractions and large operators, strict: display `\displaystyle\frac ab`, `\displaystyle\sum_i a`; inline `\textstyle\frac ab`, `\textstyle\binom ab`, `\textstyle\sum_i a`; `x_{\scriptstyle\frac ab}`; `x_{y_{\scriptscriptstyle\frac ab}}` | Convert without error; deep-equal the input without the switch | R1 | Automated |
| A4 | Inline `\displaystyle x^2`, `\displaystyle\lim_{n\to\infty}a_n`, `\displaystyle\sqrt{x}`; display `\textstyle x^2` | Deep-equal the input without the switch; no approximation in approximate conversion | R1 | Automated |
| A5 | Scope: `{\scriptstyle a}b`; `\textcolor{red}{\scriptstyle a}b`; `\sqrt{\scriptstyle a}b` | Only `a` is boxed; `b` is outside the box | R1 | Automated |
| A6 | `\begin{aligned}\scriptstyle a&=b\\c\end{aligned}` | Row 1: box(−1)[a], then `&`, `=`, `b` outside the box; row 2 unboxed | R1 | Automated |
| A7 | `\left(\scriptstyle a\middle|b\right)` | Both `m:e` of the `m:d` hold box(−1) | R1 | Automated |
| A8 | Nested: inline `\scriptstyle a\textstyle b`; `\scriptstyle a{\scriptscriptstyle b}c` | box(−1)[a, box(+1)[b]]; box(−1)[a, box(−1)[b], c] | R1 | Automated |
| A9 | Fraction rule: strict `\scriptstyle\frac ab`, inline `\displaystyle\frac ab`, display `\textstyle\binom ab`, inline `x_{\textstyle\sfrac12}` | `UnsupportedCommand`, detail the switch, position of the switch | R2 | Automated |
| A9b | Binomials count as fractions: strict `\scriptstyle\binom ab`, inline `\displaystyle\binom ab`; nested: inline `\scriptstyle\dbinom ab` | `UnsupportedCommand` with `\scriptstyle`, `\displaystyle`, `\scriptstyle` (the earlier of `\scriptstyle` and `\dbinom`); approximate for the last lists `\scriptstyle` then `\dbinom` | R2 | Automated |
| A10 | Approximate, same inputs as A9 | Output as if reproducible (box when argSz ≠ 0, none for D↔T); one entry each (switch, switch, `""`), Kind `StyleSizeOnly`, `StyleNotApplied`, `StyleNotApplied`, `StyleSizeOnly` | R2 | Automated |
| A10b | Approximate `\displaystyle\frac ab + x_{\displaystyle\frac ab}` (inline) | Two `\displaystyle` entries: `StyleNotApplied`, then `StyleSizeOnly` | R2 | Automated |
| A11 | Large operator rule: inline `\displaystyle\sum_{i}a`, display `\textstyle\int_0^1`, display `\scriptstyle\sum a` | Not reproducible (strict error, approximate entry) | R2 | Automated |
| A12 | Large operator without D-ness change: inline `\scriptstyle\sum_i a`, `x_{\textstyle\sum_i a}` | Reproducible: box(−1) / box(+1), no entry | R2 | Automated |
| A13 | Rule 3: `\scriptstyle\begin{pmatrix}a\end{pmatrix}`, `\scriptstyle\boxed{a}`, `\scriptstyle\begin{aligned}a\end{aligned}` (display); inline `\displaystyle\begin{pmatrix}a\end{pmatrix}` | First three not reproducible; the last is reproducible (argSz 0, no box) | R2 | Automated |
| A14 | Rule 4: `x_{y_{\textstyle z}}` | Not reproducible; approximate output box(+2)[z], Kind `StyleSizePartly` | R2 | Automated |
| A15 | Conservative depth: inline `\scriptstyle\begin{matrix}\frac ab\end{matrix}` | Not reproducible | R2 | Automated |
| A16 | One entry per command: approximate `\displaystyle\frac ab+\displaystyle\sum_i a`, and `\scriptstyle\frac ab\color{red!50}x` | One `\displaystyle` entry; entries ordered `\scriptstyle`, `\color` | R2 | Automated |
| A17 | `\dfrac ab` display, `\tfrac ab` inline, `\dbinom ab` display, `\tbinom ab` inline | Deep-equal `\frac ab` / `\binom ab` | R3 | Automated |
| A18 | `\dfrac ab` inline, `\tfrac ab` display, `\dbinom ab` inline, `\tbinom ab` display | Strict: `UnsupportedCommand` with the command; approximate: deep-equals `\frac` / `\binom`, entry (command, command, `\frac` / `\binom`), Kind `Replacement` | R3 | Automated |
| A19 | Approximate `x_{\dfrac ab}`; `x_{y_{\dfrac ab}}` | box(+1) around the fraction, entry (`\dfrac`, `\dfrac`, `""`) Kind `StyleSizeOnly`; box(+2), Kind `StyleSizePartly` | R3 | Automated |
| A20 | `\begin{smallmatrix}a&b\\c&d\end{smallmatrix}`, inline and display | box(−1)[`m:m` as `matrix` gives] | R4 | Automated |
| A20b | `x_{\begin{smallmatrix}a\end{smallmatrix}}`; `x_{\begin{smallmatrix}\frac ab\end{smallmatrix}}`; inline `\scriptstyle\begin{smallmatrix}a\end{smallmatrix}` | Strict, no box: deep-equal the same with `matrix`; the last is box(−1) of the switch around the unboxed `m:m` | R4 | Automated |
| A20c | `x_{y_{\begin{smallmatrix}a\end{smallmatrix}}}` | Strict `UnsupportedEnvironment` `smallmatrix`; approximate: same as `matrix` there (no box), entry Kind `StyleNotApplied` | R4 | Automated |
| A21 | `\begin{smallmatrix}\frac ab\end{smallmatrix}` inline; display `\begin{smallmatrix}\sum_i a\end{smallmatrix}` | Strict `UnsupportedEnvironment` `smallmatrix` at `\begin`; approximate: same output as the A20 form, entry (`\begin{smallmatrix}`, `\begin{smallmatrix}`, `""`), Kind `StyleSizeOnly` | R4 | Automated |
| A22 | `\begin{smallmatrix}a\\*b\end{smallmatrix}`, and `a\\[2pt]b` approximate | As `matrix` with task 2's rules | R4 | Automated |
| A23 | `\mathrlap[\scriptstyle]{x}`, `\mathrlap[ \textstyle ]{x}` inline, `\mathrlap[]{x}` | Deep-equal `\mathrlap{\scriptstyle x}`, `\mathrlap{x}`, `\mathrlap{x}`; no `\mathrlap` entry; strict accepts them | R5 | Automated |
| A24 | `\mathrlap[\scriptstyle]{\frac ab}` approximate | `\scriptstyle` entry only | R5 | Automated |
| A25 | `\mathrlap[x]{y}` | Unchanged: `\mathrlap[…]{x}` approximation | R5 | Automated |
| A26 | Approximate `\mathllap[\scriptstyle]{x}`, `\mathclap[\displaystyle]{x}` inline, `\mathllap{x}` | Deep-equal `{\scriptstyle x}`, `{x}`, `{x}`; single entry `\mathllap{x}` → `x` / `\mathclap{x}` → `x` | R5 | Automated |
| A27 | `\newcommand{\scriptstyle}{x}`, `\newcommand{\scriptscriptstyle}{x}` | Rejected as built-in (as for other built-in names) | 3.2 | Automated |
| A28 | Empty scope `{\scriptstyle}x`, `\scriptstyle` at the end | No box, no entry | R1 | Automated |
| A29 | Colors: `\color{red}\scriptstyle ab` | box(−1) whose runs carry the color as without the switch | R1 | Automated |
| M1 | Render check in Word | Converter output for A1, A2, A8, A12, A20, A23 renders at the expected sizes: inline and display, next to unswitched text | R1, R4, R5 | Claude (hidden Word) |
| A30 | Kind of existing entries: approximate `\color{red!50}x`, `\mathllap{x}`, `a\\[2pt]b` in `aligned` | Kind `Replacement` | 3.1 | Automated |
| M2 | Approximation dialog in Word | `$\scriptstyle\frac{a}{b}$` shows `\scriptstyle → （文字の大きさだけ反映）`; `$\displaystyle\frac{a}{b}$` shows `\displaystyle → （反映されません）`; `$\dfrac{a}{b}$` shows `\dfrac → \frac`; `$x_{y_{\textstyle z}}$` shows `\textstyle → （文字の大きさの変化を一部だけ反映）`. Yes inserts the equation each time | R6 | Manual: convert in Word, answer Yes |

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

- (Resolved) Q1: `\dfrac` / `\tfrac` / `\dbinom` / `\tbinom` are in scope (R3), as recommended.
