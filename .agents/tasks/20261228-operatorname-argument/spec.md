# Read the argument of \operatorname as a name

- Status: Approved
- Task ID: 20261228-operatorname-argument
- Branch: agents/operatorname-argument

---

## 1. Objective

Issue #36: `\operatorname{…}`, `\operatorname*{…}` and `\operatornamewithlimits{…}` keep their argument as literal
text, so `\operatorname*{arg\,max}` gives the name `arg\,max` with a backslash and a comma in it, where amsmath
(`\qopname\newmcodes@ o/m`) sets "arg max" with a thin space. This task reads the argument the way amsopn sets it: one
upright name built from its characters, spacing commands and symbol commands; other constructs are errors. Equations
already in documents still read back to text that reconverts to the same OMML.

## 2. Requirements

- R1: The argument of `\operatorname`, `\operatorname*` and `\operatornamewithlimits` (and so of `\DeclareMathOperator`
  names, which expand to them) is read as tokens by the rules of 3.2; the result is one name run, as today.
- R2: Constructs the name cannot hold are errors at the offending token: a command the converter does not know gives
  `UnsupportedCommand` with its name (so the correction offer and the approximation offer work as elsewhere); every
  other construct gives `MisplacedToken`.
- R3: The read-back writes a name so that the text converts back to the same OMML, both for names made by this version
  and for names made by earlier versions (commands kept as text, ASCII spaces). A name holding a character with no
  spelling is refused (`OmmlNotWritableException`), as for other unwritable OMML.
- R4: A literal backslash in a name is written as `\backslash`, and a letter after it is kept apart from the command, so
  that `\backslash` and the following letters are read separately.
- R5: Nothing else changes: other commands, the structure ranges recorded for the editor, and every error outside the
  argument.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None.

### 3.2 Behavioral contract

Notation: `<U+XXXX>` stands for that one character; tests and code write it as `"\uXXXX"` (surrogate pairs as two
escapes). "Name text" is the text of the single `m:r` in `m:fName` (with `m:sty p`, as today).

Prototype: a scratch copy of main 044d8bf with a token reader in place of `RawGroup` for the argument and a name
spelling in the writer (`probes/prototype.diff`), 2026-12-28. Results: `probes/result-names.txt` (`probes/names.ps1`:
part 1 strict conversion, part 3 approximate conversion, part 2 read-back of the OMML made by main ("old") and by the
prototype ("new")) and `probes/result-spec-checks.txt` (`probes/spec-checks.ps1`: the rows P2–P4, W2–W6, E2 of
section 7, `\operatorname{\operatorname{x}}x`, and A1: `\&` in a name inside `aligned`), and `probes/result-nesting.txt`
(`probes/nesting.ps1`). Every value below comes from these runs.

**Reading the argument (R1).** The argument must be a braced group, as today (`\operatorname x` stays
`MissingArgument` with detail `\operatorname`; a group that never closes stays `UnbalancedGroup`). Inside it, tokens
are read in order and append to the name text:

| Token | Appends |
|---|---|
| A character other than those below (letters, digits, `-`, `*`, `'`, `.`, `/`, `:`, `|`, `<`, non-ASCII characters including surrogate pairs) | the character itself: `-`, `*`, `'` stay U+002D, U+002A, U+0027 (not U+2212, U+2217, U+2032), `''` stays two U+0027 |
| White space (any `char.IsWhiteSpace`, including <U+2009> and <U+00A0> typed directly) and comments (`%` to the line end) | nothing (skipped as trivia, as elsewhere in math) |
| `{` … `}` | the contents, read by the same rules (the braces add nothing) |
| `\,` `\thinspace` | <U+2009> |
| `\:` `\medspace` | <U+205F> |
| `\;` `\thickspace` | <U+2004> |
| `\!` `\negthinspace` `\negmedspace` `\negthickspace` | nothing |
| `\enspace` | <U+2002> |
| `~` `\nobreakspace` | <U+00A0> |
| `\quad` | <U+2003> |
| `\qquad` | <U+2003><U+2003> |
| `\ ` (backslash space) | U+0020 |
| `\{ \} \# \% \& \_ \$` | that character |
| a command of `LatexSymbols.Characters` or `LatexSymbols.MathComp` (e.g. `\alpha`, `\Delta`, `\ldots`, `\colon`, `\vert`, `\backslash`, `\tcohm`) | its character from the table: `\backslash` gives U+005C |

