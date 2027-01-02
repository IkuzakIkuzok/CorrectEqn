# LaTeX kernel and amsmath symbols

- Status: Approved
- Task ID: 20261210-latex-symbols
- Branch: agents/latex-symbols (based on agents/boxed-cancel-not, which is not merged yet)

---

## 1. Objective

Some symbols of plain LaTeX and amsmath were never added (`\prec`, `\vdash`, `\models`, `\hookrightarrow`,
`\bigodot`, `\varGamma`, ...). Add every one of them that maps to a single character Word can show, using the same
method as 20261210-amssymb-symbols: the list in `symbols.md` (this folder, 96 commands) was extracted from TeX Live
2024 and mapped with unicode-math. Doubtful renderings were checked in Claude's own Word instance on 2026-12-10:
the new large operators, the three accents, `\imath` / `\jmath` and the math-italic capital Greek letters display
correctly; `\lgroup`, `\rgroup`, `\lmoustache`, `\rmoustache` do not stretch (a parenthesis and an angle bracket in
the same document did), so they are left out.

Italic versus upright letters (checked the same day): Word stores the math-italic characters (U+1D6E4 …, U+1D6A4) as
the plain letter without a style, and it also drops an explicit `m:sty` = `i` from a run; plain Γ / ı display in
italic, and only `m:sty` = `p` makes them upright. So "plain letter, no style" is Word's own form for italic, and the
upright `\Gamma` (which has `m:sty` = `p`) stays distinct from `\varGamma`.

## 2. Requirements

- R1: Every command in `symbols.md` converts as its class says (3.2).
- R2: Relations end the operand of a large operator, as a command and typed as the character.
- R3: The commands listed as excluded in 3.2 keep failing with `UnsupportedCommand`.
- R4: `\not` now also accepts the new symbols (3.2), with the existing rule unchanged.
- R5: Existing conversions are unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

`symbols.md` is the source of truth for names and code points; do not change them. By class:

- `rel` → `Characters`, `Relations`, and the character in `RelationCharacters`.
- `bin`, `ord` → `Characters` (one plain run, as the existing symbols).
- `ord-italic` (`\varGamma` … `\varOmega`) → `Characters` only. Unlike `\Gamma`, they are **not** in
  `UppercaseGreek`, so the run has no upright style and Word shows the letter in italic.
- `nary` → `Nary`. Limit placement follows the existing rule: `\iiiint` places limits like the other integrals
  (`subSup`), the others like `\sum` (`undOvr`); `\limits` / `\nolimits` work as for the existing operators.
- `delim` (`\lbrace`, `\rbrace`, `\backslash`) → `Characters` and `Delimiters`.
- `accent` (`\mathring`, `\dddot`, `\ddddot`) → `Accents`.
- `\not` (spec 20261210-boxed-cancel-not) applies unchanged and now covers the new symbols, e.g. `\not\prec` → ⊀,
  `\not\succ` → ⊁, `\not\sqsubseteq` → ⋢, `\not\vdash` → ⊬, `\not\asymp` → ≭; `\not\preceq` and `\not\models`
  have no precomposed character and stay `UnsupportedCommand`.
- Excluded (stay `UnsupportedCommand`): `\arrowvert \Arrowvert \bracevert` (no character of their own),
  `\lgroup \rgroup \lmoustache \rmoustache` (Word does not stretch them), `\ldotp` (a plain period), `\smallint`
  (a size variant), `\idotsint` (not one symbol).
- Macros: the new names become known (`\newcommand{\prec}` is rejected).

### 3.3 Structure

- `CorrectEqn.Core/LatexSymbols.cs` only. No parser change is expected; if one turns out to be needed, stop and
  report.

## 4. Constraints

- Compatibility: net472, LangVersion 14. No public API change.
- Dependencies: none added.
- Do not modify: `LatexParser.cs`, `LatexMacros.cs`, the add-in project, existing tests (new tests may be added).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
  Table style as in 20261209-latex-symbols-tables / 20261210-amssymb-symbols: explicit initializers, ordinal
  comparers, section comments. Put the new entries in the matching existing sections (e.g. relations with the
  relations), not in one "new symbols" block.
