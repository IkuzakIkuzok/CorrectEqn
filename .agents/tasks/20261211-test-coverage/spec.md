# Tests for untested symbols, structures and error paths

- Status: Approved
- Task ID: 20261211-test-coverage
- Branch: agents/test-coverage

---

## 1. Objective

A coverage audit (2026-12-11) found Core behavior that converts correctly today but that no test would catch if it
broke. The tables added by later tasks (AMS symbols, LaTeX symbols) are tested entry by entry, but the original tables
from 20261209-latex-to-omml are only sampled: 78 of their symbol entries, half of the large operators, most function
names and accents, and the upright style of 9 of the 11 upper-case Greek letters have no test. A few structures and
error paths have no test at all. This task adds Core tests for them. No production code changes.

## 2. Requirements

- R1: Every symbol listed in 7.1 converts to one run with exactly the listed code point.
- R2: Every upper-case Greek letter listed in 7.2 is upright (`m:sty` = `p`).
- R3: Every large operator in 7.3 produces an `m:nary` with the listed character and the default limit placement.
- R4: Every accent in 7.4 produces an `m:acc` with the listed combining character.
- R5: Every function name in 7.5 produces an upright `m:func`; the limit-style names put a subscript under the name.
- R6: The structures in 7.6 and the errors in 7.7 behave as listed.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

Unchanged. The expected values in section 7 record the current behavior; they were read from the current tables
and checked against the standard Unicode characters for each LaTeX command.

### 3.3 Structure

- Project: `CorrectEqn.Core.Tests` only. New file `CorrectEqn.Core.Tests/CoverageTests.cs`
  (`public sealed class CoverageTests`, namespace `CorrectEqn.Core.Tests`).
- Write the expected data as literal `TheoryData` in the test file (command and code point written out, as in
  `LatexSymbolTests.Symbols`), with a comment saying it was copied from this spec and is independent of the
  production tables. Do not read `LatexSymbols` (it is internal anyway) or generate expectations from production code.

## 4. Constraints

- Compatibility: no production code changes. If a test shows behavior different from section 7, do not change
  production code and do not adjust the expectation: stop and report the case.
- Dependencies: xUnit only; no new packages.
- Do not modify: anything outside `CorrectEqn.Core.Tests/CoverageTests.cs`. Existing tests stay as they are, even
  where a new case overlaps one.
- Conventions: follow `.editorconfig` and the analyzer settings, and the style of `LatexSymbolTests.cs`
  (`[Theory]` + `[MemberData]`/`[InlineData]`, verbatim strings for LaTeX, `XNamespace M` for the math namespace,
  small private helpers).
- Design rules: code and comments in English. In the test data, write code points as `0x…` integers (as in
  `LatexSymbolTests`), not as literal characters.

## 5. Non-goals

- Changing any mapping, even one that looks questionable (for example `\varnothing` and `\emptyset` share U+2205,
  `\rvert` is U+007C). Record, do not fix.
- Moving, merging or rewriting existing tests.
- Tests for the add-in project (selection handling, insertion, UI strings).

## 6. Implementation freedom

- Helper methods and how cases are grouped into test methods.
- Mode used for conversion where the case does not name one (Inline unless the case needs Display).

## 7. Acceptance criteria

Unless noted, convert with `OmmlConverter.Convert(new LatexInput(source, MathMode.Inline))`. "Text" means the
concatenated `m:t` values.

### 7.1 Symbols (R1)

For each row: source is the command alone. The `m:oMath` has exactly one child, an `m:r` whose single `m:t` is the
code point. For the rows marked *rel*, also `\sum_i a_i <command> b` gives three children: the `m:nary` (operand
`a_i`), the relation run, and `b` (the same check as `LatexSymbolTests.AssertRelationBoundary`).