These are the parser's own spacing characters and symbol tables (`LatexParser.PrimaryContent`), used here without the
math-mode replacements of `Character` (`-` → U+2212 and the others) and without `Symbol`'s run properties.

Examples (prototype, inline, name text):

| Source | Name text |
|---|---|
| `\operatorname{tr}A` | `tr` |
| `\operatorname*{arg\,max}_x f`, `\operatornamewithlimits{arg\,max}_x f`, `\operatorname{a\thinspace b}x` | `arg<U+2009>max`, `arg<U+2009>max`, `a<U+2009>b` |
| `\operatorname{a b}x`, `\operatorname{a<U+2009>b}x`, `\operatorname{a\!b}x`, `\operatorname{a{}b}x` | `ab` each |
| `\operatorname{a{b}c}x` | `abc` |
| `\operatorname{a\ b}x`, `\operatorname{a~b}x`, `\operatorname{a\nobreakspace b}x` | `a b`, `a<U+00A0>b`, `a<U+00A0>b` |
| `\operatorname{a\:b}x`, `\operatorname{a\;b}x`, `\operatorname{a\enspace b}x`, `\operatorname{a\quad b}x`, `\operatorname{a\qquad b}x` | `a<U+205F>b`, `a<U+2004>b`, `a<U+2002>b`, `a<U+2003>b`, `a<U+2003><U+2003>b` |
| `\operatorname{a\,\,b}x` | `a<U+2009><U+2009>b` |
| `\operatorname{a-b*c'd.e/f:g}x`, `\operatorname{a''b}x` | `a-b*c'd.e/f:g`, `a''b` |
| `\operatorname{\{x\}\#\%\&\_\$}y`, `\operatorname{a\$b}x` | `{x}#%&_$`, `a$b` |
| `\operatorname{\alpha\Delta}x`, `\operatorname{\tcohm}x` | `<U+03B1><U+0394>`, `<U+2126>` |
| `\operatorname{\backslash}x`, `\operatorname{a\backslash b}x` | `\` (one U+005C), `a\b` (U+0061 U+005C U+0062) |
| `\operatorname{a<U+D835><U+DD38>b}x` | `a<U+D835><U+DD38>b` |
| `\operatorname{a%c` newline `b}x` | `ab` |
| `\operatorname{}x` | empty (as today) |

Approximate conversion reads the argument by the same rules (its approximations are expanded before parsing, as
elsewhere): `\operatorname{arg\,max}x` gives `arg<U+2009>max`.

**Errors (R2).** Any other token in the argument stops the conversion with an error at that token's position (index of
its first character in the body):

- `^`, `_`, `&`, `#`, `$`, `\\`, and every command the strict converter knows outside a name (it does not reject it
  with `UnsupportedCommand` naming it): `MisplacedToken`, no detail. Examples: `\mathrm`, `\frac`, `\sum`, `\text`,
  `\color`, `\limits`, `\operatorname`.
- a command the strict converter does not know (it rejects it with `UnsupportedCommand` naming it):
  `UnsupportedCommand` with the command as detail, so the correction offer and the approximation offer treat it as
  they treat it elsewhere.

Both conversions (prototype, `result-spec-checks.txt` E1). "Read" is `EquationSource.Read` of the source between `$`
signs, covering the whole paragraph: every row gives `Kind` `Error` with no approximation; the correction column is
its correction text.

| Source (inline) | Strict | Approximate | Correction |
|---|---|---|---|
| `\operatorname{a^b}x`, `\operatorname{a_b}x`, `\operatorname{a&b}x`, `\operatorname{a#b}x`, `\operatorname{a$b}x`, `\operatorname{a\\b}x` | `MisplacedToken` at 15 | the same | none |
| `\operatorname{\mathrm{y}}x`, `\operatorname{\frac12}x`, `\operatorname{\sum}x`, `\operatorname{\text{a}}x`, `\operatorname{\color{red}a}x`, `\operatorname{\limits}x`, `\operatorname{\operatorname{x}}x` | `MisplacedToken` at 14 | the same | none |
| `\operatorname{\alhpa}x` | `UnsupportedCommand` at 14, `\alhpa` | the same | `$\operatorname{\alpha}x$` |
| `\operatorname{\rm a}x`, `\operatorname{\@}x` | `UnsupportedCommand` at 14, `\rm` / `\@` | the same | none |
| `\operatorname{\varinjlim}x` | `UnsupportedCommand` at 14, `\varinjlim` | `MisplacedToken` at 14 | none |
| `\operatorname{a` | `UnbalancedGroup` at 15 | the same | none |
| `\operatorname*{x` | `UnbalancedGroup` at 16 | the same | none |
| `\operatorname x` | `MissingArgument` at 14, `\operatorname` (unchanged) | the same | none |

