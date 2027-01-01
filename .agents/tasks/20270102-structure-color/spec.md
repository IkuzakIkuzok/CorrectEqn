# Read back the colour of a structure's own characters

- Status: Draft  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-structure-color
- Branch: agents/structure-color

---

## 1. Objective

Issue #96: an equation whose fraction bar, radical sign, brackets or other characters of a structure are coloured
loses that colour when the LaTeX editor reads it back and it is put back unedited. The converter colours a structure's
own characters through an `m:ctrlPr` colour in the structure's properties; the writer (`OmmlLatexWriter`) removes every
`m:ctrlPr` before writing and before its reconversion check, so it writes the colour of the runs only
(`\textcolor{red}{\frac{a}{b}}` reads back as `\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}`, whose fraction bar is
black). After this task the writer writes a structure's colour as a colour switch before the structure and checks it,
so an unedited replacement keeps it; where LaTeX cannot express the colours, the editor refuses the equation instead of
dropping a visible colour (decided by the human, 2027-01-02).

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261231-writer-remaining-gaps`, §5, "Also out of scope", the item "Word's own limits on an unedited replacement
  (WORD-BEHAVIOR.md): a `\textcolor` around a structure or boxed sign reads back as a `\color` group, so the replacement
  leaves out the structure's `m:ctrlPr` colour; …": the structure part (its boxed-sign part was resolved by
  20270102-color-box-control; the Later note there says the structure part remains).
- `20270102-color-box-control`, §1, "Not resolved here: the structure part of the first item (a fraction bar, radical
  sign or bracket loses its colour on an unedited replacement), filed as issue #96", and §5, the item "Issue #96: …".

## 2. Requirements

- R1: A structure whose own characters are coloured reads back so that its conversion gives the structure the same
  `m:ctrlPr` colour: an unedited replacement of such an equation keeps the colour (C1, W1).
- R2: An equation whose structure colours LaTeX cannot express is refused by the editor when the structure draws
  characters (3.2), and read back as today, without the structure's colour, when it draws none (C3).
- R3: Colours that draw nothing are ignored as today: an `m:ctrlPr` colour on an `m:box`, and one at the end of an
  argument (C2).
- R4: Every other equation reads back as on main, or with a structure colour added (V2); no equation the editor opens
  on main is refused, except by R2 (C3, V2).
- R5: The converter's output does not change (V1).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change. `OmmlLatexWriter.Write` keeps its signatures and throws `OmmlNotWritableException` as now; the new refusal
has `Construct` `"m:ctrlPr"`, which the editor shows in its existing message ("この数式は LaTeX に戻せません（m:ctrlPr）。",
"This equation cannot be written as LaTeX (m:ctrlPr).").

### 3.2 Behavioural contract

Terms:

- A **structure's colour** is the `w:color` value in `m:ctrlPr` > `w:rPr` where the `m:ctrlPr` is a child of the
  structure's properties element (`m:fPr` of `m:f`, …). An `m:ctrlPr` elsewhere (Word writes one as the last child of
  an argument such as `m:num` or `m:e` after a colour change; WORD-BEHAVIOR.md, "Control colours of structures read
  back") is not a structure's colour.
- The **coloured structures** are those the converter gives a colour (`LatexParser.ApplyColor`): `acc`, `bar`,
  `borderBox`, `d`, `eqArr`, `f`, `func`, `groupChr`, `limLow`, `limUpp`, `m`, `nary`, `phant`, `rad`, `sPre`, `sSub`,
  `sSubSup`, `sSup`. The list is defined once in Core and used by both the converter and the writer.
- The structures that **draw characters** are `acc`, `bar`, `borderBox`, `d`, `f`, `groupChr`, `nary` and `rad`
  (accent, bar, border and strikes, delimiters, fraction bar, group character, n-ary symbol, radical sign;
  WORD-BEHAVIOR.md, the colour row of 2026-12-10). The others draw nothing of their own.
- A structure's colour is **writable** when every `m:r` inside the structure has a colour (`w:color`), except the runs
  of an equation number (field markup, and in a numbered `m:eqArr` the runs of a row from the first math run holding
  `#` on), and every coloured structure inside it has a writable colour, except a breaker (step 6) without a colour:
  the converter inserts nesting-chain breakers after colouring, so a coloured chain of 8 or more structures holds
  uncoloured breakers, and its reconversion does too. This is what a colour switch before the
  structure produces: it colours everything inside that has no colour of its own (`ApplyColor`), so a run without a
  colour cannot stay uncoloured inside it.