| Command | Code point | | Command | Code point | | Command | Code point |
|---|---|---|---|---|---|---|---|
| `\beta` | 03B2 | | `\gamma` | 03B3 | | `\delta` | 03B4 |
| `\zeta` | 03B6 | | `\eta` | 03B7 | | `\theta` | 03B8 |
| `\iota` | 03B9 | | `\kappa` | 03BA | | `\lambda` | 03BB |
| `\nu` | 03BD | | `\omicron` | 03BF | | `\rho` | 03C1 |
| `\sigma` | 03C3 | | `\tau` | 03C4 | | `\upsilon` | 03C5 |
| `\chi` | 03C7 | | `\psi` | 03C8 | | `\omega` | 03C9 |
| `\vartheta` | 03D1 | | `\varpi` | 03D6 | | `\varrho` | 03F1 |
| `\varsigma` | 03C2 | | `\mp` | 2213 | | `\times` | 00D7 |
| `\ast` | 2217 | | `\oplus` | 2295 | | `\ominus` | 2296 |
| `\otimes` | 2297 | | `\cap` | 2229 | | `\cup` | 222A |
| `\wedge` | 2227 | | `\land` | 2227 | | `\lor` | 2228 |
| `\lnot` | 00AC | | `\notin` | 2209 *rel* | | `\perp` | 27C2 *rel* |
| `\gets` | 2190 *rel* | | `\longrightarrow` | 27F6 *rel* | | `\longleftarrow` | 27F5 *rel* |
| `\Longrightarrow` | 27F9 *rel* | | `\Longleftrightarrow` | 27FA *rel* | | `\mapsto` | 21A6 *rel* |
| `\implies` | 27F9 *rel* | | `\iff` | 27FA *rel* | | `\uparrow` | 2191 *rel* |
| `\downarrow` | 2193 *rel* | | `\partial` | 2202 | | `\nabla` | 2207 |
| `\forall` | 2200 | | `\emptyset` | 2205 | | `\varnothing` | 2205 |
| `\hbar` | 210F | | `\ell` | 2113 | | `\Re` | 211C |
| `\Im` | 2111 | | `\aleph` | 2135 | | `\angle` | 2220 |
| `\prime` | 2032 | | `\ldots` | 2026 | | `\vdots` | 22EE |
| `\ddots` | 22F1 | | `\lfloor` | 230A | | `\rfloor` | 230B |
| `\lceil` | 2308 | | `\rceil` | 2309 | | `\_` | 005F |

Delimiter names (also R1): `\left<begin> x \right<end>` gives one `m:d` with these `begChr` / `endChr` values and
`m:e` text `x`:

| Source | begChr | endChr |
|---|---|---|
| `\left\lfloor x \right\rfloor` | 230A | 230B |
| `\left\lceil x \right\rceil` | 2308 | 2309 |
| `\left\lvert x \right\rvert` | 007C | 007C |
| `\left\lVert x \right\rVert` | 2016 | 2016 |

### 7.2 Upper-case Greek (R2)

`\Gamma` 0393, `\Delta` 0394, `\Theta` 0398, `\Lambda` 039B, `\Xi` 039E, `\Pi` 03A0, `\Sigma` 03A3, `\Upsilon` 03A5,
`\Phi` 03A6, `\Psi` 03A8, `\Omega` 03A9: one run with that code point and exactly one `m:sty` with `m:val` = `p`.
Control: `\alpha` (03B1) has no `m:sty`.

### 7.3 Large operators (R3)

Source `<command>_{i=1}^{n} A`: the `m:oMath` has one child, an `m:nary` whose `chr` is the code point, `limLoc` is
the listed default, `sub` text `i=1`, `sup` text `n`, `e` text `A`.

| Command | Code point | limLoc | | Command | Code point | limLoc |
|---|---|---|---|---|---|---|
| `\sum` | 2211 | undOvr | | `\prod` | 220F | undOvr |
| `\coprod` | 2210 | undOvr | | `\int` | 222B | subSup |
| `\iint` | 222C | subSup | | `\iiint` | 222D | subSup |
| `\iiiint` | 2A0C | subSup | | `\oint` | 222E | subSup |
| `\bigcup` | 22C3 | undOvr | | `\bigcap` | 22C2 | undOvr |
| `\bigoplus` | 2A01 | undOvr | | `\bigotimes` | 2A02 | undOvr |
| `\bigodot` | 2A00 | undOvr | | `\bigsqcup` | 2A06 | undOvr |
| `\biguplus` | 2A04 | undOvr | | `\bigvee` | 22C1 | undOvr |
| `\bigwedge` | 22C0 | undOvr | | | | |

