# Show a literal `#` in equation array rows

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261228-hash-in-rows
- Branch: agents/hash-in-rows
- Issue: #47

---

## 1. Objective

Word takes the first `#` in a math run directly in an `m:eqArr` row as the separator before the equation number, and
does not draw a `#` there in an unnumbered row. The converter writes `\#` as such a run, so `x\#y\tag{1}` shows the
body `x` with the number `y(1)`, and `\begin{gathered}x\#y\end{gathered}` shows `xy`. `\text{\#}` alone in a row is
not drawn either. This task writes these `#` characters in the form Word draws, as #37 did for `\&`: a box.

Success: every `\#` and `\text{\#}` written directly in a row is drawn, the number stays after it, and the equation
reads back to the same LaTeX.

## 2. Requirements

- R1: A run made from `\#` that is a direct child of an `m:eqArr` row is written alone in a propertyless `m:box`, in
  every place where #37 boxes `\&` (3.2).
- R2: A normal-text run made from `\text{\#}` (and the other text commands) whose whole text is `#` is boxed in the
  same places, as #37 (task 20261228-text-escapes) boxes `\text{\&}`.
- R3: Nothing else changes: `\#` elsewhere, `#` in a longer text, unescaped `#` in text, alignment `&` and the
  number separator `#` stay as on main.
- R4: The writer reads the new OMML back to the same LaTeX (round trip), also after Word merges the runs around the box.
  Equations already in documents read back as 3.2 says; the writer's reconversion check is not relaxed.
- R5: The user documentation (English and Japanese) says that `\#` is shown in those environments and how equations
  converted by earlier versions read back.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Which runs are boxed.** The final pass that #37 added (`LatexParser.Parse` → `BoxLiteralAmpersands`, before
`FinishLabels`) boxes, in every `m:eqArr` of the result (nested ones included), each `m:r` child of a row (`m:e`) that
was made from one of:

- the control symbol `\&` (unchanged, #37);
- the control symbol `\#` (new; also through `\mathrm`, `\mathbf` and the other math fonts, `\textcolor`, macros);
- a text command (`\text`, `\textrm`, `\mbox`, `\textbf`, `\textit`) whose argument's content is exactly one escaped
  character, `\&` (unchanged, 20261228-text-escapes) or `\#` (new): `\text{\#}`.

Each such run is replaced by `<m:box><m:e>` + the run unchanged `</m:e></m:box>`: it keeps its `m:rPr` (`m:sty`,
`m:nor`) and `w:rPr` (colour, `w:b`). The places are those of #37: the environments `align`, `align*`, `aligned`,
`split`, `gather`, `gather*`, `gathered`, `equation` / `equation*` with a number or tag, a lone numbered row in plain
display math (`x\#y\tag{1}`), the upper label of `\xrightarrow[…]{…}` / `\xleftarrow[…]{…}` with both labels, and in
approximate conversion `multline` / `multline*`.

Not boxed (unchanged OMML): `\#` outside any `m:eqArr` (`a\#b`), inside a structure in a row (fraction, script,
`\left…\right`, root, size box, function argument, large-operator limit, accent, bar, border box, group character,
matrix or `cases` cell, `\overset`), in a text argument with other characters (`\text{a\#b}`, `\text{\#\#}`,
`\text{ \# }`, `\text{\&\#}`), an unescaped `#` in text (`\text{#}`, the writer's spelling for a legacy run, below),
`\operatorname{a\#b}`. The `#` runs the converter writes as number separators, and `&` alignment runs, are never
marked. The number text of `\tag` keeps the rules of #43 (its own lone `&` / `#` boxes, and the refusal of a box
inside a `\label` bookmark); a box in the body is not inside the bookmark and is allowed with `\label`
(`x\#\label{e}\tag{1}` converts).

Reason (Word, recorded in `docs/WORD-BEHAVIOR.md`, "A literal `#` in an equation array row" and "The text of an
equation number"): a `#` in a math run directly in a row is the separator or is not drawn, and a normal-text run that
is exactly `#` is not drawn; a lone `#` in a propertyless box directly in a row is drawn, is never the separator, and
Word keeps the box through insertion, saving and reopening.

Examples (prototype `probes/prototype.diff`). "Row children" are the child elements of an `m:eqArr/m:e`: `r(x)` is a
run with text `x`, followed by its properties (`sty=p` / `sty=b` for `m:sty`, `nor` for `m:nor`, `b` for `w:b`,
`w:color FF0000`); `box(e(…))` is an `m:box` with no `m:boxPr`; other elements by their local name; U+2004 is written
as such:

| Input | Mode | Row children |
|---|---|---|
| `\begin{aligned}a\#b&=c\\dd&=e\end{aligned}` | both | row 1 `r(a) box(e(r(#))) r(b) r(&) r(=) r(c)`; row 2 `r(d) r(d) r(&) r(=) r(e)` unchanged |
| `\begin{aligned}\mathrm{a\#b}&=c\end{aligned}` | both | `r(a sty=p) box(e(r(# sty=p))) r(b sty=p) r(&) r(=) r(c)` |
| `\begin{aligned}\textcolor{red}{a\#b}&=c\end{aligned}` | both | the three runs keep `w:color FF0000`, the middle one inside the box |
| `\begin{aligned}a\;\#\;b&=c\end{aligned}` | both | `r(a) r(U+2004) box(e(r(#))) r(U+2004) r(b) r(&) r(=) r(c)` |
| `\begin{aligned}\#\#&=c\end{aligned}` | both | `box(e(r(#))) box(e(r(#))) r(&) r(=) r(c)` |
| `\begin{aligned}\&\#&=c\end{aligned}` | both | `box(e(r(&))) box(e(r(#))) r(&) r(=) r(c)` |
| `\begin{aligned}\#:=b&=c\end{aligned}` | both | `box(e(r(#))) r(U+2004) box(e(r(:))) box(e(r(=))) r(U+2004) r(b) r(&) r(=) r(c)` |
| `\begin{aligned}\mathbf\#&=c\end{aligned}` | Display | `box(e(r(# sty=b))) r(&) r(=) r(c)` |
| `x\#y\tag{1}` | Display | `eqArr(maxDist 1)` row `r(x) box(e(r(#))) r(y) r(#) r(() r(1 nor) r())` |
| `\begin{equation}x\#y\end{equation}` | Display | `r(x) box(e(r(#))) r(y) r(#) r(()` + the SEQ field runs + `r())` |
| `x\#\label{e}\tag{1}` | Display | `r(x) box(e(r(#))) r(#) r(() bookmarkStart r(1 nor) bookmarkEnd r())` |
| `\xrightarrow[x]{a\#b}` | both | upper row `r(a) box(e(r(#))) r(b)`, the lower label `x` unchanged |
| `\begin{aligned}\begin{aligned}a\#b&=c\end{aligned}&=d\end{aligned}` | both | the inner row is boxed |
| `\begin{multline}a\#b\\c\end{multline}` | Display, approximate | row 1 `r(a) box(e(r(#))) r(b)` |
| `\begin{aligned}\text{\#}&=c\end{aligned}` | both | `box(e(r(# nor))) r(&) r(=) r(c)` |
| `\begin{aligned}\textbf{\#}&=c\end{aligned}` | Display | `box(e(r(# nor b))) r(&) r(=) r(c)` |
| `\begin{aligned}\text{\#}\text{b}&=c\end{aligned}` | Display | `box(e(r(# nor))) r(b nor) r(&) r(=) r(c)` |
| `\text{\#}\tag{1}` | Display | `box(e(r(# nor))) r(#) r(() r(1 nor) r())` |
| `\begin{aligned}\#^2&=c\end{aligned}`, `\begin{aligned}\frac{a\#b}{2}&=c\end{aligned}` | both | unchanged: `sSup(e(r(#)) …)`, `f(num(r(a) r(#) r(b)) …)` |
| `a\#b`, `\begin{cases}a\#b&c\end{cases}`, `\begin{matrix}a\#b\end{matrix}` | both | unchanged (plain `#` run) |
| `\begin{aligned}\text{#}&=c\end{aligned}`, `\text{a\#b}`, `\text{\#\#}`, `\text{ \# }`, `\text{\&\#}` in a row | Display | unchanged (one normal-text run) |
| `\begin{aligned}\operatorname{a\#b}&=c\end{aligned}` | both | unchanged (`func(fName(r(a#b sty=p)) e())`) |

Approximate conversion and the editor's structure reading go through the same `Parse` and give the same OMML. Errors
are unchanged, with the exception #37 named: the box adds two levels toward the nesting limit
(`OmmlNesting.MaxParagraphDepth`). `\sqrt{` × 122 + `\begin{aligned}a\#b\end{aligned}` + `}` × 122 (Inline) is refused
with `NestingLimit` at 732, while × 121 converts; the same with `\text{\#}` in place of `a\#b` (prototype; on main
× 122 converts).

**Writer.** `OmmlLatexWriter` already reads a propertyless box holding one `#` run as `\#` (math) or `\text{\#}`
(normal text), and never takes a boxed `#` for the separator (#43). Two changes:

- A box whose first run's text is `#` is independent of relation correction, like the boxes of `!`, `\triangle` and
  `&` (`Independent` in `OmmlLatexWriter.Layout.cs`): never grouped with an adjacent boxed relation
  (`\#:=b` reads back as `\#:=b`).
- A normal-text run whose text is exactly `#` and that is a direct child of a row, outside a box (a legacy run of
  `\text{\#}` from main), is written `\text{#}`, as the same rule writes `\text{&}` for `&` today
  (`OmmlLatexWriter.NormalText`). `\text{#}` converts back to the same unboxed run, so such equations stay readable
  and keep their look (the `#` stays hidden, as on main).

Read-back (prototype; every case converts back to the same OMML; LF is U+000A):

| Input | Mode | Read-back |
|---|---|---|
| `\begin{aligned}a\#b&=c\\dd&=e\end{aligned}` | Inline | `\begin{aligned}` LF `  a\#b &= c\\` LF `  dd &= e` LF `\end{aligned}` |
| same | Display | `\begin{align*}` LF `  a\#b &= c\\` LF `  dd &= e` LF `\end{align*}` |
| `\begin{aligned}a\;\#\;b&=c\end{aligned}` | Inline | `\begin{aligned}a\;\#\;b &= c\end{aligned}` |
| `\begin{gathered}a\#b\\c\end{gathered}` | Display | `\begin{gather*}` LF `  a\#b\\` LF `  c` LF `\end{gather*}` |
| `\begin{aligned}\#&=c\end{aligned}` | Inline | `\begin{aligned}\# &= c\end{aligned}` |
| `\begin{aligned}\#\#&=c\end{aligned}` | Inline | `\begin{aligned}\#\# &= c\end{aligned}` |
| `\begin{aligned}\&\#&=c\end{aligned}` | Inline | `\begin{aligned}\&\# &= c\end{aligned}` |
| `\begin{aligned}\#:=b&=c\end{aligned}` | Inline | `\begin{aligned}\#:=b &= c\end{aligned}` |
| `\begin{aligned}\#:=b&=c\end{aligned}` | Display | `\begin{align*}` LF `  \#:=b &= c` LF `\end{align*}` |
| `\begin{aligned}\mathrm{a\#b}&=c\end{aligned}` | Inline | `\begin{aligned}\mathrm{a}\mathrm{\#}\mathrm{b} &= c\end{aligned}` |
| `\begin{aligned}\textcolor{red}{a\#b}&=c\end{aligned}` | Inline | `\begin{aligned}\color[HTML]{FF0000}a\color[HTML]{FF0000}\#\color[HTML]{FF0000}b &= c\end{aligned}` |
| `\begin{align}a\#b&=c\label{x}\\d&=e\end{align}` | Display | `\begin{align}` LF `  a\#b &= c\label{x}\\` LF `  d &= e` LF `\end{align}` |
| `\begin{split}a\#b&=c\\d&=e\end{split}` | Display | `\begin{align*}` LF `  a\#b &= c\\` LF `  d &= e` LF `\end{align*}` |
| `\begin{gather}a\#b\\c\end{gather}` | Display | `\begin{gather}` LF `  a\#b\\` LF `  c` LF `\end{gather}` |
| `x\#y\tag{1}` | Display | `x\#y\tag{1}` |
| `x\#\label{e}\tag{1}` | Display | `x\#\tag{1}\label{e}` |
| `\begin{equation}x\#y\end{equation}` | Display | `\begin{equation}` LF `  x\#y` LF `\end{equation}` |
| `\begin{aligned}\begin{aligned}a\#b&=c\end{aligned}&=d\end{aligned}` | Inline | `\begin{aligned}\begin{aligned}a\#b &= c\end{aligned} &= d\end{aligned}` |
| `\xrightarrow[x]{a\#b}` | Inline | `\xrightarrow[x]{a\#b}` |
| `\begin{aligned}\text{\#}&=c\end{aligned}` | Inline | `\begin{aligned}\text{\#} &= c\end{aligned}` |
| `\begin{gathered}\text{\#}\\c\end{gathered}` | Display | `\begin{gather*}` LF `  \text{\#}\\` LF `  c` LF `\end{gather*}` |
| `\text{\#}\tag{1}` | Display | `\text{\#}\tag{1}` |
| `\begin{aligned}\text{\#}\text{b}&=c\end{aligned}` | Inline | `\begin{aligned}\text{\#}\text{b} &= c\end{aligned}` |
| `\begin{aligned}\textcolor{red}{\text{\#}}&=c\end{aligned}` | Inline | `\begin{aligned}\color[HTML]{FF0000}\text{\#} &= c\end{aligned}` |
| `\begin{aligned}\text{#}&=c\end{aligned}` | Inline | `\begin{aligned}\text{#} &= c\end{aligned}` |

(The split `\mathrm{…}` and `\color[HTML]` spellings are the writer's existing spelling around a box, as for `\&`.
`\textbf{\#}` reads back as `\text{\#}`, losing the bold, as every `\textbf` does today: issue #44, a non-goal.)

**Later note (2026-12-31)**: Bold and italic text reads back as `\textbf` / `\textit`, so `\textbf{\#}` reads back as `\textbf{\#}`, in task 20261231-writer-roundtrip-gaps (issue #44).

Word stores the box unchanged and merges the runs after it (`probes/result-hash-storage.txt`): `x\#y\tag{1}` reopens as
`r(x) box(e(r(#))) r(y#() r(1 nor) r())` and `\begin{aligned}a\#b&=c\end{aligned}` as `r(a) box(e(r(#))) r(b&=c)`;
both read back as their source.

**Equations already in documents** (main's OMML read with the prototype writer, `probes/legacy.ps1`,
`result-legacy.txt`):

- A plain math `#` run directly in a row (main's `\#` there: `x\#y\tag{1}`, `\begin{equation}x\#y\end{equation}`,
  `gathered`, `aligned`, `\#\#`, `\&\#`, the upper label of `\xrightarrow`) is refused
  (`OmmlNotWritableException`), also in the merged form Word stores (`x#y`, `a#b&=c`, `x#y#(` + number; spec review run, W3). Main read
  the unnumbered ones back as `\#` and already refused the numbered ones (`x\#y\tag{1}`: `m:t`;
  `\begin{equation}x\#y\end{equation}`: `w:fldChar`). Word did not draw such a `#` as written (it was the
  separator or hidden), and its LaTeX now converts to a box, so the reconversion check refuses it; the check is not
  relaxed. The documentation tells users to write such equations again (R5).
- A normal-text run that is exactly `#` directly in a row (main's `\text{\#}` there) reads back as `\text{#}` (writer
  change above) and keeps its hidden look.
- `\#` elsewhere reads back as on main: `a\#b`, `\frac{a\#b}{2}\tag{1}`, `\begin{cases}a\#b&c\end{cases}`,
  `\text{a\#b}` in a row.

**Labels window.** No change. It looks for the separator in math text items only (`EquationLabelView`, #43), and the
box is its own `wdOMathFunctionBox` item, so rows with a boxed `#` in the body are listed with their number and label
(`probes/result-label-rows-prototype.txt`). A label added there to `x\#y\tag{1}` goes around `1`, `\eqref` shows
`(1)`, and the editor reads the equation as `x\#y\tag{1}\label{eq:a}` (`probes/result-label-addition.txt`, with
`probes/label-addition-change.diff`). Main's plain-run row `x#y#(1)` (as Word merges it) is not listed, as today.

**Word.** Probed for this spec (`docs/WORD-BEHAVIOR.md`, "A literal `#` in an equation array row"): rendering of
every example above, storage and read-back through the add-in, the Labels window, and editing in a visible Word
(`probes/hash-editing.ps1`, logs `progress-hash-editing-run1.log`, `-run2.log`). A space and a letter typed after the
box join the math run after it (no build-up; `x\#\ zy\tag{1}` reads back); typed inside the box they make the box
unreadable, as for `&`; Backspace and Delete select the whole box before deleting it; Ctrl+Z restores each change.

### 3.3 Structure

- `CorrectEqn.Core/Parsing/LatexParser.cs`: `Symbol` marks the run of `#` as it marks `&`.
- `CorrectEqn.Core/Parsing/LatexParser.Constructs.cs` (`Text`): marks the run when the content is one escaped `\&` or
  `\#`.
- `CorrectEqn.Core/Writing/OmmlLatexWriter.Layout.cs` (`Independent`) and `OmmlLatexWriter.cs` (`NormalText`): the two
  writer changes.
- No change to the add-in, the locator, the editor or the Labels window.
- User documents, as new or changed text (English and Japanese say the same):
  - `docs/LATEX-REFERENCE.md`, new paragraph right after the paragraph that starts "In `align`, `align*`, `aligned`,
    `split`, …, `\&` gives an ampersand":

    > In the same environments and equations, `\#` gives a `#` that is shown, and the equation number stays after it.
    > In equations converted there by earlier versions of CorrectEqn, such a `#` was not shown, or the rest of the
    > row was shown as part of the number; these equations do not read back to LaTeX, so write them again in the
    > LaTeX Editor.

  - `docs/LATEX-REFERENCE.ja.md`, new paragraph right after the paragraph that starts "`align`、`align*`、`aligned`、
    `split`、`gather`、`gather*`、`gathered` と、番号や `\tag` の付いた別行立ての数式でも、`\&` は":

    > 同じ環境と数式で、`\#` は表示される `#` になり、式番号はその後ろに残ります。以前の版の CorrectEqn でこれらに変換した
    > 数式では、この `#` が表示されないか、行の残りが番号の一部として表示されていました。このような数式は LaTeX に戻せないので、
    > LaTeX エディタで書き直してください。

  - `docs/LATEX-REFERENCE.md`, in the paragraph on `\text{…}` arguments: "an ampersand written `\&` is shown in the
    environments listed above for `\&` too." becomes "an ampersand written `\&` and a `#` written `\#` are shown in the
    environments listed above for `\&` too."
  - `docs/LATEX-REFERENCE.ja.md`, same paragraph: "`\&` で書いたアンパサンドは、上で `\&` について挙げた環境の中でも表示されます。"
    becomes "`\&` で書いたアンパサンドと `\#` で書いた `#` は、上で `\&` について挙げた環境の中でも表示されます。"

## 4. Constraints

- Compatibility: Core net472 BCL only; tests use xUnit only. No public API change.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; test files ASCII only, non-ASCII
  characters as `\uXXXX` (U+2004 as `\u2004`).
- Design rules (docs/DEVELOPMENT.md and the existing code):
  - All LaTeX knowledge stays in Core; the add-in is not changed.
  - `OmmlLatexWriter` reads equations in the form `WordOpenXML` returns; the writer offers only text that converts back
    to the same OMML, and its reconversion check stays the last guard. Check writer changes against equations read
    back from Word (runs merged around the box), not only against the converter's OMML.
  - Check OMML output against Word; the findings are recorded in `docs/WORD-BEHAVIOR.md` (done for this spec).
  - User documents describe what users write and get, not how the implementation works; English and Japanese
    describe the same behaviour, each understandable on its own (`ReferenceConsistencyTests` keep passing). Describe
    the current behaviour; keep one feature per paragraph and start a new paragraph rather than appending to an
    existing one.
- Existing tests whose expectations change (a full Core test run against the prototype, 2026-12-28: 6,199 of 6,200
  pass unchanged):
  - `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs`, `HashBeforeTheAutomaticNumberIsRefused` (W4 of #43):
    `\begin{equation}x\#y\end{equation}` no longer is refused; it becomes the round trip of W1 (rename the test).
  - Word check `tools/word-checks/Test-LabelAddition.ps1`, case `TagText`: the sample
    `@{ Source = 'x\#y\tag{1}'; Numbers = @() }` becomes `@{ Source = 'x\#y\tag{1}'; Numbers = @('1'); AddLabel = $true }`,
    and a sample `@{ Legacy = 'x#y#(1)'; Numbers = @() }` is added after the last legacy sample
    (`probes/label-addition-change.diff`, the exact change).
  - All other tests and Word checks pass unchanged.
- `Compare-ConversionOutputs.ps1 -Readers` against main (it covers conversion, `EquationSource.Read` and `LatexFind`,
  not the writer): on the inputs of main's tests the prototype differs only for `\begin{equation}x\#y\end{equation}`
  (3 cases, 4,947 inputs). With the new tests, every difference must come from an input with `\#` (or `\text{\#}`
  and the other text commands) directly in an `m:eqArr` row (checked by Claude).

## 5. Non-goals

- Repairing equations already in documents whose rows hold a plain `#` run (they are refused, 3.2).
- Boxing `\text{#}` (unescaped) or `#` in text with other characters; changing `\&`.
- The number text of `\tag` (#43's rules stay).
- Typing inside the box in Word (the read-back refuses `#` plus other text in a box, as for `&`).
- `\textbf` / `\textit` read-back (#44), `%` in macros (#45), `\dots` (#34).
- Renaming `LiteralAmpersand` / `BoxLiteralAmpersands` beyond what the implementation needs; refactoring the
  relation-correction boxes.

**Later note (2026-12-29)**: In the item "`\textbf` / `\textit` read-back (#44), `%` in macros (#45), `\dots` (#34)", the `%` in macros part was resolved in task 20261228-macro-text-comment (issue #45).

**Later note (2026-12-31)**: In the item "`\textbf` / `\textit` read-back (#44), `%` in macros (#45), `\dots` (#34)", the `\textbf` / `\textit` read-back part was resolved in task 20261231-writer-roundtrip-gaps (issue #44).

**Later note (2027-01-01)**: In the item "`\textbf` / `\textit` read-back (#44), `%` in macros (#45), `\dots` (#34)", the `\dots` part was resolved in task 20270101-amsmath-dots (issue #34).

## 6. Implementation freedom

- How the runs are marked (the existing `LiteralAmpersand` attribute or a renamed one), as long as the mark never
  appears in the output and only the runs of 3.2 are boxed. A rename of the private names to cover both signs is
  allowed.
- Splitting and naming of private methods; test layout and helper names (a new test class
  `CorrectEqn.Core.Tests/Conversion/AlignmentHashTests.cs` is suggested, modelled on `AlignmentAmpersandTests`).

## 7. Acceptance criteria

All expected values come from the prototype (`probes/prototype.diff`) runs named in 3.2; values marked "spec review
run" come from the same prototype built and run by the spec review (`OmmlConverter.Convert`,
`OmmlConverter.ConvertApproximately` and `OmmlLatexWriter.Write` on a Release build of Core with `prototype.diff` applied to main). "Both" means Inline and
Display. OMML equality is `XNode.DeepEquals`. Row children are written as in 3.2. In manual cases, "type" means
pressing the keys in the named place without clicking first.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | Both modes: `\begin{aligned}a\#b&=c\\dd&=e\end{aligned}`, `\mathrm{a\#b}`, `\textcolor{red}{a\#b}`, `a\;\#\;b`, `\#\#`, `\&\#`, nested `aligned` (the rows of 3.2's example table) | The `m:eqArr` equals the rows of 3.2's table exactly (boxes with the run unchanged inside) | R1 | Automated |
| C2 | Display: `x\#y\tag{1}` (whole `m:eqArr`, with `maxDist`), `\begin{equation}x\#y\end{equation}`, `\begin{align}a\#b&=c&x&=y\\dd&=e&z&=w\end{align}`, `\begin{gather}a\#b\\c\end{gather}`, `\begin{split}a\#b&=c\\d&=e\end{split}` (both), `\begin{gathered}a\#b\\c\end{gathered}` (both) | Exactly one `m:box` per source, in row 1 holding `r(#)`; the alignment `&` runs and the separator `#` runs stay plain `m:r` children (counted per row, as in `AlignmentAmpersandTests.AlignmentPointsRemainPlainRuns`). Plain `r(&)` / `r(#)` per row (prototype, spec review run): `x\#y\tag{1}` 0 / 1; `equation` 0 / 1; `align` [3, 3] / [1, 1]; `gather` [0, 0] / [1, 1]; `split` [1, 1] / [0, 0]; `gathered` [0, 0] / [0, 0]. `x\#y\tag{1}` Inline is refused with `MisplacedToken` at 4, as on main | R1, R3 | Automated |
| C3 | Both modes: `\xrightarrow[x]{a\#b}`; `\xleftarrow[\begin{aligned}a\#b&=c\end{aligned}]{x}` | Upper row `r(a) box(e(r(#))) r(b)`, lower label `x` unchanged; in the second, both copies of the lower label (`m:phant`, `m:lim`) hold the boxed row | R1 | Automated |
| C4 | Both modes: `a\#b`, `\#`, `x^{a\#b}`, `\frac{\#}{2}`, `\begin{cases}a\#b&c\end{cases}`, `\begin{matrix}a\#b\end{matrix}`, `\begin{aligned}\#^2&=c\end{aligned}`, `\frac{a\#b}{2}`, `{\scriptstyle a\#b}`, `\left(a\#b\right)`, `\sqrt{a\#b}` in an `aligned` row; `\operatorname{a\#b}x` in a row (text `a#b`) | No propertyless `m:box` holding one `#` run; the `#` run is unchanged and carries no attribute; `a\#b` is exactly `r(a) r(#) r(b)` | R3 | Automated |
| C5 | Display: `\begin{aligned}\text{\#}&=c\\dd&=e\end{aligned}`; in an `aligned` row before `&=c`: `a\text{\#}b`, `\textbf{\#}`, `\mbox{\#}`, `\text{\#}\text{b}`, `\textcolor{red}{\text{\#}}`; `\begin{gathered}\text{\#}\\c\end{gathered}`; `\text{\#}\tag{1}` | The normal-text run boxed alone, its properties kept (prototype, spec review run): row 1 `box(e(r(# nor))) r(&) r(=) r(c)`, row 2 `r(d) r(d) r(&) r(=) r(e)`; `r(a) box(e(r(# nor))) r(b) r(&) r(=) r(c)`; `box(e(r(# nor b))) r(&) r(=) r(c)`; `box(e(r(# nor))) r(&) r(=) r(c)`; `box(e(r(# nor))) r(b nor) r(&) r(=) r(c)`; `box(e(r(# nor w:color FF0000))) r(&) r(=) r(c)`; row 1 `box(e(r(# nor)))`, row 2 `r(c)`; `eqArr(maxDist 1)` row `box(e(r(# nor))) r(#) r(() r(1 nor) r())` | R2 | Automated |
| C6 | Display, in an `aligned` row: `\text{#}`, `\text{ \# }`, `\text{\#\#}`, `\text{a\#b}`, `\text{\&\#}`, `\frac{\text{\#}}{2}` | One normal-text run (`#`, ` # `, `##`, `a#b`, `&#`), not boxed | R2, R3 | Automated |
| C7 | Both modes: `\begin{aligned}\mathbf\#&=c\end{aligned}`; with `\newcommand{\hash}{\#}`, `\begin{aligned}a\hash b&=c\end{aligned}` | `box(e(r(# sty=b))) r(&) r(=) r(c)`; the macro gives the same OMML as `a\#b` | R1 | Automated |
| C8 | Display, approximate: `\begin{multline}a\#b\\c\end{multline}`, `multline*`. Both modes, approximate: `\begin{aligned}a\#b&=c\\dd&=e\end{aligned}`, `\begin{aligned}\text{\#}&=c\\dd&=e\end{aligned}` | `multline` / `multline*`: one approximation; row 1 `r(a) box(e(r(#))) r(b)`; row 2 equals the row of `\begin{gather}c\end{gather}` for `multline` and of `\begin{gather*}c\end{gather*}` for `multline*`. `aligned`: no approximations, and the paragraph equals the strict conversion's (one box; spec review run) | R1, R2 | Automated |
| C9 | Display: `x\#\label{e}\tag{1}`; `\begin{align}a\#b&=c\label{x}\\d&=e\end{align}` | Converts; the box is outside the bookmark: the row of 3.2's table; for `align`, row 1 `r(a) box(e(r(#))) r(b) r(&) r(=) r(c) r(#) r(() bookmarkStart` + the SEQ field runs + `bookmarkEnd r())` (prototype, spec review run) | R1 | Automated |
| L1 | Inline: `\sqrt{` × 122 + `\begin{aligned}a\#b\end{aligned}` + `}` × 122, and × 121; the same with `\text{\#}` in place of `a\#b` | × 122: `NestingLimit` at 732 (both); × 121 converts with the boxed row | 3.2 | Automated |
| W1 | Every row of 3.2's read-back table | `OmmlLatexWriter.Write` gives the text exactly; converting it gives the same paragraph | R4 | Automated |
| W2 | Hand-built OMML as Word reopens it: display `m:eqArr` (`maxDist` 1) row `r(x) box(e(r(#))) r(y#() r(1 nor) r())`; inline `m:eqArr` row `r(a) box(e(r(#))) r(b&=c)` | `x\#y\tag{1}`; `\begin{aligned}a\#b &= c\end{aligned}` | R4 | Automated |
| W3 | Main's OMML built by hand: display `eqArr(maxDist 1)` row `r(x) r(#) r(y) r(#) r(() r(1 nor) r())`; inline `eqArr` row `r(x) r(#) r(y)`; inline `eqArr` row `r(a) r(#) r(b) r(&) r(=) r(c)`; the same as Word stores them, runs merged: display `eqArr(maxDist 1)` row `r(x#y#() r(1 nor) r())`, inline `eqArr` row `r(x#y)`, inline `eqArr` row `r(a#b&=c)` | `OmmlNotWritableException` for each (prototype, spec review run; main reads the inline ones back as `\begin{aligned}x\#y\end{aligned}` and `\begin{aligned}a\#b &= c\end{aligned}`) | R4 | Automated |
| W4 | Main's OMML built by hand: inline `eqArr` row `r(# nor) r(&) r(=) r(c)`; display `eqArr(maxDist 1)` row `r(# nor) r(#) r(() r(1 nor) r())`; inline `r(a) r(#) r(b)` (no array); display `f(num(r(#)) den(r(2)))` | `\begin{aligned}\text{#} &= c\end{aligned}`; `\text{#}\tag{1}`; `a\#b`; `\frac{\#}{2}` — and each converts back to the same OMML | R4 | Automated |
| D1 | `docs/LATEX-REFERENCE.md` and `.ja.md` | Contain the paragraphs and sentence changes of 3.3 verbatim; `ReferenceConsistencyTests` pass | R5 | Automated (existing tests) and review |
| K1 | `Compare-ConversionOutputs.ps1 -Readers` against main | Every differing case comes from an input with `\#` or a one-character `\#` text argument directly in a row | R3 | Claude |
| G1 | Render: `tools/render/Invoke-ConversionRender.ps1 -Samples .agents/tasks/20261228-hash-in-rows/probes/render-prototype.tsv` on the implementation | The OMML of every case (`case*.xml` in the render output) equals what the prototype (`prototype.diff` applied to main) converts for the same sample and mode; the sheets show what `result-render-prototype.txt` says | R1, R2 | Claude (Word) |
| G2 | `probes/hash-storage.ps1` on the implementation (copy with another result file) | Same lines as `result-hash-storage.txt` | R4 | Claude (Word) |
| G3 | `tools/word-checks/Test-LabelAddition.ps1 -Case TagText` with the change of section 4 | 0 failed | R4 | Claude (Word) |
| G4 | Every Word check listed in `docs/DEVELOPMENT.md` | 0 failed | R3 | Claude (Word) |
| M1 | Manual. Word closed; Office display language Japanese. Start Word and open a blank document. Set the input mode to half-width alphanumeric (any way). Type `$$x\#y\tag{1}$$` in the document, press Ctrl+A, then click 「LaTeX → 数式」 in the 「LaTeX」 group of the 「挿入」 tab. Close Word without saving. | No message box. One equation: `x#y` (italic x and y, a `#` between them) centred, and `(1)` at the right edge; no `y` next to the number | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/main/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

G1–G4 need Word (hidden, started by the render tool or the harness): Claude runs them only after the human confirms
Word is closed; G2–G4 need a Release build with `-p:EnableTestAutomation=true`, rebuilt without it afterwards, then
`Test-TestAutomation.ps1 -Expect Absent`. Codex does not run them; Codex writes the `TagText` change of section 4.

## 9. Open questions

- None.
