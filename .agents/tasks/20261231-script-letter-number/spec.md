# Read math-alphabet runs that Word merged with their neighbours

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261231-script-letter-number
- Branch: agents/script-letter-number

---

## 1. Objective

Issue #60: `$$x\in\mathbb{R}\tag{1}$$`, `\begin{equation}x\in\mathbb{R}\label{e:1}\end{equation}`,
`\mathcal{L}\tag*{(A)}`, `\mathfrak{g}\tag{B}` and similar equations convert, number and reference correctly, but the
LaTeX Editor refuses to open them ("This equation cannot be written as LaTeX (m:t)." or "(m:rPr)").

Cause (probed, `docs/WORD-BEHAVIOR.md` "Math runs merged into a math alphabet run"): Word merges the runs next to a
math run with `m:scr` `double-struck`, `script`, `fraktur` or `monospace` into that run, with its `m:scr`: the
converter's `x`, `∈`, `R` (`m:scr`), `#`, `(`, `1` (`m:nor`), `)` come back as `x`, `∈R#(` (`m:scr`), `1`, `)`. The writer
then reads the number in the wrong place and its check fails. Without a number the same merge makes the writer give
`x\mathbb{\in R}`, `\mathcal{L(}x)`, `\mathbb{\to R}` and `a\mathbb{,R,\,}b`.

Success: the LaTeX Editor opens these equations as their source, and an unedited replacement keeps the equation.

Earlier specs: `20261229-word-default-forms` lists issue #60 among its Non-goals; this task resolves it.

## 2. Requirements

- R1: `OmmlLatexWriter.Write` writes an equation in which Word merged characters into a math run with `m:scr` as it
  writes the converter's form of the same equation; it does not refuse it.
- R2: The LaTeX Editor opens the equations of issue #60 (numbered with `\tag`, `\tag*`, `\label` or an automatic
  number, in `equation` and `align`, and unnumbered, inline and display) as their source, and an unedited replacement
  leaves the equation's `m:oMath` unchanged.
- R3: A character in a math run with `m:scr` and no `m:sty` that is not a letter, a digit or a decimal point between
  two digits is written outside the math alphabet command, whether Word merged it there or the converter wrote it
  there (3.2).
- R4: Everything else the writer writes is unchanged: all existing tests and Word checks keep their expectations.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `OmmlLatexWriter.Write(XElement, MathMode)` and `Write(XElement, MathMode, LatexMacros)` keep their
signatures and exceptions.

### 3.2 Behavioral contract

**`OmmlLatexWriter`'s normalization** (`Normalize`) applies both to the source `m:oMath` and to every `m:oMath` it
converts back for its check, so the two always compare in the same form. A new step is added to it:

- **Split math-alphabet runs.** For every `m:r` that
  - has an `m:rPr` holding an `m:scr` (any value),
  - has no `m:rPr/m:nor` and no `m:rPr/m:sty`,
  - and has no children other than `m:rPr`, `w:rPr` and one `m:t`,

  split the text of its `m:t` into maximal pieces of characters of one kind:
  - **kept:** a character for which `char.IsLetterOrDigit(string, int)` is true (a surrogate pair counts as one
    character and stays whole), and a `.` (U+002E) whose neighbours in the same `m:t` are both ASCII digits
    (U+0030–U+0039), as the converter writes a number such as `\mathbb{1.5}` as one run;
  - **dropped:** every other character.

  If the text is empty or every character is kept, the run is left as it is. Otherwise the run is replaced, in place and in order, by one
  run per piece. Each new run is a copy of the original (its `m:rPr` and `w:rPr` included) with the piece as its text.
  In the runs of dropped pieces the `m:scr` is removed from `m:rPr`, and the `m:rPr` is removed if it is then empty.
  `w:rPr` (`w:color`) stays on every piece.
- **Runs with `m:sty` are not split** (`\mathsf`, which always has `m:sty` `p` or `b`; `\boldsymbol` or `\bm` around
  `\mathbb`, `\mathcal`, `\mathfrak` or `\mathtt`, which gives `m:sty` `bi`). Word did not merge neighbours into such runs (N9, N15), and splitting them would change the converter's
  own forms, for example `\mathsf{a+b}` to `\mathsf{a}\mathrm{+}\mathsf{b}` and `\boldsymbol{\mathsf{\nabla}}` to
  `\mathbf{\nabla}`, where Unicode has a sans-serif bold nabla. (Decided after the first spec review, Q1 option B.)
