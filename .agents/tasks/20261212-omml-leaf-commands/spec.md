# OMML leaf commands and pre-scripts

- Status: Approved
- Task ID: 20261212-omml-leaf-commands
- Branch: agents/omml-leaf-commands (from `agents/omml-coverage`, or from `main` once that branch is merged)

---

## 1. Objective

Task 1 of the plan in docs/OMML-COVERAGE.md. Word supports several OMML shapes that have common LaTeX counterparts
but that CorrectEqn does not generate yet: skewed fractions, shown phantoms (smash, right overlap), square-bracket and
parenthesis group characters, and pre-scripts. Converting the LaTeX commands below into those shapes is the goal.
Options that Word cannot reproduce follow the approximate conversion policy: they are never silently ignored.

## 2. Requirements

- R1: `\sfrac{a}{b}` and `\nicefrac{a}{b}` convert to a skewed fraction.
- R2: `\smash{x}`, `\smash[t]{x}`, `\smash[b]{x}` and `\smash[tb]{x}` convert to a shown phantom with zero ascent
  and/or descent.
- R3: `\mathrlap{x}` converts to a shown phantom with zero width. It is no longer an approximate conversion entry.
  `\mathllap` and `\mathclap` stay approximate conversion entries, unchanged.
- R4: `\overbracket`, `\underbracket`, `\overparen` and `\underparen` convert to group characters and take a label
  like `\overbrace` / `\underbrace`.
- R5: `\prescript{sup}{sub}{base}` converts to a pre-script structure.
- R6: Options of `\sfrac`, `\nicefrac`, `\overbracket` and `\underbracket` are rejected by strict conversion and
  dropped by approximate conversion, which lists the substitution.
- R7: README.md and README.ja.md describe the new commands and the changed approximation list.
- R8: The math-style option of mathtools' `\mathrlap`, `\mathllap` and `\mathclap` (`\mathrlap[\scriptstyle]{x}`)
  follows the approximate conversion policy. Real support for math styles is task 3 of the plan.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public API change. All work is in `CorrectEqn.Core`'s internal parser (`LatexParser`) and approximation table
(`LatexApproximations`).

### 3.2 Behavioral contract

The OMML below lists elements in schema order. `m:` is the math namespace. "Argument" means a mandatory argument read
as the existing commands read theirs (a braced group or a single token; a missing one raises `MissingArgument` as
today).

**Skewed fractions (R1).** `\sfrac{N}{D}` and `\nicefrac{N}{D}` produce:

```xml
<m:f><m:fPr><m:type m:val="skw"/></m:fPr><m:num>N</m:num><m:den>D</m:den></m:f>
```

Inline and display conversion produce the same structure.

**Smash (R2).** `\smash` takes an optional `[…]` and then an argument. It produces a `m:phant` whose `m:phantPr` has
no `m:show` element (shown is the default) and:

| Option | `m:phantPr` children |
|---|---|
| none, `[tb]` | `m:zeroAsc m:val="1"`, `m:zeroDesc m:val="1"` |
| `[t]` | `m:zeroAsc m:val="1"` |
| `[b]` | `m:zeroDesc m:val="1"` |

- Whitespace around the option value is ignored (`[ t ]` is `[t]`).
- Any other value (including `[]`) raises `LatexConversionException` with `UnsupportedCommand` and detail
  `\smash[<value as written, trimmed>]`, in strict and approximate conversion alike. An invalid option is an input
  error, not an approximation.
- An option without its closing `]` raises `UnclosedOptionalArgument`, as the existing optional arguments do.

**Right overlap (R3).** `\mathrlap{x}` produces `m:phant` with `m:phantPr` containing only
`m:zeroWid m:val="1"` (shown, zero width; the content starts at its position and overlaps what follows, as in
LaTeX). The `\mathrlap` row is removed from `LatexApproximations.Entries`. `\mathllap` and `\mathclap` keep their
rows: Word cannot anchor a zero-width phantom at the right or the center.

**Group characters (R4).**

