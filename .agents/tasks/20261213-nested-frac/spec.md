# Script-size parts for text-style fractions in display math

- Status: Approved
- Task ID: 20261213-nested-frac
- Branch: agents/nested-frac

---

## 1. Objective

In LaTeX, a fraction in text style (T) sets its numerator and denominator in script style (S). In display math, Word
draws every stacked fraction at full size, also inside another fraction's part or a matrix cell (WORD-BEHAVIOR.md,
2026-12-13). So display `\frac{1}{1+\frac{1}{x}}`, `\begin{pmatrix}\frac{1}{x}\end{pmatrix}` and similar common inputs
convert "exactly" today, but the inner parts come out at full size instead of LaTeX's script size: a silent
difference. A hidden-Word probe (3.2) shows that an `argSz` −1 box around each part gives script size there. Success:
such fractions are drawn with script-size parts, as LaTeX does. As a consequence, display `\tfrac` / `\tbinom` and
`\textstyle` before a fraction at full size become exact.

## 2. Requirements

- R1: In display math, a `\frac`, `\binom`, `\tfrac` or `\tbinom` set in text style at a full-size position (3.2) has
  each non-empty part wrapped in an `argSz` −1 box; strict and approximate conversion accept it without an entry.
- R2: A D → T style scope at a full-size position no longer counts the fractions inside it; a `\tfrac` / `\tbinom`
  scope there also ignores large operators. `\textstyle` keeps the large-operator condition.
