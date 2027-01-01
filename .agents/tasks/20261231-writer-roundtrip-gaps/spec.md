# Read back accepted LaTeX that the writer refuses, and bold and italic text

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261231-writer-roundtrip-gaps
- Branch: agents/writer-roundtrip-gaps

---

## 1. Objective

Issue #62: some accepted LaTeX converts, but `OmmlLatexWriter` refuses the converter's own output, so the LaTeX Editor
cannot open the equation even right after it was inserted (main 1240a03, `probes/result-core-main.txt`):

| Input | Main's writer |
|---|---|
| `X_n \underset{n\to\infty}{\xrightarrow{d}} X` | refuses (`m:e`) |
| `\boldsymbol{x := -1}`, `\mathbf{x \xrightarrow{T} -x}` | refuses (`m:t`) |
| `A \xrightarrow{f}^{x} = B`, `A \xrightarrow{f}_{*} \cong B` | refuses (`m:box`) |
| `\mathbf{\det \mathcal{A}}` | refuses (`m:rPr`) |
| `\mathcal{\sin}` | refuses (`m:scr`) |

The same holds for many related inputs (section 3.2): a function name in a math alphabet or in `\mathit` /
`\mathsf` / `\mathtt`, a bold function whose operand is not bold, a scripted arrow followed by a relation, and a font
command around a relation with a sign after it.

Issue #44: `\textbf{…}` and `\textit{…}` read back as `\text{…}`, so a replacement from the editor loses the bold or
italic; the same happens to text made bold or italic in Word.

Success: every input of section 7 reads back to LaTeX that converts to the same equation, except text that is both
bold and italic, which is refused (C8, W1 R69); bold and italic text reads back as `\textbf` / `\textit`; and nothing
else that main reads back is refused (V1). (Main reads bold italic text set in Word back as `\text{…}`, Q1.)

Limitations of earlier specs this task resolves (Later notes are added only after verification, CLAUDE.md §8):

