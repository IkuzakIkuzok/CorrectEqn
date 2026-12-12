# `\cfrac` style, and display-style fractions inside fractions in display math

- Status: Approved
- Task ID: 20261213-cfrac-style
- Branch: agents/cfrac-style

---

## 1. Objective

amsmath defines `\cfrac` as `{\displaystyle\frac{\strut #2}{#3}}` (`amsmath.sty` line 912, TeX Live 2024): the
fraction is in display style and its parts are in text style, exactly as for `\dfrac`. The converter instead parses
the parts of `\cfrac` in display style and gives it no style scope, so it converts silently where Word cannot draw it
(inline `\cfrac{1}{x}` gets script-size parts; display `x_{\cfrac{1}{2}}` is drawn at script size).
At the same time, the existing style rule rejects `\dfrac` inside a fraction in display math, although Word draws
such fractions at full size there. Success: `\cfrac` follows the same rules as `\dfrac`, and display continued
fractions (`\cfrac{1}{1+\cfrac{1}{x}}`, the main use of `\cfrac`) and `\dfrac` inside display fractions are exact.

## 2. Requirements

- R1: `\cfrac` selects display style for the fraction and text style for its parts, like `\dfrac`. Where Word cannot
  reproduce that, strict conversion rejects it and approximate conversion lists it, as for `\dfrac`.
- R2: In display math, where Word draws fractions at full size (3.2), `\dfrac`, `\dbinom` and `\cfrac` are exact, and
  `\displaystyle` is exact when its scope contains no large operator.
- R3: Everything else keeps today's behavior; only the existing tests named in 4 change.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Word findings this design relies on** (hidden-Word probe of 2026-12-13; cases added in 3.3):
- In display math, an `m:f` (bar or `noBar`) inside the numerator or denominator of another `m:f`, at any depth, or
  in a matrix cell, is drawn at the same size as a top-level fraction. In inline math each nesting level is smaller.
- In display math, an `m:nary` inside a stacked fraction's part is drawn in inline form (text-size symbol, limits at
  the side), whatever its `limLoc`; a surrounding `m:box` with `argSz` does not change this (docs/WORD-BEHAVIOR.md,
  "Does not follow").

**Terms.** The parser's styles are D, T, S, SS (`MathStyle`). A *full-size context* is a position in **display
math** where the current style is T and no enclosing context is in S or SS: no script, limit, `\sqrt` degree,
`\tfrac` / `\tbinom` part, `smallmatrix` cell, or `\scriptstyle` / `\scriptscriptstyle` switch still in effect encloses
it. Examples: the parts of a fraction at the top level of display math or inside another such part; a matrix cell
(`pmatrix`, `cases`, …) there; the rest of the group after `\textstyle` at the top level of display math.
Not full-size: anything in inline math; `x_{\begin{pmatrix}…\end{pmatrix}}`; `x_{\textstyle …}`.

**`\cfrac`.**
- `\cfrac` opens a style scope with target D, exactly as `\dfrac` does: same `StartStyle` / `FinishStyle` /
  `StyleBox` path, scope command `\cfrac`, position of `\cfrac`, replacement `\frac` for the size-0 case.
- Its numerator and denominator are parsed in the fraction style of D, i.e. T (as for `\dfrac`), not D.
- The output XML in every context is what `\dfrac` gives with the same arguments. The optional argument is still
  rejected as today (`\cfrac[` → `UnsupportedCommand`, detail `\cfrac`), before anything else is read.
- The `\strut` that amsmath puts in the numerator is not reproduced (5).

**Reproducibility of T → D scopes (changes `FinishStyle`).** Today a scope is reproducible only if (among other
conditions) it contains no fraction, and, when it changes D-ness, no large operator. New rule, applied only to a scope
whose `From` is T and `To` is D and that starts in a full-size context:
1. Fractions inside the scope do not make it irreproducible.
2. If the scope belongs to `\dfrac`, `\dbinom` or `\cfrac`, large operators inside it do not make it irreproducible
   either: they are in the fraction's parts, which are T in LaTeX, and Word draws them in inline form there (finding 2).
3. For `\displaystyle` the large-operator condition stays: `\frac{\displaystyle\sum_i a}{2}` remains rejected.
All other conditions and all other scopes (D → T, any scope from or to S / SS, any scope in inline math, any scope not
in a full-size context) are unchanged. A scope made reproducible by this rule adds no approximation entry, no box
(its size change is 0), and its output is unchanged.

