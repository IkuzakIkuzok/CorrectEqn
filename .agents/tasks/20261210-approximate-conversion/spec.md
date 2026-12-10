# Approximate conversion

- Status: Approved
- Task ID: 20261210-approximate-conversion
- Branch: agents/approximate-conversion

---

## 1. Objective

Conversion is strict: a command that Word cannot show exactly is an error. Some users only want *a* result. When
strict conversion fails, CorrectEqn now tries again with a fixed table of approximations (glyph variants replaced
by the base symbol, formatting commands dropped), and, if that succeeds, asks whether to insert the approximate
result, listing every substitution. The user never sees an offer that then fails.

The table is limited to substitutions that keep the mathematical meaning: glyph variants of the same symbol, and
commands that only affect formatting. Substitutions that could merge symbols with distinct meanings (`\nleqslant` →
≰, `\mathscr` → `\mathcal`) and commands whose class affects how the parser groups operands (`\mathrel`, `\mathbin`,
`\mathop`) are left out. `\mathscr` was checked in Claude's own Word instance (2026-12-10): variation selectors
U+FE00 / U+FE01 after script capitals are kept in the document but render the same glyph as without them, with
extra width.

## 2. Requirements

- R1: Strict conversion is unchanged. Approximations are used only through the new API and the confirmation dialog.
- R2: The approximation table (3.2) is applied as LaTeX macros, after the user's macros; the user's definition wins
  for the same name.
- R3: The result reports which approximations were used, so that the dialog can list them.
- R4: The add-in offers the approximate result only after it converted successfully, and inserts it only on "はい".
- R5: When the approximate conversion also fails, its error is shown.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core;

public static class OmmlConverter
{
    // Existing members unchanged.
    public static ApproximateConversion ConvertApproximately(LatexInput input, LatexMacros macros);
}

public sealed class ApproximateConversion
{
    public XElement Paragraph { get; }                              // same shape as OmmlConverter.Convert's result
    public IReadOnlyList<Approximation> Approximations { get; }    // in order of first use, each command once
}

