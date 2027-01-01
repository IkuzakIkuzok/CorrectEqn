# Keep `\&` from becoming an alignment point in equation array rows

- Status: Approved
- Task ID: 20261228-align-ampersand
- Branch: agents/align-ampersand

---

## 1. Objective

Issue #37: in `align`, `align*`, `aligned`, `split`, `gather`, `gathered` and the other constructs written as an
`m:eqArr`, the `&` that `\&` gives is a plain `&` run in the row. Word takes every `&` in a math run directly in a row as
an alignment point, so the row is split there, the `&` is not drawn, and the read-back takes it as an alignment `&`.
Success: `\&` in such a row is drawn as an ampersand and the row aligns at its own `&`; the read-back gives `\&` again;
everything outside those rows converts and reads back exactly as on main.

## 2. Requirements

- R1: A run made from `\&` that ends up as a direct child of an `m:eqArr` row (`m:eqArr/m:e`) is written inside an
  `m:box` with no properties, alone in the box's `m:e`.
- R2: Every other output is unchanged from main: `\&` outside equation array rows, `\&` inside a structure in a row
  (fraction, script, delimiter, size box, matrix cell, …), the alignment `&` itself, and every input without `\&`.
- R3: The writer reads such a box back as `\&`, also next to a boxed `:` or relation (`\&:=b` in a row), and the text
  converts back to the same OMML. Equations written by main (a plain `&` run for `\&` outside rows) read back as on
  main.
- R4: The LaTeX reference (English and Japanese) says that `\&` in an alignment row gives an ampersand, and how to
  repair equations converted by earlier versions.

## 3. Design

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Which runs are boxed.** After the whole input is parsed (`LatexParser.Parse`, before `FinishLabels`), every
`m:eqArr` in the result is visited, nested ones included. For each of its rows (`m:e` children), each `m:r` child that
was made from the control symbol `\&` (and from no other token) is replaced by
`<m:box><m:e>` + that run unchanged `</m:e></m:box>`. Nothing else changes: the run keeps its `m:rPr` (`m:sty` from
`\mathrm` etc.) and `w:rPr` (colour); runs around it (letters, the U+2004 runs of `\;`) stay outside the box; two
adjacent `\&` give two boxes. The `m:eqArr` elements the converter writes are:

- the environments `align`, `align*`, `aligned`, `split`, `gather`, `gather*`, `gathered`, and `equation` /
  `equation*` with a number or tag (a lone numbered row, also `a\&b\tag{1}` in plain display math);
- the upper label of `\xrightarrow[…]{…}` / `\xleftarrow[…]{…}` when both labels are given (its first row);
- in approximate conversion only, `multline` / `multline*`, which are approximated by `gather` / `gather*`
  (`\begin{multline}a\&b\\c\end{multline}`: row 1 `r(a) box(e(r(&))) r(b)`; prototype, `ConvertApproximately`).

A `\&` run that is not a direct child of a row is never boxed: in a fraction, script, `\left…\right`, root, size box
(`\scriptstyle`), function argument, large-operator limit, accent, bar, border box, group character, matrix or `cases`
cell, `\overset`, or outside any `m:eqArr`. `\&` in `\text{…}` and in `\operatorname{…}` is not a run of its own and is
unchanged.