Reading (the normalization before writing and before the reconversion check, in both the equation and its
reconversion):

1. An `m:ctrlPr` is kept only as a structure's colour on a coloured structure, reduced to `w:rPr` > `w:color`; every
   other `m:ctrlPr` is removed, as now (a box's colour, an argument's `m:ctrlPr`, one without a colour).
2. A kept `m:ctrlPr` is the last child of its properties element (Word's defaults restored by the normalization do not
   change the order).
3. A structure's colour that is not writable is removed when the structure draws nothing; when it draws characters,
   the equation is refused (`OmmlNotWritableException`, `m:ctrlPr`). Inner structures are decided first.

Writing:

4. A structure with a colour C in a sequence is written as a colour switch `\color[HTML]{C}` followed by the structure,
   in an optional group (the writer's existing `Colored` spelling: braces are dropped where the reconversion check
   allows). Its runs keep their own switches as now, so `\textcolor{red}{\frac{a}{b}}` reads back as
   `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}`.
5. No switch is added where the structure's spelling already starts with the same colour: a function whose name run
   has colour C (the writer colours the function from its name), and an equation array whose alignment markers have
   colour C (the writer puts the switch before the environment).
6. A zero-size phantom the converter inserts as a breaker (in `\sideset`, `LatexParser.Scripts.cs`, and in long
   nesting chains, `OmmlNesting.cs`) is still recognized as one when it has a colour. The `\sideset` breaker gets the
   colour from the converter; a nesting-chain breaker is inserted after colouring (`OmmlConverter.cs`) and gets one
   only from Word (colouring a whole equation colours every structure, WORD-BEHAVIOR.md).
7. A spelling that writes two nested structures as one construct is used only when both have the same colour, and the
   switch before it then colours both: a bracketed matrix environment (`pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`,
   `Vmatrix`, `cases`: an `m:d` holding only an `m:m`; the matrix properties are compared without the `m:ctrlPr`),
   and `\underbrace` / `\overbrace` with a limit (an `m:limLow` / `m:limUpp` around an `m:groupChr`). Otherwise the
   two are written as the separate structures main writes for them (`\left(…\begin{matrix}…\end{matrix}\right)`,
   a group character in a group with a script). `smallmatrix`, whose matrix sits in a script-size group, takes the
   switch of its matrix before `\begin{smallmatrix}`.

The reconversion check then requires the structure colours to match, as it requires every other part to match.

Examples (from `probes/`; the table of section 7 has the rest):

