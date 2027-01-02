# amsmath `\And` and the dots hints `\DOTSB`, `\DOTSI`, `\DOTSX`

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270101-amsmath-and
- Branch: agents/amsmath-and

---

## 1. Objective

amsmath's `\And` (an ampersand with the spaces of a relation) and its dots hints `\DOTSB`, `\DOTSI` and `\DOTSX`
are rejected today ("Unsupported command"). They were held back until `\&` could be placed in alignment rows (issue
#37) and `\dots` followed amsmath (issue #34); both are done. After this task `\And` converts with amsmath's spacing,
reads back as `\And`, and the three hints are accepted, so macro definitions copied from a LaTeX preamble that start
with them work.

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261227-amsmath-names`, §5, the item "`\And` (held until issue #37, `\&` in alignment rows, is fixed; Word sets
  `&` as an ordinary symbol, WORD-BEHAVIOR.md)."
- `20261227-amsmath-names`, §5, the item "`\DOTSB`, `\DOTSI`, `\DOTSX` (need `\dots` to follow amsmath, issue #34)."
- `20261228-align-ampersand`, §5, the item "`\text{…}` escapes (#38), `\And` (amsmath, waits for this issue), `\dots`
  (#34).": the `\And` part.
- `20270101-amsmath-dots`, §5, the item "`\DOTSB`, `\DOTSI`, `\DOTSX` stay unsupported (`UnsupportedCommand`, as on
  main) (Q3)."
- `20270101-amsmath-dots`, §5, the item "`\dots` in text (`\text{…}`), `\textellipsis`, `\hdotsfor`, `\And`, the bold
  dots of `\boldsymbol` …": the `\And` part.

Not resolved here: `20270101-amsmath-dots`, §5, the item "User macros are judged by their definition, not as LaTeX
judges a macro (C) …" (3.2 C keeps that rule).

## 2. Requirements

- R1: `\And` converts, in strict and approximate conversion and in every place math is read (paste, the LaTeX editor,
  find in structure mode), to the OMML of 3.2 A.
- R2: The spaces around the ampersand are amsmath's (`\DOTSB\;\mathchar"3026 \;`: a relation with a `\;` on each
  side), with U+2004 for each `\;` and for each relation space, in every context of section 7 (C1).
- R3: The writer reads each `\And` box back as `\And` (3.2 B); every equation the writer reads back on main reads back
  as on main.
- R4: `\DOTSB`, `\DOTSI` and `\DOTSX` produce nothing, and `\dots` right before them gives the dots of 3.2 C; as a
  command's argument without braces they are refused, so that no equation gets a structure LaTeX does not give it.
- R5: Nothing else changes: other commands, errors and their positions, approximations, and the conversion output for
  every input without these four commands. The four names become known names, so the suggestions and corrections
  offered for unknown commands near them change as 3.2 D says.
- R6: The LaTeX reference (English and Japanese) describes `\And` and the three hints.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change.

### 3.2 Behavioural contract

#### A. `\And` (parser)

`\And` gives one `m:box` holding three runs: U+2004, `&`, U+2004. The box has no `m:boxPr`, except in a coloured
scope, where it gets the `m:boxPr` / `m:ctrlPr` colour that the parser gives a boxed `:` there
(`\textcolor{red}{a:b}` on main). The runs have the style and colour of the scope, as any other run
(`\mathbf{a\And b}` gives all three `m:sty b`, `\textcolor{red}{…}` all three red). The box stands for amsmath's
`\;`, `&`, `\;`.

For the spacing around it, `\And` is a relation that Word spaces unlike LaTeX, as `:` is today: it takes part in the
existing relation correction (`CorrectRelations`) with the same rule as `:`. A sequence of adjacent relations that
holds an `\And` is corrected:

- every other relation of the sequence is boxed (`a=\And b` gives `box(=)`, as `x:=y` boxes the `=`), and a binary
  sign right before or after the sequence is boxed (`a+\And b`, `a\And+b`);
- in display and text style only, one U+2004 run is inserted before the sequence when the item before it is an
  ordinary item, a binary sign or a closing bracket (or the sequence starts the second cell of a column pair, after
  the first, third, … `&` of a row, in `align`, `align*`, `aligned` or `split`, as for `:`: `a&\And b`), and one
  after it when the item after it is an ordinary item, a binary sign or an opening bracket. No U+2004 is inserted
  next to another relation, after an opening bracket or punctuation (`,` `;`), before a closing bracket or
  punctuation, at the start or end of a group, or in script and scriptscript style.

