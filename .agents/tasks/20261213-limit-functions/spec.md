# Limits of `\lim`-type functions follow the math style

- Status: Approved
- Task ID: 20261213-limit-functions
- Branch: agents/limit-functions

---

## 1. Objective

amsmath defines `\lim \liminf \limsup \max \min \sup \inf \Pr \det \gcd` as `\qopname\relax m{…}`, which ends in
`\nmlimits@` = `\displaylimits` (amsopn.sty lines 46–48, 66–87, 109): their scripts go below and above the name in
display style and beside it (as sub/superscripts) otherwise, exactly like `\sum`. Today the converter always puts the
subscript of `\lim \max \min \sup \inf \liminf \limsup \Pr` under the name (`m:limLow`), in every style, and Word draws
`m:limLow` under the name wherever it sits. So inline `\lim_{x\to0}`, display `\textstyle\lim_{x\to0}`, a `\lim` in a
display fraction's part, in a script or in a matrix cell all convert "exactly" but differ from LaTeX, silently.
`\det` and `\gcd` have the opposite error (always beside), `\limits` / `\nolimits` after these names are rejected, and
`\operatorname*{…}` (amsmath: `\qopname\newmcodes@ m`, the same kind) is an error.
Success: the scripts of these functions are placed as LaTeX places them, `\limits` / `\nolimits` work after them, and
no case needs approximation (Word draws both forms).

## 2. Requirements

- R1: A *limit function* (3.2) with scripts and no `\limits` / `\nolimits` puts them below / above its name when the
  current style is D, and beside it otherwise; strict and approximate conversion accept every case without an entry.
- R2: `\limits` / `\nolimits` after a limit function, before, between or after its scripts, force the below/above or
  the beside form; the last one wins, as for large operators.
- R3: `\det` and `\gcd` become limit functions.
- R5: `\operatorname*{name}` is accepted and is a limit function with the name of `\operatorname{name}`.
- R4: Everything else keeps today's behavior; only the existing tests named in 4 change.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Word findings this design relies on** (hidden Word, `tools/Invoke-ConversionRender.ps1`, 2026-12-13, with the
current build and with a prototype of this design):
- `m:limLow` / `m:limUpp` in `m:fName` draw the limit under / over the name in every position: top level of display
  and inline math, a stacked fraction's numerator, a superscript. Unlike `m:nary`, Word does not switch them to the
  side in text-style positions.
- `m:sSub` / `m:sSup` / `m:sSubSup` in `m:fName` draw the scripts beside the name in every position (today's output of
  `\operatorname{lim}_{x\to0}` and `\det_A`).
- `m:limUpp` whose `m:e` is an `m:limLow` (`\max_{i}^{n}`) draws `i` under and `n` over the name, centred on it, like
  the limits of `\sum_{i}^{n}` beside it.

**Terms.** A *limit function* is one of `\lim \liminf \limsup \max \min \sup \inf \Pr \det \gcd`
(`LatexSymbols.LimitFunctions` after R3), or `\operatorname*{…}` (R5). The *style* is the parser's current math style at the function (D at the
top level of display math and in `aligned` / `align` / `gather` rows and after `\displaystyle`; T in inline math, in
the parts of a fraction in display math, in matrix, `cases` and `array` cells and after `\textstyle`; S / SS in
scripts, limits and the parts of a fraction in text style). No new style bookkeeping is introduced.

**Scripts of a limit function (changes `Function`).**
- The scripts are read like those of a large operator (`ReadScripts(limits: true)`): `_`, `^`, `\limits` and
  `\nolimits` in any order; the last `\limits` / `\nolimits` decides the location; a second `_` or `^` is
  `DoubleScript` as today.
- The location is `\limits` → below/above, `\nolimits` → beside; without either, below/above when the style is D,
  beside otherwise.
- Below/above: the name is wrapped in `m:limLow` (`m:e` = the name, `m:lim` = the subscript) when there is a
  subscript, and that result in `m:limUpp` (`m:lim` = the superscript) when there is a superscript, in this order
  (the shape `\sideset` already uses). Both are the content of `m:fName`.
- Beside: the scripts are applied with `ApplyScripts` exactly as for an ordinary function (`m:sSub`, `m:sSup` or
  `m:sSubSup` in `m:fName`).
- Script content is parsed in the script style exactly as today (`StyleArgument(token, ScriptStyle)`).
- Everything after the scripts (skipping `\color` and no-op style switches, the operand) is unchanged.
- No approximation entry is ever added by this rule, and `FinishStyle` is unchanged: a style scope that contains limit
  functions stays reproducible as today, because the form is now chosen from the style itself.

