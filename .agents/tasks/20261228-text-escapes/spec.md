# Read the escapes in `\text{…}` and the other text commands

- Status: Approved
- Task ID: 20261228-text-escapes
- Branch: agents/text-escapes

---

## 1. Objective

Issue #38: the argument of `\text{…}`, `\textrm{…}`, `\mbox{…}`, `\textbf{…}` and `\textit{…}` is kept verbatim
(spec 20261209-latex-to-omml, R8), so escapes keep their backslash: `\text{a\&b}` shows "a\&b" (a yen sign in Japanese
fonts) where LaTeX shows "a&b". The read-back writes normal text as it is, so text typed in Word such as "50%" reads back
as `\text{50%}`, where `%` starts a comment in LaTeX.
Success: the seven escapes and `\textbackslash` give their characters; everything else in the argument stays verbatim as
on main; the read-back writes these characters as escapes and converts back to the same OMML; equations already in
documents stay readable.

## 2. Requirements

- R1: In the argument of `\text`, `\textrm`, `\mbox`, `\textbf` and `\textit`, the escapes `\&`, `\%`, `\$`, `\#`, `\_`,
  `\{`, `\}` give the character after the backslash, and `\textbackslash` gives a backslash (U+005C).
- R2: Everything else in the argument converts as on main: other characters and control sequences stay verbatim
  (`%`, `$`, `#`, `_`, `&`, `{`, `}`, `^`, `~`, `\\`, `\ `, `\alpha`, …), `\label{…}` is read as on main, macros are
  expanded as on main.
- R3: A normal-text run whose whole text is one `&` written `\&` is boxed when it is a direct child of an `m:eqArr` row,
  as the run of `\&` is (task 20261228-align-ampersand). Nothing else is boxed.
