# `\dots` chooses low or centred dots as amsmath does

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270101-amsmath-dots
- Branch: agents/amsmath-dots

---

## 1. Objective

Issue #34: `\dots` always converts to low dots (U+2026). amsmath, which CorrectEqn follows elsewhere, chooses the
dots from the token after `\dots`: centred dots before `+`, `=`, a binary operator, a relation, `\not` or a large
operator, low dots elsewhere. `a_1+\dots+a_n` therefore converts to low dots where LaTeX shows centred dots. After
this task `\dots` gives the dots that pdfLaTeX with amsmath gives, and the LaTeX written back from an equation keeps
low dots low (it writes `\ldots` where `\dots` would give centred dots).

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261228-hash-in-rows`, §5, the item "`\textbf` / `\textit` read-back (#44), `%` in macros (#45), `\dots` (#34).":
  the `\dots` part.
- `20261228-operatorname-argument`, §5, the item "`\text{…}` and its escapes (issue #38), `\dots` choosing its dots
  (issue #34).": the `\dots` part.
- `20261231-script-letter-number`, §5, the item "Issues #34, #44, #62, #64–#68.": #34 only.
- `20261231-content-controls`, §5, the item "Issue #86 (…), and issues #34, #44, #62, #64.": #34 only.
- `20261231-display-trailing-text`, §5, the item "Issues #34, #44, #62, #86.": #34 only.
- `20261231-writer-remaining-gaps`, §5, the item "Issues #34 and #86.": #34 only.
- `20261231-writer-roundtrip-gaps`, §5, the item "Issues #34 and #86.": #34 only.
- `20261228-align-ampersand`, §5, the item "`\text{…}` escapes (#38), `\And` (amsmath, waits for this issue), `\dots`
  (#34).": the `\dots` part.

Not resolved here: `20261227-amsmath-names`, §5, "`\DOTSB`, `\DOTSI`, `\DOTSX` (need `\dots` to follow amsmath,
issue #34)" (Q3), and the `\And` part of the `20261228-align-ampersand` item above.

## 2. Requirements

- R1: `\dots` in math converts to U+22EF MIDLINE HORIZONTAL ELLIPSIS when the token after it centres the dots by the
  rule of 3.2, and to U+2026 HORIZONTAL ELLIPSIS otherwise, in strict and approximate conversion, in every place math
  is read (paste, the LaTeX editor, find in structure mode).
- R2: The rule gives the dots pdfLaTeX with amsmath and amssymb gives (TeX Live 2024), for every symbol command
  CorrectEqn supports, the typed characters TeX reads in math, and the contexts of section 7 TeX accepts, except the
  three cases of 3.2 C (user macros, commands left out by approximate conversion, the approximations `\smallint` and
  `\pmb{…}`).
- R3: Every equation the writer reads back on main still reads back, and the LaTeX it writes converts to the same
  equation: U+2026 is written `\dots`, or `\ldots` where `\dots` would give centred dots.
- R4: Nothing else changes: other dots commands, errors and their positions, approximations, and the conversion output for
  every input without `\dots` (the read-back changes only as R3 and 3.2 B say).
- R5: The LaTeX reference (English and Japanese) states the rule and the read-back spelling.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change.

### 3.2 Behavioural contract

#### A. Which dots `\dots` gives (parser)

`\dots` gives centred dots (U+22EF) when its next token centres them, and low dots (U+2026) otherwise. The run is
otherwise as today (one `m:r`, the style and colour of its scope).

**The next token** is the token that follows `\dots` in the source the parser reads (after macro expansion and
approximation, see C), skipping spaces, line breaks and comments as the parser already does. It is read as a raw
token: inside a `\sqrt[…]` degree, `\leftroot` and `\uproot` are the next token (they give low dots), not dropped.
Two places have no next token, which gives low dots:

- `\dots` read as a command's argument without braces (`\hat\dots+b`, `\frac\dots2+b`, `x^\dots+b`, `\mathrm\dots+b`):
  nothing follows it inside that argument.
- the end of the input, of a group or of an argument (`{a\dots}+b`, `x^{\dots}+b`, `a\dots`).

**Tokens that centre the dots:**

1. A typed character whose class `LatexSymbols.ClassOf` gives as `Bin` or `Rel`: `+ - * = < > :`, the minus sign
   U+2212, and every character of `LatexSymbols.RelationCharacters` (`≤`, `→`, …). Other typed characters give low
   dots: `, ; . | / ( ) [ ] ! ? '`, letters, digits, and typed signs that `ClassOf` does not class as `Bin` or
   `Rel`, such as `×`, `±` and `·`.
2. `\not`.
3. A command of `LatexSymbols.Characters` whose class (`LatexSymbols.ClassOf`) is `Bin` or `Rel`, except these twelve,
   which give low dots as in LaTeX (Q1): `\neq \ne \cong \notin \bowtie \models \uparrow \downarrow \Uparrow
   \Downarrow \updownarrow \Updownarrow`. `\implies`, `\iff`, `\impliedby`, `\mid`, `\to` and the other arrows centre
   the dots.