Resulting behavior (display math unless marked inline; "today" checked with the current build):

| Input | Today | New |
|---|---|---|
| `\cfrac{1}{1+\cfrac{1}{x}}` | exact | exact (unchanged) |
| `\frac{1}{1+\dfrac{1}{x}}` | error `\dfrac` | exact |
| `\frac{1}{\dbinom{a}{b}}` | error `\dbinom` | exact |
| `\begin{pmatrix}\dfrac{1}{x}\end{pmatrix}` | error `\dfrac` | exact |
| `\frac{\displaystyle\frac{1}{x}}{2}` | error `\displaystyle` | exact |
| `\frac{\cfrac{\sum_i a}{2}}{3}`, `\frac{\dfrac{\sum_i a}{2}}{3}` | exact / error `\dfrac` | exact / exact |
| `\frac{\displaystyle\sum_i a}{2}` | error `\displaystyle` | unchanged |
| `\frac{\dfrac{\displaystyle\sum_i a}{2}}{3}` | error `\dfrac`; entries `\dfrac`, `\displaystyle` | error `\displaystyle`; entry `\displaystyle` (`StyleNotApplied`) only |
| `\textstyle\dfrac{1}{2}` | error `\textstyle`; entries `\textstyle`, `\dfrac` | error `\textstyle`; entry `\textstyle` (`StyleNotApplied`) only |
| `x_{\cfrac{1}{2}}` | exact (wrong: script size) | error `\cfrac`; entry `StyleSizeOnly`, box `argSz=1` |
| `x_{\begin{pmatrix}\cfrac{1}{2}\end{pmatrix}}` | exact | error `\cfrac`; entry `\cfrac` → `\frac` (as `\dfrac` today) |
| `x_{\textstyle\dfrac{1}{2}}` | error `\textstyle`; entries `\textstyle`, `\dfrac` | unchanged |
| inline `\cfrac{1}{x}`, inline `\cfrac{\sum_i a}{2}` | exact | error `\cfrac`; entry `\cfrac` → `\frac` |
| inline `\frac{1}{1+\dfrac{1}{x}}` | error `\dfrac` (`StyleSizeOnly`) | unchanged |

- Exceptions: only `LatexConversionException`, with the kinds above (`UnsupportedCommand`, detail the scope's command,
  position of that command; the earliest scope error wins in strict conversion, as today).
- Null / empty, thread safety, ownership, async: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: `Fraction` (the `\cfrac` scope and part style), `FinishStyle` and whatever is
  needed to know whether a scope starts in a full-size context (for example a saved flag or counter maintained where
  the style is set). Its behavior for every case outside the new rule is unchanged.
- `tools/omml-probe-cases.py`: three cases after the `Fraction types` loop (keep the existing ones):
  - `FNEST`: display, `1/x`, `,`, `1/(1+1/x)`, `,`, `1/(1+1/(1+1/x))` in one equation;
  - `FNESTI`: the same, inline;
  - `FNESTM`: display, `1/x`, `,`, a matrix in `m:d` with cells `1/x` and `b`.
- `tools/render-samples/cfrac.tsv`: the samples of M1 (header comment line like the other sample files).
- docs/WORD-BEHAVIOR.md: one row in the "Works as expected" table, after the `m:nary` row (last row):
  construct "`m:f` (bar or `noBar`) inside a fraction part, at any depth, or in a matrix cell, in display math",
  result "Drawn at the same size as a top-level fraction; in inline math each level is smaller", used for
  "`\dfrac`, `\dbinom`, `\cfrac`, `\displaystyle` inside display fractions", checked "2026-12-13, 20261213-cfrac-style".