- **Order:** the step runs after the existing removal of empty property elements and before the existing loop that
  maps U+002D / U+002A / U+0027 and merges adjacent runs with equal properties. That loop then merges the dropped
  pieces with their unstyled neighbours. The step comes after the numbering normalization of display `m:eqArr` rows
  (`NormalizeNumbering`); field runs (`w:fldChar`, `w:instrText`) are never split.
- **Effect on the written LaTeX** (each from `probes/result-core-prototype.txt` or the Word probes):
  - Word's merged forms write as their source: `x\in\mathbb{R}\tag{1}`, `\mathcal{L}\tag*{(A)}`, `x\in\mathbb{R}`,
    `a,\mathbb{R},b`, `\mathcal{L}(x)`.
  - The converter's own forms with `m:scr` on other characters change (R3): `\mathbb{\in}x` is written `\in x`, and
    `\mathbb{A+B}` (the converter gives `A`, `+`, `B`, each with `m:scr`) is written `\mathbb{A}+\mathbb{B}`. The
    equation looks the same: Word's renderings of nine pairs with the same characters, with and without the alphabet
    on the other characters (`\mathbb{\in}x` / `\in x`, `\mathbb{A+B}` / `\mathbb{A}+\mathbb{B}`, a comma, a
    parenthesis, `\to`, `=`, `-`, inline and display; `probes/render.tsv`), are identical pixel for pixel
    (`probes/result-render.txt`).
  - Numbers keep the font whole: `\mathbb{1.5}` and `\mathtt{3.14}` are written unchanged. A `.` at a number's end or
    start leaves it: `\mathbb{1.}` is written `\mathbb{1}.` and `\mathbb{.5}` `.\mathbb{5}`. Word merges a `.` after
    an `m:scr` digit into its run (`\mathbb{1}.x` gives `1.`, `x`; N45, N46), and these read back as their source:
    `\mathbb{1}.`, `\mathbb{1.5}.` (decided after the second spec review, Q2 option B).
  - Letters and digits of any script keep the font: `\mathbb{é}+\mathcal{L}_{\mathbb{1}}` is written unchanged.
    Word did not merge a neighbouring letter, digit or Greek letter into an `m:scr` run (`\mathcal{L}2`,
    `\mathbb{R}\alpha`, `\mathbb{R}x`, `2\mathbb{R}`, `\alpha\mathbb{R}`, `\mathfrak{g}\beta`: N36–N42).
- **Unchanged:** runs without `m:scr`; runs with `m:sty`; `m:nor` (text) runs; the existing loss of `\mathit` (Word drops `m:sty` `i`,
  N13) and `\varGamma` for `\mathbb{\Gamma}` (the converter drops the font, N30).
- **Exceptions:** unchanged (`OmmlNotWritableException` for what is still not writable, `ArgumentNullException` for null
  arguments).

### 3.3 Structure

- **Core:** only `CorrectEqn.Core/Writing/OmmlLatexWriter*.cs` change (the new step and a private helper for it).
  The add-in does not change: `LatexEditorCommand.ReadEquation` already passes Word's `m:oMath` to the writer.
- **Core tests:** `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs` (section 7, C1–C24).
- **Word check:** `tools/word-checks/Test-EditorReadBack.ps1`:
  - In `Test-ReadBack`, a display source starting with `\begin` is inserted as written, without `$$`; other display
    sources keep `$$…$$`, inline sources `$…$`.
  - New cases R22–R51 (section 7, after R21 in `$cases`).
  - The synopsis says R1-R51 instead of R1-R21.
- **`docs/DEVELOPMENT.md` "Design rules":** in the bullet that starts "`OmmlLatexWriter` reads equations in
  the form `WordOpenXML` returns", directly after "(see WORD-BEHAVIOR.md)." and before "The writer's normalization maps
  these forms back before checking and writing.", add as a new sentence of that bullet:
  > Word also merges characters next to a math run with `m:scr` and no `m:sty` into that run; the writer's
  > normalization keeps `m:scr` only on the letters and digits of such runs and on a decimal point between digits.
