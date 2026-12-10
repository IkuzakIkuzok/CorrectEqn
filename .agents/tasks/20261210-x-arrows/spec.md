# \xrightarrow and \xleftarrow

- Status: Approved
- Task ID: 20261210-x-arrows
- Branch: agents/x-arrows

---

## 1. Objective

Support the amsmath extensible arrows `\xrightarrow[below]{above}` and `\xleftarrow[below]{above}`: an arrow that
stretches to the width of its labels, with the labels in script size above and (optionally) below it.

The OMML was chosen by rendering candidates in Claude's own Word instance (2026-12-10):

- `m:groupChr` with `chr` = the arrow, `pos` = `bot`, `vertJc` = `bot` stretches the arrow under its content, keeps
  the arrow on the baseline and sets the content in script size.
- Without padding the arrow is only as wide as the label (`\xrightarrow{f}` looked like a plain →). One U+2003 EM
  SPACE run on each side of the label (in script size) gives an arrow close to LaTeX's.
- With both labels, `m:limLow` around the `m:groupChr` puts the lower label below, but the arrow follows only the
  upper label. Putting an invisible copy of the lower label in the arrow's content fixes this: the content is an
  `m:eqArr` whose rows are the upper label and an `m:phant` (`show` = 0, `zeroAsc` = 1, `zeroDesc` = 1) of the
  lower label. The arrow then spans the wider label and both stay centered. Word kept `m:phant` and `m:eqArr`
  unchanged.
- With only a lower label, `m:groupChr` with `pos` = `top`, `vertJc` = `top` puts the arrow over the label, on the
  baseline, stretched to the label. No copy is needed.

The invisible copy does not follow later edits in Word: if the user edits the lower label of an arrow that has both
labels, the arrow keeps the width of the original label. The human chose this (option A) over letting the arrow
follow only the upper label; the README states the limitation.

## 2. Requirements

- R1: `\xrightarrow{a}` / `\xleftarrow{a}` convert to an arrow with `a` above it.
- R2: An optional `[b]` puts `b` below the arrow; the arrow is as wide as the wider label.
- R3: The arrows are relations: they end the operand of a large operator.
- R4: Existing conversions are unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

- Syntax: `\xrightarrow[B]{A}` / `\xleftarrow[B]{A}`. `[B]` is optional and is read exactly like the optional degree
  of `\sqrt` (same rules, same errors). `{A}` is the mandatory argument, read like the argument of other one-argument
  commands (a braced group or a single token; missing → `MissingArgument`, Detail = the command). `A` and `B` may be
  empty (`\xrightarrow{}`, `\xrightarrow[]{x}`).
- Arrow character: `\xrightarrow` → U+2192 (→), `\xleftarrow` → U+2190 (←).
- Let EM be a run with the single character U+2003 EM SPACE, and ARROW(pos; content) be
  `<m:groupChr><m:groupChrPr><m:chr m:val="ARROW"/><m:pos m:val="pos"/><m:vertJc m:val="pos"/></m:groupChrPr><m:e>content</m:e></m:groupChr>`
  (`pos` and `vertJc` have the same value). An argument is "empty" when it converts to no elements.
  - Upper label only (no `[B]`, or `B` empty): output ARROW(`bot`; EM, A…, EM). This includes `\xrightarrow{}` and
    `\xrightarrow[]{}`.
  - Lower label only (`B` not empty, `A` empty): output ARROW(`top`; EM, B…, EM).
  - Both labels (`A` and `B` not empty): output
    `<m:limLow><m:e>ARROW(bot; EM, <m:eqArr><m:e>A…</m:e><m:e>PHANTOM(B…)</m:e></m:eqArr>, EM)</m:e><m:lim>B…</m:lim></m:limLow>`,
    where PHANTOM(x) is
    `<m:phant><m:phantPr><m:show m:val="0"/><m:zeroAsc m:val="1"/><m:zeroDesc m:val="1"/></m:phantPr><m:e>x</m:e></m:phant>`.
    B is converted twice (once for the phantom, once for the label); both copies are the same XML.
  - `A…` / `B…` are the converted arguments as they would appear anywhere else (no extra wrapping).
- The arrows end the operand of a large operator like other relations (add `xrightarrow` and `xleftarrow` to
  `LatexSymbols.Relations`): `\sum_i a_i \xrightarrow{f} b` → operand `a_i`.
