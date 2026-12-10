# Colour: \color and \textcolor

- Status: Approved
- Task ID: 20261210-color
- Branch: agents/color

---

## 1. Objective

`\color` and `\textcolor` are only offered through approximate conversion, with the colour removed. Word can show
colour in equations, so convert them exactly.

Checked in Claude's own Word instance (2026-12-10):

- `w:color` in a math run's `w:rPr` colours the run (also text runs with `m:nor`, and several colours side by side).
- The characters a structure draws itself (fraction bar, radical sign, `m:d` delimiters, the n-ary symbol, accent,
  bar, group character, border box, the delimiters around a matrix) stay black when only the runs are coloured. They
  take the colour of `w:color` in the structure's `m:ctrlPr` (`<m:fPr><m:ctrlPr><w:rPr><w:color …/></w:rPr></m:ctrlPr></m:fPr>`).
  Word keeps these `m:ctrlPr`.
- Colour is run formatting, which the add-in keeps since 20261210-paragraph-restore.

Colour values are xcolor's (TeX Live 2024 `xcolor.sty`, which loads the base colours in every document that uses
xcolor).

## 2. Requirements

- R1: `\textcolor{spec}{x}` colours x; `\color{spec}` colours the rest of the current group, as in LaTeX.
- R2: Structures entirely inside the coloured part are coloured completely (runs and structure characters).
- R3: Colour specifications that cannot be converted exactly are errors in strict conversion and are dropped, with
  notice, in approximate conversion.
- R4: Everything else is unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

- `LatexErrorKind` gains `UnsupportedColor` (Detail = the colour specification as written, see 3.2).
- No other change. (`Approximation` and `ConvertApproximately` are unchanged; see 3.4.)

### 3.2 Colour specifications

Syntax: `\color{name}`, `\color[model]{values}`, `\textcolor{name}{x}`, `\textcolor[model]{values}{x}`. The result
is a colour `RRGGBB` (six upper-case hex digits).

- Names (xcolor base colours) → RGB components:

  | Name | RGB | | Name | RGB |
  |---|---|---|---|---|
  | `red` | 1, 0, 0 | | `cyan` | 0, 1, 1 |
  | `green` | 0, 1, 0 | | `magenta` | 1, 0, 1 |
  | `blue` | 0, 0, 1 | | `yellow` | 1, 1, 0 |
  | `brown` | .75, .5, .25 | | `olive` | .5, .5, 0 |
  | `lime` | .75, 1, 0 | | `black` | 0, 0, 0 |
  | `orange` | 1, .5, 0 | | `darkgray` | .25, .25, .25 |
  | `pink` | 1, .75, .75 | | `gray` | .5, .5, .5 |
  | `purple` | .75, 0, .25 | | `lightgray` | .75, .75, .75 |
  | `teal` | 0, .5, .5 | | `white` | 1, 1, 1 |
  | `violet` | .5, 0, .5 | | | |

- Models:
  - `rgb`: three numbers in [0, 1] separated by commas.
  - `RGB`: three integers in [0, 255].
  - `HTML`: six hex digits (either case).
  - `gray`: one number g in [0, 1] = RGB g, g, g.
- A component c in [0, 1] becomes `floor(c × 255 + 0.5)` (so .5 → 80, .25 → 40, .75 → BF, as xcolor's HTML
  conversion). Numbers are written as in LaTeX: digits with an optional `.` (e.g. `1`, `0.5`, `.5`); spaces around
  values and commas are allowed.
- Anything else is `UnsupportedColor`: other names (dvipsnames, svgnames, user colours), colour expressions (`red!50`,
  `-red`, `red!30!blue`), other models (`cmyk`, `hsb`, `Gray`, `wave`, …), several models (`rgb/cmyk`), values out
  of range or of the wrong count or form. Position = the colour command; Detail = the source text from the `[` or
  `{` after the command to the `}` closing the specification, inclusive (e.g. `{red!50}`, `[cmyk]{0,1,1,0}`).
- Missing specification or missing `{x}` of `\textcolor` → `MissingArgument`, Detail = the command. An unclosed
  `[` or `{` → `UnbalancedGroup` (as `\sqrt[n{x}`).
- Order: a colour command first reads its whole form (optional `[model]`, the `{…}` specification, and for
  `\textcolor` its argument, all well-formed); only then is the specification judged. So the form errors above always
  win over `UnsupportedColor` (`\textcolor{red!50}` → `MissingArgument`).

### 3.3 Where colour applies

