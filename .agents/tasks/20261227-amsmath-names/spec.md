# Support amsmath's remaining simple names

- Status: Approved
- Task ID: 20261227-amsmath-names
- Branch: agents/amsmath-names

---

## 1. Objective

A sweep of amsmath (TeX Live 2024 `amsmath.sty`, `amsopn.sty`, `amsbsy.sty`, `amstext.sty` and `amsldoc.tex`) against
main 6d964c3 (2026-12-27) found names that are unsupported today but map onto output CorrectEqn already produces:
`\injlim`, `\projlim`, `\coth`, `\operatornamewithlimits`, the capital accents `\Hat \Check \Tilde \Acute \Grave \Dot
\Ddot \Breve \Bar \Vec`, `\hdots`, and `\varinjlim` / `\varprojlim` (approximate, like the existing `\varliminf`). Each
gives UnsupportedCommand today. This task adds them. The rest of the sweep is handled elsewhere (section 5).

## 2. Requirements

- R1: `\injlim` and `\projlim` convert strictly to functions with limits named "inj lim" and "proj lim", with a thin
  space (U+2009) in the name; the read-back writes them as `\injlim` / `\projlim`.
- R2: `\coth` converts strictly as a function like `\cosh`.
- R3: `\operatornamewithlimits{…}` converts strictly as `\operatorname*{…}`.
- R4: The capital accents convert strictly as the lowercase accents; `\hdots` as `\ldots`.
- R5: `\varinjlim` / `\varprojlim` are rejected by strict conversion as today, and converted as `\injlim` / `\projlim`
  by approximate conversion, listed in the dialog.
- R6: Nothing else changes, apart from the read-back changes named in 3.2.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None.

### 3.2 Behavioral contract

Notation: `<U+2009>` stands for that one character (U+2009 THIN SPACE). Tests write it as the C# escape `"\u2009"`,
never as the character; so does the code.

Prototype: a scratch copy of main 6d964c3 with these names in the existing tables (2026-12-27). Its results are in
`probes/`: `result-same-output-baseline.txt` / `result-same-output-new.txt` (`probes/same-output.ps1`),
`result-read-back.txt` (`probes/read-back.ps1`), `result-round-trip.txt` (`probes/round-trip.ps1`), `result-vocabulary.txt` (`probes/vocabulary.ps1`). The places used
for "in every place" are those of `same-output.ps1`: for functions `X`, `X x`, `X(x)`, `X_n a_n`, `X^n a`, `X_n^m a`,
`X\limits_n a`, `X\nolimits_n a`, `X x+y`, `a X b`, `\frac{X x}{2}`, `X{x}`, `X\frac{1}{2}`, `2X x`, `X X x`,
`x^{X_n a}`, `\color{red}X_n a`; for accents and `\hdots` `X`, `a X b`, `X^2`, `x_X`, `5X`, `X5`, `\frac{X}{2}`,
`\sqrt{X}`, `(X)`, `a+X`, `X+b`, `a=X`, `\left(X\right)`, `X_i^2`, `\sum X`, `\color{red}X`, `{X}`, `X X`; each inline
and display.

**Functions with limits `\injlim`, `\projlim` (R1).** amsopn defines them as `\qopname\relax m{inj\,lim}` and
`{proj\,lim}`.
- Output: in every place, the OMML of the same text with the command written as `\operatorname*{inj<U+2009>lim}` /
  `\operatorname*{proj<U+2009>lim}` (prototype: 34 of 34 the same for each). So they follow the rules of `\liminf`:
  limits under the name in display style and beside it otherwise, `\limits` / `\nolimits` accepted, the operand rules of
  functions. The name is one run with `m:sty p` and the text `inj<U+2009>lim` / `proj<U+2009>lim`.
- Word keeps U+2009 inside the name after insertion, after saving and reopening, and in the paragraph text, and shows
  "inj lim" with a thin gap (`docs/WORD-BEHAVIOR.md`, "Function names with a space, and `&` outside alignment").
