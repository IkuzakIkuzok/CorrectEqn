# Read back the colour of a structure's own characters

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-structure-color
- Branch: agents/structure-color

---

## 1. Objective

Issue #96: an equation whose fraction bar, radical sign, brackets or other characters of a structure are coloured
loses that colour when the LaTeX editor reads it back and it is put back unedited. The converter colours a structure's
own characters through an `m:ctrlPr` colour in the structure's properties; the writer (`OmmlLatexWriter`) removes every
`m:ctrlPr` before writing and before its reconversion check, so it writes the colour of the runs only
(`\textcolor{red}{\frac{a}{b}}` reads back as `\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}`, whose fraction bar is
black). After this task the writer writes the colour of a structure that draws characters as a colour switch before
the structure and checks it, so an unedited replacement keeps it; where LaTeX cannot express such a colour, the editor
refuses the equation instead of dropping a visible colour. The `m:ctrlPr` colours of structures that draw nothing stay
ignored, as on main (both decided by the human, 2027-01-02).

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261231-writer-remaining-gaps`, §5, "Also out of scope", the item "Word's own limits on an unedited replacement
  (WORD-BEHAVIOR.md): a `\textcolor` around a structure or boxed sign reads back as a `\color` group, so the replacement
  leaves out the structure's `m:ctrlPr` colour; …": the structure part (its boxed-sign part was resolved by
  20270102-color-box-control; the Later note there says the structure part remains).
- `20270102-color-box-control`, §1, "Not resolved here: the structure part of the first item (a fraction bar, radical
  sign or bracket loses its colour on an unedited replacement), filed as issue #96", and §5, the item "Issue #96: …".

## 2. Requirements

- R1: A structure that draws characters, whose characters are coloured, reads back so that its conversion gives it the
  same `m:ctrlPr` colour: an unedited replacement keeps the colour (C1, C2, C4, C5, C7, V3, W1).
- R2: An equation in which such a colour cannot be written as LaTeX is refused by the editor (C2, C3, V3).
- R3: Colours that draw nothing are ignored as on main: the `m:ctrlPr` colour of a structure without characters of
  its own, of an `m:box`, and one at the end of an argument (C1, C2, C3, V3).
- R4: Every other equation reads back as on main, or with a structure colour added (V2); no equation the editor opens
  on main is refused, except by R2 (C3, C6, V2).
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

- The structures that **draw characters** are `m:acc`, `m:bar`, `m:borderBox`, `m:d`, `m:f`, `m:groupChr`, `m:nary` and
  `m:rad` (accent, bar, border and strikes, delimiters, fraction bar, group character, n-ary symbol, radical sign;
  WORD-BEHAVIOR.md, the colour row of 2026-12-10). The others (`m:sSup`, `m:sSub`, `m:sSubSup`, `m:sPre`, `m:func`,
  `m:limLow`, `m:limUpp`, `m:eqArr`, `m:m`, `m:phant`, `m:box`) draw nothing of their own.
- A structure's **colour** is the `w:color` value in `m:ctrlPr` > `w:rPr` where the `m:ctrlPr` is a child of the
  properties element of a structure that draws characters (`m:fPr` of `m:f`, …). An `m:ctrlPr` elsewhere is not: in a
  structure that draws nothing, in an `m:box`, and the one Word writes as the last child of an argument such as `m:num`
  or `m:e` after a colour change (WORD-BEHAVIOR.md, "Control colours of structures read back").
- A structure's colour is **writable** when every `m:r` inside the structure has a colour (`w:color`), and every
  structure inside it that draws characters has a colour. A colour switch before the structure colours every run and
  every structure inside that has no colour of its own (`LatexParser.ApplyColor`), so LaTeX cannot give a structure's
  characters a colour that its content does not share.

Reading (the normalization before writing and before the reconversion check, in both the equation and its
reconversion):

1. An `m:ctrlPr` is kept only as a structure's colour, reduced to `w:rPr` > `w:color`; every other `m:ctrlPr` is
   removed, as now.
2. A kept `m:ctrlPr` is the last child of its properties element (Word's defaults restored by the normalization do not
   change the order).
3. An equation with a structure colour that is not writable is refused (`OmmlNotWritableException`, `m:ctrlPr`).

Writing:

4. A structure with a colour C in a sequence is written as a colour switch `\color[HTML]{C}` followed by the structure,
   in an optional group (the writer's existing `Colored` spelling: braces are dropped where the reconversion check
   allows). Its runs keep their own switches as now, so `\textcolor{red}{\frac{a}{b}}` reads back as
   `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}`. A bracketed matrix environment
   (`pmatrix`, …, `cases`) is an `m:d`, so the switch comes before `\begin{pmatrix}`.
5. Where the writer spells a structure that draws characters together with the structure around it, the switch comes
   before the whole spelling, which then also colours the outer structure's scripts. Such a script **takes the colour**
   when every run in it has a colour and every structure in it that draws characters has a colour (the same condition
   as "writable"):
   - `\sideset{…}{…}\sum` (an `m:nary` inside an `m:sPre`): the switch of the `m:nary` comes before `\sideset`. When the left
     corners (the `m:sPre` scripts) do not take the colour, the equation is refused (`m:ctrlPr`).
   - `\underbrace{…}_{…}` / `\overbrace{…}^{…}` (an `m:groupChr` as the only content of an `m:limLow` / `m:limUpp`):
     the switch of the `m:groupChr` comes before `\underbrace`. When the limit does not take the colour, the writer uses
     its other spelling for the two structures instead, `\underset{…}{…}` with the switch before `\underbrace` inside.

The reconversion check then requires the structure colours to match, as it requires every other part to match.

Examples (from `probes/`; the table of section 7 has the rest):

| Equation | main | This task |
|---|---|---|
| `\textcolor{red}{\frac{a}{b}}` | `\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` (bar black after replacement) | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `\color{blue}\left(\color{red}x\right)` | `\left(\color[HTML]{FF0000}x\right)` (brackets black) | `\color[HTML]{0000FF}\left(\color[HTML]{FF0000}x\right)` |
| `\textcolor{red}{\begin{pmatrix}a&b\end{pmatrix}}` | `\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}` (brackets black) | `\color[HTML]{FF0000}\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}` |
| A fraction whose bar alone is red (Word: colour applied at the fraction's own character) | `\frac{ab}{c}` (bar black) | refused (`m:ctrlPr`) |
| `\textcolor{red}{\frac{ab}{c}}` after Word set the fraction's own character to Automatic | `\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}` | the same (the fraction has no colour) |
| A red fraction whose numerator `x^{2}` has red runs and an `m:sSup` without colour (U7) | `\frac{\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}}{\color[HTML]{FF0000}b}` | `\color[HTML]{FF0000}\frac{…}{…}` (the same text after the switch; the `m:sSup` colour the switch adds draws nothing) |
| `\textcolor{red}{x^{2}}`, or a red `x^{2}` whose base Word set to Automatic | `\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}`, `x^{\color[HTML]{FF0000}2}` | the same (`m:sSup` draws nothing) |
| `ab:c` coloured red as a whole in Word (the box gets a colour too) | `\color[HTML]{FF0000}ab\color[HTML]{FF0000}:\color[HTML]{FF0000}c` | the same |

Thread safety, ownership: unchanged (static, no state).

### 3.3 Structure

- `CorrectEqn.Core/Writing/OmmlLatexWriter.cs` (normalization, steps 1–3) and `OmmlLatexWriter.Structures.cs`
  (steps 4–5). The prototype is `probes/prototype.diff.txt`; it shows one way, not the required code.
- Tests: a new class `CorrectEqn.Core.Tests/Writing/StructureColorWriterTests.cs` (C1–C3, C5, C7), and the test helper
  change of section 4 in `OmmlLatexWriterTests.cs`.
- Word check: `tools/word-checks/Test-EditorReadBack.ps1`, rows R110–R124 (W1); the synopsis says R1-R124.
- `docs/WORD-BEHAVIOR.md` (Claude): the section "Control colours of structures read back" (added with this spec), and
  in the row "`\textcolor{…}{…}` around a structure or a boxed sign", that structures that draw characters keep their
  colour since this task.
- No user documentation changes: USAGE.md ("Editing an existing equation") already says that equations with parts that
  cannot be written as LaTeX cannot be edited.

Sources (under `probes/`):

- `roundtrip.ps1` with `cases-roundtrip.txt`: convert, write, convert the written text, and compare the two
  `m:oMath`: `unchanged` (exactly equal), `visible` (equal after removing the `m:ctrlPr` of structures that draw
  nothing, and properties elements left empty), or `CHANGED` (`result-roundtrip-main.txt`: 36 of 53 change on main;
  `result-roundtrip-proto.txt`: 46 unchanged, 6 visible, one input does not convert inline in either build;
  multi-line written texts are on one line with `\n`).
- `write-all.ps1` writes back every input of `Compare-ConversionOutputs.ps1` (its `inputs.json`) in both modes;
  `write-compare.py` compares two runs (`result-write-compare-prototype.txt`: 8147 cases, 17 differ, 0 newly refused,
  0 newly written; each difference adds a structure's colour switch).
- `unwritable.ps1`: OMML built from the converter's output with edits that imitate Word (U1–U10;
  `result-unwritable-main.txt`, `result-unwritable-proto.txt`).
- `word-color.ps1` with `word-cases.txt` (hidden Word, saved and reopened; each `m:oMath` in `word/`) and
  `word-writeback.ps1`; results in `result-word-prototype.txt`. Its W1 run used an earlier prototype that also wrote
  the colours of structures that draw nothing (15 cases, 0 failed). `prototype-rows.txt` holds the rows as the final
  prototype writes them (R117 now without the switch before `x_i`); W1 confirms them.

## 4. Constraints

- **Compatibility:** no public API, setting, message text or file format change. net472, C# as now.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3; the converter; the add-in; the probes and results under
  `.agents/tasks/`; past specs.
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
- **Existing tests:** no expectation changes (the full Core suite passes against the prototype, 6976 of 6976). The
  test helper `OmmlLatexWriterTests.Normalize` (both `asWord` values share the line
  `math.Descendants(M + "ctrlPr").Remove();`) keeps an `m:ctrlPr` that has a `w:color` and is a child of the
  properties element of a structure that draws characters (Word keeps it, WORD-BEHAVIOR.md), and removes the others.
  With this change and main's writer, `SupportedAndNested(source: "\textcolor{blue}{\frac{\mathbf{A}}{\hat{x}}}")`
  fails (the only failure), which shows the helper now checks the colour.

## 5. Non-goals

- Keeping the `m:ctrlPr` colours of structures that draw nothing (scripts, functions, limits, equation arrays,
  matrices, phantoms) or of boxes: they draw nothing in a filled argument, and main drops them as well.
- Removing the repeated colour switches inside a coloured structure (`\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}…`)
  or elsewhere; the writer already repeats them today.
- Writing colours LaTeX cannot express (a structure coloured unlike its content) in any approximate way.
- Any converter change, any change to how colours are parsed, and any refactoring of the writer beyond 3.3.

## 6. Implementation freedom

- How the writability check and the switch are implemented (the prototype is one way), within 3.2.
- How the tests are grouped (theories or facts), as long as every case of section 7 is covered with its exact
  expectation.

## 7. Acceptance criteria

Expected values come from the prototype (`probes/result-roundtrip-proto.txt`, `result-word-prototype.txt`,
`result-unwritable-proto.txt`, `result-write-compare-prototype.txt`). "Exact" means `XNode.DeepEquals` without
normalization; "visible" means exactly equal after removing from both the `m:ctrlPr` of structures that draw nothing
and any properties element this leaves empty.

**C1 — round trip of the converter's output (theory, `StructureColorWriterTests`, inline, strict):** each source is
converted, written with `OmmlLatexWriter.Write`, and the written text converted again; the written text is the second
column (`\n` stands for a line feed), and the two `m:oMath` elements are equal as the third column says. On main
36 of these rows change visibly on the second conversion (`result-roundtrip-main.txt`), and 2 more are written
differently (`\color{red}a\frac{b}{c}d`, `\textcolor{red}{1:\frac{b}{c}}`: main writes no switch before the structure), so 38 rows fail before the change; the other 14
are guard cases that already hold.

| Source | Written | Equal |
|---|---|---|
| `\textcolor{red}{\frac{a}{b}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` | exact |
| `a\textcolor{red}{\frac{a}{b}}c` | `a{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}c` | exact |
| `\color{red}\frac{a}{b}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` | exact |
| `\color{red}a\frac{b}{c}d` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}b}{\color[HTML]{FF0000}c}\color[HTML]{FF0000}d` | exact |
| `\textcolor{red}{\frac{\textcolor{blue}{a}}{\textcolor{blue}{b}}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{0000FF}a}{\color[HTML]{0000FF}b}` | exact |
| `\textcolor{red}{\sqrt{x}}` | `\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\sqrt{\textcolor{blue}{x}}}` | `\color[HTML]{FF0000}\sqrt{\color[HTML]{0000FF}x}` | exact |
| `\textcolor{red}{\sqrt[3]{x}}` | `\color[HTML]{FF0000}\sqrt[\color[HTML]{FF0000}3]{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\left(x\right)}` | `\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\right)` | exact |
| `\textcolor{red}{\left(\textcolor{blue}{x}\right)}` | `\color[HTML]{FF0000}\left(\color[HTML]{0000FF}x\right)` | exact |
| `\left(\textcolor{red}{x}\right)` | `\left(\color[HTML]{FF0000}x\right)` | exact |
| `\textcolor{red}{\sum_{i}x_i}` | `\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}\color[HTML]{FF0000}x_{\color[HTML]{FF0000}i}` | exact |
| `\textcolor{red}{\sum_{i}}x_i` | `{\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}}x_{i}` | exact |
| `\textcolor{red}{\int_0^1 f}` | `\color[HTML]{FF0000}\int_{\color[HTML]{FF0000}0}^{\color[HTML]{FF0000}1}\color[HTML]{FF0000}f` | exact |
| `\textcolor{red}{\hat{x}}` | `\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\overline{x}}` | `\color[HTML]{FF0000}\overline{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\underbrace{x}_{n}}` | `\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}_{\color[HTML]{FF0000}n}` | exact |
| `\textcolor{red}{\overbrace{x}}` | `\color[HTML]{FF0000}\overbrace{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\boxed{x}}` | `\color[HTML]{FF0000}\boxed{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\cancel{x}}` | `\color[HTML]{FF0000}\cancel{\color[HTML]{FF0000}x}` | exact |
| `\textcolor{red}{\binom{n}{k}}` | `\color[HTML]{FF0000}\binom{\color[HTML]{FF0000}n}{\color[HTML]{FF0000}k}` | exact |
| `\textcolor{red}{\sin x}` | `\color[HTML]{FF0000}\sin\color[HTML]{FF0000}x` | exact |
| `\textcolor{red}{\lim_{n} a}` | `\color[HTML]{FF0000}\lim_{\color[HTML]{FF0000}n}\color[HTML]{FF0000}a` | exact |
| `\textcolor{red}{x^{2}}` | `\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}` | exact |
| `\textcolor{red}{\begin{pmatrix}a&b\end{pmatrix}}` | `\color[HTML]{FF0000}\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}` | exact |
| `\textcolor{red}{\phantom{x}}` | `\phantom{\color[HTML]{FF0000}x}` | visible |
| `\textcolor{red}{\underset{a}{b}}` | `\underset{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` | visible |
| `\textcolor{red}{\xrightarrow{f}}` | `\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}` | exact |
| `\textcolor{red}{\frac{\sqrt{a}}{b}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{\color[HTML]{FF0000}b}` | exact |
| `\frac{\textcolor{red}{\sqrt{a}}}{b}` | `\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{b}` | exact |
| `\textcolor{red}{\frac{a}{b}}\frac{c}{d}` | `{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}\frac{c}{d}` | exact |
| `\textcolor{red}{\frac{a}{b}}+\textcolor{blue}{\frac{c}{d}}` | `{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}+\color[HTML]{0000FF}\frac{\color[HTML]{0000FF}c}{\color[HTML]{0000FF}d}` | exact |
| `\frac{\color{red}a}{\color{red}b}` | `\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` | exact |
| `\textcolor{red}{1:\frac{b}{c}}` | `\color[HTML]{FF0000}1\color[HTML]{FF0000}:\color[HTML]{FF0000}\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}b}{\color[HTML]{FF0000}c}` | exact |
| `\textcolor{red}{\mathbf{\frac{a}{b}}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\mathbf{a}}{\color[HTML]{FF0000}\mathbf{b}}` | exact |
| `\mathbf{\textcolor{red}{\frac{a}{b}}}` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\mathbf{a}}{\color[HTML]{FF0000}\mathbf{b}}` | exact |
| `\textcolor{red}{\frac{a}{b}}^{2}` | `{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}^{2}` | exact |
| `\textcolor{red}{\begin{smallmatrix}a&b\end{smallmatrix}}` | `\begin{smallmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{smallmatrix}` | visible |
| `\color{red}\begin{smallmatrix}a&b\end{smallmatrix}` | `\begin{smallmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{smallmatrix}` | visible |
| `a\textcolor{red}{\begin{smallmatrix}a\end{smallmatrix}}b` | `a\begin{smallmatrix}\color[HTML]{FF0000}a\end{smallmatrix}b` | visible |
| `\textcolor{red}{\begin{bmatrix}a&b\end{bmatrix}}` | `\color[HTML]{FF0000}\begin{bmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{bmatrix}` | exact |
| `\textcolor{red}{\begin{Bmatrix}a&b\end{Bmatrix}}` | `\color[HTML]{FF0000}\begin{Bmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{Bmatrix}` | exact |
| `\textcolor{red}{\begin{vmatrix}a&b\end{vmatrix}}` | `\color[HTML]{FF0000}\begin{vmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{vmatrix}` | exact |
| `\textcolor{red}{\begin{Vmatrix}a&b\end{Vmatrix}}` | `\color[HTML]{FF0000}\begin{Vmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{Vmatrix}` | exact |
| `\textcolor{red}{\begin{cases}a&b\\c&d\end{cases}}` | `\color[HTML]{FF0000}\begin{cases}\n  \color[HTML]{FF0000}a & \color[HTML]{FF0000}b\\\n  \color[HTML]{FF0000}c & \color[HTML]{FF0000}d\n\end{cases}` | exact |
| `\left(\color{red}\begin{matrix}a\end{matrix}\right)` | `\begin{pmatrix}\color[HTML]{FF0000}a\end{pmatrix}` | visible |
| `\underbrace{\color{red}x}_{n}` | `\underbrace{\color[HTML]{FF0000}x}_{n}` | exact |
| `\textcolor{red}{\underbrace{x}}_{n}` | `{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}_{n}` | exact |
| `\begin{pmatrix}\textcolor{red}{a}&b\end{pmatrix}` | `\begin{pmatrix}\color[HTML]{FF0000}a & b\end{pmatrix}` | exact |
| `\textcolor{red}{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{x}}}}}}}}}` | `\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}}}}}}}}` | exact |
| `\color{red}\hat{\hat{\hat{\hat{\hat{\hat{\hat{\hat{x}}}}}}}}` | `\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}}}}}}}}` | exact |

Rows whose texts contain `|` (kept out of the table so the cell is not split):

- `\textcolor{red}{\left(x\middle|y\right)}` → `\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\middle|\color[HTML]{FF0000}y\right)` (exact)

**C2 — equations saved by Word (theory, display):** the test embeds the `m:oMath` of `probes/word/word-<n>.xml` verbatim
(as a string parsed with `LoadOptions.PreserveWhitespace`) and writes it in Display mode:

| n | What Word saved | Expected |
|---|---|---|
| 8 | `\frac{ab}{c}` coloured red as a whole | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}` |
| 9 | `ab:c` coloured red as a whole (the box has an `m:ctrlPr` colour) | `\color[HTML]{FF0000}ab\color[HTML]{FF0000}:\color[HTML]{FF0000}c` |
| 15 | `\frac{ab}{c}` with only the fraction's `m:ctrlPr` red, runs uncoloured, argument `m:ctrlPr` without colour | `OmmlNotWritableException`, `Construct` `m:ctrlPr` |
| 16 | `\textcolor{red}{\frac{ab}{c}}` with the fraction's `m:ctrlPr` colour removed, red argument `m:ctrlPr` | `\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}` |
| 17 | `\textcolor{red}{\sqrt{ab}}` with the radical's `m:ctrlPr` colour removed, red argument `m:ctrlPr` | `\sqrt{\color[HTML]{FF0000}ab}` |