**`\operatorname*` (changes `Function`).** When the token right after `\operatorname` is `*` (as the parser's `Peek`
returns it; no other spelling), it is taken, and the function is read exactly like `\operatorname{…}` (same name run
from `RawGroup`, upright) but as a limit function. A missing group after `\operatorname*` is `MissingArgument` with
detail `\operatorname*` at the position `RawGroup` reports today (the token after `*`; for `\operatorname*x`: 14).
`\operatorname` without `*` is unchanged, including its error detail `\operatorname`.

**Ordinary functions are unchanged.** `\sin \cos … \hom` (without `\det` / `\gcd`) and `\operatorname{…}` keep
today's beside form; `\limits` / `\nolimits` after them stay `MisplacedToken` at the modifier's position, in both
modes. `\sideset{}{}\lim` stays `MisplacedToken` (position 12).

Resulting behavior ("today" from the current build, "new" from a prototype of this design; D = display, I = inline;
"below" = `m:limLow` / `m:limUpp` in `m:fName`, "beside" = `m:sSub` / `m:sSup` / `m:sSubSup` in `m:fName`; every row
is exact, with no entries, unless it says error):

| Input | Today | New |
|---|---|---|
| D `\lim_{x\to0}f(x)`, D `\begin{aligned}\lim_{x}f\end{aligned}`, I `\displaystyle\lim_{x\to0}f`, D `\frac{\displaystyle\lim_{x}f}{2}` | below | below |
| I `\lim_{x\to0}f(x)`, D `\textstyle\lim_{x\to0}f(x)`, D `\frac{\lim_{x\to0}f}{2}`, D `\dfrac{\lim_{x}f}{2}`, D `x^{\lim_{n}a}`, D `\begin{pmatrix}\lim_{x}f\end{pmatrix}` | below | beside (`m:sSub`) |
| D `\lim_{\lim_{y}z}f` | below, inner below | below, inner beside |
| D `\max_{i}^{n}a` | `m:sSup` around `m:limLow` | `m:limUpp` around `m:limLow` |
| D `\max^{n}a` | `m:sSup` | `m:limUpp` |
| I `\max_{i}^{n}a` | `m:sSup` around `m:limLow` | `m:sSubSup` |
| D `\det_{A}B`, D `\gcd_{i}a` | beside | below |
| I `\det_{A}B` | beside | beside |
| I `\lim\limits_{x\to0}f`, D `\lim_{x}\limits f` | error `MisplacedToken` (4 / 8) | below |
| D `\lim\nolimits_{x\to0}f`, D `\lim\limits\nolimits_{x}f` | error `MisplacedToken` (4) | beside |
| D `\sin\limits_{x}f`, D `\sideset{}{}\lim` | error `MisplacedToken` (4 / 12) | unchanged |
| D `\lim f`, I `\lim f` | name only | unchanged |
| D `\operatorname*{argmax}_x f` / I the same | error `MissingArgument` (13, detail `\operatorname`) | below / beside |

- Exceptions: only `LatexConversionException`, as today; no new kinds or details.
- Null / empty, thread safety, ownership, async: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: `Function` only (the dispatch of `operatorname` to `Function` stays).
- `CorrectEqn.Core/LatexSymbols.cs`: move `"det"` and `"gcd"` from `Functions` to the end of `LimitFunctions`.
- `tools/render-samples/limit-functions.tsv`: the samples of M1, with a header comment line like the other sample
  files (`# Render check M1 of .agents/tasks/20261213-limit-functions: id, Inline or Display, LaTeX (tab-separated).`).
- docs/WORD-BEHAVIOR.md, "Works as expected" table, after its last row (added by 20261213-nested-frac): construct
  "`m:limLow` / `m:limUpp` (also `m:limUpp` around `m:limLow`) in `m:fName`", result "Limits under / over the name in
  every position, also in inline math, a fraction part or a script; Word does not move them to the side as it does
  for `m:nary`", used for "`\lim`-type functions in display style, and with `\limits`", checked
  "2026-12-13, 20261213-limit-functions".