- Read-back: `OmmlLatexWriter` treats a function name run whose text is exactly `inj<U+2009>lim` / `proj<U+2009>lim`
  as it treats `liminf`, writing `\injlim` / `\projlim` (prototype `result-read-back.txt`):
  `\injlim_n A_n` → `\injlim_{n}A_{n}` (display and inline); `\injlim\nolimits_n A` → `\injlim\nolimits_{n}A` in
  display, `\injlim_{n}A` inline; `\boldsymbol{\injlim}_n A` → `\boldsymbol{\injlim}_{n}A`. This also changes the
  read-back of names typed through `\operatorname` (prototype `result-round-trip.txt`; today each reads back as typed):
  `\operatorname*{inj<U+2009>lim}_n A` → `\injlim_{n}A` (display and inline); `\operatorname{inj<U+2009>lim}_n A` →
  `\injlim\nolimits_{n}A` in display, `\injlim_{n}A` inline (`\projlim` alike). A name with U+0020 or no space
  (`inj lim`, `injlim`) is unchanged. Every written text converts to the same OMML as the equation read (the round trip
  keeps the OMML, as for `\liminf`).

**`\coth` (R2).** In every place, the OMML of the text with `\operatorname{coth}` in its place (prototype 34 of 34;
main gives the same for `\cosh` / `\operatorname{cosh}`). It joins the plain functions (`\sinh \cosh \tanh` …): it ends
a function's operand like them. Read-back: a function name `coth` is written `\coth` where the writer writes `\cosh`
for `cosh`, so `\operatorname{coth}x` now reads back as `\coth x` (today `\operatorname{coth}x`); with limits it stays
`\operatorname*` (`result-round-trip.txt`: `\operatorname*{coth}_n A` → `\operatorname*{coth}_{n}A` in display,
`\coth_{n}A` inline; `\operatorname{coth}_n A` and `\coth_n A` → `\coth_{n}A` in both). Every written text converts to
the same OMML.

**`\operatornamewithlimits` (R3).** amsopn: `\def\operatornamewithlimits{\operatorname*}`.
- `\operatornamewithlimits{…}` gives, in every place, the OMML of `\operatorname*{…}` with the same argument (prototype:
  `{arg\,max}` and `{Tr}`, 34 of 34 each). The argument is read as `\operatorname*` reads it today (issue #36 is not
  fixed here).
- No `{` after it (also `\operatornamewithlimits*{x}`, and the end of the input): MissingArgument with detail
  `\operatornamewithlimits`, at the position `\operatorname*` would give (the token after the command:
  `\operatornamewithlimits x` at 24, `a+\operatornamewithlimits*{x}` at 25, `\operatornamewithlimits` at 23).
- Read-back writes `\operatorname*{…}` / `\operatorname{…}` as today, never `\operatornamewithlimits`.

**Capital accents and `\hdots` (R4).** amsmath defines `\Hat` … `\Vec` as the same math accents (`\mathaccentV`) and
`\let\hdots\@ldots` (`\mathellipsis`).
- `\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` give, in every place, the OMML of `\hat \check \tilde
  \acute \grave \dot \ddot \breve \bar \vec` with the same argument (prototype: 36 of 36 for each, also `\Hat x` and
  `\Hat{\Vec{AB}}`). Errors follow the lowercase accents, with the typed name as detail (`\Hat` alone:
  MissingArgument, detail `\Hat`, at 4).
- `\hdots` gives, in every place, the OMML of `\ldots` (36 of 36).
- Read-back is unchanged: the lowercase accents and `\dots` (`\Hat{x}` → `\hat{x}`, `\Vec x` → `\vec{x}`, `a,\hdots,b`
  → `a,\dots,b`). The reverse tables must keep picking the existing names.