| Command | `m:chr` | `m:pos` | `m:vertJc` | Label |
|---|---|---|---|---|
| `\overbracket` | U+23B4 TOP SQUARE BRACKET | `top` | `bot` | `^{…}` → `m:limUpp` |
| `\underbracket` | U+23B5 BOTTOM SQUARE BRACKET | `bot` | `top` | `_{…}` → `m:limLow` |
| `\overparen` | U+23DC TOP PARENTHESIS | `top` | `bot` | `^{…}` → `m:limUpp` |
| `\underparen` | U+23DD BOTTOM PARENTHESIS | `bot` | `top` | `_{…}` → `m:limLow` |

- The output has the same structure as today's `\overbrace` / `\underbrace`: `m:groupChr` with
  `m:groupChrPr(chr, pos, vertJc)`. A `^` directly after an over form, or a `_` directly after an under form, wraps it
  as `m:limUpp` / `m:limLow` with the script in `m:lim`.
- The other script (e.g. `_` after `\overbracket{x}`) is an ordinary script on the group character, as for
  `\overbrace` today.
- The parenthesis forms follow the bracket forms for labels. The names follow `unicode-math`, which the README already
  uses for character mapping.

**Pre-scripts (R5).** `\prescript{P}{B}{X}` (mathtools argument order: superscript, subscript, base) produces:

```xml
<m:sPre><m:sub>B</m:sub><m:sup>P</m:sup><m:e>X</m:e></m:sPre>
```

- `m:sub` and `m:sup` are always present. An empty argument gives an empty element: Word prints nothing for it,
  checked in Word.
- Scripts written after the command apply to the whole structure through the existing script handling.
  `\prescript{14}{6}{C}^{2+}` is a `m:sSup` whose `m:e` contains the `m:sPre`; Word renders it as expected.
- `{}^{14}_{6}C` is unchanged: it is still a script structure with an empty base.

**Options Word cannot reproduce (R6).**

| Command | Options in LaTeX | Display in the approximation dialog |
|---|---|---|
| `\sfrac` | `\sfrac[instance]{N}[separator]{D}` (xfrac) | Original `\sfrac[…]{a}[…]{b}`, Replacement `\sfrac{a}{b}` |
| `\nicefrac` | `\nicefrac[font]{N}{D}` | Original `\nicefrac[…]{a}{b}`, Replacement `\nicefrac{a}{b}` |
| `\overbracket` | `\overbracket[thickness][height]{X}` (mathtools) | Original `\overbracket[…][…]{x}`, Replacement `\overbracket{x}` |
| `\underbracket` | `\underbracket[thickness][height]{X}` (mathtools) | Original `\underbracket[…][…]{x}`, Replacement `\underbracket{x}` |
| `\mathrlap` | `\mathrlap[math style]{X}` (mathtools; R8) | Original `\mathrlap[…]{x}`, Replacement `\mathrlap{x}` |

`…` is U+2026 HORIZONTAL ELLIPSIS, as in the existing entries.

Where options are recognized:
- `\sfrac`: a `[` directly after the command, and a `[` directly after the numerator argument.
- `\nicefrac`: a `[` directly after the command.
- `\overbracket`, `\underbracket`: up to two consecutive `[…]` groups directly after the command.
- `\mathrlap`: a `[` directly after the command. Every value is treated alike, including `\textstyle` and
  `\displaystyle`. Those two are ignored today when written as commands, but here they are dropped with a listed
  substitution until task 3 defines math styles.
- "Directly" allows whitespace and comments, as for other tokens.

How an option is read:
- It runs from `[` to the first `]` outside braces. Its content is not parsed.
- An option without its closing `]` raises `UnclosedOptionalArgument` in both modes.

Strict conversion with any such option:
- raises `UnsupportedCommand` with detail the command name (e.g. `\overbracket`), as `\cfrac[` does today;
- the position is that of the command.

Approximate conversion with such an option:
- The options are dropped and the result is identical to the same input without them.
- One `Approximation` is recorded per command name (Command = the command, Original and Replacement as in the
  table), however many times it occurs.
- These entries are ordered by the position of their first occurrence, together with the existing color entries,
  which the parser already records the same way.

**`\mathllap` and `\mathclap` with a math-style option (R8).** These two remain approximation-table entries, because
Word cannot reproduce them even without an option.