- `20261228-hash-in-rows`, the paragraph after the read-back table (Input | Mode | Read-back) of section 3.2 ("(The split `\mathrm{…}` and
  `\color[HTML]` spellings … `\textbf{\#}` reads back as `\text{\#}`, losing the bold, as every `\textbf` does today:
  issue #44, a non-goal.)"), and §5 Non-goals, the item "`\textbf` / `\textit` read-back (#44), `%` in macros (#45),
  `\dots` (#34)": the #44 part only.
- `20261228-text-escapes`, R4 (the exception "a run from `\textbf` / `\textit` reads back as `\text` …"), the
  paragraph "`\textbf` / `\textit` still read back as `\text` (issue #44, a non-goal).", and §5 Non-goals, the item
  "`\textbf` / `\textit` reading back as `\text` (issue #44).".
- `20261228-tag-escapes`, §5 Non-goals, the item "Formatted text between `$` signs (`\textbf{A}`): …".
- `20261228-macro-text-comment`, §5 Non-goals, the item "Issue #44 (`\textbf` / `\textit` read back as `\text`).".
- `20261229-word-default-forms`, §5 Non-goals, the item "Issue #62 (inputs whose converter form cannot be written at
  all) and issue #44 (bold and italic text runs).": for the inputs of section 7 only (section 5 lists what stays).
- `20261231-script-letter-number` ("Issues #34, #44, #62, #64–#68."), `20261231-content-controls` ("… and issues #34,
  #44, #62, #64."), `20261231-display-trailing-text` ("Issues #34, #44, #62, #86."), §5 Non-goals: the #44 and #62
  parts.

Sources: `probes/` holds the scripts and their results.

- `core-write.ps1` reads each line with `LatexInputReader.Read(text, true)` (`$…$` inline, `$$…$$` display),
  converts it, writes it back and converts the written text again. It was run on main's Core and on the prototype
  `prototype.diff.txt`: `result-core-main.txt` / `result-core-prototype.txt` for `core-cases.txt`, and
  `result-core-2.txt` for `core-cases-2.txt`.
- `core-word-forms.ps1` writes back hand-built forms of bold and italic text in both: `result-core-word-forms.txt`.
- `gen.py` generated 60 000 inputs. `result-generated.txt` compares main and the prototype on them (V1), using
  `compare-generated.py`.
- Word, without the add-in: `word-roundtrip.ps1` and `word-text-format.ps1` (`result-word-*.txt`), recorded in
  WORD-BEHAVIOR.md, "Bold and italic text, and fonts on function names, read back".
- Word, through the add-in's own reading and replacement on a test automation build of the prototype:
  `Test-EditorReadBack.ps1` R52–R69 as in `prototype.diff.txt`. `suite-prototype.log` holds every Word check of
  DEVELOPMENT.md on that build; all passed.
- `prototype-test-helper.diff.txt` is the prototype plus the test helper change of 3.3; the Core tests ran with it
  (section 4).

## 2. Requirements

- R1: `OmmlLatexWriter.Write` writes the converter's OMML of every input in section 7 C1–C6, in the stated mode, as
  the text given there. That text converts again to the same OMML, which the writer's own check already ensures.
- R2: Bold and italic text in an equation (`\textbf{…}`, `\textit{…}`, and text runs made bold or italic in Word)
  reads back as `\textbf{…}` / `\textit{…}` (3.2). Text that is both bold and italic is refused (3.2).
- R3: No equation that main's writer writes is refused (V1), except one holding text that is both bold and italic
  (R2; main writes it as `\text{…}`, `probes/result-core-word-forms.txt` F8, `result-word-fixed-main.txt`). The
  written text differs from main's only in the ways 3.2 lists.
- R4: The LaTeX reference (English and Japanese) states how bold and italic text, and functions in a math alphabet,
  read back, and DEVELOPMENT.md states the exception of E (3.3).
- R5: Everything else is unchanged. The existing tests and Word checks keep their expectations (section 4).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `OmmlLatexWriter.Write` and `OmmlNotWritableException` keep their signatures. A refusal names its
construct as now (`OmmlNotWritableException.Construct`, shown in the editor's message "This equation cannot be
written as LaTeX ({0}).").

### 3.2 Behavioral contract

All changes are in `OmmlLatexWriter` (`CorrectEqn.Core/Writing/`). The converter, the parser and the add-in are
unchanged.

**A. Arrows under or over `\underset` / `\overset`.** A `m:limLow` counts as the labeled arrow `\xrightarrow[…]{…}` /
`\xleftarrow[…]{…}` only when its base holds a single element, an arrow (`m:groupChr` that the writer treats as
`\xrightarrow` / `\xleftarrow`), and that arrow's base holds a `m:eqArr` (the converter's two-row label). Any other
`m:limLow` whose base contains an arrow, such as `\underset{n\to\infty}{\xrightarrow{d}}`, is not part of a relation.
It is written as `\underset{…}{…}`, as other `\underset` structures are. Main treats every `m:limLow` with an arrow
in its base as a labeled arrow and refuses it (`m:e`).

**B. A scripted arrow in a relation.** An arrow, or a labeled arrow (A), that is the only element in the base of
`m:sSub` / `m:sSup` / `m:sSubSup` is part of a relation, like an arrow without scripts. This holds only when the
arrow's first run (its first `m:r` descendant in document order) has neither `m:rPr` nor `w:rPr`. The relation is
written as the arrow command, then its scripts (`\xrightarrow{f}^{x}`, `\xrightarrow[b]{a}^{x}`), and then the other parts of the relation. A scripted arrow with a
font or a colour is written as on main: as a group with scripts, outside the relation. A font or colour written
around the relation would also reach the scripts.

**C. The space inside a relation.** In a relation of several parts, a whitespace run between two parts is written
without its own font command. The font command around the relation already covers it. Main writes it inside a
font command of its own (`\boldsymbol{\;}`), which is a group: on reconversion the group ends the relation, the sign
after it is no longer boxed, and the writer refuses the equation (`m:t`).

**D. The font of a function name.** The name run of `m:func` (inside `m:fName`, under any limits or scripts) is
read as follows. `m:scr` is the math alphabet and `m:sty` the style, as for any run.

| Name run | Written around the whole function (name, limits, scripts and operand) |
|---|---|
| no `m:scr`, `m:sty` `p` or none | nothing (names are upright by default) |
| no `m:scr`, `m:sty` `b`, and every other math run of the function bold (3.2 D, below) | `\boldsymbol{…}` |
| no `m:scr`, `m:sty` `b`, otherwise | `\mathbf{…}` |
| no `m:scr`, `m:sty` `bi` | `\boldsymbol{\mathit{…}}` |
| `m:scr`, or `m:sty` `i` | the font command(s) the writer writes for a run with these properties (as for `\mathcal{x}`, `\mathsf{x}`, `\mathit{x}`, `\boldsymbol{\mathcal{x}}`) |

"Every other math run of the function bold" means: every `m:r` inside the `m:func`, other than the name run and
other than text runs (`m:nor`), has `m:sty` `b` or `bi`. `\boldsymbol` is kept where it gives the same equation,
because in LaTeX `\mathbf{\sin}` does not make the name bold and `\boldsymbol{\sin}` does. `\mathbf` is used where
`\boldsymbol` would make other runs bold, as in `\mathbf{\det\mathcal{A}}`. The operand's runs keep the font commands
the writer gives them now (`\mathcal{\sin\mathcal{x}}`). A colour on the name is written as now, outside the font.
Main writes `\boldsymbol` for `b` and `bi` and ignores `m:scr` and `i`, so its check refuses every input of C4 and
the first seven inputs of C5 (`probes/result-core-main.txt`).

**E. Function names in a math alphabet.** The writer's normalization splits a math run with `m:scr` and no `m:sty`
(`SplitMathAlphabetRun`) into its letters, digits and decimal points between digits, which keep `m:scr`, and the other
characters, which lose it (task 20261231-script-letter-number). It does not split the name run of a function
(as defined in D), whatever characters it holds: `\mathcal{\liminf}` holds U+2009, and
`\mathcal{\operatorname{a-b}}` holds a hyphen. Word keeps such a name as one run (WORD-BEHAVIOR.md). The runs in the
limits and scripts of the name are not name runs and are split as now: `\mathcal{\lim_{n+1} a}` reads back as
`\mathcal{\lim_{\mathcal{n}+\mathcal{1}}\mathcal{a}}`.

**F. Bold and italic text.** The normalization keeps `w:b` and `w:i` in the `w:rPr` of a text run (a run whose
`m:rPr` holds `m:nor`) when the property is on: no `w:val`, or `w:val` `1`, `true` or `on`. It drops them when they
are off (`0`, `false`, `off`) and drops the `w:val` attribute of those it keeps. `w:color` is kept as now; every
other `w:rPr` child (`w:bCs`, `w:rFonts`, …) is still dropped. A text run is written as follows:

| Text run's `w:rPr` after normalization | Written |
|---|---|
| neither `w:b` nor `w:i` | `\text{…}` (as now) |
| `w:b` | `\textbf{…}` |
| `w:i` | `\textit{…}` |
| both | refused, construct `w:i` |

The escapes inside the braces (with the existing exception: a legacy unboxed run that is only `&` or `#`, directly in
an `m:eqArr` row, is written unescaped), the boxed `&` / `#` of alignment rows and the colour (`\color[HTML]{…}`
before the command) are as for `\text` now. On a math run (no `m:nor`), `w:b` and `w:i` are still dropped, as now.
Adjacent text runs with the same properties are merged as now: `\textbf{a}\textbf{b}` reads back as `\textbf{ab}`.
`\mathbf{\text{ab}}` reads back as `\text{ab}`, because the converter gives that text no `w:b`.

Text that is both bold and italic arises only in Word (the Bold and Italic buttons on the same text); the converter
accepts no LaTeX that gives it. It is refused, because writing it as either command would lose the other property
on replacement (Q1).

Spelling changes from main for equations main also writes (R3, V1):

- bold and italic text, as above, also inside `\tag{$…$}` (`x\tag{$\textbf{b}$}` was `x\tag{b}`). Text runs that
  differ in bold or italic are no longer merged, so where one item is needed they are grouped in braces:
  `\mathrm{\text{ab}\textit{cd}}_{+}` reads back as `{\text{ab}\textit{cd}}_{+}`, where main gives `\text{abcd}_{+}`;
- a scripted arrow (B), even when no relation follows it: `A\xrightarrow{f}^{x}B` was `A\;{\xrightarrow{f}}^{x}\;B`.
  Where the relation keeps its braces, they now enclose the scripts too: `a\quad\mathbb{\xrightarrow{x}_{x}}` reads
  back as `a\quad{\xrightarrow{\mathbb{x}}_{\mathbb{x}}}`, where main gives `a\quad{\xrightarrow{\mathbb{x}}}_{\mathbb{x}}`;
- a function name with a font inside a wider font command gets its own command (D):
  `\mathsf{\xleftarrow{\lim_{x}}}` reads back as `\mathsf{\xleftarrow{\mathsf{\lim_{\mathsf{x}}}}}`, where main gives
  `\mathsf{\xleftarrow{\lim_{\mathsf{x}}}}`.

Exceptions: no new type or condition beyond F; the refusal of F is an `OmmlNotWritableException`, as other
refusals are. Null and empty input are handled as now. Thread safety, ownership and async do not apply
(static methods on immutable input; `Write` does not modify its input, as now).

### 3.3 Structure

- `CorrectEqn.Core/Writing/OmmlLatexWriter.cs` (normalization, F, E), `OmmlLatexWriter.Layout.cs` (A, B, C),
  `OmmlLatexWriter.Structures.cs` (`Function`, D). `probes/prototype.diff.txt` is a reference implementation. It
  gave the expected text of every input of C1–C8 in the probes (`core-write.ps1`, `core-word-forms.ps1`). C1–C7 also
  passed through `RoundTrip` with the test helper change below (`probes/roundtrip-probe-tests.cs.txt`, 65 cases,
  `result-roundtrip-probe-tests.txt`; the two "(review)" cases of section 7 were run the same way in the spec review). It passed the Core suite (section 4), every Word check with W1
  (`suite-prototype.log`) and V1. Codex may follow it but must meet 3.2 and the tests of section 7.
- `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs`: the cases of section 7. In the test helper `Normalize`
  (the independent comparison used by `RoundTrip`), keep `w:b` and `w:i` in the `w:rPr` of text runs (`m:nor`).
  Otherwise `RoundTrip` cannot see a lost `\textbf`. The full suite passed with this change on the prototype
  (`prototype-test-helper.diff.txt`).
- `tools/word-checks/Test-EditorReadBack.ps1`: add the helper `Test-FormattedReadBack` and cases R52–R69 as in
  `probes/prototype.diff.txt` (section 7 W1), and change the case range in its synopsis from `(R1-R51)` to
  `(R1-R69)`. The script stays ASCII.
- `docs/LATEX-REFERENCE.md`, two changes:
  - At the end of the paragraph that starts "In an equation read back into LaTeX, `\mathbb{…}`, `\mathcal{…}`,
    `\mathfrak{…}` and `\mathtt{…}` hold only letters, digits and decimal points between digits" (after "nor to
    `\mathsf{…}`."), add the sentence: "A function whose name is set in one of these fonts reads back with the whole
    function inside the command: `\mathcal{\sin x}` reads back as `\mathcal{\sin\mathcal{x}}`." (D, E.)
  - A new paragraph directly after the paragraph that starts "The argument of `\tag{…}` and `\tag*{…}` is read the
    same way" (so that paragraph stays next to the `\text{…}` paragraph it refers to), before the paragraph that
    starts "`\overbracket`, `\underbracket`":

  > In an equation read back into LaTeX, bold text reads back as `\textbf{…}` and italic text as `\textit{…}`, also
  > when the bold or italic was set in Word. Text that is both bold and italic does not read back to LaTeX, so the
  > LaTeX Editor does not open an equation that holds it.

- `docs/LATEX-REFERENCE.ja.md`, the same two changes:
  - At the end of the paragraph that starts "数式を LaTeX に戻したとき、`\mathbb{…}`・`\mathcal{…}`・`\mathfrak{…}`・
    `\mathtt{…}` の中には" (after "`\mathsf{…}` には当てはまりません。"), add: "これらの書体で名前を書いた関数は、関数全体がコマンドの中に入ります。たとえば `\mathcal{\sin x}` は `\mathcal{\sin\mathcal{x}}` になります。"
  - A new paragraph directly after the paragraph that starts "`\tag{…}` と `\tag*{…}` の引数も同じように読み取ります", before
    the paragraph that starts "`\overbracket`・`\underbracket`":

  > 数式を LaTeX に戻したとき、太字のテキストは `\textbf{…}`、斜体のテキストは `\textit{…}` になります。Word で太字や斜体を設定したテキストも同じです。太字かつ斜体のテキストは LaTeX に戻せないため、それを含む数式は LaTeX エディタで開けません。

- `docs/DEVELOPMENT.md`, "Design rules": in the sentence "Word also merges characters next to a math run with `m:scr`
  and no `m:sty` into that run; the writer's normalization keeps `m:scr` only on the letters and digits of such runs
  and on a decimal point between digits.", replace the final period with ", except in a function's name, which Word
  keeps as one run." (E.)
- No README, user guide or string table change. The guide already says that equations with parts that cannot be
  written as LaTeX cannot be edited.

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change. net472, C# as now.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3, and in the named files anything the change does not need. Also
  untouched: the converter, the parser and `LatexSymbols`; the probes and results under `.agents/tasks/`;
  `docs/WORD-BEHAVIOR.md`; past specs.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`: no list patterns (`is [var x]`); the prototype uses
    `ToList() is { Count: 1 }`.
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1` ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." All changes are in Core's writer.
  - "Command syntax … is defined only by the parser's handlers." The writer still decides nothing about where LaTeX
    items end. Its existing check (reconvert and compare) stays the judge of every spelling.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns, not only as the converter writes them. …
    Word also merges characters next to a math run with `m:scr` and no `m:sty` into that run; the writer's
    normalization keeps `m:scr` only on the letters and digits of such runs and on a decimal point between digits.
    … Check writer changes against equations read back from Word, not only against the converter's OMML."
    - E exempts function names from that split. In the Word probes a name with `m:scr` stays one run, with
      nothing merged into it, also after saving and reopening (WORD-BEHAVIOR.md).
    - F reads `w:b` / `w:i` in every on/off form of WordprocessingML: with or without `w:val`, next to `w:bCs` and
      `w:rFonts` (C8, hand-built). Word's Bold and Italic buttons store `w:b` / `w:i` without `w:val`
      (WORD-BEHAVIOR.md).
    - W1 checks the read-back from Word through the add-in.
  - From "User documentation": describe the current behaviour; one feature per paragraph; the English and Japanese
    versions describe the same behaviour.
- **Existing tests whose expectations change:** none. The full Core suite passed against the prototype, 6515 of
  6515, also with the test helper change of 3.3 (`prototype-test-helper.diff.txt`). Every Word check of
  DEVELOPMENT.md passed on a test automation build of the prototype (`probes/suite-prototype.log`, Word 16.0.20729),
  `Test-EditorReadBack.ps1` with R52–R69 included. `Test-MessageRecorder.ps1` passed too.

## 5. Non-goals

These stay refused, as on main (`probes/result-core-prototype.txt`, `result-core-2.txt`, `result-generated.txt`, and
the Word results):

- a run with no font of its own inside a function whose name has a font (`\mathit{\sin \mathrm{\liminf}}`,
  `\mathit{\sin \mathbb{=^{x}}}`, `\mathnormal{\operatorname{foo}\mathfrak{\,:}}`);
- a scripted arrow with a font or colour followed by a relation (`\mathbf{A\xrightarrow{f}^{x}=B}`), and other
  colour and font combinations around relations;
- `aligned` / `gathered` inside a font or colour command; `\tag` inside an inner `aligned` / `gathered`; nested
  `smallmatrix`; `\scriptstyle` with `smallmatrix`;
- equations whose `m:sty` `i` Word dropped (`\mathit{\sin x}`, `\mathbf{\sin\mathit{x}}` after Word), and a Greek
  letter whose `m:scr` Word dropped (`\mathtt{\liminf\alpha}`).

**Later note (2027-01-01)**: these classes read back in task 20261231-writer-remaining-gaps (issue #90): the first
item; the second for the inputs of that task's section 7 (relations that mix colour, `\boldsymbol` and math alphabets
stay refused); the third, except that a `\tag` inside an inner `aligned`, `gathered` or `split` that is not the whole
equation is now refused at conversion; and the fourth, with `\mathtt{\liminf\alpha}` reading back as
`\mathtt{\liminf\mathit{\alpha}}` (Word shows that Greek letter upright until the document is saved and reopened).

Also out of scope:

- The spelling of an arrow at the start of an alignment or array cell (`a &\xrightarrow {x}^{y}b`; main writes
  `a &\xrightarrow [x]{x}b` the same way).
- `w:b` / `w:i` on math runs (still dropped), and other run formatting set in Word (underline, font, size).
- Writing bold italic text as LaTeX (the converter has no such text), and any change to the converter or the parser.
- Any other writer refactoring.
- Issues #34 and #86.

**Later note (2027-01-01)**: In the item "Issues #34 and #86.", issue #34 was resolved in task 20270101-amsmath-dots (issue #34).

**Later note (2027-01-01)**: In the item "Issues #34 and #86.", issue #86 was resolved in task 20270101-inline-control-insertion (issue #86).

## 6. Implementation freedom

- Splitting and naming of private methods and helpers; how A–F are detected, within 3.2.
- How the tests are grouped in `OmmlLatexWriterTests.cs` (theories or facts), as long as every case of section 7 is
  covered with its exact expectation.

## 7. Acceptance criteria

All expected texts were copied from `probes/result-core-prototype.txt`, `result-core-2.txt` and
`result-core-word-forms.txt` (the prototype), except the two cases marked "(review)", which the spec review ran
through `RoundTrip` on the prototype with the test helper change (`prototype-test-helper.diff.txt`; passed) and
through `core-write.ps1` on main and the prototype. In `OmmlLatexWriterTests`, "writes X" means `RoundTrip(source, mode, X)`:
exact text, and reconversion compares equal under the test helper `Normalize` of 3.3. Inline unless "Display" is
given. Codex implements C1–C8 as tests in `OmmlLatexWriterTests.cs` and W1 as the cases of 3.3 in
`Test-EditorReadBack.ps1`; C9, C10 and V1 are run or reviewed by Claude.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | The issue #62 inputs: `X_n \underset{n\to\infty}{\xrightarrow{d}} X`; `\boldsymbol{x := -1}`; `\mathbf{x \xrightarrow{T} -x}`; `A \xrightarrow{f}^{x} = B`; `A \xrightarrow{f}_{*} \cong B`; `\mathbf{\det \mathcal{A}}`; `\mathcal{\sin}` | writes, in order: `X_{n}\underset{n\to\infty}{\xrightarrow{d}}X`; `\boldsymbol{x\;}\boldsymbol{:=-}\boldsymbol{1}`; `\mathbf{x\;}\mathbf{\xrightarrow{\mathbf{T}}-}\mathbf{x}`; `A\xrightarrow{f}^{x}=B`; `A\xrightarrow{f}_{*}\cong B`; `\mathbf{\det\mathcal{A}}`; `\mathcal{\sin}` | R1, A–D | Automated |
| C2 | Arrows: `A \underset{n}{\xrightarrow{d}} = B`; `A \xrightarrow{f}_{y}^{x} = B`; `A \xrightarrow{f}^{x} - B`; `A \xleftarrow{f}_{*} \cong B`; `A \xrightarrow[b]{a}^{x} = B`; `A \xrightarrow{f}^{x} B` | writes `A\underset{n}{\xrightarrow{d}}=B`; `A\xrightarrow{f}_{y}^{x}=B`; `A\xrightarrow{f}^{x}-B`; `A\xleftarrow{f}_{*}\cong B`; `A\xrightarrow[b]{a}^{x}=B`; `A\xrightarrow{f}^{x}B` | R1, R3, A, B | Automated |
| C3 | Arrows unchanged from main: `\overset{h}{\xrightarrow{f}}`; `\underset{c}{\xrightarrow[b]{a}}`; `A \xrightarrow[b]{a} = B`; `A =^{x} \xrightarrow{f} B`; `\textcolor{blue}{\xrightarrow{(}}^{\cong}`; (review) `A \mathbf{\xrightarrow{f}}^{x} = B`. A scripted arrow at a cell start, whose spelling changes (B; main wrote `a & {\xrightarrow{x}}^{y}\;b`, `probes/result-core-2.txt`), Display: `\begin{array}{lc}a&\xrightarrow{x}^{y} b\end{array}` | writes `\overset{h}{\xrightarrow{f}}`; `\underset{c}{\xrightarrow[b]{a}}`; `A\xrightarrow[b]{a}=B`; `A=^{x}\xrightarrow{f}B`; `{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}(}}^{\cong}`; `A\mathbf{\xrightarrow{\mathbf{f}}}^{x}=B`; the array case round-trips (no exact text: its cell-start spelling is a non-goal) | R3, B | Automated |
| C4 | Function names in a font: `\mathcal{\sin x}`; `\mathcal{\sin} x`; `\mathit{\sin}`; `\mathit{\sin x}`; `\mathsf{\sin x}`; `\mathtt{\sin}`; `\mathbb{\sin}`; `\mathfrak{\sin}`; `\boldsymbol{\mathcal{\sin}}`; `\mathcal{\lim_{n} a}`; `\mathcal{\operatorname{foo} x}`; `\mathsf{\operatorname*{foo}_x y}`; `\mathcal{\sin^2 x}`; `\color{red}\mathcal{\sin x}`; `\mathcal{\color{red}\sin x}` | writes `\mathcal{\sin\mathcal{x}}`; `\mathcal{\sin}x`; `\mathit{\sin}`; `\mathit{\sin\mathit{x}}`; `\mathsf{\sin\mathsf{x}}`; `\mathtt{\sin}`; `\mathbb{\sin}`; `\mathfrak{\sin}`; `\boldsymbol{\mathcal{\sin}}`; `\mathcal{\lim_{\mathcal{n}}\mathcal{a}}`; `\mathcal{\operatorname{foo}\mathcal{x}}`; `\mathsf{\operatorname{foo}_{\mathsf{x}}\mathsf{y}}`; `\mathcal{\sin^{\mathcal{2}}\mathcal{x}}`; `\color[HTML]{FF0000}\mathcal{\sin\color[HTML]{FF0000}\mathcal{x}}` (both) | R1, D | Automated |
| C5 | Bold names: `\mathbf{\det \mathrm{A}}`; `\mathbf{\sin \mathit{x}}`; `\mathbf{\sin\mathnormal{x}}`; `\mathcal{\sin \mathnormal{x}}`; `\mathbf{\sin\mathcal{A}}`; `\boldsymbol{\mathit{\sin x}}`; `\boldsymbol{\mathit{\operatorname*{bar}}}\,`. Unchanged from main: `\mathbf{\sin} x`; `\mathbf{\sin x}`; `\boldsymbol{\sin x}`; `\mathbf{\det A}`; `\boldsymbol{\sin\mathcal{A}}`; `\mathbf{\lim_{n} a}`; `\boldsymbol{\sin \mathit{x}}` | writes `\mathbf{\det\mathrm{A}}`; `\mathbf{\sin\mathit{x}}`; `\mathbf{\sin\mathit{x}}`; `\mathcal{\sin\mathit{x}}`; `\mathbf{\sin\mathcal{A}}`; `\boldsymbol{\mathit{\sin\boldsymbol{x}}}`; `\boldsymbol{\mathit{\operatorname{bar}}}\,`; `\boldsymbol{\sin}x`; `\boldsymbol{\sin\mathbf{x}}`; `\boldsymbol{\sin\boldsymbol{x}}`; `\boldsymbol{\det\mathbf{A}}`; `\boldsymbol{\sin\boldsymbol{\mathcal{A}}}`; `\boldsymbol{\lim_{\mathbf{n}}\mathbf{a}}`; `\boldsymbol{\sin\boldsymbol{x}}` | R1, R3, D | Automated |
| C6 | Names not split (E): `\mathcal{\liminf}`; `\mathcal{\liminf_n a}`; `\mathbb{\limsup x}`; `\mathcal{\operatorname{a-b}}`; `\mathcal{\operatorname{a-b} x}`; `\mathfrak{\projlim}`; `\mathtt{\operatorname{f(x)}}`; `\mathcal{\operatorname{a b}}`. Limits of a name still split (E): (review) `\mathcal{\lim_{n+1} a}` | writes `\mathcal{\liminf}`; `\mathcal{\liminf_{\mathcal{n}}\mathcal{a}}`; `\mathbb{\limsup\mathbb{x}}`; `\mathcal{\operatorname{a-b}}`; `\mathcal{\operatorname{a-b}\mathcal{x}}`; `\mathfrak{\projlim}`; `\mathtt{\operatorname{f(x)}}`; `\mathcal{\operatorname{ab}}`; `\mathcal{\lim_{\mathcal{n}+\mathcal{1}}\mathcal{a}}` | R1, E | Automated |
| C7 | Text: `\textbf{ab}`; `\textit{ab}`; `\color{red}\textbf{a}`; `\text{a}\textbf{b}`; `\textbf{a}\textbf{b}`; `\textit{a\&b}`; `\mathbf{\text{ab}\textit{cd}}`. Display: `x\tag{$\textbf{b}$}`; `\begin{aligned}\textbf{\#}&=c\\d&=e\end{aligned}` | writes `\textbf{ab}`; `\textit{ab}`; `\color[HTML]{FF0000}\textbf{a}`; `\text{a}\textbf{b}`; `\textbf{ab}`; `\textit{a\&b}`; `\text{ab}\textit{cd}`; `x\tag{$\textbf{b}$}`; for the `aligned` case the written text contains `\textbf{\#}` and round-trips | R2, F | Automated |
| C8 | Word's forms (hand-built `m:oMath`, inline; as `core-word-forms.ps1`): a text run (`m:rPr`/`m:nor`) `ab` with `w:rPr` = `w:b`; `w:b w:val="1"`; `w:b w:val="true"`; `w:b w:val="0"`; `w:b w:val="false"`; `w:i w:val="on"`; `w:i w:val="off"`; `w:b` + `w:i`; `w:b` + `w:i w:val="0"`; `w:rFonts` + `w:b` + `w:bCs`; `w:b` + `w:color w:val="FF0000"`. A math run `x` with `w:rPr`/`w:b`; with `w:rPr`/`w:i`. Text runs `a` (no `w:rPr`) and `b` (`w:b`) | `Write` returns `\textbf{ab}` (3 times); `\text{ab}` (2); `\textit{ab}`; `\text{ab}`; throws `OmmlNotWritableException` with `Construct` `w:i`; `\textbf{ab}`; `\textbf{ab}`; `\color[HTML]{FF0000}\textbf{ab}`; `x`; `x`; `\text{a}\textbf{b}` | R2, F | Automated |
| C9 | The full Core and Update suites, and every Word check | pass with the expectations of section 4 | R5 | Automated |
| C10 | The diff of `docs/LATEX-REFERENCE.md`, `docs/LATEX-REFERENCE.ja.md` and `docs/DEVELOPMENT.md` | Each reference gains exactly the sentence and the paragraph of 3.3, verbatim, at the places 3.3 gives (the paragraph as its own paragraph); DEVELOPMENT.md changes only in the sentence 3.3 names, as given; nothing else changes in these files | R4 | Review (Claude) |
| W1 | Word check (Claude, Word closed, test automation build): `Test-EditorReadBack.ps1` with R52–R69 of `probes/prototype.diff.txt`. R52–R66 insert the source from the editor (R57 display), read it back with `ReadEquation` and replace it unedited, comparing the read text and the `m:oMath`. R67–R69 insert `x\text{ab}y`, set `Font.Bold` / `Font.Italic` / both on `ab`, and read the equation back | R52–R66 read back as given in the case and keep the `m:oMath`. R67 reads `x\textbf{ab}y`; R68 reads `x\textit{ab}y`; R69 is refused with "This equation cannot be written as LaTeX (w:i)." and no text | R1, R2 | Automated (Word) |
| V1 | Claude probe: inputs generated by `probes/gen.py` (15 000 per set): from `probes/atoms-focus.txt` with seeds 62 and 6262, and from the exploratory test's atom list (kept outside the repository; Claude has it) with seeds 4462 and 446262. Run `core-write.ps1` with main's Core and with the implementation's, then compare with `compare-generated.py` | no regression (an input main writes that the implementation refuses). Every input the prototype writes (`result-generated.txt`) is written. Every written text that differs from the prototype's is listed in the review and checked against 3.2 | R3 | Automated (Claude) |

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

1. `Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1`;
2. every script of DEVELOPMENT.md "Story conversion checks" (27), `Test-EditorReadBack.ps1` with W1 included;
3. a rebuild of the normal Release, and `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None. Q1 (text that is both bold and italic) and Q2 (the classes of section 5) were settled as A, the recommended
options, when the human approved the spec on 2026-12-31: such text is refused (3.2 F), and an issue listing the
classes of section 5 is proposed after this task is merged.