The first error in reading order is the one reported: `\operatorname{\alhpa} + \alhpa` now fails at 14 (main: 24).

**Nesting limit (R2).** Each `{` inside the argument counts one level of the parser's existing nesting limit
(`LatexParser.MaxNesting`, 255), as a group does anywhere else, on top of the level of the `\operatorname` command:
when the parser is already at the limit, the `{` stops the conversion with `NestingLimit` at the brace's position; the
level is released at its `}`. The peak level recorded for bracket arguments (`peakNesting`) includes these levels.
The characters of the name add no level (the name is one run). As for any `NestingLimit`, no approximate conversion is
tried (`ConversionAttempt`) and `EquationSource.Read` gives an error. main reads any depth of braces in the argument
as text. Prototype (`probes/result-nesting.txt`, `probes/nesting.ps1`, inline):

| Source (`{`ⁿ`x}`ⁿ: n opening braces, `x`, n closing braces) | main 044d8bf | Prototype |
|---|---|---|
| `{`²⁵⁵`x}`²⁵⁵ (reference) | `NestingLimit` at 255 | the same |
| `\operatorname{` `{`²⁵⁴`x}`²⁵⁴ `}y` | converts | converts |
| `\operatorname{` `{`²⁵⁵`x}`²⁵⁵ `}y` | converts | `NestingLimit` at 268 (the 255th brace) |
| `{`²⁰⁰ `\operatorname{` `{`⁵⁴`x}`⁵⁴ `}y` `}`²⁰⁰ | converts | converts |
| `{`²⁰⁰ `\operatorname{` `{`⁵⁵`x}`⁵⁵ `}y` `}`²⁰⁰ | converts | `NestingLimit` at 268 (the 55th brace in the name) |
| `{`²⁵⁴ `\operatorname{x}y` `}`²⁵⁴ | `NestingLimit` at 270 | the same |
| `\sin(\operatorname{` `{`²⁵³`x}`²⁵³ `}y)` | converts | converts |
| `\sin(\operatorname{` `{`²⁵⁴`x}`²⁵⁴ `}y)` | converts | `NestingLimit` at 272 (the 254th brace) |

In every `NestingLimit` row `EquationSource.Read` gives `Error` with no approximation, in both builds.

**Read-back (R3, R4).** `OmmlLatexWriter` writes a name that is not a known command's name (the existing choice
between `\sin`-style commands, `LimitCommands`, `\operatorname` and `\operatorname*` is unchanged) as the argument of
`\operatorname` / `\operatorname*`, spelled character by character:

| Character in the name text | Written as |
|---|---|
| U+005C | `\backslash` |
| `{ } # % & _ $` | `\{ \} \# \% \& \_ \$` |
| U+0020 | `\ ` |
| other printable ASCII (U+0021–U+007E except `\ { } # % & _ $ ~ ^`), including `-`, `*`, `'`, `:`, `|` | itself |
| U+2212, U+2217, U+2032, U+2033 | itself |
| `~`, `^` | refused: `OmmlNotWritableException` |
| any other character | as the writer's `Character(value, upright: true)` spells it in math text: <U+2009> `\,`, <U+205F> `\:`, <U+2004> `\;`, <U+2002> `\enspace`, <U+2003> `\quad`, <U+00A0> `\nobreakspace`, a character of `LatexSymbols.Characters` its command (`\alpha`, `\Delta`, `\dots`), other white space refused, the rest itself (e.g. <U+2126>, surrogate pairs) |

A command spelling (control word) followed by an ASCII letter gets one space between them, by the writer's existing
separator rule (`Append`): `\backslash mathrm`, `\quad b`, `\alpha b`; a digit or other character follows directly
(`\quad1`, `\backslash,`). Since the reader skips spaces, the space only separates the command from the letters.

New names (prototype OMML, inline; each written text converts to the same OMML):

