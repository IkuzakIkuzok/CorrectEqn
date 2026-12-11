# physics2 `ab` module: `\ab` and `\pab` `\bab` `\Bab` `\vab` `\aab` `\Vab`

- Status: Approved
- Task ID: 20261211-physics2-ab
- Branch: agents/physics2-ab

---

## 1. Objective

Support the automatic braces of the physics2 package's `ab` module (`phy-ab.sty`, 2023/10/24). In LaTeX, `\ab(x)` is
`\left( x \right)`; the module only adds a way to write it with a delimited argument. The converter already turns
`\left … \right` into a growing Word delimiter, so each form is defined here as **exactly the OMML that an existing
LaTeX spelling produces**. Fonts, colors, scripts, macros and approximate conversion then behave as they already do.

## 2. Requirements

- R1: `\ab<open> … <close>` produces the same OMML as `\left<open'> … \right<close'>` (growing delimiter).
- R2: `\ab*<open> … <close>` and `\ab<size><open> … <close>` produce the same OMML as the plain or `\bigl`/`\bigr`
  delimiters around the content, with the content in a group as in physics2 (see 3.2).
- R3: `\pab \bab \Bab \vab \aab \Vab` with `{…}`, `*` and `[size]` produce what physics2 expands them to.
- R4: The delimited argument is read like LaTeX's (xparse `r`) delimited argument (nesting, braces, spaces).
- R5: Errors are clear: a missing closing delimiter gets its own message that names the expected delimiter.
- R6: The seven names become built-in commands: `\newcommand` rejects them, `\renewcommand` may replace them.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
public enum LatexErrorKind
{
    // … existing members unchanged and in the same order …
    UnclosedDelimiter, // appended last
}
```

`LatexConversionException` for `UnclosedDelimiter`: `Position` = the opening delimiter of `\ab` (index of its first
character), `Detail` = the expected closing delimiter as written in LaTeX: `)` `]` `\}` `|` `\|` `>` `\rbrace`
`\vert` `\Vert` `\rangle`.

### 3.2 Behavioral contract

**Delimiter pairs of `\ab`** (opening token → closing token; the `\left`/`\right` spelling used for R1):

| Opening | Closing | `\left` … `\right` |
|---|---|---|
| `(` | `)` | `\left(` … `\right)` |
| `[` | `]` | `\left[` … `\right]` |
| `\{` | `\}` | `\left\{` … `\right\}` |
| `\lbrace` | `\rbrace` | `\left\lbrace` … `\right\rbrace` |
| `<` | `>` | `\left\langle` … `\right\rangle` |
| `\langle` | `\rangle` | `\left\langle` … `\right\rangle` |
| `\|` | `\|` | `\left\|` … `\right\|` |
| `\Vert` | `\Vert` | `\left\Vert` … `\right\Vert` |
| `|` | `|` | `\left|` … `\right|` |
| `\vert` | `\vert` | `\left\vert` … `\right\vert` |

**Reading `\ab`** (after the command name; whitespace and `%` comments are skipped between tokens, as everywhere):

1. Optional modifier: `*`, or one of `\big \Big \bigg \Bigg \biggg \Biggg`.
2. The opening token, which must be one of the table. Otherwise `InvalidDelimiter` at that token. If the input or
   the current group ends instead (`""` or `}`), `MissingArgument` with detail `\ab` (position: that token).
3. The content runs to the matching closing token, found like xparse's `r` argument:
   - tokens inside `{ … }` groups are ignored;
   - when opening and closing tokens differ, nested opening tokens are counted (`\ab(f(x))` ends at the last `)`;
     `\ab<a<b>>` ends at the last `>`);
   - when they are the same (`| \| \vert \Vert`), the first one at brace depth 0 closes.
   - If no closing token is found before the input ends or before a `}` closes the group around `\ab`, throw
     `UnclosedDelimiter` (see 3.1).

**Output**:

- No modifier: exactly the OMML of `\left<open'> content \right<close'>`. The content is parsed as the content of
  `\left … \right`, so `\middle` works inside it (`\ab(a \middle| b)` = `\left(a \middle| b\right)`).
- `*`: the OMML of `<o> content <c>` written with plain delimiters (`(x)`, `[x]`, `\{x\}`, `\lbrace x\rbrace`,
  `\langle x\rangle`, `\|x\|`, `\Vert x\Vert`, `|x|`, `\vert x\vert`; `<`/`>` become `\langle`/`\rangle`).
  physics2 wraps this in `\begingroup … \endgroup`, so a `\color` declaration inside the content colors the rest of
  the content **and the closing delimiter**, and ends after the closing delimiter. Scripts after `\ab*(…)` attach to
  the closing delimiter only, as after `(x)` (`\ab*(x)^2` = `(x)^2`).
- Size modifier: the same as `*` with `\bigl<o> … \bigr<c>` (the converter gives sized delimiters normal size, so
  this equals the `*` output; all six sizes are accepted).
- **Content boundary of the plain forms** (amended 2026-12-11, human decision B): in every plain form (`\ab*`,
  `\ab<size>`, `\pab*`, `\pab[size]` …) the content is parsed as a bounded unit that ends at the closing delimiter.
  Structures inside it whose operand the converter extends to following atoms (large operators such as `\sum`,
  functions such as `\sin`) end there too, as in `\left … \right`. So `\ab*(\sum x)y` ≡ `({\sum x})y`, not
  `(\sum x)y` (where the sum's operand would be `x)y`). LaTeX has no operand boundary, so this does not change the
  correspondence with LaTeX; colour scoping and "scripts attach to the closing delimiter" stay as described here.
  "The OMML of `( C )`" in this section is meant with this boundary.

**`\pab \bab \Bab \vab \aab \Vab`** (physics2's `som` signature: star, optional size, mandatory argument):

| Command | Delimiters |
|---|---|
| `\pab` | `(` `)` |
| `\bab` | `[` `]` |
| `\Bab` | `\lbrace` `\rbrace` |
| `\vab` | `\vert` `\vert` |
| `\aab` | `\langle` `\rangle` |
| `\Vab` | `\Vert` `\Vert` |

- `\pab{C}` (or a single-token argument `\pab x`) = `\left( C \right)`.
- `\pab*{C}` = `( C )` with the braces of the argument removed: **no group**, so `\pab*{\color{red}x}y` =
  `(\color{red}x)y` (the color continues, as in LaTeX). The star wins over a size (`\pab*[big]{x}` = `(x)`).
- `\pab[size]{C}` with size `big Big bigg Bigg biggg Biggg` = `\bigl( C \bigr)`, also without a group.
- Other size text: `UnsupportedCommand` with detail `\pab[<text>]` (the actual command name) at the command.
- `[` without `]`: `UnclosedOptionalArgument` with detail = the command name, at the `[`.
- No argument: `MissingArgument` with detail = the command name.

**Macros**: the seven names are built-in. `\newcommand{\ab}{…}` gives `InvalidMacroDefinition` at the keyword (as
for any built-in); `\renewcommand{\ab}{…}` replaces it. Positions inside macro expansions map back as for other errors.

Thread safety, null handling: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: the new commands. Reuse the existing `\left … \right` and delimiter code
  (`LeftRight`, `ReadDelimiter`) instead of building delimiter OMML a second time.
- `CorrectEqn.Core/LatexSymbols.cs`: tables for the pairs and sizes if needed (follow the file's escape rule).
- `CorrectEqn.Core/LatexInput.cs`: `UnclosedDelimiter`.
- `CorrectEqn/UiStrings.cs`: new abstract string `UnclosedDelimiter` with
  - Japanese: `"開き括弧に対応する {0} がありません。"`
  - English: `"The opening delimiter has no matching {0}."`
- `CorrectEqn/LatexSelectionConverter.cs`: `Describe` maps `UnclosedDelimiter` with `exception.Detail`.
- `README.md` / `README.ja.md`: in the supported-commands table, the Delimiters row gains
  `\ab(…)` (physics2; also `[ ] \{ \} < > | \| \lbrace \langle \vert \Vert`, `\ab*`, `\ab\big` …) and
  `\pab \bab \Bab \vab \aab \Vab`; in "Packages" under the unsupported list, change `physics` to say that only
  physics2's `ab` commands are supported (`physics` and other physics2 modules are not).

## 4. Constraints

- Compatibility: `LatexErrorKind` gains one member at the end; no other public API change. Existing behavior of all
  other input is unchanged (existing tests pass unmodified).
- Dependencies: none (Core: BCL only).
- Do not modify: existing test files; generated files.
- Conventions: `.editorconfig`, analyzers, style of `LatexParser.cs` (methods short and shallow, as in the recent
  `LatexMacros` refactoring: about 20 lines and 2 nesting levels at most for new methods).
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge in Core; user-facing strings only in the add-in's string
  table, Japanese and English; code and comments in English; look-alike characters as `\uXXXX` escapes in tables.

## 5. Non-goals

- physics (v1) commands (`\qty`, `\pqty`, …) and other physics2 modules.
- The `tightbraces` option (spacing only; Word has no equivalent).
- Real sizes for `\big` … (the converter has none).

## 6. Implementation freedom

- How the closing token is located (pre-scan then parse, or parse with a stop condition), as long as 3.2 holds.
- Private method and table names; the order of cases inside `PrimaryContent`.

## 7. Acceptance criteria

New test file `CorrectEqn.Core.Tests/AutoBraceTests.cs`. "≡" means `XNode.DeepEquals` of the two conversions
(Inline mode unless noted, same macros on both sides).

| ID | Input | Expected | Req |
|---|---|---|---|
| A1 | Each row of the pair table with content `x`: `\ab(x)`, `\ab[x]`, `\ab\{x\}`, `\ab\lbrace x\rbrace`, `\ab<x>`, `\ab\langle x\rangle`, `\ab\|x\|`, `\ab\Vert x\Vert`, `\ab|x|`, `\ab\vert x\vert` | ≡ the `\left … \right` spelling in the table | R1 |
| A2 | `\ab (x)`, `"\\ab % c\n(x)"`, `\ab( x )` | ≡ `\left(x\right)` | R4 |
| A3 | `\ab(f(x))`; `\ab[a[b]c]`; `\ab(a{)}b)`; `\ab<a<b>>`; `\ab(\ab(x))`; `\ab|a|b|` | ≡ `\left(f(x)\right)`; `\left[a[b]c\right]`; `\left(a{)}b\right)`; `\left\langle a<b>\right\rangle`; `\left(\left(x\right)\right)`; `\left|a\right|b|` | R4 |
| A4 | `\ab(a\middle|b)` | ≡ `\left(a\middle|b\right)` | R1 |
| A5 | `\ab(\frac{a}{b})^2`; `\ab(x)_i^2`; `\color{red}\ab(x)y`; `\ab(\color{red}x)y`; `\textcolor{red}{\ab(x)}`; `\mathbf{\ab(x)}`; `\boldsymbol{\ab(\alpha)}`; `\sum_i \ab(a+b)=c`; `\frac{\ab(x)}{2}` | ≡ the same with `\ab(…)` replaced by `\left(…\right)` | R1 |
| A6 | Display mode: `\ab(x) \tag{1}` | ≡ `\left(x\right) \tag{1}` | R1 |
| A7 | `\ab*(x)`; `\ab*<x>`; `\ab*\{x\}`; `\ab*|x|`; `\ab*(f(x))`; `\ab*(x)^2` | ≡ `(x)`; `\langle x\rangle`; `\{x\}`; `|x|`; `(f(x))`; `(x)^2` | R2 |
| A8 | `\ab\big(x)`, `\ab\Big(x)`, `\ab\bigg(x)`, `\ab\Bigg(x)`, `\ab\biggg(x)`, `\ab\Biggg(x)`; `\ab\Big[x]^2` | ≡ `\bigl(x\bigr)`; `\bigl[x\bigr]^2` | R2 |
| A9 | `\ab*(\color{red}x)y` and `\ab\big(\color{red}x)y` | Runs in order `(` `x` `)` `y`; only `x` and `)` carry `w:color` `FF0000` | R2 |
| A10 | For each of the six commands with its pair: `\pab{x}`, `\pab x` | ≡ `\left( x \right)` (with that command's pair) | R3 |
| A11 | For each of the six: `\pab*{x}`; `\pab[big]{x}`; `\pab [Big] {x}`; `\pab*[big]{x}` | ≡ `(x)`; `\bigl(x\bigr)`; `\bigl(x\bigr)`; `(x)` (with that command's pair) | R3 |
| A12 | `\pab*{\color{red}x}y`; `\pab[big]{\color{red}x}y`; `\pab{\color{red}x}y` | ≡ `(\color{red}x)y`; `\bigl(\color{red}x\bigr)y`; `\left(\color{red}x\right)y` | R3 |
| A12b | `\ab*(\sum x)y`; `\ab\big(\sin x)y`; `\pab*{\sum x}y`; `\pab[big]{\sum x}y` | ≡ `({\sum x})y`; `\bigl({\sin x}\bigr)y`; `({\sum x})y`; `\bigl({\sum x}\bigr)y` (operand ends at the closing delimiter) | R2, R3 |
| A13 | Macros `\newcommand\p[1]{\ab(#1)}`, source `\p{x}`; `ConvertApproximately` on `\ab(x)` | ≡ `\left(x\right)`; paragraph ≡ strict conversion, no approximations | R1 |
| A14 | `\ab(x` | `UnclosedDelimiter`, position 3, detail `)` | R5 |
| A15 | `a+\ab<x`; `\ab\{x`; `\ab\langle x`; `\ab|x` | `UnclosedDelimiter`; positions 5, 3, 3, 3; details `>`, `\}`, `\rangle`, `|` | R5 |
| A16 | `{\ab(x})`; `\ab(f(x)`; `\ab*(x`; `\ab\big(x` | `UnclosedDelimiter`; positions 4, 3, 4, 7; detail `)` | R5 |
| A17 | Macros `\newcommand\p{\ab(x}`, source `a+\p` | `UnclosedDelimiter`, position 2 | R5 |
| A18 | `\ab x)`; `\ab*x`; `\ab\big x`; `\ab\foo(x)` | `InvalidDelimiter`; positions 4, 4, 8, 3 | R5 |
| A19 | `\ab`; `{\ab}` | `MissingArgument`, detail `\ab`; positions 3, 4 | R5 |
| A20 | `\pab`; `\pab[huge]{x}`; `\pab[big` | `MissingArgument` detail `\pab`; `UnsupportedCommand` detail `\pab[huge]` position 0; `UnclosedOptionalArgument` detail `\pab` position 4 | R5 |
| A21 | `LatexMacros.Parse` of `\newcommand{\X}{y}` for each of the seven names | `InvalidMacroDefinition` at 0 | R6 |
| A22 | `\renewcommand{\ab}{y}` then `\ab`; same for `\pab` | ≡ `y` | R6 |
| A23 | Word, manual: in a document, convert `$\ab(\frac{a}{b})$`, `$\ab*(\frac{a}{b})$`, `$\pab{\frac{a}{b}}$` | First and third: parentheses grow to the fraction (same as `$\left(\frac{a}{b}\right)$`); second: normal-size parentheses | R1–R3 |
| A24 | Word, manual: convert `$\ab(x$` (Japanese UI and, if available, English UI) | Message 「開き括弧に対応する ) がありません。」 / "The opening delimiter has no matching )." with the marker at `(`; document unchanged | R5 |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it. A23–A24 are checked by the human in Word.

## 9. Open questions

- (none)