The box itself is never boxed again: the `&` in it is not an alignment point in `align`, `aligned`, `split`, `gather`,
`cases`, matrices or a numbered row, and the pass that boxes a lone `\&` in rows (issue #37) leaves it alone. The
U+2004 runs inserted outside the box are separate runs, as around `:`.

Other contexts (from the prototype, section 7):

- `\And` ends the operand of a function (`\sin`, `\log`, `\lim_{x}`, …) and of a large operator
  (`\sum`, `\int`, …), as every other relation does on main (`\sin x=y`, `\sin x:y`, `\sum x=y`): `\sin x\And y` gives
  `func(sin, x) · B · y`, `\sin\And y` `func(sin, e()) · B · y`, `\sum\And b` `nary(…, e()) · B · b`. The U+2004
  runs follow the rule above (the function or operator is the item before the sequence, as for `:`). The parser reads
  `\And` as a relation wherever it asks for an item's class (the relation correction, the end of a function's or large
  operator's operand); `LatexSymbols` and the writer's class of a token do not change.
- `{\And}` is an ordinary group: no U+2004 is inserted outside the box (TeX gives the same, the group is an ordinary
  atom).
- A script after `\And` (`\And^2`) applies to the three runs: `box(sSup(e(U+2004 & U+2004), sup(2)))`. (LaTeX puts the
  script on an empty base after the second `\;`.)
- `\And` as a command's argument without braces (`x^\And b`, `\hat\And b`, `\frac\And bc`, `\mathrm\And b`) is read as
  `{\And}` (LaTeX stops with an error on `x^\And` and on `\sqrt\And` of C1; the others it accepts with the same
  structure). This is how main already reads a bare argument LaTeX rejects (`x^\sqrt2` gives `x^{\sqrt{2}}`,
  `probes/result-bare-main.txt`): no equation LaTeX accepts gets another structure.
- In the name of `\operatorname{…}` / `\operatorname*{…}` / `\operatornamewithlimits{…}`, `\And` is refused like other
  commands that are not symbols: `MisplacedToken` at the position of `\And` (`\operatorname{a\And b}x` → 15, as
  `\operatorname{a\frac12}x`).
- In math inside `\tag{…}` (`\tag{$a\And b$}`), it is refused like `:`: `MisplacedToken` at the `$` (5).
- In `\text{…}` and the other text arguments it stays text as typed, as today.
- `\dots` right before `\And` gives centred dots (amsmath's `\And` starts with `\DOTSB`): `\And` joins the commands of
  `LatexDots.UseCentredDots` that centre the dots.

The spaces match amsmath's as widths in TeX (pdfLaTeX, `probes/result-tex-widths.txt`): `a\And b` is as wide as
`a\;\;\mathord{\&}\;\;b`, `\And b` as `\;\mathord{\&}\;\;b`, `a\And` as `a\;\;\mathord{\&}\;`, `x^{a\And b}` as
`x^{a\;\mathord{\&}\;b}`, `a+\And b` as `a\mathord{+}\;\;\mathord{\&}\;\;b`, `(\And b)` as `(\;\mathord{\&}\;\;b)`,
`a,\And b` as `a,\;\mathord{\&}\;\;b`, `a\And\And b` as `a\;\;\mathord{\&}\;\;\mathord{\&}\;\;b`; `a=\And b`
is narrower than `a=\;\mathord{\&}\;\;b` by one relation space, since TeX puts none between two relations (the
OMML has `box(=)` directly before the box). CorrectEqn writes
U+2004 (1/3 em) for both `\;` and a relation space (5/18 em in TeX), as it already does for `\;` and around `:`.

#### B. Read-back (writer)

An `m:box` with no size (the boxes the writer already reads as relation parts) whose content is only `m:r` runs, all
with the same `m:rPr` and the same `w:rPr`, and whose text joined is U+2004 `&` U+2004, is written `\And`. Word merges
the three runs into one run (U+2004 `&` U+2004) when it stores the equation (docs/WORD-BEHAVIOR.md, "An ampersand
with its spaces in a box"); both forms read back the same. It is a relation part like a boxed `:`: the U+2004 runs
the parser inserted outside it are removed as for `:`, scripts on it are written after it, and its font and colour are
written as for a boxed `:` (`\mathbf{a\;}\mathbf{\And}\mathbf{\;b}`, as main writes `\mathbf{a\;}\mathbf{:}\mathbf{\;b}`
for `\mathbf{a:b}`). A box holding other text (`&` with more characters typed into the box in Word) is refused, as
today (`m:t`).

U+2026 before `\And` is written `\ldots` (the rule of task 20270101-amsmath-dots, with `\And` centring the dots).

The writer's existing check (convert the written LaTeX and compare) is unchanged.

#### C. `\DOTSB`, `\DOTSI`, `\DOTSX`

In math, each of the three produces nothing, exactly as `\!` does: it is not an item for the relation and punctuation
spacing rules (it joins the list `IsNonAtom` holds `\!` in). In a braced group it is skipped like `\!`
(`x^{\DOTSB}b` gives `x^{}b`, `x^{\DOTSB b}` gives `x^{b}`, as in LaTeX). In `\text{…}` they stay text as typed.

As a command's argument without braces (after `^`, `_`, `\sqrt`, `\sqrt[…]`, an accent, `\frac`, `\overline`, a
font command, …, wherever the parser reads a bare argument), a hint is refused: `MisplacedToken` at the hint's
position, with no detail (`x^\DOTSB b` → 2, `\hat\DOTSB b` → 4). LaTeX skips the hint after `^`, `_` and `\sqrt`
(`x^\DOTSB b` is `x^b` there) but takes it as an empty argument after `\hat`, `\frac` or `\mathrm` (`\hat\DOTSB b`
is `\hat{}b`; pdfLaTeX, checked in review), so no single reading gives LaTeX's structure; the refusal keeps the
structure from differing. Since macros are expanded before the arguments are read, a macro whose definition starts
with a hint, used as a bare argument, is refused at the macro's position (`x^\myop b` → 2, with the macros of 3.3
Sources); written with braces it converts as in LaTeX (`x^{\myop}b` gives `x^{\bigoplus}b`).

`\dots` right before `\DOTSB` or `\DOTSI` gives centred dots (U+22EF); right before `\DOTSX` low dots (U+2026). The
next token is read as in task 20270101-amsmath-dots (the source after macro expansion), so a macro whose definition
starts with a hint gives the dots amsmath gives before it:

| Macro (`\newcommand`) | `a\dots\M b` in pdfLaTeX (`probes/result-tex-glyphs.txt`) | CorrectEqn |
|---|---|---|
| `\DOTSB\bigoplus` | centred | centred |
| `\DOTSB\;\Longrightarrow\;` | centred | centred |
| `\DOTSI\int` | centred, with `\dotsi`'s `\!` before the dots | centred (no `\!`, as `\dotsi` today) |
| `\DOTSX x` | low | low |
| `\DOTSB x` | centred | centred |

Two differences from LaTeX stay (Q1, section 5):

- Written directly in the equation (not at the start of a macro), LaTeX gives low dots before all three (`\DOTSB` is
  `\relax` there); CorrectEqn gives centred dots before `\DOTSB` and `\DOTSI` (`a\dots\DOTSB b`).
- Before a macro defined with `\def` and starting with `\DOTSX`, LaTeX adds a thin space after the low dots; CorrectEqn
  adds none, as it adds none for `\dots)` today, where LaTeX also adds one.

#### D. Suggestions and corrections

`\And`, `\DOTSB`, `\DOTSI` and `\DOTSX` are known names like any other command, so they are offered by completion
(C7) and take part in the suggestions and the single-suggestion correction for an unknown command, with no special
rule. Inputs without them change (`probes/suggestions.ps1`, `result-suggestions-main.txt` and
`result-suggestions-proto.txt`, `EquationSource.Read`, inline):

| Input | Suggestions on main | After this task |
|---|---|---|
| `$\and$` | `\end` `\land` | `\And` `\end` `\land` |
| `$\Aand$` | `\land` (corrected to `$\land$`) | `\land` `\And` (no correction) |
| `$\Anf$` | `\inf` (corrected to `$\inf$`) | `\And` `\inf` (no correction) |
| `$\Andd$` | none | `\And` (corrected to `$\And$`) |
| `$\DOTS$`, `$\DOTSb$` | none | `\DOTSB` `\DOTSI` `\DOTSX` |
| `$\DOTXB$`, `$\DOTSBB$` | none | `\DOTSB` |

### 3.3 Structure

- Core only:
  - `CorrectEqn.Core/Parsing/LatexParser.cs`: A and C (the primary-content switch, `SequenceItem`, `CorrectRelations`,
    `IsNonAtom`, the spacing switch that gives `\!` nothing, the refusal of a bare-argument hint).
  - `CorrectEqn.Core/Parsing/LatexParser.Functions.cs` (`FunctionEndingItem`) and
    `CorrectEqn.Core/Parsing/LatexParser.Scripts.cs` (`OperandEnd`): `\And` ends an operand (A).
  - `CorrectEqn.Core/Latex/LatexDots.cs`: `\And`, `\DOTSB` and `\DOTSI` centre the dots.
  - `CorrectEqn.Core/Writing/OmmlLatexWriter.Layout.cs` (and `OmmlLatexWriter.cs` only if needed): B.
  - The prototype of all three is `probes/prototype.diff.txt`; it may be followed or rewritten (section 6).
- Tests: `CorrectEqn.Core.Tests` (new test class `Conversion/AmsmathAndTests.cs`; writer cases in
  `Writing/OmmlLatexWriterTests.cs` with the existing `RoundTrip` helper; the count in `Editor/LatexCompletionTests.cs`;
  the suggestion cases of C10 in `Conversion/LatexSuggestionsTests.cs`).
- Word check: `tools/word-checks/Test-EditorReadBack.ps1`, rows R96–R104 (section 7, W1); the synopsis says R1-R104.
- Docs, `docs/LATEX-REFERENCE.md` and `docs/LATEX-REFERENCE.ja.md`, Supported LaTeX:
  - In the paragraph that starts "A `,` or `;` in display or text style", "except as described in the next two
    paragraphs" becomes "except as described in the next three paragraphs" (Japanese: 「次の2つの段落で説明するもの」 →
    「次の3つの段落で説明するもの」).
  - A new paragraph right after the paragraph that starts "`\iff`, `\implies`, and `\impliedby` include the spaces"
    (Japanese: 「`\iff`、`\implies`、`\impliedby` には」):

    English: "`\And` is an ampersand with the spaces amsmath gives it: a `\;` on each side and, since amsmath makes it
    a relation, the space of a relation outside those in display and text style (none next to another relation, after
    an opening bracket or punctuation, before a closing bracket or punctuation, at the start or end of a group, or in
    script and scriptscript style). Word gives
    `&` no relation spacing, so these spaces are space characters, as around `:`, and the ampersand and its two `\;`
    spaces are kept together in a box. In `align`, `aligned` and the other alignment environments this ampersand is
    not an alignment point. An equation read back into LaTeX shows `\And`."

    Japanese: 「`\And` は、amsmath と同じ空白の付いたアンパサンドです。前後に `\;` が入り、amsmath では関係記号なので、
    ディスプレイスタイルとテキストスタイルではその外側に関係記号の空白も入ります（ほかの関係記号の隣、開き括弧や句読点の
    後、閉じ括弧や句読点の前、グループの最初と最後、スクリプトスタイルとスクリプトスクリプトスタイルでは入りません）。Word は `&` に関係記号の
    空白を付けないため、これらの空白は `:` の前後と同じく空白文字として入り、アンパサンドと前後の `\;` の空白はひとまと
    まりのボックスになります。`align`・`aligned` などの整列環境でも、このアンパサンドは揃え位置になりません。数式を
    LaTeX に戻したときは `\And` になります。」
  - In the paragraph that starts "`\dots` chooses its dots from the token after it" (Japanese: 「`\dots` は、amsmath を
    使った LaTeX と同じく」): in the list of tokens that centre the dots, "`\not`, a large operator" becomes "`\not`,
    `\And`, a large operator" (Japanese: 「`\not`、大型演算子」 → 「`\not`、`\And`、大型演算子」).
  - A new paragraph right after the `\dots` paragraph:

    English: "`\DOTSB`, `\DOTSI` and `\DOTSX`, which amsmath puts at the start of a macro's definition to choose the
    dots before the macro, produce nothing: `\dots` right before `\DOTSB` or `\DOTSI` gives centred dots, and before
    `\DOTSX` low dots. Written directly in an equation rather than at the start of a macro, `\DOTSB` and `\DOTSI` also
    give centred dots, where LaTeX gives low dots. They cannot be a command's argument without braces, also through a
    macro that starts with one (`x^\DOTSB b`); write the argument in braces (`x^{\DOTSB b}`)."

    Japanese: 「amsmath がマクロの定義の先頭に置いてマクロの前の点を決める `\DOTSB`・`\DOTSI`・`\DOTSX` は、何も出力
    しません。直後が `\DOTSB`・`\DOTSI` の `\dots` は中央の点、`\DOTSX` の `\dots` はベースライン上の点になります。
    マクロの先頭ではなく数式に直接書いた `\DOTSB`・`\DOTSI` の前でも中央の点になります（LaTeX ではベースライン上の点
    です）。これらを波括弧なしでコマンドの引数にすることはできません。これらで始まるマクロを引数にした場合も同じです
    （`x^\DOTSB b`）。引数は波括弧で囲んでください（`x^{\DOTSB b}`）。」
  - Each code span stays on one line in both documents (`ReferenceConsistencyTests` reads code spans per line).