- README changes, in the paragraph that starts with `` `\dfrac` / `\dbinom` select display style `` (EN, README.md
  line 141) / `` `\dfrac` / `\dbinom` は分数を表示スタイル `` (JA, README.ja.md line 135): replace its first two
  sentences with the text below; keep the rest of the paragraph (from `` `smallmatrix` ``) unchanged.
  - EN: `` `\dfrac` / `\dbinom` / `\cfrac` select display style and `\tfrac` / `\tbinom` select text style for the fraction; as in amsmath, the parts of `\cfrac` are in text style, like those of `\dfrac`. They are exact in the matching style; otherwise they follow the same approximation policy. In display math, outside script and scriptscript style, Word draws a fraction inside a fraction or a matrix cell at full size, so `\dfrac`, `\dbinom` and `\cfrac` there are exact too (for example the continued fraction `\cfrac{1}{1+\cfrac{1}{x}}`), and so is `\displaystyle` there when its scope contains no large operator. ``
  - JA: `` `\dfrac` / `\dbinom` / `\cfrac` は分数を表示スタイル、`\tfrac` / `\tbinom` はテキストスタイルにします。amsmath と同じく、`\cfrac` の分子と分母は `\dfrac` と同じテキストスタイルです。現在と同じスタイルならそのまま変換でき、それ以外は同じ近似方針に従います。別行立て数式では、スクリプトスタイル・スクリプトスクリプトスタイルの部分を除き、Word は分数や行列のセルの中の分数も元の大きさで描くので、そこでの `\dfrac`・`\dbinom`・`\cfrac`（たとえば連分数 `\cfrac{1}{1+\cfrac{1}{x}}`）もそのまま変換できます。`\displaystyle` も、その範囲に大型演算子がなければそのまま変換できます。 ``

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no Office/VSTO references there.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's LaTeX build-up.
  - `ReadmeConsistencyTests` (C1–C6) must stay green; EN and JA name the same commands.
  - New OMML findings are recorded in docs/WORD-BEHAVIOR.md (3.3).
  - Where Word cannot reproduce what the LaTeX asks for, strict conversion rejects it and approximate conversion
    lists it; nothing is silently ignored.
- Existing tests that change (found with `grep -n -E 'dfrac|dbinom|cfrac|displaystyle' CorrectEqn.Core.Tests/*.cs`;
  every other match is unaffected and must pass unchanged):
  - `ExactCommandTests.cs:17` and `:35` (`\cfrac{1}{x}`, `\cfrac1x` equal `\frac{1}{x}` in **inline** math): inline
    `\cfrac` is now rejected. Run these two rows in display math instead (the mode choice on line 38 also selects
    display for `\cfrac`); the assertion stays deep equality with `\frac{1}{x}`.
  - `StyleSwitchTests.cs:290` (`\cfrac{\scriptstyle x}y`, inline, sizes `-1`): inline `\cfrac` is now rejected.
    Change its mode to `MathMode.Display`; the expected sizes stay `-1` (parts T, `\scriptstyle` T → S).
  - `SidesetTests.cs:140` (inline `\dfrac{\sideset…}{2}`) is inline, so it does not change.

## 5. Non-goals

- The `\strut` in amsmath's `\cfrac` numerator and `\cfrac`'s alignment option (still rejected).
- Plain `\frac` inside a fraction in display math: LaTeX sets the inner parts in script style but Word draws them
  at full size, so today's exact conversion differs from LaTeX. Recorded as a candidate for a later task, not
  changed here.
- The large-operator condition for `\displaystyle`, and the conditions for D → T scopes (`\textstyle\dfrac{1}{2}`
  keeps its `\textstyle` entry), S / SS scopes and inline math.
- Using `argSz` boxes in the parts to reproduce inline `\dfrac` / `\cfrac`.
- Refactoring the style machinery beyond what the new rule needs.

## 6. Implementation freedom

- How a full-size context is tracked (flag, counter, field on `StyleScope`), within the definition in 3.2.
- Test file name and organisation (a new `CfracStyleTests.cs` is expected) and helpers.

## 7. Acceptance criteria