public sealed class Approximation
{
    public string Command { get; }       // e.g. @"\textcolor"
    public string Original { get; }      // e.g. @"\textcolor{…}{x}" (column "Shown as" in 3.2)
    public string Replacement { get; }   // e.g. "x"; "" when the command is removed
}
```

- Constructors of the two new classes are internal. Null `input` / `macros` → `ArgumentNullException`.
- Errors: `LatexConversionException` exactly as `Convert` throws them, with positions in the original body.

### 3.2 Behavioral contract

`ConvertApproximately(input, macros)`:

- Converts like `Convert(input, macros)`, except that the macros of the table below are also defined. A name defined
  in `macros` (the user's file) takes precedence over the table. User macro bodies may use table entries.
- `Approximations` lists the table entries that were expanded during this conversion (also when expanded from a user
  macro body), each once, in order of first expansion. It may be empty (nothing in the input needed an
  approximation).
- An entry that takes arguments is **not** expanded when the next token after the command (after whitespace) is `[`
  or `*`, because the table cannot read an optional argument or a star form (`\color[rgb]{1,0,0}`,
  `\textcolor[rgb]{…}{…}`, `\vspace*{…}`). The command then stays as it is, and the parser reports
  `UnsupportedCommand` for it.
- The table counts toward the existing macro expansion limit like any macro.
- Strict conversion does not change: `Convert` never uses the table, and the table does not make names "built in"
  for `LatexMacros.Parse` (`\newcommand{\shortmid}{x}` stays valid).

Table (the "Definition" column is the exact macro; "Shown as" is `Original` → `Replacement`):

| Command | Definition | Shown as |
|---|---|---|
| `\shortmid` | `\newcommand{\shortmid}{\mid}` | `\shortmid` → `\mid` |
| `\shortparallel` | `{\parallel}` | `\shortparallel` → `\parallel` |
| `\nshortmid` | `{\nmid}` | `\nshortmid` → `\nmid` |
| `\nshortparallel` | `{\nparallel}` | `\nshortparallel` → `\nparallel` |
| `\thicksim` | `{\sim}` | `\thicksim` → `\sim` |
| `\thickapprox` | `{\approx}` | `\thickapprox` → `\approx` |
| `\smallsmile` | `{\smile}` | `\smallsmile` → `\smile` |
| `\smallfrown` | `{\frown}` | `\smallfrown` → `\frown` |
| `\smallsetminus` | `{\setminus}` | `\smallsetminus` → `\setminus` |
| `\varpropto` | `{\propto}` | `\varpropto` → `\propto` |
| `\varsubsetneq` | `{\subsetneq}` | `\varsubsetneq` → `\subsetneq` |
| `\varsupsetneq` | `{\supsetneq}` | `\varsupsetneq` → `\supsetneq` |
| `\varsubsetneqq` | `{\subsetneqq}` | `\varsubsetneqq` → `\subsetneqq` |
| `\varsupsetneqq` | `{\supsetneqq}` | `\varsupsetneqq` → `\supsetneqq` |
| `\lvertneqq` | `{\lneqq}` | `\lvertneqq` → `\lneqq` |
| `\gvertneqq` | `{\gneqq}` | `\gvertneqq` → `\gneqq` |
| `\lhd` | `{\vartriangleleft}` | `\lhd` → `\vartriangleleft` |
| `\rhd` | `{\vartriangleright}` | `\rhd` → `\vartriangleright` |
| `\unlhd` | `{\trianglelefteq}` | `\unlhd` → `\trianglelefteq` |
| `\unrhd` | `{\trianglerighteq}` | `\unrhd` → `\trianglerighteq` |
| `\arrowvert` | `{\vert}` | `\arrowvert` → `\vert` |
| `\Arrowvert` | `{\Vert}` | `\Arrowvert` → `\Vert` |
| `\bracevert` | `{\vert}` | `\bracevert` → `\vert` |
| `\lgroup` | `{(}` | `\lgroup` → `(` |
| `\rgroup` | `{)}` | `\rgroup` → `)` |
| `\ldotp` | `{.}` | `\ldotp` → `.` |
| `\smallint` | `{\int}` | `\smallint` → `\int` |
| `\idotsint` | `{\int\cdots\int}` | `\idotsint` → `\int\cdots\int` |
| `\varlimsup` | `{\limsup}` | `\varlimsup` → `\limsup` |
| `\varliminf` | `{\liminf}` | `\varliminf` → `\liminf` |
| `\pmb` | `[1]{\boldsymbol{#1}}` | `\pmb{x}` → `\boldsymbol{x}` |
| `\color` | `[1]{}` | `\color{…}` → (removed) |
| `\textcolor` | `[2]{{#2}}` | `\textcolor{…}{x}` → `x` |
| `\mathpunct` | `[1]{{#1}\,}` | `\mathpunct{x}` → `x\,` |
| `\mathord` | `[1]{{#1}}` | `\mathord{x}` → `x` |
| `\mathopen` | `[1]{{#1}}` | `\mathopen{x}` → `x` |
| `\mathclose` | `[1]{{#1}}` | `\mathclose{x}` → `x` |
| `\mathclap` | `[1]{{#1}}` | `\mathclap{x}` → `x` |
| `\mathllap` | `[1]{{#1}}` | `\mathllap{x}` → `x` |
| `\mathrlap` | `[1]{{#1}}` | `\mathrlap{x}` → `x` |
| `\vspace` | `[1]{}` | `\vspace{…}` → (removed) |
| `\hfill` | `{}` | `\hfill` → (removed) |

(Rows after the first give only the part after `\newcommand{\name}`.) "(removed)" means `Replacement` = "". The
characters `…` in `Original` are U+2026.

Not in the table (stay errors in both modes): the negations `\nleqslant \ngeqslant \nleqq \ngeqq \nsubseteqq
\nsupseteqq \npreceq \nsucceq`, `\mathscr`, `\mathrel`, `\mathbin`, `\mathop`, `\lmoustache`, `\rmoustache`,
`\hspace`, `\kern`, `\mkern`, `\eqref`, `\ref`, environments.

### 3.3 Add-in behavior

In `LatexSelectionConverter.Convert`, after the macro file is loaded and the selection is read:

1. Convert strictly (as now). Success → insert as now.
2. On `LatexConversionException` from the conversion (not from reading the selection: `Empty` and
   `DisplayRequiresWholeParagraph` are shown as now), call `ConvertApproximately` with the same input and macros.
   - It throws → show **its** error (the existing `Describe` message and context).
   - It succeeds with no approximations → show the strict error.
   - It succeeds with approximations → show the dialog below. "はい" → insert the approximate result exactly as a
     strict result is inserted (same undo record, same paragraph handling). "いいえ" → show the strict error.

Dialog: `MessageBox`, title `CorrectEqn`, buttons Yes/No, icon Question. Text (one line per approximation,
`Original → Replacement`, with `（削除）` for an empty replacement):

```
このままでは変換できませんが、次のように置き換えると変換できます。

\shortmid → \mid
\textcolor{…}{x} → x
\color{…} → （削除）

色の指定は失われます。
置き換えて変換しますか？
```

The line `色の指定は失われます。` (and the blank line before it) appears only when `\color` or `\textcolor` is in the
list.

### 3.4 Structure

- Core: the table in a new internal file (e.g. `LatexApproximations.cs`); `ApproximateConversion` and
  `Approximation`; `OmmlConverter.ConvertApproximately`; the precedence, the `[` / `*` rule and the record of
  expanded entries in `LatexMacros` (internal members only).
- Add-in: `LatexSelectionConverter.cs`. Japanese strings only here.

## 4. Constraints

- Compatibility: net472, LangVersion 14. Public API additions only as in 3.1.
- Dependencies: none added.
- Do not modify: `LatexParser.cs`, `LatexSymbols.cs`, `MacroFile.cs`, existing tests (new tests may be added).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes;
  methods short and at one level of abstraction.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge lives in Core; the add-in only shows the dialog and
  inserts. Japanese only in user-facing strings. Do not edit generated files. If a new add-in source file is added,
  add it to `CorrectEqn.csproj` (old-style project with explicit `Compile` items).
- Docs: `README.md` / `README.ja.md`: a short section "Approximate conversion" (when it happens, the dialog, user
  macros win, the table as a compact list, "colour is lost"); in "Not supported", say that the listed AMS symbols
  and "other excluded symbols" are offered through approximate conversion except the eight negations,
  `\lmoustache` and `\rmoustache`, and that `\color` / `\textcolor` are offered with the colour removed; add
  `\mathscr` to "Not supported" with the reason (Word shows `\mathcal` and `\mathscr` alike).

## 5. Non-goals

- A separate button, shortcut or setting for approximate mode.
- Exact support for `\color`, `\textit` / `\textsf` / `\texttt` / `\textbf`, `\phantom`, `\overrightarrow`,
  `\dbinom`, spacing commands, `\pmod` etc. (a separate strict-mode task).
- Parser changes (e.g. `\not` with U+0338, `\mathrel` as a relation).
- Optional arguments or star forms in the table.

## 6. Implementation freedom

- How the table is stored (e.g. one LaTeX definitions string parsed by `LatexMacros.Parse` plus the display
  strings) and how precedence is merged.
- Helper names and split; test structure.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Each symbol row of the table (`\shortmid` … `\varliminf`), alone, `ConvertApproximately` with no user macros | XML equal to `Convert` of its replacement (e.g. `\mid`); `Approximations` = that one entry with `Command`, `Original`, `Replacement` as in the table | R2, R3 | Automated |
| A2 | `\pmb{x}`, `\textcolor{red}{x}^2`, `\color{red}x`, `\mathpunct{;}`, `\mathord{x}`, `\mathopen{(}`, `\mathclose{)}`, `\mathclap{x}`, `\mathllap{x}`, `\mathrlap{x}`, `\vspace{1em}a`, `\hfill a` | XML equal to `Convert` of `\boldsymbol{x}`, `{x}^2`, `x`, `{;}\,`, `{x}`, `{(}`, `{)}`, `{x}`, `{x}`, `{x}`, `a`, `a`; one entry each | R2, R3 | Automated |
| A3 | `\color[rgb]{1,0,0}x`, `\textcolor[rgb]{1,0,0}{x}`, `\vspace*{1em}`, `a\pmb*` | `UnsupportedCommand`, Detail `\color` / `\textcolor` / `\vspace` / `\pmb`, position of that command | 3.2 | Automated |
| A4 | User macros `\newcommand{\shortmid}{|}`; input `a\shortmid b` | XML equal to `Convert` of `a|b`; `Approximations` empty | R2 | Automated |
| A5 | User macros `\newcommand{\sm}{\shortmid}`; input `a\sm b` | XML equal to `Convert` of `a\mid b`; `Approximations` = [`\shortmid`] | R2, R3 | Automated |
| A6 | `\shortmid a \thicksim b \shortmid c` | `Approximations` commands = [`\shortmid`, `\thicksim`] | R3 | Automated |
| A7 | `a\shortmid \mathscr{A}` | `UnsupportedCommand`, Detail `\mathscr`, Position 11 (in the original body) | R5 | Automated |
| A8 | `\nleqslant`, `\mathscr{A}`, `\mathrel{x}`, `\mathbin{x}`, `\mathop{x}`, `\lmoustache`, `\hspace{1em}` with `ConvertApproximately` | `UnsupportedCommand`, Detail the command | 3.2 | Automated |
| A9 | `\sum_i a_i \shortmid b` (approximately) | operand of `m:nary` is `a_i` only | R2 | Automated |
| A10 | `Convert` of `\shortmid`; `LatexMacros.Parse(@"\newcommand{\shortmid}{x}")` | `UnsupportedCommand`; parses without error | R1 | Automated |
| A11 | `ConvertApproximately(null, …)`, `(…, null)` | `ArgumentNullException` | 3.1 | Automated |
| A12 | `a+b` approximately | XML equal to `Convert`; `Approximations` empty | 3.2 | Automated |
| A13 | All existing tests | pass unchanged | R1 | Automated |
| A14 | In Word: `$a\shortmid b$` → dialog lists `\shortmid → \mid`; はい | ∣ is inserted; one undo removes it and restores the text | R4 | Manual |
| A15 | Same, いいえ | the strict error 「対応していないコマンドです: \shortmid」 | R4 | Manual |
| A16 | `$\textcolor{red}{x}+\color{blue}y$` | dialog lists both lines and 「色の指定は失われます。」; はい inserts x+y | R4 | Manual |
| A17 | `$a\shortmid \mathscr{A}$` | no dialog; error 「対応していないコマンドです: \mathscr」 | R5 | Manual |
| A18 | `$a+b$`, `$\frac{a}{b}$` | converted without a dialog | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A14–A18 by hand.

## 9. Open questions

- (none)