| Source | Written |
|---|---|
| `\operatorname*{arg\,max}_x f` | `\operatorname{arg\,max}_{x}f` |
| `\operatorname{a b}x` | `\operatorname{ab}x` |
| `\operatorname{a\ b}x`, `\operatorname{a\ \ b}x` | `\operatorname{a\ b}x`, `\operatorname{a\ \ b}x` |
| `\operatorname{a~b}x`, `\operatorname{a\nobreakspace b}x` | `\operatorname{a\nobreakspace b}x` both |
| `\operatorname{a\quad b}x`, `\operatorname{a\quad1}x`, `\operatorname{a\qquad b}x`, `\operatorname{a\enspace b}x`, `\operatorname{a\:b\;c}x` | `\operatorname{a\quad b}x`, `\operatorname{a\quad1}x`, `\operatorname{a\quad\quad b}x`, `\operatorname{a\enspace b}x`, `\operatorname{a\:b\;c}x` |
| `\operatorname{\{x\}\#\%\&\_\$}y`, `\operatorname{a\%b}x` | the same text |
| `\operatorname{a-b*c'd}x` | the same text |
| `\operatorname{a:b|c/d<e\colon f\vert g}x` | `\operatorname{a:b|c/d<e:f|g}x` |
| `\operatorname{\alpha}x`, `\operatorname{a\alpha}x`, `\operatorname{a\alpha b}x`, `\operatorname{\Delta\ldots}x` | `\operatorname{\alpha}x`, `\operatorname{a\alpha}x`, `\operatorname{a\alpha b}x`, `\operatorname{\Delta\dots}x` |
| `\operatorname{\tcohm}x`, `\operatorname{a<U+D835><U+DD38>b}x` | `\operatorname{<U+2126>}x`, `\operatorname{a<U+D835><U+DD38>b}x` |
| `\operatorname{\backslash}x`, `\operatorname{a\backslash b}x`, `\operatorname{a\backslash,b}x`, `\operatorname{\backslash\ }x` | `\operatorname{\backslash}x`, `\operatorname{a\backslash b}x`, `\operatorname{a\backslash,b}x`, `\operatorname{\backslash\ }x` |
| `\operatorname{\backslash backslash}x` (name text `\backslash`: U+005C and nine letters) | `\operatorname{\backslash backslash}x` |

