# Explicit spaces of \iff / \implies / \impliedby and between align pairs

- Status: Approved
- Task ID: 20261214-explicit-spaces
- Branch: agents/explicit-spaces

---

## 1. Objective

Two spaces that LaTeX writes explicitly are missing in Word. amsmath defines `\iff`, `\implies` and `\impliedby` as
`\;\Longleftrightarrow\;`, `\;\Longrightarrow\;` and `\;\Longleftarrow\;`, but the converter emits only the arrow.
In `align` and `aligned`, LaTeX separates the column pairs (`a&=b & c&=d`) by a gap, but the converter puts nothing
between them, so Word sets the pairs close together. amsmath separates the pairs of `aligned` by `\minalignsep`
(10pt, a `\quad` at 10pt), and spreads the pairs of `align` / `align*` across the line (free width divided evenly,
at least `\minalignsep`), which `m:eqArr` cannot do; a `\quad` is used for both (agreed approximation for `align`).
Success: both spaces appear, as `\;` and `\quad` do today.

## 2. Requirements

- R1: `\iff`, `\implies` and `\impliedby` produce a U+2004 run, the arrow run, and a U+2004 run, in every style.
- R2: In `align`, `align*` and `aligned`, a U+2003 run is inserted directly before every even-numbered `&` of
  a row.
