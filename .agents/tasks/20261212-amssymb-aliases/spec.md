# amssymb aliases and README consistency checks

- Status: Approved
- Task ID: 20261212-amssymb-aliases
- Branch: agents/amssymb-aliases

---

## 1. Objective

README says every `amssymb` symbol is supported except those listed under "Not supported", but seven names that
`amsfonts.sty` defines as aliases or composites are rejected: `\Box \Diamond \leadsto \dashrightarrow \dashleftarrow
\dasharrow \Join`. Task 20261210-amssymb-symbols generated its table only from single-symbol declarations, which
missed them. This task supports them and adds permanent tests that compare the README's LaTeX sections with the
implementation, so that this kind of mismatch fails the ordinary test run. The tests leave prose free and check only
command names written in backticks.

## 2. Requirements

- R1: The seven commands convert in strict mode to the characters in 3.2.
- R2: `\leadsto \dashrightarrow \dashleftarrow \dasharrow \Join` behave as relations, like the existing relations.
- R3: Tests in `CorrectEqn.Core.Tests` fail when the README's LaTeX sections and the implementation disagree in any
  of the ways listed in 3.3 (C1–C6).
- R4: Existing conversions are unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `CorrectEqn.Core` makes its internals visible to `CorrectEqn.Core.Tests` (see 3.4).

### 3.2 Behavioral contract: the seven commands

The characters were chosen by rendering each candidate with `pdflatex` (`amssymb` alone, and with `latexsym`) and in
Word (Cambria Math, which has a glyph for every candidate), inline and in a subscript. The comparison was made with
`amssymb` alone, because the project follows `amssymb` without `latexsym` (task 20261210-amssymb-symbols).

| Command | Character | Class | How amsfonts defines it | Reason |
|---|---|---|---|---|
| `\Box` | U+25A1 □ | ord | `\let\Box\square` | Alias; same character as `\square` |
| `\Diamond` | U+25CA ◊ | ord | `\let\Diamond\lozenge` | Alias; same character as `\lozenge` (narrow lozenge, as LaTeX draws it; `latexsym`'s wider ◇ U+25C7 is not used) |
| `\leadsto` | U+21DD ⇝ | rel | `\let\leadsto\rightsquigarrow` | Alias; same character as `\rightsquigarrow` |
| `\dashrightarrow` | U+290F ⤏ | rel | two dash bars and an arrowhead, `\mathrel` | Word draws two dashes and a head, like LaTeX; U+21E2 ⇢ draws three dots and is `\mathord` in unicode-math; U+290D ⤍ has a single dash |
| `\dashleftarrow` | U+290E ⤎ | rel | mirror of `\dashrightarrow` | As above (U+21E0, U+290C rejected) |
| `\dasharrow` | U+290F ⤏ | rel | `\let\dasharrow\dashrightarrow` | Alias |
| `\Join` | U+22C8 ⋈ | rel | two AMSb glyphs overlapped, `\mathrel` | Matches LaTeX's small closed bowtie and gets relation spacing in Word; U+2A1D ⨝ (unicode-math's `\Join`) is `latexsym`'s wide shape, and Word sets it without spacing |

- Classes follow 20261210-amssymb-symbols: `rel` → `Characters`, `Relations`, and the character in
  `RelationCharacters` (U+290E and U+290F are new there; U+21DD and U+22C8 are already present); `ord` →
  `Characters` only.
- Consequence for macros: the seven names become known, so `\newcommand{\Join}…` in the definition file is
  rejected (use `\renewcommand`), as for other built-in names.
- Errors: none new.

### 3.3 Behavioral contract: README consistency tests

The tests read `README.md` and `README.ja.md` from the repository root. They find the root by walking up from
`AppContext.BaseDirectory` to the directory containing `CorrectEqn.slnx`.

**Sections.** A section starts at a line equal to its heading and ends before the next line starting with `## `
(or at the end of the file). If a heading is missing, the test fails and names it.

| Section | README.md | README.ja.md |
|---|---|---|
| Supported | `## Supported LaTeX` | `## 対応している LaTeX` |
| Approximate | `## Approximate conversion` | `## 近似変換` |
| Not supported | `## Not supported` | `## 対応していないもの` |

