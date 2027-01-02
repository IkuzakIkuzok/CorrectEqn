# amsmath fractions and roots: `\genfrac`, the infix fraction commands and `\root … \of`

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-amsmath-fractions
- Branch: agents/amsmath-fractions

---

## 1. Objective

amsmath's `\genfrac`, the plain TeX fraction commands that stand between numerator and denominator (`\over`, `\atop`,
`\above`, `\overwithdelims`, `\atopwithdelims`, `\abovewithdelims`, `\choose`, `\brace`, `\brack`) and `\root … \of`
are rejected today ("Unsupported command"). They appear in LaTeX copied from older papers and in preamble macros. After
this task they convert to the OMML their LaTeX meaning gives, and the writer reads back the fractions without a rule
that Word builds itself (a stack such as Word's `a¦b`, or one between brackets), which it refuses today
(`probes/result-word-typed-stack-main.txt`; `docs/WORD-BEHAVIOR.md`, "Stacks without a rule").

Limitations of earlier specs this task partly resolves (Later notes are added only after verification):

- `20261227-amsmath-names`, §5, the item "`\root … \of`, `\genfrac`, `\over` and the other infix fractions,
  `\substack`, `subarray`, `\mspace` (task 2); …": the part "`\root … \of`, `\genfrac`, `\over` and the other infix
  fractions". `\substack`, `subarray` and `\mspace` are left for a later task (section 5).
- `20261210-exact-commands`, §5 (Non-goals), the item "`\genfrac`, `\substack`, `\sideset`, `\hspace`, `\kern`,
  `\mkern`.": the part `\genfrac`.
- `20261210-latex-symbols`, §5 (Non-goals), the item "Constructed commands: …, `\genfrac`, …": the part `\genfrac`.
- `20270101-amsmath-and`, §5 (Non-goals), the item "Other amsmath commands (`\genfrac`, `\over`, `\substack`, the
  environments of the earlier plan) …": the parts `\genfrac` and `\over`.

## 2. Requirements

- R1: The nine fraction commands divide the sequence that holds them into numerator and denominator as LaTeX does
  (3.2 A), in strict and approximate conversion and wherever math is read (paste, the LaTeX editor, find in structure
  mode), and give the OMML of the equivalent spelling in 3.2 A.
- R2: `\genfrac` converts with its delimiters, rule and style (3.2 B); `\root d\of r` converts as `\sqrt[d]{r}`
  (3.2 C).
- R3: What Word cannot show (a rule thickness other than zero or the normal one, a style Word cannot reproduce) is
  rejected in strict conversion and approximated as 3.2 D says; invalid arguments and misplaced commands are errors
  in both modes (3.2 A, B, C).
- R4: The writer reads back a fraction without a rule (`m:f` with `m:type` `noBar`) outside parentheses as
  `\genfrac` (3.2 E); everything it reads back on main reads back as on main.
- R5: Nothing else changes: other commands, errors and their positions, approximations, and the conversion output for
  every input without the new names. The new names become known names: the editor offers them, and the suggestions
  and corrections for unknown commands near them change as 3.2 F says.
- R6: Conversion time stays linear in practice (3.2 G).
- R7: The LaTeX reference (English and Japanese) describes the new commands (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change.

### 3.2 Behavioural contract

Sources of the examples: `probes/result-core-proto.txt`, `result-core2-proto.txt`, `result-style-proto.txt`,
`result-extra-proto.txt` (prototype), `result-*-main.txt` (main), `result-writer-*.txt`, `result-find-*.txt`, `result-timing-*.txt`. "The
same OMML as X" means `XNode.DeepEquals` of the `m:oMath` of both conversions (strict, and approximate with the same
approximation list) in the same mode.

#### A. Fraction commands between numerator and denominator

The nine commands, with the spelling each is equivalent to (N: the numerator, D: the denominator, as written; l, r:
delimiters; t: a dimension):

| Written | Same OMML as |
|---|---|
| `N\over D` | `\frac{N}{D}` |
| `N\atop D` | `\genfrac{}{}{0pt}{}{N}{D}` |
| `N\above t D` | `\genfrac{}{}{t}{}{N}{D}` |
| `N\overwithdelims l r D` | `\genfrac{l}{r}{}{}{N}{D}` |
| `N\atopwithdelims l r D` | `\genfrac{l}{r}{0pt}{}{N}{D}` |
| `N\abovewithdelims l r t D` | `\genfrac{l}{r}{t}{}{N}{D}` |
| `N\choose D` | `\binom{N}{D}` |
| `N\brace D` | `\genfrac{\{}{\}}{0pt}{}{N}{D}` |
| `N\brack D` | `\genfrac{[}{]}{0pt}{}{N}{D}` |

**Scope.** As in LaTeX, a fraction command divides the innermost of these sequences that holds it at its own level
(not inside a nested group or structure):

- the whole equation;
- a braced group, also when it is a command's argument (`\sqrt{a\over b}`, `x^{a\over b}`, `\textcolor{red}{a\over b}`,
  `\mathrm{a\over b}`, `\boxed{…}`, `\overset{…}{…}`, `\ensuremath{…}`);
- an entry of `\left … \right`: the part between `\left`, each `\middle` and `\right`
  (`\left(a\over b\middle| c\over d\right)` holds two fractions), and the content of `\ab(…)` and the other physics2
  delimiters;
- a cell of an environment: the part between `\begin{…}`, `&`, `\\` and `\end{…}` (in `aligned`, `=c\over d` after
  `&` is `\frac{=c}{d}`, as in LaTeX);
- the optional argument of `\sqrt[…]`, `\xrightarrow[…]` and `\xleftarrow[…]`;
- the degree of `\root … \of` (C).

The numerator is everything before the command in that sequence and the denominator everything after it; either may
be empty (`\over b` is `\frac{}{b}`, `a\over` is `\frac{a}{}`). Parentheses and brackets are not groups:
`\sin(a\over b)` is `\frac{\sin(a}{b)}` and `\left(\right.a\over b` is `\frac{\left(\right.a}{b}`, as in LaTeX. The
fraction takes the place of the sequence's content, so `x{a\over b}y` is `x{\frac{a}{b}}y`.

Style switches before the command stay in the numerator, as in LaTeX: `{\displaystyle a\over b}` is
`{\frac{\displaystyle a}{b}}` and `\scriptstyle a\over b` is `\frac{\scriptstyle a}{b}`; the fraction itself is in
the style the sequence starts in. A `\color` at the sequence's own level before the command is an error (Errors
below). A colour set before the sequence colours the whole fraction, as for `\frac`
(`\color{red}{a\over b}` is `\color{red}{\frac{a}{b}}`; `\textcolor{red}{a\over b}` is `\textcolor{red}{\frac{a}{b}}`).
`\color` in the denominator works as in `\frac` (`{a\over\color{red}b c}` is `{\frac{a}{\color{red}bc}}`).

Equation numbers: in the whole equation, `\tag`, `\notag`, `\nonumber` and `\label` before or after the command stay
the equation's (`\tag{1}a\over b` is `\tag{1}\frac{a}{b}`; `a\over b\tag{1}` is `\frac{a}{b}\tag{1}`;
`\label{a}\tag{1}a\over b` is `\label{a}\tag{1}\frac{a}{b}`).

Macros: macros are expanded as text before the equation is read, so a fraction command that a macro brings divides
the sequence of the expanded text, as in LaTeX. With `\newcommand{\half}{1\over 2}`, `x+\half` is `\frac{x+1}{2}`,
`x+{\half}` is `x+{\frac{1}{2}}` and `{\half}\over 3` is `\frac{\frac{1}{2}}{3}`; `\half\over 3` holds two commands at
one level (`MisplacedToken` at the `\over` of the input, 5). With `\newcommand{\ov}{\over}`, `a\ov b` is `\frac{a}{b}`.

Nesting: the items of the numerator and the denominator are at the level of the sequence that holds them (the
command is not an item with arguments), so `{a\over b}` counts as `{a b}` for the limit of 255 item levels. Word's own
limit on nested fractions applies as to `\frac`.

**Arguments of the commands.**

