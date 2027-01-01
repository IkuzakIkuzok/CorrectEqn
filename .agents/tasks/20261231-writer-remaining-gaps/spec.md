# Read back the remaining accepted LaTeX, and refuse a tag inside an inner environment

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261231-writer-remaining-gaps
- Branch: agents/writer-remaining-gaps

---

## 1. Objective

Issue #90: some accepted LaTeX converts, but `OmmlLatexWriter` refuses the converter's own output or the form Word
stores, so the LaTeX Editor cannot open the equation (main 10227fb, `probes/result-core-exact-main.txt`,
`result-core-word-forms-main.txt`, `result-word-*-main.txt`):

| Class | Input | Main's writer |
|---|---|---|
| 1 | `\mathit{\sin \mathrm{\liminf}}`, `\mathit{\sin \mathbb{=^{x}}}`, `\mathbf{\sin \mathbb{+} x}` | refuses (`m:sty`, `m:t`) |
| 2 | `\mathbf{A\xrightarrow{f}^{x}=B}`; `\textcolor{blue}{:}\xleftarrow{x}`, `\textcolor{blue}{\xrightarrow{x}}\mathfrak{:}` | refuses (`m:box`; `m:t`) |
| 3 | `\mathbf{\begin{aligned}x&=y\end{aligned}}`, `\textcolor{red}{\begin{aligned}x&=y\end{aligned}}`, display `\color{red}\begin{align}…\end{align}` | refuses (`m:t`) |
| 4 | display `x\begin{aligned}a&=b\tag{1}\end{aligned}` | converts, then refuses (`m:eqArr`) |
| 5 | `\begin{smallmatrix}a\begin{smallmatrix}b\end{smallmatrix}\end{smallmatrix}`, `\scriptstyle a\begin{smallmatrix}b\end{smallmatrix}` | refuses (`smallmatrix`, `\scriptstyle`) |
| Word | `\mathit{\sin x}`, `\mathbf{\sin\mathit{x}}`, display `\mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}}`, read back from Word | refuses (Word drops `m:sty` `i`; merges the number separator) |

Success: every input of section 7 C1–C5, C7 and C8 reads back to LaTeX that converts to the same equation, apart from `m:sty` `i`,
which Word drops (3.2 A); a `\tag` inside an `aligned`, `gathered` or `split` that is not the whole equation is a
conversion error (3.2 G); and no equation that main converts and writes is refused or fails to convert (V1).

Limitations of earlier specs this task resolves (Later notes are added only after verification, CLAUDE.md §8):