4. A large operator, every command of `LatexSymbols.Nary`: `\sum \prod \coprod \int \iint \iiint \iiiint \oint \bigcup
   \bigcap \bigoplus \bigotimes \bigodot \bigsqcup \biguplus \bigvee \bigwedge`.
5. `\boldsymbol` or `\bm`: the rule is applied to the token after it, or, when that token is `{`, to the first token
   inside the braces, repeated while that token is again `\boldsymbol` or `\bm`. `\boldsymbol{+}`, `\boldsymbol +`
   and `\bm{\sum}` centre the dots; `\boldsymbol{a}` and `\boldsymbol{{+}}` do not. (LaTeX with the bm package
   stops with an error on `\dots\bm{…}`; `\bm` follows `\boldsymbol` here. pdfLaTeX also stops with an error on
   `\dots\boldsymbol{{+}}` and `\dots\boldsymbol{\boldsymbol{+}}`.)

Every other token gives low dots: every other command (`\mathbf`, `\mathrm`, `\left`, `\big(`, `\bigm|`, `\lim`,
`\operatorname`, `\frac`, `\text`, `\color`, `\textcolor`, spacing commands such as `\,` `\ ` `~` `\quad`, style
switches, `\label`, `\ldots`, `\cdots`, `\dots`, `\xrightarrow`, `\overset`, `\stackrel`, …), `{`, `}`, `&`, `\\`,
`^`, `_`.

The rule applies wherever `\dots` is read as math, also in the name of `\operatorname{…}` / `\operatorname*{…}` /
`\operatornamewithlimits{…}` (`\operatorname{a\dots+b}` holds the name “a⋯+b”) and in math inside `\tag{…}`. In
`\text{…}` and the other text arguments `\dots` stays text as typed, as today.

Unchanged: `\ldots`, `\hdots`, `\mathellipsis`, `\dotsc` and `\dotso` give U+2026; `\cdots`, `\dotsb`, `\dotsm` and
`\dotsi` give U+22EF.

The lookahead never fails and has no effect of its own: errors, their kinds and positions, the recorded
approximations, and the structure recorder of the find panel are as on main (`a\dots\boldsymbol` →
`MissingArgument` at 17, `a\dots\boldsymbol{` → `UnbalancedGroup` at 18, as on main).

#### B. Read-back (writer)

U+22EF is written `\cdots`, as today. U+2026 in math is written `\dots`, except where `\dots` would give centred dots
by A in the LaTeX the writer writes; there it is written `\ldots` (Q2). The decision is made on the written text,
after the writer's own spelling of what follows: `{a\dots}+b` reads back as `a\ldots+b`, `a\ldots\cdotp b` as
`a\ldots\centerdot b`, `a\ldots\le b` as `a\ldots\leq b`, `a\ldots\not=b` as `a\dots\neq b`. U+2026 in text
(`\text{a…+b}`) is written as today.

The writer's existing check (convert the written LaTeX and compare) is unchanged and still decides every other
spelling.

#### C. Macros and approximations

The rule reads the source after macros and approximations are expanded. Most approximations agree with LaTeX: `\dots`
before `\smallsetminus`, `\lhd` or `\idotsint` gives centred dots. Three cases differ from LaTeX, and stay so
(section 5; the third by Q6):

- A user macro is replaced by its definition, so `\dots` before `\newcommand{\plus}{+}`'s `\plus` gives centred
  dots, and before `\newcommand{\lee}{\le}`'s `\lee` too; LaTeX gives low dots before a macro unless its definition
  starts with `\mathbin`, `\mathrel`, `\not`, `\DOTSB` or `\DOTSI`.
- In approximate conversion, a command that is left out (`\hfill`, `\vspace{…}`) is skipped: `a\dots\hfill+b` gives
  centred dots, where LaTeX gives low dots. `\leftroot` and `\uproot` in a `\sqrt[…]` degree are not skipped (A).
- In approximate conversion, an approximation whose replacement centres the dots where the original command does
  not: `\smallint` (replaced by `\int`) and `\pmb{…}` (replaced by `\boldsymbol{…}`). `a\dots\smallint b` and
  `a\dots\pmb{+}b` give centred dots, where LaTeX gives low dots. The other entries of `LatexApproximations`, apart
  from the left-out commands above, give the dots LaTeX gives (3.3, Sources).

### 3.3 Structure

- Core only:
  - `CorrectEqn.Core/Parsing/LatexParser.cs` (and `LatexParser.Functions.cs` for function names): the choice in A.
  - `CorrectEqn.Core/Writing/OmmlLatexWriter.cs`: B.
  - The predicate of A (which tokens centre the dots, the twelve exceptions and the `\boldsymbol` / `\bm` rule) exists
    once and is used by both the parser and the writer. The writer reads the tokens after `\dots` with `LatexLexer`
    (`SkipTrivia`, `ControlSequenceEnd`), not with a tokenizer of its own.