| Equation | main | This task |
|---|---|---|
| `\textcolor{red}{\frac{a}{b}}` | `\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` (bar black after replacement) | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `\color{blue}\left(\color{red}x\right)` | `\left(\color[HTML]{FF0000}x\right)` (brackets black) | `\color[HTML]{0000FF}\left(\color[HTML]{FF0000}x\right)` |
| A fraction whose bar alone is red (Word: colour applied at the fraction's own character) | `\frac{ab}{c}` (bar black) | refused (`m:ctrlPr`) |
| `\textcolor{red}{\frac{ab}{c}}` after Word set the fraction's own character to Automatic | `\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}` | the same (the fraction has no colour) |
| A red `x^{2}` whose base Word set to Automatic | `x^{\color[HTML]{FF0000}2}` | the same (`sSup` draws nothing; its colour is dropped) |
| `\textcolor{red}{\begin{pmatrix}a&b\end{pmatrix}}` | `\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}` (brackets black) | `\color[HTML]{FF0000}\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}` |
| `\left(\color{red}\begin{matrix}a\end{matrix}\right)` | `\begin{pmatrix}\color[HTML]{FF0000}a\end{pmatrix}` (the matrix loses its colour on reconversion) | `\left(\color[HTML]{FF0000}\begin{matrix}\color[HTML]{FF0000}a\end{matrix}\right)` (brackets and matrix differ in colour) |
| `ab:c` coloured red as a whole in Word (the box gets a colour too) | `\color[HTML]{FF0000}ab\color[HTML]{FF0000}:\color[HTML]{FF0000}c` | the same |

Thread safety, ownership: unchanged (static, no state).

### 3.3 Structure

- `CorrectEqn.Core/Parsing/LatexParser.Color.cs`: the list of coloured structures as one internal member used by
  `ApplyColor` and the writer.
- `CorrectEqn.Core/Writing/OmmlLatexWriter.cs` (normalization, steps 1–3) and `OmmlLatexWriter.Structures.cs`
  (steps 4–7). The prototype is `probes/prototype.diff.txt`; it shows one way, not the required code.
- Tests: a new class `CorrectEqn.Core.Tests/Writing/StructureColorWriterTests.cs` (C1–C3, C5), and the changes of
  section 4 in `OmmlLatexWriterTests.cs`. The matrix and group-character spellings of step 7 are in
  `OmmlLatexWriter.Layout.cs` and `OmmlLatexWriter.Structures.cs`.
- Word check: `tools/word-checks/Test-EditorReadBack.ps1`, rows R110–R125 (W1); the synopsis says R1-R125.
- `docs/WORD-BEHAVIOR.md` (Claude): the section "Control colours of structures read back" (added with this spec), and
  in the row "`\textcolor{…}{…}` around a structure or a boxed sign", that structures keep their colour since this task.
- No user documentation changes: USAGE.md ("Editing an existing equation") already says that equations with parts that
  cannot be written as LaTeX cannot be edited.

Sources (under `probes/`):

- `roundtrip.ps1` with `cases-roundtrip.txt`: convert, write, convert the written text, compare the two `m:oMath`
  exactly (`result-roundtrip-main.txt`: 42 of 53 change on main; `result-roundtrip-proto.txt`: 52 unchanged, one input
  does not convert inline in either build; multi-line written texts are on one line with `\n`).
- `write-all.ps1` writes back every input of `Compare-ConversionOutputs.ps1` (its `inputs.json`) in both modes;
  `write-compare.py` compares two runs (`result-write-compare-prototype.txt`: 8147 cases, 29 differ, 0 newly refused,
  0 newly written; each difference adds a structure's colour switch).
- `unwritable.ps1`: OMML built from the converter's output with edits that imitate Word (U1–U6;
  `result-unwritable-main.txt`, `result-unwritable-proto.txt`).
- `word-color.ps1` with `word-cases.txt` (hidden Word, saved and reopened; each `m:oMath` in `word/`) and
  `word-writeback.ps1`; results in `result-word-prototype.txt`, with the W1 rows run on an earlier state of the
  prototype, before it ignored an argument's `m:ctrlPr` and before step 7 (15 cases, 0 failed; none of these
  equations has an argument `m:ctrlPr`). `prototype-rows.txt` holds the rows as the final prototype writes them: R122
  now expects `\begin{pmatrix}`, and R125 (`smallmatrix`) is new; both are to be confirmed by W1.

## 4. Constraints

- **Compatibility:** no public API, setting, message text or file format change. net472, C# as now.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3; the converter's behaviour (only the list moves into one member); the
  add-in; the probes and results under `.agents/tasks/`; past specs.
- **Conventions:** follow `.editorconfig` and the analyzers (the build uses `-warnaserror`); code and comments in
  English; the Core targets net472 without `System.Index` (no list patterns); keep `Test-EditorReadBack.ps1` ASCII
  (Windows PowerShell 5.1 reads it as ANSI).
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". The change
    is in Core.
  - "Core depends only on the BCL; tests use xUnit only."
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." C2 uses equations saved by Word (`probes/word/`); W1
    reads back from Word.
  - "Check OMML output by rendering it …": the converter's output does not change (V1), so nothing new is rendered.
