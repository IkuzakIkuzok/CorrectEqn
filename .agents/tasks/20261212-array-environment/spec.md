# `array` environment

- Status: Approved
- Task ID: 20261212-array-environment
- Branch: agents/array-environment

---

## 1. Objective

Support LaTeX's `array` environment (task 4 of docs/OMML-COVERAGE.md): a column specification with `l c r`, the
vertical position `[t]` / `[b]` / `[c]`, and `@{}` at the edges, written as a Word matrix (`m:m`) with per-column
alignment (`mcJc`) and `baseJc`. Features Word cannot draw (vertical rules, horizontal rules, a removed gap between
two columns) follow the approximate conversion policy. While here, fix a bug shared with the matrix environments:
a row with fewer cells than the others is drawn shifted to the right in Word.

## 2. Requirements

- R1: `\begin{array}[pos]{spec} … \end{array}` converts in strict mode when `spec` contains only `l`, `c`, `r`,
  `*{n}{…}`, whitespace, and `@{}` at the left or right edge; `pos` is `t`, `b`, `c`, or absent.
- R2: Each column is aligned as its letter says; the array sits on the surrounding baseline as `pos` says.
- R3: The spacing matches LaTeX: 1em between columns (Word's default matrix gap), and half that at each outer edge
  unless `@{}` removes it.
- R4: Vertical rules, `\hline`, `\cline`, and `@{}` between two columns are rejected by strict conversion; approximate
  conversion drops them and lists each kind once.
- R5: In every matrix environment (`matrix`, `pmatrix`, …, `smallmatrix`, `array`) a short row is padded with empty
  cells at its end, so its cells stay under the columns LaTeX puts them in.
- R6: Existing conversions are unchanged except as R5 says.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Word findings this design relies on** (probe of 2026-12-12, recorded in docs/WORD-BEHAVIOR.md by this task):
- `m:m` without `cGp` puts exactly 1em between columns, as LaTeX's 2`\arraycolsep` (10pt in a 10pt document).
- `mcs` / `mc` / `mcPr` with `count` and `mcJc` = `left` / `center` / `right` aligns each group of columns; columns not
  covered by `mcs` are centered.
- `mPr baseJc` = `top` puts the first row on the surrounding baseline and `bottom` the last row, in display and inline
  math. `bot` renders like `bottom` but is dropped when the document is saved; `center` is dropped (it is the default).
- A row with fewer `m:e` than the others is drawn with its cells in the **last** columns (missing cells at the start).
- An EN SPACE run (U+2002) inside a delimiter before and after the matrix gives the padding LaTeX draws inside
  `\left( \begin{array}…\end{array} \right)`.

**Syntax.** After `\begin{array}`:
1. An optional `[pos]` (whitespace and comments may precede it, as for `aligned`). `t` → `baseJc top`; `b` →
   `baseJc bottom`; `c` or no option → no `baseJc`. Other values: error in both modes, `UnsupportedEnvironment` with
   detail `array[<value>]` at the position of `\begin`.
2. A required braced column specification. Missing: `MissingArgument` (as for other required arguments).

**Column specification.** Read left to right; whitespace is ignored.
- `l`, `c`, `r`: one column, `mcJc` `left`, `center`, `right`.
- `*{n}{s}`: `s` repeated `n` times (n a positive decimal integer; `s` may itself contain any of these items,
  including `*`).
- At most 255 columns in total (the largest `mcPr count` OMML allows; Word refuses to insert a 256-column matrix).
  The limit is checked while the specification is read, by counting, so that no input (a huge `n`, an `n` with more
  digits than any integer type holds, or nested `*` whose product is huge) makes the reader allocate or loop more than
  the limit allows. More columns: error in both modes (below).
- `@{x}` where `x` is empty or whitespace only:
  - before the first column: removes the left edge padding;
  - after the last column: removes the right edge padding;
  - between two columns: strict → error; approximate → ignored (the gap stays 1em), listed.
- `|`: strict → error; approximate → ignored, listed.
- Anything else, including `@{x}` with non-whitespace `x`, `!{…}`, `>{…}`, `<{…}`, `p{…}`, `m{…}`, `b{…}`, `w{…}{…}`,
  a malformed `*`, or a specification with no column: error in both modes.
- The errors above are `UnsupportedEnvironment` with detail `array{<spec as written>}` at the position of `\begin`.
  Strict conversion reports the first problem in source order (an error in both modes is reported in approximate
  mode too).

**Body.**
- Rows end at `\\` (with `\\*` and `[…]` handled as today), cells at `&`. Cells are in text style, as in the other
  matrix environments (same style handling: a style switch inside a cell ends at the `&` / `\\`).
- Every `&` starts a new cell, so explicitly empty cells count (`a&&c` is three cells, `&b&` is three cells, the
  first and last empty). Padding (see Output) only adds cells after the last cell the row wrote.
- A row with more cells than columns (empty cells included): `MisplacedToken` at the `&` that starts the first extra
  cell, in both modes.
- `\hline` and `\cline{…}` at the start of a row (after `\begin{array}{…}`, after `\\` and its options, or before
  `\end{array}`), any number of them, whitespace and comments between: strict → `UnsupportedCommand` with detail
  `\hline` / `\cline` at its position; approximate → removed, listed. `\cline`'s argument is read as a raw group and
  dropped. Elsewhere (inside a cell, outside an array) they stay `UnsupportedCommand` in both modes.
- `\begin{array}` is allowed in inline and display math, nested in cells, scripts, delimiters, and other environments,
  like `matrix`.

**Output.**
- `m:m` with `m:mPr` containing, in schema order: `baseJc` (only for `t` / `b`), then `mcs` with one `mc` per run of
  consecutive columns with the same alignment (`count` = run length, `mcJc`). `mcs` is always written for `array`.
- Every row has exactly as many `m:e` as the specification has columns (short rows padded at the end with empty `m:e`).
- Edge padding: a run `U+2002` EN SPACE immediately before the `m:m` unless the left edge has `@{}`, and one
  immediately after unless the right edge has `@{}`. The environment's result is these runs and the `m:m`, in order
  (no wrapper). The runs follow the surrounding color, like other runs.
- The array is one unit for whatever follows or contains it, as in LaTeX, where the array is a single box including
  its edge padding: scripts after `\end{array}` take all of the result as their base (`m:sSup` / `m:sSub` /
  `m:sSubSup` whose `m:e` holds the runs and the `m:m`), never only the last run. Today `Atom` passes a primary's whole
  result to `Scripts`, which already gives this; the acceptance cases pin it.
- An empty cell is an `m:e` with no children, whether written or padded.
- Matrix environments other than `array` keep their current output, except that short rows are padded at the end to
  the longest row's cell count (`cases` already does this).

**Approximation entries** (parser approximations, listed once per kind, in source order of the first occurrence):

| Kind | Original | Replacement |
|---|---|---|
| Vertical rule | `\begin{array}{c\|c}` | `\begin{array}{cc}` |
| `@{}` between columns | `\begin{array}{c@{}c}` | `\begin{array}{cc}` |
| `\hline` | `\hline` | (removed) |
| `\cline` | `\cline{…}` | (removed) |

(`\|` in the table above stands for a single vertical bar.) These are display strings for the dialog; they do not go
into `LatexApproximations.Entries`.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: `array` in `Environment`, the column specification reader, `\hline` / `\cline`
  at row starts, row padding for matrix environments, the approximation display strings.
- `CorrectEqn.Core/LatexSymbols.cs`: `array` added to `Environments`.
- Tests: a new `CorrectEqn.Core.Tests/ArrayEnvironmentTests.cs`; `ConversionTests.cs:445` (which expects `array` to be
  unsupported) changes to another environment that stays unsupported (`multline`).
- `README.md` / `README.ja.md`:
  - Matrices row: add `array` (`l c r`, `*{n}{…}`, `[t]`/`[b]`/`[c]`, `@{}` at the edges).
  - A paragraph after the Matrices-related prose: what is supported, that vertical rules, `\hline`, `\cline` and
    `@{}` between columns are rejected by strict conversion and dropped by approximate conversion; that other column
    types and `@{text}` are not supported.
  - Approximate conversion section: one prose sentence for the four approximations (not a `- ` bullet, so
    `ReadmeConsistencyTests` C5 does not read it as a `LatexApproximations` entry).
  - Not supported: remove `array` from the Environments bullet; add `\multicolumn`, `@{text}` and the other column
    types (`p{…}` etc.).
  - Japanese and English name the same commands (C6).
- `docs/WORD-BEHAVIOR.md`: the findings listed at the top of 3.2, including the `cGpRule` values measured (0 and
  default: 1em; 1: 1.5em; 2: 2em; 3: `cGp` in twips, absolute; 4: `cGp` in units of 0.5em), and that Word inserts a
  255-column matrix (`mcPr count` 255) but refuses one with 256.
- `docs/OMML-COVERAGE.md`: task 4's ID; the `mcs`, `baseJc` rows of `mPr` updated (A for `array`); `cGp` stays B.

## 4. Constraints

- Compatibility: no public API change; .NET Framework 4.7.2, C# 14.
- Dependencies: none. Core depends only on the BCL; tests use xUnit only.
- Do not modify: the add-in project, `LatexApproximations.cs`, the behavior of other environments beyond R5.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Design rules (from docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core.
  - Code and comments are in English.
  - Characters that cannot be told apart by eye (U+2002) are written as ` ` with the Unicode name in a comment.
  - Where Word cannot reproduce what the LaTeX asks for, strict conversion rejects it and approximate conversion
    drops or replaces that part and lists it; nothing is silently ignored.

## 5. Non-goals

- `\multicolumn`, `@{text}`, `!{…}`, `>{…}`, `<{…}`, `p{…}` / `m{…}` / `b{…}` / `w{…}{…}` columns.
- `\arraystretch`, `\arraycolsep`, `\extrarowheight`.
- `cGp` (column gap) settings, and the size of the gaps in scripts (LaTeX's are absolute, Word's scale with the size;
  the same holds for the existing matrices).
- `tabular` and other text-mode tables.
- Changing `cases` or the delimiters of the matrix environments.

## 6. Implementation freedom

- How the column specification is parsed (a small recursive reader is fine) and how errors carry their position.
- Names of private helpers and how `Environment` is split to keep it readable.

## 7. Acceptance criteria

All automated cases compare the produced OMML structure (element names, `mcJc` / `count` / `baseJc` values, cell
contents), not just success.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\begin{array}{lcr}a&b&c\\dd&e&f\end{array}` | Run U+2002, `m:m` with `mcs` = (1,left)(1,center)(1,right), two rows of 3 cells, run U+2002; no `baseJc` | R1 R2 R3 | Automated |
| A2 | `{ccr}`, `{*{2}{c}r}`, `{*{2}{*{1}{c}}r}`, `{ c c r }` | Identical OMML: `mcs` = (2,center)(1,right) | R1 | Automated |
| A3 | `[t]`, `[b]`, `[c]`, no option, ` [t]` after whitespace/comment, inline mode with `[t]` | `baseJc` top / bottom / absent / absent / top / top | R2 | Automated |
| A4 | `[x]` | `UnsupportedEnvironment`, detail `array[x]`, position of `\begin`, in both modes | 3.2 | Automated |
| A5 | `{@{}cc}`, `{cc@{}}`, `{@{}cc@{}}`, `{@{ }cc}` | Left run absent / right run absent / both absent / left run absent | R3 | Automated |
| A6 | `\left(\begin{array}{cc}a&b\end{array}\right)` | `m:d` whose `m:e` holds run U+2002, `m:m`, run U+2002 | R3 | Automated |
| A7 | `{c|c}` strict; same approximate | `UnsupportedEnvironment` `array{c|c}` at `\begin`; approximate output equals `{cc}`'s, one entry `\begin{array}{c|c}` → `\begin{array}{cc}` | R4 | Automated |
| A8 | `{c@{}c}` strict; approximate | Same pattern as A7 with the `@{}` entry | R4 | Automated |
| A9 | `\begin{array}{cc}\hline a&b\\\hline\cline{1-2} c&d\\\hline\end{array}` strict; approximate | Strict: `UnsupportedCommand` `\hline` at the first `\hline`. Approximate: equals the array without the rules; entries `\hline` → (removed) and `\cline{…}` → (removed), once each | R4 | Automated |
| A10 | `a\hline b` (outside array), `\begin{array}{c}a\hline\end{array}` (inside a cell) | `UnsupportedCommand` `\hline` in both modes | 3.2 | Automated |
| A11 | `{c|c@{}c}` approximate | Two entries, in source order (`|` first) | R4 | Automated |
| A12 | `{p{2cm}}`, `{c@{,}c}`, `{>{\bf}c}`, `{}`, `{*{0}{c}}`, `{*{x}{c}}`, `{q}` | `UnsupportedEnvironment` with detail `array{<spec>}` in both modes | 3.2 | Automated |
| A13 | `\begin{array}{cc}a&b&c\end{array}` | `MisplacedToken` at the second `&`, both modes | 3.2 | Automated |
| A14 | `\begin{array}{ccc}a\\b&c\end{array}` | Rows of 3 cells each; padding at the end (`a`, empty, empty) | R5 | Automated |
| A15 | `\begin{pmatrix}a&b&c\\d\end{pmatrix}`, same with `matrix` and `smallmatrix` | Second row has 3 cells: `d`, empty, empty | R5 | Automated |
| A16 | `\begin{array}{c}\frac{a}{b}\end{array}` in display | Same cell content as `\begin{matrix}\frac{a}{b}\end{matrix}` (text style; fractions behave as in `matrix`) | 3.2 | Automated |
| A17 | `\begin{array}{c}a\\b\end{array}` nested in a cell of another array, in `x_{…}`, in `aligned` | Converts; nested `m:m` | 3.2 | Automated |
| A18 | `\color{red}` before the array | Edge runs carry the color like other runs | 3.2 | Automated |
| A19 | `ReadmeConsistencyTests` | Pass with the README changes | 3.3 | Automated |
| A20 | Existing tests | Pass, except `ConversionTests.cs:445` changed per 3.3 (a scan of the test sources before approval found no matrix test with rows of different lengths) | R6 | Automated |
| A22 | `\begin{array}{c}a\end{array}^{2}`, `…_{i}`, `…^{2}_{i}`; `\begin{array}{@{}c@{}}a\end{array}^{2}` | One `m:sSup` / `m:sSub` / `m:sSubSup` whose `m:e` holds run U+2002, `m:m`, run U+2002 (for `@{}…@{}`: only the `m:m`); the script is not attached to the last run alone, and no element of the array is outside the script structure | 3.2 | Automated |
| A23 | `\sum_i \begin{array}{c}a\end{array}` and `\sqrt{\begin{array}{c}a\end{array}}` | The three elements stay together in the operand / radicand | 3.2 | Automated |
| A24 | `{*{255}{c}}`, `{*{15}{*{17}{c}}}` | 255 columns (`mcs` = one `mc`, count 255) | 3.2 | Automated |
| A25 | `{*{256}{c}}`, `{*{16}{*{16}{c}}}`, `{c*{255}{c}}`, `{*{1000000000}{c}}`, `{*{99999999999999999999999}{c}}`, `{*{1000000}{*{1000000}{*{1000000}{c}}}}` | `UnsupportedEnvironment` `array{<spec>}` in both modes; the whole theory finishes within 5 seconds (no expansion before the check) | 3.2 | Automated |
| A26 | `{ccc}` body `a&&c\\&b&\\&&` | Rows (a, ∅, c), (∅, b, ∅), (∅, ∅, ∅); ∅ is an `m:e` with no children | 3.2 R5 | Automated |
| A27 | `{cccc}` body `&b&\\a`; `pmatrix` body `&b&\\a` | (∅, b, ∅, ∅), (a, ∅, ∅, ∅); `pmatrix`: (∅, b, ∅), (a, ∅, ∅) | R5 | Automated |
| A28 | `{cc}` body `a&b&`; `{cc}` body `&&&` | `MisplacedToken` at the second `&` / at the second `&` (the one starting the third cell), both modes | 3.2 | Automated |
| A21 | Render with `tools/Invoke-ConversionRender.ps1`: A1, A3 (t/b, display and inline), A6 next to `pmatrix`, A9 approximate, A14, A15 | Matches the LaTeX rendering of the same input (Claude compares with pdflatex output; the human checks by eye) | R2 R3 R5 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected.

## 9. Open questions

-