- Tests: `CorrectEqn.Core.Tests` (new test class `Conversion/AmsmathDotsTests.cs`; writer cases in
  `Writing/OmmlLatexWriterTests.cs` with the existing `RoundTrip` helper).
- Word check: `tools/word-checks/Test-EditorReadBack.ps1`, rows R87–R95 (section 7, W1); the synopsis says R1-R95.
- Docs, `docs/LATEX-REFERENCE.md` and `docs/LATEX-REFERENCE.ja.md`, Supported LaTeX:
  - In the paragraph that starts "`\liminf`, `\limsup` and the amsmath names" (Japanese: 「`\liminf`・`\limsup` と
    amsmath の」), replace the last sentence's end "and `\dots`." with "and `\dots` (or `\ldots`, as described
    below)."; Japanese: 「小文字のアクセントと `\dots` になります。」 → 「小文字のアクセントと `\dots`（下の段落の場合は
    `\ldots`）になります。」
  - A new paragraph right after it:

    English: "`\dots` chooses its dots from the token after it, as in LaTeX with amsmath. It gives centred dots
    (like `\cdots`) before `+`, `-`, `*`, `=`, `<`, `>`, `:`, a binary operator or relation command (such as `\times`,
    `\cdot`, `\le`, `\in`, `\mid`, `\to` or `\implies`), `\not`, a large operator (such as `\sum`, `\prod`,
    `\bigcup` or `\int`), and such a token written as `\boldsymbol{…}` or `\bm{…}`. It gives low dots (like
    `\ldots`) everywhere else: before `,`, letters, digits, brackets, other commands (also `\xrightarrow`, `\xleftarrow`,
    `\bigm|`, `\stackrel` and `\overset`, which act as relations), at the end of a group, and as a command's
    argument written without braces (`\hat\dots`). As in LaTeX, `\neq`, `\ne`, `\cong`, `\notin`,
    `\bowtie`, `\models` and the vertical arrows `\uparrow`, `\downarrow`, `\Uparrow`, `\Downarrow`, `\updownarrow`
    and `\Updownarrow` give low dots. Typed relation characters such as `≤` and `→` and the minus sign `−` give
    centred dots; other typed characters, such as `×`, give low dots. Macros are expanded first, so `\dots` before a
    macro follows the macro's definition. `\ldots`, `\hdots`, `\mathellipsis`, `\dotsc` and `\dotso` always give low
    dots, and `\cdots`, `\dotsb`, `\dotsm` and `\dotsi` centred dots. An equation read back into LaTeX shows centred
    dots as `\cdots`, and low dots as `\dots`, or as `\ldots` where `\dots` would give centred dots
    (`a+\ldots+b`)."

    Japanese: 「`\dots` は、amsmath を使った LaTeX と同じく、直後のトークンで点の種類を決めます。`+`・`-`・`*`・`=`・
    `<`・`>`・`:`、二項演算子や関係のコマンド（`\times`・`\cdot`・`\le`・`\in`・`\mid`・`\to`・`\implies` など）、
    `\not`、大型演算子（`\sum`・`\prod`・`\bigcup`・`\int` など）の前と、これらを `\boldsymbol{…}`・`\bm{…}` で
    書いたものの前では中央の点（`\cdots` と同じ）になります。それ以外、たとえば `,`・文字・数字・括弧・ほかのコマンド
    （関係として働く `\xrightarrow`・`\xleftarrow`・`\bigm|`・`\stackrel`・`\overset` を含む）の前、グループの終わり、
    波括弧なしで書いたコマンドの引数（`\hat\dots`）ではベースライン上の点（`\ldots` と同じ）になり
    ます。LaTeX と同じく、`\neq`・`\ne`・`\cong`・`\notin`・`\bowtie`・`\models` と縦の矢印 `\uparrow`・
    `\downarrow`・`\Uparrow`・`\Downarrow`・`\updownarrow`・`\Updownarrow` の前ではベースライン上の点です。直接入力した
    関係の文字（`≤`・`→` など）とマイナス記号 `−` の前では中央の点、それ以外の直接入力した文字（`×` など）の前では
    ベースライン上の点です。マクロは先に展開されるため、マクロの前の `\dots` はマクロの定義の内容で決まります。`\ldots`・
    `\hdots`・`\mathellipsis`・`\dotsc`・`\dotso` は常にベースライン上の点、`\cdots`・`\dotsb`・`\dotsm`・`\dotsi` は常に
    中央の点です。数式を LaTeX に戻したときは、中央の点は `\cdots`、ベースライン上の点は `\dots` になり、`\dots` では中央の
    点になる位置では `\ldots` になります（`a+\ldots+b`）。」
  - Approximate conversion section: a new paragraph after the list of substitutions, directly before
    "## Not supported" (Q4 a):
    English: "`\dots` before `\hfill` or `\vspace{…}`, which approximate conversion leaves out, chooses its dots
    from the token after that command. Before `\smallint` and `\pmb{…}`, `\dots` chooses its dots as before their
    replacements `\int` and `\boldsymbol{…}`: `a\dots\smallint b` gives centred dots, where LaTeX gives low dots.";
    Japanese: 「近似変換で取り除かれる `\hfill`・`\vspace{…}` の前の `\dots` は、そのコマンドの次のトークンで点の
    種類を決めます。`\smallint`・`\pmb{…}` の前の `\dots` は、置き換え先の `\int`・`\boldsymbol{…}` の前と同じ点に
    なります。たとえば `a\dots\smallint b` は、LaTeX ではベースライン上の点ですが、中央の点になります。」 (Not
    "every command left out": `\leftroot` and `\uproot`, also left out, are the next token themselves, 3.2 A.)
  - Each code span stays on one line in both documents (`ReferenceConsistencyTests` reads code spans per line).
