# amssymb symbols

- Status: Approved
- Task ID: 20261210-amssymb-symbols
- Branch: agents/amssymb-symbols

---

## 1. Objective

Support the symbols of the `amssymb` package (and the symbols `amsfonts` provides with it), which are common in
papers (`\leqslant`, `\therefore`, `\square`, `\nsubseteq`, ...). Each command maps to one Unicode character,
following `unicode-math` as the existing symbols do. Symbols that have no character of their own are not
approximated by a look-alike; they stay unsupported.

## 2. Requirements

- R1: Every command in `symbols.md` (this folder, 197 commands) converts to its listed character.
- R2: Relations (class `rel`) behave like the existing relations: as a command or typed as the character, they end
  the operand of a large operator.
- R3: The four corner delimiters work wherever delimiters are accepted (`\left`, `\right`, `\middle`, `\big`...).
- R4: The commands listed in 3.2 "Still unsupported" keep failing with `UnsupportedCommand`.
- R5: Existing conversions are unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

- Mapping: `symbols.md` is the source of truth (command, code point, class). It was generated from TeX Live 2024's
  `amssymb.sty` / `amsfonts.sty` and `unicode-math-table.tex`; do not change code points.
- `rel` → added to `Characters` and `Relations`, and its character to `RelationCharacters` (all `rel` characters are
  in the BMP).
- `bin`, `ord` → added to `Characters` only (output like the existing operators and symbols: a plain run).
- `delim` (`\ulcorner \urcorner \llcorner \lrcorner`) → added to `Characters` and `Delimiters`.
- Aliases (`\restriction`, `\Doteq`, `\doublecup`, `\doublecap`, `\llless`, `\gggtr`) map to the same character as
  their target, as listed.
- `\Bbbk` maps to U+1D55C (outside the BMP; a surrogate pair in the string value).
- Still unsupported (`UnsupportedCommand`, as today):
  - Shape variants with no character of their own: `\varpropto \smallsmile \smallfrown \shortmid \shortparallel
    \nshortmid \nshortparallel \thicksim \thickapprox \varsubsetneq \varsupsetneq \varsubsetneqq \varsupsetneqq
    \lvertneqq \gvertneqq \smallsetminus`.
  - Negations that exist in Unicode only as a base character plus U+0338 COMBINING LONG SOLIDUS OVERLAY:
    `\nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq`.
  - `latexsym` names that amsfonts defines only under an option: `\lhd \unlhd \rhd \unrhd`.
- Consequence for macros (spec 20261209-user-macros): the new commands become known names, so
  `\newcommand{\square}...` in the definition file is now rejected (use `\renewcommand`), as in LaTeX with amssymb.
  The still-unsupported names above can be defined with `\newcommand` (e.g. `\newcommand{\shortmid}{\mid}`).

### 3.3 Structure

- `CorrectEqn.Core/LatexSymbols.cs` only (tables). No parser change is expected; if one turns out to be needed,
  stop and report.

## 4. Constraints

- Compatibility: net472, LangVersion 14. No public API change.
- Dependencies: none added.
- Do not modify: `LatexParser.cs`, `LatexMacros.cs`, the add-in project, existing tests (new tests may be added).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
  Follow the table style of 20261209-latex-symbols-tables: explicit initializers, `StringComparer.Ordinal`, section
  comments (add sections such as "AMS relations", "AMS arrows", "AMS binary operators", "AMS miscellaneous symbols",
  "AMS delimiters" next to the existing ones).
- Design rules (docs/DEVELOPMENT.md): in lookup tables, write characters that cannot be told apart by eye as
  `\uXXXX` (or `\UXXXXXXXX`) escapes with the Unicode name in a trailing comment. In this task, escape at least:
  `\centerdot` (U+00B7, looks like `\cdot`), `\diagup` (U+27CB, looks like `/`), `\diagdown` (U+27CD, looks like a
  backslash), `\backprime` (U+2035, looks like a backquote), `\complement` (U+2201, looks like C), `\Finv` (U+2132),
  `\Game` (U+2141), `\Bbbk` (U+1D55C). Other characters are written literally. Claude checks the escapes in the
  bytes of the file, not in a rendered view.
- Docs: in `README.md` and `README.ja.md`, add a row "AMS symbols" to the Supported LaTeX table that says all
  symbols of `amssymb` are supported except the ones listed under "Not supported"; replace "`amssymb` symbols not
  listed above" in "Not supported" with the still-unsupported commands of 3.2 and the hint that they can be defined
  in the macro file. Do not list all 197 commands in the README.

## 5. Non-goals

- `\not` and the U+0338 negations; `\mathbb` / `\mathfrak` changes (already supported); other packages' symbols
  (`stmaryrd`, `mathtools`, `latexsym` as a package).
- Changing the mapping or class of any existing command (e.g. `\hbar`, `\emptyset`, `\setminus`).
- Refactoring the tables or the parser.

## 6. Implementation freedom

- Order of entries within a section; section split; test helper structure.
- How the test data is embedded (e.g. a list of `(command, code point, class)` copied from `symbols.md`).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Each of the 197 commands in `symbols.md`, alone (`\name`) | One `m:r` whose text is exactly the listed character (U+1D55C as a surrogate pair for `\Bbbk`) | R1 | Automated (test data copied from `symbols.md`, one case per command) |
| A2 | Each `rel` command: `\sum_i a_i \name b` | The `m:nary`'s `m:e` contains `a`/`i` only; the relation character and `b` follow the `m:nary` | R2 | Automated |
| A3 | Each `rel` character typed directly: `\sum_i a_i ≦ b` style | Same as A2 | R2 | Automated |
| A4 | `\left\ulcorner x \right\urcorner`, `\left\llcorner x \right\lrcorner`, `\bigl\ulcorner x \bigr\urcorner` | `m:d` with begChr/endChr ⌜⌝ / ⌞⌟; sized form gives the two characters as runs | R3 | Automated |
| A5 | Each still-unsupported command of 3.2 (28 commands) | `UnsupportedCommand`, Detail = the command | R4 | Automated |
| A6 | `\newcommand{\square}{x}` in `LatexMacros.Parse`; `\newcommand{\shortmid}{\mid}` | first: `InvalidMacroDefinition`; second: parses, `\shortmid` converts as `\mid` | 3.2 | Automated |
| A7 | All existing tests | pass unchanged | R5 | Automated |
| A8 | Escapes | `grep` finds `\u00B7`, `\u27CB`, `\u27CD`, `\u2035`, `\u2201`, `\u2132`, `\u2141`, `\U0001D55C` in `LatexSymbols.cs` | 4 | Claude (bytes) |
| A9 | Convert `$a \leqslant b \therefore c \nsubseteq D \square \ulcorner x \urcorner$` in Word | Characters display as in `symbols.md` (font fallback allowed) | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A8 by Claude, A9 by hand.

## 9. Open questions

- (none; the two "still unsupported" groups are the choices to confirm with the human)
