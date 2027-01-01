# A display environment must be the whole equation

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261231-display-trailing-text
- Branch: agents/display-trailing-text

---

## 1. Objective

Issue #64: a paragraph `\begin{equation}x=1\end{equation}.` is converted. The period goes after the equation array,
so Word shows it after the number ("(1)."), the LaTeX Editor cannot read the equation back (`w:fldChar`), and the
Labels window lists no row for it. The same happens with any text before or after a numbered display environment,
with two such environments in one equation, and with one inside another construct such as `\frac{…}{…}`
(`probes/result-core-main.txt`, main 679e16b). In LaTeX, these environments start and end display math themselves,
so math written beside them in the same equation has no place.

Success: a display environment is accepted only as the whole equation (a `\color` switch may precede it); anything
else beside it is refused with a message saying so, and the writer no longer writes such an environment for an
equation array that has other items beside it.

No earlier spec lists this as a limitation. The multline approximation (task 20261217-multline-approximation)
specified `x\begin{multline}a\end{multline}`, `\begin{multline}a\end{multline}x` and
`\frac{\begin{multline}a\end{multline}}{2}` as "the same with `gather` (whatever `gather` gives there)"; those inputs
are refused from now on, as the same with `gather` is (4).

Sources: `probes/` holds the scripts and their results. `result-core-main.txt` (main 679e16b) and
`result-core-prototype.txt` run `core-roundtrip.ps1` (read with `LatexInputReader.Read(text, true)`, convert, write
back, convert again) on main's Core and on the prototype `probes/prototype.diff.txt`; `result-core-prototype.txt`
also holds `core-macros.ps1` on the prototype, and `result-core-macros-main.txt` the same on main.
`result-core-reading.txt` reads inputs with `EquationSource.Read` on both. `result-core-readers.txt` runs the
other readers of the parser (corrections, find, the writer on a numbered array with a sibling) on both.
`result-word-lone.txt` reads arrays that are the whole equation back from Word and writes them with both writers.
`result-core-omml-main.txt` and `result-core-omml-prototype.txt` hold the serialized OMML of the inputs in
`core-omml-cases.txt` on both (identical).
`result-core-writeback.txt` and `result-core-writeback-exact.txt` write back equations converted by main's Core with
both writers; `result-word-writeback.txt` does the same for those equations inserted into Word and read back through
`Range.WordOpenXML` (no add-in). `result-prototype.txt` runs the add-in's conversion, Paste LaTeX and editor insertion
in hidden Word on a test automation build of the prototype (`trailing.ps1`, Word 16.0.20729). `suite-prototype.log`
holds every Word check of DEVELOPMENT.md "Story conversion checks" on that build.

## 2. Requirements

- R1: In display math, a display environment (`equation`, `equation*`, `align`, `align*`, `gather`, `gather*`, and
  in approximate conversion `multline`, `multline*`) is accepted only when it is the whole equation (3.2).
  Otherwise conversion, Paste LaTeX and the LaTeX Editor refuse the LaTeX with the error kind and message of 3.1,
  raised as 3.2 states, and the document is unchanged.
- R2: Everything accepted today in which each display environment is the whole equation converts to the same OMML
  as on main, and every error that main reports for such input is unchanged.
- R3: `OmmlLatexWriter` writes an equation array as one of these environments only when the array is the whole
  equation; an unnumbered array with other items beside it is written as `aligned`, so that the written LaTeX
  converts again to the same OMML, and a numbered one is refused as now (3.2).