- l and r: each one delimiter token, read as after `\left` (the same characters and commands; `.` for none); spaces
  before each are skipped. A token that is not a delimiter, or the end of the input, gives `InvalidDelimiter` at that
  token (at the end: at the input's length): `a\overwithdelims` → 16, `a\overwithdelims(` → 17,
  `a\overwithdelims x) b` → 17.
- t: optional spaces, an optional `+` or `-`, a number (digits with at most one `.` or `,`, and at least one digit),
  optional spaces, and one of the units `pt pc in bp cm mm dd cc sp em ex` in any letter case. The denominator starts
  right after the unit (`a\above 1ptb` has the denominator `b`). When no such dimension follows, `MissingArgument`
  with the command as detail, at the first token after the command and its delimiters (`a\above b` → 8). Other TeX
  dimensions (`true`, registers, `mu`) are not read.
- A dimension whose digits are all zero (`0pt`, `-0pt`, `0.0mm`, `0,0pt`, `0PT`) means no rule: `a\above 0pt b` is
  `\genfrac{}{}{0pt}{}{a}{b}`. Any other dimension asks for a rule of that thickness, which Word cannot draw: D.

**Errors** (in both modes unless stated):

| Input | Error |
|---|---|
| Two fraction commands at one level: `a\over b\over c`, `{a\over b\over c}`, `x\over y\over z` | `MisplacedToken` at the second command (8, 9, 8); LaTeX reports "Ambiguous" |
| `\color` at the sequence's own level before the command: `\color{red}a\over b`, `{a\color{red}b\over c}` | `MisplacedToken` at the `\color` (0, 2). In LaTeX that colour continues into the rule and the denominator |
| A command as an unbraced argument: `x^\over`, `\frac\over b` | `MisplacedToken` at the command (2, 5) |
| In the name of `\operatorname{…}`: `\operatorname{a\over b}x` | `MisplacedToken` at the command (15) |
| In math in an equation number: `\tag{$a\over b$}`, display | `MisplacedToken` at the command (7), as `\frac` there (`\tag{$\frac{a}{b}$}` → 5) |

`\\` outside an environment stays `MisplacedToken` at the `\\` as on main (main: `ab\\c` → 2), also after a
fraction command (`a\over b\\c` → 8).

In `\text{…}` the commands are text, as on main (`\text{a \over b}`).

#### B. `\genfrac{l}{r}{t}{s}{N}{D}`

- **l and r**: each a braced argument holding nothing or one delimiter token read as after `\left` (spaces inside
  allowed), or one such delimiter token without braces (`\genfrac(){0pt}{}{a}{b}`, `\genfrac\langle\rangle{…}`).
  - Both empty: no delimiters. Both given: the fraction between them, the same OMML as `\left l … \right r` around
    it; `.` gives no character (`\genfrac{.}{.}{}{}{a}{b}` is `\left.\frac{a}{b}\right.`).
  - Only one empty (`\genfrac{}{)}…`, `\genfrac{(}{}…`): `InvalidDelimiter` at the first of the two arguments (8).
  - A token that is not a delimiter: `InvalidDelimiter` at that token (`\genfrac{x}{y}{}{}{a}{b}` → 9). A braced
    argument holding more than one token: `InvalidDelimiter` at its `{` (`\genfrac{((}{)}{}{}{a}{b}` → 8).
- **t and s** are each a braced argument read as text, or one token without braces, as TeX reads an undelimited
  argument (spaces before it skipped; the next argument starts right after it: `\genfrac{}{}{}12{b}` is
  `\genfrac{}{}{}{1}{2}{b}`). Errors in an unbraced t or s are at that token.
- **t**: Empty or only spaces: the normal rule. A dimension as in A, with optional spaces around it (`{ 0 pt }`):
  all-zero digits give no rule; other values: D. Anything else: `MisplacedToken` at the character after the `{`
  (`{abc}`, `{1mu}`, `{.}` → 13). One token is never a dimension (it has no unit): an unbraced t is `MisplacedToken`
  at that token (`\genfrac{}{}0{}{a}{b}`, `\genfrac{}{}x{}{a}{b}`, `\genfrac{}{}\relax{}{a}{b}` → 12).
- **s**: with optional spaces: empty gives the current style (as `\frac`); `0` display, `1` text, `2` script and `3`
  scriptscript style for the whole fraction, braced or not (`\genfrac{}{}{}1{a}{b}` is `\genfrac{}{}{}{1}{a}{b}`).
  Anything else: `MisplacedToken` at the character after the `{` (`{4}` → 15), or at the unbraced token
  (`\genfrac{}{}{}4{a}{b}`, `\genfrac{}{}{}\alpha{a}{b}` → 14).
  - Display and text style follow the rules of `\dfrac` and `\tfrac` (exact where they are exact, including the
    display-math exceptions for fractions inside fractions), script and scriptscript style those of `\scriptstyle` and
    `\scriptscriptstyle` before a fraction; where these need approximation, D.
  - Examples (prototype): inline `\genfrac{}{}{}{1}{a}{b}` is `\frac{a}{b}`; display `\genfrac{}{}{}{0}{a}{b}` is
    `\frac{a}{b}` and `\genfrac{}{}{}{1}{a}{b}` is `\tfrac{a}{b}`; `\genfrac{(}{)}{0pt}{1}{a}{b}` display is
    `\tbinom{a}{b}`; `x^{\genfrac{}{}{}{2}{a}{b}}` is `x^{\frac{a}{b}}`; display
    `\frac{1}{\genfrac{}{}{}{0}{a}{b}}` is `\frac{1}{\dfrac{a}{b}}`.
- **N and D**: arguments read as those of `\frac`.
- The result is the OMML of `\frac` (with `m:fPr` `m:type` `noBar` when t is zero), in the style of s, between the
  delimiters. `\genfrac(){0pt}{}{a}{b}` and `\genfrac{(}{)}{0pt}{}{a}{b}` are `\binom{a}{b}`;
  `\genfrac{(}{)}{}{}{a}{b}` is `\left(\frac{a}{b}\right)`; `\genfrac{}{}{}{}{a}{b}` is `\frac{a}{b}`.
- A missing argument (the end of the input): `MissingArgument` with detail `\genfrac` at the input's length
  (`\genfrac` → 8; `\genfrac{}{}{}` → 14; `\genfrac{}{}{}1` → 15; `\genfrac{}{}{}{}{a}` → 19).

#### C. `\root d\of r`

- d: the tokens after `\root` up to the first `\of` at the same brace level, as TeX reads a delimited argument; read
  as the degree of `\sqrt[…]` (scriptscript style; `\leftroot` and `\uproot` with the approximation of the
  reference; a fraction command in it divides it, A).
- r: the next argument, read as the argument of `\sqrt`. Scripts after it attach to the root as after
  `\sqrt[d]{r}`.
- The result is the same OMML as `\sqrt[d]{r}`: `\root 3\of x`, `\root {3}\of x` → `\sqrt[3]{x}`;
  `\root n+1\of x^2` → `\sqrt[n+1]{x}^2`; `\root\of x` → `\sqrt[]{x}`; `\root a\over b\of x` →
  `\sqrt[\frac{a}{b}]{x}`; `\root \leftroot{2}3\of x` → as `\sqrt[\leftroot{2}3]{x}` (strict: `UnsupportedCommand`
  `\leftroot` at 6).
- No `\of` at that level before the end of the enclosing group or the equation (`\root 3 x`, `{\root 3} \of x`):
  `MissingArgument` with detail `\root` at the `\root` (0, 1). No argument after `\of` (`\root 3\of`):
  `MissingArgument` `\root` at the input's length (10).
- `\of` outside `\root` is unsupported, as on main (`UnsupportedCommand` `\of`).

#### D. Strict and approximate conversion

- A rule thickness other than zero (`\above`, `\abovewithdelims`, the t of `\genfrac`): strict conversion rejects it
  (`UnsupportedCommand`, detail the command, at the command: `a\above 1pt b` → 1, `\genfrac{}{}{2pt}{}{a}{b}` → 0).
  Approximate conversion draws the normal rule and lists each command once, in the dialog as:
  `\above…` → `\over`; `\abovewithdelims…` → `\overwithdelims…`; `\genfrac{…}{…}{…}{…}{a}{b}` →
  `\genfrac{…}{…}{}{…}{a}{b}` (kind `Replacement`, the texts exactly as here, `…` being U+2026).
- A style of `\genfrac` that needs approximation: strict conversion rejects it with `UnsupportedCommand` `\genfrac`
  at the `\genfrac`; approximate conversion lists `\genfrac` with the kind that the style switch of s
  (`\displaystyle`, `\textstyle`, `\scriptstyle` or `\scriptscriptstyle` for `0` to `3`) gets before a fraction in the
  same place, not the `\dfrac` → `\frac` entry that inline `\dfrac` gets (prototype: inline `{0}` and
  `{(}{)}{0pt}{0}` → `StyleNotApplied`, as inline `{\displaystyle\frac{a}{b}}`; `{2}`, `{3}` inline and display, and
  `{0}` or `{1}` in a superscript → `StyleSizeOnly`, as `{\scriptstyle\frac{a}{b}}`, `x^{\displaystyle\frac{a}{b}}` and
  `x^{\textstyle\frac{a}{b}}`). Its `Original` is `\genfrac` and its `Replacement` is empty.
- Both in one `\genfrac` (`\genfrac{}{}{2pt}{0}{a}{b}` inline) give both entries.
- Order with other errors: in strict conversion a nonzero thickness is reported where it is read, before any error
  later in the input (`\genfrac{}{}{2pt}{}{a}{b}\over c\over d` → `UnsupportedCommand` `\genfrac` at 0;
  `a\above 1pt b\over c` → `UnsupportedCommand` `\above` at 1). A style of `\genfrac` that needs approximation is
  reported at the end of the parse, as for `\displaystyle`, so an error anywhere in the input comes first
  (`\genfrac{}{}{}{0}{a}{b}\over c\over d` → `MisplacedToken` at 30). Approximate conversion reports the error
  (`MisplacedToken` at 32, 13 and 30 for these three inputs).

#### E. Read-back (writer)

- An `m:f` of type `noBar` that is not the only content of an `m:d` is written
  `\genfrac{}{}{0pt}{s}{N}{D}`, with s `0`, `1` or empty where the writer writes `\dbinom`, `\tbinom` or `\binom` for
  the same fraction between parentheses today (main refuses it with `m:f`). Examples: `\genfrac{}{}{0pt}{}{a}{b}`,
  `a\atop b` → `\genfrac{}{}{0pt}{}{a}{b}`; display `\genfrac{}{}{0pt}{1}{a}{b}` → `\genfrac{}{}{0pt}{1}{a}{b}`;
  display `\genfrac{}{}{0pt}{0}{a}{b}` → `\genfrac{}{}{0pt}{}{a}{b}`; `\left[\genfrac{}{}{0pt}{}{a}{b}c\right]` →
  itself.
- An `m:d` whose only entry holds nothing but one `noBar` `m:f`: with `(` and `)` (or no `m:begChr`/`m:endChr`) it is
  `\binom`, `\dbinom` or `\tbinom` as on main; with other characters it is `\genfrac{l}{r}{0pt}{s}{N}{D}` (main refuses
  it with `m:dPr`), l and r spelled as the writer spells `\left` and `\right` delimiters, with `.` for an empty
  character: `n\brack k` → `\genfrac{[}{]}{0pt}{}{n}{k}`; `n\brace k` → `\genfrac{\{}{\}}{0pt}{}{n}{k}`;
  `\genfrac\langle\rangle{0pt}{}{a}{b}` → `\genfrac{\langle}{\rangle}{0pt}{}{a}{b}`; `\genfrac{.}{.}{0pt}{}{a}{b}`
  and `\genfrac{[}{.}{0pt}{}{a}{b}` → themselves.
- Colours as for other fractions: `\textcolor{red}{a\atop b}` →
  `\color[HTML]{FF0000}\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}`.
- Unchanged: a fraction with a rule between delimiters is `\left…\frac…\right` (`\genfrac{(}{)}{}{}{a}{b}` →
  `\left(\frac{a}{b}\right)`); an `m:f` of type `lin` is refused (`m:fPr`) as on main. The writer never writes the
  nine commands or `\root`: `a\over b` → `\frac{a}{b}`, `\root 3\of x` → `\sqrt[3]{x}`.

#### F. The editor

- The completion list gains `above`, `abovewithdelims`, `atop`, `atopwithdelims`, `brace`, `brack`, `choose`,
  `genfrac`, `over`, `overwithdelims`, `root` (11 names; `of` is not a name on its own).
- Suggestions and corrections for unknown commands: see the table below (from `probes/suggestions.ps1`, every
  variant one edit away from the new names and `of`, main against the prototype).

  The rules that choose suggestions and corrections do not change; the new names join the names they choose from.
  Of the 9397 variants, 9131 change (`probes/result-suggestions-diff.txt`, the full list): 9041 that had no
  suggestion get one, 2565 get a correction where they had none, 22 lose their correction because a new name is now
  as close, 3 lose one of their three suggestions to a new name, and `\brace`, `\brack` and `\choose` (each one edit
  from another new name) now convert. A correction is offered only where the corrected equation converts, as on main:
  `$\over$` converts (`\frac{}{}`), `$\above$`, `$\genfrac$`, `$\root$` and `$\overwithdelims$` do not. `of` is no
  name: its variants (`\Of`, `\ofx`) change nothing. Examples (equation `$\<variant>$`, suggestions in order,
  correction; main → this task):

  | Variant | Suggestions | Correction |
  |---|---|---|
  | `\ovver`, `\Over` | none → `\over` | none → `$\over$` |
  | `\atpo` / `\chose` | none → `\atop` / `\choose` | none → `$\atop$` / `$\choose$` |
  | `\Aabove` / `\genfarc` / `\rooot` / `\overwithdelim` | none → `\above` / `\genfrac` / `\root` / `\overwithdelims` | none |
  | `\brac` | `\frac` → `\frac \brace \brack` | none |
  | `\frace` | `\frac` → `\brace \frac` | none |
  | `\Abrace` | `\lbrace \rbrace` → `\lbrace \rbrace \brace` | none |
  | `\brave` | `\Grave \breve \grave` → `\Grave \brace \breve` | none |
  | `\overt` | `\lvert \rvert \vert` → `\lvert \rvert \over` | none |
  | `\top` | `\to` → `\atop \to` | `$\to$` → none |
  | `\lbrack` | `\lbrace` → `\lbrace \brack` | `$\lbrace$` → none |
  | `\rhot` | `\rho` → `\root \rho` | `$\rho$` → none |
  | `\ovee` | `\vee` → `\over \vee` | `$\vee$` → none |
  | `\brace` | `\lbrace \rbrace` (an error) → converts | none |
  | `\Of`, `\ofx` | none | none |

- Find and replace in structure mode reads the new commands as items (`probes/result-find-proto.txt`):
  - A fraction command with its delimiters and dimension is one item between the numerator's and the denominator's
    items, which stay items of the sequence: in `a\over b`, `b` is found at 7 and replacing it with `c` gives
    `a\over c`; `\over` is found at 1; `a\over b` is found as a whole. A replacement that would add a second command
    to the level is skipped (`{a\over b}+c`, `b` → `c\over d`: skipped).
  - `\genfrac`: the delimiter, thickness and style arguments are fixed text; N and D are arguments like those of
    `\frac` (`\genfrac[]{0pt}{}{a}{b}`, `b` → `cd` gives `\genfrac[]{0pt}{}{a}{cd}`).
  - `\root`: the degree is a body whose replacement gets no braces (`\root 3\of x`, `3` → `n+1` gives
    `\root n+1\of x`; `\root3\of x`, `3` → `n` gives `\root n\of x`; `\root {3}\of x` keeps its braces:
    `\root {n+1}\of x`); the radicand is an argument (`x` → `yz` gives `\root 3\of {yz}`).

#### G. Time

- An input none of whose text (after macro expansion, the text the parser reads) holds one of the nine names as a
  control word is parsed as on main, with no extra reading (the timing of such inputs does not change,
  `result-timing-*.txt`).
- Finding the command uses the parser's reading of items (section 4, Design rules), with each sequence read at most once
  more: `probes/timing.ps1` "deep 200, infix at bottom" (200 nested groups of 80 characters, `a\over b` in the
  innermost) converts in 0.66 s with the prototype (main, without the command: 0.32 s); without reuse it took 20 s.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` only (and its tests, the LaTeX reference, one Word check script).
- `Parsing/LatexParser.cs`: the dispatch of `genfrac`, `root` and the nine names (the nine as a handler are
  `MisplacedToken`, since a sequence handles them); in the sequence reader, finding a fraction command at the level of
  the sequences of A and building the fraction; the approximation texts of D.
- `Parsing/LatexParser.Constructs.cs`: `\genfrac`, `\root`, and the fraction built from a command, sharing the code
  of `Fraction` (`\frac`, `\dfrac`, `\binom` …) for the parts' style and size.
- `Parsing/LatexParser.Delimiters.cs`, `Parsing/LatexParser.Environments.cs`: their entries and cells are sequences of A.
- `Parsing/LatexParser.Styles.cs`: a `\genfrac` style scope is a fraction scope like `\dfrac`'s in `FinishStyle`.
- `Writing/OmmlLatexWriter.Structures.cs` (`Fraction`) and `Writing/OmmlLatexWriter.Layout.cs` (`Delimiters`): E.
- `tools/word-checks/Test-EditorReadBack.ps1`: rows of W1 (section 7), header count "R1-R133".
- Tests: conversion and errors in new files in `CorrectEqn.Core.Tests/Conversion/`, the writer in new files in
  `CorrectEqn.Core.Tests/Writing/` (names free); structure find added to the existing
  `CorrectEqn.Core.Tests/Editor/LatexFindTests.cs`, suggestions to the existing
  `CorrectEqn.Core.Tests/Conversion/LatexSuggestionsTests.cs` / `EquationCorrectionTests.cs`;
  `CorrectEqn.Core.Tests/Editor/LatexCompletionTests.cs` V1 count (section 4).
- `docs/LATEX-REFERENCE.md` and `docs/LATEX-REFERENCE.ja.md` (the texts below; README and user guide unchanged):
  1. Supported table, row "Fractions" / 「分数」: replace the cell with
     - EN: `` `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom \genfrac`; between numerator and denominator `\over \atop \above \overwithdelims \atopwithdelims \abovewithdelims \choose \brace \brack` ``
     - JA: `` `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom \genfrac`、分子と分母の間に書く `\over \atop \above \overwithdelims \atopwithdelims \abovewithdelims \choose \brace \brack` ``
  2. Row "Roots" / 「根号」: replace the cell with
     - EN: `` `\sqrt{x}`, `\sqrt[n]{x}`, `\root n\of x` (`\leftroot` and `\uproot` in the degree need approximate conversion) ``
     - JA: `` `\sqrt{x}`、`\sqrt[n]{x}`、`\root n\of x`（次数の中の `\leftroot`・`\uproot` は近似変換が必要です） ``
  3. A new paragraph right after "`\sfrac` and `\nicefrac` produce skewed fractions." / 「`\sfrac` と `\nicefrac` は斜めの分数になります。」:
     - EN: "`\over`, `\atop`, `\choose` and the other commands written between numerator and denominator divide the
       group they stand in, as in LaTeX: everything before the command in the same braces, `\left … \right` part
       (between `\left`, `\middle` and `\right`), environment cell or equation is the numerator, and everything after
       it the denominator. `a+b\over c` is the fraction of `a+b` and `c`; write `a+{b\over c}` for `a+\frac{b}{c}`.
       Only one such command can stand in one group, and a `\color` before it in the same group gives an error,
       because in LaTeX it would also colour the rule and the denominator. In `\genfrac{l}{r}{t}{s}{a}{b}`, the
       delimiters l and r are both empty or both given (`.` for none), the rule thickness t is empty (normal rule)
       or `0pt` (no rule), and the style s is empty or 0 to 3 (display, text, script, scriptscript); `\above` and
       `\abovewithdelims` take the thickness after the command (`a\above 0pt b`)."
     - JA: 「`\over`・`\atop`・`\choose` など分子と分母の間に書くコマンドは、LaTeX と同じく、そのコマンドを含むまとまりを分けます。同じ波括弧、`\left … \right` の区間（`\left`・`\middle`・`\right` の間）、環境のセル、または数式全体のうち、コマンドより前が分子、後が分母になります。`a+b\over c` は `a+b` と `c` の分数です。`a+\frac{b}{c}` にするには `a+{b\over c}` と書きます。一つのまとまりにはこうしたコマンドを一つしか書けません。また、同じまとまりでコマンドより前に `\color` を書くとエラーになります。LaTeX ではその色が分数の線と分母にもつくためです。`\genfrac{l}{r}{t}{s}{a}{b}` の区切り記号 l と r は、両方とも空にするか両方とも指定します（なしは `.`）。線の太さ t は空（通常の線）か `0pt`（線なし）、スタイル s は空か 0〜3（ディスプレイ・テキスト・スクリプト・スクリプトスクリプト）です。`\above` と `\abovewithdelims` は、コマンドの後に太さを書きます（`a\above 0pt b`）。」
  4. A new paragraph right after the paragraph "`\dfrac` / `\dbinom` / `\cfrac` select display style …" /
     「`\dfrac` / `\dbinom` / `\cfrac` は分数全体を…」:
     - EN: "The style argument s of `\genfrac{l}{r}{t}{s}{a}{b}` sets the style of the whole fraction: 0 works as
       `\dfrac`, 1 as `\tfrac`, and 2 and 3 as `\scriptstyle` and `\scriptscriptstyle` before the fraction. It is
       exact or approximated in the same cases as these commands."
     - JA: 「`\genfrac{l}{r}{t}{s}{a}{b}` のスタイルの引数 s は分数全体のスタイルを決めます。0 は `\dfrac`、1 は `\tfrac`、2 と 3 は分数の前の `\scriptstyle`・`\scriptscriptstyle` と同じように働きます。そのまま変換できる場合と近似になる場合も、これらのコマンドと同じです。」
  5. Approximate conversion, right after the paragraph "Options of `\sfrac[instance]{a}[separator]{b}` …" / 「`\sfrac[instance]{a}[separator]{b}`、… のオプションは…」, a new paragraph:
     - EN: "A rule thickness other than zero in `\genfrac`, `\above` or `\abovewithdelims` is rejected in strict
       conversion. Word draws a fraction rule in one thickness only, so approximate conversion draws the normal rule
       and lists each command once: `\genfrac{…}{…}{…}{…}{a}{b}` → `\genfrac{…}{…}{}{…}{a}{b}`, `\above…` → `\over`,
       `\abovewithdelims…` → `\overwithdelims…`."
     - JA: 「`\genfrac`・`\above`・`\abovewithdelims` の 0 以外の線の太さは、通常の変換ではエラーになります。Word の分数の線の太さは一つだけなので、近似変換では通常の線で描き、コマンドごとに 1 回表示します（`\genfrac{…}{…}{…}{…}{a}{b}` → `\genfrac{…}{…}{}{…}{a}{b}`、`\above…` → `\over`、`\abovewithdelims…` → `\overwithdelims…`）。」
  6. In the paragraph "`\leftroot{n}` and `\uproot{n}` in the degree of `\sqrt[…]` …" / 「`\sqrt[…]` の次数の中の `\leftroot{n}`・`\uproot{n}` は…」,
     replace "the degree of `\sqrt[…]`" with "the degree of `\sqrt[…]` or `\root … \of`" / 「`\sqrt[…]` の次数」を
     「`\sqrt[…]` や `\root … \of` の次数」に。

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change. net472, C# as now. Only inputs holding
  `\genfrac`, `\root` or one of the nine names as a control word convert differently (they were errors), and only
  equations holding an `m:f` of type `noBar` outside parentheses read back differently (they were refused).
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3, and in the named files anything the change does not need. Also
  untouched: `LatexSymbols` tables, `LatexApproximations.Entries` (the approximations of D are the parser's own, as
  `\overbracket`'s options), the add-in, the probes and results under `.agents/tasks/`, past specs,
  `docs/WORD-BEHAVIOR.md`, `README*`, `docs/USAGE*`.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`: no list patterns.
  - Write U+2026 in code as `\u2026`, as the parser's approximation texts do.
  - The pre-commit check for local paths (`.githooks/check-local-paths.sh`) reports a letter, a colon and a backslash
    as a drive path (the input `x:` followed by `\over`), and a doubled backslash followed by a name, a single
    backslash and another name as a network path (a regular C# string holding `\overwithdelims` and then `\u2026`, or
    `\over` and then `\scriptstyle`). Write LaTeX in C# as verbatim strings (`@"a\over\scriptstyle b"`), join an
    approximation text from parts (`@"\overwithdelims" + "\u2026"`), and keep a space between a colon and a command in
    test inputs (`x: \over y`). Never add entries to `.githooks/local-path-allowlist`.
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1` ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
    that needs to know where an item ends asks the parser (a throwaway `LatexParser` on the same source) instead of
    keeping its own table; token rules live in `LatexLexer`." Whether a fraction command stands at a sequence's level
    is decided by reading the sequence's items with the parser's handlers (a throwaway `LatexParser`, as
    `FunctionBracketEnd` does), not by counting braces or other tokens: `\ab(a\over b)` and `\xrightarrow[a\over b]{c}`
    depend on it. A text search for the nine names may only decide that no reading is needed (G).
  - "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes." The new handlers call the recorder
    as F says; the throwaway parser gets no recorder.
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". All changes
    are in Core.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." W1 and W2 check the read-back from Word.
  - From "User documentation": describe the current behaviour for users; "Keep one feature per paragraph; start a new
    paragraph rather than appending to an existing one."; the English and Japanese versions describe the same
    behaviour; no release-note wording.
- **Existing tests whose expectations change:** `LatexCompletionTests.OffersStrictNamesInOrdinalOrder` (V1): 627 →
  638 commands. The full Core suite against the prototype (`probes/prototype.diff.txt`): 7044 of 7045 passed, this one
  failed; all other tests pass unchanged. `Compare-ConversionOutputs.ps1 -Readers`, main against the prototype: 6021
  inputs, 54189 cases, 0 differ.

## 5. Non-goals

- `\substack`, `subarray`, `\mspace` (the rest of task 2 of the amsmath sweep).
- A rule of a given thickness (Word has one), and the styles Word cannot reproduce (D).
- Reading a colour before a fraction command in the same group (refused, A), and a fraction rule coloured unlike its
  parts.
- Writing the nine commands or `\root` in read-back LaTeX; reading back an `m:f` of type `lin`.
- TeX dimensions other than A's (`true`, `mu`, registers such as `\fontdimen`), `\relax` after a dimension.
- `\of` on its own, `\above` and the others in text (`\text{…}`) or in the math of an equation number.
- Refactoring the sequence reader or the fraction code beyond what the change needs.

**Later note (2027-01-02)**: The item "`\substack`, `subarray`, `\mspace` (the rest of task 2 of the amsmath sweep)." was resolved in task 20270102-amsmath-stacks.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private / internal types and methods; where the new code lives within the files of 3.3.
- How a sequence learns that it holds a fraction command (within the Design rules and G), and how the result of
  reading a sequence's items is reused for its nested sequences.
- The test classes and their names.

## 7. Acceptance criteria

Expected values come from the prototype (`probes/result-core-proto.txt`, `result-core2-proto.txt`,
`result-style-proto.txt`, `result-extra-proto.txt`, `result-writer-proto.txt`, `result-find-proto.txt`,
`result-timing-proto.txt`, `result-suggestions-diff.txt`; for the decisions of section 9: `result-q-proto.txt`,
`result-macros-proto.txt`, `result-find2-proto.txt`) and, for main, the matching `result-*-main.txt`. Strict inline
conversion unless stated; "display" marks display math. "A ≡ B": A and B give the same `m:oMath` (`XNode.DeepEquals`)
in strict conversion and in approximate conversion (where the strict conversion of both fails, in approximate
conversion only, as stated). Pairs and rows marked † are not in the result files: they come from the spec reviews'
runs of `probes/core-equiv.ps1` with the prototype (`probes/prototype.diff.txt` applied to main, 2027-01-02), where
each pair gave the same `m:oMath` in both modes and each error or approximation row gave the values stated.

**C1 — fraction commands (theory): each input ≡ the spelling after it:**

| Group | Pairs |
|---|---|
| Commands | `a\over b` ≡ `\frac{a}{b}` (inline and display); `1\over 2` ≡ `\frac{1}{2}`; `a\atop b` ≡ `\genfrac{}{}{0pt}{}{a}{b}`; `n\choose k` ≡ `\binom{n}{k}`; `n\brack k` ≡ `\genfrac{[}{]}{0pt}{}{n}{k}`; `n\brace k` ≡ `\genfrac{\{}{\}}{0pt}{}{n}{k}`; `a\overwithdelims() b` ≡ `\left(\frac{a}{b}\right)`; `a\overwithdelims\{\} b` ≡ `\left\{\frac{a}{b}\right\}`; `a\atopwithdelims[] b` ≡ `\genfrac{[}{]}{0pt}{}{a}{b}`; `a\atopwithdelims.. b` ≡ `\genfrac{.}{.}{0pt}{}{a}{b}`; `a\abovewithdelims() 0pt b` ≡ `\binom{a}{b}` |
| Zero thickness | `a\above 0pt b`, `a\above -0pt b`, `a\above 0PT b`, `a\above 0,0pt b` ≡ `\genfrac{}{}{0pt}{}{a}{b}` |
| Groups | `x{a\over b}y` ≡ `x{\frac{a}{b}}y`; `{a+b\over c}` ≡ `{\frac{a+b}{c}}`; `{n\choose k}` ≡ `{\binom{n}{k}}`; `{a\over b}+{c\atop d}` ≡ `{\frac{a}{b}}+{\genfrac{}{}{0pt}{}{c}{d}}`; `{a\over b}\over c` ≡ `\frac{\frac{a}{b}}{c}`; `\frac{a\over b}{c}` ≡ `\frac{\frac{a}{b}}{c}` |
| Arguments | `\sqrt{a\over b}` ≡ `\sqrt{\frac{a}{b}}`; `\sqrt[a\over b]{c}` ≡ `\sqrt[\frac{a}{b}]{c}`; `x^{a\over b}` ≡ `x^{\frac{a}{b}}`; `\xrightarrow[a\over b]{c}` ≡ `\xrightarrow[\frac{a}{b}]{c}`; † `\xleftarrow[a\over b]{c}` ≡ `\xleftarrow[\frac{a}{b}]{c}`; `\xrightarrow{a\over b}` ≡ `\xrightarrow{\frac{a}{b}}`; `\overset{a\over b}{x}` ≡ `\overset{\frac{a}{b}}{x}`; `\underset{a\over b}{x}` ≡ `\underset{\frac{a}{b}}{x}`; `\overbrace{a\over b}^{c\over d}` ≡ `\overbrace{\frac{a}{b}}^{\frac{c}{d}}`; `\sum_{i\over j} x` ≡ `\sum_{\frac{i}{j}} x`; `\lim_{a\over b}` ≡ `\lim_{\frac{a}{b}}`; `\prescript{a\over b}{c}{x}` ≡ `\prescript{\frac{a}{b}}{c}{x}`; `\boxed{a\over b}` ≡ `\boxed{\frac{a}{b}}`; `\mathrm{a\over b}` ≡ `\mathrm{\frac{a}{b}}`; `\ensuremath{a\over b}` ≡ `\ensuremath{\frac{a}{b}}`; `\root a\over b\of x` ≡ `\sqrt[\frac{a}{b}]{x}` |
| Delimiters | `\left(a\over b\right)` ≡ `\left(\frac{a}{b}\right)`; `\left(a\over b\middle| c\over d\right)` ≡ `\left(\frac{a}{b}\middle|\frac{c}{d}\right)`; `\left.a\over b\right|` ≡ `\left.\frac{a}{b}\right|`; `\ab(a\over b)` ≡ `\ab(\frac{a}{b})`; `\left(\right.a\over b` ≡ `\frac{\left(\right.a}{b}`; `\sin(a\over b)` ≡ `\frac{\sin(a}{b)}` |
| Cells | `\begin{matrix}a\over b&c\\d&e\atop f\end{matrix}` ≡ `\begin{matrix}\frac{a}{b}&c\\d&\genfrac{}{}{0pt}{}{e}{f}\end{matrix}`; `\begin{cases}a\over b&x\\c\end{cases}` ≡ `\begin{cases}\frac{a}{b}&x\\c\end{cases}`; `\begin{cases}a&b\over c\end{cases}` ≡ `\begin{cases}a&\frac{b}{c}\end{cases}`; `\begin{array}{cc}a\over b&c\end{array}` ≡ `\begin{array}{cc}\frac{a}{b}&c\end{array}`; `\begin{aligned}a\over b&=c\over d\end{aligned}` ≡ `\begin{aligned}\frac{a}{b}&\frac{=c}{d}\end{aligned}`; `\begin{aligned}a&=b\over c\end{aligned}` ≡ `\begin{aligned}a&\frac{=b}{c}\end{aligned}`; `\begin{gathered}a\over b\\c\end{gathered}` ≡ `\begin{gathered}\frac{a}{b}\\c\end{gathered}`; display: `\begin{gather}a\over b\\c\end{gather}`, `\begin{align}a\over b&=c\end{align}`, `\begin{split}a\over b&=c\end{split}`, `\begin{equation}a\over b\end{equation}` ≡ the same with `\frac{a}{b}` in place of `a\over b`; `\begin{smallmatrix}a\over b\end{smallmatrix}` ≡ `\begin{smallmatrix}\frac{a}{b}\end{smallmatrix}` in approximate conversion (strict: both `UnsupportedEnvironment` at 0, `smallmatrix`) |
| Contents | `\over b` ≡ `\frac{}{b}`; `a\over` ≡ `\frac{a}{}`; `{}\over{}` ≡ `\frac{}{}`; `\sin x\over y` ≡ `\frac{\sin x}{y}`; `\sum_i a\over b` ≡ `\frac{\sum_i a}{b}`; `\operatorname{f}a\over b` ≡ `\frac{\operatorname{f}a}{b}`; `\overline{x}\over y` ≡ `\frac{\overline{x}}{y}` |
| Boundaries † | `a\over -b` ≡ `\frac{a}{-b}`; `a-\over b` ≡ `\frac{a-}{b}`; `a=\over b` ≡ `\frac{a=}{b}`; `a\over =b` ≡ `\frac{a}{=b}`; `x: \over y` ≡ `\frac{x:}{y}`; `12\over 34` ≡ `\frac{12}{34}`; `1.\over 5` ≡ `\frac{1.}{5}`; `a'\over b` ≡ `\frac{a'}{b}`; `a\over^2 b` ≡ `\frac{a}{^2 b}`; `a\,\over b` ≡ `\frac{a\,}{b}`; `\sin\over x` ≡ `\frac{\sin}{x}` (inline and display); `\sin(x)\over y` ≡ `\frac{\sin(x)}{y}`; `a\over\sin(x)` ≡ `\frac{a}{\sin(x)}`; display: `\sum_i\over b` ≡ `\frac{\sum_i}{b}`, `a\over\sum_i b` ≡ `\frac{a}{\sum_i b}` |
| Style and colour | `{\displaystyle a\over b}` ≡ `{\frac{\displaystyle a}{b}}`; `\scriptstyle a\over b` ≡ `\frac{\scriptstyle a}{b}`; `a\over\scriptstyle b` ≡ `\frac{a}{\scriptstyle b}`; `{a\over\color{red}b c}` ≡ `{\frac{a}{\color{red}bc}}`; `\color{red}{a\over b}` ≡ `\color{red}{\frac{a}{b}}`; `\textcolor{red}{a\over b}` ≡ `\textcolor{red}{\frac{a}{b}}`; `\textcolor{red}{a\atop b}` ≡ `\textcolor{red}{\genfrac{}{}{0pt}{}{a}{b}}`; `\textcolor{red}{n\brack k}` ≡ `\textcolor{red}{\genfrac{[}{]}{0pt}{}{n}{k}}` |
| Numbers, display | `a\over b\tag{1}` ≡ `\frac{a}{b}\tag{1}`; `\tag{1}a\over b` ≡ `\tag{1}\frac{a}{b}`; `\label{x}a\over b` ≡ `\label{x}\frac{a}{b}`; `a\over b\label{x}` ≡ `\frac{a}{b}\label{x}`; `\label{a}\tag{1}a\over b` ≡ `\label{a}\tag{1}\frac{a}{b}`; `a\over b\notag` ≡ `\frac{a}{b}\notag`; † `a\over b\nonumber` ≡ `\frac{a}{b}\nonumber` |
| Macros (definitions `\newcommand{\half}{1\over 2}\newcommand{\ov}{\over}`) | `x+\half` ≡ `\frac{x+1}{2}`; `x+{\half}` ≡ `x+{\frac{1}{2}}`; `{\half}\over 3` ≡ `\frac{\frac{1}{2}}{3}`; `a\ov b` ≡ `\frac{a}{b}` |
| Text | `\text{a \over b}` gives what main gives (read back as `\text{a \textbackslash{}over b}`) |

**C2 — `\genfrac` (theory): each input ≡ the spelling after it:** `\genfrac{}{}{}{}{a}{b}` ≡ `\frac{a}{b}`;
`\genfrac(){0pt}{}{a}{b}` and `\genfrac{(}{)}{0pt}{}{a}{b}` ≡ `\binom{a}{b}`; `\genfrac{(}{)}{}{}{a}{b}` ≡
`\left(\frac{a}{b}\right)`; `\genfrac{.}{.}{}{}{a}{b}` ≡ `\left.\frac{a}{b}\right.`;
`\genfrac{\langle}{\rangle}{}{}{a}{b}` and `\genfrac\langle\rangle{}{}{a}{b}` ≡ `\left\langle\frac{a}{b}\right\rangle`;
`\genfrac{}{}{0.0mm}{}{a}{b}` and `\genfrac{}{}{ 0 pt }{ }{a}{b}` ≡ `\genfrac{}{}{0pt}{}{a}{b}`;
† `\genfrac{}{}{+0pt}{}{a}{b}` and † `a\above 0 pt b` ≡ `\genfrac{}{}{0pt}{}{a}{b}`; † `\genfrac{}{}{ }{}{a}{b}` ≡
`\frac{a}{b}`; † display `\genfrac{}{}{}{ 1 }{a}{b}` ≡ `\tfrac{a}{b}`;
`\genfrac{}{}{}{1}{a}{b}` ≡ `\tfrac{a}{b}` (inline and display); display `\genfrac{}{}{}{0}{a}{b}` ≡ `\dfrac{a}{b}`;
display `\genfrac{(}{)}{0pt}{1}{a}{b}` ≡ `\tbinom{a}{b}`; `x^{\genfrac{}{}{}{2}{a}{b}}` ≡ `x^{\frac{a}{b}}`; display
`\frac{1}{\genfrac{}{}{}{0}{a}{b}}` ≡ `\frac{1}{\dfrac{a}{b}}`; display `\genfrac{}{}{0pt}{1}{a}{b}` ≡
`{\textstyle\genfrac{}{}{0pt}{}{a}{b}}`; display `\genfrac{[}{]}{0pt}{1}{a}{b}` ≡
`\left[{\textstyle\genfrac{}{}{0pt}{}{a}{b}}\right]`; in approximate conversion, `\genfrac{}{}{}{0}{a}{b}` ≡
`\dfrac{a}{b}`, `\genfrac{(}{)}{0pt}{0}{a}{b}` ≡ `\dbinom{a}{b}`, `\genfrac{}{}{}{2}{a}{b}` ≡
`{\scriptstyle\frac{a}{b}}` and `\genfrac{}{}{}{3}{a}{b}` ≡ `{\scriptscriptstyle\frac{a}{b}}` (inline and display),
`x^{\genfrac{}{}{}{0}{a}{b}}` ≡ `x^{\dfrac{a}{b}}`, `\genfrac{}{}{2pt}{}{a}{b}` ≡ `\frac{a}{b}`.
Unbraced t and s: `\genfrac{}{}{}1{a}{b}` ≡ `\genfrac{}{}{}{1}{a}{b}` (inline), and ≡ `\tfrac{a}{b}` (display); display
`\genfrac(){0pt}1{a}{b}` ≡ `\tbinom{a}{b}`; display `\genfrac{}{}{0pt}0{a}{b}` ≡ `\genfrac{}{}{0pt}{0}{a}{b}`; display
`\genfrac{}{}{}12{b}` ≡ `\genfrac{}{}{}{1}{2}{b}`; in approximate conversion `\genfrac{}{}{} 2{a}{b}` ≡
`\genfrac{}{}{}{2}{a}{b}`.

**C3 — `\root` (theory): each input ≡ the spelling after it:** `\root 3\of x` and `\root {3}\of x` ≡ `\sqrt[3]{x}`;
`\root 3\of {x+1}` ≡ `\sqrt[3]{x+1}`; `\root n+1\of x^2` ≡ `\sqrt[n+1]{x}^2`; `\root\of x` ≡ `\sqrt[]{x}`; in
approximate conversion, `\root \leftroot{2}3\of x` ≡ `\sqrt[\leftroot{2}3]{x}` with the same approximation list.

**C4 — errors (theory; the same kind, position and detail in strict and approximate conversion):**

| Input | Kind | Position | Detail |
|---|---|---|---|
| `a\over b\over c` / `{a\over b\over c}` / `x\over y\over z` | `MisplacedToken` | 8 / 9 / 8 | empty |
| `\color{red}a\over b` / `{a\color{red}b\over c}` | `MisplacedToken` | 0 / 2 | empty |
| `x^\over` / `\frac\over b` | `MisplacedToken` | 2 / 5 | empty |
| `\operatorname{a\over b}x` | `MisplacedToken` | 15 | empty |
| `\tag{$a\over b$}`, display | `MisplacedToken` | 7 | empty |
| `a\over b\\c` | `MisplacedToken` | 8 | empty |
| `a\above b` | `MissingArgument` | 8 | `\above` |
| `a\overwithdelims` / `a\overwithdelims(` / `a\overwithdelims x) b` | `InvalidDelimiter` | 16 / 17 / 17 | empty |
| `\genfrac{}{)}{}{}{a}{b}` / `\genfrac{(}{}{}{}{a}{b}` / `\genfrac{((}{)}{}{}{a}{b}` | `InvalidDelimiter` | 8 | empty |
| `\genfrac{x}{y}{}{}{a}{b}` | `InvalidDelimiter` | 9 | empty |
| `\genfrac{}{}{abc}{}{a}{b}` / `\genfrac{}{}{1mu}{}{a}{b}` / `\genfrac{}{}{.}{}{a}{b}` | `MisplacedToken` | 13 | empty |
| `\genfrac{}{}{}{4}{a}{b}` | `MisplacedToken` | 15 | empty |
| `\genfrac{}{}0{}{a}{b}` / `\genfrac{}{}x{}{a}{b}` / `\genfrac{}{}\relax{}{a}{b}` | `MisplacedToken` | 12 | empty |
| `\genfrac{}{}{}4{a}{b}` / `\genfrac{}{}{}\alpha{a}{b}` | `MisplacedToken` | 14 | empty |
| `\genfrac` / `\genfrac{}{}{}` / `\genfrac{}{}{}1` / `\genfrac{}{}{}{}{a}` | `MissingArgument` | 8 / 14 / 15 / 19 | `\genfrac` |
| `\root 3 x` / `{\root 3} \of x` / `\root 3\of` | `MissingArgument` | 0 / 1 / 10 | `\root` |
| `a\above 0pt\relax b` | `UnsupportedCommand` | 11 | `\relax` |
| † `a\of b` (as on main) | `UnsupportedCommand` | 1 | `\of` |
| Macros as in C1: `\half\over 3` | `MisplacedToken` | 5 | empty |

Inputs with more than one error (3.2 D, order):

| Input | Strict | Approximate |
|---|---|---|
| `\genfrac{}{}{2pt}{}{a}{b}\over c\over d` | `UnsupportedCommand` at 0, `\genfrac` | `MisplacedToken` at 32 |
| `a\above 1pt b\over c` | `UnsupportedCommand` at 1, `\above` | `MisplacedToken` at 13 |
| `\genfrac{}{}{}{0}{a}{b}\over c\over d` | `MisplacedToken` at 30 | `MisplacedToken` at 30 |

**C5 — approximations (theory):** strict conversion fails with `UnsupportedCommand` (detail, position); approximate
conversion gives the list (`Original` → `Replacement`, kind), in this order, and the OMML of C1/C2 where named.

| Input | Strict | Approximate list |
|---|---|---|
| `a\above 1pt b`, `a\above1.5pt b`, `a\above.5em b`, `a\above 1,5pt b`, `a\above 1 pt b`, `a\above 1ptb` (each ≡ `\frac{a}{b}` in approximate conversion) | `\above`, 1 | `\above…` → `\over` (Replacement) |
| `a\abovewithdelims() 1pt b` (≡ `\left(\frac{a}{b}\right)`) | `\abovewithdelims`, 1 | `\abovewithdelims…` → `\overwithdelims…` (Replacement) |
| `\genfrac{}{}{2pt}{}{a}{b}` | `\genfrac`, 0 | `\genfrac{…}{…}{…}{…}{a}{b}` → `\genfrac{…}{…}{}{…}{a}{b}` (Replacement) |
| `\genfrac{}{}{}{0}{a}{b}`, `\genfrac{(}{)}{0pt}{0}{a}{b}`, `\genfrac{[}{]}{0pt}{0}{a}{b}` | `\genfrac`, 0 | `\genfrac` → empty (StyleNotApplied) |
| `\genfrac{}{}{}{2}{a}{b}`, `\genfrac{}{}{}{3}{a}{b}` (inline and display), `\genfrac{}{}{} 2{a}{b}` | `\genfrac`, 0 | `\genfrac` → empty (StyleSizeOnly) |
| `x^{\genfrac{}{}{}{0}{a}{b}}`, † `x^{\genfrac{}{}{}{1}{a}{b}}` (≡ `x^{\textstyle\frac{a}{b}}` in approximate conversion) | `\genfrac`, 3 | `\genfrac` → empty (StyleSizeOnly) |
| `\genfrac{}{}{2pt}{0}{a}{b}` | `\genfrac`, 0 | the thickness entry, then `\genfrac` (StyleNotApplied) |
| `\genfrac{}{}{2pt}{}{a}{b}\above 1pt c` | `\genfrac`, 0 | the `\genfrac` thickness entry, then the `\above` entry |
| `a\above 1pt b+\genfrac{}{}{3pt}{}{c}{d}` | `\above`, 1 | the `\above` entry, then the `\genfrac` thickness entry |
| `\sqrt{a\above 1pt b}+{c\above 2pt d}` | `\above`, 7 | the `\above` entry once |
| `\root \leftroot{2}3\of x` | `\leftroot`, 6 | `\leftroot{…}` → empty, as for `\sqrt[…]` |

**C6 — read-back (theory with `RoundTrip(source, mode, expected)`, and hand-built OMML):**

| Source | Written |
|---|---|
| `\genfrac{}{}{0pt}{}{a}{b}`, `a\atop b`, `a\above 0pt b` | `\genfrac{}{}{0pt}{}{a}{b}` |
| `n\brack k` / `n\brace k` | `\genfrac{[}{]}{0pt}{}{n}{k}` / `\genfrac{\{}{\}}{0pt}{}{n}{k}` |
| `a\atopwithdelims.. b`, `\genfrac{.}{.}{0pt}{}{a}{b}` | `\genfrac{.}{.}{0pt}{}{a}{b}` |
| `\genfrac\langle\rangle{0pt}{}{a}{b}` / `\genfrac{|}{|}{0pt}{}{a}{b}` / `\genfrac{[}{.}{0pt}{}{a}{b}` | `\genfrac{\langle}{\rangle}{0pt}{}{a}{b}` / itself / itself |
| `\left[\genfrac{}{}{0pt}{}{a}{b}c\right]` | itself |
| display `\genfrac{}{}{0pt}{1}{a}{b}` / display `\genfrac{[}{]}{0pt}{1}{a}{b}` / display `\genfrac{}{}{0pt}{0}{a}{b}` | itself / itself / `\genfrac{}{}{0pt}{}{a}{b}` |
| `\textcolor{red}{a\atop b}` | `\color[HTML]{FF0000}\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| `\textcolor{red}{n\brack k}` | `\color[HTML]{FF0000}\genfrac{[}{]}{0pt}{}{\color[HTML]{FF0000}n}{\color[HTML]{FF0000}k}` |
| `\genfrac{}{}{0pt}{}{\color{red}a}{b}` | `\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{b}` |
| `n\choose k`, `\genfrac(){0pt}{}{n}{k}` / `a\abovewithdelims() 0pt b` | `\binom{n}{k}` / `\binom{a}{b}` |
| display `\genfrac{(}{)}{0pt}{1}{a}{b}` | `\tbinom{a}{b}` |
| `a\over b`, `\genfrac{}{}{}{}{a}{b}` / `x{a\over b}y` / `{a+b\over c}` | `\frac{a}{b}` / `x\frac{a}{b}y` / `\frac{a+b}{c}` |
| `a\overwithdelims() b`, `\genfrac{(}{)}{}{}{a}{b}` / `\genfrac{.}{.}{}{}{a}{b}` | `\left(\frac{a}{b}\right)` / `\left.\frac{a}{b}\right.` |
| `\root 3\of x` / `\root n+1\of x^2` / `\root\of x` | `\sqrt[3]{x}` / `\sqrt[n+1]{x}^{2}` / `\sqrt[]{x}` |
| `\begin{matrix}a\over b&c\\d&e\atop f\end{matrix}` | "`\begin{matrix}`" LF "`  \frac{a}{b} & c\\`" LF "`  d & \genfrac{}{}{0pt}{}{e}{f}`" LF "`\end{matrix}`" |

Hand-built OMML (`probes/writer-omml.ps1`; main's results in `result-writer-main.txt`): a bare `m:f` of type `noBar`
holding `a` and `b` → `\genfrac{}{}{0pt}{}{a}{b}`; the same in an `m:d` with `[` `]` → `\genfrac{[}{]}{0pt}{}{a}{b}`,
with `{` `}` → `\genfrac{\{}{\}}{0pt}{}{a}{b}`, with U+27E8 U+27E9 → `\genfrac{\langle}{\rangle}{0pt}{}{a}{b}`, with
empty `m:begChr` and `m:endChr` → `\genfrac{.}{.}{0pt}{}{a}{b}`, with `[` and an empty `m:endChr` →
`\genfrac{[}{.}{0pt}{}{a}{b}`, with `|` `|` → `\genfrac{|}{|}{0pt}{}{a}{b}`, with `(` `)` or no characters →
`\binom{a}{b}`; the `noBar` fraction and a run `c` in an `m:d` with `[` `]` → `\left[\genfrac{}{}{0pt}{}{a}{b}c\right]`;
a bar fraction in `[` `]` → `\left[\frac{a}{b}\right]`; an `m:f` of type `lin` → `OmmlNotWritableException` with
`Construct` `m:fPr`, as on main.

**C7 — structure find and replace (theory, `probes/result-find-proto.txt`):**

| Text | Find | Matches | Replace with | Result |
|---|---|---|---|---|
| `a\over b` | `b` | 7 | `c` | `a\over c` |
| `a\over b` | `a\over b` / `\over` | 0 / 1 | — | — |
| `{a\over b}+c` | `b` | 8 | `c\over d` | skipped (1) |
| `x\over y` | `x` | 0 | `xy` | `xy\over y` |
| `a\choose b` | `b` | 9 | `c` | `a\choose c` |
| `\genfrac{[}{]}{0pt}{}{a}{b}` | `a` | 22 | `c` | `\genfrac{[}{]}{0pt}{}{c}{b}` |
| `\genfrac[]{0pt}{}{a}{b}` | `b` | 21 | `cd` | `\genfrac[]{0pt}{}{a}{cd}` |
| `\root 3\of x` | `x` | 11 | `yz` / `y` | `\root 3\of {yz}` / `\root 3\of y` |
| `\root 3\of x` | `3` | 6 | `n+1` | `\root n+1\of x` |
| `\root3\of x` | `3` | 5 | `n` | `\root n\of x` |
| `\root {3}\of x` | `3` | 7 | `n+1` | `\root {n+1}\of x` |
| `\root 3\of x` | `\root 3\of x` | 0 | — | — |
| `\genfrac{}{}{}1{a}{b}` | `b` / `a` | 19 / 16 | `cd` (for `b`) | `\genfrac{}{}{}1{a}{cd}` |
| `\frac{a}{b}` | `b` | 9 | `c\over d` | `\frac{a}{c\over d}` |

On main each text above but the last fails with `TextUnreadable` (`result-find-main.txt`).

**C12 — time (facts, in the style of `NestingLimitTests.FunctionBracketLookaheadIsLinear`):**

| Input (display) | Result | Limit (prototype) |
|---|---|---|
| 200 times the text "`{` followed by 40 times `x+`" (200 nested groups), then `a\over b`, then 200 times `}` | converts | under 3 s (0.66 s) |
| 30000 times `{a\over b}` | converts | under 3 s (0.31 s; 3.7 s when the text search for the names is linear per sequence) |
| 30000 times `\root 3\of x` | converts | under 3 s (0.17 s) |
| 100000 times `{`, `a\over b`, 100000 times `}` (strict and approximate) | `NestingLimit` at 255 | under 2 s (0.04 s) |
| 100000 times `x\over{`, `a`, 100000 times `}` (strict and approximate) | `NestingLimit` at 1785 | under 2 s (0.32 s) |

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C7, C12 | as above | as above | R1–R6 | Automated |
| C8 | `LatexCompletionTests` V1 | 638 commands; the 11 names of 3.2 F offered, `of` not | R5 | Automated |
| C9 | `LatexSuggestionsTests` / `EquationCorrectionTests`: the inputs of 3.2 F | the suggestions (in that order) and corrections of its table | R5 | Automated |
| C10 | `ReferenceConsistencyTests` and `DocumentLinksTests` with the new text | pass | R7 | Automated |
| C11 | The full Core suite | every existing test passes unchanged, except the count of C8 (section 4) | R4, R5 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | every differing case has an input holding `\genfrac`, `\root` or one of the nine names as a control word (the string literals of the new tests) | R5 | Automated (Claude) |
| V2 | Claude: `probes/core-equiv.ps1` with the implementation's Core on `cases-core.txt`, `cases-core2.txt`, `cases-style.txt`, `cases-extra.txt`, `cases-q.txt`, `cases-macros.txt` (with `-Macros` holding the definitions of
C1); `find-structure.ps1` on `cases-find.txt` and `cases-find2.txt`; `writer-omml.ps1`; `timing.ps1`; `suggestions.ps1` | the same output as `result-*-proto.txt` (timings: within the limits of C12) | R1–R6 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, new rows | see below | R4 | Automated (Claude, Word checks) |
| W2 | Claude, Word closed, test automation build of the implementation: `probes/fraction-storage.ps1` and `probes/fraction-editing.ps1` run through `Invoke-OnOwnDesktop.ps1` | `result-fraction-storage.txt` and `result-fraction-editing.txt` unchanged (`git diff --exit-code` on the two files, which must be committed before the run: an untracked file shows no diff) | R1, R4 | Automated (Claude) |

W1 rows (`Test-ReadBack` source and expected initial text; inline unless stated; "itself" when the expected text is
the source). Run with the prototype on 2027-01-02: all pass (`probes/readback-rows.diff.txt`).

| Row | Source | Expected initial text |
|---|---|---|
| R125 | `\genfrac{}{}{0pt}{}{a}{b}` | itself |
| R126 | `a\atop b` | `\genfrac{}{}{0pt}{}{a}{b}` |
| R127 | `n\brack k` | `\genfrac{[}{]}{0pt}{}{n}{k}` |
| R128 | `\genfrac{.}{.}{0pt}{}{a}{b}` | itself |
| R129 | `\genfrac{}{}{0pt}{1}{a}{b}`, display | itself |
| R130 | `\textcolor{red}{a\atop b}` | `\color[HTML]{FF0000}\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}` |
| R131 | `\left[\genfrac{}{}{0pt}{}{a}{b}c\right]` | itself |
| R132 | `\root 3\of x` | `\sqrt[3]{x}` |
| R133 | `a\over b` | `\frac{a}{b}` |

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

Claude then runs V1 and V2 (section 7) with main's Core built outside the repository (`git archive main
CorrectEqn.Core Compatibility`) and the implementation's Core, each copied to a scratch folder before it is loaded.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, then run:

1. `Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1 -Configuration Release`;
2. every script of DEVELOPMENT.md "Story conversion checks", `Test-EditorReadBack.ps1` with W1 included;
3. W2;
4. a rebuild of the normal Release, and `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None open. Questions of the spec reviews, decided by the human (2027-01-02, all as recommended):

- Q1, the order when an input holds more than one error: A, the prototype's order is fixed in 3.2 D, with rows in C4.
- Q2, fraction commands brought by macros: A, stated in 3.2 A, with cases in C1 and C4.
- Q3, an unbraced t or s of `\genfrac`: B, one token is read as TeX reads it (3.2 B), with cases in C2, C4, C5, C7.
- Q4, the reference text on the style of `\genfrac`: B, a new paragraph (3.3, item 4).

Decisions the human approved before the spec was written (2027-01-02), recorded here:

- `\color` at a sequence's own level before a fraction command is refused (A), not read.
- A rule thickness other than zero is an error in strict conversion and the normal rule in approximate conversion (D),
  as for the thickness option of `\overbracket`.
- `\genfrac` with only one of its two delimiter arguments empty is refused (B).

Decisions made in this spec that the human may want to look at:

- A stack without a rule outside parentheses reads back as `\genfrac{}{}{0pt}{s}{N}{D}` (E), the amsmath spelling,
  not as `N\atop D`: the writer writes no command that divides a group (so `x{a\atop b}y` reads back without braces
  and cannot take `x` into its numerator).
- `\genfrac{.}{.}` and `\atopwithdelims..` keep their empty delimiters as an `m:d` with empty characters, as
  `\left.` and `\right.` do on main, so they read back as written. Word draws them with no space at the sides,
  narrower than the same stack without delimiters (`result-render.txt`, render2); in TeX the two look the same.
- The nine commands are parsed in every sequence of A, not only in braces (`\sqrt[a\over b]{c}`,
  `\xrightarrow[a\over b]{c}`, a `\left … \right` entry, an environment cell), as LaTeX does.