- README changes (both READMEs; keep everything else in the lines):
  - Supported table, row `| Functions |` (README.md line 110) / `| 関数 |` (README.ja.md line 104): remove
    `` \det`` and `` \gcd`` from the backticked list, which becomes
    `` `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \log \ln \lg \exp \dim \ker \deg \arg \hom` ``.
  - Row `| Functions with limits |` (README.md line 111) / `| 極限型の関数 |` (README.ja.md line 105): the cell becomes
    - EN: `` `\lim \max \min \sup \inf \liminf \limsup \Pr \det \gcd`, `\operatorname*{…}`; limits go below and above the name in display style and beside it otherwise, unless `\limits` or `\nolimits` follows ``
    - JA: `` `\lim \max \min \sup \inf \liminf \limsup \Pr \det \gcd`、`\operatorname*{…}`（上下限は、ディスプレイスタイルでは名前の下と上に、それ以外では横に置かれます。`\limits` / `\nolimits` を付けるとそれに従います） ``
  - Not supported, "Commands" bullet:
    - EN (README.md line 206): `anywhere but after a large operator are rejected` → `anywhere but after a large operator or a function with limits are rejected`.
    - JA (README.ja.md line 199): `` `\limits` / `\nolimits` を大型演算子以外の後ろに書くと `` → `` `\limits` / `\nolimits` を大型演算子・極限型の関数以外の後ろに書くと ``.

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, the style machinery (`StartStyle`, `FinishStyle`,
  `StyleBox`), `Nary`, `Sideset`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no Office/VSTO references there.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's LaTeX build-up.
  - `ReadmeConsistencyTests` (C1–C6) must stay green; EN and JA name the same commands.
  - New OMML findings are recorded in docs/WORD-BEHAVIOR.md (3.3).
  - Where Word cannot reproduce what the LaTeX asks for, strict conversion rejects it and approximate conversion
    lists it; nothing is silently ignored. (Not needed here: Word draws both forms.)
- Existing tests that change (a prototype of 3.2 fails exactly these 10 rows; every other test passes unchanged,
  README consistency included):
  - `ConversionTests.cs:162–169` `LimitHasLowerNameLimit`: convert in `MathMode.Display`.
  - `CoverageTests.cs:296–306` `LimitFunctionSubscriptIsUnderName` (8 rows): convert in `MathMode.Display`. Move the
    `\det` and `\gcd` rows of the `Functions` data (lines 179, 183) to the end of the `LimitFunctions` data.
  - `StyleSwitchTests.cs:53` (inline `\displaystyle\lim_{n\to\infty}a_n` equals inline `\lim_{n\to\infty}a_n`): the
    expected spelling becomes `\lim\limits_{n\to\infty}a_n`.

## 5. Non-goals

- `\DeclareMathOperator*` in the macro file (it stays rejected; a later task can wrap its body in `\operatorname*`).
- `\limits` / `\nolimits` after ordinary functions or `\operatorname{…}`; amsmath's `\nolimits@` makes `\sin\limits`
  behave as `\nolimits`, but it stays rejected here.
- The thin space amsmath puts inside `\liminf` / `\limsup` ("lim inf"); the names stay as today.
- `\varlimsup` / `\varliminf` / `\varinjlim` / `\varprojlim`: their approximations (→ `\limsup` / `\liminf`) are
  unchanged and simply inherit the new placement.
- `\textstyle` / `\displaystyle` scopes containing large operators (`m:nary`): unchanged.
- Refactoring `Function`, `ReadScripts` or the style machinery beyond what the rule needs.

## 6. Implementation freedom

- How `Function` is arranged (sharing the below/above wrapping with `Sideset` is allowed if it stays readable).
- Test file name and organisation (a new `LimitFunctionTests.cs` is expected) and helpers.

## 7. Acceptance criteria