- Macros: `xrightarrow` and `xleftarrow` become known names (`\newcommand` of them is rejected).

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: a case in the command switch of `Primary` and a small helper method; reuse the
  optional-argument reading of `Radical` (extract it into a helper if that keeps both short).
- `CorrectEqn.Core/LatexSymbols.cs`: the two names in `Relations`.

## 4. Constraints

- Compatibility: net472, LangVersion 14. No public API change.
- Dependencies: none added.
- Do not modify: `LatexMacros.cs`, the add-in project, existing tests (new tests may be added).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes;
  methods stay short and at one level of abstraction (follow the existing helpers such as `Brace`, `Radical`).
- Design rules (docs/DEVELOPMENT.md): write U+2003 as an escape (the existing `"\u2003"` style) and say in a comment
  why the padding is there. Core references no Office assemblies.
- Docs: `README.md` / `README.ja.md`: add `\xrightarrow[…]{…} \xleftarrow[…]{…}` to the Arrows row (or the
  Over/under row, whichever reads better) of the Supported table; remove `\xrightarrow` from "Not supported".
  State the limitation from section 1 in the README (in "Not supported" or a note by the row): when an arrow has
  labels both above and below, editing the lower label in Word afterwards does not change the arrow's width.

## 5. Non-goals

- The mathtools arrows (`\xLeftarrow`, `\xleftrightarrow`, `\xmapsto`, `\xhookrightarrow`, …).
- `\overrightarrow`, `\overleftarrow`, `\underrightarrow`.
- Matching LaTeX's exact minimum width or padding.

## 6. Implementation freedom

- Helper names and split; test structure.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\xrightarrow{f}`, `\xleftarrow{f}`, `\xrightarrow[]{f}` | one `m:groupChr`, `chr` → / ← / →, `pos` `bot`, `vertJc` `bot`; `m:e` = runs U+2003, `f`, U+2003 | R1 | Automated |
| A2 | `\xrightarrow{x+1}`, `\xrightarrow x`, `\xrightarrow{\frac{a}{b}}` | `m:e` text `x+1` / `x` between the two EM runs; the `m:f` between them | R1 | Automated |
| A3 | `\xrightarrow{}`, `\xrightarrow[]{}` | `m:groupChr` (`pos` `bot`) whose `m:e` is exactly the two EM runs | R1 | Automated |
| A4 | `\xrightarrow[n]{f}`, `\xleftarrow[n]{f}` | one `m:limLow`; its `m:e` is the `m:groupChr` of 3.2 whose `m:e` is EM, `m:eqArr`, EM; rows `f` and `m:phant` (show 0, zeroAsc 1, zeroDesc 1) containing `n`; `m:lim` text `n` | R2 | Automated |
| A5 | `\xrightarrow[n\to\infty]{}`, `\xleftarrow[n]{}` | no `m:limLow`, `m:eqArr` or `m:phant`; one `m:groupChr`, `chr` → / ←, `pos` `top`, `vertJc` `top`; `m:e` = EM, the runs of `n\to\infty` / `n`, EM | R2 | Automated |
| A6 | `A\xrightarrow{f}B` | run `A`, the `m:groupChr`, run `B` in that order at the top level | R1 | Automated |
| A7 | `\sum_i a_i \xrightarrow{f} b`, `\sum_i a_i \xleftarrow[n]{f} b` | operand of `m:nary` is `a_i` only; the arrow and `b` follow | R3 | Automated |
| A8 | `\xrightarrow`, `{\xleftarrow}`, `\xrightarrow[n]` | `MissingArgument`, Detail the command | 3.2 | Automated |
| A9 | `\xrightarrow[n{f}` | the same error kind as `\sqrt[n{x}` | 3.2 | Automated |
| A10 | `LatexMacros.Parse` of `\newcommand{\xrightarrow}{x}`, `\newcommand{\xleftarrow}{x}` | `InvalidMacroDefinition` | 3.2 | Automated |
| A11 | All existing tests | pass unchanged | R4 | Automated |
| A12 | In Word: `$A\xrightarrow{f}B\xleftarrow[\text{long label}]{g}C\xrightarrow[n\to\infty]{}D,\ \xrightarrow{}$` | arrows stretch over / under their labels and sit on the baseline; the second arrow spans "long label" with g centered above | R1, R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A12 by hand.

## 9. Open questions

- (none)