Display math unless marked inline. "≡ X" means the strict conversion deep-equals the strict conversion of X in the
same mode, and approximate conversion gives the same paragraph with no entries.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\cfrac{1}{x}`, `\cfrac1x` | ≡ `\frac{1}{x}` (moved rows of ExactCommandTests) | R1 | Automated |
| A2 | `\cfrac{1}{1+\cfrac{1}{x}}`, `\cfrac{1}{1+\cfrac{1}{1+\cfrac{1}{x}}}` | ≡ the same with `\frac` | R1, R2 | Automated |
| A3 | `\frac{1}{1+\dfrac{1}{x}}`, `\frac{1}{\dbinom{a}{b}}`, `\begin{pmatrix}\dfrac{1}{x}\end{pmatrix}`, `\begin{cases}\cfrac{1}{x}\end{cases}` | ≡ the same with `\frac` / `\binom` | R2 | Automated |
| A4 | `\frac{\displaystyle\frac{1}{x}}{2}` | ≡ `\frac{\frac{1}{x}}{2}` | R2 | Automated |
| A5 | `\frac{\cfrac{\sum_i a}{2}}{3}`, `\frac{\dfrac{\sum_i a}{2}}{3}` | ≡ `\frac{\frac{\sum_i a}{2}}{3}` | R2 | Automated |
| A6 | `\frac{\displaystyle\sum_i a}{2}` | strict: `UnsupportedCommand`, detail `\displaystyle`, position 6; approximate: one entry (`\displaystyle`, `\displaystyle`, "", `StyleNotApplied`) | R2, R3 | Automated |
| A7 | `\frac{\dfrac{\displaystyle\sum_i a}{2}}{3}` | strict: `UnsupportedCommand`, detail `\displaystyle`, position 13; approximate: exactly one entry (`\displaystyle`, `StyleNotApplied`) | R2 | Automated |
| A8 | `\textstyle\dfrac{1}{2}` | strict: detail `\textstyle`, position 0; approximate: exactly one entry (`\textstyle`, `StyleNotApplied`) | R2, R3 | Automated |
| A9 | `x_{\cfrac{1}{2}}` | strict: `UnsupportedCommand`, detail `\cfrac`, position 3; approximate: one entry (`\cfrac`, `\cfrac`, "", `StyleSizeOnly`); the paragraph's only `argSz` is `1`, on a box whose content is the fraction; with the box unwrapped the paragraph ≡ `x_{\frac{1}{2}}` | R1 | Automated |
| A10 | `x_{\begin{pmatrix}\cfrac{1}{2}\end{pmatrix}}`, `x_{\begin{pmatrix}\dfrac{1}{2}\end{pmatrix}}` | strict: detail `\cfrac` / `\dfrac`, position 18; approximate: one entry (command, command, `\frac`, `Replacement`), paragraph equal to the strict conversion of the input with `\frac` (not full-size: inside a script) | R1, R2 | Automated |
| A11 | `x_{\textstyle\dfrac{1}{2}}` | strict: detail `\textstyle`, position 3; approximate entries in order: (`\textstyle`, `StyleSizeOnly`), (`\dfrac`, `\frac`, `Replacement`) (unchanged) | R3 | Automated |
| A12 | inline `\cfrac{1}{x}`, inline `\cfrac{\sum_i a}{2}` | strict: `UnsupportedCommand`, detail `\cfrac`, position 0; approximate: one entry (`\cfrac`, `\cfrac`, `\frac`, `Replacement`); paragraph ≡ inline `\frac{1}{x}` for the first input (as `StyleSwitchTests.FractionVariants` checks for `\dfrac`) | R1 | Automated |
| A13 | inline `\frac{1}{1+\dfrac{1}{x}}`, inline `\frac{1}{1+\cfrac{1}{x}}` | strict: detail `\dfrac` / `\cfrac`; approximate: one entry of kind `StyleSizeOnly` (inline math is never full-size) | R1, R3 | Automated |
| A14 | `\cfrac[l]{1}{x}`, `\cfrac[`, `\cfrac` (inline and display) | unchanged: `UnsupportedCommand` / `MissingArgument` with detail `\cfrac` (ExactCommandTests rows 51, 52, 124) | R3 | Automated |
| A15 | `\cfrac{\scriptstyle x}y` (display) | sizes `-1` (StyleSwitchTests:290 moved to display) | R1 | Automated |
| A16 | Existing test suites | pass; only the rows named in 4 change (README consistency included) | R3 | Automated |
| M1 | Render check: `tools/render-samples/cfrac.tsv` with display A2 (both), A3 (all four), A4, A5 (`\cfrac` input) and display `\frac{1}{x}+\cfrac{1}{1+\cfrac{1}{x}}` via `tools/Invoke-ConversionRender.ps1` (all strict-exact after the change) | Nested fractions at the same size as the top-level `\frac{1}{x}`; the `\sum` in A5 in inline form | R2 | Manual (Claude runs the render, hidden Word) |
| M2 | Probe: `tools/Invoke-OmmlProbe.ps1` | `FNEST`, `FNESTM`: all fractions the same size; `FNESTI`: each level smaller; all `missing: none` | 3.2 | Manual (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 and M2 run in a hidden Word (Word must be closed).

## 9. Open questions

-
