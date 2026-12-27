# Support the mathcomp symbols

- Status: Approved
- Task ID: 20261227-mathcomp
- Branch: agents/mathcomp

---

## 1. Objective

The `mathcomp` package gives math mode the text-font symbols of `textcomp`: `\tcohm`, `\tcmu`, `\tcperthousand`,
`\tcpertenthousand`, `\tccelsius` (also `\tccentigrade`), `\tcdegree`, and the alphabet `\tcdigitoldstyle` (TeX Live
2024 `mathcomp.sty` v0.1f; it also redefines `\dagger` and `\ddagger` as binary operators, which they already are
here). Today every one of them is an unsupported command (`\tcohm` → UnsupportedCommand at 0; main 63fb284,
2026-12-27). Word keeps all six characters as they are (`docs/WORD-BEHAVIOR.md`, "Text-font symbols in equations
(mathcomp)").

## 2. Requirements

- R1: The seven symbol commands convert strictly, each to the same OMML as a fixed spelling with characters.
- R2: `\tcdigitoldstyle{…}` is rejected by strict conversion as today and converted as `\mathrm{…}` by approximate
  conversion, listed in the dialog.
- R3: Equations read back to LaTeX (the editor, `OmmlLatexWriter`) are written exactly as today.
- R4: Nothing else changes.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None.

### 3.2 Behavioral contract

Notation: in this spec `<U+XXXX>` stands for that one character (`\mathrm{<U+2126>}` is `\mathrm{` U+2126 `}`).
The symbols have look-alikes (U+2126 / U+03A9, U+00B5 / U+03BC, U+00B0 / U+00BA / U+02DA), so the tests write every one
of them as a C# escape (`"\u2126"`), never as the character, in inputs and in expected values; `LatexSymbols` does the
same (its rule for look-alikes).

**Symbols.** Each command takes no argument and gives, in every place, the OMML of the same text with the command
written as its spelling:

| Command | Spelling | Character |
|---|---|---|
| `\tcohm` | `\mathrm{<U+2126>}` | U+2126 OHM SIGN, upright (`m:sty p`) |
| `\tcmu` | `\mathrm{<U+00B5>}` | U+00B5 MICRO SIGN, upright (`m:sty p`) |
| `\tcperthousand` | `<U+2030>` | U+2030 |
| `\tcpertenthousand` | `<U+2031>` | U+2031 |
| `\tccelsius`, `\tccentigrade` | `<U+2103>` | U+2103 |
| `\tcdegree` | `<U+00B0>` | U+00B0 |

- They are ordinary symbols (class Ord): number runs, scripts and operands treat them as they treat the spelling.
  Prototype (2026-12-27, `probes/result-same-output.txt`, main 63fb284): an existing table symbol (`\mathsterling`)
  gives the same OMML as its character typed directly (`<U+00A3>`), and an upright table letter (`\Omega`) the same as
  `\mathrm{\Omega}`, in 19 places in both modes (`X`, `5X`, `X5`, `5X3`, `5.2X`, `-5X`, `aX`, `X^2`, `x^X`, `5X^2`,
  `\frac{5X}{2}`, `\sqrt{X}`, `5\,X`, `(5X)`, `X_i`, `\sum X`, `5X+1`, `\left(5X\right)`, `5\times X`): 76 of 76 same.
  The new commands follow the same two paths.
- A space after the command is skipped, as after other control words (`5\tcdegree C` = `5<U+00B0>C`).
- They become built-in names for the macro file by the existing rule (`\newcommand\tcohm` becomes
  InvalidMacroDefinition, `\renewcommand` is accepted), and names for the editor's completion (prototype,
  `probes/result-vocabulary.txt`: 601 → 608 commands; `\tc` lists `tccelsius tccentigrade tcdegree tcmu tcohm
  tcpertenthousand tcperthousand`; `\math` unchanged at 17 names).