- **User documents** (decided after the second spec review, Q4 option B): in `docs/LATEX-REFERENCE.md`, add a new
  paragraph directly after the paragraph that starts "The `mathcomp` symbols":
  > In an equation read back into LaTeX, `\mathbb{…}`, `\mathcal{…}`, `\mathfrak{…}` and `\mathtt{…}` hold only
  > letters, digits and decimal points between digits; other characters are written outside them, since these fonts
  > do not change them: `\mathbb{A+B}` reads back as `\mathbb{A}+\mathbb{B}`, and `\mathbb{\in}x` as `\in x`. This
  > does not apply inside `\boldsymbol{…}` or `\bm{…}`, nor to `\mathsf{…}`.

  In `docs/LATEX-REFERENCE.ja.md`, add directly after the paragraph that starts "`mathcomp` の記号":
  > 数式を LaTeX に戻したとき、`\mathbb{…}`・`\mathcal{…}`・`\mathfrak{…}`・`\mathtt{…}` の中には文字・数字と数字の
  > 間の小数点だけが入り、それ以外の文字はこれらのコマンドの外に書かれます（これらの書体では形が変わらないため）。
  > たとえば `\mathbb{A+B}` は `\mathbb{A}+\mathbb{B}`、`\mathbb{\in}x` は `\in x` になります。`\boldsymbol{…}`・
  > `\bm{…}` の中と `\mathsf{…}` には当てはまりません。

  Each paragraph is one line in the file, as the paragraphs around it are. The user guide needs no change: it already
  says that equations with parts that cannot be written as LaTeX cannot be edited; fewer are refused now.

## 4. Constraints