- `docs/DEVELOPMENT.md`, "Spacing corrections in the output": the first sentence becomes "For the spacing corrections
  that the LaTeX reference describes, `:`, `!`, `\triangle`, `\And` (with its two spaces), relations written next to
  `:`, `\And`, `\xrightarrow`, or `\xleftarrow` (as in `x := y`), and a sign written right after or before them (as in
  `x := -1`) are placed in a box (`m:box`)."
- `docs/WORD-BEHAVIOR.md`: the section "An ampersand with its spaces in a box (`\And`)" is written with this spec
  (Claude); no other docs change (README, USAGE).

Sources (probes under `probes/`):

- TeX (TeX Live 2024, pdfLaTeX, `amsmath,amssymb`): `tex-widths.tex` (box widths, `result-tex-widths.txt`),
  `tex-glyphs.tex` read by `tex-glyphs.py` (the dots glyph and the glue after them, `result-tex-glyphs.txt`).
  amsmath.sty: `\def\And{\DOTSB\;\mathchar"3026 \;}`, `\let\DOTSB\relax` (also `\DOTSI`, `\DOTSX`).
- Core: `core-omml.ps1` converts each line of a case file with a copied Core and writes the OMML (compact, or the
  `oMath` XML with `-Xml`) and the read-back. Cases `cases.txt`, `cases-writer.txt`, `cases-writer2.txt`,
  `cases-args.txt`, `cases-name.txt`, `cases-tag.txt`, `cases-extra.txt`, `cases-groups.txt`, `cases-function.txt`,
  `cases-q1q5.txt` (bare-argument hints and operands, after the decisions of section 9), `cases-bare.txt` (main only);
  results `result-*-main.txt` (main) and
  `result-*-proto.txt` (the prototype), `result-core-proto-xml.txt`, `result-extra-proto-xml.txt` and
  `result-groups-proto-xml.txt` (the XML of `cases.txt`, `cases-extra.txt` and `cases-groups.txt`). Every result file
  matches a rerun of `prototype.diff.txt` (revised after the decisions of section 9: the bare-argument refusal and
  the operand end; only `\sum\And b`, `\sin x\And y` and the two bare-argument hints of `cases.txt` changed).
  `suggestions.ps1` reads the inputs of 3.2 D (`result-suggestions-main.txt`, `result-suggestions-proto.txt`). `writer-refusal.ps1` writes the boxes of C6 with a copied
  Core (`result-writer-refusal.txt`). The macros of the `macros` rows are
  `\newcommand{\myop}{\DOTSB\bigoplus}\newcommand{\myimp}{\DOTSB\;\Longrightarrow\;}\newcommand{\myint}{\DOTSI\int}
  \newcommand{\myx}{\DOTSX x}\newcommand{\mybin}{\DOTSB x}`.