- `20261231-writer-roundtrip-gaps`, §5 Non-goals, the list under "These stay refused, as on main": the first item
  ("a run with no font of its own inside a function whose name has a font …"); the second item for the inputs of
  section 7 only (section 5 lists what stays); the third item ("`aligned` / `gathered` inside a font or colour
  command; `\tag` inside an inner `aligned` / `gathered`; nested `smallmatrix`; `\scriptstyle` with
  `smallmatrix`"), the `\tag` part resolved by refusing it at conversion (3.2 G); the fourth item ("equations whose
  `m:sty` `i` Word dropped …, and a Greek letter whose `m:scr` Word dropped (`\mathtt{\liminf\alpha}`)"), with the
  limit of section 5 on that Greek letter.

Sources: `probes/` holds the scripts and their results. Scripts named "of task 20261231-writer-roundtrip-gaps" are in
that task's `probes/`.

- `core-write.ps1` (of task 20261231-writer-roundtrip-gaps) and `core-write-exact.ps1` read each line of
  `core-cases.txt` with `LatexInputReader.Read(text, true)` (`$…$` inline, `$$…$$` display), convert it and write it
  back. They were run on main's Core and on the prototype `prototype.diff.txt`: `result-core-main.txt` /
  `result-core-prototype.txt`, and with exact text (line breaks as `\n`) `result-core-exact-main.txt` /
  `result-core-exact-prototype.txt`.
- `core-word-forms.ps1` writes back hand-built forms of what Word stores (G1–G9): `result-core-word-forms-*.txt`.
- `approximate-tags.ps1` converts tagged inner environments approximately: `result-approximate-tags.txt`.
- `core-cases-q3.txt` (what may stand beside a tagged inner environment, Q3), run with `core-write-exact.ps1`:
  `result-core-q3-main.txt` / `result-core-q3-prototype.txt`.
- `result-generated.txt` compares main and the prototype on the generated inputs of task
  20261231-writer-roundtrip-gaps (V1), using that task's `gen.py` and `compare-generated.py`.
- Word, without the add-in: `word-roundtrip.ps1` and `core-writeback-saved.ps1` (of task
  20261231-writer-roundtrip-gaps) on `word-cases-fixed.txt`, `word-cases-generated.txt`, `word-cases-sty.txt` and
  `word-cases-tt.txt` (`result-word-*.txt`; line 142 of the generated set is written with `\\ 11` where it was
  generated with `\\11`, which converts to the same OMML on main and on the prototype, so that the local-path hook
  does not read it as a UNC path), and `word-italic-text.ps1` (`result-word-italic-text*.txt`), recorded in
  WORD-BEHAVIOR.md, "Italic style, colored relations, environments and nested matrices read back".
- Word, through the add-in's own reading and replacement on a test automation build of the prototype:
  `Test-EditorReadBack.ps1` R70–R86 as in `prototype.diff.txt`. `suite-prototype.log` holds every Word check of
  DEVELOPMENT.md on that build; all passed.
- `prototype-test-helper.diff.txt` is the prototype plus the test helper change of 3.3; the Core tests ran with it
  (section 4), also with the writer cases of section 7 added (`roundtrip-probe-tests.cs.txt`,
  `result-roundtrip-probe-tests.txt`).

## 2. Requirements

- R1: `OmmlLatexWriter.Write` writes the converter's OMML of every input in section 7 C1–C5 and C7, in the stated
  mode, as the text given there, and writes the forms of C8 as given there. The writer's own check ensures that the
  text converts again to the same OMML apart from `m:sty` `i` (3.2 A).
- R2: In display math, `\tag` and `\tag*` inside `aligned`, `gathered` or `split` convert only when that environment
  is the whole equation (3.2 G). Otherwise strict and approximate conversion fail with `MisplacedToken` at the
  `\tag` (C6).
- R3: No equation that main converts and writes is refused or fails to convert (V1). The written text differs from
  main's only in the ways 3.2 lists.
- R4: The user guide and the LaTeX reference (English and Japanese) state where `\tag` works inside these
  environments, and DEVELOPMENT.md states the `m:sty` `i` rule of 3.2 A (3.3).
- R5: Everything else is unchanged. The existing tests and Word checks keep their expectations (section 4).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `OmmlLatexWriter.Write`, `OmmlNotWritableException`, `OmmlConverter` and `LatexConversionException` keep
their signatures. The new conversion error of G uses the existing `LatexErrorKind.MisplacedToken` (message "This
symbol or command is not allowed here." / 「この位置には書けない記号・コマンドです。」, unchanged). A writer refusal names
its construct as now (`OmmlNotWritableException.Construct`).

### 3.2 Behavioral contract

A–F and H are in `OmmlLatexWriter` (`CorrectEqn.Core/Writing/`); G is in the parser (`CorrectEqn.Core/Parsing/`). The
add-in is unchanged. Words used below: a **font** is `m:scr` or `m:sty` in a math run's `m:rPr`; a run's **colour**
is its `w:color`; the **scope** of an item is the run whose font command the writer writes around it (a function's
name run, B; an array's alignment marker run, F).

**A. Italic style in the writer's check.** Word drops `m:sty` `i` from every math run, digits, signs and function
names included, both on insertion and after saving and reopening; a run left with no properties loses its `m:rPr`
(WORD-BEHAVIOR.md). The writer's check (reconvert the written text and compare) compares both equations without
`m:sty` `i` and without an `m:rPr` that only held it. Writing still reads `m:sty` `i`: the converter's form of
`\mathit{\sin x}` reads back as `\mathit{\sin\mathit{x}}`, as on main, and Word's form (no `m:sty` on either run) as
`\mathit{\sin x}`. A refusal is reported from the same comparison, with the construct of the first difference, as
now. `\mathit{1}` reads back as `\mathit{1}` from the converter's form and as `1` from Word's form (C8 G8), as on
main.

**B. Function names (extends task 20261231-writer-roundtrip-gaps, 3.2 D).** The name run of an `m:func` is read as
in that task, except that its first row ("no `m:scr`, `m:sty` `p` or none": nothing) is replaced by these three:

| Name run | Written around the whole function |
|---|---|
| no `m:scr` and no `m:sty` (Word's form of an italic name) | `\mathit{…}` |
| no `m:scr`, `m:sty` `p`, inside the scope of a run with a font (a function whose font command is written around it, or an array of F) | `\mathrm{…}` |
| no `m:scr`, `m:sty` `p`, otherwise | nothing (names are upright by default) |

All other rows of that table are unchanged. Main writes nothing for a name with no `m:sty`, so Word's form of
`\mathit{\sin x}` reconverts upright and is refused (`m:t`).

**C. Runs without a font inside a font command.** Inside the scope of a function whose font command is written
around it (B, and D of task 20261231-writer-roundtrip-gaps), and inside the scope of an array of F, a math run with no
font, and a relation (task 20261231-writer-roundtrip-gaps, 3.2 C) whose first run has no font, is written in
`\mathit{…}` when the scope's font command would change it:

- the scope run has `m:sty` other than `i` (`b`, `bi`, `p`); or
- the scope run has `m:scr` and no `m:sty`, and the run holds a letter or digit (a math alphabet leaves signs
  unchanged; a relation is never written in `\mathit` for such a scope).

The scope of a function whose name has no font is a run with `m:sty` `i` (B, first row): then nothing is added,
since the comparison ignores `m:sty` `i` (A). Examples (`result-core-exact-prototype.txt`):
`\mathbf{\sin \mathbb{+} x}` reads back as `\mathbf{\sin\mathit{+}\mathbf{x}}`, `\mathit{\sin \mathrm{\liminf}}` as
`\mathit{\sin\mathrm{\liminf}}`, `\mathit{\sin x\mathbb{:=}y}` as `\mathit{\sin\mathit{x}{:=}\mathit{y}}`. Main
writes such runs with no command, which the font command around them then changes (`m:t`, `m:sty`).

**D. A scripted arrow with a font or colour in a relation (extends task 20261231-writer-roundtrip-gaps, 3.2 B).** A
scripted arrow whose first run has `m:rPr` or `w:rPr` is also part of a relation when every math run in its scripts
has the arrow run's colour and one of:

- the same `m:rPr` as the arrow run;
- `m:nor` (text);
- a font of its own, outside any `m:fName`, while the font command the writer writes for the arrow run is not
  `\boldsymbol` (which would make the scripts bold).

It is then written as that task's B gives, inside the relation's font command or colour group:
`\mathbf{A\xrightarrow{f}^{x}=B}` reads back as `\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathbf{x}}=}\mathbf{\;B}`.
A scripted arrow that meets neither this rule nor that task's B is written as on main.

**E. Colour inside a relation.** In a relation of several parts (task 20261231-writer-roundtrip-gaps, 3.2 C), the
colour of a part is the colour of its first run.

- When an uncoloured part follows a coloured part, a colour switch cannot end before it. Then each maximal run of
  consecutive parts with the same colour is written in its own group `{\color[HTML]{c}…}`; uncoloured parts are
  written outside any group.
  - A whitespace run between two parts that is written as `\;` and lies between parts of different colours is not
    written: the parser puts its own space between the groups.
  - A boxed sign with no `m:rPr` and no colour, right after a coloured group with no whitespace run between them, is
    written in `\mathbb{…}`, which leaves the sign unchanged and keeps it in the same relation (after a whitespace
    run, the parser's space is the one wanted, and it is written as now):
    `\textcolor{blue}{\xrightarrow{x}}\mathfrak{:}` reads back as
    `{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}\mathbb{:}`.
- Otherwise colours are written as now (a `\color[HTML]{c}` switch where the colour changes).

Main writes a switch in every case, so a coloured part followed by an uncoloured one is refused (`m:t`).

**F. Arrays inside a font or colour command.**

- The alignment runs of an `m:eqArr` (math runs holding `&`, not text) may carry `m:rPr` and `w:rPr`. When some
  alignment run has a font or colour, every alignment run must have the same `m:rPr` and colour; otherwise the
  equation is refused (construct `m:r`). The text split off an alignment run, and off a row's number separator
  (`#(`, which Word merges into row text with the same font), keeps the run's `m:rPr` and `w:rPr`.
- Such a marker run with only a colour, on an array that is the whole display equation: `\color[HTML]{c}` is written
  before the display environment (`align`, `align*`, `gather*`, `equation`, …), which is written as now, its rows
  included.
- Any other such marker run (a font, or not the whole display equation): the array is written as `aligned` inside the
  marker run's font command and colour, as for a single run (`\mathbf{\begin{aligned}…\end{aligned}}`,
  `\color[HTML]{FF0000}\begin{aligned}…\end{aligned}`). Its rows are written with the marker run as their scope (C);
  a number (`\tag`) stays in its row: display `\mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}}` reads back
  unchanged apart from spacing (C5). An automatically numbered array (with `SEQ` fields) written this way is refused
  (construct `m:eqArr`).
- Main splits the marker runs into runs without properties, so the font or colour is lost and the equation refused
  (`m:t`, `m:rPr`).

**G. A tag inside an inner environment (parser).** In display math, when a row of `aligned`, `gathered` or `split`
holds `\tag` or `\tag*`, that environment's equation array must be the whole converted equation: nothing else in the
equation may produce a math element, so the parsed equation is that one element. What produces no element is
allowed, as now: braces, `\label`, `\notag` / `\nonumber` after the environment, `\color`, `\displaystyle` /
`\textstyle`, and a `\textcolor` or font command around the environment. So `{\begin{aligned}a&=b\tag{1}\end{aligned}}`,
`\begin{aligned}a&=b\tag{1}\end{aligned}\label{q}`, `\color{red}\begin{aligned}…\tag{1}\end{aligned}`,
`\mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}}` and the other inputs of C5 convert as now. Anything that produces
an element (a symbol, text, a space such as `\,` or `\quad`, `\mathstrut`, a second environment) makes the
conversion fail (C6). The check is on the parsed result, not a list of commands. On failure, conversion fails with
`LatexConversionException`, `MisplacedToken`, detail null, at the position of the `\tag` / `\tag*` token of the first
row with a tag in that environment; when several environments fail, the one that ends first is reported (a nested
environment ends before the one around it). This holds for strict and approximate conversion alike
(`ConvertApproximately` records no approximation for it), and so for the editor's live check and insertion. Examples
(C6): `x\begin{aligned}a&=b\tag{1}\end{aligned}` (position 20); `\begin{aligned}a&=b\tag{1}\end{aligned}\tag{2}` (19,
the inner `\tag`); `\begin{align}a&=\begin{aligned}b\tag{1}\end{aligned}\end{align}` (32). `\notag`, `\nonumber` and
`\label` inside these environments are unchanged, and so is the existing error for `\tag` in inline math. Main
converts these inputs into a numbered array inside the equation, which its writer refuses (`m:eqArr`). amsmath rejects
`\tag` inside these environments ("\tag not allowed here") even when one is the whole equation; that case keeps
converting, as now.

**H. smallmatrix.** Inside a size switch the writer writes (`\textstyle`, `\scriptstyle`, `\scriptscriptstyle`) and
inside a `smallmatrix` cell, an `m:m` that the writer would write as `matrix` is written as `smallmatrix`: the parser
accepts no other matrix environment there (task 20261212-style-switches, rule 3), and `smallmatrix` adds no size
switch of its own in such a place. A `smallmatrix` cell is written at script level (or deeper, when the matrix is
already there), as a size switch is. Main writes the inner matrix as `matrix` or adds a `\scriptstyle` the parser
rejects there (refusals `smallmatrix`, `\scriptstyle`).

Spelling changes from main for equations main also writes (R3, V1; 90 of the generated inputs,
`probes/result-generated-changes.txt`):

- a scripted arrow with a font or colour in a relation (D): its scripts move into the relation's group or font
  command. `\textcolor{red}{A\xrightarrow{f}^{x}}=B` reads back as
  `{\color[HTML]{FF0000}A\;}{\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}^{\color[HTML]{FF0000}x}}=B`,
  where main gives `{\color[HTML]{FF0000}A\;}{\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}}^{\color[HTML]{FF0000}x}=B`.
  80 of the 90 differ from main only in braces like this;
- the other 10: a font command or colour switch written once around a relation with such an arrow where main wrote
  several (D: `\mathit{\xrightarrow{…}^{…}:=}` where main gives `\mathit{\xrightarrow{…}}^{…}\mathit{:=}`), and colour
  switches in relations (E: a group per colour, or one switch fewer, where main wrote one switch after another). In
  two of the 10, the whitespace next to such an arrow, now inside the relation, is also spelled differently:
  `\color[HTML]{FF0000}:\;\xrightarrow{…}_{…}` where main gives
  `\color[HTML]{FF0000}:\color[HTML]{FF0000}{\color[HTML]{FF0000}\xrightarrow{…}}_{…}`, and
  `\color[HTML]{0000FF}\xrightarrow{…}_{…}\color[HTML]{0000FF}\color[HTML]{0000FF}\sin` where main gives
  `{\color[HTML]{0000FF}\xrightarrow{…}}_{…}\color[HTML]{0000FF}\;\color[HTML]{0000FF}\sin`
  (`probes/result-generated-changes.txt`).

Exceptions: no new type; the refusals above are `OmmlNotWritableException`, as other refusals are, and G is a
`LatexConversionException`. Null and empty input are handled as now. Thread safety, ownership and async do not apply
(static methods on immutable input; `Write` does not modify its input, as now).

### 3.3 Structure

- `CorrectEqn.Core/Writing/OmmlLatexWriter.cs` (A, and C for runs), `OmmlLatexWriter.Structures.cs` (`Style`,
  `Function`, B, C, H for size switches), `OmmlLatexWriter.Layout.cs` (C for relations, D, E, F, H),
  `OmmlLatexWriter.Numbering.cs` (F, the number separator). `CorrectEqn.Core/Parsing/LatexParser.cs`,
  `LatexParser.Environments.cs`, `LatexParser.Numbering.cs` (G). `probes/prototype.diff.txt` is a reference
  implementation. It gave the expected text of every case of C1–C8 in the probes (`core-write-exact.ps1`,
  `core-word-forms.ps1`). It passed the Core suite (section 4), every Word check with W1 (`suite-prototype.log`), V1
  and W2. Codex may follow it but must meet 3.2 and the tests of section 7.
- `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs`: the writer cases of section 7. In the test helper
  `Normalize` (the independent comparison used by `RoundTrip`), add a parameter that makes it compare as Word
  stores the equation, as the writer's check does: it also drops `m:sty` `i` (A), and then `m:scr` from a math run (no
  `m:nor`) left with no `m:sty` whose text holds no letter or digit (a math alphabet leaves signs unchanged; the
  writer's normalization drops it there, task 20261231-script-letter-number). An `m:rPr` left empty is dropped, as
  now. `RoundTrip` compares the source equation and the reconverted one with it. Without it `RoundTrip` fails on 10
  cases of C1, C2 and C4 (`\mathit{…}` reconverts with `m:sty` `i` where the source run has none; `\mathbb{+}`,
  `\mathfrak{:}` give a sign with `m:scr`). The full suite passed with this change on the prototype
  (`prototype-test-helper.diff.txt`), and so did the 58 writer cases of C1–C5 and C7 run through `RoundTrip` that
  way (`probes/roundtrip-probe-tests.cs.txt`, `result-roundtrip-probe-tests.txt`).
- `CorrectEqn.Core.Tests/Conversion/`: the cases of C6, next to the existing `\tag` error cases (`TagTextTests.cs`
  or `ConversionTests.cs`).
- `tools/word-checks/Test-EditorReadBack.ps1`: add cases R70–R86 as in `probes/prototype.diff.txt` (section 7 W1), and
  change the case range in its synopsis from `(R1-R69)` to `(R1-R86)`. The script stays ASCII.
- `docs/USAGE.md`, section "Equation numbers": replace the bullet "`\tag{X}` gives `(X)`; `\tag*{X}` gives `X`. Both
  work in any display equation." with:

  > - `\tag{X}` gives `(X)`; `\tag*{X}` gives `X`. Both work in any display equation; inside `aligned`, `gathered`
  >   and `split`, only when that environment is the whole equation
  >   ([Supported LaTeX](LATEX-REFERENCE.md#supported-latex)).

- `docs/USAGE.ja.md`, the same section: replace the bullet "`\tag{X}` は `(X)`、`\tag*{X}` は `X` になります。どちらも
  別行立て数式ならどこでも使えます。" with:

  > - `\tag{X}` は `(X)`、`\tag*{X}` は `X` になります。どちらも別行立て数式ならどこでも使えますが、`aligned`・
  >   `gathered`・`split` の中では、その環境が数式全体のときだけ使えます
  >   （[対応している LaTeX](LATEX-REFERENCE.ja.md#対応している-latex)）。

- `docs/LATEX-REFERENCE.md`, "Supported LaTeX": a new paragraph directly after the paragraph that starts
  "`equation`, `equation*`, `align`, `align*`, `gather` and `gather*`, and `multline` and `multline*` in approximate
  conversion, must each be the whole equation", before the paragraph that starts "Nested font commands follow LaTeX":

  > In `aligned`, `gathered` and `split`, `\tag` and `\tag*` work only when the environment is the whole display
  > equation: nothing else in the equation may produce a math item. Braces, `\label` and `\color` produce none, nor
  > does a `\textcolor` or font command around the environment; symbols, text, spaces such as `\,` and `\quad`,
  > `\mathstrut` and a second environment do, and with them the `\tag` gives an error.

- `docs/LATEX-REFERENCE.ja.md`, "対応している LaTeX": a new paragraph directly after the paragraph that starts
  "`equation`、`equation*`、`align`、`align*`、`gather`、`gather*` と、近似変換での `multline`、`multline*` は", before
  the paragraph that starts "書体コマンドの入れ子は LaTeX に従い":

  > `aligned`・`gathered`・`split` の中の `\tag` と `\tag*` は、その環境が別行立ての数式全体のときだけ使えます。
  > 数式の中に、環境以外の数式要素を生成するものがあってはいけません。波括弧、`\label`、`\color` や、環境を囲む
  > `\textcolor` と書体のコマンドは数式要素を生成しません。記号、テキスト、`\,` や `\quad` などの空白、`\mathstrut`、
  > 2 つ目の環境は数式要素を生成するため、`\tag` がエラーになります。

- `docs/DEVELOPMENT.md`, "Design rules", the item that starts "`OmmlLatexWriter` reads equations in the form
  `WordOpenXML` returns": after the sentence that ends "except in a function's name, which Word keeps as one run.",
  add the sentence "Word drops `m:sty` `i` from every math run, function names, digits and signs included; the
  writer's check ignores `m:sty` `i`, and a function name with neither `m:scr` nor `m:sty` is written in `\mathit{…}`."
  (A, B.)
- No README or string table change.

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change. net472, C# as now. Inputs of G that main
  converts become errors (R2, Q1).
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3, and in the named files anything the change does not need. Also
  untouched: the converter's output for every input it accepts, `LatexSymbols`, the add-in; the probes and results
  under `.agents/tasks/`; `docs/WORD-BEHAVIOR.md`; past specs.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`: no list patterns (`is [var x]`); use `ToList() is { Count: 1 }`
    or explicit checks.
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1` ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." All changes are in Core.
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers.
    Code that needs to know where an item ends asks the parser … instead of keeping its own table". G is checked in
    the parser, where rows and their tags are read; the writer decides nothing about where LaTeX items end, and its
    existing check (reconvert and compare) stays the judge of every spelling.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns, not only as the converter writes them. …
    The writer's normalization maps these forms back before checking and writing. Check writer changes against
    equations read back from Word, not only against the converter's OMML." A follows Word's dropped `m:sty` `i`, B
    reads Word's italic function name, and F keeps the properties of the number separator Word merges. C8 holds the
    hand-built Word forms; W1 and W2 check the read-back from Word. The test helper's comparison follows the same
    forms (3.3).
  - From "User documentation": describe the current behaviour for users; one feature per paragraph (here, per
    bullet); the English and Japanese versions describe the same behaviour.
- **Existing tests whose expectations change:** none. The full Core suite passed against the prototype, 6596 of
  6596, also with the test helper change of 3.3 (`prototype-test-helper.diff.txt`). Every Word check of
  DEVELOPMENT.md passed on a test automation build of the prototype (`probes/suite-prototype.log`, Word 16.0.20729),
  `Test-EditorReadBack.ps1` with R70–R86 included. `Test-MessageRecorder.ps1` passed too.

## 5. Non-goals

These stay refused, as on main (`probes/result-core-exact-prototype.txt`, `result-generated.txt`, 16 generated
inputs):

- relations that mix colour, `\boldsymbol` and math alphabets in their parts or scripts
  (`\boldsymbol{A\xrightarrow{f}^{\mathcal{x}}=B}`, `\mathfrak{\boldsymbol{\le }:=}+:=`), and a coloured relation
  nested in an arrow's label (`\xrightarrow[x]{\textcolor{blue}{\xrightarrow[x]{x}-}:=}`);
- `smallmatrix` holding a style switch inside an arrow's label
  (`\xrightarrow{\begin{smallmatrix}\textstyle a\end{smallmatrix}}`).

Also out of scope:

- Word's own limits on an unedited replacement (WORD-BEHAVIOR.md): a `\textcolor` around a structure or boxed sign
  reads back as a `\color` group, so the replacement leaves out the structure's `m:ctrlPr` colour; a Greek letter in a
  math alphabet without Greek (`\mathtt{\alpha}`) reads back as `\alpha` (or `\mathit{\alpha}` inside such a function,
  C8 G3), and the replacement shows it italic where Word showed it upright before saving. Both are as on main.
- `\label` inside an inner `aligned` / `gathered` / `split` that is not the whole equation (ignored, as now).
- Writing a number inside an inner array (G refuses such input; the writer still refuses such OMML from earlier
  conversions, construct `m:eqArr`).
- `w:b` / `w:i` on math runs, other run formatting set in Word, and any other writer refactoring.
- Issues #34 and #86.

**Later note (2027-01-01)**: In the item "Issues #34 and #86.", issue #34 was resolved in task 20270101-amsmath-dots (issue #34).

**Later note (2027-01-01)**: In the item "Issues #34 and #86.", issue #86 was resolved in task 20270101-inline-control-insertion (issue #86).

**Later note (2027-01-01)**: In the item "Word's own limits on an unedited replacement", the boxed-sign part was resolved in task 20270102-color-box-control (issue #95): the converter gives its boxes no `m:ctrlPr`, so an unedited replacement keeps a `\textcolor` around a boxed sign; the structure part remains (issue #96).

**Later note (2027-01-02)**: In the item "Word's own limits on an unedited replacement", the structure part was resolved in task 20270102-structure-color (issue #96): the writer keeps the `m:ctrlPr` colour of a structure that draws characters and writes a `\color` switch before it, so an unedited replacement keeps it; an equation whose such colour LaTeX cannot express is refused.

## 6. Implementation freedom

- Splitting and naming of private methods and helpers; how A–H are detected, within 3.2.
- How the tests are grouped (theories or facts), as long as every case of section 7 is covered with its exact
  expectation.

## 7. Acceptance criteria

All expected texts were copied from `probes/result-core-exact-prototype.txt` and `result-core-word-forms-prototype.txt`
(the prototype); the writer cases of C1–C5 and C7 also passed as `RoundTrip` tests on the prototype with the test
helper change (`roundtrip-probe-tests.cs.txt`). In `OmmlLatexWriterTests`, "writes X" means `RoundTrip(source, mode, X)`: exact text, and
reconversion compares equal under the test helper `Normalize` of 3.3. `\n` in an expected text is a line feed
(`EditorIndent.NewLine`), followed by the two-space indent shown. Inline unless "Display" is given. "Unchanged from
main" marks cases main already writes the same way (`result-core-exact-main.txt`), kept as guards. Codex implements
C1–C8 and C11 as tests and W1 as the cases of 3.3 in `Test-EditorReadBack.ps1`; C9, C10, V1 and W2 are run or
reviewed by Claude. C11 was run by the spec review on a build of the prototype that reproduces
`result-core-exact-prototype.txt` and `result-core-word-forms-prototype.txt` exactly.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | Fonts inside a function (B, C): `\mathit{\sin \mathrm{\liminf}}`; `\mathit{\sin \mathbb{=^{x}}}`; `\mathnormal{\operatorname{foo}\mathfrak{\,:}}`; `\mathit{\sin \mathrm{\liminf} x}`; `\mathbf{\sin \mathbb{+} x}`; `\mathit{\sin x\mathbb{(}y\mathbb{)}}`; `\mathit{\sin x\mathbb{:=}y}`; `\mathit{\sin x\mathbb{\xrightarrow{a}}y}`; `\mathit{\sin \mathfrak{:}}`. Unchanged from main: `\mathcal{\lim_{n+1} a}` | writes, in order: `\mathit{\sin\mathrm{\liminf}}`; `\mathit{\sin{=^{\mathbb{x}}}}`; `\mathit{\operatorname{foo}{\,:}}`; `\mathit{\sin\mathrm{\liminf}\mathit{x}}`; `\mathbf{\sin\mathit{+}\mathbf{x}}`; `\mathit{\sin\mathit{x}(\mathit{y})}`; `\mathit{\sin\mathit{x}{:=}\mathit{y}}`; `\mathit{\sin\mathit{x}{\xrightarrow{\mathbb{a}}}\mathit{y}}`; `\mathit{\sin{:}}`; `\mathcal{\lim_{\mathcal{n}+\mathcal{1}}\mathcal{a}}` | R1, B, C | Automated |
| C2 | Relations (D, E): `\mathbf{A\xrightarrow{f}^{x}=B}`; `\textcolor{blue}{:}\xleftarrow{x}`; `\textcolor{blue}{\le \xleftarrow{x}}:\cong`; `{\color{blue}:}\xleftarrow{x}`; `{\color{blue}\le \xleftarrow{x}}:\cong`; `\textcolor{blue}{\xrightarrow{x}}\mathfrak{:}`; `a\textcolor{blue}{:}\mathfrak{=}\textcolor{red}{\xrightarrow{x}}\mathfrak{:}b`; `\textcolor{blue}{:=}\textcolor{red}{\xrightarrow{a}}b` (unchanged from main); `\textcolor{red}{A\xrightarrow{f}^{x}}=B` (spelling change); `\mathbf{A\xrightarrow{f}^{\mathcal{x}}=B}`; `\mathbf{A\xrightarrow{f}^{\text{t}}=B}`; `a\textcolor{blue}{\xrightarrow{x}}:=b` | writes `\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathbf{x}}=}\mathbf{\;B}`; `{\color[HTML]{0000FF}:}\xleftarrow{x}`; `{\color[HTML]{0000FF}\leq\xleftarrow{\color[HTML]{0000FF}x}}:\cong`; `{\color[HTML]{0000FF}:}\xleftarrow{x}`; `{\color[HTML]{0000FF}\leq\xleftarrow{\color[HTML]{0000FF}x}}:\cong`; `{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}\mathbb{:}`; `a{\color[HTML]{0000FF}:}={\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}x}}\mathbb{:}b`; `{\color[HTML]{0000FF}:=\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}a}}b`; `{\color[HTML]{FF0000}A\;}{\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}^{\color[HTML]{FF0000}x}}=B`; `\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathcal{x}}=}\mathbf{\;B}`; `\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\text{t}}=}\mathbf{\;B}`; `a{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}:=b` | R1, R3, D, E | Automated |
| C3 | Relations unchanged from main: `A\xrightarrow{f}^{\mathcal{x}}=B`; `1:\textcolor{blue}{=}b`; `a\,=\color{red}:\!b`; `=\xleftarrow{x}^{\textcolor{blue}{+}\cong}`; `\mathsf{\xleftarrow{x}}^{\liminf }=a` | writes `A\xrightarrow{f}^{\mathcal{x}}=B`; `1:{\color[HTML]{0000FF}=}b`; `a\,=\color[HTML]{FF0000}:\color[HTML]{FF0000}b`; `=\xleftarrow{x}^{{\color[HTML]{0000FF}+}\cong}`; `\mathsf{\xleftarrow{\mathsf{x}}}^{\liminf}=a` | R3, D, E | Automated |
| C4 | Arrays in a font or colour (F): `\mathbf{\begin{aligned}x&=y\end{aligned}}`; `\textcolor{red}{\begin{aligned}x&=y\end{aligned}}`; `\mathbf{\begin{split}x&=y\end{split}}`; `\mathbf{\begin{aligned}x&=\mathbb{=}y\end{aligned}}`; `\mathbf{\begin{aligned}x&=y\end{aligned}}\textcolor{red}{\begin{aligned}x&=y\end{aligned}}`. Display: `\mathbf{\begin{aligned}x&=y\\z&=w\end{aligned}}`; `\textcolor{red}{\begin{gathered}x\\y\end{gathered}}`; `\color{red}\begin{aligned}a&=b\end{aligned}`; `\color{red}\begin{align*}a&=b\end{align*}`; `\color{red}\begin{align}a&=b\\c&=d\end{align}`; `x\color{red}\begin{aligned}a&=b\end{aligned}` | writes `\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}`; `\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}x & \color[HTML]{FF0000}=y\end{aligned}`; `\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}`; `\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=}\mathit{=}\mathbf{y}\end{aligned}}`; `\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}x & \color[HTML]{FF0000}=y\end{aligned}`; `\mathbf{\begin{aligned}\n  \mathbf{x} & \mathbf{=y}\\\n  \mathbf{z} & \mathbf{=w}\n\end{aligned}}`; `\begin{gather*}\n  \color[HTML]{FF0000}x\\\n  \color[HTML]{FF0000}y\n\end{gather*}` (unchanged from main); `\color[HTML]{FF0000}\begin{align*}\n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\n\end{align*}` (twice); `\color[HTML]{FF0000}\begin{align}\n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\\\n  \color[HTML]{FF0000}c & \color[HTML]{FF0000}=d\n\end{align}`; `x\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\end{aligned}` | R1, F | Automated |
| C5 | Whole-equation tagged environments, Display. New: `\color{red}\begin{aligned}a&=b\tag{1}\end{aligned}`; `\textcolor{red}{\begin{aligned}a&=b\tag{1}\end{aligned}}`; `\mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}}`. Unchanged from main: `\begin{aligned}a&=b\tag{1}\end{aligned}`; `\begin{aligned}a&=b\\c&=d\tag{2}\end{aligned}`; `\begin{gathered}a\\b\tag*{A}\end{gathered}`; `\begin{split}a&=b\tag{1}\end{split}`; `{\begin{aligned}a&=b\tag{1}\end{aligned}}`; `\begin{aligned}a&=b\tag{1}\end{aligned}\label{q}`; `x\begin{aligned}a&=b\end{aligned}\tag{1}`; `\begin{aligned}a&=b\notag\end{aligned}x`; `\displaystyle\begin{aligned}a&=b\tag{1}\end{aligned}`; `\textstyle\begin{aligned}a&=b\tag{1}\end{aligned}`; `{}\begin{aligned}a&=b\tag{1}\end{aligned}`; `\begin{aligned}a&=b\tag{1}\end{aligned}{}`; `\begin{aligned}a&=b\tag{1}\end{aligned}\notag`; `\begin{aligned}a&=b\tag{1}\end{aligned}\nonumber`; `\label{q}\begin{aligned}a&=b\tag{1}\end{aligned}`; `\color{red}{\begin{gathered}a\\b\tag*{A}\end{gathered}}` (`result-core-q3-*.txt`) | writes `\color[HTML]{FF0000}\begin{align*}\n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\tag{1}\n\end{align*}` (twice); `\mathbf{\begin{aligned}\mathbf{a} & \mathbf{=b}\tag{1}\end{aligned}}`; `\begin{align*}\n  a &= b\tag{1}\n\end{align*}`; `\begin{align*}\n  a &= b\\\n  c &= d\tag{2}\n\end{align*}`; `\begin{gather*}\n  a\\\n  b\tag*{A}\n\end{gather*}`; `\begin{align*}\n  a &= b\tag{1}\n\end{align*}` (three times: split, braces, label); `x\begin{aligned}a &= b\end{aligned}\tag{1}`; `\begin{aligned}a &= b\end{aligned}x`; `\begin{align*}\n  a &= b\tag{1}\n\end{align*}` (seven times: `\displaystyle` to `\label{q}`); `\begin{gather*}\n  \color[HTML]{FF0000}a\\\n  \color[HTML]{FF0000}b\tag*{A}\n\end{gather*}` | R1, R2, F, G | Automated |
| C6 | Conversion errors (G), Display, strict: `x\begin{gathered}a\\b\tag*{A}\end{gathered}`; `x\begin{aligned}a&=b\tag{1}\end{aligned}`; `\begin{aligned}a&=b\tag{1}\end{aligned}x`; `\begin{aligned}a&=\begin{aligned}b\tag{1}\end{aligned}\end{aligned}`; `\begin{align}a&=\begin{aligned}b\tag{1}\end{aligned}\end{align}`; `\begin{equation}\begin{aligned}a&=b\tag{1}\end{aligned}\end{equation}`; `\sqrt{\begin{aligned}a&=b\tag{1}\end{aligned}}`; `\begin{aligned}a&=b\tag{1}\end{aligned}\tag{2}`; `\begin{split}a&=b\end{split}x\begin{gathered}c\tag{1}\end{gathered}`; `\,\begin{aligned}a&=b\tag{1}\end{aligned}`; `\mathstrut\begin{aligned}a&=b\tag{1}\end{aligned}`; `\begin{aligned}a&=b\tag{1}\end{aligned}\quad`; `\begin{aligned}a&=b\tag{1}\end{aligned}\begin{aligned}c\end{aligned}`. Approximate (`ConvertApproximately`, empty macros): the second, third and fifth. Inline, strict, unchanged from main: `\begin{aligned}a&=b\tag{1}\end{aligned}` | `LatexConversionException`, `MisplacedToken`, detail null, positions in order: 21; 20; 19; 34; 32; 35; 25; 19; 46; 21; 29; 19; 19. Approximate: 20; 19; 32. Inline: 19 | R2, G | Automated |
| C7 | smallmatrix (H): `\begin{smallmatrix}a\begin{smallmatrix}b\end{smallmatrix}\end{smallmatrix}`; `\scriptstyle a\begin{smallmatrix}b\end{smallmatrix}`; `\begin{smallmatrix}a\begin{smallmatrix}b&c\\d\end{smallmatrix}\end{smallmatrix}`. Unchanged from main: `\scriptstyle\begin{smallmatrix}b\end{smallmatrix}`; `\textstyle\begin{smallmatrix}b\end{smallmatrix}`; `x^{\begin{smallmatrix}a\end{smallmatrix}}`; `x^{a\begin{smallmatrix}b\end{smallmatrix}}`; `\tfrac{\begin{smallmatrix}b\end{smallmatrix}}{2}`; `\begin{smallmatrix}\textstyle \,\int\end{smallmatrix}` | writes `\begin{smallmatrix}a\begin{smallmatrix}b\end{smallmatrix}\end{smallmatrix}`; `\scriptstyle a\begin{smallmatrix}b\end{smallmatrix}`; `\begin{smallmatrix}a\begin{smallmatrix}\n  b & c\\\n  d &\n\end{smallmatrix}\end{smallmatrix}`; `\begin{smallmatrix}b\end{smallmatrix}` (twice); `x^{\begin{matrix}a\end{matrix}}`; `x^{a\begin{matrix}b\end{matrix}}`; `\frac{\begin{matrix}b\end{matrix}}{2}`; `\begin{smallmatrix}\textstyle\,\int\end{smallmatrix}` | R1, R3, H | Automated |
| C8 | Word's forms (hand-built `m:oMath`, as `probes/core-word-forms.ps1`; inline unless given): G1 `m:func`, name `r(sin)`, operand `r(x)`; G2 name `r(sin, m:sty b)`, operand `r(x)`; G3 name `r(lim`U+2009`inf, m:scr monospace)`, operand `r(α)`; G4 name `r(sin)`, operand a `m:func` with name `r(lim`U+2009`inf, m:sty p)` and an empty `m:e`; G5 name `m:sSub` with base `r(lim)` and subscript `r(x)`, empty operand; G6 name `r(foo)`, empty operand; G7 name `r(sin)`, operand `r(x)`, `box(r(:))`, `box(r(=))`, `r(y)`; G8 `r(1)` alone; G9 Display, `m:eqArr` with `m:maxDist` 1 and one row `r(a&=b#(, m:sty b)`, `r(1, m:nor)`, `r(), m:sty b)`. (`r(t, p)` is an `m:r` with text `t` and `m:rPr` `p`, none when not given; an empty operand is `<m:e/>`.) | `Write` returns, in order: `\mathit{\sin x}`; `\mathbf{\sin\mathit{x}}`; `\mathtt{\liminf\mathit{\alpha}}`; `\mathit{\sin\mathrm{\liminf}}`; `\mathit{\lim_{x}}`; `\mathit{\operatorname{foo}}`; `\mathit{\sin x{:=}y}`; `1`; `\mathbf{\begin{aligned}\mathbf{a} & \mathbf{=b}\tag{1}\end{aligned}}` | R1, A, B, F | Automated |
| C11 | Refusals of F (writer, hand-modified converter output): (a) the converter's OMML of display `\mathbf{\begin{aligned}x&=y\\z&=w\end{aligned}}` with the `m:rPr` of the second row's `&` run removed (alignment runs with different `m:rPr`); (b) the converter's OMML of display `\begin{align}a&=b\\c&=d\end{align}` with `<m:rPr><m:sty m:val="b"/></m:rPr>` added to both `&` runs (an automatically numbered array written as `aligned` in a font command) | `Write(…, Display)` throws `OmmlNotWritableException`, `Construct` (a) `m:r`; (b) `m:eqArr` | 3.2 F | Automated |
| C9 | The full Core and Update suites, and every Word check | pass with the expectations of section 4 | R5 | Automated |
| C10 | The diff of `docs/USAGE.md`, `docs/USAGE.ja.md`, `docs/LATEX-REFERENCE.md`, `docs/LATEX-REFERENCE.ja.md` and `docs/DEVELOPMENT.md` | Each guide replaces exactly the bullet 3.3 names with the bullet given there, verbatim (its link resolves, `DocumentLinksTests`); each reference gains exactly the paragraph of 3.3, verbatim, as its own paragraph at the place given; DEVELOPMENT.md gains only the sentence 3.3 gives, at the place given; nothing else changes in these files | R4 | Review (Claude) |
| W1 | Word check (Claude, Word closed, test automation build): `Test-EditorReadBack.ps1` with R70–R86 of `probes/prototype.diff.txt`. Each inserts the source from the editor (R83, R84 display), reads it back with `ReadEquation` and replaces it unedited, comparing the read text and the `m:oMath` | R70 `\mathit{\sin\mathrm{\liminf}}`; R71 `\mathit{\sin{=^{\mathbb{x}}}}`; R72 `\mathit{\operatorname{foo}{\,:}}`; R73 `\mathbf{\sin\mathit{+}\mathbf{x}}`; R74 `\mathit{\sin x}` and R75 `\mathbf{\sin\mathit{x}}` (unchanged); R76 `\mathcal{\sin\mathit{x}}`; R77 `\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathbf{x}}=}\mathbf{\;B}`; R78 `{\color[HTML]{0000FF}:}\xleftarrow{x}`; R79 `{\color[HTML]{0000FF}\leq\xleftarrow{\color[HTML]{0000FF}x}}:\cong`; R80 `{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}\mathbb{:}`; R81 `\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}`; R82 `\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}x & \color[HTML]{FF0000}=y\end{aligned}`; R83 `\mathbf{\begin{aligned}\mathbf{a} & \mathbf{=b}\tag{1}\end{aligned}}`; R84 `\color[HTML]{FF0000}\begin{align*}\n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\tag{1}\n\end{align*}`; R85, R86 unchanged; each keeps the `m:oMath` | R1 | Automated (Word) |
| V1 | Claude probe: the four generated sets of task 20261231-writer-roundtrip-gaps, V1 (its `gen.py`, 15 000 inputs each, the same atom lists and seeds). Run that task's `core-write.ps1` with main's Core and with the implementation's, then compare with its `compare-generated.py` | no input main converts and writes is refused or fails to convert. Every input main refuses that now fails to convert fails with `MisplacedToken` at a `\tag` inside `aligned`, `gathered` or `split` (G). Every input the prototype writes (`result-generated.txt`: 168 more than main) is written. Every written text that differs from the prototype's is listed in the review and checked against 3.2 | R2, R3 | Automated (Claude) |
| W2 | Claude probe, Word closed: `word-roundtrip.ps1` of task 20261231-writer-roundtrip-gaps saves `probes/word-cases-fixed.txt`, `word-cases-generated.txt`, `word-cases-sty.txt` and `word-cases-tt.txt` from hidden Word; `core-writeback-saved.ps1` writes each reopened equation back with the implementation's Core. Then the same on that task's `word-cases-fixed.txt` and `word-cases-generated.txt` | no `FAIL` in the four sets of this task (22, 168, 16, 5 cases). In the sets of that task, exactly the 2 fixed cases and 1 generated case that `result-word-previous-*-prototype.txt` lists as `FAIL` | R1, R3 | Automated (Claude) |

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

Claude then runs V1 (section 7) with main's Core built outside the repository (`git archive main CorrectEqn.Core
Compatibility`) and the implementation's Core, each copied to a scratch folder before it is loaded.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, then run:

1. `Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1 -Configuration Release`;
2. every script of DEVELOPMENT.md "Story conversion checks" (27), `Test-EditorReadBack.ps1` with W1 included;
3. W2;
4. a rebuild of the normal Release, and `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None. Settled by the human on 2027-01-01: Q1 A (a `\tag` inside an inner environment that is not the whole equation
is refused at conversion, 3.2 G); Q2 B (the rule is also stated in both LaTeX references, 3.3); Q3 A (G checks that
nothing else in the equation produces a math element, as the prototype does; the documents say so in those terms,
and C5 / C6 hold the inputs that probe the boundary).