- R4: The LaTeX reference states the rule and the user guide refers to it (3.3).
- R5: Everything else is unchanged (apart from what follows from R1 in the readers 3.2 lists under "Other readers
  of the parser"); the existing tests and Word checks keep their expectations apart from those
  listed in section 4.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core;

public enum LatexErrorKind
{
    // ... existing members unchanged, in their order ...
    EmptyEquation,
    DisplayEnvironmentNotAlone, // new, last: a display environment is not the whole equation
}
```

Add-in string table (`CorrectEqn/UI/UiStrings.cs`): a new entry `DisplayEnvironmentNotAlone` (abstract, declared
after `MisplacedToken`; English and Japanese overrides after each `MisplacedToken` override), and
`LatexErrorText.Message` maps the new kind to it, after the `MisplacedToken` arm. The exception's `Detail` is null.

| Entry | English | Japanese |
|---|---|---|
| `DisplayEnvironmentNotAlone` | `A display environment (equation, align, gather, multline) must be the whole equation, with no other math before or after it. Write a period or comma inside it, before \end{…}.` | `別行立ての環境（equation、align、gather、multline）は数式全体として書いてください。環境の前後にほかの数式は書けません。ピリオドやコンマは環境の中、\end{…} の前に書きます。` |

`…` is U+2026. The message box shows the entry, a line break and the error context, as for every conversion error
(`LatexErrorText.Describe`).

### 3.2 Behavioral contract

**Display environments.** The names in `LatexSymbols.DisplayEnvironments` (`equation`, `equation*`, `align`,
`align*`, `gather`, `gather*`) and, when the parser approximates, `multline` and `multline*`. Not `aligned`,
`gathered`, `split`, `array`, `cases` or the matrix environments, which stay accepted anywhere.

**The rule.** In display math (`MathMode.Display`), a display environment must be the whole equation, read in the
text the parser reads (after macro expansion):

- Before its `\begin`: only white space, comments, and `\color` commands (`\color{…}` and `\color[model]{…}`, as the
  parser reads them), all at the top level of the equation. Nothing that the parser reads as anything else.
- After its `\end{name}`: only white space and comments, up to the end of the equation.

So the environment is never inside a group, an argument, `\left…\right`, another environment or a cell, and an
equation holds at most one display environment.

**The error.** `LatexConversionException` with `LatexErrorKind.DisplayEnvironmentNotAlone`, `Detail` null:

- When something other than the items above comes before the `\begin`, or the environment is not at the top level:
  raised when the parser reads `\begin{name}`, after the existing checks on the name (`UnsupportedEnvironment` for
  `multline` in strict conversion, `MisplacedToken` for a display environment in inline math, both unchanged), at the
  position of that `\begin` (the position `Environment` receives).
- Otherwise, when anything but white space and comments follows `\end{name}`: raised right after the environment has
  been read, before what follows is read, at the position of the first character after the white space and comments
  that follow `\end{name}`. Errors raised while the environment is read are reported first, as now. A strict
  style error (such as `\textstyle` in display math, `UnsupportedCommand`) is not raised while reading: the parser
  reports it at the end of the equation, after any error raised while reading, as now (on main,
  `\begin{equation}\textstyle\sum_i a\end{equation}\hfill` gives `UnsupportedCommand` at 48, the `\hfill`). So
  `\begin{equation}\textstyle\sum_i a\end{equation}.` gives `DisplayEnvironmentNotAlone` at 48 (main:
  `UnsupportedCommand` at 16, offered as an approximation), and `\textstyle\sum_i a\begin{equation}b\end{equation}`
  gives it at 18 (main: `UnsupportedCommand` at 0) (`probes/result-core-readers.txt`).
- Positions are those of every other conversion error: in the body the converter reads, mapped back through macro
  expansion as now (`\eq{a}.` with `\newcommand\eq[1]{\begin{equation}#1\end{equation}}`: position 6, the `.`).

Examples (positions in the body `LatexInputReader.Read(text, true)` returns; `result-core-prototype.txt`):

| Text | Result |
|---|---|
| `\begin{equation}x=1\end{equation}.` | `DisplayEnvironmentNotAlone` at 33 |
| `a\begin{equation}x=1\end{equation}` | at 1 |
| `\begin{equation}a\end{equation}\begin{equation}b\end{equation}` | at 31 |
| `\frac{\begin{equation}a\end{equation}}{2}` | at 6 |
| `\begin{equation}\begin{align}a\end{align}\end{equation}` | at 16 |
| `\color{red}x\begin{equation}a\end{equation}` | at 12 |
| `\begin{equation}a\foo\end{equation}.` | `UnsupportedCommand` at 17 (inside first) |
| `\color{red}\begin{align}a\tag{1}\\b\end{align}`, `\begin{equation}a\end{equation}%c`, `\begin{equation}x=1.\end{equation}` | converted as on main |

**Unchanged.** Inline math keeps refusing a display environment with `MisplacedToken` at its `\begin`.
`LatexInputReader` is unchanged: the mode is decided as now, so `\begin{equation}x\end{equation}.` selected as part
of a paragraph is inline and gets `MisplacedToken` (`result-prototype.txt`). An environment alone between `$$…$$` or
`\[…\]` stays accepted (5).

**Writer.** In `OmmlLatexWriter`, an `m:eqArr` is written as a display environment (`equation`, `align`, `align*`,
`gather`, `gather*`) only when it is the only child element of its `m:oMath` and the other conditions of today hold
(display style, no vertical position). An unnumbered `m:eqArr` that has sibling elements in its `m:oMath` is written
as `aligned`, as an array inside another construct is now (same rows, alignment and indentation rules as that path).
A numbered `m:eqArr` with siblings is refused as now. Examples (`result-core-writeback-exact.txt`, prototype; `\n`
is a line feed):

| Equation (converted from) | Written |
|---|---|
| `\begin{aligned}a&=b\\c&=d\end{aligned}.` | `\begin{aligned}\n  a &= b\\\n  c &= d\n\end{aligned}.` (main: `align*`) |
| `\begin{aligned}a\\b\end{aligned}.` | `\begin{aligned}\n  a\\\n  b\n\end{aligned}.` (main: `gather*`) |
| `x\begin{aligned}a&=b&c&=d\end{aligned}` | `x\begin{aligned}a &= b & c &= d\end{aligned}` (main: `x\begin{align*}\n  a &= b & c &= d\n\end{align*}`) |
| `\begin{align*}a&=b\\c&=d\end{align*}` | `\begin{align*}\n  a &= b\\\n  c &= d\n\end{align*}` (as main) |

Each written text converts again to the same OMML (`same=True`). Equations of this form that main converted from
`\begin{align*}…\end{align*}.` are the same OMML and read back the same way, also from Word (`result-core-writeback.txt`,
`result-word-writeback.txt`). Arrays that are the whole equation, read back from Word, are written as on main
(`align*`, `gather*`, `align`, `equation`; `result-word-lone.txt`).

**Readings in the add-in.** `EquationSource.Read` is unchanged; it reports the new error as it reports any other
conversion error: when approximate conversion also fails, the reading is `Error` with the approximate conversion's
error; when it succeeds, the reading is `Approximable` with the strict error (`ConversionAttempt`;
`probes/result-core-reading.txt`, prototype): `\begin{equation}x=1\end{equation}.` is
`Error` (`DisplayEnvironmentNotAlone` at 33); `\begin{multline}a\end{multline}.` is `Error` (at 31; main offered an
approximation, which would have set the `.` after the equation); `\begin{equation}a\end{equation}\hfill` is
`Approximable` with the strict error `DisplayEnvironmentNotAlone` at 31, since approximate conversion removes `\hfill`
and the environment is then alone (Q2); `\vspace{1pt}\begin{equation}a\end{equation}` is `Approximable`
(`UnsupportedCommand` at 0) as on main.

**Not changed in the add-in.** Conversion, Paste LaTeX and the editor report the error through their existing paths
(`ReportConversionError`, the editor's status line and error mark); nothing else in the add-in changes.

**Other readers of the parser (unchanged code, changed results).** Core code that reads LaTeX through the parser
treats the new error as any other conversion error; `EquationCorrection`, `LatexSuggestions` and `LatexFind` are not
changed. Results that differ from main (`probes/result-core-readers.txt`, main 679e16b and the prototype):

- The correction offer (`EquationReading.Correction`) is not made when the corrected text is refused with the new
  error, since the corrected reading must be an equation: `\begin{equation}\alhpa\end{equation}.` keeps
  `UnsupportedCommand` at 16 with the suggestion `\alpha` but has no correction (main: corrected to `\alpha`);
  `\begin{equaton}x\end{equaton}.` likewise has no correction (main: `equation`). `\begin{equation}a\end{equation}\alhpa`
  is `DisplayEnvironmentNotAlone` at 31 with no suggestion (main: `UnsupportedCommand` with `\alpha`, corrected).
- Find in structure mode (`LatexFind`, `LatexFindMode.Structure`, whole paragraphs): in the text
  `\begin{equation}x=1\end{equation}.` it fails with `TextUnreadable` at 33 (`DisplayEnvironmentNotAlone`; main: one
  match for `x`); a find string `\begin{equation}x=1\end{equation}.` fails with `FindUnreadable` at 33 (main: read,
  no match).

### 3.3 Structure

- Projects: Core (`CorrectEqn.Core/LatexInput.cs`, `CorrectEqn.Core/Parsing/LatexParser*.cs`,
  `CorrectEqn.Core/Writing/OmmlLatexWriter.Layout.cs`) and the add-in's string table and error text
  (`CorrectEqn/UI/UiStrings.cs`, `CorrectEqn/Conversion/LatexErrorText.cs`).
- The rule is checked by the parser itself (`LatexParser.Environments.cs` and the top-level parse), from what it has
  read: what precedes the environment is known from the items read at the top level, not from a separate scan or
  pattern over the source text (DEVELOPMENT.md design rule, 4).
- LaTeX reference (`docs/LATEX-REFERENCE.md`, `docs/LATEX-REFERENCE.ja.md`), section "Supported LaTeX" /
  「対応している LaTeX」 (Q3):
  - In the table row "Multi-line" / 「複数行」, `(display only)` becomes `(display only, as the whole equation)`, and
    `（別行立てのみ）` becomes `（別行立てのみ、数式全体として）`; nothing else in the row changes.
  - A new paragraph right after the table, before the paragraph "Nested font commands follow LaTeX: …" /
    「書体コマンドの入れ子は LaTeX に従い、…」 (`LATEX-REFERENCE.md` wrapped at about 120 characters,
    `LATEX-REFERENCE.ja.md` one line):
    - English: "`equation`, `equation*`, `align`, `align*`, `gather` and `gather*`, and `multline` and `multline*` in approximate conversion, must each be the whole equation: only `\color` can come before the environment, and nothing after it. Write a period or comma that ends the equation inside the environment, before `\end`, as in `\begin{equation}x=1.\end{equation}`. Text before or after the environment, a second environment, or an environment inside another command such as `\frac` gives an error. How a selection becomes a display equation is described in the user guide ([Inline and display equations](USAGE.md#inline-and-display-equations))."
    - Japanese: 「`equation`、`equation*`、`align`、`align*`、`gather`、`gather*` と、近似変換での `multline`、`multline*` は、それぞれ数式全体として書きます。環境の前には `\color` だけを書け、後ろには何も書けません。数式の終わりのピリオドやコンマは、`\begin{equation}x=1.\end{equation}` のように環境の中、`\end` の前に書いてください。環境の前後に文字を書いた場合、環境を 2 つ並べた場合、`\frac` などのコマンドの中に環境を書いた場合はエラーになります。選択範囲が別行立て数式になる条件は、ユーザーガイドの[インライン数式と別行立て数式](USAGE.ja.md#インライン数式と別行立て数式)で説明しています。」
- User guide, section "Inline and display equations" (`docs/USAGE.md`) / 「インライン数式と別行立て数式」
  (`docs/USAGE.ja.md`): two new paragraphs after the paragraph "When pasting, a cursor in an empty paragraph counts as
  the whole paragraph selected." / 「貼り付けでは、空の段落に置いたカーソルは段落全体の選択と同じに扱います。」, in this
  order, each a paragraph of its own (`docs/USAGE.md` wrapped at about 120 characters as the paragraphs around it,
  `docs/USAGE.ja.md` one line each):
  - English 1: "The environments in the table above, and `multline` and `multline*` in approximate conversion, must each be the whole equation, with only `\color` before them: write a period or comma that ends the equation inside the environment, as in `\begin{equation}x=1.\end{equation}`. The rule is described in the LaTeX reference ([Supported LaTeX](LATEX-REFERENCE.md#supported-latex))."
  - English 2 (Q5): "An equation converted by earlier versions of CorrectEqn from text before or after a numbered environment, such as `\begin{equation}x=1\end{equation}.`, or from a numbered environment inside another command, does not have its number at its end. It does not read back to LaTeX and is not listed by **Labels**; delete it and convert its LaTeX again, written by the rule above."
  - Japanese 1: 「上の表の環境と、近似変換での `multline`、`multline*` は、それぞれ数式全体として書き、前には `\color` だけを書けます。数式の終わりのピリオドやコンマは、`\begin{equation}x=1.\end{equation}` のように環境の中に書いてください。規則は LaTeX リファレンスの[対応している LaTeX](LATEX-REFERENCE.ja.md#対応している-latex)で説明しています。」
  - Japanese 2 (Q5): 「以前の版の CorrectEqn で、番号付きの環境の前後に文字を書いた LaTeX（`\begin{equation}x=1\end{equation}.` など）や、番号付きの環境をほかのコマンドの中に書いた LaTeX から変換した数式では、番号が数式の終わりに来ません。この数式は LaTeX に書き戻せず、**ラベル**の一覧にも表示されません。数式を削除し、上の規則に従って書き直した LaTeX をもう一度変換してください。」
- With all of these applied to main's documents, the documentation tests (`ReferenceConsistencyTests`,
  `DocumentLinksTests` and the rest of `CorrectEqn.Core.Tests/Documentation`, 22 tests) passed.
- `tools/word-checks/Test-PasteLatex.ps1`: two new cases after the last one (section 7, W1, W2). Nothing else changes in
  it.
- No README or `docs/DEVELOPMENT.md` change.

## 4. Constraints

- **Compatibility:** `LatexErrorKind` gains one member, appended last; no other public API change. No setting
  changes. The message is new; every existing message is unchanged.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3 and section 7; in the named files, anything the change does not
  need; the probes and results under `.agents/tasks/`, `docs/WORD-BEHAVIOR.md` and past specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-PasteLatex.ps1` ASCII
  (write U+2026 as `[char]0x2026`, as its case A21 does). `UiStrings.cs` is UTF-8 as now.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers.
    Code that needs to know where an item ends asks the parser (a throwaway `LatexParser` on the same source) instead
    of keeping its own table; token rules live in `LatexLexer`." The rule of 3.2 is decided from what the parser has
    read (3.3), not by matching `\color` or comments in the source text; the prototype's regular expression is a
    stand-in and must not be copied.
  - "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes." The new check records nothing
    and passes no recorder to any probe it may use.
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." The rule is in Core; the add-in only
    adds the message.
  - "Code and comments are in English. User-facing strings live in the add-in's string table, in Japanese and
    English, not in Core."
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns, not only as the converter writes them." and
    "Check writer changes against equations read back from Word, not only against the converter's OMML." The writer
    change depends only on the elements of `m:oMath`; `result-word-writeback.txt` reads such equations back from
    Word, and the Word check `Test-EditorReadBack.ps1` runs in 8. Validation.
  - From "User documentation": describe the current behavior; one feature per paragraph; the English and Japanese
    versions describe the same behaviour. The second paragraph of 3.3 names earlier versions because that history is
    what the reader has in the document.
- **Existing tests whose expectations change** (full Core suite against the prototype: 4 of 6447 failed, all others
  passed):
  - `MultlineApproximationTests.LinesBecomeGatherRowsWithOneNumberOnTheLast` (A1), its rows
    `x\begin{multline}a\end{multline}`, `\begin{multline}a\end{multline}x` and
    `\frac{\begin{multline}a\end{multline}}{2}`: remove these three rows from that theory; section 7 C9 checks them as
    refusals.
  - `MultlineApproximationTests.EachEnvironmentIsListedOnce` (A5,
    `\frac{\begin{multline}a\end{multline}}{\begin{multline}b\end{multline}}`): now refused; replace its assertion with
    the refusal of C9.
  - Word checks: every script of "Story conversion checks" ran on a test automation build of the prototype
    (`probes/suite-prototype.log`, Word 16.0.20729): all 27 passed (rc=0). The session stopped the first run during
    `Test-StoryConversions.ps1` for low memory; that script and the six after it were run again, as the log says.

## 5. Non-goals

- Refusing a lone display environment between `$$…$$` or `\[…\]` (LaTeX rejects it; the result here is the same
  equation as without the delimiters).
- Moving trailing punctuation into the equation automatically, or splitting a paragraph into an equation and text.
- Repairing equations already in documents (the user guide tells how to replace them).
- Accepting other style switches before an environment (`\displaystyle`, `\boldmath`, …), which LaTeX also rejects
  there: they are refused like any other item (3.2).
- Any change to inline math, to `LatexInputReader`, to `aligned` / `gathered` / `split`, or to the writer's output
  for arrays that are the whole equation.
- Issues #34, #44, #62, #86.

**Later note (2026-12-31)**: In the item "Issues #34, #44, #62, #86.", issue #44 was resolved and the inputs listed in issue #62 read back, in task 20261231-writer-roundtrip-gaps (issues #44 and #62); the inputs listed in its §5 Non-goals still do not.

**Later note (2027-01-01)**: In the item "Issues #34, #44, #62, #86.", issue #34 was resolved in task 20270101-amsmath-dots (issue #34).

**Later note (2027-01-01)**: In the item "Issues #34, #44, #62, #86.", issue #86 was resolved in task 20270101-inline-control-insertion (issue #86).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the parser knows that only `\color` commands, white space and comments came before (a flag, a count of items
  read at the top level, …), within the design rule of 4.
- Splitting and naming of private methods; test names and helpers.

## 7. Acceptance criteria

> Expected values are copied from `probes/result-core-prototype.txt`, `probes/result-core-writeback-exact.txt`,
> `probes/result-core-reading.txt` and `probes/result-prototype.txt` (prototype `probes/prototype.diff.txt`), and for
> "as main" from `probes/result-core-main.txt` and the main section of `probes/result-core-writeback-exact.txt`
> (C10: see its row). C7's second and third inputs, C15 and C16 come from `probes/result-core-readers.txt` (main
> 679e16b and the prototype).
> In the quoted strings of C8 and C10, `\n` is a line feed and every other backslash is literal (write them as
> verbatim strings, with a real line feed for `\n`, as `core-macros.ps1` does).
> *Read* means `LatexInputReader.Read(text, true)`; *convert* means
> `OmmlConverter.Convert` of what *read* returns (with `LatexMacros.Empty` unless stated); positions are those of the
> exception (in the body *read* returns). "at N" without an error kind means `DisplayEnvironmentNotAlone` at N.
> New Core tests go in a new file
> `CorrectEqn.Core.Tests/Conversion/Environments/DisplayEnvironmentPlacementTests.cs` unless stated.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | Convert `\begin{equation}x=1\end{equation}.`; `\begin{equation}x=1\end{equation} .`; `\begin{equation}x=1\end{equation},\quad` | `DisplayEnvironmentNotAlone` at 33; 34; 33 | R1 | Automated |
| C2 | Convert `\begin{equation*}x=1\end{equation*}.`; `\begin{align}a\\b\end{align}.`; `\begin{align*}a\\b\end{align*}.`; `\begin{gather}a\end{gather}.`; `\begin{gather*}a\end{gather*}.` | at 35; 28; 30; 27; 29 | R1 | Automated |
| C3 | Convert `a\begin{equation}x=1\end{equation}`; `\color{red}x\begin{equation}a\end{equation}` | at 1; at 12 | R1 | Automated |
| C4 | Convert `\begin{equation}a\end{equation}\begin{equation}b\end{equation}`; `\begin{equation}a\end{equation}\label{x}`; `\begin{equation}a\end{equation}\,`; `\begin{equation}a\end{equation}\\`; `\begin{equation}a\tag{A}\end{equation}.`; `\begin{equation}a\end{equation}\foo`; `\begin{equation}a\end{equation}x` | at 31; 31; 31; 31; 38; 31; 31 | R1 | Automated |
| C5 | Convert `\frac{\begin{equation}a\end{equation}}{2}`; `\frac{\begin{align*}a\end{align*}}{2}`; `{\begin{equation}a\end{equation}}`; `\textcolor{red}{\begin{equation}a\end{equation}}`; `\left(\begin{equation}a\end{equation}\right)`; `\begin{equation}\begin{align}a\end{align}\end{equation}` | at 6; 6; 1; 16; 6; 16 | R1 | Automated |
| C6 | Convert `\[\begin{equation}a\end{equation}.\]` | at 31 | R1 | Automated |
| C7 | Convert `\begin{equation}a\foo\end{equation}.`; `\begin{equation}\textstyle\sum_i a\end{equation}.`; `\textstyle\sum_i a\begin{equation}b\end{equation}` | `UnsupportedCommand` at 17; `DisplayEnvironmentNotAlone` at 48; at 18 (3.2, "The error") | R1, R2 | Automated |
| C8 | `OmmlConverter.Convert(new LatexInput(body, MathMode.Display), macros)`: body `"%c\n\begin{equation}a\end{equation}"` (Empty); `"\begin{equation}a\end{equation}%c\n."` (Empty); `\eq{a}.`, `x\eq{a}`, `\eq{a}` with `\newcommand\eq[1]{\begin{equation}#1\end{equation}}`; `\red\begin{equation}a\end{equation}` with `\newcommand\red{\color{red}}`; `\begin{equation}a\end{equation}\empty` with `\newcommand\empty{}` | converts; at 34; at 6; at 1; converts; converts; converts | R1, R2 | Automated |
| C9 | `OmmlConverter.ConvertApproximately(new LatexInput(body, MathMode.Display), LatexMacros.Empty)`: `x\begin{multline}a\end{multline}`; `\begin{multline}a\end{multline}x`; `\frac{\begin{multline}a\end{multline}}{2}`; `\frac{\begin{multline}a\end{multline}}{\begin{multline}b\end{multline}}` (in `MultlineApproximationTests`, 4) | `DisplayEnvironmentNotAlone` at 1; 31; 6; 6 | R1 | Automated |
| C10 | Strict `OmmlConverter.Convert(new LatexInput("x\begin{multline}a\end{multline}", Display))`; inline `OmmlConverter.Convert(new LatexInput("x\begin{equation}a\end{equation}", Inline))` | `UnsupportedEnvironment` at 1; `MisplacedToken` at 1 (as main, `result-core-macros-main.txt`) | R2 | Automated |
| C11 | Read and convert: `\begin{equation}x=1\end{equation}`, `\begin{equation}x=1.\end{equation}`, `\begin{equation}a\end{equation}%c`, `  \begin{equation}a\end{equation}  `, `\color{red}\begin{align}a\tag{1}\\b\end{align}`, `\color[HTML]{FF0000} \color{blue}\begin{equation}a\end{equation}`, `$$\begin{equation}a\end{equation}$$`, `\[\begin{align}a\\b\end{align}\]`, `\begin{aligned}a\\b\end{aligned}.`, `\begin{equation}\begin{aligned}a\\b\end{aligned}\end{equation}` | each converts without an exception; the OMML (serialized with `SaveOptions.DisableFormatting`) of `\begin{equation}a\end{equation}%c`, `  \begin{equation}a\end{equation}  ` and `$$\begin{equation}a\end{equation}$$` equals that of `\begin{equation}a\end{equation}`, and that of `\[\begin{align}a\\b\end{align}\]` equals that of `\begin{align}a\\b\end{align}` (`probes/result-core-omml-prototype.txt`). That every input gives main's OMML is checked by V2 | R2 | Automated |
| C12 | Writer (`OmmlLatexWriter.Write(oMath, MathMode.Display)`, in `CorrectEqn.Core.Tests/Writing/`): the `m:oMath` of the conversion of each Equation of the writer table in 3.2 | exactly the Written text of that table; converting it again gives the same OMML | R3 | Automated |
| C13 | Writer: the `m:oMath` of the conversion of `\frac{\begin{aligned}a&=b\\c\end{aligned}}{2}`, `\begin{gather*}a\\b\end{gather*}`, `\begin{equation}x=1.\end{equation}` | `\frac{\begin{aligned}\n  a &= b\\\n  c\n\end{aligned}}{2}`; `\begin{gather*}\n  a\\\n  b\n\end{gather*}`; `\begin{equation}\n  x=1.\n\end{equation}` (as main) | R2, R3 | Automated |
| C14 | `EquationSource.Read(text, () => true, LatexMacros.Empty)`: `\begin{multline}a\end{multline}.`; `\begin{equation}a\end{equation}\hfill`; `\vspace{1pt}\begin{equation}a\end{equation}`; `\begin{equation}x=1\end{equation}.`; `\begin{multline}a\\b\end{multline}` (`probes/result-core-reading.txt`, prototype) | `Kind` `Error`, `Error.Kind` `DisplayEnvironmentNotAlone`, position 31; `Approximable`, `DisplayEnvironmentNotAlone` at 31; `Approximable`, `UnsupportedCommand` at 0; `Error`, `DisplayEnvironmentNotAlone` at 33; `Approximable`, `UnsupportedEnvironment` at 0 | R1, R2 | Automated |
| C15 | Writer, numbered array with a sibling (in `CorrectEqn.Core.Tests/Writing/`): the `m:oMath` of the conversion of `\begin{equation}x=1\end{equation}` and of `\begin{equation}a\tag{A}\end{equation}`, each with `<m:r><m:t>.</m:t></m:r>` added as its last child, written with `OmmlLatexWriter.Write(oMath, MathMode.Display)` | `OmmlNotWritableException` with `Construct` `w:fldChar`; `m:eqArr` (as main) | R3 | Automated |
| C16 | `EquationSource.Read(text, () => true, LatexMacros.Empty).Correction` for `\begin{equation}\alhpa\end{equation}.` and `\begin{equaton}x\end{equaton}.`; `LatexFind.Find(@"\begin{equation}x=1\end{equation}.", "x", new LatexFindOptions(LatexFindMode.Structure, true, true, LatexMacros.Empty))` | null; null; `Failure` `TextUnreadable`, `FailurePosition` 33, `Error.Kind` `DisplayEnvironmentNotAlone` (3.2, "Other readers of the parser") | R1 | Automated |
| W1 | `Test-PasteLatex.ps1`, new case: `At = $middle; Text = '\begin{equation}x=1\end{equation}.'` | `Error`: the English entry of 3.1 + ` / on}x=1\end{equation}` + marker + `.` (the document unchanged, as the script checks for every `Error` case) | R1 | Automated |
| W2 | `Test-PasteLatex.ps1`, new case: `At = $middle; Text = 'a\begin{equation}x=1\end{equation}'` | `Error`: the English entry + ` / a` + marker + `\begin{equation}x=1\` | R1 | Automated |
| D1 | `docs/USAGE.md`, `docs/USAGE.ja.md`, `docs/LATEX-REFERENCE.md`, `docs/LATEX-REFERENCE.ja.md` | The row change and the paragraphs of 3.3, word for word, at the named places; nothing else changed | R4 | Review (Claude) |
| D2 | `CorrectEqn/UI/UiStrings.cs`, `CorrectEqn/Conversion/LatexErrorText.cs` | The entry, its English and Japanese text word for word, its places and the `LatexErrorText.Message` arm as 3.1 states (the Japanese text is shown by no automated check: the Word checks run with English strings) | R1 | Review (Claude) |
| V1 | Every command of section 8, and the Word checks listed there | All pass; the only changed test expectations are those listed in section 4 | R5 | Automated (section 8) |
| V2 | `probes/core-omml-dump.ps1` on `probes/core-omml-cases.txt` (26 inputs accepted on main, C11's among them) with main's Core (built from `main` outside the repository) and with the implementation's Core (`CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll`, copied out first so that the run does not lock it) | the two outputs are identical byte for byte, with no `ERR` line (on the prototype: identical, `probes/result-core-omml-main.txt` and `probes/result-core-omml-prototype.txt`) | R2 | Claude (probe, after 8. Validation) |

C11 note: on main and on the prototype, `\color{red}\begin{align}a\tag{1}\\b\end{align}` and the `\color[HTML]…`
input do not read back to the same OMML (`same=False` in both results); C11 and V2 check conversion, not read-back.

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

Claude then runs V2 (section 7): build main's Core in a folder outside the repository (`git archive main
CorrectEqn.Core Compatibility`), and compare the output of `probes/core-omml-dump.ps1` for both builds.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, run `Test-TestAutomation.ps1 -Expect
Present` and `Test-MessageRecorder.ps1`, then every script of DEVELOPMENT.md "Story conversion checks" (27), then
rebuild the normal Release and run `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

- None. Decided by the human on 2026-12-31:
  - Q1: the refusal has its own error kind and message (3.1), not `MisplacedToken`.
  - Q2 A: an item that approximate conversion removes beside the environment (`\hfill`, `\vspace{…}`) is offered as
    an approximation, which gives the environment alone (3.2 "Readings in the add-in", C14).
  - Q3 B: the rule is stated in the LaTeX reference (row "Multi-line" and a paragraph after the table); the user
    guide paragraph is shortened to the operation and a link (3.3).
  - Q4 A: the new error is raised where 3.2 says, before the strict style errors the parser reports at the end of the
    equation (3.2 "The error", C7).
  - Q5 B: the guide's paragraph on earlier equations covers text before or after a numbered environment and a
    numbered environment inside another command (3.3).
  - Q6 A: correction offers and structure-mode find treat the new error as any other error; `EquationCorrection`,
    `LatexSuggestions` and `LatexFind` are not changed (3.2 "Other readers of the parser", C16).
  - R2 is also checked by comparing main's and the implementation's OMML directly (V2).