- `tools/compare/Compare-ConversionOutputs.ps1 -Readers`, main against the first prototype: 5732 inputs, 51588 cases,
  0 differ (`result-compare-prototype.txt`). The revision changes only inputs with `\And` or a hint, none of which are
  in those inputs.
- Word: `and-storage.ps1` (`result-and-storage.txt`), `and-editing.ps1` (`result-and-editing.txt`), `render.tsv`
  (`result-render.txt`); docs/WORD-BEHAVIOR.md, "An ampersand with its spaces in a box (`\And`)".

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change. net472, C# as now. Only inputs with
  `\And`, `\DOTSB`, `\DOTSI` or `\DOTSX` change (they were errors).
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3, and in the named files anything the change does not need. Also
  untouched: `LatexSymbols` tables (`\And` is not a symbol of `Characters`), the add-in, the probes and results under
  `.agents/tasks/`, past specs, `docs/WORD-BEHAVIOR.md`.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`: no list patterns.
  - In code, write U+2004 as `\u2004`, as the parser does today.
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1` ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
    that needs to know where an item ends asks the parser … instead of keeping its own table; token rules live in
    `LatexLexer`." The hints and `\And` are handled in the parser; `LatexDots` keeps reading raw tokens with
    `LatexLexer`.
  - "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes." No new recorder calls.
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". All changes
    are in Core.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." B covers Word's merged run; W1 and W2 check the
    read-back from Word; `RoundTrip` compares Word's form.
  - From "User documentation": describe the current behaviour for users; one feature per paragraph; the English and
    Japanese versions describe the same behaviour; no release-note wording.