Reason (Word, recorded in `docs/WORD-BEHAVIOR.md`, "A literal `&` in an equation array row"): only an `&` in a math run
directly in a row is an alignment point; inside any structure it is drawn and ignored for alignment. An `&` alone in a
propertyless `m:box` directly in a row is drawn, does not split the row, looks the same as a plain `&` run, and Word
keeps the box through insertion, saving and reopening. Boxing only these runs keeps all other output, and the read-back
of equations already in documents, as on main (option "B" of the design discussion; boxing every `\&` made main's
plain-run equations unreadable, since the writer's reconversion check would get a box).

Examples (prototype `probes/prototype-b.diff`, display; `?` in the dump is U+2004):

| Input | Row 1 children |
|---|---|
| `\begin{aligned}a\&b&=c\\dd&=e\end{aligned}` | `r(a) box(e(r(&))) r(b) r(&) r(=) r(c)`; row 2 `r(d) r(d) r(&) r(=) r(e)` unchanged |
| `\begin{aligned}\mathrm{a\&b}&=c\end{aligned}` | `r(a sty=p) box(e(r(& sty=p))) r(b sty=p) r(&) r(=) r(c)` |
| `\begin{aligned}\textcolor{red}{a\&b}&=c\end{aligned}` | the three runs keep `w:color FF0000`, the middle one inside the box |
| `\begin{aligned}a\;\&\;b&=c\end{aligned}` | `r(a) r(U+2004) box(e(r(&))) r(U+2004) r(b) r(&) …` |
| `\begin{aligned}\&\&&=c\end{aligned}` | `box(e(r(&))) box(e(r(&))) r(&) r(=) r(c)` |
| `\begin{aligned}\&^2&=c\end{aligned}` | `sSup(e(r(&)), sup(r(2))) r(&) …` (unchanged: the run is in the script base) |
| `\begin{aligned}\frac{a\&b}{2}&=c\end{aligned}`, `\begin{aligned}{\scriptstyle a\&b}&=c\end{aligned}` | unchanged |
| `a\&b\tag{1}` (display) | `eqArr(maxDist 1)` row `r(a) box(e(r(&))) r(b) r(#) r((1))` |
| `\xrightarrow[x]{a\&b}` | upper row `r(a) box(e(r(&))) r(b)`, the lower label `x` unchanged |
| `\begin{aligned}\begin{aligned}a\&b&=c\end{aligned}&=d\end{aligned}` | the inner row is boxed |
| `a\&b` (no `m:eqArr`), `\begin{cases}a\&b&c\end{cases}` | unchanged (plain `&` run) |

Approximate conversion (`ConvertApproximately`) and the editor's structure reading go through the same `Parse` and give
the same OMML. Errors are unchanged, with one exception: the box adds two levels (`m:box`, `m:e`) above a boxed run,
and these count toward the existing nesting limit (`OmmlNesting.MaxParagraphDepth`) like any other structure. An input
at the edge of the limit can therefore fail where main converted it: `\sqrt{` × 122 + `\begin{aligned}a\&b\end{aligned}`
+ `}` × 122 (Inline) is refused with `NestingLimit` at 732, while × 121 converts (prototype; on main × 122 converts and
× 123 fails).

**Writer.** `OmmlLatexWriter` already reads a propertyless box holding one `&` run as `\&`, and never takes it for an
alignment mark (only `m:r` children of a row are). One change: the box is independent of relation correction, like the
boxes of `!` and `\triangle` (`Independent` in `OmmlLatexWriter.Layout.cs`): a box whose first run's text is `&` is
never grouped with an adjacent boxed relation. Without it, `\begin{aligned}\&:=b&=c\end{aligned}` is refused
(`OmmlNotWritableException`, `m:t`); with it, it reads back as `\&:=b &= c`.

Read-back (prototype, `probes/result-roundtrip-b.txt`; every case converts back to the same OMML):

| Input | Mode | Read-back |
|---|---|---|
| `\begin{aligned}a\&b&=c\\dd&=e\end{aligned}` | Inline | `\begin{aligned}` LF `  a\&b &= c\\` LF `  dd &= e` LF `\end{aligned}` |
| same | Display | `\begin{align*}` LF `  a\&b &= c\\` LF `  dd &= e` LF `\end{align*}` |
| `\begin{aligned}a\;\&\;b&=c\end{aligned}` | Inline | `\begin{aligned}a\;\&\;b &= c\end{aligned}` |
| `\begin{gathered}a\&b\\c\end{gathered}` | Display | `\begin{gather*}` LF `  a\&b\\` LF `  c` LF `\end{gather*}` |
| `\begin{aligned}\&&=c\end{aligned}` | Inline | `\begin{aligned}\& &= c\end{aligned}` |
| `\begin{aligned}\&\&&=c\end{aligned}` | Inline | `\begin{aligned}\&\& &= c\end{aligned}` |
| `\begin{aligned}\&:=b&=c\end{aligned}` | Inline | `\begin{aligned}\&:=b &= c\end{aligned}` |
| `\begin{aligned}\mathrm{a\&b}&=c\end{aligned}` | Inline | `\begin{aligned}\mathrm{a}\mathrm{\&}\mathrm{b} &= c\end{aligned}` |
| `\begin{aligned}\textcolor{red}{a\&b}&=c\end{aligned}` | Inline | `\begin{aligned}\color[HTML]{FF0000}a\color[HTML]{FF0000}\&\color[HTML]{FF0000}b &= c\end{aligned}` |
| `\begin{align}a\&b&=c\label{x}\\d&=e\end{align}` | Display | `\begin{align}` LF `  a\&b &= c\label{x}\\` LF `  d &= e` LF `\end{align}` |
| `\begin{split}a\&b&=c\\d&=e\end{split}` | Display | `\begin{align*}` LF `  a\&b &= c\\` LF `  d &= e` LF `\end{align*}` |
| `a\&b\tag{1}` | Display | `a\&b\tag{1}` |
| `\begin{aligned}\begin{aligned}a\&b&=c\end{aligned}&=d\end{aligned}` | Inline | `\begin{aligned}\begin{aligned}a\&b &= c\end{aligned} &= d\end{aligned}` |

(LF is U+000A. The split `\mathrm{…}` and `\color[HTML]` spellings are the writer's existing spelling around a box,
as for `\mathrm{a!b}` → `\mathrm{a}\mathrm{!}\mathrm{b}` on main.)

Equations written by main stay readable (`probes/result-legacy.txt`: main's OMML read with the prototype writer):
`a\&b`, `\&`, `x^{a\&b}`, `\frac{\&}{2}`, `\begin{cases}a\&b&c\end{cases}`, `a\;\&\;b` read back as on main. Main's
plain `&` runs in alignment rows stay as they were: Word already split those rows, and the read-back still takes such
an `&` as an alignment `&` or refuses the row (a non-goal; see R4 for the documented repair).

**Word.** Probed for this spec (`docs/WORD-BEHAVIOR.md`, "A literal `&` in an equation array row"): the boxed `&`
aligns and draws correctly in `aligned` (display and inline), `align` with two pairs, `split`, `gathered`; Word keeps
the box after insertion, saving and reopening and reads back `a\&b &= c`; editing next to the box (caret, typing after
it, Backspace and Delete selecting then deleting the box, Ctrl+Z) keeps the rows aligned. Typing inside the box (caret
right after the `&`) puts the letter in the box, and the read-back then refuses the equation, as it does for a boxed
`:` or `!` holding more text. The arrow label row was not probed in Word; boxing there gives the same look as outside
alignment (the box looks like a plain `&`), and the render check G1 (section 7) covers it.

### 3.3 Structure

- `CorrectEqn.Core/Parsing/LatexParser.cs`: mark the run that `Symbol` makes for `\&` (an `XObject` annotation or an
  equivalent that never reaches the output), and box the marked runs that are row children, in one pass at the end of
  `Parse` as described in 3.2. The mark must survive every path by which a `\&` run reaches a row (sequence items,
  `Argument` of a style command such as `\mathrm\&`, macro expansion, colour scopes).
- `CorrectEqn.Core/Writing/OmmlLatexWriter.Layout.cs`: `Independent` also matches a box whose first run's text is `&`;
  update its comment.
- New test file `CorrectEqn.Core.Tests/Conversion/AlignmentAmpersandTests.cs` for section 7.
- `docs/LATEX-REFERENCE.md`: a new paragraph right after the paragraph that starts "`\iff`, `\implies`, and
  `\impliedby` include the spaces amsmath puts around their arrows":
  "In `align`, `align*`, `aligned`, `split`, `gather`, `gather*` and `gathered`, and in a display equation with a number
  or `\tag`, `\&` gives an ampersand and is not an alignment point. In equations converted there by earlier versions
  of CorrectEqn, such an ampersand was taken as an alignment point and was not shown; write the equation again in the
  LaTeX Editor."
- `docs/LATEX-REFERENCE.ja.md`: a new paragraph right after the paragraph that starts 「`\iff`、`\implies`、`\impliedby`
  には」:
  「`align`、`align*`、`aligned`、`split`、`gather`、`gather*`、`gathered` と、番号や `\tag` の付いた別行立ての数式でも、`\&` はアンパサンドになり、揃え位置にはなりません。以前の版の CorrectEqn でこれらに変換した数式では、このアンパサンドが揃え位置として扱われ、表示されていませんでした。LaTeX エディタで数式を書き直してください。」
  The arrow labels are not named: whether earlier versions' plain `&` there was taken as an alignment point was not
  probed.

## 4. Constraints

- Compatibility: Core net472 BCL only; tests use xUnit only. No public API change.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; test files ASCII only, non-ASCII characters
  as `\uXXXX` (U+2004 as `\u2004`).
- Design rules (docs/DEVELOPMENT.md and the existing code):
  - All LaTeX knowledge stays in Core; the add-in is not changed.
  - `OmmlLatexWriter` reads equations in the form `WordOpenXML` returns; the writer offers only text that converts back
    to the same OMML, and its reconversion check stays the last guard. Word returns the box unchanged after insertion
    (probe `result-amp-storage.txt`). Check writer changes against equations read back from Word, not only against
    the converter's OMML.
  - Check OMML output against Word; the findings are recorded in `docs/WORD-BEHAVIOR.md` (done for this spec).
  - User documents describe what users write and get, not how the implementation works; English and Japanese
    describe the same behaviour, each understandable on its own (`ReferenceConsistencyTests` C1–C6 keep passing).
    Describe the current behaviour, without release-note wording unless history is relevant; keep one feature per
    paragraph and start a new paragraph rather than appending to an existing one.
- Existing tests whose expectations change: none. A full Core test run against the prototype
  (`probes/prototype-b.diff`, 2026-12-28) passed all 5,941 tests unchanged.
- `Compare-ConversionOutputs.ps1 -Readers` against main on the inputs of main's tests: 0 differences (prototype,
  4,628 inputs). The new tests add inputs; their differences must all come from inputs with `\&` directly in an
  `m:eqArr` row (checked by Claude).

## 5. Non-goals

- Repairing equations already in documents whose alignment rows hold a plain `&` from `\&` (the writer keeps main's
  reading of them).
- Changing `\&` anywhere else, including boxing every `\&`.
- Typing inside the box in Word (the read-back refuses `&` plus other text in a box, as for `:` and `!`).
- `\text{…}` escapes (#38), `\And` (amsmath, waits for this issue), `\dots` (#34).
- The writer's spelling of style and colour runs split by a box (`\mathrm{a}\mathrm{\&}\mathrm{b}`).
- Refactoring the relation-correction boxes or `AlwaysBoxed`.

**Later note (2027-01-01)**: In the item "`\text{…}` escapes (#38), `\And` (amsmath, waits for this issue), `\dots` (#34).", the `\dots` part was resolved in task 20270101-amsmath-dots (issue #34).

**Later note (2027-01-01)**: In the same item, the `\And` part was resolved in task 20270101-amsmath-and.

## 6. Implementation freedom

- How the `\&` run is marked and how the final pass finds the rows (an annotation, a set of marked elements, …), as
  long as the mark never appears in the output and nothing but the runs of `\&` is boxed.
- Splitting and naming of private methods; test layout and helper names.

## 7. Acceptance criteria

Expected values are from the prototype (`probes/prototype-b.diff`) unless marked main. "Row children" means the child
elements of an `m:eqArr/m:e`, written as in 3.2 (`r(x)` a run with text `x`; `box(…)` a propertyless `m:box`).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | Strict conversion, Inline and Display (`a\&b\tag{1}`: Display only; Inline is refused with `MisplacedToken` on main and in the prototype), each input of the 3.2 Examples table that has a boxed row | Row children exactly as in that table: each `\&` run is the only child of the `m:e` of a propertyless `m:box` (no `m:boxPr`), with the same `m:rPr` / `w:rPr` as on main; the runs around it, the alignment `&` runs and the other rows are as on main | R1 | Automated |
| C2 | Strict conversion. Display only (these environments are display-only): `\begin{align}a\&b&=c&x&=y\\dd&=e&z&=w\end{align}`, `\begin{align*}a\&b&=c&x&=y\\dd&=e&z&=w\end{align*}`, `\begin{gather}a\&b\\c\end{gather}`, `\begin{equation}a\&b\tag{1}\end{equation}`. Inline and Display: `\begin{gathered}a\&b\\c\end{gathered}`, `\begin{split}a\&b&=c\\d&=e\end{split}`, `\begin{aligned}\mathbf\&&=c\end{aligned}`, and with the macros `LatexMacros.Parse(@"\newcommand{\amp}{\&}")`: `\begin{aligned}a\amp b&=c\end{aligned}` | Exactly one `m:box` holding an `&` run in each, as in C1 (the `\mathbf` run keeps `m:sty b`); the alignment `&` runs stay plain `m:r` children of the rows (`align`/`align*`: 6, `aligned`/`split`: 1 per row with one `&`, `gather`/`gathered`/`equation`: 0); the macro case gives a paragraph DeepEqual to `\begin{aligned}a\&b&=c\end{aligned}` | R1 | Automated |
| C3 | Strict conversion, Inline and Display: `a\&b`, `\&`, `x^{a\&b}`, `\frac{\&}{2}`, `\begin{cases}a\&b&c\end{cases}`, `\begin{aligned}\&^2&=c\end{aligned}`, `\begin{aligned}\frac{a\&b}{2}&=c\end{aligned}`, `\begin{aligned}{\scriptstyle a\&b}&=c\end{aligned}`, `\begin{aligned}\left(a\&b\right)&=c\end{aligned}`, `\begin{aligned}\sqrt{a\&b}&=c\end{aligned}`, `\begin{aligned}\text{a\&b}&=c\end{aligned}`, `\begin{aligned}\operatorname{a\&b}x&=c\end{aligned}` | The paragraph holds no `m:box` with no `m:boxPr` whose `m:e` has exactly one child, an `m:r` with text `&` (main gives none for these inputs; the `\scriptstyle` box has `m:argPr` and several runs). For `a\&b` the `m:oMath` children are exactly `r(a) r(&) r(b)` | R2 | Automated |
| C4 | `ConvertApproximately` of `\begin{aligned}a\&b&=c\\dd&=e\end{aligned}` (Inline); `ConvertApproximately` of `\begin{multline}a\&b\\c\end{multline}` and `\begin{multline*}a\&b\\c\end{multline*}` (Display) | `aligned`: the same paragraph as strict conversion (DeepEqual), with no approximations. `multline` / `multline*`: one approximation, as on main; row 1 children `r(a) box(e(r(&))) r(b)`, row 2 as on main (`r(c)` and, for `multline`, the number) | R1 | Automated |
| L1 | Strict conversion, Inline: `\sqrt{` × 122 + `\begin{aligned}a\&b\end{aligned}` + `}` × 122; and the same with × 121 | × 122: `LatexConversionException`, `NestingLimit`, position 732. × 121: converts, and the innermost row's children are `r(a) box(e(r(&))) r(b)` | 3.2 (errors) | Automated |
| W1 | For each row of the 3.2 Read-back table: convert (strict, the given mode), write with `OmmlLatexWriter.Write` | Exactly the text in the table (LF = `\n`); converting that text again gives a DeepEqual paragraph | R3 | Automated |
| W2 | `\begin{aligned}\&:=b&=c\end{aligned}`, Inline and Display | Read-back `\begin{aligned}\&:=b &= c\end{aligned}` (Inline) / `\begin{align*}` LF `  \&:=b &= c` LF `\end{align*}` (Display), converting back to the same OMML. This case fails without the `Independent` change (prototype without it: `OmmlNotWritableException`) | R3 | Automated |
| W3 | Main's OMML built in the test (no conversion): `<m:oMath>` with runs `a`, `&`, `b` (plain, no box), Inline; and `<m:oMath>` with `m:f` whose `m:num` holds a run `&` and `m:den` a run `2`, Display | Read-back `a\&b` and `\frac{\&}{2}` (as on main, `result-legacy.txt`) | R3 | Automated |
| D1 | `docs/LATEX-REFERENCE.md` and `.ja.md` | The paragraphs of 3.3, each as a paragraph of its own at the named place; `ReferenceConsistencyTests` pass | R4 | Automated (existing tests) + review |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | Every differing case comes from an input with `\&` directly in an `m:eqArr` row; no other input differs (checked by Claude) | R2 | Automated (validation) |
| G1 | Render check (Claude, after the human's go-ahead with Word closed): `tools/render/Invoke-ConversionRender.ps1` with `probes/render-check.tsv` on the implementation build | In each of A1–A6 the `&` from `\&` is drawn; in A1, A2, A5 and A6 the `=` of the first row is in the same column as the `=` of the `dd = e` row; in A3 the first `=` of each row is in one column and the second `=` of each row is in one column; in A4 both rows are centred; X1 `\xrightarrow[x]{a\&b}` shows "a&b" above the arrow and `x` below it, the same arrangement as X2 `\xrightarrow[x]{ab}` with an `&` drawn between `a` and `b` | R1 | Automated (validation, by eye) |
| G2 | Word check (Claude, after the human's go-ahead with Word closed; Release build with test automation): a copy of `probes/amp-storage.ps1` (for example `probes/g2-storage.ps1`) with its cases replaced by `\begin{aligned}\mathrm{a\&b}&=c\\dd&=e\end{aligned}`, `\begin{aligned}\textcolor{red}{a\&b}&=c\\dd&=e\end{aligned}`, `\begin{aligned}\&:=b&=c\\dd&=e\end{aligned}` (display) and `\begin{aligned}a\&b&=c\\dd&=e\end{aligned}` (inline), its result and progress files renamed (so that `result-amp-storage.txt` and `progress-amp-storage.log`, cited in `docs/WORD-BEHAVIOR.md`, stay as recorded), and `Show-Item` extended to print each run's `w:color` (the script prints only `m:sty` and `nor`), on the implementation build | After insertion, after saving and after reopening, each `&` from `\&` is still alone in its own `m:box` (with its `m:sty p` / `w:color FF0000`), not merged with a neighbouring run; the read-back of the reopened equation (the implementation's writer) is, in the order of the cases (prototype, `OmmlLatexWriter.Write` of the converter's OMML): `\begin{align*}` LF `  \mathrm{a}\mathrm{\&}\mathrm{b} &= c\\` LF `  dd &= e` LF `\end{align*}`; `\begin{align*}` LF `  \color[HTML]{FF0000}a\color[HTML]{FF0000}\&\color[HTML]{FF0000}b &= c\\` LF `  dd &= e` LF `\end{align*}`; `\begin{align*}` LF `  \&:=b &= c\\` LF `  dd &= e` LF `\end{align*}`; `\begin{aligned}` LF `  a\&b &= c\\` LF `  dd &= e` LF `\end{aligned}` | R1, R3 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Set the input mode to half-width alphanumeric (any way). Type `$$\begin{aligned}a\&b&=c\\dd&=e\end{aligned}$$` in the document. Select it with Ctrl+A. In the ribbon, on the 「挿入」 tab, in the 「LaTeX」 group, click the button 「LaTeX → 数式」. | No message box. One display equation of two rows: "a&b = c" above "dd = e", the two `=` signs in one column; the `&` is drawn between `a` and `b` with no gap wider than around the other letters. | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/base/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

G1 and G2 need Word (hidden, started by the render tool or the harness): Claude runs them only after the human confirms
Word is closed; G2 needs a Release build with `-p:EnableTestAutomation=true`, rebuilt without it afterwards.

## 9. Open questions

-