**Names.** A *span* is text between a pair of backticks on one line. A *named command* is `\` followed by one or more
ASCII letters inside a span (regex `\\([A-Za-z]+)`). Text outside spans is never checked. A command named in a
section is "named in" that section.

**Probes** (strict mode, `MathMode.Display`, no macros):
- *Rejected*: converting `\N` throws `LatexConversionException` with `Kind == UnsupportedCommand` and
  `Detail == "\N"`.
- *Supported*: not rejected when converting `\N` alone, or when converting the span `\N` appears in with every `…`
  (U+2026) replaced by `x`. (The second form covers commands that are only valid after another one, such as
  `\ab\Biggg`.)

**Checks** (each test collects every offending name and fails once, listing all of them):

- C1 (Supported → implementation): every command named in Supported (README.md) is *supported*, or is named in
  Approximate or Not supported.
- C2 (Not supported → implementation): every command named in Not supported (README.md) is *rejected*, or is
  named in Supported (a cross-reference such as `\big` in "Delimiter sizes").
- C3 (amssymb claim): for every name in the test's `amssymb` list, `\N` is *supported* or named in Not supported
  (README.md). The list is copied into the test from `amssymb-names.txt` in this task folder (235 names, generated
  from TeX Live 2024's `amssymb.sty` / `amsfonts.sty` declarations, `\let` and `\def` forms, without internal names);
  it is independent of the production tables.
- C4 (implementation → Supported): every key of `LatexSymbols.Characters`, `Nary`, `Accents`, and every member of
  `Functions`, `LimitFunctions`, `Environments`, `DisplayEnvironments` consisting of ASCII letters only, is named in
  Supported (README.md), except:
  - names in the test's `amssymb` list (covered by the blanket claim, which C3 checks);
  - lowercase Greek letter names, but only while both `\alpha` and `\omega` are named in Supported (the README writes
    the range as `\alpha` … `\omega`); the test holds its own list of the lowercase Greek names.
  An environment name counts as named when it appears as a whitespace-separated word in a Supported span (the README
  writes `matrix pmatrix …` without backslashes).
- C5 (Approximate ↔ implementation): in README.md's Approximate section, only lines starting with `- ` are read; each
  pair matching `` `O` → `R` `` or `` `O` → removed `` (README.ja.md: `` `O` → 削除 ``) is a listed substitution
  (`removed` / `削除` means empty `R`). The set of
  listed pairs equals the set of (`Display.Original`, `Display.Replacement`) of `LatexApproximations.Entries`, in both
  directions. Every listed `O` whose command is not inside braces (e.g. `\shortmid`, not `\pmb{x}`) is *rejected*.
- C6 (README.md ↔ README.ja.md): for each of the three sections, the set of named commands is equal in both files,
  and the Approximate pairs (C5 rule, with `削除` read as `removed` in README.ja.md) are equal.

### 3.4 Structure

- `CorrectEqn.Core/LatexSymbols.cs`: the seven entries (tables only).
- `CorrectEqn.Core/CorrectEqn.Core.csproj`: `<InternalsVisibleTo Include="CorrectEqn.Core.Tests" />`.
- `CorrectEqn.Core.Tests/AmsSymbolTests.cs`: cases for the seven commands.
- `CorrectEqn.Core.Tests/ReadmeConsistencyTests.cs` (new): C1–C6.
- `README.md` / `README.ja.md`: the sentence "`\textsf` / `\texttt` are not supported because the font is a document
  choice." moves from the Supported section's prose to a new **Fonts** bullet under Not supported (the current
  README fails C1 because these two are named only in Supported). Japanese: 「**フォント**: `\textsf` / `\texttt`
  は、使用するフォントが文書ごとの選択になるため対応しません。」 No other README change: the seven commands are
  covered by the `amssymb` row.
- `docs/DEVELOPMENT.md`: under "Validation", a short paragraph saying that `ReadmeConsistencyTests` checks command
  names written in backticks in the README's Supported / Approximate / Not supported sections (C1–C6 in one line each),
  so that a README change adding or moving a command must keep them consistent; prose outside backticks is free.
  It also says how to describe a command that works only in some places: name it in Supported if it works somewhere
  in math (it may then also be named in Not supported for the places where it does not), and in Not supported if it
  works only outside math (as `\ref` / `\eqref`).

## 4. Constraints

- Compatibility: no public API change; .NET Framework 4.7.2, C# 14.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: `LatexParser.cs`, `LatexApproximations.cs`, existing table entries, the add-in project.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Design rules (from docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core.
  - Code and comments are in English.
  - In lookup tables, write characters that cannot be told apart by eye as `\uXXXX` escapes with the Unicode name in
    a trailing comment. U+290E / U+290F (and U+22C8 where re-used, if written as a new entry) are written as escapes.
  - Test data is independent of production tables: copy expected code points and the `amssymb` list into the tests.

## 5. Non-goals

- `latexsym` shapes (`\Diamond` as ◇, wide `\Join`) or a `latexsym` option.
- Word's spacing around U+25CA (Word sets `\lozenge` / `\Diamond` with operator spacing, LaTeX does not). Existing
  behavior of `\lozenge`; not changed here.
- Checking commands handled only inside the parser (not in the tables) for README coverage (C4 covers tables only).
- Checking prose outside backticks, other README sections, or Word behavior.
- Refactoring the symbol tables or the existing tests.

## 6. Implementation freedom

- Names and structure of helpers inside `ReadmeConsistencyTests` (section reader, span parser, probes).
- Whether the tests are `[Fact]`s or theories, as long as each check fails once with the full list of offenders.
- Placement of the seven entries within the tables (next to their targets is suggested).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | The seven commands added as rows of `AmsSymbolTests.Symbols` (command, code point, class from 3.2) | `CommandProducesOneRun`: one run with U+25A1, U+25CA, U+21DD, U+290F, U+290E, U+290F, U+22C8 respectively | R1 | Automated |
| A2 | The same rows, class `rel` (`\leadsto \dashrightarrow \dashleftarrow \dasharrow \Join`) | `RelationCommandEndsNaryOperand` and `LiteralRelationEndsNaryOperand` pass for each (the typed characters U+290E / U+290F also end the operand) | R2 | Automated |
| A4 | Macro file `\newcommand{\Join}{x}` | Rejected with `InvalidMacroDefinition`, like `NewCommandRejectsSquare` | 3.2 | Automated |
| A5 | C1–C6 on the README after this task | All pass | R3 | Automated |
| A6 | C3 before the table change (current main) | Fails, listing exactly the seven commands | R3 | Manual (Claude): run the C3 test with the seven table entries reverted |
| A7 | Mutations of README.md, one at a time: (a) add `\foo` to the Relations row; (b) delete `\owns` from the Relations row; (c) delete `\lhd` from Not supported; (d) change `` `\lgroup` → `(` `` to `` `\lgroup` → `[` ``; (e) delete one bullet pair from README.ja.md's Approximate list; (f) add `\frac` to Not supported's Commands bullet text in backticks without naming it elsewhere — expected to pass because `\frac` is named in Supported | (a) C1 fails naming `\foo`; (b) C4 fails naming `owns`; (c) C3 fails naming `lhd`; (d) C5 fails; (e) C6 fails; (f) C2 passes; (g) see A10 | R3 | Manual (Claude): apply each mutation, run `ReadmeConsistencyTests`, revert |
| A8 | Existing test suite | Unchanged results | R4 | Automated |
| A10 | Commands usable only in some places stay describable. Both READMEs mutated with the same content: in the Supported section prose, README.md "`\ref{…}` and `\eqref{…}` work in body text only, and `\tag{…}` only in display environments." / README.ja.md 「`\ref{…}` と `\eqref{…}` は本文中でのみ、`\tag{…}` は別行立ての環境の中でのみ使えます。」; in Not supported's Commands bullet, README.md "`\tag` inside `aligned`, `\middle` outside `\left … \right`, `\limits` after a function" / README.ja.md 「`aligned` の中の `\tag`、`\left … \right` の外の `\middle`、関数の後の `\limits`」 | C1–C6 all pass (`\ref` / `\eqref` are rejected in math and named in Not supported; the others are named in Supported). | R3 | Manual (Claude): apply to both files, run `ReadmeConsistencyTests`, revert |
| A9 | Render `\Box \Diamond \leadsto \dashrightarrow \dashleftarrow \dasharrow \Join` inline and in a subscript with `tools/Invoke-ConversionRender.ps1` | Shapes as in 3.2; relations spaced | R1 | Manual (Claude, hidden Word; then the human by eye) |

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