- **Existing tests whose expectations change:** `LatexCompletionTests.OffersStrictNamesInOrdinalOrder` (V1): 623 →
  627 commands (`And`, `DOTSB`, `DOTSI`, `DOTSX`). The full Core suite against the prototype: 6818 of 6819 passed, this
  one failed; all other tests pass unchanged (first prototype, review; revised prototype, 6818 of 6819, the same one failing, rerun 2027-01-01).

## 5. Non-goals

- The two differences of 3.2 C (hints written directly, the thin space after `\DOTSX`), the refusal of hints as bare
  arguments (also through a macro, where LaTeX accepts `x^\myop`), the script placement and bare-argument reading of
  3.2 A, and `\And` in `\operatorname` names and `\tag` math.
- The thin space amsmath adds after low dots before a closing bracket (`\dots)`), and `\dotsi`'s `\!`.
- User macros judged by their definition (task 20270101-amsmath-dots, 3.2 C) stay so.
- Reading `\;\;\&\;\;` (no box) back as `\And`: equations converted before keep their spelling.
- Other amsmath commands (`\genfrac`, `\over`, `\substack`, the environments of the earlier plan) and any refactoring
  of the parser or the writer.

**Later note (2027-01-02)**: In the item "Other amsmath commands (`\genfrac`, `\over`, `\substack`, …)", `\genfrac` and `\over` were resolved in task 20270102-amsmath-fractions.

**Later note (2027-01-02)**: In the item "Other amsmath commands (`\genfrac`, `\over`, `\substack`, …)", `\substack` was resolved in task 20270102-amsmath-stacks.

**Later note (2027-01-02)**: In the item "Other amsmath commands (`\genfrac`, `\over`, `\substack`, …)", the part "the environments of the earlier plan" was resolved in task 20270102-amsmath-alignments.

## 6. Implementation freedom

- How `\And` enters the relation correction (a flag on `SequenceItem`, a class lookup, as in the prototype or
  otherwise), as long as 3.2 A holds for every case of section 7.
- How the writer recognises the box (in `Relation`, as in the prototype, or before it), as long as B holds.
- How the tests are grouped (theories or facts), as long as every case of section 7 is covered with its exact
  expectation.

## 7. Acceptance criteria