Today:
- An approximation entry with a following `[` counts as an unsupported form (`LatexMacros.HasUnsupportedForm`), so
  `\mathllap[\scriptstyle]{x}` fails in approximate conversion too (`UnsupportedCommand`, detail `\mathllap`).

After this change:
- Their table definitions become one optional argument plus one mandatory argument, with only the mandatory one kept:
  `[2][]{{#2}}`.
- An approximation entry that has an optional argument accepts a `[` after the command. Entries without one still
  reject `[`, and a star form is rejected for all entries, as today.
- `LatexMacros.WithApproximations` keeps the table definition's default argument (it drops it today).
- Approximate conversion of `\mathllap[\scriptstyle]{x}` gives the same paragraph as `\mathllap{x}`, that is `{x}`.
  It records the existing entry unchanged: Command `\mathllap`, Original `\mathllap{x}`, Replacement `x`.
- The dialog therefore shows the same line with or without the option. The replacement keeps only the content, so the
  option is visibly part of what is dropped.
- An unclosed option (`\mathllap[\scriptstyle{x}`) raises `UnclosedOptionalArgument`, as for user macros with
  optional arguments.
- Strict conversion is unchanged: `UnsupportedCommand`, detail `\mathllap` / `\mathclap`.

**Other contracts.**
- Colors (`\color`, `\textcolor`) apply to the new structures through the existing color handling. `m:sPre`,
  `m:f`, `m:phant`, `m:groupChr`, `m:limUpp` and `m:limLow` are already in its list.
- Null / empty: unchanged. Empty arguments (`\sfrac{}{}`) give empty elements, as for `\frac{}{}`.
- Thread safety, ownership, async: not affected.
- User macros: the new names become built-in names automatically (`LatexMacros.IsBuiltIn` asks the parser). After
  this change, `\newcommand` of `\sfrac`, `\nicefrac`, `\smash`, `\mathrlap`, `\overbracket`, `\underbracket`,
  `\overparen`, `\underparen` or `\prescript` in macros.tex is rejected; `\renewcommand` still overrides them. This
  is the existing rule for every supported command.

### 3.3 Structure

- Project: `CorrectEqn.Core` (`LatexParser.cs`, `LatexApproximations.cs`, `LatexMacros.cs` for R8); tests in
  `CorrectEqn.Core.Tests`.
- New command names are dispatched from `LatexParser.PrimaryContent`.
- The four group characters extend the existing `Brace` handling, so that labels work the same way for all six.
- Option approximations are recorded through the parser's existing approximation list (the one colors use).

## 4. Constraints

- Compatibility: conversion of every currently accepted input is unchanged, with two exceptions:
  - `\mathrlap` now converts strictly (3.2 R3);
  - the user-macro consequence in 3.2;
  - approximate conversion of `\mathllap[…]{x}` / `\mathclap[…]{x}` now succeeds (R8).
  README's sentence "Optional arguments and star forms of argument-taking substitutions are not supported" (and
  its Japanese counterpart) is updated to name this exception (R7).
  Existing tests change only where they assert `\mathrlap` as an approximation
  (`ApproximateConversionTests.cs:67`, the `\mathrlap{x}` row of `FormattingRowsMatchStrictReplacement`), which
  moves to a strict test.
- Dependencies: none new. Core depends only on the BCL; tests use xUnit only.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no change to the add-in project.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's built-in LaTeX build-up.
  - Code and comments in English. No user-facing strings in Core: approximation display strings are LaTeX, as
    in the existing entries.
  - In lookup tables, write characters that cannot be told apart by eye as `\uXXXX` escapes with the Unicode name
    in a trailing comment. This applies to the four group characters (U+23B4, U+23B5, U+23DC, U+23DD) wherever they
    are written.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Do not edit `tools/`, `docs/` or `.agents/` (Claude maintains them). README.md and README.ja.md are edited by
  Codex (R7).

## 5. Non-goals

