# Support \mathstrut, and \leftroot / \uproot by approximation

- Status: Approved
- Task ID: 20261227-strut-root-position
- Branch: agents/strut-root-position

---

## 1. Objective

The phantom commands (`\phantom`, `\hphantom`, `\vphantom`, `\smash`, `\mathrlap`) are supported, but `\mathstrut`,
the usual way to give items the height of a parenthesis (`\sqrt{\mathstrut a}+\sqrt{\mathstrut b}`), is an
unsupported command. amsmath's `\leftroot` and `\uproot`, which move the degree of `\sqrt[…]`, are unsupported too.

Current behaviour (main 4cab1a2, Release Core, 2026-12-27): `\mathstrut x` → UnsupportedCommand `\mathstrut` at 0;
`\sqrt[\leftroot{-2}\uproot{2} 3]{x}` → UnsupportedCommand `\leftroot` at 6; `\sqrt[\uproot{2} 3]{x}` →
UnsupportedCommand `\uproot` at 6; `\leftroot{2}` → UnsupportedCommand `\leftroot` at 0. `\vphantom{(} x`,
`\sqrt[3]{x}`, `\smash{x}` convert.

In LaTeX `\mathstrut` is `\vphantom(`: it converts exactly as `{\vphantom{(}}`. Word's radical (`m:rad`) has no
property to move its degree (`m:radPr` has only `m:degHide`), so `\leftroot` / `\uproot` cannot be shown; they are
dropped by approximate conversion and listed, as other dropped options are.

## 2. Requirements

- R1: `\mathstrut` converts strictly, to the same OMML as `{\vphantom{(}}` at the same place.
- R2: Inside the degree of `\sqrt[…]{…}`, `\leftroot{n}` and `\uproot{n}` are rejected by strict conversion as today,
  and dropped by approximate conversion, each command listed once.
- R3: Everywhere else, `\leftroot` and `\uproot` stay errors in both modes, as today.
- R4: Nothing else changes.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None.

### 3.2 Behavioral contract

**`\mathstrut`.**
- Takes no argument. Read as the group `{\vphantom{(}}`: the result, in every place a command can stand (in a
  sequence, as a script, as an argument of `\frac` / `\sqrt`, inside `\left…\right`, before `^` / `_`), is the OMML
  of the same text with `\mathstrut` written `{\vphantom{(}}`.
- Prototype (2026-12-27, a user macro `\newcommand\mystrut{{\vphantom{(}}}` against the explicit spelling, main
  4cab1a2): `x^\mystrut` = `x^{\vphantom{(}}`; `\frac\mystrut x` = `\frac{\vphantom{(}}{x}`; `\sqrt\mystrut` =
  `\sqrt{\vphantom{(}}`; `a\mystrut b` = `a\vphantom{(}b`; `\mystrut` = `\vphantom{(}`; `\left(\mystrut x\right)` =
  `\left(\vphantom{(}x\right)`; `\sum\mystrut_i` = `\sum{\vphantom{(}}_i`; `\mystrut^2` = `{\vphantom{(}}^2`. A group
  around `\vphantom{(}` changes nothing (`a\vphantom{(}b` = `a{\vphantom{(}}b`, also after `1`, before `2`, after
  `\sin`, before `+`, in `x^{…}`, `\sqrt{…}`, `\left(…\right)`).
- It becomes a built-in name for the macro file, by the existing rule (`LatexMacros.IsBuiltIn` asks the parser:
  "newly supported commands automatically become known names"). So `\newcommand\mathstrut{…}` in `macros.tex`,
  accepted today (probe 2026-12-27: `\newcommand\mathstrut{x}` parses and `\alpha\mathstrut` converts to `αx`),
  becomes InvalidMacroDefinition, as `\newcommand\vphantom{x}` is today and as in LaTeX; `\renewcommand\mathstrut{…}`
  is accepted and wins, as for other built-in names (`\renewcommand\alpha{x}` parses today). The release notes
  mention it. `\leftroot` / `\uproot` alone still fail with UnsupportedCommand, so they stay definable.
- The editor's completion (20261225-editor-completion) offers `mathstrut` (its vocabulary reads Core's literals).

