# \boxed, \cancel and \not

- Status: Approved
- Task ID: 20261210-boxed-cancel-not
- Branch: agents/boxed-cancel-not (based on agents/amssymb-symbols, which is not merged yet)

---

## 1. Objective

Support `\boxed` (amsmath), `\cancel` / `\bcancel` / `\xcancel` (cancel package) and `\not`, each only where Word can
show the exact result. Rendering was checked before writing this spec (Claude's own Word instance, 2026-12-10):

- `m:borderBox` with an empty `m:borderBoxPr` draws a box; with all four `hide*` set and `strikeBLTR` /
  `strikeTLBR` it draws only the diagonal strokes, also across a fraction. Word kept the XML unchanged.
- U+0338 COMBINING LONG SOLIDUS OVERLAY is **not** overlaid by Word: it appears as a separate slash after the
  character (`⩽̸` shows as "⩽ /"). So `\not` is supported only where Unicode has a precomposed negated character.

## 2. Requirements

- R1: `\boxed{…}` converts to a boxed expression.
- R2: `\cancel{…}`, `\bcancel{…}`, `\xcancel{…}` convert to the expression with `/`, `\` or both strokes.
- R3: `\not` followed by a symbol converts to the precomposed negated character when one exists, and is a relation.
- R4: `\not` that cannot be shown exactly is an error, not an approximation.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

- `\boxed` takes one argument (as other one-argument commands: a braced group or a single token, via the existing
  argument rules). Output: `<m:borderBox><m:borderBoxPr/><m:e>…</m:e></m:borderBox>` (an empty `m:borderBoxPr` or
  none at all is fine; no `hide*` / `strike*` children).
- `\cancel`, `\bcancel`, `\xcancel` take one argument the same way. Output: `m:borderBox` whose `m:borderBoxPr`
  contains `hideTop`, `hideBot`, `hideLeft`, `hideRight` (all `m:val="1"`) and:
  - `\cancel`: `strikeBLTR` (`/`)
  - `\bcancel`: `strikeTLBR` (`\`)
  - `\xcancel`: `strikeBLTR` and `strikeTLBR`
- Missing argument (end of input, `}`, `&`, …, as for other commands) → `MissingArgument` with Detail = the command.
- `\not X`, where X is the next token after optional whitespace:
  - X must be a single character typed directly (e.g. `=`, `<`, `∈`) or a command in `LatexSymbols.Characters`
    (e.g. `\in`, `\leq`, `\subseteq`, `\exists`). Its character is c.
  - The result is the Unicode canonical composition (NFC) of c followed by U+0338. If that is a single character,
    the output is one run with that character (e.g. `\not=` → ≠ U+2260, `\not\in` → ∉ U+2209, `\not\subseteq` →
    ⊈ U+2288, `\not\exists` → ∄ U+2204, `\not\Rightarrow` → ⇏ U+21CF).
  - Otherwise (no precomposed character: `\not\leqslant`, `\not a`), or when X is a group, another kind of command
    (`\not\frac`), or a script → `UnsupportedCommand` at the position of `\not`, Detail = `\not` followed by X's
    source text (`\not\leqslant`, `\not a`, `\not{`, `\not\frac`).
  - Nothing after `\not` (end of input, `}`) → `MissingArgument`, Detail `\not`.
  - `\not` ends the operand of a large operator like other relations (add `not` to `LatexSymbols.Relations`).
- The amssymb negations that need U+0338 (`\nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq
  \nsupseteqq`) stay unsupported (spec 20261210-amssymb-symbols), for the rendering reason above.
- Macros: `boxed`, `cancel`, `bcancel`, `xcancel`, `not` become known names (`\newcommand` of them is rejected).

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: new cases in the command switch of `Primary` and small helper methods.
- `CorrectEqn.Core/LatexSymbols.cs`: `not` in `Relations`.

## 4. Constraints

- Compatibility: net472, LangVersion 14. No public API change.
- Dependencies: none added. Use `string.Normalize(NormalizationForm.FormC)` for the composition.
- Do not modify: `LatexMacros.cs`, the add-in project, existing tests (new tests may be added).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes;
  methods stay short and at one level of abstraction (follow the existing helpers such as `Fraction`, `Radical`).
- Design rules (docs/DEVELOPMENT.md): write U+0338 as an escape with its Unicode name in a comment. Core references
  no Office assemblies.
- Docs: `README.md` / `README.ja.md`: add `\boxed`, `\cancel \bcancel \xcancel` and `\not` (with "only where a
  negated character exists, e.g. `\not=` `\not\in` `\not\subseteq`; others such as `\not\leqslant` are rejected
  because Word cannot overlay the slash") to the Supported table; remove `\boxed`, `\cancel`, `\not` from "Not
  supported"; add the U+0338 reason to the line about the unsupported amssymb negations.

## 5. Non-goals

- `\cancelto`, `\sout`, `\fbox`, `\bbox`, `\colorbox`, other `cancel` package options.
- Approximating `\not` with U+0338 or with a struck `m:borderBox`.
- Making the eight amssymb negations available.

## 6. Implementation freedom

- Helper names and split; test structure.
- How X's source text is cut for the Detail.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\boxed{x+y}`, `\boxed x` | one `m:borderBox`, no `hide*`/`strike*` in its properties, `m:e` text `x+y` / `x` | R1 | Automated |
| A2 | `\cancel{x}`, `\bcancel{x}`, `\xcancel{x}` | `m:borderBox` with the four `hide*` = 1 and exactly the strikes of 3.2 | R2 | Automated |
| A3 | `\cancel{\frac{a}{b}}`, `a+\boxed{\sqrt{x}}+b` | struck/boxed content contains the `m:f` / `m:rad`; the runs before/after stay outside | R1, R2 | Automated |
| A4 | `\boxed` alone, `{\xcancel}` | `MissingArgument`, Detail the command | 3.2 | Automated |
| A5 | `\not=`, `\not<`, `\not>`, `\not\in`, `\not\ni`, `\not\subset`, `\not\supset`, `\not\subseteq`, `\not\supseteq`, `\not\equiv`, `\not\sim`, `\not\simeq`, `\not\approx`, `\not\cong`, `\not\mid`, `\not\parallel`, `\not\leq`, `\not\geq`, `\not\exists`, `\not\rightarrow`, `\not\leftarrow`, `\not\Rightarrow`, `\not\Leftarrow`, `\not\Leftrightarrow`, `\not\leftrightarrow`, `\not ∈`, `\not \in` | one run each: ≠ ≮ ≯ ∉ ∌ ⊄ ⊅ ⊈ ⊉ ≢ ≁ ≄ ≉ ≇ ∤ ∦ ≰ ≱ ∄ ↛ ↚ ⇏ ⇍ ⇎ ↮ ∉ ∉ | R3 | Automated |
| A6 | `a\not=b` | three runs `a`, `≠`, `b` (same XML as `a\neq b`) | R3 | Automated |
| A7 | `\sum_i a_i \not= b` | operand of `m:nary` is `a_i` only; `≠` and `b` follow | R3 | Automated |
| A8 | `x\not\leqslant y`, `\not a`, `\not{=}`, `\not\frac12` | `UnsupportedCommand` at position of `\not` (1 / 0 / 0 / 0), Detail `\not\leqslant` / `\not a` / `\not{` / `\not\frac` | R4 | Automated |
| A9 | `\not`, `{\not}` | `MissingArgument`, Detail `\not` | R4 | Automated |
| A10 | `LatexMacros.Parse` of `\newcommand{\boxed}{x}`, `\newcommand{\not}{x}` | `InvalidMacroDefinition` | 3.2 | Automated |
| A11 | Escape | `grep` finds the U+0338 escape (backslash, `u0338`) in `LatexParser.cs` or `LatexSymbols.cs` | 4 | Claude (bytes) |
| A12 | In Word: `$\boxed{E=mc^2}$`, `$\cancel{x}+\bcancel{y}+\xcancel{\frac{a}{b}}$`, `$a\not=b,\ x\not\in A$` | box; `/`, `\`, `×` strokes; ≠ and ∉ | R1–R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A11 by Claude, A12 by hand.

## Amendment (2026-12-10, approved by the human)

- A5 no longer includes `\not\prec` and `\not\succ`: `\prec` and `\succ` are not supported symbols, so by
  3.2 `\not\prec` is `UnsupportedCommand` (the original A5 contradicted 3.2). Missing base LaTeX symbols are a
  separate task.

## 9. Open questions

- (none)