- `\textcolor{spec}{x}`: the converted x (an argument as for other commands: braced group or single token).
- `\color{spec}`: everything after it up to the end of the innermost enclosing group, where a group ends at: the `}`
  of a braced group or of a command argument, `\right` of the enclosing `\left` (not `\middle`, as in LaTeX), `&` and `\\` (a cell
  or row ends the group), `\end` of the enclosing environment, `]` of an optional argument, and the end of the
  formula.
- `\color` in a single-token argument position (e.g. `x^\color{red}2`, `\frac\color{red}{a}{b}`) → `MisplacedToken`,
  Detail `\color`.
- Applying colour C to the converted elements of the coloured part:
  - every `m:r` gets `w:color` with `w:val` = C in its `w:rPr` (created after `m:rPr` if absent; in `w:rPr`,
    `w:color` comes after `w:b` / `w:i`), unless it already has a `w:color` (an inner colour wins);
  - every structure element (`m:acc`, `m:bar`, `m:borderBox`, `m:box`, `m:d`, `m:eqArr`, `m:f`, `m:func`,
    `m:groupChr`, `m:limLow`, `m:limUpp`, `m:m`, `m:nary`, `m:phant`, `m:rad`, `m:sPre`, `m:sSub`, `m:sSubSup`,
    `m:sSup`) gets in its properties element (`m:accPr`, … created as the first child if absent) an `m:ctrlPr` as
    the last child containing `<w:rPr><w:color w:val="C"/></w:rPr>`, unless it already has one with a colour.
- In other words, each structure takes the colour in effect where its command appears, and each run the colour in
  effect where it appears. Elements produced outside the coloured part are not changed: in `\frac{\color{red}a}{b}`
  only a is red (as in LaTeX). "Not coloured" means no `w:color` / `m:ctrlPr`: the text colour of the paragraph
  applies.
- `\left … \right`: the `m:d` takes the colour in effect at `\left` (`\color{blue}\left( \color{red} x \right)` → both
  delimiters blue, x red). Limitation (README): LaTeX colours the right delimiter (and `\middle`) with the colour in
  effect where they appear (red in the example); Word has one colour for all delimiters of an `m:d`, so they follow
  the left one.
- Equation numbers (`\tag`, automatic numbers) are never coloured.
- Fonts, approximations and all other conversions are unaffected by colour: removing every `w:color` and every
  colour-only `m:ctrlPr` from a result, then joining adjacent `m:r` whose `m:rPr` and `w:rPr` are equal (their
  `m:t` text concatenated), gives the result for the same input with the colour commands removed
  (`\textcolor{spec}{x}` → `{x}`, `\color{spec}` → nothing), joined the same way. Runs are split only where the
  colour changes (`1\color{red}2` → an uncoloured run `1` and a red run `2`); within one colour runs are formed
  as now (`\color{red}12` → one red run `12`). Colour commands take no part in font decisions
  (`\mathbf{\textcolor{red}{\mathrm{x}}}` is an upright, non-bold red x, as `\mathbf{{\mathrm{x}}}`).

### 3.4 Approximate conversion

- Remove the `\color` and `\textcolor` rows from `LatexApproximations` (they would now clash with built-in names).
- In `ConvertApproximately`, a colour command whose specification is `UnsupportedColor` is converted without colour
  (its content kept, `\textcolor`'s x as `{x}`) and reported as an approximation with the same display strings as
  before: `\color` / `\color{…}` / "" and `\textcolor` / `\textcolor{…}{x}` / `x` (each command once, in order of first
  use, listed after the macro approximations). The add-in's dialog, including the line
  「色の指定は失われます。」, needs no change.
- Only `UnsupportedColor` is approximated. Every other error is raised by `ConvertApproximately` as by `Convert`, also
  inside or around a colour command: a malformed form (3.2: `MissingArgument`, `UnbalancedGroup`), a misplaced
  `\color` (`MisplacedToken`), and any error in the coloured content (`\textcolor{red!50}{\frac{a}}` →
  `MissingArgument` for `\frac`).
- `Convert` (strict) never drops a colour.

### 3.5 Structure

- Core: `LatexParser.cs` (commands, scope, applying colour), a small colour-specification parser (new internal file
  allowed), `LatexInput.cs` (`UnsupportedColor`), `LatexApproximations.cs`, `OmmlConverter.cs` (pass the approximate
  mode to the parser and collect its approximations).
- Add-in: `LatexSelectionConverter.Describe`: `UnsupportedColor` → 「対応していない色の指定です: 」 + Detail.

## 4. Constraints

- Compatibility: net472, LangVersion 14.
- Dependencies: none added.
- Do not modify: `LatexMacros.cs`, `MacroFile.cs`. Existing tests stay unchanged except the colour cases of
  `ApproximateConversionTests.cs` (rows for `\color` / `\textcolor` in the formatting-rows and unsupported-forms
  tests): replace them with 3.4's behaviour (an unsupported specification is approximated; `\color[rgb]{1,0,0}x` is
  now strict). List each changed test in the final report.
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes; methods
  short and at one level of abstraction. Numbers are parsed with the invariant culture.