Expected values come from the prototype (`probes/result-core-proto.txt`, `result-core-proto-xml.txt`,
`result-extra-proto-xml.txt`, `result-writer-proto.txt`, `result-writer2-proto.txt`, `result-args-proto.txt`,
`result-name-proto.txt`, `result-groups-proto.txt`,
`result-groups-proto-xml.txt`, `result-function-proto.txt`, `result-q1q5-proto.txt`, `result-suggestions-proto.txt`,
`result-writer-refusal.txt`) and, for errors on main, `result-*-main.txt` and `result-tag-main.txt`. Notation in the tables: runs are written by their text, separated by spaces;
`·` is a U+2004 run; `B` is the `\And` box (`m:box` holding the runs U+2004, `&`, U+2004; no `m:boxPr`, except the
`m:ctrlPr` colour in a coloured scope, 3.2 A); `box(x)` an `m:box` holding the run `x`. Tests compare the XML exactly
(`XNode.DeepEquals`, as `AlignmentAmpersandTests` does), built from `result-core-proto-xml.txt`,
`result-extra-proto-xml.txt` and `result-groups-proto-xml.txt` for their cases. Strict inline conversion unless
stated.

**C1 — conversion of `\And` (theory, `AmsmathAndTests`):**

| Input | OMML (children of `m:oMath`) |
|---|---|
| `a\And b` | `a · B · b` |
| `x^{a\And b}` | `sSup(e(x), sup(a B b))` |
| `\And b` | `B · b` |
| `a\And` | `a · B` |
| `a=\And b` | `a · box(=) B · b` |
| `a\And=b` | `a · B box(=) · b` |
| `a+\And b` | `a box(+) · B · b` |
| `a\And+b` | `a · B · box(+) b` |
| `(\And b)` | `( B · b )` |
| `a,\And b` | `a , U+2009 B · b` |
| `a\And,b`, `a\And;b` | `a · B , U+2009 b`; `a · B ; U+2009 b` (review rerun of the first prototype; not in the case files) |
| `a\And\And b` | `a · B B · b` |
| `\sum\And b`, `\sum x\And y` | `nary(sub(), sup(), e()) · B · b`; `nary(sub(), sup(), e(x)) · B · y` |
| `\sin x\And y`, `\sin\And y`, `\log x\And y` | `func(fName(s i n), e(x)) · B · y`; `func(fName(s i n), e()) · B · y`; `func(fName(l o g), e(x)) · B · y` |
| `\lim_{x}\And y` | `func(fName(sSub(e(l i m), sub(x))), e()) · B · y` |
| `1:\And b` | `1 · box(:) B · b` |
| `a\And\implies b` | `a · B · box(⟹) · · b` (the U+2004 right before `box(⟹)` and the one right after it are `\implies`'s own `\;`; the last is the relation space) |
| `{\And}`, `a{\And}b`, `a\mathrm{\And}b` | `B`; `a B b`; `a B b` (in the third, the runs of `B` with `m:sty p`) |
| `{a\And}b`, `{\And b}`, `a\And)` | `a · B b`; `B · b`; `a · B )` |
| `a\And^2 b` | `a · box(sSup(e(U+2004 & U+2004), sup(2))) · b` |
| `\mathbf{a\And b}` | the runs of `a · B · b`, each with `m:sty b` (the three runs in `B` too) |
| `\textcolor{red}{a\And b}` | the runs of `a · B · b`, each red (`w:color FF0000`); `B` has `m:boxPr` with the red `m:ctrlPr`, as the box of `:` in `\textcolor{red}{a:b}` |
| `\scriptstyle a\And b` | `box(e(a B b))` with the script-size `argSz` the parser writes for `\scriptstyle` today (no `·` outside `B`) |
| `\frac{a\And b}{c}` | `f(num(a B b), den(c))` |
| `\begin{aligned}a\And b&=c\end{aligned}`, display | `eqArr(e(a · B · b & = c))` |
| `\begin{aligned}a&\And b\end{aligned}`, display | `eqArr(e(a & · B · b))` |
| `a\And b\tag{1}`, display | `eqArr` (with `maxDist 1`) `(e(a · B · b # ( 1 )))`, the number as `\tag{1}` gives today |
| `x^\And b`, `\hat\And b`, `\sqrt\And` | `sSup(e(x), sup(B)) b`; `acc(e(B)) b`; `rad(deg(), e(B))` |
| `a\And b`, approximate conversion | as strict, no approximation |
| `\text{\And}` | as on main (text `\And`) |

**C2 — dots (theory):** "C" is U+22EF and "L" U+2026 in the `m:t` text.

| Input | Dots | Other output |
|---|---|---|
| `a\dots\And b` | C | `a C · B · b` |
| `a\dots\DOTSB b`, `a\dots\DOTSI b` | C | `a C b` |
| `a\dots\DOTSX b` | L | `a L b` |
| `a\dots\DOTSB\;\Longrightarrow\;b` | C | as `a\cdots\;\Longrightarrow\;b` |
| `a\dots\myop b`, `a\dots\myimp b`, `a\dots\myint b`, `a\dots\mybin b`, macros of 3.3 Sources | C | — |
| `a\dots\myx b`, same macros | L | — |

**C3 — the hints produce nothing (theory):** each input gives the same OMML as the second: `a\DOTSB b` / `ab`;
`a\DOTSI b` / `ab`; `a\DOTSX b` / `ab`; `a\DOTSB=b` / `a=b`; `1:\DOTSB b` / `1:b`; `x^{\DOTSB}b` / `x^{}b`;
`x^{\DOTSB b}` / `x^{b}`; `\sqrt{\DOTSB b}` / `\sqrt{b}`; `\DOTSB` / `\!`; `{\DOTSB}` / `{\!}`; `a,\DOTSB b` / `a,b`;
`x^{\myop}b` / `x^{\bigoplus}b` and `\hat{\myop}b` / `\hat{\bigoplus}b` (macros of 3.3 Sources);
`\operatorname{a\DOTSB b}x` / `\operatorname{a\!b}x` (both `func(fName(a b), x)`, `result-name-proto.txt`).

**C4 — errors (theory):** `\operatorname{a\And b}x` → `MisplacedToken` at 15; `\tag{$a\And b$}`, display →
`MisplacedToken` at 5; `a\And b\tag{$a\And b$}`, display → `MisplacedToken` at 12. An input with an unknown command
next to them keeps its error (`a\And\foo` → `UnsupportedCommand` at 5, detail `\foo`). A hint as a bare argument →
`MisplacedToken` with an empty detail (`result-q1q5-proto.txt`): `x^\DOTSB b` at 2, `x_\DOTSI b` at 2, `\sqrt\DOTSB b`
at 5, `\sqrt[3]\DOTSX b` at 8, `\hat\DOTSB b` at 4, `\frac\DOTSB bc` at 5, `\mathrm\DOTSB b` at 7,
`\overline\DOTSB b` at 9; with the macros of 3.3 Sources, `x^\myop b` at 2, `\hat\myop b` at 4, `x^\myx b` at 2.

**C5 — read-back (theory with `RoundTrip(source, mode, expected)`):**

| Source | Written |
|---|---|
| `a\And b` | `a\And b` |
| `x^{a\And b}` | `x^{a\And b}` |
| `\And b` | `\And b` |
| `a\And` | `a\And` |
| `a=\And b` | `a=\And b` |
| `a\And=b` | `a\And=b` |
| `a+\And b` | `a+\And b` |
| `a\And+b` | `a\And+b` |
| `(\And b)` | `(\And b)` |
| `a,\And b` | `a,\And b` |
| `a\And\And b` | `a\And\And b` |
| `\sum\And b` | `\sum\And b` |
| `\sum x\And y` | `\sum x\And y` |
| `\sin x\And y` | `\sin x\And y` |
| `\lim_{x}\And y` | `\lim_{x}\And y` |
| `1:\And b` | `1:\And b` |
| `a\dots\And b` | `a\cdots\And b` |
| `a\ldots\And b` | `a\ldots\And b` |
| `a\And^2 b` | `a\And^{2}b` |
| `a\And_1^2 b` | `a\And_{1}^{2}b` |
| `{\And}` | `\And` |
| `a{\And}b` | `a{\And}b` |
| `a\;{\And}z\;b` | `a\;{\And}z\;b` |
| `a\;\And\;b` | `a\;\And\;b` |
| `{a\And}b` | `a\;{\And}b` |
| `a\And)` | `a\And)` |
| `\mathbf{a\And b}` | `\mathbf{a\;}\mathbf{\And}\mathbf{\;b}` |
| `\textcolor{red}{a\And b}` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b` |
| `a\textcolor{red}{\And}b` | `a{\color[HTML]{FF0000}\And}b` |
| `\frac{a\And b}{c}` | `\frac{a\And b}{c}` |
| `\left(a\And b\right)` | `\left(a\And b\right)` |
| `\stackrel{a}{\And}b` | `\overset{a}{\And}b` |
| `\hat\And b` | `\hat{\And}b` |
| `a\And\not=b` | `a\And\neq b` |
| `a\And\implies b` | `a\And\;\Longrightarrow\;b` |
| `a\;\;\&\;\;b` | `a\;\;\&\;\;b` (as on main) |
| `\begin{aligned}a\And b&=c\end{aligned}`, display | "`\begin{align*}`" LF "`  a\And b &= c`" LF "`\end{align*}`" |
| `\begin{aligned}a&\And b\end{aligned}`, display | "`\begin{align*}`" LF "`  a & \And b`" LF "`\end{align*}`" |
| `\begin{cases}a\And b&c\\d&e\end{cases}`, display | "`\begin{cases}`" LF "`  a\And b & c\\`" LF "`  d & e`" LF "`\end{cases}`" |
| `a\And b\tag{1}`, display | `a\And b\tag{1}` |
| `a\dots\DOTSB b` | `a\cdots b` |

**C6 — a box that is not `\And` (fact):** `OmmlLatexWriter.Write` of `a`, an `m:box` holding one run U+2004 `&z`
U+2004 (as Word leaves it after a `z` is typed into the box; `result-and-editing.txt` E5), `b` throws
`OmmlNotWritableException` with `Construct` (and message) `m:t`, as main does for it and for `box(&z)` (`writer-refusal.ps1`,
`result-writer-refusal.txt`).

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C6 | as above | as above | R1–R4 | Automated |
| C7 | `LatexCompletionTests` V1 | 627 commands; `And`, `DOTSB`, `DOTSI`, `DOTSX` offered | R1, R4 | Automated |
| C8 | `ReferenceConsistencyTests` and `DocumentLinksTests` with the new text | pass | R6 | Automated |
| C10 | `LatexSuggestionsTests`: the inputs of 3.2 D | the suggestions (in that order) and corrections of the table's last column | R5 | Automated |
| C9 | The full Core suite | every existing test passes unchanged, except the count of C7 (section 4), so every equation the existing writer tests read back reads back as on main | R3, R5 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | every differing case has an input containing `\And`, `\DOTSB`, `\DOTSI` or `\DOTSX` as a control word (the string literals of the new tests), and the candidate's result for it is not an `UnsupportedCommand` error naming one of these four; no other case differs (the tool reads the inputs from the working tree's tests; before the new tests, main against the prototype: 0 differ, 3.3 Sources) | R1, R5 | Automated (Claude) |
| V2 | Claude: `probes/core-omml.ps1` with the implementation's Core on `cases.txt` (with the macros of 3.3; also with `-Xml`), `cases-writer.txt`, `cases-writer2.txt`, `cases-args.txt`, `cases-name.txt`, `cases-extra.txt` (with `-Xml`), `cases-groups.txt` (with and without `-Xml`), `cases-function.txt`, `cases-q1q5.txt`; `suggestions.ps1` | identical to the prototype's `result-core-proto.txt`, `result-core-proto-xml.txt`, `result-writer-proto.txt`, `result-writer2-proto.txt`, `result-args-proto.txt`, `result-name-proto.txt`, `result-extra-proto-xml.txt`, `result-groups-proto.txt`, `result-groups-proto-xml.txt`, `result-function-proto.txt`, `result-q1q5-proto.txt`, `result-suggestions-proto.txt` | R1–R5 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, new rows (inline unless stated; no expected text unless given): R96 `a\And b`; R97 `a=\And b`; R98 `a+\And b`; R99 `x^{a\And b}`; R100 `\begin{aligned}a\And b&=c\\d&=e\end{aligned}`, display → "`\begin{align*}`" LF "`  a\And b &= c\\`" LF "`  d &= e`" LF "`\end{align*}`"; R101 `a\And b\tag{1}`, display; R102 `\color{red}a\And b` (`\textcolor` gives the box an `m:ctrlPr` colour that the written `\color[HTML]` spelling does not, as for `:` on main, so a `\textcolor` source would not be unchanged; changed by the human on 2027-01-01) → `\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b`; R103 `a\ldots\And b`; R104 `a\dots\DOTSB b` → `a\cdots b` | each row passes (read back, replaced, equation and document unchanged) | R3 | Automated (Claude, Word) |
| W2 | Claude, Word closed, test automation build of the implementation: `probes/and-storage.ps1` and `probes/and-editing.ps1` run through `Invoke-OnOwnDesktop.ps1` | `result-and-storage.txt` and `result-and-editing.txt` unchanged (`git diff --exit-code` on the two files) | R1, R3 | Automated (Claude, Word) |

**Later note (2027-01-01)**: In row W1 of the table above, R102's note that `\textcolor` gives the `\And` box an `m:ctrlPr` colour the written `\color[HTML]` spelling does not was resolved in task 20270102-color-box-control (issue #95): the converter gives its boxes no `m:ctrlPr`, and `\textcolor{red}{a\And b}` reads back and is replaced unchanged (R107 of `Test-EditorReadBack.ps1`).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Claude then runs V1 and V2 (section 7) with main's Core built outside the repository (`git archive main
CorrectEqn.Core Compatibility`) and the implementation's Core, each copied to a scratch folder before it is loaded.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, then run:

1. `Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1 -Configuration Release`;
2. every script of DEVELOPMENT.md "Story conversion checks", `Test-EditorReadBack.ps1` with W1 included;
3. W2;
4. a rebuild of the normal Release, and `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None open. Decided by the human on 2027-01-01:

- Q1 (accept the hints, although task 20270101-amsmath-dots had kept them unsupported): accepted, with the two
  differences of 3.2 C documented. A hint as a bare argument would change the structure of the equation against
  LaTeX (`x^\DOTSB b` is `x^b` in LaTeX), so it is refused rather than read as an empty argument (3.2 C, C4).
- Q2: `\And` is added to DEVELOPMENT.md, "Spacing corrections in the output" (3.3).
- Q3: "the next two paragraphs" becomes "the next three paragraphs" in both references (3.3).
- Q4: the changed suggestions and corrections are accepted and tested (3.2 D, C10).
- Q5: `\And` ends a function's or large operator's operand like the other relations (3.2 A, C1, C5).
- Q6: the hint sentences form their own paragraph after the `\dots` paragraph (3.3).