D = display, I = inline. "Exact" means strict conversion succeeds and approximate conversion returns the same
paragraph with no entries. "Below(x)" means: `m:fName` has exactly one child, an `m:limLow` whose `m:e` holds only the
upright name run and whose `m:lim` text is `x`. "Beside(x)" means: `m:fName` has exactly one child, an `m:sSub` whose
`m:e` holds only the upright name run and whose `m:sub` text is `x`, and the paragraph has no `m:limLow` / `m:limUpp`
outside the samples' own constructs. The operand stays in the function's `m:e` in every case.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | D `\lim_{x\to0}f(x)`, D `\begin{aligned}\lim_{x}f\end{aligned}`, I `\displaystyle\lim_{x\to0}f`, D `\frac{\displaystyle\lim_{x}f}{2}` | exact; Below(`x→0` / `x`) | R1 | Automated |
| A2 | I `\lim_{x\to0}f(x)`, D `\textstyle\lim_{x\to0}f(x)`, D `\frac{\lim_{x\to0}f}{2}`, D `\dfrac{\lim_{x}f}{2}`, D `x^{\lim_{n}a}`, D `\begin{pmatrix}\lim_{x}f\end{pmatrix}` | exact; Beside(`x→0` / `x` / `n`); no `m:limLow` in the paragraph | R1 | Automated |
| A3 | Every limit function (`\lim \liminf \limsup \max \min \sup \inf \Pr \det \gcd`) with `_{n} x`: D and I | D: Below(`n`); I: Beside(`n`); the name run is upright and has the function's name | R1, R3 | Automated |
| A4 | D `\lim_{\lim_{y}z}f` | exact; outer Below; the `m:lim` holds a `m:func` whose `m:fName` is `m:sSub` (`lim`, `y`) | R1 | Automated |
| A5 | D `\max_{i}^{n}a` | exact; `m:fName` has one child `m:limUpp` with `m:lim` text `n`, whose `m:e` has one child `m:limLow` (`m:e` = `max`, `m:lim` = `i`) | R1 | Automated |
| A6 | D `\max^{n}a`; I `\max_{i}^{n}a` | exact; D: `m:fName` has one child `m:limUpp` (`max`, `n`); I: one child `m:sSubSup` (`max`, sub `i`, sup `n`), no `m:limLow` / `m:limUpp` | R1 | Automated |
| A7 | I `\lim\limits_{x\to0}f`, D `\lim_{x}\limits f`, I `\max\limits^{n}_{i}a` | exact; first two Below; the third as A5 | R2 | Automated |
| A8 | D `\lim\nolimits_{x\to0}f`, D `\lim\limits\nolimits_{x}f`, D `\max^{n}\nolimits_{i}a` | exact; first two Beside; the third `m:sSubSup` (`max`, `i`, `n`) | R2 | Automated |
| A9 | D `\lim_{x}^{y}^{z}f`, D `\lim\limits_{x}\nolimits_{y}f` | strict and approximate: `DoubleScript` at the second `^` / `_` (positions 12 and 24) | R2 | Automated |
| A10 | D and I `\sin\limits_{x}f`, `\operatorname{lim}\nolimits_{x}f`, D `\sideset{}{}\lim` | strict and approximate: `MisplacedToken` at 4, 18 and 12 | R4 | Automated |
| A11 | D and I `\lim f`; I `\det_{A}B`; D `\sin_{n}x` | exact; `m:fName` holds only the name run; Beside(`A`); `m:sSub` (`sin`, `n`) as today | R3, R4 | Automated |
| A12 | D `\textcolor{red}{\max_{i}^{n}a}` | every run has color `FF0000`; `m:limUpp`, `m:limLow` and `m:func` have their `ctrlPr` as the last child of their properties (add the row to `ColorConversionTests.WholeStructuresAreColored`) | R1 | Automated |
| A14 | D `\operatorname*{argmax}_x f`; I the same; D `\operatorname*{arg\,max}\nolimits_x f` | exact; D: Below(`x`) with name run `argmax` (upright); I: Beside(`x`); third: Beside(`x`), the name run as `\operatorname{arg\,max}` gives today | R5 | Automated |
| A15 | D `\operatorname*x`, D `\operatorname*` | strict and approximate: `MissingArgument`, detail `\operatorname*`, positions 14 and 14; D `\operatorname x`: unchanged (`MissingArgument`, detail `\operatorname`) | R5 | Automated |
| A13 | Existing test suites | pass; only the rows named in 4 change (README consistency included) | R4 | Automated |
| M1 | Render check: `tools/render-samples/limit-functions.tsv` via `tools/Invoke-ConversionRender.ps1`, with the samples `P1 D \lim_{x\to0}f(x)+\sum_{i=0}^{n}a`, `P2 D \textstyle\lim_{x\to0}f(x)`, `P3 D \frac{\lim_{x\to0}f}{2}+\frac{\sum_{i=0}^{n}a}{2}`, `P4 D \max_{i}^{n}a+\max^{n}a+\sum_{i}^{n}a`, `P5 D \det_{A}B+\gcd_{i}a`, `P6 D \begin{pmatrix}\lim_{x}f\end{pmatrix}+\begin{aligned}\lim_{x}f\end{aligned}`, `P7 D \frac{\displaystyle\lim_{x}f}{2}`, `P8 I \lim_{x\to0}f(x)+\sum_{i=0}^{n}a`, `P9 I \lim\limits_{x\to0}f+\max_{i}^{n}a`, `P10 D x^{\lim_{n}a}+\lim\nolimits_{x\to0}f`, `P11 D \operatorname*{argmax}_{x}f+\frac{\operatorname*{argmax}_{x}f}{2}` | In each sample the limits of the limit functions sit where those of `\sum` in the same sample sit (P1, P3, P4, P8); below in P5, P7, the `aligned` half of P6 and the `\limits` half of P9; beside in P2, P10, the matrix half of P6 and the second half of P9; in P11 below, then beside in the fraction | R1, R2 | Manual (Claude runs the render, hidden Word) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 runs in a hidden Word (Word must be closed).

## 9. Open questions

- (none; Q1 `\operatorname*` decided by the human on 2026-12-13: include it, R5)
