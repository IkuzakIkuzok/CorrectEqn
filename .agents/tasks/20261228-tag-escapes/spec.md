# Escapes, math and normal text in equation numbers (`\tag`)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261228-tag-escapes
- Branch: agents/tag-escapes

---

## 1. Objective

Issue #43: the text of `\tag{…}` and `\tag*{…}` is taken as typed, so `\tag{a\&b}` shows `(a\&b)` (a yen sign in
Word's Japanese font) where LaTeX shows `(a&b)`. Issue #48: the number text is a math run, so its letters are drawn in
math italic where LaTeX sets them upright. This task reads the escapes of `\text` (issue #38) in the number, writes the
number text as normal text, reads `$…$` in it as math (as LaTeX does), and makes `&` and `#` in numbers drawn. The
read-back writes numbers in that form and keeps reading equations converted by earlier versions where their OMML can be
written again exactly. Success: the acceptance cases in section 7 pass and the user documents describe the new rules.

## 2. Requirements

- R1: In the argument of `\tag` and `\tag*`, `\& \% \$ \# \_ \{ \}` give their characters and `\textbackslash` gives a
  backslash, by the rules of `\text` (3.2). Everything else outside `$…$` is kept as typed, as on main; unlike in
  `\text`, `\label` there is not read (it stays as typed).
- R2: The number text outside `$…$` is one normal-text run (`m:nor`) per stretch; the parentheses of `\tag` stay math
  runs. The number is not colored by an outer `\color`, as on main.
- R3: `$…$` in the argument gives math runs, read by the ordinary math parser; only runs are allowed there.
- R4: A run of the number whose whole text is `&` or `#` is boxed so that Word draws it; when the number's row has a
  `\label`, such a number is refused instead (a box inside the bookmark breaks references).
- R5: The read-back finds the number separator as Word does (the first `#` in a math run directly in the row), writes
  normal text with the escapes of R1 and math runs between `$` signs, and keeps the reconversion check unchanged:
  numbers converted by earlier versions read back where the result converts back to the same OMML, and are refused
  otherwise.
- R6: The LaTeX reference (English and Japanese) describes the rules and how numbers of earlier versions read back.
- R7: Converting at the cursor finds a `$$…$$` or `\[…\]` equation whose number holds `$…$`; every text and cursor
  position for which main finds an equation gives the same equation.
- R8: The Labels window lists the rows it lists on main with the new numbers (normal text, text and math mixed) and
  shows their number text; it finds the separator by the rule of R5; a row whose number holds a box is not listed
  (a label there would put the box inside the bookmark, R4).

## 3. Design

### 3.1 Public API

No change.

### 3.2 Behavioral contract

**Reading the argument (R1–R3).** `\tag` / `\tag*` is read where it is read on main (`ReadNumberCommand`, display rows
only; inline math and repeated `\tag` keep their errors). Its argument replaces `RawGroup`:

- If the next token is not `{`: `MissingArgument` with detail `\tag` (as on main; position as on main).
- After `{`, the source is scanned character by character, counting braces as on main:
  - At a backslash: the control sequence ends where `LatexLexer.ControlSequenceEnd` says. `\& \% \$ \# \_ \{ \}` append
    their character; `\textbackslash` appends a backslash, then skips every following U+0020 and then a following `{}`
    (exactly as in `\text`, issue #38); any other control sequence (`\alpha`, `\\`, `\label`, `\textbackslashx`) is
    appended as typed. `\{` and `\}` never change the brace count.
  - At `$`: the text so far ends; the math part starts after the `$`. It is parsed by the ordinary sequence parser until
    the next `$`, a `}` or the end of the source. If that stop is not `$`: `UnclosedDelimiter`, detail `$`, at the
    position of the opening `$`. The parsed nodes must all be `m:r` holding an `m:t`; otherwise `MisplacedToken` at
    the position of the opening `$`. Errors of the math parser itself are reported as usual (`\tag`, `\notag` or
    `\nonumber` inside: `MisplacedToken` at it; `&` or `\\`: `MisplacedToken` at it). An outer `\color` does not color
    these runs; `\color` inside them does (as anywhere). `\label` inside them labels the row, as `\label` does elsewhere
    in the row.
  - At `{` and `}`: the brace count changes; the `}` that brings it to zero ends the argument. Every other `{` and `}`
    is appended as typed (`x\tag{{a}}` gives the text `{a}`, as on main), and so is every other character, including
    `&`, `#`, `%`, `~`, `^` and `_`.
  - The end of the source before the argument ends: `UnbalancedGroup` at the end (as on main).
- Each stretch of text between `$` parts becomes one run `m:r` with `m:rPr`/`m:nor` and the text in `m:t`; empty
  stretches give no run.
- The structure recorder (editor features) still records the whole `{…}` argument as one raw range, as on main, and
  records nothing inside it.

**The number in the row (R2, R4).** After the `#` run, as on main, the number is:

- `\tag`: a math run `(`, the number nodes, a math run `)`; with a `\label`, a bookmark encloses the number nodes only
  (as on main around the text).
- `\tag*`: the number nodes; with a `\label`, the bookmark encloses them. A `\tag*` with no number nodes (`\tag*{}`, and
  also `\tag*{$ $}`, prototype) keeps main's single empty math run (`m:t` empty), inside the bookmark if labelled.
- A number node is boxed (`m:box` with no properties holding the run, by the existing boxing pass of issue #37) when its
  whole text is `&` or `#`: a normal-text stretch holding only that character (escaped or not) or a math run `&` / `#`
  (from `\&` / `\#` between `$` signs). Every `&` or `#` written between `$` signs is such a run.
- If the row has a `\label` and any number node would be boxed: `LatexConversionException`, `MisplacedToken`, at the
  position of the first such node in the source: the backslash of `\&` / `\#` (outside or between `$` signs), the
  character itself (outside `$` signs), or the opening `$` for any other boxed math run (from `\text{&}` between `$`
  signs). `LabelTooLong` is reported before this check (as when the label is read); `DuplicateLabel` is checked after
  all rows, as on main, so it comes after this check.
- The box sits directly in the row, so it adds nothing to the depth of the body; the nesting limits of the body and of
  the math between `$` signs are those of main's row body (see C5).

Examples (prototype `probes/prototype.diff`, display; `probes/dump.ps1` style output, `r(… nor)` a normal-text run;
the row ends with these nodes after `r(x) r(#)`):

| Input | Number nodes | main |
|---|---|---|
| `x\tag{A}` | `r(() r(A nor) r())` | `r((A))` |
| `x\tag{1}` | `r(() r(1 nor) r())` | `r((1))` |
| `x\tag{a\&b}` | `r(() r(a&b nor) r())` | `r((a\&b))` |
| `x\tag{50\%}` | `r(() r(50% nor) r())` | `r((50\%))` |
| `x\tag{a&b}`, `x\tag{#1}` | `r(() r(a&b nor) r())`, `r(() r(#1 nor) r())` | `r((a&b))`, `r((#1))` |
| `x\tag{\{x\} \$5 a\_b}` | `r(() r({x} $5 a_b nor) r())` | as typed |
| `x\tag{ a }` | `r(() r( a  nor) r())` | `r(( a ))` |
| `x\tag{a%b}` | `r(() r(a%b nor) r())` | `r((a%b))` |
| `x\tag{\label{q}a}` | `r(() r(\label{q}a nor) r())` | as typed |
| `x\tag{a\textbackslash b}` | `r(() r(a\b nor) r())` | as typed |
| `x\tag{$A$}` | `r(() r(A) r())` | `r(($A$))` |
| `x\tag{a$\alpha$b}` | `r(() r(a nor) r(U+03B1) r(b nor) r())` | as typed |
| `x\tag{$\mathrm{d}x$}` | `r(() r(d sty=p) r(x) r())` | as typed |
| `x\tag{$\,$}` | `r(() r(U+2009) r())` | as typed |
| `x\tag{$ $}`, `x\tag{}` | `r(() r())` | `r(($ $))`, `r(())` |
| `x\tag{\&}` | `r(() box(e(r(& nor))) r())` | `r((\&))` |
| `x\tag*{\#}` | `box(e(r(# nor)))` | `r(\#)` |
| `x\tag{$\#$1}` | `r(() box(e(r(#))) r(1 nor) r())` | as typed |
| `x\tag{$a\&b$}` | `r(() r(a) box(e(r(&))) r(b) r())` | as typed |
| `x\tag*{}` | `r()` (empty `m:t`) | same |
| `x\label{e}\tag{a\&b}` | `r(() bookmarkStart r(a&b nor) bookmarkEnd r())` | `… r(a\&b) …` |
| `x\label{e}\tag*{}` | `bookmarkStart r() bookmarkEnd` | same |
| `\begin{align}a&=b\tag{x\&y}\\c&=d\end{align}` | first row `r(() r(x&y nor) r())`; second row the automatic number as on main | `r((x\&y))` |
| `\color{red}x\tag{$A$}` | `r(() r(A) r())`, no `w:color` on the number | `r(($A$))` |
| `x\tag{$\color{red}A$}` | `r(() r(A with w:color FF0000) r())` | as typed |

Errors (prototype; main for comparison):

| Input (display) | Error | main |
|---|---|---|
| `x\label{e}\tag{\&}` | `MisplacedToken` at 15 | converts (`(\&)`) |
| `x\label{e}\tag{\&$A$}` | `MisplacedToken` at 15 | converts |
| `x\label{e}\tag{$A$\#}` | `MisplacedToken` at 18 | converts |
| `x\tag{$\frac12$}`, `x\tag{$\alpha_1$}` | `MisplacedToken` at 6 | converts (as typed) |
| `x\tag{$a` | `UnclosedDelimiter` at 6, detail `$` | `UnbalancedGroup` at 8 |
| `x\tag{$a}$` | `UnclosedDelimiter` at 6, detail `$` | `MisplacedToken` at 9 |
| `x\tag{$\tag{1}$}` | `MisplacedToken` at 7 | converts |
| `x\tag{$a&b$}`, `x\tag{$a\\b$}` | `MisplacedToken` at 8 | converts |
| `x\label{e}\tag{$\#$}` | `MisplacedToken` at 16 | converts |
| `x\label{e}\tag{$\text{&}$}` | `MisplacedToken` at 15 | converts |
| `\begin{align}a\label{e}\tag{\&}\\b\label{e}\end{align}` | `MisplacedToken` at 28 | `DuplicateLabel` at 34 |
| `\begin{align}a\label{e}\\b\label{e}\tag{\&}\end{align}` | `MisplacedToken` at 40 | `DuplicateLabel` at 26 |
| `x\label{` + 200 × `e` + `}\tag{\&}` | `LabelTooLong` at 1 | same |
| `x\tag{$\hat{a}$}`, `x\tag{$\left(a\right)$}`, `x\tag{$\scriptstyle A$}`, `x\tag{$\mathstrut$}` | `MisplacedToken` at 6 | converts |
| `x\tag{$\sin$}` | `MisplacedToken` at 11 (a function's argument reading meets the closing `$`) | converts |
| `x\tag{$\sin x$}`, `x\tag{$\frac1$}` | `MisplacedToken` at 13 | converts |
| `x\tag{$\sqrt$}` | `MisplacedToken` at 12 | converts |
| `x\tag{$\operatorname{a}$}` | `MisplacedToken` at 23 | converts |
| `x\tag{$\notag$}` | `MisplacedToken` at 7 | converts |
| `x\tag{$\rm A$}` | `UnsupportedCommand` at 7, detail `\rm` | converts |
| `x\tag{a`, `x\tag{%` | `UnbalancedGroup` at 7 | same |
| `x\tag`, `x\tag A` | `MissingArgument` (`\tag`) at 5, at 6 | same |

Errors of the math parser between `$` signs are reported where the parser finds them (as in the table); only the
check that every node is a run uses the opening `$`.

Macros expand before the parser as on main: with `\newcommand{\amp}{\&}`, `x\tag{\amp}` gives the boxed normal-text
`&` of `x\tag{\&}`.

**Reading back (R5).** In `OmmlLatexWriter`, a numbered row (`m:maxDist` 1, as on main) is read after normalization
(runs merged as on main):

- The separator is the first `#` in an `m:r` directly in the row whose properties have no `m:nor` (normal-text runs and
  runs inside boxes are never the separator). If there is none: bookmarks or field runs in the row are refused as on
  main; otherwise the row is written with `\notag` (automatic arrays) or nothing, as on main.
- The run holding the separator is split: the text before stays in the body, the text after starts the number.
- The number is parenthesized (`\tag`) when its first node is a math run (no `m:nor`) starting with `(` and its last
  node is a math run ending with `)` (one run of length at least 2, or two runs); these parentheses are removed, and
  then every math run in the number with an empty `m:t` and no `w:rPr` is dropped (so a number of `(` and `)` alone
  reads back as `\tag{}`). Otherwise it is `\tag*`.
- A bookmark enclosing the rest gives `\label` as on main; an automatic number (field runs) is read as on main.
  Bookmarks or field runs anywhere else in the number are refused (`OmmlNotWritableException`), as on main.
- The remaining nodes are written in order: a normal-text run without `w:rPr` as its text with the escapes of `\text`
  (issue #38: `& % $ # _ { }` with a backslash, a backslash as `\textbackslash`, followed by `{}` when an ASCII letter
  or a space follows); a box holding one run whose text is `&` or `#` as that run; consecutive other nodes (math runs,
  and such boxed math runs) as one `$…$` written by the ordinary math writer. A boxed normal-text `&` / `#` is written
  `\&` / `\#` in the text.
- The reconversion check stays unchanged: the read-back is offered only when it converts back to the same normalized
  OMML. Numbers whose OMML cannot be written again are refused, as any other unwritable OMML.

Read-back of converted inputs (prototype; all convert back to the same OMML):

| Input | Read-back |
|---|---|
| `x\tag{A}`, `x\tag{a\&b}`, `x\tag{50\%}`, `x\tag{$A$}`, `x\tag{\&}`, `x\tag*{\#}`, `x\tag{$\#$1}`, `x\tag{a$\alpha$b}`, `x\tag{$a\&b$}`, `x\tag{}`, `x\tag*{}`, `x\tag*{(A)}` | as typed |
| `x\tag{a&b}`, `x\tag{#1}`, `x\tag{a%b}` | `x\tag{a\&b}`, `x\tag{\#1}`, `x\tag{a\%b}` |
| `x\tag{a\textbackslash b}` | `x\tag{a\textbackslash{}b}` |
| `x\tag{\label{q}a}` | `x\tag{\textbackslash{}label\{q\}a}` |
| `x\tag{$\label{q}a$}` | `x\tag{$a$}\label{q}` |
| `x\tag*{$(A)$}` | `x\tag{$A$}` |
| `x\label{e}\tag{a\&b}`, `x\label{e}\tag*{}` | `x\tag{a\&b}\label{e}`, `x\tag*{}\label{e}` |
| `\begin{align}a&=b\tag{x\&y}\\c&=d\label{z}\end{align}` | `"\\begin{align}\n  a &= b\\tag{x\\&y}\\\\\n  c &= d\\label{z}\n\\end{align}"` |
| `\text{a#b}\tag{1}` | `\text{a\#b}\tag{1}` (the `#` of the normal-text run is not the separator) |
| `\color{red}x\tag{$A$}` | `\color[HTML]{FF0000}x\tag{$A$}` |

Read-backs written in double quotes, here and in the tables below, are C# regular string literals (`\n` a line feed,
`\\` one backslash; prototype output).

Numbers in Word's form: the number edited in Word (`probes/note-tag-editing.txt`), row `[x#(]` `[AB nor]` `[)C]` (`C`
a math run) reads back as `x\tag*{$($AB$)C$}`; with `C` deleted, `[x#(]` `[AB nor]` `[)]` reads back as `x\tag{AB}`.

Equations converted by main (`probes/result-legacy.txt`; main's OMML through `probes/save.ps1`, read back by the
prototype; main's read-back for comparison):

| On main | main's read-back | Read-back |
|---|---|---|
| `x\tag{1}`, `x\tag{A}`, `x\tag{1.2}`, `x\tag{1a}` | as typed | `x\tag{$1$}`, `x\tag{$A$}`, `x\tag{$1.2$}`, `x\tag{$1a$}` |
| `x\tag{1-2}`, `x\tag{1'}`, `x\tag{*}` | `x\tag{1−2}` (U+2212), `x\tag{1′}`, `x\tag{∗}` | `x\tag{$1-2$}`, `x\tag{$1'$}`, `x\tag{$*$}` |
| `x\tag{\alpha}`, `x\tag{50\%}`, `x\tag{50%}`, `x\tag{a_b}` | as typed | `x\tag{$\backslash alpha$}`, `x\tag{$50\backslash\%$}`, `x\tag{$50\%$}`, `x\tag{$a\_b$}` |
| `x\tag{a b}`, `x\tag{}`, `x\tag*{A}`, `x\tag*{}` | as typed | `x\tag{$a\ b$}`, `x\tag{}`, `x\tag*{$A$}`, `x\tag*{}` |
| `x\tag*{(A)}` | `x\tag{A}` | `x\tag{$A$}` |
| `x\label{e}\tag{A}`, `x\label{e}\tag*{B}` | label after the tag | `x\tag{$A$}\label{e}`, `x\tag*{$B$}\label{e}` |
| `\begin{gather}a\tag{2.1}\\b\notag\end{gather}` | `gather*` with `\tag{2.1}` | `"\\begin{gather*}\n  a\\tag{$2.1$}\\\\\n  b\n\\end{gather*}"` |
| `x\tag{a\&b}`, `x\tag{a&b}`, `x\tag{#1}`, `x\tag{\#1}`, `x\label{e}\tag{a\&b}`, `\begin{align}a&=b\tag{x\&y}\\c&=d\label{z}\end{align}` | as typed, or garbled for `#` | refused |
| `x\#y\tag{1}` | as typed | refused (Word draws its body `x` and its number `y(1)`, issue #47) |
| `\begin{equation}a=b\label{eq:a}\end{equation}` | as the read-back | `"\\begin{equation}\n  a=b\\label{eq:a}\n\\end{equation}"` |

Numbers that hold `&` or `#` in a math run cannot be written again: written between `$` signs they would be boxed.

**Converting at the cursor (R7).** `LatexMathLocator.Find` scans as on main, with one change inside a `$$…$$` or
`\[…\]` math: it counts `{` and `}` (a backslash and the character after it are skipped as on main, so `\{` and `\}`
do not count); a `$` not followed by another `$` while the count is above 0 opens math inside the group, and the next
`$` (whatever follows it) closes that inner math. Neither is a delimiter. `$$`, `\]` and every other token are
delimiters as on main, also inside a group; the count and the inner state start afresh when a math opens. Main stops
with no result at the first `$` inside an open `$$…$$` / `\[…\]` math that is not its closer, so a text for which main
finds a math is scanned the same way up to that math, and the result is unchanged; only texts with a lone `$` inside a
group of such a math can give a different result. Inline math (`$…$`, `\(…\)`) is unchanged.

Examples (prototype `probes/prototype.diff`; `|` the caret):

| Text | main | Result |
|---|---|---|
| `$$x\tag{$A\|$}$$`, `$$x\|\tag{$A$}$$` | none | `$$x\tag{$A$}$$` |
| `\[x\tag{$A$}\|\]`, `\[x\tag{$a$}\]\|` | none | `\[x\tag{$A$}\]`, `\[x\tag{$a$}\]` |
| `$$x\tag{a$\alpha$b}\|$$`, `$$x\tag{{$A$}}\|$$`, `$$x\tag{\}$A$}\|$$` (escaped brace, group still open) | none | the whole `$$…$$` |
| `$$x\tag{$A$$B$}\|$$` | none | `$$x\tag{$A$$B$}$$` |
| `$$x\tag{$a$}$$ $$y\tag{$b\|$}$$` | none | `$$y\tag{$b$}$$` |
| `$$x\tag{$A$}$$ and $b\|$` | none | `$b$` |
| `$$x\\{$a\|$}$$` (`\\` then a group) | none | `$$x\\{$a$}$$` |
| `$$x\{$a\|$\}$$`, `\[x\{$a\|$\}\]` (escaped braces only) | none | none |
| `$$a\|$ b$$`, `$$a}{$b\|$$`, `$$a{$b\|$$`, `$$x\tag{$a}$$\|`, `$$x\tag{$A$} y\|` | none | none |
| `\[x\tag{$$A$$}\|\]`, `\[x\tag{\]$A$}\|\]`, `$$x\tag{$A` U+FFFC `$}\|$$` | none | none |
| `$$a{\|$$`, `\[a{\|\]` (unclosed group) | `$$a{$$`, `\[a{\]` | the same |
| `$$x\tag{$$a$$}\|$$` | `$$}$$` | the same |
| `$x\tag{$A$}\|$`, `$a{$b\|$`, `\(x{$a$}\|\)` (inline) | `$}$`, none, none | the same |

(The `|` in these texts is the caret, not part of the text.) A found math with a number is then converted as in the rest of
3.2; a broken one reports its error, as on main for `$$a{$$`.

**The Labels window (R8).** `EquationLabelView.ReadRow` (add-in) reads a row of an equation array as on main, with
these changes (Word reports a normal-text run as its own `wdOMathFunctionNormalText` item and a box as
`wdOMathFunctionBox`, `docs/WORD-BEHAVIOR.md`; probe `probes/label-rows.ps1`):

- The separator is the first `#` in the first item of `row.Functions` of type `wdOMathFunctionText` whose text holds a
  `#` (by document positions, as `RangeAfterLastHash` does on main, so that field codes are not counted); items of
  other types, normal-text items included, are never searched. The number is the range from after that `#` to the end
  of the row; with no such `#`, or with nothing after it, the row is not listed (as on main with no `#`).
- The row is not listed when the number overlaps an item whose type is neither `wdOMathFunctionText` nor
  `wdOMathFunctionNormalText` (a box, a fraction, any structure), as on main for items other than text.
- The row is not listed when a `wdOMathFunctionText` item overlapping the number holds `#` or `&` inside the number
  (Word does not draw them there, and the read-back refuses such a number).
- `TryNarrowNumber` strips a leading `(` and trailing `)` only when both lie in `wdOMathFunctionText` items (the
  parentheses of `\tag`, or of a number of earlier versions); parentheses in normal text belong to a `\tag*` number
  and stay in it (`\tag*{(F)}` is listed as `(F)`, and `AddLabel` puts the bookmark around the whole normal-text
  `(F)`, which reads back as `x\tag*{(F)}\label{…}`; stripping them would split the run and make the read-back refuse
  the equation, prototype run).
- Everything else is as on main: the field case of `TryNarrowNumber`, the label from
  the bookmark, the bookmark that `AddLabel` adds around the narrowed number, `RenameLabel`, the shape-anchor rule of
  `FindEquationArray`, and the dialog.

Rows listed (main from `probes/result-label-rows-main.txt`; new from `probes/result-label-tagtext.txt`, a prototype of
this rule in Word, `probes/label-tagtext.ps1`; Word's items from `probes/result-label-rows-prototype.txt`; "it" is the
math italic letter):

| Source (display) | Items of the row (new) | main | New |
|---|---|---|---|
| `x\tag{A}`, `x\tag{1}`, `x\tag{1.2}` | 20 `x#(`, 21 `A`, 20 `)` | `A` (it), `1`, `1.2` | `A`, `1`, `1.2` |
| `x\tag{AB}\label{e}` | 20, 21 `AB`, 20 | `AB` (it), label `e` | `AB`, label `e` |
| `x\tag*{B}` | 20 `x#`, 21 `B` | `B` (it) | `B` |
| `x\tag*{(F)}` | 20 `x#`, 21 `(F)` | `F` (it) | `(F)` |
| `x\tag{a$\alpha$b}` | 20, 21 `a`, 20 `α`, 21 `b`, 20 | `a$\alpha$b` in math italic | `a`, math italic α, `b` |
| `x\tag{$A$}` | 20 `x#(A)` | `$A$` (it) | `A` (it) |
| `x\tag{a\&b}`, `x\tag{\#1}`, `x\tag{a#b}` | 20, 21 `a&b` / `#1` / `a#b`, 20 | `a\&b` (it), `1)`, `b)` | `a&b`, `#1`, `a#b` |
| `x\tag{\&}` | 20, 3 (box), 20 | `\&` | not listed |
| `\begin{equation}x\label{f}\end{equation}` | 20 with the field | `1`, label `f` | the same |
| `\begin{align}a&=b\tag{x\&y}\\c&=d\end{align}` | row 1: 20, 21 `x&y`, 20; row 2: 20 with the field | `x\&y` (it), `1` | `x&y`, `1` |
| `x\#y\tag{1}` (issue #47) | 20 `x#y#(`, 21 `1`, 20 `)` | `1` (after the last `#`) | not listed (Word draws the number `y(1)`) |
| Main's OMML of `x\tag{A}` (one math run `x#(A)`, documents of earlier versions) | 20 `x#(A)` | `A` (it) | the same |
| Main's OMML of `x\tag{a\&b}`, `x\tag{\#1}` (math runs) | 20 | `a\&b` (it), `1)` | not listed |

**Word (checked, `docs/WORD-BEHAVIOR.md` "The text of an equation number").** A math `&` or second `#` after the
separator is not drawn; Word takes the first `#` of the row as the separator; a box makes `&` and `#` drawn anywhere in
the row and is never a separator; a bookmark holding a box makes REF results hold a math zone; normal-text number text is
drawn upright, also inside a bookmark, and gives plain REF results; a normal-text run holding only one `&` or `#` is
not drawn, while runs of two or more such characters (`\tag{\&\&}`, `\tag*{\#\#}`, `\tag{\&\#}`, with or without
a `\label`) are drawn (`probes/result-render-ampersands.txt`), so they are not boxed. The prototype's numbers render,
save, reopen and read back as above; `\tag{1}` and an automatic `(1)` look the same.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` (`CorrectEqn.Core.Parsing`, `CorrectEqn.Core.Writing`, `CorrectEqn.Core.Latex`)
  and the add-in's `CorrectEqn.Numbering`.
- Files:
  - `CorrectEqn.Core/Parsing/LatexParser.Numbering.cs`: the argument reader of 3.2 (replacing `RawGroup` for `\tag`)
    and the number in `FinishRow`, including the label check.
  - `CorrectEqn.Core/Parsing/LatexParser.cs`: `Row` holds the number nodes and the position for the label check
    instead of the tag string.
  - `CorrectEqn.Core/Writing/OmmlLatexWriter.Numbering.cs`: `ReadNumber` by 3.2 and the writing of the number text.
  - `CorrectEqn.Core/Writing/OmmlLatexWriter.cs`: the escaping of normal text shared by `\text` and the number.
  - `CorrectEqn.Core/Writing/OmmlLatexWriter.Layout.cs`: passes what `ReadNumber` needs.
  - `CorrectEqn.Core/Latex/LatexMathLocator.cs`: the rule of "Converting at the cursor".
  - `CorrectEqn/Numbering/EquationLabelView.cs`: `ReadRow` and its helpers by "The Labels window".
  - Word checks: `tools/word-checks/Test-LabelAddition.ps1`, `Test-LabelRename.ps1`, `Test-StoryConversions.ps1`
    (expectations of section 4), and a new case `TagText` in `Test-LabelAddition.ps1` (G3).
  - Tests: a new file `CorrectEqn.Core.Tests/Conversion/TagTextTests.cs` for section 7, new rows in
    `CorrectEqn.Core.Tests/Latex/LatexMathLocatorTests.cs` (L1, L2), and the existing tests of section 4.
- `docs/LATEX-REFERENCE.md`: a new paragraph right after the paragraph that starts "In the argument of `\text{…}`":
  "The argument of `\tag{…}` and `\tag*{…}` is read the same way: the escapes above give their characters, and
  everything else is kept as typed, except `$`. Text between `$` signs is set as math, as in LaTeX: `\tag{A}` shows an
  upright A and `\tag{$A$}` an italic A. Between the `$` signs, write letters, digits, symbols and spacing commands,
  also in a math font such as `\mathrm{d}` or `\mathbf{A}` or in a color; fractions, scripts, roots, accents,
  `\left…\right`, size commands such as `\scriptstyle`, and functions such as `\sin` cannot be written there. When the equation has a `\label`, its number cannot hold an ampersand or `#` on its own, such as
  `\tag{\&}`, `\tag{\&$A$}` or one written between `$` signs (`\tag{$\#$1}`), because Word cannot show it in a
  reference. In equations converted by earlier versions of CorrectEqn, the number was math, so it reads back between
  `$` signs (`\tag{$1$}`) and keeps its look; a number holding an ampersand or `#` does not read back. To give such a
  number the new look, write it again in the LaTeX Editor, for example `\tag{1}` in place of `\tag{$1$}`."
- `docs/LATEX-REFERENCE.ja.md`: a new paragraph right after the paragraph that starts 「`\text{…}`・」:
  「`\tag{…}` と `\tag*{…}` の引数も同じように読み取ります。上のエスケープはその文字になり、`$` 以外は書いたとおりに残ります。`$` で囲んだ部分は、LaTeX と同じく数式になります。`\tag{A}` は立体の A、`\tag{$A$}` は斜体の A です。`$` の間には、文字・数字・記号と空白のコマンドを書けます。`\mathrm{d}` や `\mathbf{A}` のような数式の書体や、色も指定できます。分数・添字・根号・アクセント・`\left…\right`、`\scriptstyle` のような大きさのコマンド、`\sin` のような関数は書けません。`\label` の付いた数式では、`\tag{\&}`・`\tag{\&$A$}` や `$` の間に書いたもの（`\tag{$\#$1}`）のように、アンパサンドや `#` が単独で入る番号は書けません。Word が参照でそれを表示できないためです。以前の版の CorrectEqn で変換した数式では番号が数式なので、LaTeX に戻すと `$` で囲まれ（`\tag{$1$}`）、見た目は変わりません。アンパサンドや `#` を含む番号は LaTeX に戻せません。番号を新しい見た目にするには、LaTeX エディタで書き直してください（例: `\tag{$1$}` を `\tag{1}` に）。」
- `docs/USAGE.md`: after the sentence "Rows without a label appear as `(2)  (no label)`." add: "A row is not listed
  when its number holds a fraction or another structure, or an ampersand or `#` on its own, such as `\tag{\&}`; such a
  number cannot take a label."
- `docs/USAGE.ja.md`: after 「ラベルのない行は `(2)  (ラベルなし)` と表示します。」 add: 「番号に分数などの構造や、`\tag{\&}` のように単独のアンパサンドや `#` を含む行は表示しません。こうした番号にはラベルを付けられません。」
- README: no change (it names `\tag` only as a feature).

## 4. Constraints

- Compatibility: Core net472 BCL only; tests use xUnit only. No public API change.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; test files ASCII only, non-ASCII characters
  as `\uXXXX`.
- Design rules (docs/DEVELOPMENT.md and the existing code):
  - All LaTeX knowledge stays in Core; add-in changes are limited to reading equation numbers in the Labels window
    (`EquationLabelView`).
  - Command syntax (argument counts, stars, special scanning such as this argument reader) is defined only by the
    parser's handlers; token rules live in `LatexLexer` (use `LatexLexer.ControlSequenceEnd`, do not add a second
    control-sequence scanner).
  - The find panel's structure mode reads items through the recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes.
  - `OmmlLatexWriter` reads equations in the form `WordOpenXML` returns; the writer offers only text that converts back
    to the same OMML, and its reconversion check stays the last guard. Do not relax `Normalize` or the comparison.
    Check writer changes against equations read back from Word and against main's OMML, not only against the
    converter's OMML.
  - Check OMML output against Word; the findings are recorded in `docs/WORD-BEHAVIOR.md` (done for this spec).
  - Add-in (Word interop): positions of `OMathFunction.Range` are positions in the equation's story (footnotes, headers,
    text boxes); make sub-ranges with `Range.Duplicate` and `SetRange`, never `Document.Range` (which addresses the
    main text; the prototype failed in headers and footnotes that way).
  - User documents describe what users write and get, not how the implementation works; English and Japanese describe
    the same behaviour, each understandable on its own (`ReferenceConsistencyTests` keep passing). Keep one feature per
    paragraph and start a new paragraph rather than appending to an existing one.
- Existing tests whose expectations change (full Core test run against `probes/prototype.diff`, 2026-12-28: 10 of
  6,066 fail, all others pass unchanged). Change only these expectations, to the prototype's output:
  - `Conversion/AlignmentAmpersandTests.TagCreatesAnEquationArrayOnlyInDisplayMath`: the number `Run("(1)")` becomes
    `Run("(")`, a normal-text run `1`, `Run(")")`.
  - `Conversion/TextEscapeTests.NumberedRowsBoxTextAndKeepTheNumberRuns`, input `\text{\&}\tag{1}`: the same change.
  - `Conversion/ConversionTests.ExplicitTagEndsRowWithoutField`: the last nodes become `(`, `1.2` (normal text), `)`.
  - `Conversion/Styles/ColorConversionTests.EquationNumbersAreNotColored`: no run `(1)` any more; the number is `(`, a
    normal-text `1` and `)`, all uncolored.
  - `Conversion/Spacing/NaryOperandTests.TagBeforeCloserIsPreserved` and `ExistingOutputIsUnchanged` (case
    `\begin{equation}\sum_i(a-b\tag{1})\end{equation}`), and `Conversion/ParserGrammarTests.HistoricalOutputIsPreserved`
    (case `\begin{equation}\sin(x\tag{1})\end{equation}`): the number `(1)` becomes the three runs above; the rest of the
    expected OMML is unchanged.
  - `Writing/OmmlLatexWriterTests.DisplayNumbering`, case `x\tag{A&B}\label{eq:t}` (expected the input): expected
    `x\tag{A\&B}\label{eq:t}`.
  - `Writing/OmmlLatexWriterTests.DisplayNumbering`, case `\begin{equation}x\#y\end{equation}`: the read-back is refused
    (`OmmlNotWritableException`); move the case to a refusal test (W4).
  - `Writing/OmmlLatexWriterTests.WordTagWithLabelInsideParentheses` (math run `A` in the bookmark): expected
    `a\tag{$A$}\label{eq:t}`.
- `Compare-ConversionOutputs.ps1 -Readers` compares conversion (strict and approximate) and the source readers
  (`EquationSource.Read`, `LatexFind.Find`) of every string literal in the Core tests; it does not run
  `OmmlLatexWriter` or `LatexMathLocator`. Against main (prototype): 118 differing cases from 40 inputs, every one with
  `\tag`. The W4 input `\begin{equation}x\#y\end{equation}` is in that corpus (`OmmlLatexWriterTests`), but its
  conversion is unchanged and only its read-back changes, so it is not among the differences. Read-back changes are
  covered by W1–W4 and the test list above, locator changes by L1 and L2. With the new tests, every differing case
  must come from an input with `\tag` (checked by Claude).
- Word checks (`tools/word-checks/`, Story conversion checks of docs/DEVELOPMENT.md) whose expectations change. Run on
  `probes/prototype.diff` (Core and `EquationLabelView`) on 2026-12-28 (`probes/result-wordcheck-*.txt`); every
  failure was one of these, and nothing else in these scripts changes:
  - `\tag` text is normal text: `Range.Text`, bookmark text, Labels-window numbers and REF results hold the plain
    letters where the scripts expect math italic (`Get-Italic`, U+1D434…). `Test-LabelAddition.ps1`: `Tags` (A6)
    lines 221-222 (`Text`) and 237 (references); the story case lines 297, 304 and 306; `Several` (A11) line 346;
    `Anchors` A2 line 355 and A9 line 445. `Test-LabelRename.ps1`: A11 lines 516 and 528. `Test-StoryConversions.ps1`:
    `MainReferenceShows` of `Tagged` and `TaggedLast` (`(A)` with a plain `A`; 26 of 315 cases failed only on this).
  - `\tag*{(F)}` (`Tags` line 223, `Several` line 346): the number is listed as `(F)`, the bookmark holds `(F)` with
    `#` before it, and `\ref{eq:u}` shows `(F)`; on main it was `F`, inside the parentheses (the parentheses are
    normal text now, 3.2 "The Labels window"). Line 237 expects `see (C) and (F) here`; line 346 `1,2,3,C,E,(F)`.
  The line numbers are those of main at 4db4d4b. Any other failure of these or the other Word checks is a finding.

## 5. Non-goals

- A `#` in the body of a numbered or unnumbered row (issue #47): converted as on main; Word still draws it wrong. Its
  read-back follows 3.2 (refused when it comes before the number).
- Structures (fractions, scripts, roots, delimiters) between `$` signs in a number; `\(…\)` in a number; `\text` inside
  a number's `$…$` beyond what the math parser does.
- Other text-mode commands in numbers (accents, `--`, `~` as a space, `\ `); `%` as a comment there; issue #45.
- Formatted text between `$` signs (`\textbf{A}`): read back as formatted text is read back elsewhere (issue #44).
- Listing, in the Labels window, rows whose number holds a box or another structure; a message for them.
- Finding at the cursor a number whose `$…$` holds `$$` (`\[x\tag{$$A$$}\]`), or a `\begin{equation}` (not a math
  delimiter for the locator, as on main); select such equations.
- Changing automatic numbers, `\notag`, `\nonumber`, `\label` outside numbers, or the parentheses of `\tag`.
- Repairing numbers already in documents (R6 documents the rewrite).
- Refactoring the parser, the boxing pass or the writer beyond what 3.2 needs.

**Later note (2026-12-29)**: In the item "Other text-mode commands in numbers (…); `%` as a comment there; issue #45", the part issue #45 names was resolved: macro expansion reads a `%` in the text of `\tag{…}` as a character, as the converter does, in task 20261228-macro-text-comment (issue #45). A `%` in a number stays a character; it is still not read as a comment.

**Later note (2026-12-31)**: The item "Formatted text between `$` signs (`\textbf{A}`): …" was resolved: `\tag{$\textbf{b}$}` reads back with its `\textbf`, in task 20261231-writer-roundtrip-gaps (issue #44).

## 6. Implementation freedom

- How the number nodes, the boxing mark and the label-check position are kept (reusing `LiteralAmpersand` or another
  mark that never reaches the output).
- How the argument reader, `ReadNumber` and the text escaping are split into helpers; test layout and helper names.

## 7. Acceptance criteria

Automated cases go in `CorrectEqn.Core.Tests/Conversion/TagTextTests.cs` unless noted. "Number nodes" are the nodes
after the row's `#` run (bookmarks included); runs are compared as whole XML (`XNode.DeepEquals`) with `m:rPr`/`m:nor`
on normal-text runs. Expected values are from the prototype runs named in 3.2.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | Display: every input of the first Examples table of 3.2 | Number nodes as in the table; no `m:r` has an attribute; no `w:color` in the number except for `x\tag{$\color{red}A$}` (FF0000 on `A`) | R1–R4 | Automated |
| C2 | Display: `\tag{\&}` with the macro `\newcommand{\amp}{\&}` and source `x\tag{\amp}` | The number nodes of `x\tag{\&}` | R1 | Automated |
| C3 | Display: every input of the Errors table of 3.2 | `LatexConversionException` with that kind, position and detail | R3, R4 | Automated |
| C4 | Inline: `x\tag{A}` | `MisplacedToken` at 1 (as on main) | R1 | Automated |
| C5 | Display, boundaries (prototype and main measured 2026-12-28): `x\tag{$` + n × `{` + `a` + n × `}` + `$}` for n = 254 and 255; `x` + n × `{` + `a` + n × `}` + `\tag{1}` for n = 254 and 255; n × `\sqrt{` + `a` + n × `}` + `\tag{\&}` and + `\tag{$\#$}` for n = 122 and 123; `x\tag{` + 20000 × `{` + `a` + 20000 × `}` + `}`; `x\tag{` + 50000 × `\&` + `}` | n = 254: converts; 255: `NestingLimit` at 262 (math) and at 256 (body, as on main); `\sqrt` 122: converts with the boxed number; 123: `NestingLimit` at 732 (as on main with `\tag{1}`); the 20000 groups: one normal-text run `{…a…}` as typed (no recursion); the 50000 escapes: one normal-text run of 50000 `&` | R1, R3, R4 | Automated |
| L1 | `LatexMathLocator.Find`: every row of the locator table of 3.2 | The result of the table | R7 | Automated (in `LatexMathLocatorTests`) |
| L2 | `LatexMathLocatorTests` as on main | All existing rows pass unchanged | R7 | Automated (existing tests) |
| W1 | Display: every input of "Read-back of converted inputs" | `OmmlLatexWriter.Write` gives the read-back of the table, which converts back to the same OMML | R5 | Automated |
| W2 | Display: hand-built OMML in Word's merged form: `[x#(]` `[AB nor]` `[)C]`; `[x#(]` `[AB nor]` `[)]`; `[x#(A)]`; `[x#(1-2)]` (ASCII hyphen); `[a#(]` bookmark `CEq_eq_ct` around `[A]` `[)]`; `[x#(a&b)]`; `[x#(#1)]`; `[x#y#(1)]` | `x\tag*{$($AB$)C$}`; `x\tag{AB}`; `x\tag{$A$}`; `x\tag{$1-2$}`; `a\tag{$A$}\label{eq:t}`; refused; refused; refused (`OmmlNotWritableException`) | R5 | Automated |
| W3 | Display: main's OMML of every input of the main table of 3.2, built by hand as main builds it (`x`, `#`, one math run with the parenthesized text exactly as typed, ASCII `-`, `'` and `*` included; bookmark forms as main; main's read-backs and the prototype's are in `probes/result-legacy.txt`) | The read-back of the table, or refused where the table says refused | R5 | Automated |
| W4 | Display: `\begin{equation}x\#y\end{equation}` converted | `OmmlLatexWriter.Write` throws `OmmlNotWritableException` | R5 | Automated (in `OmmlLatexWriterTests`) |
| D1 | The two reference paragraphs and the two guide sentences of 3.3 | Present at their places; `ReferenceConsistencyTests` and `DocumentLinksTests` pass | R6 | Automated (existing tests) |
| K1 | `Compare-ConversionOutputs.ps1 -Readers` against main | Every differing case comes from an input with `\tag` | all | Claude |
| G1 | `tools/render/Invoke-ConversionRender.ps1 -Samples .agents/tasks/20261228-tag-escapes/probes/render-prototype.tsv` on the implementation | Drawn as in `probes/result-render-prototype.txt` | R1–R4 | Claude (hidden Word) |
| G3 | New case `TagText` in `tools/word-checks/Test-LabelAddition.ps1`: one document per row of the Labels-window table of 3.2. Sources: converted by the add-in. Rows of main's OMML: that OMML inserted with `Range.InsertXML` (`tools/harness/FlatOpc.ps1`; one `m:oMathPara` holding an `m:eqArr` with `m:maxDist` 1 whose one row is a single math run `x#(A)`, `x#(a\&b)` or `x#(\#1)`, as `probes/label-tagtext.ps1` part 2 builds it), never converted; `Get-Rows` of the paragraph; then, for `x\tag{A}`, `x\tag{a$\alpha$b}` and `x\tag*{(F)}`, `AddLabel` with `eq:a`, a `\eqref{eq:a}` converted in the next paragraph (as `probes/label-tagtext.ps1` part 3 does), and the read-back of the equation (the initial text of `LatexEditorCommand.ReadEquation`, called as `Test-EditorReadBack.ps1` calls it) | The rows of the table (number text, label); `AddLabel` returns null; the bookmark `CEq_eq_ca` holds `A`, `a`+α+`b`, `(F)`; the reference paragraph's `Range.Text` shows `(A)`, `(a` + math italic α (U+1D6FC) + `b)`, `((F))`; the read-backs are `x\tag{A}\label{eq:a}`, `x\tag{a$\alpha$b}\label{eq:a}`, `x\tag*{(F)}\label{eq:a}` (all as in `probes/result-label-tagtext.txt`)  | R8 | Claude (hidden Word) |
| G4 | The Word checks of docs/DEVELOPMENT.md "Story conversion checks", with the expectations of section 4 changed | All pass | R8 | Claude (hidden Word) |
| G2 | A copy of `probes/tag-storage.ps1` under another name in the same folder, with its result and progress file names changed, on a Release build with `-p:EnableTestAutomation=true` | The structures and read-backs of `probes/result-tag-storage.txt` | R4, R5 | Claude (hidden Word) |
| M1 | Start: close Word; Office display language Japanese. Start Word with a blank document. Set the input mode to half-width alphanumeric (any way). In the document type `$$x\tag{A\&B}$$`, then press Ctrl+A. On the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX → 数式」. Close Word without saving when done. | No message box. One display equation: `x` in the middle and, at the right edge, the number `(A&B)` with an upright A and B, an `&` between them, and no backslash or yen sign | R1, R2 | Manual |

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
`Test-TestAutomation.ps1 -Expect Absent`. Codex does not run them; Codex writes the `TagText` case of G3 and the
expectation changes of section 4.

## 9. Open questions

None.