- Design rules (docs/DEVELOPMENT.md): Core references no Office assemblies; Japanese only in the add-in.
- Docs: `README.md` / `README.ja.md`: a "Colour" row in the Supported table (commands, names, models); remove colour
  from the approximate-conversion list except "unsupported colour specifications are dropped"; in "Not supported":
  colour expressions, other models and named-colour sets, `\definecolor`, `\colorbox` / `\fcolorbox`, and the
  `\left … \right` limitation of 3.3.

## 5. Non-goals

- `\colorbox`, `\fcolorbox`, `\pagecolor`, `\definecolor`, `\colorlet`, colour expressions, `cmyk` / `hsb` / other
  models, dvipsnames / svgnames.
- Colouring equation numbers.

## 6. Implementation freedom

- How the scope of `\color` is implemented (e.g. a marker resolved when the enclosing sequence ends); helper names;
  test structure.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\textcolor{c}{x}` for each of the 19 names | run x with `w:color` = the table value (e.g. `brown` → `BF8040`, `gray` → `808080`, `olive` → `808000`) | R1 | Automated |
| A2 | `\color[rgb]{1,0.5,0}x`, `\color[rgb]{ .25 , .75 , 1 }x`, `\color[RGB]{128,0,255}x`, `\color[HTML]{00b050}x`, `\color[gray]{0.5}x` | `FF8000`, `40BFFF`, `8000FF`, `00B050`, `808080` | R1 | Automated |
| A3 | `a\color{red}b+c`, `a{\color{red}b}c`, `\frac{\color{red}a}{b}`, `\sqrt{\color{red}x}y` | colour on b, +, c / only b / only a / only x (not y, not the radical) | R1 | Automated |
| A4 | `\begin{pmatrix}\color{red}a&b\\c&d\end{pmatrix}`, `\begin{align}\color{red}a&=b\\c&=d\end{align}` | only a coloured | R1 | Automated |
| A5 | `\textcolor{red}{\frac{a}{b}}`, `\textcolor{red}{\sqrt{x}}`, `\textcolor{red}{\left(x\right)}`, `\textcolor{red}{\sum_{i}^{n}a_i}`, `\textcolor{red}{\hat{x}}`, `\textcolor{red}{\overline{x}}`, `\textcolor{red}{\boxed{x}}`, `\textcolor{red}{\begin{pmatrix}1&2\end{pmatrix}}` | every run and every structure element inside has the colour (runs via `w:color`, structures via `m:ctrlPr`) | R2 | Automated |
| A6 | `\textcolor{red}{a\textcolor{blue}{b}c}`, `\color{red}a\color{blue}b` | a, c red and b blue / a red, b blue | R1 | Automated |
| A7 | `\textcolor{red}{\textbf{T}}`, `\textcolor{red}{\text{t}}` | the text run keeps `m:nor`; `w:rPr` = `w:b` then `w:color` / only `w:color` | R1 | Automated |
| A8 | `\left(\color{red}x\right)`, `\color{blue}\left(\color{red}x\right)`, `\left(x\color{red}\middle|y\right)` | x red, `m:d` not coloured / x red, `m:d` blue / y red, `m:d` not coloured | 3.3 | Automated |
| A9 | `\color{red!50}x`, `\color{-red}x`, `\color{Dandelion}x`, `\color[cmyk]{0,1,1,0}x`, `\color[rgb]{1,0}x`, `\color[rgb]{2,0,0}x`, `\color[RGB]{256,0,0}x`, `\color[HTML]{FF00}x`, `\textcolor[gray]{x}{y}` | `UnsupportedColor`, position of the command, Detail `{red!50}`, `{-red}`, `{Dandelion}`, `[cmyk]{0,1,1,0}`, `[rgb]{1,0}`, `[rgb]{2,0,0}`, `[RGB]{256,0,0}`, `[HTML]{FF00}`, `[gray]{x}` | R3 | Automated |
| A10 | `\color`, `\textcolor{red}`, `\color[rgb]`, `x^\color{red}2` | `MissingArgument` (Detail the command) ×3; `MisplacedToken` (Detail `\color`) | 3.2, 3.3 | Automated |
| A11 | `\color{red}\begin{align}a\tag{1}\\b\end{align}` (display) | a and b red; the equation-number output (tag and automatic number) has no `w:color` | 3.3 | Automated |
| A12 | `ConvertApproximately`: `\color{red!50}x+\textcolor{Dandelion}{y}` | XML equal to `Convert` of `x+{y}`; approximations `\color`, `\textcolor` with the display strings of 3.4 | R3 | Automated |
| A13 | `ConvertApproximately`: `\color{red}x`, `\shortmid\color{red!50}x` | no approximations, x red / approximations [`\shortmid`, `\color`] | R3 | Automated |
| A14 | `LatexMacros.Parse(@"\newcommand{\color}{x}")`, same for `\textcolor` | `InvalidMacroDefinition` | 3.4 | Automated |
| A15 | Both `Convert` and `ConvertApproximately`: `\color`, `\textcolor{red}`, `\textcolor{red!50}`, `\color[rgb]`, `\color[rgb]{1,0,0`, `\color[rgb{1,0,0}x`, `x^\color{red!50}2` | same exception from both: `MissingArgument` (Detail `\color`, `\textcolor`, `\textcolor`, `\color`), `UnbalancedGroup` ×2, `MisplacedToken`; never `UnsupportedColor`, never a result | R3 | Automated |
| A16 | `ConvertApproximately`: `\textcolor{red!50}{\frac{a}}`, `\color{red!50}\left(x` | `MissingArgument` (Detail `\frac`) / the error `Convert` gives for `\left(x`; no result | R3 | Automated |
| A17 | Fonts × colour: `\mathbf{\color{red}x}`, `{\color{red}\mathbf{x}}y`, `\mathbf{a\color{red}b}c`, `\textcolor{red}{\mathbb{R}}`, `\mathbb{\textcolor{red}{R}}`, `\mathbf{\textcolor{red}{\mathrm{x}}}`, `\boldsymbol{\textcolor{red}{\alpha}}`, `\textcolor{red}{\boldsymbol{\alpha}}`, `\mathcal{\color{red}A}`, `\textcolor{red}{\mathsf{x}}`, `\textcolor{red}{\textbf{T}\textit{i}}`, `\textcolor{red}{\operatorname{sin}x}` | each: (1) with colour removed and runs joined (3.3), equal to `Convert` of the input without colour commands, joined the same way; (2) exactly the runs named red: x / x only (not y) / b only / R / R / x / α / α / A / x / T and i / sin and x — `m:rPr` (`m:scr`, `m:sty`) unchanged by colour | 3.3 | Automated |
| A17b | `1\color{red}2`, `\color{red}12`, `1{\color{red}2}3` | runs `1` (uncoloured), `2` (red) / one red run `12` / `1`, `2` red, `3`; for each, check (1) of A17 holds | 3.3 | Automated |
| A18 | All other existing tests | pass unchanged | R4 | Automated |
| A19 | The insertion path (Claude): the converted package of `before $\textcolor{red}{\frac{a}{b}}\ \color{blue}\sqrt{x}$ after` inserted with `FlatOpcPackage.Create(paragraph, paragraphPackage)` into a document by the add-in's steps, then exported to PDF | the stored XML keeps every `w:color` and coloured `m:ctrlPr`; fraction (bar included) red, radical (sign included) blue | R2 | Claude |
| A20 | In Word: `$\textcolor{red}{\frac{a}{b}}+\color{blue}\sqrt{x}+\left(y\right)$` and `$\color[HTML]{00B050}x\ \color[rgb]{1,0.5,0}y\ \color[RGB]{128,0,128}z\ \color[gray]{0.5}w$` | red fraction incl. bar; everything from √ on blue incl. radical sign and parentheses; green, orange, purple, gray letters | R1, R2 | Manual |
| A21 | In Word: `$\color{red!50}x$`, then `$\textcolor{red!50}$` | approximation dialog listing `\color{…} → （削除）` and 「色の指定は失われます。」; はい inserts x in the text colour / the usual error dialog for the missing argument, no approximation offered | R3 | Manual |
| A22 | In Word: `$\mathbf{a\color{red}b}\ \textcolor{blue}{\mathbb{R}}$` | a bold black, b bold red, ℝ blue double-struck | 3.3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A19 by Claude and A20–A22 by hand.

## 9. Open questions

- (none)
