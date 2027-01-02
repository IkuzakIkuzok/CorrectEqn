# Commands that Word can show exactly

- Status: Approved
- Task ID: 20261210-exact-commands
- Branch: agents/exact-commands

---

## 1. Objective

Several common commands are unsupported although Word can show them exactly. Add them to strict conversion. The
OMML for the new structures was checked in Claude's own Word instance (2026-12-10):

- `m:phant` with `show` = 0 leaves a blank of the content's size; with `zeroAsc` = `zeroDesc` = 1 it takes width only
  (a surrounding `m:d` does not grow); with `zeroWid` = 1 it takes height only (the `m:d` grows to a fraction's height,
  no blank).
- `m:groupChr` with → / ← / ↔ and `pos` = `top`, `vertJc` = `bot` draws the arrow over the content, stretched to it,
  with the content at normal size on the baseline; `pos` = `bot`, `vertJc` = `top` draws it under the content.
- A text run (`m:nor`) is shown bold with `w:b` and italic with `w:i` in its `w:rPr`. `m:sty` and `m:scr` have no
  effect on a text run. (A text font can be set with `w:rFonts`, but which font stands for LaTeX's sans-serif or
  typewriter text is a document choice, so `\textsf` and `\texttt` stay out.)

The human also asked whether `\mathnormal` inside `\mathbb` etc. behaves as in LaTeX. It does not, and neither do the
existing font commands (checked with the current build):

- `\mathbb{\mathit{x}}` and `\mathbb{\mathrm{x}}` give a double-struck x (LaTeX: the inner command wins), because an
  outer command adds whichever of `m:scr` / `m:sty` the inner one left out.
- `\mathit{\Gamma}`, `\mathbf{\Gamma}`, `\boldsymbol{\Gamma}` give a plain upright Γ, because the `m:sty` = `p` of
  `\Gamma` is never replaced.
- `\mathsf{x}` gives a sans-serif *italic* x (LaTeX: upright), because it sets no `m:sty`.

How Word shows `m:scr` × `m:sty` (letters x, Γ and digit 1; checked the same day):

- No `m:scr`: none / `i` → italic (digits upright), `p` → upright, `b` → bold upright, `bi` → bold italic (digits
  bold upright). Word drops `m:sty` = `i` from digits; there are no italic digits.
- `sans-serif`: none / `i` → sans italic, `p` → sans upright, `b` → sans bold, `bi` → sans bold italic.
- `script`, `fraktur`: none / `p` / `i` → the plain alphabet, `b` / `bi` → its bold alphabet.
- `monospace`, `double-struck`: `m:sty` has no effect.

The human approved fixing the font commands in this task (3.2, "Font commands").

## 2. Requirements

- R1: The commands of 3.2 convert as specified.
- R2: Optional arguments that Word cannot represent are errors, not ignored.
- R3: Existing conversions are unchanged, except the font-command fixes of 3.2.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

"Same as X" means the output XML is identical to converting X. Arguments are read like the argument of other
one-argument commands (a braced group or a single token; missing → `MissingArgument`, Detail = the command).

**Aliases** (no size distinction, as for `\dfrac`):