### 7.4 Accents (R4)

Source `<command>{x}`: one child, an `m:acc` whose `chr` is the code point and whose `e` text is `x`.

`\hat` 0302, `\widehat` 0302, `\bar` 0305, `\tilde` 0303, `\widetilde` 0303, `\vec` 20D7, `\dot` 0307, `\ddot` 0308,
`\acute` 0301, `\grave` 0300, `\breve` 0306, `\check` 030C, `\mathring` 030A, `\dddot` 20DB, `\ddddot` 20DC.

### 7.5 Function names (R5)

- Every name in `sin cos tan cot sec csc arcsin arccos arctan sinh cosh tanh log ln lg exp det dim ker deg gcd arg hom`:
  source `\<name> x` gives one child, an `m:func` whose `fName` text is the name with `m:sty` = `p` on its run, and
  whose `e` text is `x`.
- Every name in `lim max min sup inf liminf limsup Pr`: source `\<name>_{n} x` gives one `m:func` whose `fName` holds
  an `m:limLow` with `e` text = the name (upright) and `lim` text `n`, and whose `e` text is `x`.
- Every name in the first list with `_{n}`: `\<name>_{n} x` puts the subscript on the name as an `m:sSub` inside
  `fName` (no `m:limLow`).

### 7.6 Structures (R6)

| ID | Source | Expected |
|---|---|---|
| S1 | `\underline{AB}` | One `m:bar` with `pos` = `bot`, `e` text `AB` |
| S2 | `\stackrel{!}{=}` | `XNode.DeepEquals` with `\overset{!}{=}`; one `m:limUpp`, `lim` text `!`, `e` text `=` |
| S3 | `\begin{gathered}a\\b\end{gathered}` (Inline) | One `m:eqArr` without `m:eqArrPr`, two `m:e` with texts `a`, `b`, no `&` runs, no field runs |
| S4 | `\left/ x \right/` | One `m:d`, begChr `/`, endChr `/`, `e` text `x` |
| S5 | `a\big/b` | Text `a/b`, no `m:d` |
| S6 | `a\biggm\vert b` and `a\Biggm\vert b` | Text `a\|b`, no `m:d` |
| S7 | `𝑥` (U+1D465 as a surrogate pair) and `a𝑥` | One run per character; the `𝑥` run's text is the two-unit string U+1D465 |

### 7.7 Errors (R6)

Each throws `LatexConversionException` with the listed kind and exact position.

| ID | Call | Kind | Position |
|---|---|---|---|
| E1 | Convert `"a\u0001b"` | MisplacedToken | 1 |
| E2 | Convert `"a\uD835"` (lone high surrogate at the end) | MisplacedToken | 1 |
| E3 | Convert `"\uDC00a"` (lone low surrogate) | MisplacedToken | 0 |
| E4 | Convert `"a\uD835b"` (high surrogate not followed by a low one) | MisplacedToken | 1 |
| E5 | Convert `\begin{pmatrix}a\tag{1}\end{pmatrix}` in Display | MisplacedToken | 16 (the `\tag`) |
| E6 | Convert `\begin{cases}a\notag\end{cases}` in Display | MisplacedToken | 14 (the `\notag`) |
| E7 | Convert `\begin{equation}a\\b\end{equation}` in Display | MisplacedToken | 17 (the `\\`) |
| E8 | `LatexInputReader.Read("  ", true)` | Empty | 2 |
| E9 | `LatexInputReader.Read("$ $", true)` | Empty | 1 |
| E10 | `LatexInputReader.Read(" \\[ \\] ", true)` (i.e. ` \[ \] `) | Empty | 3 |
| E11 | `LatexInputReader.Read("$$a$$", false)` | DisplayRequiresWholeParagraph | 2 |
| E12 | `LatexInputReader.Read(@" \[a\]", false)` | DisplayRequiresWholeParagraph | 3 |
| E13 | `LatexInputReader.Read(@"\begin{align}a\end{align}", false)` | DisplayRequiresWholeParagraph | 0 |

Every case must fail if the behavior it covers breaks (for example, a changed code point, a dropped upright style, a
lost limit placement, or a moved error position).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it.

## 9. Open questions

- (none)