**C3 — colours LaTeX cannot express, and colours that draw nothing (theory):** OMML built in the test from the
converter's output (inline; U8 and U10 display, as `\sideset` needs it), then written in the same mode:

| ID | Built from | Edit | Expected |
|---|---|---|---|
| U1 | `\textcolor{red}{\frac{a}{b}}` | remove every `w:color` inside `m:num` | `OmmlNotWritableException`, `m:ctrlPr` |
| U2 | `\frac{a}{b}` | add `m:fPr` > `m:ctrlPr` > `w:rPr` > `w:color` `FF0000` as the fraction's first child | `OmmlNotWritableException`, `m:ctrlPr` |
| U4 | `\color{red}a:b` | add `m:boxPr` > `m:ctrlPr` > `w:rPr` > `w:color` `FF0000` as the first child of each `m:box` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b` |
| U5 | `\textcolor{red}{\frac{\sqrt{a}}{b}}` | remove the `m:ctrlPr` of `m:radPr` | `OmmlNotWritableException`, `m:ctrlPr` |
| U6 | `\textcolor{red}{x^{2}}` | remove every `w:color` inside the first `m:e` (the base) | `x^{\color[HTML]{FF0000}2}` |
| U7 | `\textcolor{red}{\frac{x^{2}}{b}}` | remove the `m:ctrlPr` of `m:sSupPr` | `\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}}{\color[HTML]{FF0000}b}` |
| U8 | `\textcolor{red}{\sideset{_a}{_b}\sum}` | remove every `w:color` inside the `m:sub` of the `m:sPre` | `OmmlNotWritableException`, `m:ctrlPr` |
| U9 | `\textcolor{red}{\underbrace{x}_{\sqrt{n}}}` | remove the `m:ctrlPr` of the `m:radPr` (in the limit) | `\underset{\sqrt{\color[HTML]{FF0000}n}}{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}` |
| U10 | `\textcolor{red}{\sideset{_{\sqrt{a}}}{_b}\sum}` (display) | remove the `m:ctrlPr` of the `m:radPr` (in the `m:sub` of the `m:sPre`) | `OmmlNotWritableException`, `m:ctrlPr` |

On main U1, U2, U5 and U7–U10 are written without the structure's colour (`result-unwritable-main.txt`), so those rows
fail before the change.

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C3 | as above | as above | R1–R3 | Automated |
| C4 | The test helper change of section 4 | as stated there | R1 | Automated |
| C5 | Display `\textcolor{red}{\sideset{_a}{_b}\sum_i} x`: write and convert the written text again | written `\underset{\color[HTML]{FF0000}i}{\color[HTML]{FF0000}\sideset{_{\color[HTML]{FF0000}a}^{}}{_{\color[HTML]{FF0000}b}}\sum}x`; the two `m:oMath` equal in the visible sense (written text: `result-write-compare-prototype.txt`; the equality: the spec reviewer's run of `prototype.diff.txt`, 2027-01-02, where exact equality does not hold) | R1 (3.2 step 5) | Automated |
| C6 | The full Core suite | every existing test passes unchanged | R4 | Automated |
| C7 | Inline, OMML built in the test as in C3: (a) `\textcolor{red}{\underbrace{x}_{n}}`, (b) `\textcolor{red}{\overbrace{x}^{n}}`, each with every `w:color` inside the `m:lim` removed; written in Inline mode | (a) `\underset{n}{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}`, (b) `\overset{n}{\color[HTML]{FF0000}\overbrace{\color[HTML]{FF0000}x}}` (the spec reviewer's run of `prototype.diff.txt`, 2027-01-02; main writes `\underbrace{\color[HTML]{FF0000}x}_{n}` and `\overbrace{\color[HTML]{FF0000}x}^{n}`, so the case fails before the change) | R1 (3.2 step 5) | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | `0 differ` | R5 | Automated (Claude) |
| V2 | Claude: `probes/write-all.ps1` with main's Core and with the implementation's on the `inputs.json` of V1, then `probes/write-compare.py` | 0 newly refused, 0 newly written; every difference listed in `result-write-compare-prototype.txt` appears with the same texts; any other difference is for an input that only this task's new tests contain (V1 builds `inputs.json` from the working tree's test sources, so the count exceeds 8147) and only adds colour switches before structures (C3 and C7 edit the OMML of some of these inputs, so their tests do not give the plain text) | R4 | Automated (Claude) |
| V3 | Claude: `probes/roundtrip.ps1`, `probes/unwritable.ps1` and `probes/word-writeback.ps1` (on `probes/word/`) with the implementation's Core | identical to `result-roundtrip-proto.txt`, `result-unwritable-proto.txt` and the prototype part of `result-word-prototype.txt` (with rows 7 and 12 written without the doubled switch, as the final prototype writes them) | R1–R3 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, rows R110–R124 exactly as in `probes/prototype-rows.txt` (source and expected text of each) | each row passes (read back, replaced, equation and document unchanged) | R1 | Automated (Claude, Word) |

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

None. The review's question on uncoloured structures that draw nothing inside a coloured structure was decided by the
human on 2027-01-02 (option B: such colours are left out of the rule; the design ignores every colour of a structure
that draws nothing). The third review's question on uncoloured structures that draw characters in an `\underbrace`
limit or `\sideset` corner was resolved by applying the "writable" condition there too (3.2 step 5, U9, U10), which
R4 and 3.1 already require.