Names made by main 044d8bf (the argument kept as text; prototype writer; each written text converts to OMML equal to
main's):

| Source converted by main (inline) | Name text | Written |
|---|---|---|
| `\operatorname*{arg\,max}_x f` | `arg\,max` | `\operatorname{arg\backslash,max}_{x}f` |
| `\operatorname{a b}x` | `a b` | `\operatorname{a\ b}x` |
| `\operatorname{a\ b}x` | `a\ b` | `\operatorname{a\backslash\ b}x` |
| `\operatorname{a\quad b}x`, `\operatorname{a\quad1}x` | `a\quad b`, `a\quad1` | `\operatorname{a\backslash quad\ b}x`, `\operatorname{a\backslash quad1}x` |
| `\operatorname{a\:b\;c}x` | `a\:b\;c` | `\operatorname{a\backslash:b\backslash;c}x` |
| `\operatorname{\{x\}\#\%\&\_\$}y` | `\{x\}\#\%\&\_\$` | `\operatorname{\backslash\{x\backslash\}\backslash\#\backslash\%\backslash\&\backslash\_\backslash\$}y` |
| `\operatorname{\alpha}x`, `\operatorname{\backslash}x` | `\alpha`, `\backslash` | `\operatorname{\backslash alpha}x`, `\operatorname{\backslash backslash}x` |
| `\operatorname*{\mathrm{y}}_n a` | `\mathrm{y}` | `\operatorname{\backslash mathrm\{y\}}_{n}a` |
| `\operatorname{a:b|c/d<e\colon f\vert g}x` | `a:b|c/d<e\colon f\vert g` | `\operatorname{a:b|c/d<e\backslash colon\ f\backslash vert\ g}x` |
| `\operatorname{a-b*c'd}x` | `a-b*c'd` | `\operatorname{a-b*c'd}x` |
| `\operatorname{a~b}x`, `\operatorname{a^b}x` | `a~b`, `a^b` | refused: `OmmlNotWritableException` (`U+007E` / `U+005E` in an operator name) |

So opening an old equation in the editor and applying it without edits leaves it unchanged. Deleting `\backslash` is
not a fix (`arg\backslash,max` would become `arg,max`); the name has to be written again as meant: the old display
`arg\,max` reads back as `\operatorname*{arg\backslash,max}_{x}f`, and `\operatorname*{arg\,max}_{x}f` in its place
converts to the same OMML as `\operatorname*{arg\,max}_x f` (prototype, `result-spec-checks.txt` W6). Old names
that hold a spacing command followed by a space (`a\quad b` reads back as `\operatorname{a\backslash quad\ b}x`)
also hold that space, so no mechanical replacement of `\backslash` gives the intended name in general. Old names holding `~` or `^` cannot be read back (main wrote
them as typed); the editor refuses them as it refuses other unwritable equations.

**Word.** An `&` in a name inside an alignment row is not an alignment point (section 5). Word keeps U+0020, <U+00A0>, <U+2002>, <U+2003>, <U+2004>, <U+205F>, U+005C, Greek letters and ASCII `-`
`*` `'` `.` `/` `:` in a function name through insertion, saving and reopening, and renders each space as wide as the
spacing command that gives it in ordinary math (`docs/WORD-BEHAVIOR.md`, "Function names holding other spaces, a
backslash and ASCII signs", added by this task; <U+2009> was probed before). Editing such names in Word's UI (visible Word, the human
typing; `probes/name-editing.ps1`, `progress-name-editing.log`, names made with the new reading's OMML,
`result-same-names.txt`) keeps one upright run: the caret steps through the backslash as one character; typing, Backspace,
Delete and Ctrl+Z change only the characters touched, and Space inside a name inserts U+0020. Word's math AutoCorrect
also works inside a name: Space typed right after a backslash and the letters of an entry replaces them (`a\` +
`eta` + Space gave `a`<U+03B7>), as it does anywhere in an equation; this task does not change Word's editing. U+005C shows as a yen sign in the
Japanese font, as `\backslash` does elsewhere.

**Editor structure (R5).** The argument stays one raw range in the structure recorder (`recorder.Raw` over the braced
group, as `RawGroup` records it today), so structure search and the editor's items do not change
(`Compare-ConversionOutputs.ps1 -Readers` shows no `LatexFind` difference for inputs that still convert).

**Comparison (R5).** `Compare-ConversionOutputs.ps1 -Readers`, main 044d8bf against the prototype: 4,502 inputs,
40,518 cases, 102 differ (the same with the nesting count), all from 15 inputs that use `\operatorname`:

- 11 inputs differ only in the name text, in the 4 conversions and the 2 `EquationSource.Read` cases (66 cases):
  `\operatorname*{inj<U+2009>lim}_n A`, `\operatorname{inj<U+2009>lim}_n A`, `\operatorname{proj<U+2009>lim}_n A`
  (U+2009 now skipped: `injlim`, `projlim`); `\operatorname*{inj lim}_n A`, `\operatorname*{inj lim}_{n}A`,
  `\lim\limits_{x\to0}x+\max\nolimits_i x_i+\operatorname*{arg max}_{x} f(x)` (space skipped); and
  `\operatorname*{arg\,max}_{x}f`, `\operatorname{arg\,max}_{x}f`, `\operatorname*{arg\,max}_x f`,
  `\operatorname{arg\,max}_x f`, `\operatorname*{arg\,max}\nolimits_x f` (`arg<U+2009>max`).
- 4 inputs differ in all 9 cases by an error (36 cases): `\operatorname{\alhpa} + \alhpa` (position 24 → 14),
  `\operatorname{\alhpa} + \alpha` and `\operatorname{\x}` (now `UnsupportedCommand` at 14), and
  `\operatorname*{\mathrm{y}}_n a` (now `MisplacedToken` at 15).

### 3.3 Structure

- `CorrectEqn.Core/Parsing/LatexParser.Functions.cs`: `Function` reads the argument of `\operatorname`,
  `\operatorname*` and `\operatornamewithlimits` with a new reader instead of `RawGroup`. `RawGroup` itself and its
  other users (colors, `\begin`/`\end` names, `\cline`, labels, tags) are unchanged.
- `CorrectEqn.Core/Writing/OmmlLatexWriter.Structures.cs`: `Function` spells the `\operatorname` argument by the
  read-back table instead of writing the name text raw.
- Tests: the existing tests named in section 4, and new cases in a new file
  `CorrectEqn.Core.Tests/Conversion/OperatorNameArgumentTests.cs` (ASCII only; other characters as `\uXXXX`).
- `docs/LATEX-REFERENCE.md`: a new paragraph right before the paragraph that begins "`\overbracket`, `\underbracket`,
  `\overparen`, and `\underparen` take labels", with a blank line on each side:

  > The argument of `\operatorname{…}`, `\operatorname*{…}` and `\operatornamewithlimits{…}` is the function's name, set
  > upright as one name. Its
  > characters are kept as typed: `-`, `*` and `'` stay a hyphen, an asterisk and an apostrophe (Word draws them as
  > math signs). Spaces are ignored; to put a space in the name, write `\,` (as in `\operatorname*{arg\,max}`), `\:`,
  > `\;`, `\ `, `~`, `\enspace`, `\quad` or `\qquad`. `\{ \} \# \% \& \_ \$` give those characters, and symbols such
  > as `\alpha` and `\backslash` give the symbol. Other commands, `\\` and `^ _ & # $` cannot be used in the name. Equations
  > converted by earlier versions of CorrectEqn hold the argument as typed, commands included (“arg\,max”); they read
  > back with `\backslash` for each backslash and `\ ` for each space (`\operatorname*{arg\backslash,max}`) and keep
  > their look. To give such a name the intended look, write the name again in the LaTeX Editor as it was meant, for
  > example `\operatorname*{arg\,max}` in place of `\operatorname*{arg\backslash,max}`. A name holding `~` or `^` cannot
  > be read back.

  (One line in the file, as the neighbouring paragraphs.)
- `docs/LATEX-REFERENCE.ja.md`: the same place (before the paragraph that begins "`\overbracket`・`\underbracket`"):

  > `\operatorname{…}`・`\operatorname*{…}`・`\operatornamewithlimits{…}` の引数は関数名で、全体が 1 つの立体の名前に
  > なります。名前の中の文字は書いたとおりに残り、`-`・`*`・`'` もハイフン・アスタリスク・アポストロフィのままです（Word では数式用の記号の形で表示されます）。空白は無視
  > されます。名前に空白を入れるには、`\,`（`\operatorname*{arg\,max}` のように）、`\:`、`\;`、`\ `、`~`、`\enspace`、
  > `\quad`、`\qquad` を使います。`\{ \} \# \% \& \_ \$` はその文字に、`\alpha` や `\backslash` などの記号のコマンドは
  > その記号になります。そのほかのコマンド、`\\`、`^ _ & # $` は名前の中に書けません。以前の版の CorrectEqn で変換した数式では、
  > 引数がコマンドも含めて書いたとおりの文字のまま残っています（「arg\,max」など）。LaTeX に戻すと、バックスラッシュは
  > `\backslash`、空白は `\ ` になり（`\operatorname*{arg\backslash,max}`）、見た目は変わりません。意図した見た目にするには、
  > LaTeX エディタで名前を本来の形に書き直してください（例: `\operatorname*{arg\backslash,max}` を `\operatorname*{arg\,max}`
  > に）。`~` や `^` を含む名前は LaTeX に戻せません。

  (One line in the file.)
- `docs/LATEX-REFERENCE.md`, section "Macro definitions", the paragraph that begins "The file accepts whitespace":
  append the sentence "The name given to `\DeclareMathOperator` is read as the argument of `\operatorname` (see the
  paragraph on `\operatorname` above)." `docs/LATEX-REFERENCE.ja.md`, the same paragraph ("ファイルには空白"): append
  「`\DeclareMathOperator` に与える名前は、`\operatorname` の引数と同じ規則で読まれます（前述の `\operatorname` の説明を
  参照）。」 (`\DeclareMathOperator` cannot be named in the Supported section: `ReferenceConsistencyTests` C1 rejects
  it there.) With these texts in the prototype, the full Core test run passes (documentation tests included).