- **Compatibility:** no public API, setting or message change.
- **Dependencies:** none added.
- **Do not modify:** the add-in (`CorrectEqn/`); Core files other than `CorrectEqn.Core/Writing/OmmlLatexWriter*.cs`;
  tests other than `OmmlLatexWriterTests.cs`, and in it any existing test or helper (new tests and a new helper only);
  `tools/` other than `Test-EditorReadBack.ps1`, and in it anything but what 3.3 names; in `docs/DEVELOPMENT.md`
  and `docs/LATEX-REFERENCE*.md` anything but the sentence and the paragraphs of 3.3; the probes and results under `.agents/tasks/`, `docs/WORD-BEHAVIOR.md` and past
  specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1`
  ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." The change is in Core only.
  - "Core depends only on the BCL; tests use xUnit only."
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns, not only as the converter writes them."
    The new step is part of that normalization and applies to both sides of the writer's check.
  - "Check writer changes against equations read back from Word, not only against the converter's OMML." C1–C5 and
    C18, C23, C24 rebuild the runs Word read (section 7), and the Word check R22–R51 reads equations back from Word.
- **Existing tests whose expectations change:** none.
  - The full Core suite ran against the prototype (`probes/prototype.diff.txt`): all 6423 tests passed.
  - With the two paragraphs of 3.3 added to both references (on main's Core), all 6423 tests passed, the
    documentation tests included.
  - Every Word check of DEVELOPMENT.md "Story conversion checks" ran on a test automation build of an earlier
    prototype that also split runs with `m:sty` (`probes/suite-prototype.log`, Word 16.0.20729): all passed (`Test-TrackedRevisions.ps1`, `Test-SidesetDialog.ps1`
    and `Test-ReadingLayoutDefault.ps1` print no `== N cases` line and were rerun for their last lines). No existing Word check uses a math alphabet command
    (`grep` of `tools/word-checks` for `mathbb`, `mathcal`, `mathfrak`, `mathtt`, `mathsf`: no match).
    The final prototype differs from it only on runs with both `m:scr` and `m:sty` and on a `.` between digits in an
    `m:scr` run, which those checks do not make.
  - `result-prototype.txt`, `result-readback-prototype.txt` and `result-core-prototype.txt` are from the final
    prototype.

## 5. Non-goals

- `\mathit` read back as plain letters (Word drops `m:sty` `i`; N13) and `\mathbb{\Gamma}` read as `\varGamma` (N30).
- Writing `\mathbb{A+B}` as one command again: after the split, each letter run is written with its own command.
- Merges into runs with `m:sty` (none observed), splitting such runs, and any other run normalization.
- Issues #34, #44, #62, #64–#68.

**Later note (2026-12-31)**: In the item "Issues #34, #44, #62, #64–#68.", issue #44 was resolved and the inputs listed in issue #62 read back, in task 20261231-writer-roundtrip-gaps (issues #44 and #62); the inputs listed in its §5 Non-goals still do not.

**Later note (2027-01-01)**: In the item "Issues #34, #44, #62, #64–#68.", issue #34 was resolved in task 20270101-amsmath-dots (issue #34).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private methods, and how the pieces are collected.
- The Core test helper's name and shape (section 7 defines what it does).

## 7. Acceptance criteria

### Core tests (Automated, `OmmlLatexWriterTests.cs`, Codex)

**Word's merge** (used by C1–C5, C18, C23 and C24): convert the source with `OmmlConverter.Convert(new LatexInput(source, mode))`, take
the first `m:oMath`, list its `m:r` elements in document order (indexes from 0), join the `m:t` texts of runs
`first`…`last` into the `m:t` of run `keep` (which keeps its own `m:rPr`), and remove the other runs of that span. Then
call `OmmlLatexWriter.Write(math, mode)`. This is how `probes/core-forms.ps1` builds them; the runs it gives are those
the Word probe read (`probes/result-main.txt`, N1, N6, N32, N34, N33; C18: N29; C23, C24: `result-prototype.txt`, N45, N46), except that for C5 Word gives `x)` as one run
where the merge leaves `x` and `)` apart (the writer's normalization merges them, as both have no properties).
C6–C17 and C19–C22 call `Write` on the converter's `m:oMath` unchanged.

| ID | Source, mode | Runs joined (first, last, keep) | Expected `Write` result | Requirement |
|----|--------------|----------------------------------|-------------------------|-------------|
| C1 | `x\in\mathbb{R}\tag{1}`, Display | 1, 4, 2 (`∈R#(` with `m:scr`) | `x\in\mathbb{R}\tag{1}` (today: `OmmlNotWritableException`) | R1 |
| C2 | `\mathcal{L}\tag*{(A)}`, Display | 0, 1, 0 (`L#`) | `\mathcal{L}\tag*{(A)}` (today: `OmmlNotWritableException`) | R1 |
| C3 | `x\in\mathbb{R}`, Inline | 1, 2, 2 (`∈R`) | `x\in\mathbb{R}` (today: `x\mathbb{\in R}`) | R1 |
| C4 | `a,\mathbb{R},b`, Inline | 1, 5, 3 (`,` U+2009 `R,` U+2009) | `a,\mathbb{R},b` (today: `a\mathbb{,R,\,}b`) | R1 |
| C5 | `\mathcal{L}(x)`, Inline | 0, 1, 0 (`L(`) | `\mathcal{L}(x)` (today: `\mathcal{L(}x)`) | R1 |
| C6 | `\mathbb{\in}x`, Inline | none | `\in x` (today: `\mathbb{\in}x`) | R3 |
| C7 | `\mathbb{A+B}`, Inline | none | `\mathbb{A}+\mathbb{B}` (today: `\mathbb{A+B}`) | R3 |
| C8 | `\mathbb{é}+\mathcal{L}_{\mathbb{1}}`, Inline | none | `\mathbb{é}+\mathcal{L}_{\mathbb{1}}` | R3, R4 |
| C9 | `\mathbb{R}^{n}\to\mathbb{R}`, Inline | none | `\mathbb{R}^{n}\to\mathbb{R}` | R4 |
| C10 | `\mathbb{R}\tag{1}`, Display | none | `\mathbb{R}\tag{1}` | R4 |
| C11 | `{\color{red}\mathbb{R}},\tag{1}`, Display | none | `{\color[HTML]{FF0000}\mathbb{R}},\tag{1}` | R4 |
| C12 | `{\color{red}\mathbb{A+B}}`, Inline | none | `\color[HTML]{FF0000}\mathbb{A}+\mathbb{B}` (the `+` piece keeps `w:color`; today: `\color[HTML]{FF0000}\mathbb{A+B}`) | R3, 3.2 |
| C13 | `\mathbb{` U+1D504 `+B}`, Inline (U+1D504 MATHEMATICAL FRAKTUR CAPITAL A, a surrogate pair) | none | `\mathbb{` U+1D504 `}+\mathbb{B}` (the pair stays whole and keeps `m:scr`; today: `\mathbb{` U+1D504 `+B}`) | R3, 3.2 |
| C14 | `\mathsf{a+b}`, Inline | none | `\mathsf{a+b}` | 3.2 (`m:sty`), R4 |
| C15 | `\mathsf{\nabla}`, Inline | none | `\mathsf{\nabla}` | 3.2 (`m:sty`), R4 |
| C16 | `\boldsymbol{\mathsf{\nabla}}`, Inline | none | `\boldsymbol{\mathsf{\nabla}}` | 3.2 (`m:sty`), R4 |
| C17 | `\mathbf{\mathsf{\partial}}`, Inline | none | `\mathsf{\partial}` (as today) | 3.2 (`m:sty`), R4 |
| C18 | `x\in\mathbb{R}`, Display | 1, 2, 2 (`∈R`) | `x\in\mathbb{R}` (today: `x\mathbb{\in R}`) | R1 |
| C19 | `\mathbb{1.5}`, Inline | none | `\mathbb{1.5}` | 3.2 (`.`), R4 |
| C20 | `\mathtt{3.14}`, Display | none | `\mathtt{3.14}` | 3.2 (`.`), R4 |
| C21 | `\mathbb{1.}`, Inline | none | `\mathbb{1}.` (today: `\mathbb{1.}`) | 3.2 (`.`), R3 |
| C22 | `\mathbb{.5}`, Inline | none | `.\mathbb{5}` (today: `\mathbb{.5}`) | 3.2 (`.`), R3 |
| C23 | `\mathbb{1}.`, Inline | 0, 1, 0 (`1.`) | `\mathbb{1}.` (today: `\mathbb{1.}`) | R1 |
| C24 | `\mathbb{1.5}.`, Inline | 0, 1, 0 (`1.5.`) | `\mathbb{1.5}.` (today: `\mathbb{1.5.}`) | R1 |

