# Large operators with their own style in a display-style switch

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261217-style-operator-scope
- Branch: agents/style-operator-scope

---

## 1. Objective

Strict conversion rejects a switch to or from display style (`\textstyle` in display math, `\displaystyle` in text
style, ...) when any large operator is in its scope, because the switch changes an operator between its display form
and its inline form. An operator in a fraction's numerator or denominator, in a script or in a radical's degree has a
style of its own, which the switch does not make display or not, so it should not count. Today
`\textstyle\frac{\sum_i a}{2}` in display math is rejected although its conversion would be exactly that of
`\tfrac{\sum_i a}{2}`, which is accepted (follow-up recorded in 20261213-nested-frac, §5).

Success: such inputs convert exactly, with the same OMML as the existing exact spellings; every other input converts
as before.

## 2. Requirements

- R1: The large-operator condition of a style switch counts only the large operators that are set in the style the
  switch selects (its target style). A large operator whose style was set by something inside the switch (a fraction
  part, a script, a radical degree, an arrow label, a limit of `\underset` / `\overset`, `\boxed`, an environment's
  cells, `\dfrac`-type commands, a nested switch) is set in another style and does not count, unless that style
  happens to equal the target style (then it counts, as today).
- R2: All other conditions of a style switch are unchanged: the fraction condition, the fixed-style condition, the
  two-level enlargement, the `\dfrac` / `\dbinom` / `\cfrac` / `\tfrac` / `\tbinom` exception in full-size display,
  the kinds of approximation, and `\sideset`.
- R3: A switch that now passes produces no approximation entry and no error; its output is unchanged apart from that
  (the parts get the same boxes as before).
- R4: The READMEs describe the rule (§3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

Strict and approximate conversion change only for inputs where a switch to or from display style was rejected for its
large operators alone and every such operator is set in a style other than the switch's target. Checked against the
current build with a prototype (per-style count):

| Input (mode) | Today | After |
|---|---|---|
| `\textstyle\frac{\sum_i a}{2}` (D) | error `\textstyle` (0) | exact, OMML = `\tfrac{\sum_i a}{2}` |
| `\textstyle\binom{\sum_i a}{2}` (D) | error `\textstyle` (0) | exact, = `\tbinom{\sum_i a}{2}` |
| `\textstyle\frac{\frac{\sum_i a}{2}}{3}` (D) | error `\textstyle` (0) | exact, = `\tfrac{\frac{\sum_i a}{2}}{3}` |
| `{\textstyle\frac{\sum_i a}{2}}+1` (D) | error `\textstyle` (1) | exact, = `{\tfrac{\sum_i a}{2}}+1` |
| `\textstyle\frac{\int_0^1 f}{2}`, `\textstyle\frac{\prod_i a}{2}` (D) | error `\textstyle` (0) | exact, boxes −1, −1 |
| `\textstyle x^{\sum_i a}`, `\textstyle x_{\sum_i a}` (D) | error `\textstyle` (0) | exact, = without `\textstyle` |
| `\textstyle\sqrt[\sum_i a]{x}`, `\textstyle\underset{\sum_i a}{x}`, `\textstyle\xrightarrow{\sum_i a}` (D) | error `\textstyle` (0) | exact, = without `\textstyle` |
| `\textstyle\boxed{\sum_i a}`, `\textstyle\begin{aligned}\sum_i a\end{aligned}`, `\textstyle\begin{gathered}\sum_i a\end{gathered}` (D) | error `\textstyle` (0) | exact, = without `\textstyle` (these are in display style, as in amsmath) |
| `\scriptstyle x^{\sum_i a}` (D) | error `\scriptstyle` (0) | exact: one `m:box` with `argSz` −1 around the OMML of `x^{\sum_i a}` |
| `\displaystyle x^{\sum_i a}`, `\displaystyle\sqrt[\sum_i a]{x}`, `\displaystyle\begin{matrix}\sum_i a\end{matrix}` (I) | error `\displaystyle` (0) | exact, = without `\displaystyle` |
| `\frac{\displaystyle x^{\sum_i a}}{2}` (D) | error `\displaystyle` (6) | exact, = `\frac{x^{\sum_i a}}{2}` |
| `\textstyle\frac{\displaystyle\sum_i a}{2}` (D) | error `\textstyle` (0); entries `\textstyle` StyleNotApplied, `\displaystyle` StyleSizeOnly | error `\displaystyle` (16); one entry `\displaystyle` StyleSizeOnly |
| `\textstyle\sideset{}{'}\sum_i a` (D) | error `\textstyle` (0); entries `\textstyle` StyleNotApplied, `\sideset` OperatorSizeNotApplied | error `\sideset` (10); one entry `\sideset` OperatorSizeNotApplied |

Unchanged (same strict error and approximation list as today, checked with the prototype): `\textstyle\sum_i a`,
`\textstyle\sqrt{\sum_i a}`, `\textstyle\left(\sum_i a\right)`, `\textstyle\cancel{\sum_i a}`,
`\textstyle\frac{\sum_i a}{2}+\sum_j b`, `\textstyle\begin{matrix}\sum_i a\end{matrix}`, `\textstyle\dfrac{\sum_i a}{2}`,
`\textstyle\frac{\textstyle\sum_i a}{2}`, `\scriptstyle\frac{\sum_i a}{2}`, `\frac{\displaystyle\sum_i a}{2}` (D);
`\displaystyle\sum_i a`, `\displaystyle\frac{\sum_i a}{2}`, `\displaystyle\boxed{\sum_i a}` (I).

Why the new results are right: LaTeX gives a large operator its display form only in display style. An operator set
in a style other than the switch's target is in a part whose style the switch does not make display or not (a fraction
part of a display-style switch is in text style, one of a text-style switch in script style; scripts and degrees are
in script styles either way; `\boxed` and `aligned` cells are in display style either way). Word draws such operators
in the form of the place they sit in, which the existing exact spellings in the table already rely on: every new
output is the OMML of an input that is exact today, except `\scriptstyle x^{\sum_i a}`, whose OMML (an operator in a
superscript inside a −1 box) matches what `\tfrac{x^{\sum_i a}}{2}` already produces in its numerator
(WORD-BEHAVIOR.md, "Large operators (`m:nary`)": inline form in scripts, size follows the box). No new Word context, so
no Word probe.