- Design rules (docs/DEVELOPMENT.md): characters that cannot be told apart by eye are written as escapes with the
  Unicode name in a trailing comment. In this task at least: `\cdotp` (U+00B7), `\imath` (U+0131), `\jmath`
  (U+0237), and the three accents (U+030A, U+20DB, U+20DC; all accent values are escapes already). `\colon` (`:`),
  `\mathdollar` (`$`) and `\backslash` are ASCII and are written as ordinary C# literals.
- Docs: `README.md` and `README.ja.md`: add the new commands to the matching rows of the Supported LaTeX table
  (Greek, Binary operators, Relations, Arrows, Other symbols, Large operators, Delimiter characters, Accents), and
  add the excluded commands of 3.2 to "Not supported" with their reasons in a few words.

## 5. Non-goals

- Constructed commands: `\overrightarrow`, `\overleftarrow`, `\xrightarrow`, `\xleftarrow`, `\cfrac`, `\genfrac`,
  `\dbinom`, `\tbinom`, `\substack`, `\sideset`, `\mod` / `\pmod` / `\bmod`, spacing commands such as
  `\thinspace`; making `\uparrow` and the other arrows usable as `\left` delimiters.
- Changing any existing mapping.
- Parser changes.

**Later note (2027-01-02)**: In the item "Constructed commands: …", `\genfrac` was resolved in task 20270102-amsmath-fractions.

**Later note (2027-01-02)**: In the item "Constructed commands: …", `\substack` was resolved in task 20270102-amsmath-stacks.

## 6. Implementation freedom

- Order within sections; test structure; how the test data is embedded (a copy of `symbols.md`, independent of the
  production tables).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Each `rel`, `bin`, `ord` command of `symbols.md`, alone | one `m:r` whose text is exactly the listed character | R1 | Automated (one case per command) |
| A2 | Each `ord-italic` command, alone | one `m:r` with the listed character and no `m:sty` in its properties; `\Gamma` still has `m:sty` = `p` | R1 | Automated |
| A3 | Each `nary` command: `\name_{i=1}^{n} A` | one `m:nary` with `m:chr` = the character; `limLoc` `subSup` for `\iiiint`, `undOvr` for the others; `m:e` text `A` | R1 | Automated |
| A4 | `\left\lbrace x \right\rbrace`, `\left\backslash x \right.`, `\lbrace x \rbrace` | `m:d` with begChr `{` / endChr `}`; begChr `\` ; runs `{`, `x`, `}` | R1 | Automated |
| A5 | `\mathring{A}`, `\dddot{x}`, `\ddddot{x}` | `m:acc` with `m:chr` U+030A / U+20DB / U+20DC | R1 | Automated |
| A6 | Each `rel` command, and each `rel` character typed directly: `\sum_i a_i X b` | operand is `a_i` only; the relation and `b` follow the `m:nary` | R2 | Automated |
| A7 | Each excluded command of 3.2 (10 commands) | `UnsupportedCommand`, Detail = the command | R3 | Automated |
| A8 | `\not\prec`, `\not\succ`, `\not\sqsubseteq`, `\not\vdash`, `\not\asymp`; `\not\preceq`, `\not\models` | ⊀ ⊁ ⋢ ⊬ ≭ as one run; the last two `UnsupportedCommand` with Detail `\not\preceq` / `\not\models` | R4 | Automated |
| A9 | `LatexMacros.Parse("\newcommand{\prec}{x}")` | `InvalidMacroDefinition` | 3.2 | Automated |
| A10 | All existing tests | pass unchanged | R5 | Automated |
| A11 | Escapes | `grep` finds the escapes for U+00B7, U+0131, U+0237, U+030A, U+20DB, U+20DC in `LatexSymbols.cs` | 4 | Claude (bytes) |
| A12 | Table vs `symbols.md` | a script decoding `LatexSymbols.cs` finds every command with its code point in the right tables | R1 | Claude |
| A13 | In Word: `$a\prec b \vdash c \hookrightarrow d,\ \bigodot_{i=1}^n A_i,\ \varGamma \ne \Gamma,\ \dddot{x}$` | symbols as listed; `\varGamma` italic, `\Gamma` upright | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A11 and A12 by Claude, A13 by hand.

## 9. Open questions

- (none)