| Command | Same as |
|---|---|
| `\dbinom{a}{b}`, `\tbinom{a}{b}` | `\binom{a}{b}` |
| `\cfrac{a}{b}` | `\frac{a}{b}`; `\cfrac[` (the alignment option) → `UnsupportedCommand`, Detail `\cfrac` |
| `\bm{x}` | `\boldsymbol{x}` |
| `\mathnormal{x}` | `\mathit{x}` (see "Font commands"; Word cannot show the old-style digits of `\mathnormal`) |
| `\ensuremath{x}` | `{x}` |
| `\thinspace`, `\medspace`, `\thickspace` | `\,`, `\:`, `\;` |
| `\negthinspace`, `\negmedspace`, `\negthickspace` | `\!` (nothing, as now for `\!`) |
| `\nobreakspace` | `~` |
| `\enspace` | one run with U+2002 EN SPACE (0.5 em, as LaTeX's `\enspace`) |

**Modulo** (amsmath; 18 mu = `\quad`, 6 mu ≈ `\,\,`; sizes are not distinguished):

| Command | Same as |
|---|---|
| `a \bmod b` | `a \:\mathrm{mod}\: b` |
| `\pmod{n}` | `\quad(\mathrm{mod}\,\,n)` |
| `\mod{n}` | `\quad\mathrm{mod}\,\,n` |
| `\pod{n}` | `\quad(n)` |

**Phantoms**: one `m:phant` whose `m:e` is the converted argument, with `m:phantPr`:

| Command | `m:phantPr` children |
|---|---|
| `\phantom{x}` | `show` = 0 |
| `\hphantom{x}` | `show` = 0, `zeroAsc` = 1, `zeroDesc` = 1 |
| `\vphantom{x}` | `show` = 0, `zeroWid` = 1 |

**Arrows over and under** (amsmath): one `m:groupChr` with `m:groupChrPr` children `chr`, `pos`, `vertJc` (in that
order) and `m:e` = the converted argument:

| Command | `chr` | `pos` | `vertJc` |
|---|---|---|---|
| `\overrightarrow` | U+2192 → | `top` | `bot` |
| `\overleftarrow` | U+2190 ← | `top` | `bot` |
| `\overleftrightarrow` | U+2194 ↔ | `top` | `bot` |
| `\underrightarrow` | U+2192 → | `bot` | `top` |
| `\underleftarrow` | U+2190 ← | `bot` | `top` |
| `\underleftrightarrow` | U+2194 ↔ | `bot` | `top` |

**Bold and italic text**: `\textbf{…}` / `\textit{…}` read their argument like `\text` and give the same run as
`\text{…}` (with `m:nor`) plus a `w:rPr` containing `w:b` / `w:i`. In the run the order is `m:rPr`, `w:rPr`, `m:t`.

**Font commands** (changes the existing `\mathrm \mathit \mathbf \mathsf \mathtt \mathbb \mathcal \mathfrak
\boldsymbol` and covers the new `\mathnormal` and `\bm`). The commands apply to every `m:r` in the converted argument
except runs with `m:nor` (text runs, left unchanged) and runs already decided by an inner font command:

- Family commands set **both** properties of each such run, replacing what is there ("—" = the element is absent):

  | Command | `m:scr` | `m:sty` |
  |---|---|---|
  | `\mathrm` | — | `p` |
  | `\mathit`, `\mathnormal` | — | `i` |
  | `\mathbf` | — | `b` |
  | `\mathsf` | `sans-serif` | `p` |
  | `\mathtt` | `monospace` | — |
  | `\mathbb` | `double-struck` | — |
  | `\mathcal` | `script` | — |
  | `\mathfrak` | `fraktur` | — |

- `\boldsymbol` / `\bm` keep `m:scr` and make `m:sty` bold: absent or `i` → `bi`, `p` → `b`, `b` / `bi` unchanged.
  They apply also to runs decided by an inner family command (`\boldsymbol{\mathcal{A}}` → bold script,
  `\boldsymbol{\mathrm{x}}` → `b`).
- Every run a font command changed counts as decided for all outer font commands: `\mathbb{\mathit{x}}` → `m:sty`
  `i` and no `m:scr`; `\mathrm{\boldsymbol{x}}` → `bi`.
- Results this fixes: `\mathit{\Gamma}` → `i` (italic Γ), `\mathbf{\Gamma}` → `b`, `\boldsymbol{\Gamma}` → `b`,
  `\mathsf{x}` → upright sans-serif, `\mathbb{\mathrm{x}}` → upright roman x.
- Limitation (README): `\mathit` digits stay upright (Word has no italic digits).

**Macros**: all new names become known (`\newcommand` of them is rejected).

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: cases in the command switch of `Primary` and small helpers. Aliases may be
  implemented by delegating to the existing helpers.
- `CorrectEqn.Core/LatexSymbols.cs` only if a table is the natural place (e.g. the spaces).
- `CorrectEqn.Core/LatexApproximations.cs` is not affected (none of these commands is in the approximation table).

## 4. Constraints

- Compatibility: net472, LangVersion 14. No public API change.
- Dependencies: none added.
- Do not modify: `LatexMacros.cs`, `LatexApproximations.cs`, the add-in project. Existing tests stay unchanged,
  except assertions that encode the font-command behaviour fixed in 3.2; change only those, and list each changed
  test in the final report with the reason. New tests may be added.
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes;
  methods short and at one level of abstraction (follow `Brace`, `Fraction`, `Text`).
- Design rules (docs/DEVELOPMENT.md): write U+2002 as an escape with its Unicode name in a comment. Core references
  no Office assemblies (the `w:` namespace is already available as `Omml.W`).
- Docs: `README.md` / `README.ja.md`: add the commands to the matching rows of the Supported table (fractions,
  spacing, fonts/text, over/under, and a new row for modulo and phantoms if no row fits); state that `\cfrac`'s
  alignment option and `\textsf` / `\texttt` are not supported (the latter: the font is a document choice).
  State these limitations: `\!`, `\negthinspace`, `\negmedspace`, `\negthickspace` are ignored (Word equations have
  no negative space); digits in `\mathit` stay upright, and `\mathnormal` digits are not old-style (Word has no such
  digits); nested font commands follow LaTeX (the inner one wins, `\boldsymbol` / `\bm` add bold).

## 5. Non-goals

- `\color` / `\textcolor` (a separate task), `\textsf`, `\texttt`, `\mathscr`.
- `\genfrac`, `\substack`, `\sideset`, `\hspace`, `\kern`, `\mkern`.
- Changing `\vec`, `\!` or any existing mapping other than the font commands.

**Later note (2027-01-02)**: In the item "`\genfrac`, `\substack`, `\sideset`, `\hspace`, `\kern`, `\mkern`.", `\genfrac` was resolved in task 20270102-amsmath-fractions.

**Later note (2027-01-02)**: In the item "`\genfrac`, `\substack`, `\sideset`, `\hspace`, `\kern`, `\mkern`.", `\substack` was resolved in task 20270102-amsmath-stacks.

## 6. Implementation freedom

- Helper names and split; whether aliases are implemented by rewriting or by calling helpers; test structure.
- How runs are marked as decided (e.g. an `XObject` annotation removed before output); the marking must not appear
  in the output XML.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Each alias row: `\dbinom{a}{b}`, `\tbinom{a}{b}`, `\cfrac{1}{x}`, `\bm{x}`, `\mathnormal{x}`, `\ensuremath{x}`, `a\thinspace b`, `a\medspace b`, `a\thickspace b`, `a\negthinspace b`, `a\negmedspace b`, `a\negthickspace b`, `a\nobreakspace b` | XML equal to converting the "same as" input | R1 | Automated |
| A2 | `a\enspace b` | runs `a`, U+2002, `b` | R1 | Automated |
| A3 | `\cfrac[l]{1}{x}` | `UnsupportedCommand`, Detail `\cfrac` | R2 | Automated |
| A4 | `a \bmod b`, `x\equiv y \pmod{n}`, `x\equiv y \mod{n}`, `x = y \pod{n}`, `\pmod{n+1}` | XML equal to the "same as" input | R1 | Automated |
| A5 | `a\phantom{xyz}b`, `\hphantom{\frac{a}{b}}`, `\vphantom{\frac{a}{b}}` | `m:phant` with exactly the `m:phantPr` children of 3.2; `m:e` equals converting the argument | R1 | Automated |
| A6 | Each of the six arrows with `{AB}` and with `{\frac{a}{b}}` | `m:groupChr` with exactly the children of 3.2; `m:e` equals converting the argument | R1 | Automated |
| A7 | `\textbf{bold text}`, `\textit{x y}` | one `m:r`: `m:rPr` with `m:nor`, `w:rPr` with only `w:b` / `w:i`, `m:t` with the text; element order as in 3.2 | R1 | Automated |
| A8 | Each one-argument command alone (e.g. `\bm`, `\phantom`, `\overrightarrow`, `\pmod`, `\textbf`) | `MissingArgument`, Detail the command | R1 | Automated |
| A9 | `LatexMacros.Parse` of `\newcommand{\phantom}{x}`, `\newcommand{\pmod}{x}`, `\newcommand{\textbf}{x}` | `InvalidMacroDefinition` | 3.2 | Automated |
| A10 | `\textsf{x}`, `\texttt{x}` | `UnsupportedCommand` | 5 | Automated |
| A11 | All existing tests | pass unchanged, except font-command assertions changed per 4 | R3 | Automated |
| A13 | Each family command alone on `x` and on `\Gamma` (`\mathrm{x}` … `\mathfrak{\Gamma}`), plus `\mathnormal` | `m:scr` / `m:sty` exactly as in the table (absent where "—") | R1 | Automated |
| A14 | `\mathbb{\mathit{x}}`, `\mathbb{\mathrm{x}}`, `\mathrm{\mathbb{R}}`, `\mathcal{\mathbf{A}}`, `\mathit{\mathsf{x}}` | the inner command's properties only: (—, `i`), (—, `p`), (`double-struck`, —), (—, `b`), (`sans-serif`, `p`) | R1 | Automated |
| A15 | `\boldsymbol{x}`, `\boldsymbol{\Gamma}`, `\boldsymbol{\mathcal{A}}`, `\boldsymbol{\mathrm{x}}`, `\mathrm{\boldsymbol{x}}`, `\bm{1}`, `\boldsymbol{\mathbf{x}}` | (—, `bi`), (—, `b`), (`script`, `bi`), (—, `b`), (—, `bi`), (—, `bi`), (—, `b`) | R1 | Automated |
| A16 | `\mathbf{\text{a}}`, `\mathrm{x\text{ if }y}` | the text runs have no `m:scr` / `m:sty`; x, y get the command's properties | R1 | Automated |
| A17 | In Word: `$\mathsf{x}\ \mathit{\Gamma}\ \mathbf{\Gamma}\ \boldsymbol{\Gamma}\ \mathbb{\mathit{x}}\ \boldsymbol{\mathcal{A}}$` | upright sans x; italic Γ; bold upright Γ (twice); italic x; bold script A | R1 | Manual |
| A12 | In Word: `$\overrightarrow{AB}+\underleftarrow{CD},\ \left(\vphantom{\frac{a}{b}}x\right)\phantom{yy}z,\ \textbf{bold}\ \textit{it},\ a\equiv b\pmod{n},\ \dbinom{n}{k}$` | arrows stretched over / under; parenthesis as tall as a fraction; a blank before z; bold and italic text; "(mod n)" upright after a space; binomial | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A12 and A17 by hand.

## Amendment (2026-12-10, approved by the human, category 4)

- `\textit` is removed from this task and stays `UnsupportedCommand`; A7 keeps only `\textbf`, and A12 is checked
  without `\textit{it}`. Reason: in the manual check the italic text was shown upright. The converted XML is
  correct, but the add-in re-applies the paragraph style after `InsertXML` (`RestoreParagraph`), and Word then drops
  `w:i` from text runs in equations (`w:b` survives). Fixing the paragraph restore is a separate add-in task.

## 9. Open questions

- (none)
