# Thin space after punctuation (`,` `;`) as in LaTeX

- Status: Approved
- Task ID: 20261213-punct-spacing
- Branch: agents/punct-spacing

---

## 1. Objective

In LaTeX, `,` and `;` are punctuation atoms (`\mathpunct`, fontmath.ltx lines 152 and 156): in display and text style a
thin space follows them when another atom follows in the same math list, and none follows in script styles.
`{,}` is an ordinary atom and gets no space (the usual decimal comma). Word adds no space after `,` or `;` in OMML
(probe 2026-12-13, see 3.3), so today `f(x,y)` and `1,5` look like LaTeX's `f(x{,}y)` and `1{,}5`.
Success: the converter writes LaTeX's thin space after punctuation, so `f(x,y)` looks like LaTeX and `1{,}5` stays tight.

## 2. Requirements

- R1: A punctuation atom in display or text style is followed by an automatic thin space when an atom follows it in
  the same list.
- R2: No automatic space in script or scriptscript style, and none at the end of a list.
- R3: Anything that is not a punctuation atom (`{,}`, `\mathrm{,}`, `\textcolor{red}{,}`, text) gets no automatic space.
- R4: Explicit spacing commands keep their current output and do not replace the automatic space.
- R5: The README (EN and JA) states the implemented rule and its scope (it reproduces only LaTeX's space after
  punctuation, not LaTeX's class-based spacing in general); docs/WORD-BEHAVIOR.md records the Word findings.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

Terms:

- **Punctuation atom**: an atom (as read by the parser's `Atom()`, including scripts attached to it, e.g. `,^2`) whose
  nucleus is the source character `,` or `;`. The commands `\,` and `\;` are spacing commands, not punctuation.
  Macro expansion counts: with `\newcommand\sep{,}`, `\sep` is a punctuation atom; with `\newcommand\dec{{,}}` it is not.
  `\cdotp` is **not** included (see 5. Non-goals).
- **List**: one call of the parser's sequence loop (`SequenceContent`): the whole input, a group `{…}` or argument,
  an optional argument `[…]`, a matrix/array/alignment cell, a row, a `\left…\middle…\right` segment, an `\ab` /
  `\pab`… body, and a large operator's operand. The list ends where that loop stops (its stop condition, `&` in an
  alignment row, end of input).
- **Non-atom items**: `\, \: \; \! \quad \qquad \thinspace \medspace \thickspace \negthinspace \negmedspace
  \negthickspace \nobreakspace \enspace`, backslash + space, `~`, `\label{…}`, `\color{…}` / `\color[…]{…}`,
  `\tag…` / `\notag` / `\nonumber`, and the style switches `\displaystyle \textstyle \scriptstyle \scriptscriptstyle`.
  Everything else the parser reads in a list is an **atom** (including `{}`, `\phantom{…}`, `\text{…}`, delimiters).

Rule:

- After a punctuation atom P, skip the non-atom items that follow it in the same list. If an atom follows, and the
  style in effect **at P** is D or T, an automatic space is emitted. Otherwise (the list ends first, or the style at P is
  S or SS) nothing is emitted.
- The automatic space is an `m:r` whose `m:t` is U+2009 THIN SPACE, placed **immediately after P's output** in the same
  list, before any output of the skipped non-atom items. It is formatted exactly as an explicit `\,` written at that
  place would be (color in effect at P, enclosing font command, size box of an active style scope).
  Consequently, for every input in 7. Acceptance criteria marked "equivalence", replacing a punctuation atom `,` by
  `{,}\,` (or `;` by `{;}\,`) gives deep-equal OMML when the rule emits a space.
- Explicit spacing commands are independent: `a,\,b` gives the automatic space and then the explicit one
  (`[a][,][U+2009][U+2009][b]`); `\!` stays ignored, so `a,\!b` also keeps the automatic space.
- The decision uses the style at P only: in display math `a,\scriptstyle b` gets the space (in the D list, before the
  script-size box), and `\scriptstyle a,\textstyle b` does not.
- Strict and approximate conversion produce the same output; the automatic space adds no approximation entry.
- Exceptions / null / threading / ownership / async: unchanged (no new error paths).

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`, `LatexParser` (`SequenceContent` and helpers). No other code file changes.
- Relationship to existing code: the number-run merging in `AppendSequence` is unaffected (the comma run is not a
  number run, so `1,5` stays `[1][,][U+2009][5]`; `1{.}5` still merges to `[1.5]`). The `\mathpunct` approximation
  (`[1]{{#1}\,}`, LatexApproximations.cs:41) is unchanged; its argument is a group, so it gets no automatic space.
- README changes:
  - README.md, section "Supported LaTeX", directly after the line
    "`\!`, `\negthinspace`, `\negmedspace`, and `\negthickspace` are ignored because Word equations have no negative space."
    add a new line (it states the implemented rule and its scope, not a claim of LaTeX's spacing in general):
    "A `,` or `;` in display or text style is followed by a thin space when another math item follows it in the same group, cell, or equation (spacing commands, `\label`, `\color`, `\tag`, and style switches are skipped when looking for it). No space is added in script or scriptscript style, at the end of a group, cell, equation, `\left…\right` part, or large-operator operand, or after `{,}`; write `{,}` for a comma without the space, such as `1{,}5`. Only this space after punctuation is added; all other spacing between math items is left to Word."
  - README.ja.md, directly after the line
    "`\!`、`\negthinspace`、`\negmedspace`、`\negthickspace` は、Word の数式に負の空白がないため無視されます。"
    add:
    "ディスプレイスタイルまたはテキストスタイルの `,` と `;` の後には、同じグループ・セル・数式の中で別の数式要素が続く場合に細い空白が入ります（空白コマンド、`\label`、`\color`、`\tag`、スタイル切り替えは飛ばして判定します）。スクリプトスタイルとスクリプトスクリプトスタイル、グループ・セル・数式・`\left…\right` の区間・大型演算子の被演算子の末尾、`{,}` の後には入りません。`1{,}5` のように空白を入れないカンマには `{,}` を使ってください。追加するのは句読点の後のこの空白だけで、それ以外の数式要素間の空白は Word に任せます。"
  - Both sentences name the same commands in backticks (`\label \color \tag \left \right`), all already in Supported,
    so C1 and C6 hold.
- docs/WORD-BEHAVIOR.md (Claude writes these rows; Codex does not edit this file):
  - "Works as expected": `,` / `;` in `m:r`, alone or in one run with its neighbors, display, inline and in scripts →
    no space after it → LaTeX's thin space after punctuation is written as a U+2009 run (2026-12-13, this task).
  - "Works as expected": U+2009 run between `,` and `−` (`(a,-b)`) → the minus stays a prefix sign, no binary spacing.
  - "Not shown as intended": U+00B7 MIDDLE DOT (`\cdotp`) → Word gives it operator spacing on both sides → `x\cdotp y`
    does not look like LaTeX (tight before the dot); unchanged.
  - "Normalized by Word": adjacent `m:r` with the same properties (`[1][,][5]`) → merged into one run when saved →
    compare rendering, not run boundaries.
- `tools/render-samples/punct-spacing.tsv` (new): the render samples of M1.

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, `docs/WORD-BEHAVIOR.md` (Claude writes it).
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no Office/VSTO references there.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's LaTeX build-up.
  - `ReadmeConsistencyTests` (C1–C6) must stay green; EN and JA name the same commands.
  - In lookup tables, characters that cannot be told apart by eye are written as `\uXXXX` with the Unicode name in a
    trailing comment (U+2009 THIN SPACE).
- Existing tests: a prototype of this rule in a scratch copy passed all 2280 Core tests unchanged, so no existing test
  pins the output after `,` or `;`. Every existing test must pass unchanged.

## 5. Non-goals

Known differences from LaTeX that stay (LaTeX would add the thin space, this task does not):

- P at the end of a `\left…\middle…\right` segment or an `\ab` body (`\left(a,\right)`, `\left(a,\middle|b\right)`):
  LaTeX treats `\right` / `\middle` as atoms of the same list.
- P at the end of a large operator's operand, before `+ - = < > ]` or a relation (`\sum_i a_i,=b`).
- P read as a function's single operand (`\sin,x`).
- The style rule uses the style at P; LaTeX uses the style at the following atom (`a,\scriptstyle b` differs).
- `\!` cannot cancel the space (Word has no negative space), so `1,\!5` shows a thin space.

Also out of scope:

- Spacing before punctuation (LaTeX's Inner → Punct thin space, e.g. after `\left(…\right)` or `\cdots`).
- `\cdotp` / `\ldotp` (Word already spaces U+00B7 as an operator; `\ldotp` stays an approximation), `\colon`
  (amsmath's own spacing), and making `\mathpunct` exact.
- Other atom classes' spacing (Word computes operator spacing itself).
- Refactoring the sequence loop beyond what the rule needs.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private / internal types and methods; where the punctuation and non-atom sets live.
- How the pending position after P is tracked (index into the list, deferred insertion, …).
- Test file layout (a new `PunctuationSpacingTests.cs` is expected).

## 7. Acceptance criteria

`[x]` is one `m:t` in document order; `_` stands for U+2009. "Equivalence" means: the OMML for the input deep-equals the
OMML for the second input in the same mode. Mode D = display, I = inline. Every case must fail if the rule breaks.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | D `a,b`; D `a;b` | `[a][,][_][b]`; `[a][;][_][b]`; equivalence with `a{,}\,b` / `a{;}\,b` | R1 | Automated |
| A2 | D `1,5`; D `1{,}5`; D `1{.}5` | `[1][,][_][5]`; `[1][,][5]`; `[1.5]` | R1, R3 | Automated |
| A3 | I `f(x,y)`; D `\{1,2,\ldots,n\}` | `[f][(][x][,][_][y][)]`; space after each of the three commas | R1 | Automated |
| A4 | D `x_{a,b}`; D `\scriptstyle a,b`; I `\frac{a,b}{c}`; D `\frac{a,b}{c}` | no `_` in the first three; `[a][,][_][b][c]` in the last (parts in T) | R1, R2 | Automated |
| A5 | D `a,`; D `{a,}b`; D `\sqrt[a,]{x}`; D `x^{a,}b` | no `_` (list end) | R2 | Automated |
| A6 | D `\begin{pmatrix}a,&b\end{pmatrix}`; D `\begin{aligned}a,&b\end{aligned}` | no `_` (cell end) | R2 | Automated |
| A7 | D `\left(a,\right)`; D `\left(a,\middle|b\right)`; D `\sum_i a_i,=b`; D `\sin,x` | no `_` (non-goal differences pinned) | 5 | Automated |
| A8 | D `a,\,b`; D `a,\quad b`; D `a,~b`; D `a,\!b` | `[a][,][_][_][b]`; `[a][,][_][U+2003][b]`; `[a][,][_][U+00A0][b]`; `[a][,][_][b]` | R4 | Automated |
| A9 | D `a,\label{x}b`; D `a,\color{red}b`; D `a,\tag{1}b`; D `a,\displaystyle b` | `_` after the comma in each | R1 | Automated |
| A10 | D `a,\scriptstyle b`; D `\scriptstyle a,\textstyle b` | `_` directly after `,` in the outer list, before the size box; no `_` | 3.2 | Automated |
| A11 | D `a{,}b`; D `\textcolor{red}{,}b`; D `\mathrm{,}b`; D `\text{a,b}`; approximate D `a\mathord{,}b` | no `_` | R3 | Automated |
| A12 | D `\color{red}a,b`; D `\mathbf{a,b}`; D `\textcolor{blue}{a,b}` | equivalence with `\color{red}a{,}\,b`, `\mathbf{a{,}\,b}`, `\textcolor{blue}{a{,}\,b}` | 3.2 | Automated |
| A13 | D `a,^2b` | `_` after the `m:sSup` of the comma, before `b` | R1 | Automated |
| A14 | D `\sin x,y`; D `\sum_i a_i,b_i`; D `\ab(a,b)`; D `\pab{a,b}` | `_` after the comma (inside the `m:nary`/`m:d` `e` for the last three) | R1 | Automated |
| A15 | macros `\newcommand\sep{,}\newcommand\dec{{,}}`: D `a\sep b`; D `a\dec b` | `[a][,][_][b]`; `[a][,][b]` | R1, R3 | Automated |
| A16 | approximate conversion of D `f(x,y)` | same OMML as strict conversion; no approximation entries | 3.2 | Automated |
| A17 | D `x\cdotp y` | `[x][·][y]` (unchanged, no `_`) | 5 | Automated |
| A18 | README sentences of 3.3 present in both READMEs | ReadmeConsistencyTests stay green | R5 | Automated (existing) |
| M1 | Render check | `tools/render-samples/punct-spacing.tsv` with the inputs of A1–A4, A8, A14 and I `f(x,y)`, D `(a,-b)`: thin space after punctuation in D/T, none in scripts and for `1{,}5`; the minus in `(a,-b)` stays a prefix sign | R1, R2 | Manual: with Word closed, `powershell -ExecutionPolicy Bypass -File tools/Invoke-ConversionRender.ps1 -Samples tools/render-samples/punct-spacing.tsv`, inspect `sheet<n>.png` |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 runs in a hidden Word (Word must be closed).

## 9. Open questions

- (none)