**`\leftroot` / `\uproot`.**
- "In a degree" means while the optional argument of `\sqrt` is being read, at any group depth inside it.
- Argument: one braced group whose content, after trimming spaces, is an optional `+` or `-` followed by one or more
  ASCII digits (`{-2}`, `{ 3 }`), or a single ASCII digit without braces after optional spaces, as TeX reads an undelimited argument (`\uproot2`;
  `\uproot 3` takes `3`). Anything else (no
  argument, `{a}`, `{1.5}`) is an error as today (UnsupportedCommand, detail `\leftroot` / `\uproot`, at the
  command), in both modes.
- Strict conversion, in a degree: UnsupportedCommand with detail `\leftroot` / `\uproot` at the command's position
  (today's error, unchanged).
- Approximate conversion, in a degree: the command and its argument are dropped; the entry
  `(position, @"\leftroot")` / `(position, @"\uproot")` is added to the parser's approximations. With the existing
  description rules the dialog line reads `\leftroot{…} → （削除）` / `\uproot{…} → （削除）` (English
  `(removed)`), each command once, in order of first position.
- The rest of the degree converts as without the command: `\sqrt[\leftroot{-2}\uproot{2} 3]{x}` gives the paragraph
  of `\sqrt[3]{x}`; a degree that becomes empty gives the paragraph of `\sqrt[]{x}` (today: `m:degHide` 0 with an
  empty `m:deg`, prototype 2026-12-27).
- Outside a degree, in both modes: UnsupportedCommand with that detail at the command, as today.

### 3.3 Structure

- `CorrectEqn.Core/Parsing/` (dispatch of `mathstrut`; degree flag and the two commands in the radical's optional
  argument), `CorrectEqn.Core/Latex/LatexSymbols.cs` only if the implementation needs a table entry.
- Tests: `CorrectEqn.Core.Tests/Conversion/` (new file or the existing phantom / radical tests).
- Documentation, `docs/LATEX-REFERENCE.md`:
  - "Phantoms" row: add `\mathstrut`; after the `\smash` paragraph: "`\mathstrut` is `\vphantom{(}`."
  - "Roots" row: `\sqrt{x}`, `\sqrt[n]{x}` (`\leftroot` and `\uproot` in the degree need approximate conversion).
  - "Approximate conversion" section, after the `\sfrac` options paragraph: "`\leftroot{n}` and `\uproot{n}` in the
    degree of `\sqrt[…]` are rejected in strict conversion; Word cannot move a root's degree, so approximate
    conversion drops them and lists each command once."
  - `docs/LATEX-REFERENCE.ja.md`: the same three places, in Japanese:
    「`\mathstrut` は `\vphantom{(}` と同じです。」、ルートの行「（次数の中の `\leftroot`・`\uproot` は近似変換が必要です）」、
    「`\sqrt[…]` の次数の中の `\leftroot{n}`・`\uproot{n}` は厳密な変換ではエラーになります。Word では次数の位置を動かせない
    ため、近似変換ではこれらを削除し、コマンドごとに 1 回表示します。」

## 4. Constraints

- Compatibility: Core net472 BCL only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge in Core; approximations are listed in the dialog; strict
  errors keep kind, position and detail.
- Existing tests whose expectations change (the completion vocabulary of 20261225-editor-completion gains
  `mathstrut`; prototype 2026-12-27, `LatexVocabulary.Build` with `\mathstrut` known through a macro standing in for
  the built-in: 601 commands, `\math` gives 17 names, `mathstrut` between `mathsterling` and `mathtt`, the first 8
  unchanged; `leftroot` and `uproot` are not added, their probes fail outside a degree):
  - `LatexCompletionTests` V1 (`OffersStrictNamesInOrdinalOrder`): 600 → 601 commands;
  - `LatexCompletionTests` C6 (`OffersAllMatchesInOrder`): 16 → 17 names (its first-8 list unchanged).
  No other test or check uses these commands or fixes these counts (grep 2026-12-27 of the Core tests and
  `tools/checks`; the suggestion and correction tests use no name one edit from `mathstrut`).
- Compatibility note: a `macros.tex` with `\newcommand\mathstrut` becomes invalid (3.2); listed in the release notes.
- `Compare-ConversionOutputs.ps1 -Readers` against main: no differing case.

## 5. Non-goals

- Showing the degree moved (no OMML for it); `\leftroot` / `\uproot` outside `\sqrt`.
- The reverse writer (equation → LaTeX): an equation converted from `\mathstrut` is written back as `\vphantom{(}`.
- Other struts (`\strut`, `\smash` variants already supported).

## 6. Implementation freedom

- How `\mathstrut` is produced (a parser dispatch or an internal expansion), as long as R1 holds; the degree flag's
  shape.

## 7. Acceptance criteria

Core (xUnit). "Same OMML" compares `OmmlConverter.Convert` (or `ConvertApproximately(...).Paragraph`) outputs as
strings.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| S1 | each left side of the 3.2 prototype list with `\mystrut` written `\mathstrut`, inline and display | same OMML as its right side | R1 | Automated |
| S2 | `\sqrt{\mathstrut a}+\sqrt{\mathstrut b}` | same OMML as `\sqrt{{\vphantom{(}}a}+\sqrt{{\vphantom{(}}b}`; strict | R1 | Automated |
| S3 | `EquationSource.Read` of `\mathstrut x` | `Kind == Equation` | R1 | Automated |
| R1a | strict `\sqrt[\leftroot{-2}\uproot{2} 3]{x}` | UnsupportedCommand, detail `\leftroot`, position 6 (today's) | R2 | Automated |
| R1b | approximate, same input | paragraph = that of `\sqrt[3]{x}`; approximations, in order: (`\leftroot`, `\leftroot{…}`, ``), (`\uproot`, `\uproot{…}`, ``) | R2 | Automated |
| R1c | approximate `\sqrt[\uproot2 3]{x}`; `\sqrt[{\uproot{+1}3}]{x}` | paragraph = that of `\sqrt[3]{x}` and of `\sqrt[{3}]{x}`; one `\uproot` entry each | R2 | Automated |
| R1d | approximate `\sqrt[\leftroot{1}]{x}` | paragraph = that of `\sqrt[]{x}`; one `\leftroot` entry | R2 | Automated |
| R1e | approximate `\sqrt[\uproot{1}\uproot{2}3]{x}` | one `\uproot` entry | R2 | Automated |
| R1f | approximate `\sqrt[\uproot{a}3]{x}`, `\sqrt[\uproot{1.5}3]{x}`, `\sqrt[\uproot]{x}` | UnsupportedCommand, detail `\uproot`, position 6 | R2 | Automated |
| R1g | strict and approximate `\leftroot{2}`; `x\uproot{2}`; `\sqrt{\uproot{2}x}` | UnsupportedCommand with that detail at the command, both modes | R3 | Automated |
| R1i | approximate `\sqrt[\uproot 3]{x}` | paragraph = that of `\sqrt[]{x}` (the `3` is the argument); one `\uproot` entry | R2 | Automated |
| V6 | `LatexVocabulary.Build(LatexMacros.Empty)` | contains `mathstrut`; does not contain `leftroot` or `uproot` | R1, R3 | Automated |
| D1 | `LatexMacros.Parse(@"\newcommand\mathstrut{x}")`; `Parse(@"\renewcommand\mathstrut{x}")`; `Parse(@"\newcommand\uproot{x}")` | InvalidMacroDefinition; parses; parses | 3.2 | Automated |
| R1h | `EquationSource.Read` of `\sqrt[\uproot{2}3]{x}` | `Kind == Approximable` | R2 | Automated |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | no differing case | R4 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `$\sqrt[\leftroot{-2}\uproot{2}3]{x}+\sqrt{\mathstrut a}$` in the document. Select it with Ctrl+A. On the Insert tab click 「LaTeX」→「数式」. | A question box: 「このままでは変換できませんが、次のように置き換えると変換できます。」, a blank line, `\leftroot{…} → （削除）`, `\uproot{…} → （削除）`, then 「置き換えて変換しますか？」. Click 「はい」: the document holds one equation: a cube root of x (degree 3) plus a square root of a. | R1, R2 | Manual |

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

No Word check: only Core changes, and the OMML produced is the existing phantom and radical output. M1 by the human.

## 9. Open questions

- (none)