All values are from `probes/result-core-prototype.txt` ("today" values from `result-core-main.txt`, the same script
on main): C1–C5 = W1–W5, C6 = W7, C7 = W8, C8 = W11, C9 = W6, C10 = W9, C11 = W10, C12–C24 = W12–W24. The script is
ASCII and builds `é` and U+1D504 with `[char]`.
C1–C7, C12, C13, C18 and C21–C24 fail against the current writer; C19 and C20 give the same result on both and fail
if a decimal point between digits is split off; C14–C17 give the
same result on both and fail if runs with `m:sty` are split (an earlier prototype that split them gave
`\mathsf{a}\mathrm{+}\mathsf{b}`, `\mathrm{\nabla}`, `\mathbf{\nabla}`, `\mathrm{\partial}`).

### Word check (Automated, `Test-EditorReadBack.ps1`, run by Claude)

`Test-ReadBack` as it is today: insert through `InsertFromEditor`, read with `ReadEquation`, compare the initial text,
replace unedited, compare the `m:oMath` and the document. "Display" passes `-Display`. Every expected text and result is
from `probes/result-readback-prototype.txt` (R22–R51 = B1–B30, same order), where all 30 passed. Against main the editor refuses
R22–R32 and gives other text for R33–R37 (`probes/result-main.txt`: N1, N6, N7, N4, N10, N21, N17, N19, N5, N24, N27
refused; N28, N32, N33, N34, N35 other text); for R38 the current writer gives `\mathbb{\in}x` on the converter's form
(C6; R38 was not probed in Word on main). R39–R45 put a letter, digit or Greek letter next to an `m:scr` run;
Word keeps them apart (N36–N42), so they guard against splitting or merging them; they were not run on main.
R46 is N29, which main reads as `x\mathbb{\in R}`. R47–R51 were not run on main; Word gives the runs of N43–N47
(`result-prototype.txt`), and the current writer gives `\mathbb{1.}` for R49's and R50's body (C23) and
`\mathbb{.5}` for R51 (C22).