- **Existing tests whose expectations change** (from the full Core suite against the prototype, 6974 of 6976 passed):
  - `OmmlLatexWriterTests.FormattedEquationArrays(source: "\textcolor{red}{\begin{gathered}x\\y\end{gathered}}",
    mode: Display)`: expected `\color[HTML]{FF0000}\begin{gather*}` + LF + `  \color[HTML]{FF0000}x\\` + LF +
    `  \color[HTML]{FF0000}y` + LF + `\end{gather*}` (the switch before the environment keeps the `m:eqArr` colour).
  - `OmmlLatexWriterTests.WholeEquationTags(source: "\color{red}{\begin{gathered}a\\b\tag*{A}\end{gathered}}")`:
    expected `\color[HTML]{FF0000}\begin{gather*}` + LF + `  \color[HTML]{FF0000}a\\` + LF +
    `  \color[HTML]{FF0000}b\tag*{A}` + LF + `\end{gather*}`.
  - The test helper `OmmlLatexWriterTests.Normalize`, with `asWord` true and false alike (the line
    `math.Descendants(M + "ctrlPr").Remove();` that both share), keeps an `m:ctrlPr` that has a `w:color` (Word keeps
    it, WORD-BEHAVIOR.md) and removes the others, instead of removing every `m:ctrlPr`. (`RoundTrip` also writes the
    `asWord: false` form; keeping the colour only for `asWord: true` fails 21 writer tests against the prototype.)
    With this change and main's writer, 3 writer tests fail (`SupportedAndNested(source:
    "\textcolor{blue}{\frac{\mathbf{A}}{\hat{x}}}")` and the two rows above), which shows the helper now checks the
    colour.
  - All other tests pass unchanged.

## 5. Non-goals

- Removing the repeated colour switches inside a coloured structure (`\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}…`)
  or elsewhere; the writer already repeats them today.
- Writing colours LaTeX cannot express (a structure coloured unlike its content) in any approximate way.
- Any converter change, any change to how colours are parsed, and any refactoring of the writer beyond 3.3.
- Colours of boxes (20270102-color-box-control) and argument-end `m:ctrlPr`, which draw nothing.

## 6. Implementation freedom

- How the writability check and the switch are implemented (the prototype is one way), within 3.2.
- How the tests are grouped (theories or facts), as long as every case of section 7 is covered with its exact
  expectation.

## 7. Acceptance criteria

Expected values come from the prototype (`probes/result-roundtrip-proto.txt`, `result-word-prototype.txt`,
`result-unwritable-proto.txt`, `result-write-compare-prototype.txt`). "Exact" means `XNode.DeepEquals` without
normalization.

**C1 — round trip of the converter's output (theory, `StructureColorWriterTests`, inline, strict):** each source is
converted, written with `OmmlLatexWriter.Write`, and the written text converted again; the written text is the second
column (`\n` stands for a line feed) and the two `m:oMath` elements are exactly equal. On main 42 of these rows change on the
second conversion (`result-roundtrip-main.txt`), and 3 more are written differently (`\color{red}a\frac{b}{c}d`, `\textcolor{red}{x^{2}}`, `\textcolor{red}{1:\frac{b}{c}}`: main writes no switch before the structure), so 45 rows fail before the change; the other 7 are guard cases that
already hold.

| Source | Written |
|---|---|
| `\textcolor{red}{\frac{a}{b}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `a\textcolor{red}{\frac{a}{b}}c` | `a{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}c` |
| `\color{red}\frac{a}{b}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `\color{red}a\frac{b}{c}d` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}b}{\color[HTML]{FF0000}c}\color[HTML]{FF0000}d` |
| `\textcolor{red}{\frac{\textcolor{blue}{a}}{\textcolor{blue}{b}}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{0000FF}a}{\color[HTML]{0000FF}b}` |
| `\textcolor{red}{\sqrt{x}}` | `\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\sqrt{\textcolor{blue}{x}}}` | `\color[HTML]{FF0000}\sqrt{\color[HTML]{0000FF}x}` |
| `\textcolor{red}{\sqrt[3]{x}}` | `\color[HTML]{FF0000}\sqrt[\color[HTML]{FF0000}3]{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\left(x\right)}` | `\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\right)` |
| `\textcolor{red}{\left(\textcolor{blue}{x}\right)}` | `\color[HTML]{FF0000}\left(\color[HTML]{0000FF}x\right)` |
| `\left(\textcolor{red}{x}\right)` | `\left(\color[HTML]{FF0000}x\right)` |
| `\textcolor{red}{\sum_{i}x_i}` | `\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}\color[HTML]{FF0000}\color[HTML]{FF0000}x_{\color[HTML]{FF0000}i}` |
| `\textcolor{red}{\sum_{i}}x_i` | `{\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}}x_{i}` |
| `\textcolor{red}{\int_0^1 f}` | `\color[HTML]{FF0000}\int_{\color[HTML]{FF0000}0}^{\color[HTML]{FF0000}1}\color[HTML]{FF0000}f` |
| `\textcolor{red}{\hat{x}}` | `\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\overline{x}}` | `\color[HTML]{FF0000}\overline{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\underbrace{x}_{n}}` | `\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}_{\color[HTML]{FF0000}n}` |
| `\textcolor{red}{\overbrace{x}}` | `\color[HTML]{FF0000}\overbrace{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\boxed{x}}` | `\color[HTML]{FF0000}\boxed{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\cancel{x}}` | `\color[HTML]{FF0000}\cancel{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\binom{n}{k}}` | `\color[HTML]{FF0000}\binom{\color[HTML]{FF0000}n}{\color[HTML]{FF0000}k}` |
| `\textcolor{red}{\sin x}` | `\color[HTML]{FF0000}\sin\color[HTML]{FF0000}x` |
| `\textcolor{red}{\lim_{n} a}` | `\color[HTML]{FF0000}\lim_{\color[HTML]{FF0000}n}\color[HTML]{FF0000}a` |
| `\textcolor{red}{x^{2}}` | `\color[HTML]{FF0000}\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}` |
| `\textcolor{red}{\begin{pmatrix}a&b\end{pmatrix}}` | `\color[HTML]{FF0000}\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}` |
| `\textcolor{red}{\phantom{x}}` | `\color[HTML]{FF0000}\phantom{\color[HTML]{FF0000}x}` |
| `\textcolor{red}{\underset{a}{b}}` | `\color[HTML]{FF0000}\underset{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `\textcolor{red}{\xrightarrow{f}}` | `\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}` |
| `\textcolor{red}{\frac{\sqrt{a}}{b}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{\color[HTML]{FF0000}b}` |
| `\frac{\textcolor{red}{\sqrt{a}}}{b}` | `\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{b}` |
| `\textcolor{red}{\frac{a}{b}}\frac{c}{d}` | `{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}\frac{c}{d}` |
| `\textcolor{red}{\frac{a}{b}}+\textcolor{blue}{\frac{c}{d}}` | `{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}+\color[HTML]{0000FF}\frac{\color[HTML]{0000FF}c}{\color[HTML]{0000FF}d}` |
| `\frac{\color{red}a}{\color{red}b}` | `\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `\textcolor{red}{1:\frac{b}{c}}` | `\color[HTML]{FF0000}1\color[HTML]{FF0000}:\color[HTML]{FF0000}\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}b}{\color[HTML]{FF0000}c}` |
| `\textcolor{red}{\mathbf{\frac{a}{b}}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\mathbf{a}}{\color[HTML]{FF0000}\mathbf{b}}` |
| `\mathbf{\textcolor{red}{\frac{a}{b}}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\mathbf{a}}{\color[HTML]{FF0000}\mathbf{b}}` |
| `\textcolor{red}{\frac{a}{b}}^{2}` | `{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}^{2}` |
| `\textcolor{red}{\begin{smallmatrix}a&b\end{smallmatrix}}` | `\color[HTML]{FF0000}\begin{smallmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{smallmatrix}` |
| `\color{red}\begin{smallmatrix}a&b\end{smallmatrix}` | `\color[HTML]{FF0000}\begin{smallmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{smallmatrix}` |
| `a\textcolor{red}{\begin{smallmatrix}a\end{smallmatrix}}b` | `a{\color[HTML]{FF0000}\begin{smallmatrix}\color[HTML]{FF0000}a\end{smallmatrix}}b` |
| `\textcolor{red}{\begin{bmatrix}a&b\end{bmatrix}}` | `\color[HTML]{FF0000}\begin{bmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{bmatrix}` |
| `\textcolor{red}{\begin{Bmatrix}a&b\end{Bmatrix}}` | `\color[HTML]{FF0000}\begin{Bmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{Bmatrix}` |
| `\textcolor{red}{\begin{vmatrix}a&b\end{vmatrix}}` | `\color[HTML]{FF0000}\begin{vmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{vmatrix}` |
| `\textcolor{red}{\begin{Vmatrix}a&b\end{Vmatrix}}` | `\color[HTML]{FF0000}\begin{Vmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{Vmatrix}` |
| `\textcolor{red}{\begin{cases}a&b\\c&d\end{cases}}` | `\color[HTML]{FF0000}\begin{cases}\n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}b\\\n  \color[HTML]{FF0000}c & \color[HTML]{FF0000}d\n\end{cases}` |
| `\left(\color{red}\begin{matrix}a\end{matrix}\right)` | `\left(\color[HTML]{FF0000}\begin{matrix}\color[HTML]{FF0000}a\end{matrix}\right)` |
| `\underbrace{\color{red}x}_{n}` | `\underbrace{\color[HTML]{FF0000}x}_{n}` |
| `\textcolor{red}{\underbrace{x}}_{n}` | `{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}_{n}` |
| `\begin{pmatrix}\textcolor{red}{a}&b\end{pmatrix}` | `\begin{pmatrix}\color[HTML]{FF0000}a & b\end{pmatrix}` |
| `\textcolor{red}{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{x}}}}}}}}}` | `\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}}}}}}}}` |
| `\color{red}\hat{\hat{\hat{\hat{\hat{\hat{\hat{\hat{x}}}}}}}}` | `\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}}}}}}}}` |

Rows whose texts contain `|` (kept out of the table so the cell is not split):

- `\textcolor{red}{\left(x\middle|y\right)}` → `\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\middle|\color[HTML]{FF0000}y\right)`

**C2 — equations saved by Word (theory, display):** the test embeds the `m:oMath` of `probes/word/word-<n>.xml` verbatim
(as a string parsed with `LoadOptions.PreserveWhitespace`) and writes it in Display mode:

| n | What Word saved | Expected |
|---|---|---|
| 8 | `\frac{ab}{c}` coloured red as a whole | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}` |
| 9 | `ab:c` coloured red as a whole (the box has an `m:ctrlPr` colour) | `\color[HTML]{FF0000}ab\color[HTML]{FF0000}:\color[HTML]{FF0000}c` |
| 15 | `\frac{ab}{c}` with only the fraction's `m:ctrlPr` red, runs uncoloured, argument `m:ctrlPr` without colour | `OmmlNotWritableException`, `Construct` `m:ctrlPr` |
| 16 | `\textcolor{red}{\frac{ab}{c}}` with the fraction's `m:ctrlPr` colour removed, red argument `m:ctrlPr` | `\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}` |
| 17 | `\textcolor{red}{\sqrt{ab}}` with the radical's `m:ctrlPr` colour removed, red argument `m:ctrlPr` | `\sqrt{\color[HTML]{FF0000}ab}` |

**C3 — colours LaTeX cannot express (theory, inline):** OMML built in the test from the converter's output, then
written:

| ID | Built from | Edit | Expected |
|---|---|---|---|
| U1 | `\textcolor{red}{\frac{a}{b}}` | remove every `w:color` inside `m:num` | `OmmlNotWritableException`, `m:ctrlPr` |
| U2 | `\frac{a}{b}` | add `m:fPr` > `m:ctrlPr` > `w:rPr` > `w:color` `FF0000` as the fraction's first child | `OmmlNotWritableException`, `m:ctrlPr` |
| U4 | `\color{red}a:b` | add `m:boxPr` > `m:ctrlPr` > `w:rPr` > `w:color` `FF0000` as the first child of each `m:box` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b` |
| U5 | `\textcolor{red}{\frac{\sqrt{a}}{b}}` | remove the `m:ctrlPr` of `m:radPr` | `OmmlNotWritableException`, `m:ctrlPr` |
| U6 | `\textcolor{red}{x^{2}}` | remove every `w:color` inside the first `m:e` (the base) | `x^{\color[HTML]{FF0000}2}` |
| U7 | `\textcolor{red}{\frac{x^{2}}{b}}` | remove the `m:ctrlPr` of `m:sSupPr` | `OmmlNotWritableException`, `m:ctrlPr` (see Q1) |