- `docs/WORD-BEHAVIOR.md`: the section named in 3.2 (already written with this spec).

## 4. Constraints

- Compatibility: Core net472 BCL only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; test files ASCII only, look-alike and
  non-ASCII characters as `\uXXXX`.
- Design rules (docs/DEVELOPMENT.md and the existing code):
  - LaTeX knowledge stays in Core; the parser's spacing characters and symbol tables are reused, not copied.
  - The writer offers only text that converts back to the same OMML; its existing check stays the last guard.
  - User documents describe what users write and get; English and Japanese describe the same behaviour
    (`ReferenceConsistencyTests` C1–C6 keep passing).
- Existing tests whose expectations change (full Core test run against the prototype, 2026-12-28, nesting count
  included: 145 failures of 5,826; with the changes below all 5,826 pass, and all other tests pass unchanged):
  - `AmsmathNameTests.Spellings` (lines 41–44, used by `StrictSpellingMatchesEquivalent`, 136 rows): the equivalents
    `"operatorname*{inj\u2009lim}"`, `proj`, `lim inf`, `lim sup` become `@"operatorname*{inj\,lim}"`,
    `@"operatorname*{proj\,lim}"`, `@"operatorname*{lim\,inf}"`, `@"operatorname*{lim\,sup}"`.
  - `AmsmathNameTests.ReadBack` (N5, lines 123–129, used by `WriterUsesCanonicalSpellingAndPreservesOmml`, 7 rows):
    the inputs `"\\operatorname*{inj\u2009lim}_n A"` and the other five U+2009 inputs become `@"\operatorname*{inj\,lim}_n A"`
    etc. with the same expected text; `@"\operatorname*{inj lim}_n A"` → `@"\operatorname*{inj\ lim}_n A"` with
    expected `@"\operatorname*{inj\ lim}_{n}A"` (a name with U+0020 is still not `\injlim`).
  - `EquationCorrectionTests.CorrectsOnlyReportedNames` line 17: `\operatorname{\alhpa} + \alhpa` now corrects both
    names: expected `@"\operatorname{\alpha} + \alpha"`, count 2.
  - `MacroTests.ExpansionMatchesExplicitBody` line 64: `@"\DeclareMathOperator*{\x}{\mathrm{y}}"` /
    `@"\operatorname*{\mathrm{y}}_n a"` become `@"\DeclareMathOperator*{\x}{\alpha\,y}"` /
    `@"\operatorname*{\alpha\,y}_n a"`.