- No change to README, USAGE, DEVELOPMENT.md or WORD-BEHAVIOR.md (no new Word behaviour is relied on; the Word
  probe of section 7 only confirms the read-back).

Sources (probes under `probes/`):

- TeX: `tex-make.py`, `tex-make-rest.py` and `tex-parse.py` compile one `\hbox{$…$}` per case with pdfLaTeX (TeX Live
  2024, `amsmath,amssymb`; the second set also `mathtools,cancel,nicefrac,xfrac,mathcomp,xcolor`) and read the first
  dots glyph from `\showbox` (cmmi `:` low, cmsy `^^A` centred). Cases: `dots-next.txt`, `tex-cases-symbols.txt` (every
  command of `Characters` and `Nary`, from `vocabulary.txt`), `tex-cases-rest.txt` (every other strict command and
  contexts), `tex-cases-arguments.txt`, `tex-cases-root-degree.txt`; results `result-tex.txt`,
  `result-tex-arguments.txt`, `result-tex-root-degree.txt`; the names that centre in `tex-centred-names.txt` (280) and
  those that do not in `tex-low-names.txt` (162). `tex-cases-unicode.txt` was run with LuaLaTeX and unicode-math for
  reference only (typed `×` centres there; `\cong` and `\uparrow` centre and `\sum` does not, so the engines differ).
  physics2 redefines `\mid` (low dots); the rule follows LaTeX without physics2.
  `tex-parse.py` does not flag TeX errors (the `! OK.` that `\showbox` writes hides them), so the result files list a
  glyph for cases that stopped with an error. A rerun of the case sets that reads the errors found them in
  `\color`, `\textcolor` (the first set has no xcolor), `\omicron`, `\nolimits`, `\middle`, the `\ab` family
  (`tex-make-rest.py` loads no physics2, so `\usephysicsmodule` is undefined), `\bm{…}` (no bm),
  `\boldsymbol{{+}}`, and, in `tex-cases-arguments.txt`, `x^\dots+b`, `x_\dots=b` and `\sqrt\dots+b` ("Missing {
  inserted"); `\dots\boldsymbol{\boldsymbol{+}}` exceeds TeX's input stack.
- Prototype: `prototype.diff.txt`. `core-convert.ps1` and `core-convert-modes.ps1` convert and write back; results
  `result-core-*.txt`, `result-writer-cases-*.txt`, `result-root-degree-*.txt`, `result-core-errors-*.txt`.
  Against `result-tex.txt` the prototype agrees on 819 of the 820 cases it converts in strict conversion (TeX errors
  included; commands that need approximate conversion, such as `\smallint` and `\pmb`, are not among them); the
  other is `a\dots\bm{+}b`, where TeX had no bm package (`\bm` undefined) and with bm stops with an error. Against
  `result-tex-arguments.txt` it agrees on 17 of the 20 cases it converts; the other three are the TeX errors
  `x^\dots+b`, `x_\dots=b` and `\sqrt\dots+b` (the prototype gives low dots, 3.2 A).
- Approximations: `tex-cases-approximations.txt` (`a\dots\X b` for every entry `\X` of `LatexApproximations`
  without an argument, `a\dots\X{+}b` for those with one, `a\dots\vspace{1em}+b`, `a\dots\hfill b`) with pdfLaTeX
  (`amsmath,amssymb,mathtools,textcomp`; `result-tex-approximations.txt`) and with `core-convert-modes.ps1` in
  approximate conversion (`core-cases-approximations.txt`, `result-core-approximations-*.txt`). They agree except
  `\smallint` and `\pmb{+}` (LaTeX low, prototype centred, 3.2 C) and `\vspace` (3.2 C). `\tcdigitoldstyle` is
  undefined in math in LaTeX (an error; the glyph read is low, as the prototype gives).
- Word: `word-cases.txt` saved and reopened in hidden Word by `word-roundtrip.ps1` of task
  20261231-writer-roundtrip-gaps (Word 16.0, the prototype's Core) and written back by its `core-writeback-saved.ps1`:
  `result-word-prototype.txt` (all 25 read back), `result-word-main.txt` (main's writer on the same saved documents).
- Prototype tests: `prototype-tests.diff.txt` (the C2 sweep, the C5 cases with `RoundTrip`, and `\tag{$a\dots+b$}`,
  which holds ⋯): 31 of 31 passed.

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change. net472, C# as now. Equations converted
  before keep their characters; only new conversions of `\dots` change (R1), and read-back spells U+2026 `\ldots`
  where B says so.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3 (except the file that holds the predicate, wherever section 6 lets it
  live), and in the named files anything the change does not need. Also untouched: `LatexSymbols` tables (the twelve
  exceptions may be a new set next to the predicate), the add-in, the probes and results under `.agents/tasks/`, past
  specs.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`: no list patterns.
  - In code, write U+2026 and U+22EF as `\u2026` / `\u22EF` escapes with the Unicode name in a trailing comment.
    (DEVELOPMENT.md asks this for lookup tables: "In lookup tables, write characters that cannot be told apart by
    eye … as `\uXXXX` escapes with the Unicode name in a trailing comment." This task applies it to these two
    characters in code.)
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1` ASCII
    (write U+2212 and similar as `[char]0x2212` if needed; the rows of W1 need none).
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
    that needs to know where an item ends asks the parser … instead of keeping its own table; token rules live in
    `LatexLexer`." The writer only needs the next token, which it reads with `LatexLexer`; the predicate is shared
    (3.3), not copied.
  - "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes." The lookahead calls no recorder
    and records no approximation (A).
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". All changes
    are in Core.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." W1 and W2 check the read-back from Word; `RoundTrip`
    compares Word's form.
  - From "User documentation": describe the current behaviour for users; one feature per paragraph; the English and
    Japanese versions describe the same behaviour; no release-note wording.
- **Existing tests whose expectations change:** none. The full Core suite passed against the prototype, 6685 of 6685
  (one earlier run failed `LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions` with `Assert.Same`
  and passed on rerun, unrelated to this change). `tools/compare/Compare-ConversionOutputs.ps1 -Readers`, main
  against the prototype: 5554 inputs, 49986 cases, 0 differ (`result-compare-prototype.txt`).

**Later note (2027-01-02)**: In the item "Existing tests whose expectations change", the intermittent failure of `LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions` was resolved in task 20270102-vocabulary-test-race (issue #99).

## 5. Non-goals

- `\DOTSB`, `\DOTSI`, `\DOTSX` stay unsupported (`UnsupportedCommand`, as on main) (Q3).
- User macros are judged by their definition, not as LaTeX judges a macro (C); dropped commands in approximate
  conversion are skipped (C); `\smallint` and `\pmb{…}` in approximate conversion are judged by their replacements
  (C, Q6).
- Typed characters other than those of A.1 (typed `×`, `±`, `·`) give low dots, as in pdfLaTeX, where unicode-math
  gives centred dots.
- `\dots` in text (`\text{…}`), `\textellipsis`, `\hdotsfor`, `\And`, the bold dots of `\boldsymbol` (amsmath makes
  the dots bold only inside `\boldsymbol{…}`, which CorrectEqn's scope already does).
- Changing how earlier equations look: an equation converted before keeps U+2026 and reads back as `\ldots` where B
  says so.
- Issue #86 and any other refactoring of the parser or the writer.

**Later note (2027-01-01)**: In the item "Issue #86 and any other refactoring of the parser or the writer.", issue #86 was resolved in task 20270101-inline-control-insertion (issue #86).

**Later note (2027-01-01)**: The item "`\DOTSB`, `\DOTSI`, `\DOTSX` stay unsupported (`UnsupportedCommand`, as on main) (Q3)." was resolved in task 20270101-amsmath-and: the hints are accepted and produce nothing, and are refused as a bare argument.

**Later note (2027-01-01)**: In the item "`\dots` in text (`\text{…}`), `\textellipsis`, `\hdotsfor`, `\And`, …", the `\And` part was resolved in task 20270101-amsmath-and.

**Later note (2027-01-02)**: In the item "`\dots` in text (`\text{…}`), `\textellipsis`, `\hdotsfor`, `\And`, …", `\hdotsfor` was resolved in task 20270102-amsmath-alignments (approximate conversion).

## 6. Implementation freedom

- Where the predicate lives (a static method of the parser, `LatexSymbols`, or a new internal class in
  `CorrectEqn.Core/Latex`), its name, and how the parser tells the bare-argument case apart (the prototype uses a flag
  set by `Argument`).
- How the writer finds `\dots` in its text (a pass over the rendered text, as in the prototype, or a decision while
  rendering), as long as B holds and the next token is read with `LatexLexer`.
- How the tests are grouped (theories or facts), as long as every case of section 7 is covered with its exact
  expectation.

## 7. Acceptance criteria

Expected values come from the prototype (`result-core-cases-prototype.txt`, `result-writer-cases-prototype.txt`,
`result-core-prototype.txt`, `result-root-degree-prototype.txt`, `result-word-prototype.txt`; the C1 rows of
`\operatorname*` / `\operatornamewithlimits`, typed `≠` / `↑`, `\hfill` / `\vspace`, `\idotsint` and `\tag` from
`core-convert-modes.ps1` on `core-cases-review.txt`, `result-core-cases-review-prototype.txt`; the `\smallint` /
`\pmb` row from `result-core-approximations-prototype.txt`); the
TeX column from `result-tex*.txt`, or, where those lack the case or hide a TeX error (3.3, Sources), from a rerun
with pdfLaTeX (TeX Live 2024, `amsmath,amssymb`, the row's macros, xcolor for `\color`). "C" is U+22EF and "L"
U+2026, in the order they appear in the equation's `m:t` text. Strict inline conversion with no macros unless stated.

**C1 — conversion (theory, `AmsmathDotsTests`):**

| Input | TeX | Dots |
|---|---|---|
| `a_1+\dots+a_n` | C | C |
| `a\dots=b` | C | C |
| `a\dots\implies b` | C | C |
| `\int\dots\int` | C | C |
| `x_1,\dots,x_n` | L | L |
| `a\dots b` | L | L |
| `a\dots +b` | C | C |
| `a\dots%c` + LF + `+b` | C | C |
| `a\dots{}+b` | L | L |
| `a\dots~+b` | L | L |
| `a\dots\ +b` | L | L |
| `a\dots\,+b` | L | L |
| `{a\dots}+b` | L | L |
| `a\dots` | L | L |
| `\dots+b` | C | C |
| `a\dots\dots+b` | L (first) | L C |
| `a\dots\not=b` | C | C |
| `a\dots\neq b`, `a\dots\ne b`, `a\dots\cong b`, `a\dots\notin b`, `a\dots\uparrow b` | L | L |
| `a\dots\mid b`, `a\dots\le b`, `a\dots\times b`, `a\dots\sum b`, `a\dots\iiiint b` | C | C |
| `a\dots\boldsymbol{+}b`, `a\dots\boldsymbol +b`, `a\dots\boldsymbol{\sum}b` | C | C |
| `a\dots\bm{+}b`, `a\dots\boldsymbol{\boldsymbol{+}}b` | (TeX error) | C |
| `a\dots\boldsymbol{{+}}b` | (TeX error) | L |
| `a\dots\boldsymbol{a}b`, `a\dots\mathbf{+}b` | L | L |
| `a\dots\left(b\right)`, `a\dots\big(b`, `a\dots\lim b`, `a\dots\frac12`, `a\dots\color{red}+b`, `a\dots\text{a}` | L | L |
| `a\dots\ldots` | L | L L |
| `a\dots\cdots` | L (first) | L C |
| `a\dots(b`, `a\dots\|b` (the source is `a\dots`, U+007C VERTICAL LINE, `b`; the backslash before the line only escapes the table's column separator), `a\dots;b` | L | L |
| `\dots^2+b`, `\hat\dots+b`, `\frac\dots2+b` | L | L |
| `x^\dots+b` | (TeX error) | L |
| `x^{\dots+}b` | C | C |
| `\operatorname{a\dots+b}x` | C | name text “a⋯+b” |
| `\operatorname{a\dots,b}x` | L | name text “a…,b” |
| `\operatorname*{a\dots+b}x`, `\operatornamewithlimits{a\dots+b}x` | C | name text “a⋯+b” |
| `\mathrm{a\dots+b}`, `\boldsymbol{a\dots+b}` | C | C |
| `\begin{aligned}a\dots&=b\\c\dots\\d\end{aligned}`, display | L, L | L L |
| `a\dots−b` (U+2212), `a\dots≤b`, `a\dots→b` | — | C |
| `a\dots≠b` (U+2260), `a\dots↑b` (U+2191) | — | C |
| `a\dots×b` (U+00D7) | — | L |
| `a\dots\plus b`, macros `\newcommand{\plus}{+}` | (L) | C |
| `a\dots\lee b`, macros `\newcommand{\lee}{\le}` | (L) | C |
| `a\dots\cm b`, macros `\newcommand{\cm}{,}` | L | L |
| `a\dots\smallsetminus b`, `a\dots\lhd b`, approximate | C | C |
| `a\dots\idotsint b`, approximate | C (first) | C C |
| `a\dots\hfill+b`, `a\dots\vspace{1em}+b`, approximate | L | C |
| `a\dots\smallint b`, `a\dots\pmb{+}b`, approximate (Q6) | L | C |
| `a\dots\tag{$a\dots+b$}`, display | — | L C (body, then the tag's text) |
| `a\ldots+b`, `a\hdots+b`, `a\mathellipsis+b`, `a\dotso+b`, `a\dotsc+b` | L | L |
| `a\cdots,b`, `a\dotsb,b`, `a\dotsm b`, `a\dotsi b` | C | C |
| `\text{a\dots+b}` | — | text “a\dots+b”, no dots character |

**C2 — every symbol command (theory or fact):** for every key `k` of `LatexSymbols.Characters`,
`LatexSymbols.MathComp` and `LatexSymbols.Nary`, `a\dots\k b` (inline, strict) gives U+22EF as its first dots
character exactly when `k` is one of the 280 names of `probes/tex-centred-names.txt`, written into the test as a
literal list (not computed from the class tables), and U+2026 otherwise. The keys `|`, `{`, `}`, `#`, `%`, `&`, `_`,
`$` and the `MathComp` keys give U+2026.

**C3 — root degree, approximate conversion (fact):** `\sqrt[\dots\leftroot{2}+]{x}` gives U+2026 and one
approximation, as on main; `\sqrt[\dots\uproot{2}\leftroot{1}=]{x}` gives U+2026 and two approximations, as on
main; `\sqrt[\leftroot{2}\dots+]{x}` gives U+22EF and one approximation (`result-root-degree-*.txt`).

**C4 — errors (theory):** each input gives the same error kind, position and detail as on main
(`result-core-errors-main.txt`): `a\dots\boldsymbol` → `MissingArgument` at 17 (`\boldsymbol`);
`a\dots\boldsymbol{` → `UnbalancedGroup` at 18; `a\dots\boldsymbol{+` → `UnbalancedGroup` at 19; `a\dots\bm` →
`MissingArgument` at 9 (`\bm`); `a\dots}` → `UnbalancedGroup` at 6.

**C5 — read-back (theory with `RoundTrip(source, Inline, expected)`, display where stated):**

| Source | Written |
|---|---|
| `a+\ldots+b` | `a+\ldots+b` |
| `a_1+\dots+a_n` | `a_{1}+\cdots+a_{n}` |
| `x_1,\dots,x_n` | `x_{1},\dots,x_{n}` |
| `a\dots b` | `a\dots b` |
| `{a\dots}+b` | `a\ldots+b` |
| `a\dots{}+b` | `a\ldots+b` |
| `a\ldots\boldsymbol{+}b` | `a\ldots\boldsymbol{+}b` |
| `a\ldots\boldsymbol{a}b` | `a\dots\boldsymbol{a}b` |
| `a\ldots\le b` | `a\ldots\leq b` |
| `a\dots\neq b` | `a\dots\neq b` |
| `a\ldots\not=b` | `a\dots\neq b` |
| `\operatorname{a\ldots+b}x` | `\operatorname{a\ldots+b}x` |
| `\operatorname{a\ldots,b}x` | `\operatorname{a\dots,b}x` |
| `\mathrm{a\ldots=b}` | `\mathrm{a\ldots=b}` |
| `\ldots\sum_i b` | `\ldots\sum_{i}b` |
| `a\ldots\cdotp b` | `a\ldots\centerdot b` |
| `a\ldots\ldots+b` | `a\dots\ldots+b` |
| `\mathbf{\ldots}+b` | `\mathbf{\dots}+b` |
| `{\color{red}\ldots}+b` | `{\color[HTML]{FF0000}\dots}+b` |
| `\sqrt{\ldots}+b` | `\sqrt{\dots}+b` |
| `x^{\ldots}+b` | `x^{\dots}+b` |
| `a\ldots−b` (U+2212) | `a\ldots-b` |
| `a\ldots→b` | `a\ldots\to b` |
| `a\ldots×b` | `a\ldots\times b` |
| `a+\ldots+\cdots+b` | `a+\ldots+\cdots+b` |
| `\ldots` | `\dots` |
| `\text{a…+b}` | `\text{a…+b}` |
| `\begin{aligned}a\ldots&=b\end{aligned}`, display | "`\begin{align*}`" LF "`  a\dots &= b`" LF "`\end{align*}`" |

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C5 | as above | as above | R1–R4 | Automated |
| C6 | `ReferenceConsistencyTests` and `DocumentLinksTests` with the new paragraphs | pass | R5 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | every differing case has an input containing `\dots` as a control word, and its result differs from main's only in U+2026 becoming U+22EF (checked by a script that replaces U+22EF with U+2026 in the candidate's result and compares) | R1, R4 | Automated (Claude) |
| V2 | Claude: `probes/core-convert.ps1` with the implementation's Core on the TeX case sets (`dots-next.txt`, `tex-cases-symbols.txt`, the inputs of `tex-cases-rest.txt`, in that order) and on `tex-cases-arguments.txt` | identical to `result-core-prototype.txt` and `result-core-arguments-prototype.txt` (no `WRITE-ERR`) | R2, R3 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, new rows (inline, no expected text unless given): R87 `a+\ldots+b`; R88 `a_1+\dots+a_n` → `a_{1}+\cdots+a_{n}`; R89 `x_1,\dots,x_n` → `x_{1},\dots,x_{n}`; R90 `{a\dots}+b` → `a\ldots+b`; R91 `a\ldots\boldsymbol{+}b`; R92 `\operatorname{a\ldots+b}x`; R93 `\mathrm{a\ldots=b}`; R94 `\ldots\sum_i b` → `\ldots\sum_{i}b`; R95 `a\ldots-b` | each row passes (read back, replaced, equation and document unchanged) | R3 | Automated (Claude, Word) |
| W2 | Claude, Word closed: `word-roundtrip.ps1` of task 20261231-writer-roundtrip-gaps on `probes/word-cases.txt` with the implementation's Core, then `core-writeback-saved.ps1` with the same Core | the output of `core-writeback-saved.ps1` identical to `probes/result-word-prototype.txt` | R3 | Automated (Claude, Word) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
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

None. The human decided (2027-01-01): Q1 A, Q2 A, Q3 A, Q4 (a) B and (b) B, Q5 A, Q6 A. The questions as they were
asked, with the decision applied in the sections above:

- Q1: The twelve commands `\neq \ne \cong \notin \bowtie \models \uparrow \downarrow \Uparrow \Downarrow \updownarrow
  \Updownarrow` are relations, but pdfLaTeX gives low dots before them (they are macros or delimiters there, not
  relation characters). A: follow LaTeX, low dots (as written in A.3). B: centred dots like every other relation.
  Recommendation: A, since the goal is the dots LaTeX shows; `a\dots\neq b` looks the same as in the PDF.
- Q2: How U+2026 is written back. A: `\dots`, and `\ldots` only where `\dots` would give centred dots (as written in
  B; equations read back on main keep `\dots` in every other place). B: always `\ldots` (simpler; every read-back of
  low dots changes from `\dots` to `\ldots`, `x_{1},\ldots,x_{n}`). Recommendation: A, which keeps today's text for
  the common `x_1,\dots,x_n`.
- Q3: `\DOTSB`, `\DOTSI`, `\DOTSX` (amsmath's hints at the start of a macro definition). A: stay unsupported
  (as written in 5). B: accept them as commands that produce nothing, `\DOTSB` and `\DOTSI` centring a `\dots`
  before them. Recommendation: A. They only matter at the start of a macro's definition, and since the rule reads the
  expanded text (C), B would also centre `a\dots\DOTSB b` written directly, where LaTeX gives low dots.
- Q4 (added by review): Two details of the documentation text in 3.3. (a) Placement of the new paragraph of the
  Approximate conversion section: its last paragraph (`\sideset`) is followed by the list of substitutions, so "after
  its last paragraph" can mean A: between the `\sideset` paragraph and the list, or B: after the list, directly before
  "## Not supported". (b) The Supported paragraph says centred dots come before "a binary operator or relation
  command"; `\xrightarrow`, `\xleftarrow`, `\bigm|`, `\stackrel` and `\overset{…}{=}` act as relations but give low
  dots (A). A: keep the wording ("such as" lists only symbol commands). B: name them among the low-dots cases.
- Q5 (added by review): The typed characters of the twelve exceptions of A.3 (`≠`, `≅`, `∉`, `⋈`, `⊧`, `↑`, `↓`,
  `⇑`, `⇓`, `↕`, `⇕`) are in `LatexSymbols.RelationCharacters`, so by A.1 they centre the dots, while `\neq`,
  `\uparrow` etc. give low dots (the prototype gives C for `a\dots≠b` and `a\dots↑b`; pdfLaTeX does not read these
  characters). A: keep A.1 (centred; the documentation already says typed relation characters centre). B: give them
  low dots like their commands.
- Q6 (added by review): `\smallint` and `\pmb{…}` in approximate conversion. Because the rule reads the expanded
  source (C), `a\dots\smallint b` (→ `\int`) and `a\dots\pmb{+}b` (→ `\boldsymbol{+}`) give centred dots; pdfLaTeX
  gives low dots before both (`result-tex.txt`, and a rerun). 3.2 C, R2 and the C1 row now state this as the
  prototype behaves. A: keep it as a third accepted difference, add it to section 5, and decide whether the
  Approximate conversion paragraph of the LaTeX reference names it (the Supported paragraph says "low dots before
  other commands", which a reader may take to include `\smallint`). B: judge an approximated command by its original
  name (low dots before `\smallint` and `\pmb`); the parser sees only the expanded source, so this needs either a
  mark from the expansion or a decision made during expansion, and it changes the C1 row to L.