On main U1, U2, U5 and U7 are written without the structure's colour (`result-unwritable-main.txt`), so those rows fail
before the change.

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C3 | as above | as above | R1–R3 | Automated |
| C4 | The existing tests of section 4 | the new expectations | R1 | Automated |
| C5 | Display `\textcolor{red}{\sideset{_a}{_b}\sum_i} x`: write and convert the written text again | written `{\color[HTML]{FF0000}\underset{\color[HTML]{FF0000}i}{\color[HTML]{FF0000}\sideset{_{\color[HTML]{FF0000}a}^{}}{_{\color[HTML]{FF0000}b}}\sum}}x`; the two `m:oMath` exactly equal | R1 (3.2 step 6) | Automated |
| C6 | The full Core suite | every other existing test passes unchanged | R4 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | `0 differ` | R5 | Automated (Claude) |
| V2 | Claude: `probes/write-all.ps1` with main's Core and with the implementation's on the `inputs.json` of V1, then `probes/write-compare.py` | 0 newly refused, 0 newly written; every difference listed in `result-write-compare-prototype.txt` appears with the same texts; any other difference is for an input that only this task's new or changed tests contain (V1 builds `inputs.json` from the working tree's test sources, so the count exceeds 8147), written as that test expects | R4 | Automated (Claude) |
| V3 | Claude: `probes/roundtrip.ps1`, `probes/unwritable.ps1` and `probes/word-writeback.ps1` (on `probes/word/`) with the implementation's Core | identical to `result-roundtrip-proto.txt`, `result-unwritable-proto.txt` and the prototype part of `result-word-prototype.txt` | R1–R3 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, rows R110–R125 exactly as in `probes/prototype-rows.txt` (source and expected text of each) | each row passes (read back, replaced, equation and document unchanged) | R1 | Automated (Claude, Word) |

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