- `Compare-ConversionOutputs.ps1 -Readers` against main: exactly the 102 cases of 3.2 differ, as described there.

## 5. Non-goals

- An unbraced argument (`\operatorname x`): stays `MissingArgument`.
- Font commands, `\text`, structures, scripts inside the name (amsopn accepts some of them; this task reads the narrow
  set of 3.2).
- `\text{…}` and its escapes (issue #38), `\dots` choosing its dots (issue #34).
- `\&` in alignment rows (issue #37), including `\&` in a name inside an alignment row
  (`\begin{aligned}\operatorname{a\&b}x&=c\\d&=e\end{aligned}`). The name then holds `&` (`a&b`); main's name holds
  it too (`a\&b`). The converter and the writer treat it as part of the name in both builds (the read-back
  `\operatorname{a\&b}x &= c` reconverts to the same OMML; `result-spec-checks.txt` A1). Word does not take an `&`
  in `m:fName` as an alignment point: the rows stay aligned at `=`, the runs keep their split, and the read-back takes
  the `&` before `=`. Probed with the exact OMML of the new reading: main converts `\operatorname{a&b}` in `aligned`
  to the same OMML as the prototype's `\operatorname{a\&b}` (`result-same-names.txt`), and with main's name
  `a\&b` (`docs/WORD-BEHAVIOR.md`, "Function names holding other spaces, a backslash and ASCII signs"). So the name is
  not affected by issue #37; this task neither rejects `\&` there nor changes it.
- Changing equations already in documents, or reading old names back as anything but their exact text.
- `RawGroup` and its other users; the structure recorder's ranges; the nesting limit's value and its other places.
- How Word draws U+005C (a yen sign in Japanese fonts) or the ASCII signs in a name.

**Later note (2027-01-01)**: In the item "`\text{…}` and its escapes (issue #38), `\dots` choosing its dots (issue #34).", the `\dots` part was resolved in task 20270101-amsmath-dots (issue #34).

## 6. Implementation freedom

- How the reader decides "known to the strict converter" (the prototype calls `LatexSuggestions.IsKnown(name,
  LatexErrorKind.UnsupportedCommand, LatexMacros.Empty, strict: true)` on the error path only), as long as the errors
  of 3.2 come out.
- Splitting and naming of the reader and the spelling method; how the new tests are grouped.

## 7. Acceptance criteria

Core (xUnit), new file `OperatorNameArgumentTests.cs` unless stated. "Converted" means `OmmlConverter.Convert` with no
macros unless stated; "round trip" means `OmmlLatexWriter.Write` of the converted `m:oMath` gives the expected text
and converting that text gives OMML equal (`XNode.DeepEquals` of the paragraphs) to the converted one.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| P1 | each row of the 3.2 "Examples" table, inline (`a<U+D835><U+DD38>b` as `"a\uD835\uDD38b"`, the comment row as `"\\operatorname{a%c\nb}x"`) | name text as in the table; one `m:r` in `m:fName` with `m:sty p` | R1 | Automated |
| P2 | `\operatorname{a\backslash b}x` and `\operatorname{\backslash}x`, inline and display | name text is `"a\\b"` / `"\\"`; the character at index 1 / 0 is U+005C (`(int)c == 0x5C`) | R1, R4 | Automated |
| P3 | `\DeclareMathOperator{\x}{a\,b}` then `\x y`; `\DeclareMathOperator*{\x}{a\,b}` then `\x_n y` (display) | same OMML as `\operatorname{a\,b}y` / `\operatorname*{a\,b}_n y`; name text `"a\u2009b"` | R1 | Automated |
| P4 | `OmmlConverter.ConvertApproximately` of `\operatorname{arg\,max}x` | paragraph equal to the strict conversion; name text `"arg\u2009max"` | R1 | Automated |
| E1 | each row of the 3.2 errors table, strict and approximate; `EquationSource.Read` of the row between `$` signs, whole paragraph | `LatexConversionException` with exactly the table's kind, position and detail (null where none) in each conversion; `Read` gives `Kind` `Error`, no approximation, and the table's correction (or none) | R2 | Automated |
| E2 | `EquationSource.Read` of `\operatorname{\alhpa}x` (whole paragraph) | its correction replaces `\alhpa` with `\alpha` (correction text `\operatorname{\alpha}x`) | R2 | Automated |
| W1 | round trip of each row of the 3.2 "New names" table, inline | the table's written text, and the same OMML | R3 | Automated |
| W2 | round trip of `\operatorname*{arg\,max}_x f` and `\operatorname*{a\backslash b}_x f`, display | `\operatorname*{arg\,max}_{x}f`; `\operatorname*{a\backslash b}_{x}f`; the same OMML | R3, R4 | Automated |
| W3 | old names: for each row of the 3.2 "Names made by main" table, convert the row's source with the build under test with its argument replaced by `z` (`\operatorname*{z}_x f`, `\operatorname{z}x`, `\operatorname{z}y`, `\operatorname*{z}_n a`), inline, and set the name text to the table's name text | `Write` gives the table's written text, and converting it gives OMML equal to the edited OMML | R3, R4 | Automated |
| W4 | the W3 procedure with name text `\mathrm{y}` (from `\operatorname*{z}_n a`, inline) and `\backslash` (from `\operatorname{z}x`) | `\operatorname{\backslash mathrm\{y\}}_{n}a` and `\operatorname{\backslash backslash}x`; reconverting gives name text `\mathrm{y}` / `\backslash` exactly (the letters after `\backslash` are read as letters) | R4 | Automated |
| W5 | the W3 procedure with name text `a~b` and `a^b` (from `\operatorname{z}x`) | `OmmlNotWritableException` | R3 | Automated |
| W6 | the W3 procedure with name text `arg\,max` from `\operatorname*{z}_x f`, display; then convert `\operatorname*{arg\,max}_{x}f` | `Write` gives `\operatorname*{arg\backslash,max}_{x}f`; the rewritten text converts to the same OMML as `\operatorname*{arg\,max}_x f` (display) | R3 | Automated |
| L1 | each row of the 3.2 nesting table, inline, built with `new string('{', n)` | converts, or `NestingLimit` at the table's position; for each error row `EquationSource.Read` (whole paragraph) has `Kind` `Error` and no approximation | R2 | Automated |
| X1 | the existing tests of section 4 with the changed expectations | pass | R5 | Automated |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | the 102 differing cases of 3.2, from the 15 inputs named there, each differing as described (checked by Claude) | R5 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `$$\operatorname*{arg\,max}_{x} f(x) \quad \operatorname*{arg max}_{y} g(y)$$` in the document. Select it with Ctrl+A. On the Insert tab click 「LaTeX」→「数式」. | No message box. One display equation: "arg max" upright with a narrow gap between "arg" and "max" and `x` centred under the whole name, then `f(x)`; then a wide gap; then "argmax" upright with no gap and `y` centred under it, then `g(y)`. No backslash or comma appears. | R1 | Manual |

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

No Word check beyond M1: the characters a name can now hold were probed in Word for this spec (3.2, "Word").

## 9. Open questions

- (none)