**`\varinjlim`, `\varprojlim` (R5).** amsmath draws "lim" with an arrow under it; the existing `\varliminf` /
`\varlimsup` approximations to `\liminf` / `\limsup` set the precedent.
- Strict conversion: UnsupportedCommand, detail `\varinjlim` / `\varprojlim`, at the command (today's error).
- Approximate conversion: entries in `LatexApproximations` next to `\varliminf`:
  `(new Approximation(@"\varinjlim", @"\varinjlim", @"\injlim"), @"{\injlim}")` and the same for `\varprojlim` /
  `\projlim`. In every function place the result is the OMML of the text with `\injlim` / `\projlim` in its place
  (prototype 34 of 34; main gives the same for `\varliminf` / `\liminf`). The dialog lines read `\varinjlim → \injlim`
  and `\varprojlim → \projlim`.

**Macros and completion.** The new strict names become built-in names for the macro file by the existing rule
(`\newcommand\injlim{x}` becomes InvalidMacroDefinition; `\renewcommand` is accepted). They become completion names
(prototype `result-vocabulary.txt`: 608 → 623 commands; `\inj` lists `injlim`, `\H` lists `Hat`, `\V` gains `Vec`, `\co`
gains `coth`, `\operatornamew` lists `operatornamewithlimits`, `\hd` lists `hdots`; `\varinj` lists nothing; `\math`
unchanged at 17).

### 3.3 Structure

- `CorrectEqn.Core/Latex/LatexSymbols.cs`: `coth` in `Functions`; `injlim`, `projlim` in `LimitFunctions`; the ten
  capital accents in `Accents`; `hdots` in `Characters`. Their names must not change what the reverse tables pick for
  existing characters (`Reverse` keeps the first key of a value: put the new keys after the existing ones).
- `CorrectEqn.Core/Parsing/LatexParser.Functions.cs` (the name text of `\injlim` / `\projlim`, `\operatornamewithlimits`)
  and the dispatch in `LatexParser.cs`.
- `CorrectEqn.Core/Writing/OmmlLatexWriter.Structures.cs` (`Function`): the two name texts read as `\injlim` / `\projlim`.
- `CorrectEqn.Core/Latex/LatexApproximations.cs`: two entries.
- Tests in `CorrectEqn.Core.Tests/Conversion/` (new file, ASCII only).
- `docs/LATEX-REFERENCE.md`:
  - "Other symbols" row: `\dotsc \dotso` → `\dotsc \dotso \hdots`.
  - "Functions" row: `\tanh \log` → `\tanh \coth \log`.
  - "Functions with limits" row: `\Pr \det \gcd` → `\Pr \det \gcd \injlim \projlim`; `` `\operatorname*{…}`; limits``
    → `` `\operatorname*{…}` (also `\operatornamewithlimits{…}`); limits``.
  - "Accents" row: after `` `\mathring \dddot \ddddot` `` add ``; `\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` ``.
  - New paragraph after the `mathcomp` paragraph: "The amsmath names `\injlim` and `\projlim` are the function names
    “inj lim” and “proj lim”, with a thin space (U+2009) in the name. `\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve
    \Bar \Vec` are the same accents as `\hat` … `\vec`, and `\hdots` is `\ldots`; an equation read back into LaTeX shows
    the lowercase accents and `\dots`."
  - Approximation list item: after `` `\varliminf` → `\liminf` `` add ``; `\varinjlim` → `\injlim`; `\varprojlim` → `\projlim` ``.
- `docs/LATEX-REFERENCE.ja.md`, same places: the rows as above, with 「、」 before the accent group and
  「`\operatorname*{…}`（`\operatornamewithlimits{…}` も同じ）（上下限」 for the limits row; the paragraph 「amsmath の
  `\injlim` と `\projlim` は、名前の中に細いスペース（U+2009）を含む関数名「inj lim」「proj lim」です。`\Hat \Check \Tilde
  \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` は `\hat` … `\vec` と同じアクセントで、`\hdots` は `\ldots` と同じです。数式を
  LaTeX に戻したときは、小文字のアクセントと `\dots` になります。」; the approximation item as in English.
  (With these texts in the prototype, every reference consistency test passes.)

## 4. Constraints

- Compatibility: Core net472 BCL only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; U+2009 written as `\u2009`.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge in Core; approximations listed in the dialog; strict errors keep
  kind, position and detail.
- Existing tests whose expectations change (full Core test run against the prototype with the 3.3 doc texts,
  2026-12-27: 1 failure of 5,052; all other tests pass unchanged):
  - `LatexCompletionTests` V1 (`OffersStrictNamesInOrdinalOrder`): 608 → 623 commands.
- `Compare-ConversionOutputs.ps1 -Readers`, main as baseline: no differing case (prototype: 4,381 inputs, 39,429
  cases, 0 differ). The read-back changes of 3.2 concern inputs not in that corpus.

## 5. Non-goals

- `\And` (held until issue #37, `\&` in alignment rows, is fixed; Word sets `&` as an ordinary symbol, WORD-BEHAVIOR.md).
- `\DOTSB`, `\DOTSI`, `\DOTSX` (need `\dots` to follow amsmath, issue #34).
- `\root … \of`, `\genfrac`, `\over` and the other infix fractions, `\substack`, `subarray`, `\mspace` (task 2);
  `alignat` and the other environments, `\displaybreak`, `\raisetag`, `\shoveleft` / `\shoveright`, `\cfrac[l]`,
  `\hdotsfor` (task 3).
- The spacing of `\liminf` / `\limsup` (issue #35) and the argument of `\operatorname` (issue #36).
- Writing `\operatornamewithlimits`, the capital accents or `\hdots` in read-back LaTeX.

**Later note (2027-01-01)**: The item "`\And` (held until issue #37, …)" was resolved in task 20270101-amsmath-and.

**Later note (2027-01-01)**: The item "`\DOTSB`, `\DOTSI`, `\DOTSX` (need `\dots` to follow amsmath, issue #34)." was resolved in task 20270101-amsmath-and.

**Later note (2027-01-02)**: In the item "`\root … \of`, `\genfrac`, `\over` and the other infix fractions, …", the part "`\root … \of`, `\genfrac`, `\over` and the other infix fractions" was resolved in task 20270102-amsmath-fractions; `\substack`, `subarray` and `\mspace` remain.

**Later note (2027-01-02)**: In the item "`\root … \of`, `\genfrac`, `\over` and the other infix fractions, …", the part "`\substack`, `subarray`, `\mspace`" was resolved in task 20270102-amsmath-stacks.

**Later note (2027-01-02)**: In the item "`\root … \of`, `\genfrac`, `\over` and the other infix fractions, …", the part "`alignat` and the other environments, `\displaybreak`, `\raisetag`, `\shoveleft` / `\shoveright`, `\cfrac[l]`, `\hdotsfor` (task 3)" was resolved in task 20270102-amsmath-alignments; `flalign`, `flalign*`, `xxalignat`, `\cfrac[l]`/`[r]`, `\hdotsfor`, `\displaybreak`, `\raisetag` and `\shoveleft` / `\shoveright` are accepted through approximate conversion.

## 6. Implementation freedom

- How the name text of `\injlim` / `\projlim` is kept (a small table next to `LimitFunctions`, or a switch), and how
  `\operatornamewithlimits` reuses the `\operatorname*` path, as long as 3.2 holds.

## 7. Acceptance criteria

Core (xUnit). "Same OMML" compares the converted paragraphs as strings. "The places" are those listed in 3.2.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| N1 | for `\injlim` / `\operatorname*{inj\u2009lim}` and `\projlim` / `\operatorname*{proj\u2009lim}`, each function place, inline and display | same OMML | R1 | Automated |
| N2 | `\injlim`, `\projlim` alone, display | one `m:func`; its `m:fName` holds one run, text `"inj\u2009lim"` / `"proj\u2009lim"`, `m:sty` `p` | R1 | Automated |
| N3 | `\injlim_n A_n` display | `m:fName` holds an `m:limLow` whose `m:lim` is `n` | R1 | Automated |
| N4 | `OmmlLatexWriter.Write` of the converted `\injlim_n A_n` (display; inline), `\projlim_{n} A_n` (display), `\injlim\nolimits_n A` (display; inline), `\injlim\limits_n A` (display; inline), `\boldsymbol{\injlim}_n A` (display) | `\injlim_{n}A_{n}`; `\injlim_{n}A_{n}`; `\projlim_{n}A_{n}`; `\injlim\nolimits_{n}A`; `\injlim_{n}A`; `\injlim_{n}A`; `\injlim\limits_{n}A`; `\boldsymbol{\injlim}_{n}A`; each written text converts to the same OMML | R1 | Automated |
| N5 | `Write` of the converted `\operatorname*{inj\u2009lim}_n A` (display; inline); `\operatorname{inj\u2009lim}_n A` (display; inline); `\operatorname{proj\u2009lim}_n A` (display; inline); `\operatorname*{inj lim}_n A` (display) | `\injlim_{n}A`; `\injlim_{n}A`; `\injlim\nolimits_{n}A`; `\injlim_{n}A`; `\projlim\nolimits_{n}A`; `\projlim_{n}A`; `\operatorname*{inj lim}_{n}A`; each written text converts to the same OMML | R1 | Automated |
| N6 | for `\coth` / `\operatorname{coth}`, each function place, inline and display | same OMML (both error with the same kind where `\cosh` does: `\limits`, `\nolimits`) | R2 | Automated |
| N7 | `Write` of the converted `\coth x` and `\operatorname{coth}x` (inline); `\operatorname*{coth}_n A` (display; inline); `\operatorname{coth}_n A` (display; inline); `\coth_n A` (display; inline) | `\coth x` both; `\operatorname*{coth}_{n}A`; `\coth_{n}A`; `\coth_{n}A` both; `\coth_{n}A` both; each written text converts to the same OMML | R2 | Automated |
| N8 | for `\operatornamewithlimits{arg\,max}` / `\operatorname*{arg\,max}` and `\operatornamewithlimits{Tr}` / `\operatorname*{Tr}`, each function place, inline and display | same OMML | R3 | Automated |
| N9 | strict `\operatornamewithlimits x`; `a+\operatornamewithlimits*{x}`; `\operatornamewithlimits` | MissingArgument, detail `\operatornamewithlimits`, at 24; 25; 23 | R3 | Automated |
| N10 | `Write` of the converted `\operatornamewithlimits{arg\,max}_x f` (display; inline) | `\operatorname*{arg\,max}_{x}f`; `\operatorname{arg\,max}_{x}f` | R3 | Automated |
| N11 | for each capital accent and its lowercase accent, with `{x}`, each accent place, inline and display; also `\Hat x` / `\hat x` and `\Hat{\Vec{AB}}` / `\hat{\vec{AB}}` | same OMML | R4 | Automated |
| N12 | strict `\Hat`; `\Vec` | MissingArgument, detail `\Hat`, at 4; detail `\Vec`, at 4 | R4 | Automated |
| N13 | for `\hdots` / `\ldots`, each accent place, inline and display | same OMML | R4 | Automated |
| N14 | `Write` of the converted `\Hat{x}`, `\Vec x`, `a,\hdots,b` (inline) | `\hat{x}`, `\vec{x}`, `a,\dots,b` | R4 | Automated |
| N15 | strict `\varinjlim_n A`; `x+\varprojlim` | UnsupportedCommand, detail `\varinjlim`, at 0; detail `\varprojlim`, at 2 | R5 | Automated |
| N16 | approximate `\varinjlim` / `\varprojlim` in each function place, inline and display | paragraph = strict OMML of the text with `\injlim` / `\projlim`; one approximation with Command, Original, Replacement `\varinjlim`, `\varinjlim`, `\injlim` / `\varprojlim`, `\varprojlim`, `\projlim` | R5 | Automated |
| N17 | `EquationSource.Read` of `\injlim`, `\projlim`, `\coth`, `\operatornamewithlimits{x}`, each capital accent with `{x}`, `\hdots` | `Kind == Equation` | R1–R4 | Automated |
| N18 | `LatexMacros.Parse(@"\newcommand\injlim{x}")`, also `\Hat`, `\hdots`, `\coth`, `\operatornamewithlimits`; `Parse(@"\renewcommand\injlim{x}")` | InvalidMacroDefinition each; parses | 3.2 | Automated |
| N19 | `LatexVocabulary.Build(LatexMacros.Empty)` | contains `injlim projlim coth operatornamewithlimits hdots` and the ten capital accents; does not contain `varinjlim`, `varprojlim` | 3.2 | Automated |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | no differing case | R6 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `$$\injlim_{n} A_n \quad \projlim_{n} B_n \quad \coth x \quad \Hat{a}\Vec{v} \quad a_1,\hdots,a_n$$` in the document. Select it with Ctrl+A. On the Insert tab click 「LaTeX」→「数式」. | No message box. The document holds one display equation, from left to right: "inj lim" with a narrow gap between "inj" and "lim" and `n` centred under the whole name, then `A` with subscript `n`; "proj lim" the same way, then `B` with subscript `n`; upright "coth" then `x`; `a` with a circumflex; `v` with an arrow; `a` with subscript `1`, a comma, three low dots, a comma, `a` with subscript `n`. | R1, R2, R4 | Manual |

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

No further Word check: the Word probe of this spec covers the only new OMML (U+2009 in a function name). M1 by the human.

## 9. Open questions

- (none)