- R3: Nothing else changes; the README describes both (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 `\iff`, `\implies`, `\impliedby`

- Output at the command's place: `m:r` U+2004, `m:r` with the arrow (U+27FA, U+27F9, U+27F8, as today), `m:r` U+2004.
  Each space run is formatted like a `\;` written at that place (same color, same style formatting); the arrow run is
  as today.
- In every style, including script and scriptscript (amsmath's `\;` is not limited to display and text style).
- The command is still a relation: it ends a large-operator operand and a function operand as today, and both space
  runs are outside the operand (`\sum_i a_i\iff b` → `nary{… e{a_i}}[U+2004][⟺][U+2004][b]`).
- Scripts attached to the command (`\iff^a`) apply to the arrow run only; the spaces stay outside.
- The comma rule is unchanged: after `,` / `;` its thin space comes right after the punctuation (`a,\iff b` →
  `[a][,][U+2009][U+2004][⟺][U+2004][b]`).
- `\Longleftrightarrow`, `\Longrightarrow`, `\Longleftarrow` are unchanged (no spaces).
- Relation runs of 20261214-math-classes (README "Word spaces a few symbols differently…"): the command is one `Rel`
  item whose output is the three runs. When it is in a corrected run (next to `:` or an x-arrow), only the arrow run
  (with its scripts) is wrapped in the `m:box`; its two U+2004 runs stay outside the box, and the relation spaces of
  the corrected run go outside them. Examples (today → new):
  `a:\iff b`: `[a][U+2004]▢[:]▢[⟺][U+2004][b]` → `[a][U+2004]▢[:][U+2004]▢[⟺][U+2004][U+2004][b]`;
  `a\xrightarrow{f}\iff b`: `[a][U+2004]groupChr▢[⟺][U+2004][b]` →
  `[a][U+2004]groupChr[U+2004]▢[⟺][U+2004][U+2004][b]`.
  A `Bin` next to the command is boxed only as math-classes already does (next to a corrected run); `a\iff -1` stays
  unboxed (`[a][U+2004][⟺][U+2004][−][1]`; Word keeps the minus a prefix sign there, probe 2026-12-14 G4).

### 3.2 Gap between alignment pairs

- In `align`, `align*` and `aligned`, the `&` tokens of each row are counted from 1. Before every
  even-numbered `&` (the one that starts a new pair), a `m:r` holding U+2003 is inserted directly before the `&` run.
  It carries no color and no style formatting (like the `&` run), and it is outside every style box (style scopes
  close at `&` before it is added, as for the `&` run).
- The relation spaces of 20261214-math-classes are unchanged: a cell still ends a relation run, and the U+2003 run is
  not an item.
- Rows are counted separately (`\\` restarts the count). Other environments (`split`, `gather`, `gathered`, `cases`,
  matrices, `array`) are unchanged. `split` has one alignment point per row in LaTeX (a second `&` is an "Extra
  alignment tab" error, checked with LuaLaTeX); the converter's acceptance of more `&` there is not changed.
- Example: `\begin{aligned}a&=b&c&=d\end{aligned}` → today `eqArr{e{[a][&][=][b][&][c][&][=][d]}}`, new
  `eqArr{e{[a][&][=][b][U+2003][&][c][&][=][d]}}`.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` (`LatexParser`, and the symbol table if the arrows are emitted from there).
- README changes (`README.md` and `README.ja.md`, "Supported LaTeX"):
  - In the paragraph on `,` / `;` spacing, replace the last sentence "Other spacing between math items is left to
    Word, except for the symbols in the next paragraph." / 「それ以外の数式要素間の空白は、次の段落の記号を除いて Word
    に任せます。」 with "Other spacing between math items is left to Word, except as described in the next two
    paragraphs." / 「それ以外の数式要素間の空白は、次の2つの段落で説明するものを除いて Word に任せます。」
  - Add one paragraph directly after the paragraph "Word spaces a few symbols differently from LaTeX…" /
    「Word では一部の記号の空白が LaTeX と異なるため…」:
  - EN: "`\iff`, `\implies`, and `\impliedby` include the spaces amsmath puts around their arrows, as `\;` does. In
    `align`, `align*`, and `aligned`, a `\quad` space separates the column pairs (`a &= b & c &= d`). In `align` and
    `align*`, LaTeX spreads the pairs across the line; Word shows them a `\quad` apart, or spreads them
    itself when the rows have equation numbers."
  - JA: 「`\iff`、`\implies`、`\impliedby` には、amsmath と同じく矢印の前後に `\;` と同じ空白が入ります。`align`、`align*`、`aligned` では、列の組（`a &= b & c &= d`）の間に `\quad` と同じ空白が入ります。`align` と `align*` では、LaTeX は組を行全体に広げますが、Word では `\quad` 分の間隔になります。式番号の付いた行では、Word も組を行全体に広げます。」

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, `docs/WORD-BEHAVIOR.md`, `tools/`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge stays in `CorrectEqn.Core`; `ReadmeConsistencyTests` stay
  green; README wording rules (user-facing, both languages with the same meaning, one feature per paragraph).
- Existing tests whose expected values change (replace the expected value; keep the input):
  - `CoverageTests.cs` lines 71–72 (`\implies`, `\iff` in `SymbolProducesSingleRunAndRelationBoundary`): the
    single-run check and the 3-children check no longer hold for these two. Move them to a new test that expects
    `[U+2004][arrow][U+2004]` alone and `nary … [U+2004][arrow][U+2004][b]` after `\sum_i a_i`, and remove the rows.
  - `LatexSymbolTests.cs` line 49 (`\impliedby`, `CommandProducesExpectedStructure`, one `m:r`): move it the same way.
  - `MathClassSpacingTests.cs` lines 113–114 (`\begin{aligned}f:&A&:b&:c\end{aligned}`, three `&` in one row): the
    expectation becomes `[f][THICK]box{e{[:]}}[&][A][QUAD][&]box{e{[:]}}[THICK][b][&][THICK]box{e{[:]}}[THICK][c]`
    (U+2003 before the 2nd `&`).
  - `MathClassSpacingTests.cs` `ReadmeDocumentsCorrections` (lines 170–171): the expected preceding sentence becomes
    the new one of 3.3.
  - `ConversionTests.cs` lines 341–358 (`AlignmentRunsPreservePositionsAndSeparateNumbers`,
    `\begin{<env>}&12&34&&56&\end{<env>}`): for `align`, `align*` and `aligned` the expected row content becomes
    `["&", "12", " ", "&", "34", "&", " ", "&", "56", "&"]` (U+2003 before the 2nd and 4th `&`); the
    `split` row keeps `["&", "12", "&", "34", "&", "&", "56", "&"]`. Keep the other assertions (every item is an
    `m:r` with one `m:t`, no `m:aln`). (Added 2026-12-14 after Codex run 1; omitted from the first Approved version.)
  The other tests with `align`-type rows have one `&` per row (checked on 3e6eb3c: `ConversionTests.cs` lines 25, 317,
  415, 474, `ColorConversionTests.cs` line 68, `EquationReferenceTests.cs` line 177,
  `MathClassSpacingTests.AlignmentRightHandCellsHaveImplicitOther`). `MathClassTests` checks only classes (`\iff`
  etc. stay `Rel`). All other existing tests must pass unchanged.

## 5. Non-goals

- Spacing of other relations or of `\Longleftrightarrow` etc.; `\colon`; the comma rule.
- Column gaps in `gather`, `cases`, matrices, `array`, `alignat`, `flalign`.
- Changes to the rules of 20261214-math-classes (class table, boxes, relation spaces) beyond 3.1's last bullet.

**Later note (2027-01-02)**: In the item "Column gaps in `gather`, `cases`, matrices, `array`, `alignat`, `flalign`.", the part `alignat` was resolved in task 20270102-amsmath-alignments; `flalign` is only approximated, with `align`'s gaps.

## 6. Implementation freedom

- Where the three runs are produced (symbol table entry or parser), and how `&` is counted.
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\iff`, `\implies`, `\impliedby` alone, inline and display | exactly three `m:r`: U+2004, the arrow (U+27FA / U+27F9 / U+27F8), U+2004 | R1 | Automated |
| A2 | `a\iff b` | `[a][U+2004][⟺][U+2004][b]` | R1 | Automated |
| A3 | `x^{a\iff b}`, `\scriptscriptstyle a\implies b` | spaces present in the script / scriptscript style | R1 | Automated |
| A4 | `\sum_i a_i\iff b`, `\sin x\implies y` | operand ends before the first U+2004; spaces outside the operand | R1 | Automated |
| A5 | `\color{red}a\iff b` | both space runs red, as `\color{red}a\;b`'s space run | R1 | Automated |
| A6 | `\mathbf{a\iff b}` | space runs formatted as `\mathbf{a\;b}`'s space run | R1 | Automated |
| A7 | `\iff^a` | `sSup` with base `⟺`, U+2004 runs outside it | R1 | Automated |
| A8 | `a,\iff b` | `[a][,][U+2009][U+2004][⟺][U+2004][b]` | R1 | Automated |
| A9 | `\Longleftrightarrow`, `a\Longrightarrow b` | unchanged (one run; no U+2004) | R3 | Automated |
| A10 | `\begin{aligned}a&=b&c&=d\end{aligned}` | example of 3.2 | R2 | Automated |
| A11 | `align`, `align*` with `a&=b&c&=d&e&=f\\g&=h&i&=j` (display mode; the converter accepts these today) | U+2003 before the 2nd and 4th `&` of row 1 and the 2nd `&` of row 2 | R2 | Automated |
| A12 | `\begin{aligned}a&=b\\c&=d\end{aligned}`, `\begin{gathered}a\\b\end{gathered}`, `\begin{cases}a&b\\c&d\end{cases}`, `\begin{matrix}a&b&c\end{matrix}`, `\begin{split}a&=b&c&=d\end{split}` (display) | unchanged (no U+2003) | R2, R3 | Automated |
| A13 | `\begin{aligned}\color{red}a&=b&c&=d\end{aligned}` | the U+2003 run has no color | R2 | Automated |
| A14 | changed rows of 4 (CoverageTests 71–72, LatexSymbolTests 49, MathClassSpacingTests 113–114 and 170–171, ConversionTests 341–358) | CoverageTests / LatexSymbolTests rows moved to the new tests of A1–A2; MathClassSpacingTests and ConversionTests expectations as in 4 | R1, R2 | Automated |
| A15 | README paragraphs of 3.3 in both languages; `ReadmeConsistencyTests` | text present; tests green | R3 | Automated + review |
| A16 | `a:\iff b`, `a\xrightarrow{f}\iff b`, `a\iff -1`, `x:\implies^a y` | as in 3.1 (last bullet); the last: `[x][U+2004]▢[:][U+2004]▢sSup{⟹}{a}[U+2004][U+2004][y]` | R1 | Automated |
| A17 | `\begin{aligned}\scriptstyle a&=b&c&=d\end{aligned}`, `\begin{aligned}a&=b\color{red}&c&=d\end{aligned}` | U+2003 run before the 2nd `&`, outside the style box, uncolored | R2 | Automated |
| A18 | `tools/Compare-ConversionOutputs.ps1` run from a 3e6eb3c checkout (baseline: its build; candidate: the task build) | every differing input contains `\iff`, `\implies`, `\impliedby`, or an `align`-type row with two or more `&` (Claude checks the list) | R3 | Manual (Claude) |
| M1 | `tools/render-samples/explicit-spaces.tsv`: A2, A3, A10, A11, A16 in display, plus `\begin{align}a&=b&c&=d\\eeee&=f&g&=h\end{align}` the same rows in `align*` and `aligned`, the `align` rows with `\notag` on both, and the em references `a\quad a` and `aa` in display. Render the file with `tools/Invoke-ConversionRender.ps1` (Word closed) twice: with the task build and with the 3e6eb3c build (baseline, no gap); render the `\iff` and `aligned` inputs with LuaLaTeX (10pt) | `\iff` family (A2, A3, A16) and `aligned`: gaps match the LuaLaTeX rendering (`aligned` pairs are `\minalignsep` = 10pt apart, a `\quad` at 10pt). `align` / `align*` without equation numbers (all rows `\notag`, or `align*` without `\tag`): in the row whose first pair is widest (row 2), the second pair starts one `\quad` further right than in the baseline rendering (the width difference between `a\quad a` and `aa`). With equation numbers, Word spreads the pairs across the line in the baseline too (found in M1 on 2026-12-14; README states it); check only that the pairs stay spread; the second pair's alignment point is aligned across rows; the pairs are not spread across the line as in LaTeX (intended, see 1) | R1, R2 | Manual (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. A18 needs no Word; M1 needs Word closed.

## 9. Open questions

-