Claude then runs V1, V2 and V3 (section 7) with main's Core built outside the repository (`git archive main
CorrectEqn.Core Compatibility`) and the implementation's Core, each copied to a scratch folder before it is loaded.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, then run
`Test-TestAutomation.ps1 -Expect Present`, `Test-MessageRecorder.ps1 -Configuration Release`, every script of
DEVELOPMENT.md "Story conversion checks" (`Test-EditorReadBack.ps1` with W1 included), then rebuild the normal Release
and run `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

- **Q1: an uncoloured structure that draws nothing inside a coloured structure that draws characters.** (Raised by
  the second spec review, together with the nesting-chain breakers, which are now excepted in 3.2 because the
  converter itself produces them.) Example U7: a red fraction whose numerator `x^{2}` has red runs but an `m:sSup`
  without a colour. Every character is red, but the switch before the fraction would also colour the `m:sSup`, so the
  rule of 3.2 refuses the equation (`m:ctrlPr`); main writes it without the fraction's colour. Whether Word produces
  this state was not probed (colouring at a structure's own character changes that structure only; setting runs to
  Automatic uncolours runs, which is refused or dropped anyway).
  - A (as specified): keep the rule; U7 is refused.
  - B: leave uncoloured structures that draw nothing out of the rule, and normalize their colour away in the
    comparison when an enclosing structure is coloured; needs another prototype run and Word probe.