- `\rlap`, `\llap`, `\clap` (text-mode arguments in LaTeX); an exact `\mathllap` / `\mathclap`.
- `\cfrac[…]`, `\sideset`, `\wideparen`, `\utilde`, units' `\unitfrac`, other xfrac instances.
- Changing `{}^{14}_{6}C`, `\overbrace` / `\underbrace`, or how other optional arguments are read.
- Refactoring the parser beyond what the new commands need.

**Later note (2027-01-02)**: In the item "`\cfrac[…]`, `\sideset`, `\wideparen`, …", the part `\cfrac[…]` was resolved in task 20270102-amsmath-alignments: `[c]` converts exactly, `[l]` and `[r]` through approximate conversion.

## 6. Implementation freedom

- Names and splitting of private methods; whether options are skipped by a shared helper.
- Test class placement and naming (a new test class is fine).
- Record each decision as one line in the final report under "Decisions".

## 7. Acceptance criteria

Automated cases are xUnit tests in `CorrectEqn.Core.Tests`. "Strict" is `OmmlConverter.Convert`; "approximate" is
`OmmlConverter.ConvertApproximately`. Structural assertions check element names, `m:val` values and run texts, not
whole-string XML.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\sfrac{1}{2}`, inline and display | `m:f` with `m:fPr/m:type` = `skw`, `m:num` run `1`, `m:den` run `2` | R1 | Automated |
| A2 | `\nicefrac{a+b}{c}` | `m:f` type `skw`; `m:num` holds the runs of `a+b`, `m:den` the run of `c` | R1 | Automated |
| A3 | `\smash{x}` | `m:phant`; `m:phantPr` has `zeroAsc`=1 and `zeroDesc`=1, no `show`, no `zeroWid`; `m:e` run `x` | R2 | Automated |
| A4 | `\smash[t]{x}`, `\smash[ t ]{x}` | `m:phantPr` has only `zeroAsc`=1 | R2 | Automated |
| A5 | `\smash[b]{x}` | `m:phantPr` has only `zeroDesc`=1 | R2 | Automated |
| A6 | `\smash[tb]{x}` | Same structure as `\smash{x}` (`XNode.DeepEquals`) | R2 | Automated |
| A7 | `\smash[x]{y}`, `\smash[]{y}`, strict and approximate | `UnsupportedCommand`, detail `\smash[x]` / `\smash[]` | R2 | Automated |
| A8 | `\smash[t` | `UnclosedOptionalArgument` | R2 | Automated |
| A9 | `\mathrlap{abc}d` strict | `m:phant` whose `m:phantPr` has only `zeroWid`=1, `m:e` run `abc`, followed by run `d` | R3 | Automated |
| A10 | `\mathrlap{x}` approximate | Same paragraph as strict; `Approximations` is empty | R3 | Automated |
| A11 | `\mathllap{x}`, `\mathclap{x}` approximate | Unchanged: existing rows of `FormattingRowsMatchStrictReplacement` still pass | R3 | Automated (existing) |
| A12 | `\overbracket{a}`, `\underbracket{a}`, `\overparen{a}`, `\underparen{a}` | `m:groupChr` with `chr`, `pos`, `vertJc` as in 3.2 | R4 | Automated |
| A13 | `\overbracket{a}^{n}`, `\overparen{a}^{n}` | `m:limUpp`: `m:e` holds the `m:groupChr`, `m:lim` run `n` | R4 | Automated |
| A14 | `\underbracket{a}_{n}`, `\underparen{a}_{n}` | `m:limLow`: `m:e` holds the `m:groupChr`, `m:lim` run `n` | R4 | Automated |
| A15 | `\overbracket{a}_{n}` | `m:sSub` whose `m:e` holds the `m:groupChr` (no `m:limLow`) | R4 | Automated |
| A16 | `\prescript{14}{6}{C}` | `m:sPre` with children in order `sub` (run `6`), `sup` (run `14`), `e` (run `C`) | R5 | Automated |
| A17 | `\prescript{}{6}{C}`, `\prescript{14}{}{C}` | `m:sPre` with an empty `m:sup` / empty `m:sub` respectively (element present, no children) | R5 | Automated |
| A18 | `\prescript{14}{6}{C}^{2+}` | `m:sSup` whose `m:e` contains the `m:sPre`; `m:sup` holds `2+` | R5 | Automated |
| A19 | `{}^{14}C` | Unchanged (existing `ConversionTests.cs:97` passes) | R5 | Automated (existing) |
| A20 | `\prescript{14}{6}{C}`, `\overbracket{a}^{n}`, `\sfrac{1}{2}`, `\smash{x}`, `\mathrlap{x}` added to the structure-color theory in `ColorConversionTests.cs` (the one with `\overbrace{x}^{y}`, around line 91) | Every run and every structure's properties carry the color, as that theory asserts for the existing structures | 3.2 | Automated |
| A21 | `\sfrac{1}`, `\prescript{14}{6}`, `\overparen` | `MissingArgument` | 3.2 | Automated |
| A22 | Strict: `\sfrac[x]{1}{2}`, `\sfrac{1}[/]{2}`, `\nicefrac[\mathrm]{1}{2}`, `\overbracket[1pt]{a}`, `\underbracket[1pt][2pt]{a}` | `UnsupportedCommand` with detail `\sfrac` / `\sfrac` / `\nicefrac` / `\overbracket` / `\underbracket` | R6 | Automated |
| A23 | Approximate: each input of A22 | Paragraph `XNode.DeepEquals` the strict conversion without the options (e.g. `\overbracket{a}`); one `Approximation` with Command, Original, Replacement as in 3.2 | R6 | Automated |
| A24 | Approximate: `\overbracket[1pt]{a}\overbracket[2pt]{b}` | One `\overbracket` entry | R6 | Automated |
| A25 | Approximate: `\color{red!50}x\sfrac[x]{1}{2}` and `\sfrac[x]{1}{2}\color{red!50}x` | Two entries, ordered `\color`, `\sfrac` and `\sfrac`, `\color` respectively | R6 | Automated |
| A26 | `\overbracket[{]}]{a}` approximate; `\overbracket[1pt{a}` strict | The option with a braced `]` is skipped whole (result as `\overbracket{a}`); `UnclosedOptionalArgument` | R6 | Automated |
| A27 | Macros: `\newcommand{\sfrac}{x}` and `\newcommand{\mathrlap}{x}` | Rejected as a known name (same error as for `\newcommand{\frac}{x}`); `\renewcommand{\sfrac}{x}` accepted | 3.2 | Automated |
| A28 | `\mathrlap[\scriptstyle]{x}`, `\mathrlap[\textstyle]{x}` | Strict: `UnsupportedCommand`, detail `\mathrlap`. Approximate: paragraph equals strict `\mathrlap{x}`; one entry (`\mathrlap`, `\mathrlap[…]{x}`, `\mathrlap{x}`) | R8 | Automated |
| A29 | `\mathllap[\scriptstyle]{x}`, `\mathclap[\displaystyle]{x}` | Strict: `UnsupportedCommand`, detail `\mathllap` / `\mathclap`. Approximate: paragraph equals strict `{x}`; one entry, identical to the one without the option (`\mathllap`, `\mathllap{x}`, `x`) | R8 | Automated |
| A30 | Approximate: `\mathclap[\scriptstyle{x}` | `UnclosedOptionalArgument` | R8 | Automated |
| A31 | Approximate: `\pmb[x]{y}`, `\vspace*{1em}`, `a\pmb*` | Still `UnsupportedCommand` (existing `UnsupportedFormsKeepOriginalPosition` rows pass; add a `\pmb[x]{y}` row) | R8 | Automated |
| M1 | Render check in Word | `\sfrac{1}{2}`, `\smash[b]{\frac{a}{b}}` under `\sqrt`, `x=\mathrlap{abc}d`, the four group commands with labels, `\prescript{14}{6}{C}^{2+}`: shapes match the probes in docs/OMML-COVERAGE.md | all | Claude (hidden Word) |
| M2 | Approximate dialog in Word | `$\overbracket[1pt]{a}$`: the dialog lists `\overbracket[…][…]{x} → \overbracket{x}`; Yes inserts `\overbracket{a}` | R6 | Manual: convert in Word, answer Yes |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here; Claude runs those and M1. M2 is checked by the human in Word.

## 9. Open questions

-