| ID | Source | Display | Expected initial text (`ReadEquation`) | Requirement |
|----|--------|---------|------------------------------------------|-------------|
| R22 | `x\in\mathbb{R}\tag{1}` | yes | the source | R2 |
| R23 | `\mathcal{L}\tag*{(A)}` | yes | the source | R2 |
| R24 | `\mathfrak{g}\tag{B}` | yes | the source | R2 |
| R25 | `x\in\mathbb{R},\tag{1}` | yes | the source | R2 |
| R26 | `x\in\mathtt{R}\tag{1}` | yes | the source | R2 |
| R27 | `x\in\mathbb{1}\tag{1}` | yes | the source | R2 |
| R28 | `x\in\mathbb{R}\tag{$\mathbb{A}$}` | yes | the source | R2 |
| R29 | `x\in\mathbb{R}\tag*{}` | yes | the source | R2 |
| R30 | `\begin{equation}x\in\mathbb{R}\label{e:1}\end{equation}` | yes | `\begin{equation}` LF `  x\in\mathbb{R}\label{e:1}` LF `\end{equation}` | R2 |
| R31 | `\begin{align}x&\in\mathbb{R}\\y&=1\end{align}` | yes | `\begin{align}` LF `  x &\in \mathbb{R}\\` LF `  y &= 1` LF `\end{align}` | R2 |
| R32 | `\mathbb{A+B}\tag{1}` | yes | `\mathbb{A}+\mathbb{B}\tag{1}` | R3 |
| R33 | `\mathcal{L}(x)\tag{1}` | yes | the source | R2 |
| R34 | `x\in\mathbb{R}` | no | the source | R2 |
| R35 | `\mathcal{L}(x)` | no | the source | R2 |
| R36 | `a,\mathbb{R},b` | no | the source | R2 |
| R37 | `\mathbb{R}^{n}\to\mathbb{R}` | no | the source | R2 |
| R38 | `\mathbb{\in}x` | no | `\in x` | R3 |
| R39 | `\mathcal{L}2\tag{1}` | yes | the source | R2, R4 |
| R40 | `\mathbb{R}\alpha\tag{1}` | yes | the source | R2, R4 |
| R41 | `\mathbb{R}x\tag{1}` | yes | the source | R2, R4 |
| R42 | `\mathcal{L}2` | no | the source | R4 |
| R43 | `\mathfrak{g}\beta` | no | the source | R4 |
| R44 | `2\mathbb{R}` | no | the source | R4 |
| R45 | `\alpha\mathbb{R}` | no | the source | R4 |
| R46 | `x\in\mathbb{R}` | yes | the source | R2 |
| R47 | `\mathbb{1.5}` | no | the source | 3.2 (`.`), R4 |
| R48 | `\mathtt{3.14}\tag{1}` | yes | the source | 3.2 (`.`), R2 |
| R49 | `\mathbb{1}.\tag{1}` | yes | the source | 3.2 (`.`), R2 |
| R50 | `\mathbb{1}.x` | no | the source | 3.2 (`.`), R2 |
| R51 | `\mathbb{.5}` | no | `.\mathbb{5}` | 3.2 (`.`), R3 |

(LF is a line feed, `` `n `` in the script.) R1–R21 keep their expectations (R4).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
# every command of DEVELOPMENT.md "Story conversion checks" (Test-EditorReadBack.ps1 included)
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks. Before the Word checks Claude asks the human for a standing task: do not type and do not start
  Word until Claude reports the end.
- The last two commands restore the normal add-in build.

## 9. Open questions

None. Decided after the spec reviews: Q1 (runs with `m:sty` are not split: 3.2), Q2 (a `.` between digits keeps the
font: 3.2), Q3 (an unnumbered display equation in the Word check: R46), Q4 (a paragraph in both LaTeX references,
worded so that it excludes runs with `m:sty`: 3.3).