- R3: Everything else keeps today's behavior; only the existing tests named in 4 change.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Word findings this design relies on** (hidden-Word probe of 2026-12-13, rendered at a larger zoom; cases added in
3.3):
- In display math, `<m:box><m:e><m:argPr><m:argSz m:val="-1"/></m:argPr>…</m:e></m:box>` as the whole content of
  `m:num` and of `m:den` draws both parts at script size (the size of `y_{1x}`'s subscript). This holds for a fraction
  inside another fraction's part, in a matrix cell and at the top level, and for `noBar` fractions. The gap between
  the bar and the parts stays that of a full-size fraction.
- A stacked fraction inside such a box (not boxed itself) has its parts at script-script size, as LaTeX does for a
  fraction in script style. Boxing its parts again changes nothing (clamped).
- An `m:nary` inside such a box keeps the inline form (as in any fraction part) at script size.
- `m:argPr` directly in `m:num` / `m:den` is dropped by Word (already recorded as ARGE in docs/OMML-COVERAGE.md), so
  the box is needed.

**Terms.** A *full-size position* is a position in **display math** where the current style is D or T and no
enclosing context is in S or SS (the parser's `reducedContext` is false). This extends the full-size context of task
20261213-cfrac-style (style T only) to style D; for style T it is the same set of positions.

**Part boxes (changes `Fraction`).**
- When `Fraction` (`\frac`, `\binom`, `\tfrac`, `\tbinom`, `\dfrac`, `\dbinom`, `\cfrac`) has opened its own style
  scope, if any, and the fraction's style is T at a full-size position, the part style is S (unchanged), and the
  content of each part is wrapped in one box exactly like `StyleBox` makes for size −1:
  `m:box` > `m:e` > (`m:argPr` > `m:argSz` `m:val="-1"`, then the part's content). The box is the only child of
  `m:num` / `m:den`. For the binomials it goes inside the `noBar` fraction, within the delimiter.
- An empty part (`\frac{}{x}`) gets no box.
- The parts are still parsed in style S with `reducedContext` set, exactly as today, so everything inside them keeps
  today's rules: a nested `\frac` there is not at a full-size position and gets no box (Word draws its parts at
  script-script size, finding 2); style switches there produce today's boxes, which add up with the part box.
- `\dfrac`, `\dbinom`, `\cfrac` set their own style to D, so their parts are T and get no box. Fractions in inline
  math, in scripts, limits, `\sqrt` degrees, `smallmatrix` cells, or in a D-style position (top level of display math,
  `aligned` / `align` rows, after `\displaystyle`) get no box. `\sfrac` / `\nicefrac` (`SkewedFraction`) are unchanged.
- No approximation entry is added for the part boxes.

**Reproducibility of D → T scopes (changes `FinishStyle`).** The rule of 20261213-cfrac-style for T → D scopes
becomes a rule for any scope between D and T (`From` ≠ `To`, both D or T) that starts at a full-size position:
1. Fractions inside the scope do not make it irreproducible (for D → T: they are now drawn as LaTeX draws them in
   text style, by the part boxes).
2. If the scope belongs to `\dfrac`, `\dbinom`, `\cfrac`, `\tfrac` or `\tbinom`, large operators inside it do not make
   it irreproducible either (they are in the fraction's parts, where Word draws the inline form).
3. For `\displaystyle` and `\textstyle` the large-operator condition stays: `\textstyle\sum_i a` and
   `\textstyle\frac{\sum_i a}{2}` in display math remain rejected.
All other conditions and scopes are unchanged. A scope made reproducible by this rule adds no entry and no box of its
own (its size change is 0).

Resulting behavior (display math unless marked inline; "today" and "new" run through the current build and a
prototype of this rule; "boxes" lists the `argSz` values in document order):

| Input | Today | New |
|---|---|---|
| `\frac{1}{1+\frac{1}{x}}`, `\frac{1}{1+\frac{1}{1+\frac{1}{x}}}` | exact, no boxes | exact, boxes −1, −1 (middle fraction only) |
| `\begin{pmatrix}\frac{1}{x}&b\end{pmatrix}`, `\begin{cases}\frac{1}{x}\end{cases}`, `\begin{array}{c}\frac{1}{x}\end{array}` | exact, no boxes | exact, boxes −1, −1 |
| `\frac{1}{\binom{a}{b}}`, `\frac{1}{\tfrac{1}{x}}`, `\frac{1}{\left(\frac{1}{x}\right)}`, `\frac{1}{\sqrt{\frac{1}{x}}}`, `\frac{1}{\color{red}\frac{1}{x}}` | exact, no boxes | exact, boxes −1, −1 |
| `\dfrac{1}{1+\frac{1}{x}}`, `\cfrac{1}{1+\frac{1}{x}}` | exact, no boxes | exact, boxes −1, −1 |
| `\frac{1}{\frac{\displaystyle a}{x}}` | exact, box 1 | exact, boxes −1, 1, −1 |
| `\frac{1}{\frac{\displaystyle\sum_i a}{x}}` | error `\displaystyle` (15); entry `StyleSizeOnly`; box 1 | same error and entry; boxes −1, 1, −1 |
| `\frac{\frac{}{x}}{2}` | exact, no boxes | exact, box −1 (denominator only) |
| `\tfrac{1}{2}`, `\tbinom{a}{b}`, `\tfrac{\sum_i a}{2}` | error `\tfrac` / `\tbinom` (0); entry → `\frac` / `\binom` (`Replacement`) | exact, boxes −1, −1 |
| `\textstyle\frac{1}{2}`, `\textstyle\binom ab` | error `\textstyle` (0); entry `StyleNotApplied` | exact, boxes −1, −1 |
| `\textstyle\dfrac{1}{2}` | error `\textstyle` (0); entry `StyleNotApplied` | exact, no boxes |
| `\textstyle\frac{\sum_i a}{2}` | error `\textstyle` (0); entry `StyleNotApplied`; no boxes | same error and entry; boxes −1, −1 |
| `\textstyle\sum_i a` | error `\textstyle` | unchanged |
| `\frac{1}{\cfrac{1}{x}}`, `\frac{1}{\sfrac{1}{x}}`, `x_{\frac{1}{x}}`, `\begin{aligned}\frac{1}{x}\end{aligned}`, `\frac{\begin{aligned}\frac{1}{x}\end{aligned}}{2}` | exact, no boxes | unchanged |
| inline `\frac{1}{1+\frac{1}{x}}`; inline `\displaystyle\frac{1}{\frac{1}{x}}` | exact; error `\displaystyle` | unchanged |

- Exceptions: only `LatexConversionException`, as today; no new kinds or details.
- Null / empty, thread safety, ownership, async: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: `Fraction` (part boxes), `StartStyle` (the full-size flag also for style D) and
  `FinishStyle` (the extended rule). The box is built the same way as in `StyleBox` (sharing the code is allowed).
- `tools/omml-probe-cases.py`: cases after `FNESTM` (keep the existing ones). `bx(x)` is `x` in an `m:box` with
  `argSz` −1; `y_{1x}` is an `m:sSub` with base `y` and subscript `1x`:
  - `FPBOX`: display, `1/(1+f(bx(1x), bx(1x)))`, `,`, `y_{1x}` (key `m:argSz`);
  - `FPBOXM`: display, a matrix in `m:d` with one cell `f(bx(1x), bx(1x))`, `,`, `y_{1x}` (key `m:argSz`);
  - `FPBOX3`: display, `1/(1+f(bx(1), bx(1+f(1x, 1x))))`, `,`, `y_{z_{1x}}` (key `m:argSz`);
  - `FPBIN`: display, `1/(noBar f(bx(a), bx(b)) in m:d)`, `,`, the same without boxes (key `m:argSz`).
- `tools/render-samples/nested-frac.tsv`: the samples of M1 (header comment line like the other sample files).
- docs/WORD-BEHAVIOR.md, "Works as expected" table, after the row added by 20261213-cfrac-style (last row): construct
  "`m:box` with `argSz` −1 as the whole content of each part of an `m:f` (bar or `noBar`), in display math", result
  "Both parts at script size, also inside a fraction part or a matrix cell; a fraction inside such a part has
  script-script parts; bar gaps stay those of a full-size fraction", used for "`\frac`, `\binom`, `\tfrac`, `\tbinom`
  in text style in display math", checked "2026-12-13, 20261213-nested-frac".
- README changes, in the paragraph that starts with `` `\dfrac` / `\dbinom` / `\cfrac` select display style `` (EN,
  README.md line 141) / `` `\dfrac` / `\dbinom` / `\cfrac` は分数を表示スタイル `` (JA, README.ja.md line 135):
  replace the sentence that starts with `In display math, outside script` / `別行立て数式では、スクリプトスタイル`
  (JA: that sentence and the next one, which starts with `` `\displaystyle` も ``) with the text below; keep the rest.
  - EN: `` In display math, outside script and scriptscript style, Word draws a fraction inside a fraction or a matrix cell at full size. There `\dfrac`, `\dbinom` and `\cfrac` are exact too (for example the continued fraction `\cfrac{1}{1+\cfrac{1}{x}}`), and so is `\displaystyle` when its scope contains no large operator. A fraction in text style there, such as the inner fraction of `\frac{1}{1+\frac{1}{x}}`, a fraction in a matrix cell, or `\tfrac`, gets its parts at script size as in LaTeX, and `\textstyle` before a fraction there is exact when its scope contains no large operator. ``
  - JA: `` 別行立て数式では、スクリプトスタイル・スクリプトスクリプトスタイルの部分を除き、Word は分数や行列のセルの中の分数も元の大きさで描きます。そこでは `\dfrac`・`\dbinom`・`\cfrac`（たとえば連分数 `\cfrac{1}{1+\cfrac{1}{x}}`）もそのまま変換でき、`\displaystyle` も、その範囲に大型演算子がなければそのまま変換できます。そこでのテキストスタイルの分数（`\frac{1}{1+\frac{1}{x}}` の内側の分数、行列のセルの分数、`\tfrac` など）は、LaTeX と同じく分子と分母をスクリプトスタイルの大きさにします。そこで分数の前に置いた `\textstyle` も、その範囲に大型演算子がなければそのまま変換できます。 ``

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
- Existing tests that change (a prototype of 3.2 fails exactly these 13 rows; every other test passes unchanged):
  - `CfracStyleTests.cs:29–48` `FullSizeFractionsAreExact` (9 of its 11 rows fail, since the `\frac` spelling now gets
    part boxes): keep all 11 rows; compute `expected` from the replaced spelling as today, then remove every `m:box`
    whose `m:argSz` is −1 from it (replace the box by its content without `m:argPr`, as `ScriptFractionGetsSizeBox`
    does), and also assert that `Convert(source)` contains no `m:argSz`.
  - `CfracStyleTests.cs:53` (`\textstyle\dfrac{1}{2}` rejected): now exact; remove the row (A6 covers it).
  - `StyleSwitchTests.cs:111` (display `\textstyle\binom ab` rejected): now exact; remove the row (A6 covers it).
  - `StyleSwitchTests.cs:147`, `:149` (display `\tfrac`, `\tbinom` replaced): now exact; remove the rows (A5 covers
    them). The inline `\dfrac` / `\dbinom` rows stay.

## 5. Non-goals

- `\sfrac` / `\nicefrac` (skewed fractions) and their sizes.
- The large-operator condition of `\textstyle` / `\displaystyle` scopes, also when the operator is inside a fraction
  part (`\textstyle\frac{\sum_i a}{2}` stays rejected although Word would match).
- `\lim` and other limit operators under `\textstyle` (not counted as large operators today).
- The bar gaps of a fraction with boxed parts (they stay those of a full-size fraction; Word offers no control).
- Inline math, scripts and other reduced contexts: no change.
- Refactoring the style machinery beyond what the rule needs.

## 6. Implementation freedom

- How the full-size flag and the part box are computed and shared with `StyleBox`, within 3.2.
- Test file name and organisation (a new `NestedFractionTests.cs` is expected) and helpers.

## 7. Acceptance criteria

Display math unless marked inline. "exact" means strict conversion succeeds and approximate conversion returns the
same paragraph with no entries. "Part boxes" means: the `m:num` and `m:den` of the named fraction each have exactly one
child, an `m:box` whose `m:argSz` is −1, and removing those two boxes (replacing each by its content without
`m:argPr`) gives the same paragraph as today's output, written in the test as the conversion with the expected boxes
removed.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\frac{1}{1+\frac{1}{x}}` | exact; the inner fraction has part boxes; the outer fraction's parts contain no box of their own (the only `m:argSz` values are −1, −1) | R1 | Automated |
| A2 | `\frac{1}{1+\frac{1}{1+\frac{1}{x}}}` | exact; only the middle fraction has part boxes; the innermost fraction's parts have no box (`m:argSz` values exactly −1, −1) | R1 | Automated |
| A3 | `\begin{pmatrix}\frac{1}{x}&b\end{pmatrix}`, `\begin{cases}\frac{1}{x}\end{cases}`, `\begin{array}{c}\frac{1}{x}\end{array}`, `\frac{1}{\binom{a}{b}}`, `\frac{1}{\left(\frac{1}{x}\right)}`, `\frac{1}{\sqrt{\frac{1}{x}}}`, `\dfrac{1}{1+\frac{1}{x}}`, `\cfrac{1}{1+\frac{1}{x}}` | exact; the fraction in the cell / part has part boxes (for `\binom`, inside the delimiter); `m:argSz` values exactly −1, −1 | R1 | Automated |
| A4 | `\frac{\frac{}{x}}{2}` | exact; the inner `m:num` is empty; the inner `m:den` holds one box with `argSz` −1 | R1 | Automated |
| A5 | `\tfrac{1}{2}`, `\tbinom{a}{b}`, `\tfrac{\sum_i a}{2}` | exact; part boxes on the fraction | R1, R2 | Automated |
| A6 | `\textstyle\frac{1}{2}`, `\textstyle\binom ab` | exact; part boxes; `\textstyle\dfrac{1}{2}`: exact, no `m:argSz` | R1, R2 | Automated |
| A7 | `\textstyle\frac{\sum_i a}{2}` | strict: `UnsupportedCommand`, detail `\textstyle`, position 0; approximate: one entry (`\textstyle`, `\textstyle`, "", `StyleNotApplied`); paragraph has `m:argSz` values exactly −1, −1 | R2 | Automated |
| A8 | `\frac{1}{\frac{\displaystyle a}{x}}` | exact; `m:argSz` values in document order −1, 1, −1 (the `\displaystyle` box inside the numerator's part box) | R1 | Automated |
| A9 | `\frac{1}{\frac{\displaystyle\sum_i a}{x}}` | strict: detail `\displaystyle`, position 15; approximate: one entry (`\displaystyle`, `StyleSizeOnly`); `m:argSz` values −1, 1, −1 | R3 | Automated |
| A10 | `\frac{1}{\cfrac{1}{x}}`, `\frac{1}{\sfrac{1}{x}}`, `x_{\frac{1}{x}}`, `\begin{aligned}\frac{1}{x}\end{aligned}`, `\frac{\begin{aligned}\frac{1}{x}\end{aligned}}{2}`, inline `\frac{1}{1+\frac{1}{x}}`, inline `\begin{pmatrix}\frac{1}{x}\end{pmatrix}` | exact; no `m:argSz` | R3 | Automated |
| A11 | `\textstyle\sum_i a`; inline `\displaystyle\frac{1}{\frac{1}{x}}`; inline `\tfrac{1}{2}` | unchanged: strict error `\textstyle` (0) with one entry `StyleNotApplied`; strict error `\displaystyle` (0) with one entry `StyleNotApplied`; inline `\tfrac{1}{2}` exact with no `m:argSz` | R3 | Automated |
| A12 | Existing test suites | pass; only the rows named in 4 change (README consistency included) | R3 | Automated |
| M1 | Render check: `tools/render-samples/nested-frac.tsv` with A1, A2, the `pmatrix` and `\binom` inputs of A3, A5 `\tfrac{1}{2}`, and the reference `\frac{1}{x}+x_{1}+\frac{1}{1+\frac{1}{x}}` via `tools/Invoke-ConversionRender.ps1` | The inner parts are the size of the subscript `1`; in A2 the innermost parts are smaller still; the matrix fraction's parts are script size | R1 | Manual (Claude runs the render, hidden Word) |
| M2 | Probe: `tools/Invoke-OmmlProbe.ps1` | `FPBOX`, `FPBOXM`, `FPBIN`: boxed parts the size of the `y_{1x}` subscript; `FPBOX3`: innermost parts the size of `y_{z_{1x}}`'s inner subscript; all `missing: none` | 3.2 | Manual (Claude) |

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