- R4: The read-back writes `&`, `%`, `$`, `#`, `_`, `{`, `}` in normal text as escapes and a backslash as `\textbackslash`
  (3.2), and the result converts back to the same OMML, with one existing exception: a run from `\textbf` / `\textit`
  reads back as `\text` and converts back without its `w:b` / `w:i`, as on main (issue #44, a non-goal). Equations
  converted by main and normal text typed in Word read back without being refused where main read them back.
- R5: The LaTeX reference (English and Japanese) describes the escapes and how to repair equations converted by earlier
  versions.

**Later note (2026-12-31)**: The exception in R4 (a run from `\textbf` / `\textit` reading back as `\text`) no longer holds: such runs read back as `\textbf` / `\textit` from task 20261231-writer-roundtrip-gaps (issue #44).

## 3. Design

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Reading the argument (R1, R2).** The argument is read as on main (`LatexParser.Text`: `RawGroup`, then a scan that reads
`\label`). In that scan, at a backslash (not consumed as the second character of an earlier pair):

- followed by one of `& % $ # _ { }`: the character is appended without the backslash; both characters are consumed;
- followed by the letters `textbackslash` that are not followed by another ASCII letter (`LatexLexer.IsLetter`): a
  backslash is appended; then every following U+0020 is skipped; then, if the next two characters are `{}`, they are
  skipped too. Nothing else after the command is consumed (`\textbackslash{x}` gives `\{x}`);
- followed by `label` as on main: read as `\label`;
- otherwise as on main: the backslash and the next character are copied (so `\\` stays two backslashes, `\alpha` stays
  `\alpha`, `\textbackslashx` stays as typed).

Characters outside escapes are copied as on main. `RawGroup` already skips the character after a backslash when it
counts braces, so `\{` and `\}` never close the argument (unchanged). Errors are unchanged, with one exception: the
box of a lone escaped `&` counts toward the nesting limit (see **Boxing**). `\textbackslash` outside these
arguments stays unsupported (`UnsupportedCommand`, as on main).

Examples (prototype `probes/prototype-b.diff`, `probes/result-dump-b.txt` (Display); Inline gives the same, checked
with `probes/dump.ps1 -Mode Inline` on the prototype; the `m:t` of the single normal-text run):

| Input | `m:t` (main) | `m:t` |
|---|---|---|
| `\text{\&}` | `\&` | `&` |
| `\text{a\%b}` | `a\%b` | `a%b` |
| `\text{\$5}` | `\$5` | `$5` |
| `\text{\{x\}}` | `\{x\}` | `{x}` |
| `\text{\&\%\$\#\_\{\}}` | as typed | `&%$#_{}` |
| `\textrm{\&}`, `\mbox{a\%b}`, `\textbf{\#}` (with `w:b`), `\textit{\_}` | as typed | `&`, `a%b`, `#`, `_` |
| `\text{\textbackslash}` | as typed | `\` |
| `\text{a\textbackslash b}`, `\text{a\textbackslash  b}`, `\text{a\textbackslash{}b}`, `\text{a\textbackslash {}b}` | as typed | `a\b` |
| `\text{a\textbackslash{} b}` | as typed | `a\ b` |
| `\text{a\textbackslash{x}}` | as typed | `a\{x}` |
| `\text{\textbackslash\&}` | as typed | `\&` |
| `\text{dir\textbackslash{}temp}` | as typed | `dir\temp` |
| `\text{\label{x}a\&b}` | `a\&b` | `a&b` (the label is read as on main) |
| `\text{a%b}`, `\text{a{b}c}`, `\text{\alpha}`, `\text{\\}`, `\text{a\ b}`, `\text{a~b}`, `\text{a^b}`, `\text{\textbackslashx}`, `\mbox{a%$\alpha{b}}` | as typed | as typed (unchanged) |

**Boxing (R3).** In `Text`, the run is marked for the existing final pass of task 20261228-align-ampersand
(`BoxLiteralAmpersands` in `LatexParser.cs`) when the appended text is exactly `&` and that `&` came from the escape `\&`.
That pass boxes a marked run that is a direct child of an `m:eqArr` row (`<m:box><m:e>` + the run unchanged
`</m:e></m:box>`) and removes the mark everywhere. A run whose text is `&` written without the escape (`\text{&}`) is not
marked and stays as on main.

Reason (Word, recorded in `docs/WORD-BEHAVIOR.md`, "A literal `&` in an equation array row", rows added for this task):
a normal-text run whose whole text is `&`, directly in a row, is not drawn (`\text{&}`, `\textbf{&}`, `a\text{&}b`,
`\text{&}\tag{1}` on main); with other text in the run it is drawn (`\text{ & }`, `\text{&&}`, `\text{a&}`). In a
propertyless box it is drawn in display and inline `aligned`, `gathered`, a numbered row and next to `\text{b}`; Word keeps
the box, with `w:b`, after insertion, saving and reopening; editing next to and inside the box behaves as for the boxed
math `&` of `\&`. Without the box, the new `\text{\&}` (a lone `&` run) would disappear in rows, where main showed "\&".
Leaving `\text{&}` unboxed keeps equations converted by main readable: their lone `&` run reads back as `\text{&}` (see
**Read-back**), which must convert back to an unboxed run.

Examples (prototype `probes/prototype-b.diff`, `probes/result-dump-b.txt` (Display); Inline gives the same row children,
checked with `probes/dump.ps1 -Mode Inline` on the prototype, where `\text{\&}\tag{1}` and `align` are refused as on
main; row children as in task 20261228-align-ampersand: `r(x nor)` a normal-text run with text `x`, `box(e(…))` a
propertyless `m:box`):

| Input | Row 1 children |
|---|---|
| `\begin{aligned}\text{\&}&=c\\dd&=e\end{aligned}` | `box(e(r(& nor))) r(&) r(=) r(c)`; row 2 `r(d) r(d) r(&) r(=) r(e)` |
| `\begin{aligned}a\text{\&}b&=c\\dd&=e\end{aligned}` | `r(a) box(e(r(& nor))) r(b) r(&) r(=) r(c)` |
| `\begin{aligned}\textbf{\&}&=c\\dd&=e\end{aligned}` | `box(e(r(& nor b))) r(&) r(=) r(c)` (`b`: `w:b` in `w:rPr`) |
| `\begin{aligned}\mbox{\&}&=c\end{aligned}` | `box(e(r(& nor))) r(&) r(=) r(c)` |
| `\begin{aligned}\text{\&}\text{b}&=c\end{aligned}` | `box(e(r(& nor))) r(b nor) r(&) r(=) r(c)` |
| `\begin{gathered}\text{\&}\\c\end{gathered}` | `box(e(r(& nor)))`; row 2 `r(c)` |
| `\text{\&}\tag{1}` (Display) | `box(e(r(& nor))) r(#) r((1))` |
| `\begin{align}\text{\&}&=c\\d&=e\end{align}` | `box(e(r(& nor))) r(&) r(=) r(c) r(#) …` (number field runs as on main) |
| `\xrightarrow[x]{\text{\&}}` | the upper label row is `box(e(r(& nor)))` |
| `\begin{aligned}\textcolor{red}{\text{\&}}&=c\end{aligned}` | `box(e(r(& nor))) r(&) r(=) r(c)`, the boxed run with `w:color FF0000` |
| `\begin{aligned}\text{&}&=c\end{aligned}` | `r(& nor) r(&) r(=) r(c)` (as on main) |
| `\begin{aligned}\text{ \& }&=c\end{aligned}`, `\begin{aligned}\text{\&\&}&=c\end{aligned}`, `\begin{aligned}\text{a\&b}&=c\end{aligned}` | not boxed: `r( &  nor)`, `r(&& nor)`, `r(a&b nor)` then `r(&) r(=) r(c)` |
| `\begin{aligned}\frac{\text{\&}}{2}&=c\end{aligned}`, `\begin{cases}\text{\&}&c\end{cases}`, `\text{\&}` | not boxed (not a direct row child; no `m:eqArr`) |

The box adds two levels (`m:box`, `m:e`) above such a run, and they count toward the existing nesting limit
(`OmmlNesting.MaxParagraphDepth`) as for the box of `\&`: `\sqrt{` × 122 + `\begin{aligned}a\text{\&}b\end{aligned}` +
`}` × 122 (Inline) is refused with `NestingLimit` at 732, while × 121 converts (prototype; on main × 122 converts, and
`\begin{aligned}a\&b\end{aligned}` in the same place gives the same results on the prototype). Approximate conversion and the editor's structure reading go
through the same `Parse` and give the same OMML (`ConvertApproximately` of `\begin{multline}\text{\&}\\c\end{multline}`:
one box, one approximation as on main).

**Read-back (R4).** `OmmlLatexWriter.RunText` writes a run with `m:nor` as `\text{` + its text + `}` as on main, with
the text changed as follows, character by character:

- `&`, `%`, `$`, `#`, `_`, `{`, `}`: a backslash before the character;
- a backslash: `\textbackslash`, followed by `{}` when the next character of the run's text is an ASCII letter
  (`LatexLexer.IsLetter`) or U+0020;
- any other character as it is (`^`, `~` included, as on main).

One exception: a run with `m:nor` whose whole text is `&` and that is a direct child of an `m:eqArr` row (not boxed) is
written `\text{&}`: such a run comes from main's `\text{&}` (or Word), and `\text{\&}` would convert to a boxed run.
A box holding such a run (`m:box`/`m:e`/run) is written as the run inside it, `\text{\&}`, as for the box of `\&`;
`Independent` in `OmmlLatexWriter.Layout.cs` already treats a box whose first run's text is `&` as independent of
relation correction (task 20261228-align-ampersand) and needs no change.

`\textbf` / `\textit` still read back as `\text` (issue #44, a non-goal).

**Later note (2026-12-31)**: `\textbf` / `\textit` read back as `\textbf` / `\textit` from task 20261231-writer-roundtrip-gaps (issue #44).

Read-back of converted inputs (prototype: the Display rows other than `matrix` from `probes/result-dump-b.txt`; the
Inline rows and the `matrix` row from `probes/dump.ps1` on the prototype, with `-Mode Inline` and `-Mode Display`; each
converts back to the same OMML):

| Input | Mode | Read-back |
|---|---|---|
| `\text{a\&b}` | Display | `\text{a\&b}` |
| `\text{a\%b}` | Display | `\text{a\%b}` |
| `\text{\&\%\$\#\_\{\}}` | Display | `\text{\&\%\$\#\_\{\}}` |
| `\text{\textbackslash}` | Display | `\text{\textbackslash}` |
| `\text{a\textbackslash  b}` | Display | `\text{a\textbackslash{}b}` |
| `\text{a\textbackslash{} b}` | Display | `\text{a\textbackslash{} b}` |
| `\text{a\textbackslash{x}}` | Display | `\text{a\textbackslash\{x\}}` |
| `\text{\textbackslash\&}` | Display | `\text{\textbackslash\&}` |
| `\text{\textbackslashx}` | Display | `\text{\textbackslash{}textbackslashx}` |
| `\text{a%b}` | Display | `\text{a\%b}` |
| `\text{a{b}c}` | Display | `\text{a\{b\}c}` |
| `\text{\alpha}` | Display | `\text{\textbackslash{}alpha}` |
| `\text{\\}` | Display | `\text{\textbackslash\textbackslash}` |
| `\text{a\ b}` | Display | `\text{a\textbackslash{} b}` |
| `\mbox{a%$\alpha{b}}` | Display | `\text{a\%\$\textbackslash{}alpha\{b\}}` |
| `\text{a~b}`, `\text{a^b}` | Display | `\text{a~b}`, `\text{a^b}` |
| `\begin{aligned}\text{\&}&=c\\dd&=e\end{aligned}` | Display | `\begin{align*}` LF `  \text{\&} &= c\\` LF `  dd &= e` LF `\end{align*}` |
| same | Inline | `\begin{aligned}` LF `  \text{\&} &= c\\` LF `  dd &= e` LF `\end{aligned}` |
| `\begin{aligned}a\text{\&}b&=c\\dd&=e\end{aligned}` | Inline | `\begin{aligned}` LF `  a\text{\&}b &= c\\` LF `  dd &= e` LF `\end{aligned}` |
| `\begin{aligned}\text{\&}\text{b}&=c\end{aligned}` | Display | `\begin{align*}` LF `  \text{\&}\text{b} &= c` LF `\end{align*}` |
| `\begin{aligned}\text{&}&=c\end{aligned}` | Display | `\begin{align*}` LF `  \text{&} &= c` LF `\end{align*}` |
| `\begin{aligned}\text{a\&b}&=c\end{aligned}` | Display | `\begin{align*}` LF `  \text{a\&b} &= c` LF `\end{align*}` |
| `\text{\&}\tag{1}` | Display | `\text{\&}\tag{1}` |
| `\begin{matrix}\& &\text{A&B}\\&x\end{matrix}` | Display | `\begin{matrix}` LF `  \& & \text{A\&B}\\` LF `  & x` LF `\end{matrix}` |

(LF is U+000A.)

Normal text as Word stores it (an `m:oMath` with a math run `x` and one `m:nor` run, display; `probes/write-text.ps1`,
`probes/result-write-text.txt`):

| `m:t` of the `m:nor` run | Main | Read-back |
|---|---|---|
| `50%` | `x\text{50%}` | `x\text{50\%}` |
| `a&b` | `x\text{a&b}` | `x\text{a\&b}` |
| `{x}` | `x\text{{x}}` | `x\text{\{x\}}` |
| `a{b` | refused | `x\text{a\{b}` |
| `a}b` | refused | `x\text{a\}b}` |
| `dir\temp` | `x\text{dir\temp}` | `x\text{dir\textbackslash{}temp}` |
| `\` | refused | `x\text{\textbackslash}` |
| `x % y` | `x\text{x % y}` | `x\text{x \% y}` |
| `a^b` | `x\text{a^b}` | `x\text{a^b}` |

Equations converted by main (`probes/save.ps1` with main, read with the prototype by `probes/legacy.ps1`,
`probes/result-legacy.txt`, display): `\text{\&}` → `\text{\textbackslash\&}`; `\text{a\&b}` → `\text{a\textbackslash\&b}`;
`\text{a\%b}` → `\text{a\textbackslash\%b}`; `\text{\textbackslash}` → `\text{\textbackslash{}textbackslash}`;
`\text{\alpha}` → `\text{\textbackslash{}alpha}`; `\text{a%b}` → `\text{a\%b}`; `\text{\\}` →
`\text{\textbackslash\textbackslash}`; `\begin{aligned}\text{&}&=c\\dd&=e\end{aligned}` → as on main
(`\text{&}`); `\begin{aligned}\text{\&}&=c\\dd&=e\end{aligned}` → `\begin{align*}` LF `  \text{\textbackslash\&} &= c\\` LF
`  dd &= e` LF `\end{align*}`; `\text{&}\tag{1}` → `\text{&}\tag{1}`. These read-backs show what the equation holds and
keep its look (a backslash where main showed one).

**Word.** Probed for this spec (`docs/WORD-BEHAVIOR.md`, rows added under "A literal `&` in an equation array row";
`probes/result-render.txt` and `probes/result-text-storage.txt` on prototype B; `probes/progress-text-editing-run*.log` on
`probes/prototype.diff`, an earlier prototype that boxes every lone normal-text `&` run in a row and gives the same OMML
as prototype B for the edited equation): rendering of the escapes (`\text{a\%b, \$5, \{x\}, \_, \#}` looks the same as the verbatim `\text{a%b, $5, {x}, _, #}`
on the prototype), `\textbackslash` (drawn as a yen sign in the Japanese font, as U+005C always is), the boxed text `&` in
rows (drawn), storage after insertion, saving and reopening, and editing next to and inside the box (as for the box of
`\&`: typing inside the box puts a second normal-text run in it, which the read-back refuses).

### 3.3 Structure

- `CorrectEqn.Core/Parsing/LatexParser.Constructs.cs` (`Text`): the escapes and `\textbackslash` of 3.2, and the mark of a
  lone escaped `&`.
- `CorrectEqn.Core/Parsing/LatexParser.cs`: only what the mark needs (the existing `LiteralAmpersand` mark and
  `BoxLiteralAmpersands` pass are reused unchanged if possible).
- `CorrectEqn.Core/Writing/OmmlLatexWriter.cs` (`RunText`): the escaping of 3.2 and its exception.
- Tests: a new file `CorrectEqn.Core.Tests/Conversion/TextEscapeTests.cs` for section 7; the two existing expectations
  of section 4 change in place.
- `docs/LATEX-REFERENCE.md`: a new paragraph right after the paragraph that starts "The argument of `\operatorname{…}`":
  "In the argument of `\text{…}`, `\textrm{…}`, `\mbox{…}`, `\textbf{…}` and `\textit{…}`, `\& \% \$ \# \_ \{ \}` give
  those characters and `\textbackslash` gives a backslash; an ampersand written `\&` is shown in the environments
  listed above for `\&` too. Everything else in the argument is kept as typed: `%` is a character there, not a comment
  (when macros are defined, write `\%` instead: a `%` there keeps macros later on the same line from being expanded),
  and commands such as `\alpha` are kept as typed, backslash included. In equations converted by earlier versions of CorrectEqn, these
  escapes were kept with their backslash (“a\&b”); they read back with `\textbackslash` for each backslash
  (`\text{a\textbackslash\&b}`) and keep their look. To give such text the intended look, write it again in the LaTeX
  Editor as it was meant, for example `\text{a\&b}` in place of `\text{a\textbackslash\&b}`."
- `docs/LATEX-REFERENCE.ja.md`: a new paragraph right after the paragraph that starts 「`\operatorname{…}`・」:
  「`\text{…}`・`\textrm{…}`・`\mbox{…}`・`\textbf{…}`・`\textit{…}` の引数では、`\& \% \$ \# \_ \{ \}` はその文字に、`\textbackslash` はバックスラッシュになります。`\&` で書いたアンパサンドは、上で `\&` について挙げた環境の中でも表示されます。そのほかは書いたとおりに残ります。`%` はコメントではなく文字になります（マクロを定義しているときは、`%` があると同じ行のそれより後ろのマクロが展開されないので、`\%` と書いてください）。`\alpha` などのコマンドもバックスラッシュを含めて書いたとおりに残ります。以前の版の CorrectEqn で変換した数式では、これらのエスケープがバックスラッシュ付きのまま残っています（「a\&b」など）。LaTeX に戻すと、バックスラッシュは `\textbackslash` になり（`\text{a\textbackslash\&b}`）、見た目は変わりません。意図した見た目にするには、LaTeX エディタで本来の形に書き直してください（例: `\text{a\textbackslash\&b}` を `\text{a\&b}` に）。」
- The table row "Text" of both references is unchanged.

**Later note (2026-12-29)**: In the `docs/LATEX-REFERENCE.md` and `docs/LATEX-REFERENCE.ja.md` items of this list, the parenthetical telling users to write `\%` when macros are defined was removed from both references, since macro expansion now reads `%` in a text argument as a character, in task 20261228-macro-text-comment (issue #45).

## 4. Constraints

- Compatibility: Core net472 BCL only; tests use xUnit only. No public API change.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; test files ASCII only, non-ASCII characters
  as `\uXXXX`.
- Design rules (docs/DEVELOPMENT.md and the existing code):
  - All LaTeX knowledge stays in Core; the add-in is not changed.
  - `OmmlLatexWriter` reads equations in the form `WordOpenXML` returns; the writer offers only text that converts back
    to the same OMML, and its reconversion check stays the last guard. Check writer changes against equations read back
    from Word and against main's OMML, not only against the converter's OMML.
  - Check OMML output against Word; the findings are recorded in `docs/WORD-BEHAVIOR.md` (done for this spec).
  - User documents describe what users write and get, not how the implementation works; English and Japanese describe
    the same behaviour, each understandable on its own (`ReferenceConsistencyTests` keep passing). Keep one feature per
    paragraph and start a new paragraph rather than appending to an existing one.
- Existing tests whose expectations change (full Core test run against `probes/prototype-b.diff`, 2026-12-28: 2 of
  5,988 fail, all others pass unchanged):
  - `AlignmentAmpersandTests.AmpersandsOutsideRowsOrInsideStructuresAreNotBoxed`, case
    `\begin{aligned}\text{a\&b}&=c\end{aligned}`: expected text `a\&b` becomes `a&b` (still not boxed).
  - `OmmlLatexWriterTests.CanonicalSpelling`, case `\begin{matrix}\& &\text{A&B}\\&x\end{matrix}`: the expected
    `\text{A&B}` becomes `\text{A\&B}`.
- `Compare-ConversionOutputs.ps1 -Readers` against main on the inputs of main's tests (prototype B): 6 differing cases,
  all from `\begin{aligned}\text{a\&b}&=c\end{aligned}`. With the new tests, every differing case must come from an
  input with an escape or `\textbackslash` inside a text command's argument (checked by Claude).

## 5. Non-goals

- `\tag{…}` escapes (issue #43) and `\operatorname` (done in #36).
- `\textbf` / `\textit` reading back as `\text` (issue #44).
- Macro expansion taking a `%` in a text argument as a comment (issue #45); the reference paragraph of 3.3 tells users
  to write `\%` there when macros are defined.
- Other text-mode commands and characters: `\textasciitilde`, accents (`\'e`), `~` as a space, `--`, quotes, `\ `,
  `\\`, `^`; reading braces as groups; `%` as a comment; rejecting unknown commands in the argument.
- `\textbackslash` outside the argument of a text command, and in the editor's completion list.
- `\text{&}` (unescaped) in a row: it stays as on main (not drawn by Word); it is not valid LaTeX in an alignment row.
- Repairing equations already in documents (the read-back keeps their look; R5 documents the repair).
- Refactoring `Text`, the boxing pass or the writer beyond what 3.2 needs.

**Later note (2026-12-29)**: The item "Macro expansion taking a `%` in a text argument as a comment (issue #45)" was resolved, and the reference no longer tells users to write `\%` there, in task 20261228-macro-text-comment (issue #45).

**Later note (2026-12-31)**: The item "`\textbf` / `\textit` reading back as `\text` (issue #44)." was resolved in task 20261231-writer-roundtrip-gaps (issue #44).

## 6. Implementation freedom

- How the lone escaped `&` is marked for the boxing pass (reusing `LiteralAmpersand` or another mark that never reaches
  the output).
- How `Text` and `RunText` are split into helpers; test layout and helper names.

## 7. Acceptance criteria

Expected values are from the prototype (`probes/prototype-b.diff`) unless marked main. Row children are written as in
3.2.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | Strict conversion, Inline and Display, each input of the first 3.2 Examples table except the last row | One `m:r` with `m:rPr/m:nor` (and `w:b` for `\textbf`, `w:i` for `\textit`, as on main), whose `m:t` is exactly the value in the last column | R1 | Automated |
| C2 | Strict conversion, Inline and Display, each input of the last row of that table | As on main (`probes/result-dump-main.txt`): the `m:oMath` holds exactly one `m:r`, with `m:rPr/m:nor`, whose `m:t` is exactly the input's argument as typed (`a%b`, `a{b}c`, `\alpha`, `\\`, `a\ b`, `a~b`, `a^b`, `\textbackslashx`, `a%$\alpha{b}`) | R2 | Automated |
| C3 | Strict conversion: each input of the second 3.2 Examples table (Inline and Display; `\text{\&}\tag{1}` and `align` Display only) | Row children exactly as in that table: a boxed run is the only child of the `m:e` of a propertyless `m:box` (no `m:boxPr`), with its `m:rPr` / `w:rPr`; nothing else boxed; no `m:r` in the paragraph has an attribute (the mark of section 6 never reaches the output) | R3 | Automated |
| C4 | With `LatexMacros.Parse(@"\newcommand{\amp}{\&}")`, strict, Inline: `\begin{aligned}\text{\amp}&=c\end{aligned}`. With `LatexMacros.Parse(@"\newcommand{\pct}[1]{\text{#1\%}}")`, Inline: `\pct{50}`. `ConvertApproximately`, Display: `\begin{multline}\text{\&}\\c\end{multline}` | The first gives row children `box(e(r(& nor))) r(&) r(=) r(c)`; the second one normal-text run `50%`; the third one approximation (as on main) and row 1 children `box(e(r(& nor)))` | R1, R3 | Automated |
| C5 | Strict conversion, Inline: `\textbackslash`; `\text{\textbackslash`; `\text{a\}` | `LatexConversionException`, as on main: `UnsupportedCommand` at 0; `UnbalancedGroup` at 20; `UnbalancedGroup` at 9 | R2 | Automated |
| C6 | Strict conversion, Inline: `\sqrt{` × 122 + `\begin{aligned}a\text{\&}b\end{aligned}` + `}` × 122; and the same with × 121 | × 122: `LatexConversionException`, `NestingLimit`, position 732. × 121: converts, and the innermost row's children are `r(a) box(e(r(& nor))) r(b)` | R3 | Automated |
| W1 | Each row of the 3.2 table "Read-back of converted inputs": convert (strict, the given mode), write with `OmmlLatexWriter.Write` | Exactly the text in the table (LF = `\n`); converting that text again gives a DeepEqual paragraph | R4 | Automated |
| W2 | Each row of the 3.2 table "Normal text as Word stores it": an `m:oMath` built in the test with a run `x` and a run `<m:r><m:rPr><m:nor/></m:rPr><m:t xml:space="preserve">…</m:t></m:r>`, Display | Exactly the read-back in the table's last column | R4 | Automated |
| W3 | Main's OMML built in the test (no conversion), Display: an `m:oMath` with one `m:nor` run `\&`; one with `a\%b`; one with `\alpha`; one with `\\`; an `m:eqArr` (no `m:eqArrPr`, as main gives for `aligned`) whose row 1 is an unboxed `m:nor` run `&` then runs `&`, `=`, `c`, and row 2 `d`, `d`, `&`, `=`, `e`; an `m:eqArr` (no `m:eqArrPr`) whose row 1 is an unboxed `m:nor` run `\&` then runs `&`, `=`, `c` | Read-back `\text{\textbackslash\&}`, `\text{a\textbackslash\%b}`, `\text{\textbackslash{}alpha}`, `\text{\textbackslash\textbackslash}`, `\begin{align*}` LF `  \text{&} &= c\\` LF `  dd &= e` LF `\end{align*}`, `\begin{align*}` LF `  \text{\textbackslash\&} &= c` LF `\end{align*}` | R4 | Automated |
| D1 | `docs/LATEX-REFERENCE.md` and `.ja.md` | The paragraphs of 3.3, each as a paragraph of its own at the named place; `ReferenceConsistencyTests` pass | R5 | Automated (existing tests) + review |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | Every differing case comes from an input with an escape or `\textbackslash` inside the argument of a text command; no other input differs (checked by Claude) | R2 | Automated (validation) |
| G1 | Render check (Claude, after the human's go-ahead with Word closed): `tools/render/Invoke-ConversionRender.ps1` with `probes/render-prototype.tsv` on the implementation build | As recorded for the prototype in `probes/result-render.txt`: in P1–P7 the `&` is drawn, and in P1–P4 and P8 the `=` of the first row is in the same column as the `=` of the `dd = e` row; P4 shows `&b`; P5 shows `&` above `c`; P6 shows `&` with `(1)` at the right; P9 and P10 show the same text `a%b, $5, {x}, _, #`; P11 shows `dir`, a backslash (a yen sign in the Japanese font) and `temp` | R1, R3 | Automated (validation, by eye) |
| G2 | Word check (Claude, after the human's go-ahead with Word closed; Release build with test automation): a copy of `probes/text-storage.ps1` under another name in the same `probes` folder (the script finds the harness relative to its own folder) in which the hard-coded result and progress file names are changed (for example to `result-g2-storage.txt`, `progress-g2-storage.log`), run on the implementation build, so that the recorded `result-text-storage.txt` and `progress-text-storage.log` are not overwritten | For each case, the structure after insertion, after saving and after reopening is the one in `probes/result-text-storage.txt` (the `&` alone in its own `m:box` with an empty `m:boxPr`, `nor`, and `b` for `\textbf`; the last case one run `a%b {x} dir\temp nor`), and the read-backs are, in order: `\begin{align*}` LF `  \text{\&} &= c\\` LF `  dd &= e` LF `\end{align*}` (twice: `\text` and `\textbf`, issue #44), `\begin{align*}` LF `  \text{\&}\text{b} &= c\\` LF `  dd &= e` LF `\end{align*}`, `\begin{aligned}` LF `  \text{\&} &= c\\` LF `  dd &= e` LF `\end{aligned}`, `\text{a\%b \{x\} dir\textbackslash{}temp}` | R3, R4 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Set the input mode to half-width alphanumeric (any way). Type `$$\begin{aligned}a\text{\&}b&=c\\dd&=e\end{aligned}$$` in the document. Select it with Ctrl+A. In the ribbon, on the 「挿入」 tab, in the 「LaTeX」 group, click the button 「LaTeX → 数式」. | No message box. One display equation of two rows: "a&b = c" above "dd = e", the two `=` signs in one column; the `&` is drawn between `a` and `b`, with no backslash or yen sign before it. | R1, R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/main/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

G1 and G2 need Word (hidden, started by the render tool or the harness): Claude runs them only after the human confirms
Word is closed; G2 needs a Release build with `-p:EnableTestAutomation=true`, rebuilt without it afterwards.

## 9. Open questions

-