**`\tcdigitoldstyle`.**
- Strict conversion: UnsupportedCommand, detail `\tcdigitoldstyle`, at the command (today's error, unchanged).
- Approximate conversion: a macro-based approximation in `LatexApproximations`, like `\pmb`:
  `(new Approximation(@"\tcdigitoldstyle", @"\tcdigitoldstyle{x}", @"\mathrm{x}"), @"[1]{\mathrm{#1}}")`. The dialog
  line reads `\tcdigitoldstyle{x} → \mathrm{x}`; the result is the OMML of the text with `\mathrm{…}` in its place.
- It is not a completion name (approximation-only names are not offered, 20261225-editor-completion).

**Reading back (R3).** `OmmlLatexWriter` writes these characters as it does today: U+2030, U+2031, U+2103, U+00B0 and a
plain U+2126 / U+00B5 as the characters; an upright U+2126 / U+00B5 as `\mathrm{<U+2126>}` / `\mathrm{<U+00B5>}` (Word probe,
WORD-BEHAVIOR.md: `R=5\,\mathrm{k<U+2126>}` reads back unchanged). It never writes the new commands: they need the
`mathcomp` package in LaTeX, while the characters do not. Reconverting the written text gives the same OMML (the
spellings above), so editing an equation is not affected.

### 3.3 Structure

- `CorrectEqn.Core/Latex/LatexSymbols.cs` (or a table next to it), `CorrectEqn.Core/Parsing/` (dispatch and `m:sty p`
  for the two letters), `CorrectEqn.Core/Latex/LatexApproximations.cs` (one entry).
- The reverse table of `OmmlLatexWriter` (`Reverse(LatexSymbols.Characters)`) must not gain the new commands (3.2).
- Tests in `CorrectEqn.Core.Tests/Conversion/` (new file).
- `docs/LATEX-REFERENCE.md`:
  - "Other symbols" row: after `\mathellipsis`, add `\tcohm \tcmu \tcperthousand \tcpertenthousand \tccelsius
    \tccentigrade \tcdegree`.
  - After the paragraph "`\mathstrut` is `\vphantom{(}`.": "The `mathcomp` symbols `\tcohm` and `\tcmu` are the upright
    ohm sign (U+2126) and micro sign (U+00B5), and `\tcperthousand`, `\tcpertenthousand`, `\tccelsius`
    (`\tccentigrade`) and `\tcdegree` are the per mille sign (U+2030), the per ten thousand sign (U+2031), the degree
    Celsius sign (U+2103) and the degree sign (U+00B0). An equation read back into LaTeX shows these characters, not the
    commands (the ohm and micro signs inside `\mathrm{…}`)."
  - "Approximate conversion" list item (`\pmb{x}` → …): add "; `\tcdigitoldstyle{x}` → `\mathrm{x}`" after
    `\mathclose{x}` → `x`.
- `docs/LATEX-REFERENCE.ja.md`, same places: the row as above; 「`mathcomp` の記号 `\tcohm` と `\tcmu` は立体のオーム記号（U+2126）と
  マイクロ記号（U+00B5）、`\tcperthousand`・`\tcpertenthousand`・`\tccelsius`（`\tccentigrade`）・`\tcdegree` は
  パーミル記号（U+2030）・パーミリアド記号（U+2031）・セルシウス度記号（U+2103）・度記号（U+00B0）です。数式を LaTeX に
  戻したときは、コマンドではなくこれらの文字になります（オーム記号とマイクロ記号は `\mathrm{…}` の中）。」; the list item
  gains 「; `\tcdigitoldstyle{x}` → `\mathrm{x}`」 at the same place.

## 4. Constraints

- Compatibility: Core net472 BCL only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments. In `LatexSymbols`, characters that cannot
  be told apart by eye (U+2126 vs U+03A9, U+00B5 vs U+03BC) are written as escapes (the file's rule).
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge in Core; approximations listed in the dialog; strict errors keep
  kind, position and detail.
- Existing tests whose expectations change (prototype `probes/vocabulary.ps1`; no other test or check uses these
  names, grep 2026-12-27):
  - `LatexCompletionTests` V1 (`OffersStrictNamesInOrdinalOrder`): 601 → 608 commands.
- `Compare-ConversionOutputs.ps1 -Readers` against main: no differing case (R3, R4).

## 5. Non-goals

- `textcomp`'s text-mode commands (`\textohm`, `\textmu`, `\textdegree` …) and `\text{…}` content.
- Old-style digit glyphs (no Unicode characters for them).
- Writing the new commands in read-back LaTeX.

## 6. Implementation freedom

- Where the seven entries live and how the reverse writer is kept from mapping them (a separate table, or an
  exclusion), as long as 3.2 holds.

## 7. Acceptance criteria

Core (xUnit). "Same OMML" compares the outputs as strings.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| T1 | for each command of the 3.2 table and each of the 19 places of the prototype with `X` replaced by `\cmd ` (command and a space) and by the spelling, inline and display | same OMML | R1 | Automated |
| T2 | `\tcohm`, `\tcmu` alone | one run, text U+2126 / U+00B5, `m:sty` `p` | R1 | Automated |
| T3 | `\tcperthousand`, `\tcpertenthousand`, `\tccelsius`, `\tccentigrade`, `\tcdegree` alone | one run with U+2030 / U+2031 / U+2103 / U+2103 / U+00B0, no `m:sty` | R1 | Automated |
| T4 | `5\tcdegree C` | same OMML as `5<U+00B0>C` | R1 | Automated |
| T5 | `EquationSource.Read` of each of the seven commands | `Kind == Equation` | R1 | Automated |
| T6 | strict `\tcdigitoldstyle{12}`; `x+\tcdigitoldstyle{3}` | UnsupportedCommand, detail `\tcdigitoldstyle`, at 0; at 2 | R2 | Automated |
| T7 | approximate `\tcdigitoldstyle{12}`; `x+\tcdigitoldstyle 3` | paragraph = that of `\mathrm{12}`; of `x+\mathrm{3}`; one approximation (`\tcdigitoldstyle`, `\tcdigitoldstyle{x}`, `\mathrm{x}`) | R2 | Automated |
| T8 | `OmmlLatexWriter.Write` of the converted `\tcohm`, `\tcmu`, `5\tcperthousand`, `5\tcpertenthousand`, `20\tccelsius`, `90\tcdegree`, inline | `\mathrm{<U+2126>}` (U+2126), `\mathrm{<U+00B5>}` (U+00B5), `5<U+2030>`, `5<U+2031>`, `20<U+2103>`, `90<U+00B0>`; each written text converts to the same OMML | R3 | Automated |
| T9 | `LatexMacros.Parse(@"\newcommand\tcohm{x}")`; `Parse(@"\renewcommand\tcohm{x}")` | InvalidMacroDefinition; parses | 3.2 | Automated |
| T10 | `LatexVocabulary.Build(LatexMacros.Empty)` | contains the seven names; does not contain `tcdigitoldstyle` | 3.2 | Automated |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | no differing case | R3, R4 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `$R=5\,\mathrm{k}\tcohm,\ 20\tccelsius,\ 5\tcperthousand,\ 1\,\tcmu\mathrm{m},\ 90\tcdegree$` in the document. Select it with Ctrl+A. On the Insert tab click 「LaTeX」→「数式」. | No message box. The document holds one equation. Its symbols are, from left to right, after `R=5 k` the ohm sign, after `20` the degree Celsius sign, after `5` the per mille sign, after `1` the micro sign followed by `m`, after `90` the degree sign. The ohm sign and the micro sign are upright (not slanted). | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/base/CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No Word check: Word keeps the characters (WORD-BEHAVIOR.md), and the OMML is the existing run output. M1 by the human.

## 9. Open questions

- (none)