Conservative cases left as they are (rejected although LaTeX and Word would agree), because the operator is set in
the target style by something else: `\textstyle\begin{matrix}\sum_i a\end{matrix}` (cells in text style) and
`\textstyle\frac{\textstyle\sum_i a}{2}` (a nested switch back to text style).

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`, `LatexParser.Scripts.cs`, `LatexParser.Styles.cs`: the large-operator count is
  kept per style (the style the operator is parsed in); a switch records and compares the count of its target style.
- README changes, section "Supported LaTeX" / 「対応している LaTeX」, the paragraph on style switches (the bullet list under "Strict conversion rejects a style change that Word
  cannot reproduce"):
  - EN: replace the bullet `- a large operator in the scope of a switch to or from display style` with
    `` - a large operator in the scope of a switch to or from display style, unless it has a style of its own there: in a fraction's numerator or denominator, a subscript or superscript (also limits, `\underset`, `\overset` and arrow labels) or a radical's degree, and after `\textstyle` in `\boxed` or in `aligned`, `gathered` or `split` ``
  - JA: replace `- ディスプレイスタイルとほかのスタイルを切り替える範囲に大型演算子がある` with
    `` - ディスプレイスタイルとほかのスタイルを切り替える範囲に大型演算子がある（ただし、分数の分子・分母、上付き・下付きの添字（上下限、`\underset`・`\overset`、矢印のラベルを含む）、根号の指数の中の大型演算子は、それぞれのスタイルになるので数えません。`\textstyle` の後では、`\boxed` の中や `aligned`・`gathered`・`split` の中の大型演算子も数えません） ``
  - In the paragraph on `\dfrac` / `\tfrac` (same section), the two phrases "when its scope contains no large operator"
    (EN) / 「指定の範囲に大型演算子がなければ」(JA) stay; they refer to the rule above.

## 4. Constraints

- Compatibility: net472, C# 14, nullable enabled; no public API change.
- Dependencies: none added.
- Do not modify: other conditions of `FinishStyle`; the approximation kinds; WORD-BEHAVIOR.md.
- Conventions: `.editorconfig` and analyzers; files keep their encoding and line endings (CRLF, no BOM in Core).
- Design rules (docs/DEVELOPMENT.md):
  - README wording: user-facing, both languages describe the same behaviour, current behaviour only, one term per
    concept (ディスプレイスタイル, テキストスタイル, 大型演算子).
  - ReadmeConsistencyTests must keep passing (C1–C6): every command named in the new bullet works in strict math.
  - Check OMML output by rendering in Word: not needed here, since every new output equals that of an input that is
    exact today (§3.2).
- Existing tests whose expectations change (full suite run against the prototype): only
  `NestedFractionTests.IrreproducibleScopesKeepTheirDiagnostics`, row `\textstyle\frac{\sum_i a}{2}`
  (NestedFractionTests.cs:112), which is now exact: remove the row (A1 covers it). All other 3146 tests pass unchanged.

## 5. Non-goals

- The conservative cases of §3.2 (matrix cells under `\textstyle`, a nested switch to the same style).
- `\lim`-type functions under a switch (not counted as large operators today).
- `\boxed{\sum}` or matrix cells with large operators outside any switch.
- Removing the `\dfrac`-type exception in `FinishStyle`: the prototype without it rejects
  `\frac{\dfrac{\displaystyle\sum_i a}{2}}{3}` for `\dfrac` too (CfracStyleTests.OnlyIrreproducibleScopeIsReported).

## 6. Implementation freedom

- How the per-style count is stored (array indexed by `MathStyle`, or another form).
- Test file placement and helper names.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Each "exact, = X" row of §3.2 | strict conversion succeeds with OMML equal to the strict conversion of X in the same mode; approximate conversion has no entries | R1, R3 | Automated |
| A2 | `\textstyle\frac{\int_0^1 f}{2}`, `\textstyle\frac{\prod_i a}{2}` (D) | exact; the numerator and denominator are each one `m:box` with `argSz` −1 | R1, R3 | Automated |
| A3 | `\scriptstyle x^{\sum_i a}` (D) | exact; one top-level `m:box` with `argSz` −1 whose `m:e` content equals the OMML of `x^{\sum_i a}` | R1, R3 | Automated |
| A4 | `\textstyle\frac{\displaystyle\sum_i a}{2}`, `\textstyle\sideset{}{'}\sum_i a` (D) | strict: `UnsupportedCommand` with detail / position as in §3.2; approximate: exactly the one entry of §3.2 | R1, R2 | Automated |
| A5 | Every "Unchanged" input of §3.2 | strict: `UnsupportedCommand` with the switch command as detail and its position; approximate: one entry for that command (kind as today) | R1, R2 | Automated |
| A6 | Full test suite | only the row of §4 removed; all other tests unchanged and passing, including ReadmeConsistencyTests | R2, R4 | Automated |
| A7 | Mutant: compare the total operator count instead of the target style's | A1 fails | R1 | Manual (Claude, once) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Compare-ConversionOutputs.ps1 -Baseline <main Core DLL> -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
```

The comparison must list only inputs of §3.2 (new test literals) and no other differences.

No UI tests and no Word checks (§4).

## 9. Open questions

-
