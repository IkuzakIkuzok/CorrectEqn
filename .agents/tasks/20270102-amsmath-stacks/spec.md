# amsmath stacks and spaces: `\substack`, `subarray` and `\mspace`

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-amsmath-stacks
- Branch: agents/amsmath-stacks

---

## 1. Objective

amsmath's `\substack{…}`, the environment `subarray` and `\mspace{…}` are rejected today ("Unsupported command",
"Unsupported environment"). `\substack` is the usual way to write several lines under `\sum` or `\lim`. After this
task they convert to the OMML their LaTeX meaning gives: `\substack` and `subarray` as a one-column `smallmatrix`
(script-style lines, centred or flush left), `\mspace` as the spacing command of the same width. The writer reads such
stacks back as `\substack` and `subarray`.

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261227-amsmath-names`, §5, the item "`\root … \of`, `\genfrac`, `\over` and the other infix fractions,
  `\substack`, `subarray`, `\mspace` (task 2); …": the part "`\substack`, `subarray`, `\mspace`", which its Later note
  of 2027-01-02 says remains.
- `20261210-exact-commands`, §5 (Non-goals), the item "`\genfrac`, `\substack`, `\sideset`, `\hspace`, `\kern`,
  `\mkern`.": the part `\substack`.
- `20261210-latex-symbols`, §5 (Non-goals), the item "Constructed commands: …, `\substack`, …": the part `\substack`.
- `20270101-amsmath-and`, §5 (Non-goals), the item "Other amsmath commands (`\genfrac`, `\over`, `\substack`, the
  environments of the earlier plan) …": the part `\substack`.
- `20270102-amsmath-fractions`, §5 (Non-goals), the item "`\substack`, `subarray`, `\mspace` (the rest of task 2 of the
  amsmath sweep).": the whole item.

## 2. Requirements

- R1: `\substack{…}` and `\begin{subarray}{c}…\end{subarray}` give the OMML of `smallmatrix` with the same lines in one
  column; `\begin{subarray}{l}` gives the same with the column set flush left (3.2 A, B), in strict and approximate
  conversion and wherever math is read (paste, the LaTeX editor, find in structure mode).
- R2: `\mspace{…}` gives the run of the spacing command of the same width, and no run for a width of zero or less;
  other widths are rejected in strict conversion and approximated as 3.2 C says.
- R3: Style, nesting and row rules follow `smallmatrix` (3.2 A, B); invalid arguments and misplaced tokens are errors
  in both modes.
- R4: The writer reads back a one-column matrix of two or more lines at script level (the first row of the table in
  3.2 D) as `\substack` or `subarray{l}`, and a flush-left one-column matrix that is the only content of a size box at
  text level as `subarray{l}` (3.2 D); everything else reads back as on main.
- R5: Nothing else changes: other commands, errors and their positions, approximations, and the conversion output for
  every input without the new names. The new names become known names: the editor offers them, and the suggestions
  and corrections for unknown names near them change as 3.2 E says.
- R6: The LaTeX reference (English and Japanese) describes the new commands (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change.

### 3.2 Behavioural contract

Sources of the examples: `probes/result-stack-proto.txt`, `result-mspace-proto.txt`, `result-macros-proto.txt`,
`result-extra-proto.txt`, `result-find-proto.txt` (prototype, `probes/prototype.diff.txt` applied to main 1d57965),
and the matching `result-*-main.txt` (main). "≡" means the same `m:oMath` (`XNode.DeepEquals`) in strict conversion
and in approximate conversion. Positions count UTF-16 code units from the start of the input.

**A. `\substack`.** `\substack` takes one argument, braced or a single token as TeX reads an undelimited argument
(`x_{\substack a}` ≡ `x_{\substack{a}}`, `x_{\substack\alpha}` ≡ `x_{\substack{\alpha}}`). The argument holds lines
separated by `\\`; `\substack{L1\\L2…}` ≡ `\begin{smallmatrix}L1\\L2…\end{smallmatrix}` wherever the latter converts,
with these rules, which are those of the rows of `smallmatrix`:

- Lines: `\\*` and `\\[length]` separate lines as in environments (`\\[length]` is rejected in strict conversion and
  approximated as today, listing `\\[…]` → `\\`). A `\\` at the end adds no line (`x_{\substack{a\\b\\}}` ≡
  `x_{\substack{a\\b}}`); `\\\\` at the end adds one empty line. `\substack{}` and `\substack{\\}` are one empty line.
- Each line is its own group, as a cell: `\color` stops at the line's end (`\substack{a\color{red}\\b}` leaves b
  black), and the fraction commands of task 20270102-amsmath-fractions divide the line that holds them
  (`x_{\substack{a\over b\\c\over d}}` ≡ `x_{\substack{\frac ab\\\frac cd}}`).
- Style: the lines are in script style. As for `smallmatrix`, at text or display style the stack goes in a size box
  (exact, or approximated under the existing rules when its lines hold fractions or large operators:
  `\substack{\frac ab\\c}` display gives `UnsupportedCommand` at 0 with detail `\substack`, approximate
  `\substack` (StyleSizeOnly)); in script style no box; in scriptscript style strict conversion gives
  `UnsupportedCommand` with detail `\substack` at the command, and approximate conversion keeps the size and lists
  `\substack` (StyleNotApplied) (`x_{y_{\substack{a\\b}}}`: position 6).
- Errors, both modes: no argument (`x_{\substack}`: `MissingArgument` at 12, detail `\substack`); `&` in a line
  (`x_{\substack{a&b}}`: `MisplacedToken` at 14); `\\` inside a group within a line (`x_{\substack{a{b\\c}}}`:
  `MisplacedToken` at 16); `\end` or `\right` in the argument (`\substack{a\end{matrix}}`, `\substack{a\right)}`:
  `UnbalancedGroup` at 11); an unclosed or extra brace (`\substack{a`: `UnbalancedGroup` at 10; `\substack{a}}`: at
  12).
- Nesting counts as for `smallmatrix`: 85 nested `\substack`s in a subscript give `NestingLimit` at the same depth as
  85 nested `smallmatrix` (70 convert).

**B. `subarray`.** `\begin{subarray}{spec}…\end{subarray}` with spec `c` or `l` (spaces around it allowed: `{ l }` ≡
`{l}`). `c` ≡ `\substack` with the same lines; `l` gives the same matrix with one column set flush left (`m:mcs` with
one `m:mc`: `m:count` 1, `m:mcJc` `left`, as `array{@{}l@{}}` writes it). The environment can stand wherever
`smallmatrix` can; its rows follow A (lines, groups, style, nesting, `\\[length]`), with the environment's own errors:

- Strict conversion in scriptscript style: `UnsupportedEnvironment` with detail `subarray` at `\begin`; approximate
  conversion lists `\begin{subarray}` (StyleNotApplied); with fractions at display style, `\begin{subarray}`
  (StyleSizeOnly), as for `smallmatrix`.
- Errors, both modes: any other spec (`r`, `cc`, empty, `@{}l`, `|l`) gives `UnsupportedEnvironment` at `\begin` with
  detail `subarray{<spec as written>}`; a spec that is not braced (`\begin{subarray}a`, `\begin{subarray}[t]{c}`) gives
  `MissingArgument` at the token after `\begin{subarray}`, detail `\begin`; `&` gives `MisplacedToken` at the `&`; a
  mismatched `\end` gives `UnbalancedGroup` as for other environments.
- `subarray` becomes one of `LatexSymbols.Environments`, so the editor offers it (E).

**C. `\mspace`.** `\mspace` takes one argument as `\genfrac`'s thickness does (braced, or one token). The argument is
TeX's muglue: an optional sign, then a number (digits with `.` or `,` as decimal mark) and the unit `mu` (any letter
case), or a number (optional) and one of `\thinmuskip` (3mu), `\medmuskip` (4mu), `\thickmuskip` (5mu), as written
(case-sensitive); then optionally `plus` and then `minus` (any letter case), each followed by an optional sign and a
number with `mu`, `fil`, `fill` or `filll` (any case), or a number (optional) and a muskip name. Spaces may stand between
the parts and are not required (`3muplus1mu`). Stretch and shrink are ignored.

- Width 3, 4, 5, 9, 18 or 36 mu: the run of `\,`, `\:`, `\;`, `\enspace`, `\quad` or `\qquad` (`a\mspace{3mu}b` ≡
  `a\,b`, `a\mspace{\medmuskip}b` ≡ `a\:b`, `a\mspace{6\thinmuskip}b` ≡ `a\quad b`, `a\mspace{3,0mu}b` ≡ `a\,b`).
- Width zero or less: nothing, as `\!` (`a\mspace{-3mu}b` ≡ `a\!b`, `a\mspace{0mu}b` ≡ `ab`).
- Other widths: strict conversion gives `UnsupportedCommand` at `\mspace` with detail `\mspace`. Approximate conversion
  uses the nearest of 0, 3, 4, 5, 9, 18 and 36 mu (the narrower at a tie), gives that command's run (none for 0), and
  lists `\mspace{<argument, trimmed>}` → the command (`\,`, `\:`, `\;`, `\enspace`, `\quad`, `\qquad`) or an empty
  replacement (kind `Replacement`, with `Command` and `Original` both `\mspace{<argument, trimmed>}`, so that
  `\mspace{ 2mu }` and `\mspace{2mu}` are one entry), once per different trimmed argument text, in order of position with the
  other approximations:
  `a\mspace{2mu}b\mspace{2mu}c\mspace{7mu}d\mspace{1mu}e` lists `\mspace{2mu}` → `\,`, `\mspace{7mu}` → `\;`,
  `\mspace{1mu}` → (empty), ≡ `a\,b\,c\;de` in approximate conversion. Ties: `1.5mu` → none, `1.5\thinmuskip` → `\:`,
  `13.5mu` → `\enspace`, `27mu` → `\quad`.
- Errors, both modes: an argument that is not such muglue (`3pt`, `3em`, `3`, `mu`, empty, `3 m u`, `3mu 4mu`, `--3mu`,
  `\THINMUSKIP`, `\muskip0`, `plus` after `minus`, a `plus` with `pt` or `fillll`) gives `MisplacedToken` at the first
  character inside the braces (`a\mspace{3pt}b`: 9); an unbraced argument is its first token only (`a\mspace3mub`:
  `MisplacedToken` at 8); a missing argument gives `MissingArgument` (`a\mspace`: at 8, detail `\mspace`); an unclosed
  brace gives `UnbalancedGroup` (`a\mspace{3mu`: at 12).
- `\mspace{…}` counts as a spacing command wherever `\,` does: it is skipped when the punctuation space and the
  relation corrections look for the next item, it is read as a space in `\operatorname{…}` (`\operatorname{a\mspace{3mu}b}`
  ≡ `\operatorname{a\,b}`), and it ends a function's argument as `\,` does when it gives a width above zero, and is
  skipped as `\!` is otherwise (`\sin\mspace{3mu}x` ≡ `\sin\,x`, `\sin\mspace{-3mu}x` ≡ `\sin\!x`,
  `\sin\mspace{18mu}x` ≡ `\sin\quad x`). In a function argument the width is judged from the source text of the braced
  argument; an unbraced or invalid argument counts as no width there (the error comes when the command is read).
- In `\text{…}` `\mspace` is text, as on main.

**Macros:** macros are expanded as text before the equation is read, as for every command: with
`\newcommand{\thin}{\mspace{3mu}}\newcommand{\sp}[1]{\mspace{#1}}\newcommand{\w}{3mu}\newcommand{\mylim}[2]{\substack{#1\\#2}}\newcommand{\st}{\substack}\newcommand{\row}{i\\j}`,
`a\thin b`, `a\sp{3mu}b`, `a\mspace{\w}b` and `a\sp\w b` ≡ `a\,b`; `\sum_{\mylim{i}{j}}a`, `\sum_{\st{i\\j}}a` and
`\sum_{\substack{\row}}a` ≡ `\sum_{\substack{i\\j}}a`; `a\sp{2mu}b` gives `UnsupportedCommand` at 1 with detail
`\mspace` and, approximately, `\mspace{2mu}` → `\,`.

**Order of errors:** a style error of A or B (scriptscript style, fractions at display style) is reported after the
whole equation is read, as today's style errors are; an error that stops reading comes first
(`x_{y_{\substack{a\\b}}}\mspace{2mu}`: `UnsupportedCommand` at 23 with detail `\mspace`; approximately `\substack`
(StyleNotApplied), then `\mspace{2mu}` → `\,`).

**D. Read-back (`OmmlLatexWriter`).** A matrix (`m:m`) whose rows all have one cell, with no `m:baseJc`, and either no
`m:mcs` or one `m:mc` with `m:count` 1 and `m:mcJc` `left` (after the writer's normalization, which drops an all-centred
`m:mcs`):

| Where | Lines | No `m:mcs` | Flush left |
|---|---|---|---|
| At script level (style level 1): in a script, in a line of `smallmatrix`, `\substack` or `subarray`, or after `\scriptstyle` in a size box that holds more than the matrix (`\scriptstyle z\substack{a\\b}` reads back as itself; the only content of a size box is the third row) | 2 or more | `\substack{L1\\L2…}` | `\begin{subarray}{l}…\end{subarray}` |
| The same | 1 | as on main (`\begin{matrix}…`) | as on main (`\begin{array}{@{}l@{}}…`) |
| The only content of a size box (`m:argSz` -1) at text level | any | as on main (`\begin{smallmatrix}…`) | `\begin{subarray}{l}…\end{subarray}` |
| Anywhere else (scriptscript level, text level without the box, a cell of a larger matrix at text level) | any | as on main | as on main |

- `\substack`'s lines are written on one line, joined by `\\`; a line that starts with `[` or `*` after `\\` is
  written after `{}`, and an empty last line as `{}` (`x_{\substack{a\\b\\\\}}` reads back as `x_{\substack{a\\b\\{}}}`).
- `subarray{l}` is written as other environments: one line per row, indented, the rows' content one level deeper
  (`x_{\begin{subarray}{l}a\\\begin{subarray}{l}b\\c\end{subarray}\end{subarray}}` reads back as
  "`x_{\begin{subarray}{l}`⏎`  a\\`⏎`  \begin{subarray}{l}`⏎`    b\\`⏎`    c`⏎`  \end{subarray}`⏎`\end{subarray}}`"),
  one line when it has one row.
- The lines are written in script style (a matrix inside them is `smallmatrix`, as in `smallmatrix` today).
- Examples (strict inline unless stated; each read-back converts back to the same OMML after the normalization of
  `OmmlLatexWriterTests.RoundTrip`: `x_{\begin{array}{c}a\\b\end{array}}` and its read-back differ before it only in
  the all-centred one-group `m:mcs` the converter writes for `array`, as on main): `\sum_{\substack{i<n\\j>0}}a`
  and `\sum_{\begin{subarray}{c}i<n\\j>0\end{subarray}}a` read back as `\sum_{\substack{i<n\\j>0}}a`;
  `x_{\begin{matrix}a\\b\end{matrix}}` as `x_{\substack{a\\b}}`; `x_{\begin{array}{@{}l@{}}a\\b\end{array}}` as
  "`x_{\begin{subarray}{l}`⏎`  a\\`⏎`  b`⏎`\end{subarray}}`"; `x\begin{subarray}{l}ab\\c\end{subarray}` as
  "`x\begin{subarray}{l}`⏎`  ab\\`⏎`  c`⏎`\end{subarray}`" (main refuses its OMML: `m:box`); `x\substack{a\\b}` as
  `x\begin{smallmatrix}…` (as main); `x_{\substack{a}}` as `x_{\begin{matrix}a\end{matrix}}` (as main);
  `x_{y_{\begin{matrix}a\\b\end{matrix}}}` and `x_{\begin{matrix}a&b\\c&d\end{matrix}}` as on main;
  `x_{\begin{array}{c}a\\b\end{array}}` as `x_{\enspace\substack{a\\b}\enspace}`;
  `\begin{smallmatrix}a&\begin{smallmatrix}b\\c\end{smallmatrix}\end{smallmatrix}` as
  `\begin{smallmatrix}a & \substack{b\\c}\end{smallmatrix}` (main: the inner one as a `smallmatrix` with its rows on
  lines of their own, four lines in all);
  `\begin{matrix}a&\begin{matrix}b\\c\end{matrix}\end{matrix}` as on main.

**E. Vocabulary.** `substack` and `mspace` become known commands (the editor's command list grows from 638 to 640)
and `subarray` a known environment; `thinmuskip`, `medmuskip` and `thickmuskip` are not commands of their own (alone
they stay `UnsupportedCommand`). Suggestions for unknown names (`probes/result-suggestions-*.txt`, every variant one
edit away from `substack`, `mspace` and the three muskip names, and from `subarray` as an environment): 1557 of 4827
command variants change, each by gaining `\substack` or `\mspace` among its suggestions, the other suggestions keeping
their order (for example `\substak`, `\Substack`,
`\subtsack`, `\substacks` → `[\substack]`; `\mspce`, `\mspaces`, `\msapce`, `\mpace` → `[\mspace]`; `\hspace`,
`\space`, `\Mspace` → `[\mspace \vspace]`). Four of them also lose their correction, because the new name makes their
candidates two: `\emspace` and `\mnspace` (`[\enspace]`, corrected to `\enspace`, become `[\enspace \mspace]`),
`\mdspace` and `\mespace` (`[\medspace]`, corrected to `\medspace`, become `[\medspace \mspace]`); no other
correction changes. 881 of 882 environment variants gain `[subarray]`
and the correction to `\begin{subarray}{c}a\end{subarray}` (for example `Subarray`, `subarry`, `suarray`,
`subarrays`); `subarray` itself converts.

**F. Editor and find.** In structure mode `\substack`'s argument and `subarray`'s body are recorded like an
environment's body, so find and replace work in each line (`probes/result-find-proto.txt`: `j` in
`\sum_{\substack{i<n\\j>0}}a` found at 21 and replaced by `k`; `n\\j` found at 18; `\substack{i<n\\j>0}` found at 6;
replacing `j` by `k&l` is skipped; `\mspace{3mu}` found as a whole at 1, while `3` and `mu` inside it are not found, as
inside `\genfrac`'s raw arguments). Find text `\substack` alone cannot be read (`FindUnreadable` at 9), as `\frac` alone.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` only (`Parsing`, `Writing`, `Latex`); tests in `CorrectEqn.Core.Tests`.
- Relationship to existing code: the parser's command switch calls the new handlers for `\substack` and `\mspace`;
  `Environment` reads `subarray` with the `smallmatrix` path (style scope with the environment as its detail);
  `IsNonAtom`, `FunctionEndingCommands` and `FunctionArgument` learn `\mspace`; the approximation list gets the
  `\mspace{…}` entries; `OmmlLatexWriter.Matrix` (and its size-box path) writes D. `prototype.diff.txt` shows one way
  (its `docs/WORD-BEHAVIOR.md` part is already committed with this spec and is not applied again).
- `docs/LATEX-REFERENCE.md` and `docs/LATEX-REFERENCE.ja.md` (texts as in the prototype diff, except "left-aligns
  them" in the English paragraph of item 4, where the diff has "sets them flush left": the reference calls this
  "left-aligned" for `cases`):
  1. Table row "Spacing" / 「空白」: after `\enspace` add `\mspace{…}` (inside the same code span).
  2. A new table row right after "Matrices" / 「行列」: "| Stacks | `\substack{…}`, `subarray` (`{c}` or `{l}`) |" /
     「| 積み重ね | `\substack{…}`、`subarray`（`{c}` または `{l}`） |」.
  3. After the paragraph "`\!`, `\negthinspace`, … are ignored because Word equations have no negative space." / 「`\!`、…
     は、Word の数式に負の空白がないため無視されます。」, a new paragraph:
     - EN: "`\mspace{…}` takes a width in mu (18mu is 1 em). 3mu, 4mu, 5mu, 9mu, 18mu and 36mu give the spaces of `\,`,
       `\:`, `\;`, `\enspace`, `\quad` and `\qquad`; `\mspace{\thinmuskip}`, `\mspace{\medmuskip}` and
       `\mspace{\thickmuskip}` stand for 3mu, 4mu and 5mu, also after a factor, as in `\mspace{6\thinmuskip}` (18mu).
       Stretch and shrink (`plus …`, `minus …`) are ignored, because Word sets an equation at its natural width. A
       width of zero or less gives no space, as `\!` does. Other widths need approximate conversion."
     - JA: 「`\mspace{…}` は幅を mu で指定します（18mu が 1 em）。3mu・4mu・5mu・9mu・18mu・36mu は、それぞれ `\,`・`\:`・`\;`・`\enspace`・`\quad`・`\qquad` の空白になります。`\mspace{\thinmuskip}`・`\mspace{\medmuskip}`・`\mspace{\thickmuskip}` は 3mu・4mu・5mu を表し、`\mspace{6\thinmuskip}`（18mu）のように係数も付けられます。伸び縮みの指定（`plus …`、`minus …`）は、Word が数式を本来の幅で組むため無視されます。幅が 0 以下なら、`\!` と同じく空白になりません。その他の幅には近似変換が必要です。」
  4. After the paragraph "The style argument s of `\genfrac{l}{r}{t}{s}{a}{b}` …" / 「`\genfrac{l}{r}{t}{s}{a}{b}` の
     スタイルの引数 s は…」, a new paragraph:
     - EN: "`\substack{…}` and `subarray` stack lines in script style in one column, for the limits of large operators
       such as `\sum_{\substack{0<i<m\\0<j<n}}`. `\substack` and `\begin{subarray}{c}` centre the lines, and
       `\begin{subarray}{l}` left-aligns them. Lines are separated by `\\`, and `&` gives an error. They are exact
       or approximated in the same cases as `smallmatrix`."
     - JA: 「`\substack{…}` と `subarray` は、`\sum_{\substack{0<i<m\\0<j<n}}` のような大型演算子の上下の式のために、スクリプトスタイルの行を 1 列に積み重ねます。`\substack` と `\begin{subarray}{c}` は行を中央揃えにし、`\begin{subarray}{l}` は左揃えにします。行は `\\` で区切り、`&` はエラーになります。そのまま変換できる場合と近似になる場合は `smallmatrix` と同じです。」
  5. Approximate conversion, right after the paragraph "Row spacing `\\[length]` …" / 「行間指定 `\\[length]` …」
     (after its last line "An option missing its closing `]` …" / 「閉じる `]` がないオプションは…」), a new paragraph:
     - EN: "`\mspace{…}` with a width above zero other than 3mu, 4mu, 5mu, 9mu, 18mu and 36mu is rejected in strict
       conversion. Approximate conversion uses the nearest of these spaces, or no space when zero is nearer, taking
       the narrower at a tie, and lists each different argument once, such as `\mspace{2mu}` → `\,` and
       `\mspace{1mu}` → removed."
     - JA: 「`\mspace{…}` の幅が 0 より大きく、3mu・4mu・5mu・9mu・18mu・36mu のどれでもない場合、通常の変換ではエラーになります。近似変換ではこれらのうち最も近い空白を使い、0 のほうが近ければ空白を入れず、差が同じなら狭いほうを選びます。一覧には異なる引数ごとに一度ずつ、`\mspace{2mu}` → `\,`、`\mspace{1mu}` → 削除 のように表示します。」
- `tools/word-checks/Test-EditorReadBack.ps1`: rows R134–R139 of section 7 (W1), and "(R1-R133)" in the synopsis
  becomes "(R1-R139)" (`probes/readback-rows.diff.txt`).

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change. net472, C# as now. Only inputs holding
  `\substack`, `\mspace` or `subarray` convert differently (they were errors), and only the matrices of D read back
  differently.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3, and in the named files anything the change does not need. Also
  untouched: `LatexApproximations.Entries` (the `\mspace` approximations are the parser's own, as `\overbracket`'s
  options), the add-in, the probes and results under `.agents/tasks/`, past specs, `docs/WORD-BEHAVIOR.md`, `README*`,
  `docs/USAGE*`.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`: no list patterns.
  - Write U+2026 in code as `\u2026`, as the parser's approximation texts do.
  - Number parsing is culture-invariant (the decimal comma is TeX's, not the user's locale).
  - The pre-commit check for local paths (`.githooks/check-local-paths.sh`) reports, in every tracked file, a letter
    (not after another letter), a colon and a slash or backslash as a drive path, and exactly two backslashes followed
    by a name of two or more letters or digits, a backslash and another such name as a network path, also with every
    backslash doubled (a regular C# string), even in a verbatim string. So `\\` directly followed by a line of two or
    more letters and then a command such as `\end` is reported (the first form of this task's flush-left example, rows
    `a` and `bc`); `ab\\c\end{…}` (a one-letter name, the spelling this spec uses) is not. Write LaTeX in C# as
    verbatim strings (`@"x_{\substack{a\\b}}"`), keep a space between a colon and a command in test inputs
    (and a read-back such as `ab:\,` needs two letters before the colon, as in C3), and respell any new test input
    that the rule reports. Never add entries to `.githooks/local-path-allowlist`.
  - From DEVELOPMENT.md, "Design rules": "In lookup tables, write characters that cannot be told apart by eye
    (combining marks, look-alikes of other entries or of ASCII) as `\uXXXX` escapes with the Unicode name in a trailing
    comment." This applies to any table of the space characters of the `\mspace` widths (the prototype's holds
    U+2009, U+205F, U+2004, U+2002 and U+2003).
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep `Test-EditorReadBack.ps1` ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
    that needs to know where an item ends asks the parser (a throwaway `LatexParser` on the same source) instead of
    keeping its own table; token rules live in `LatexLexer`." `\substack`'s argument and lines are read by the
    parser's handlers; the width check in a function argument (C) reads only the braced argument's text through
    `LatexLexer`'s group rules and the same muglue rule the handler uses.
  - "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes." The new handlers call the recorder
    as F says.
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". All changes
    are in Core.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." W1 and W2 check the read-back from Word.
  - From "User documentation": describe the current behaviour for users; "Keep one feature per paragraph; start a new
    paragraph rather than appending to an existing one."; "Use one term per concept in each language"; the English and
    Japanese versions describe the same behaviour; no release-note wording.
- **Existing tests whose expectations change:** the full Core suite against the prototype (with the reference texts of
  3.3): 7346 of 7349 passed. These three failed and change: `LatexCompletionTests.OffersStrictNamesInOrdinalOrder`
  (638 → 640 commands), `LatexCompletionTests.FindsEnvironments` (the expected environment list gains `subarray`,
  between `split` and `vmatrix`), and `OmmlLatexWriterTests.EveryCommand` with `\begin{subarray}a\end{subarray}` (its
  data generator, `Commands()`, gives `subarray` the column argument `{c}` as it gives `array`). All other tests pass
  unchanged. (`LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions` failed once in one full run and
  passed alone and in the other runs: it races with other test classes over the one cached vocabulary; not part of this
  task.) `Compare-ConversionOutputs.ps1 -Readers`, main against the prototype: 6406 inputs, 57654 cases, 0 differ.

**Later note (2027-01-02)**: In the item "Existing tests whose expectations change", the intermittent failure of `LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions` was resolved in task 20270102-vocabulary-test-race (issue #99).

## 5. Non-goals

- `\mkern`, `\mskip`, `\hspace`, `\kern` and other spacing primitives; muglue beyond C (registers such as
  `\muskip0`, `\muexpr`, several signs, `true`); a space of any width Word has no character for.
- Breaking `\substack`'s lines onto separate lines in read-back (the editor layout of task 20261220-edit-layout keeps
  it on one line).
- Reading back a one-line or a scriptscript-level matrix as `\substack`, a multi-column matrix in a script as
  `smallmatrix`, or an `m:eqArr` as a stack.
- `subarray` column specs other than `c` and `l`; TeX's reading of other specs (amsmath sets any other spec flush
  left).
- The text-size cells TeX gives `matrix` and `array` in a script (the converter sets them as Word draws them, at the
  script's size, as on main).
- Refactoring the environment reader, the spacing commands or the writer beyond what the change needs.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private / internal types and methods; where the new code lives (a new partial file of
  `LatexParser` is allowed).
- How `\substack` reads its argument's lines (limiting the reader to the argument, or stopping at its closing brace),
  as long as A holds.
- How the muglue is matched (a regular expression or a small scanner), as long as C holds.
- The test classes and their names.

## 7. Acceptance criteria

Expected values come from the prototype (`probes/result-stack-proto.txt`, `result-mspace-proto.txt`,
`result-macros-proto.txt`, `result-extra-proto.txt`, `result-find-proto.txt`, `result-suggestions-proto.txt`,
`result-suggestions-env-proto.txt`) and,
for main, the matching `result-*-main.txt`. The inputs of C1–C6 first confirmed during the spec review
(`\scriptstyle z\substack{a\\b}`, `x_{\substack{a\\{}[b]}}`, `x_{\substack{a\\{}*b}}`, inline
`\begin{subarray}{l}ab\\c\end{subarray}`, `a\mspace\thinmuskip b`, `\sin\mspace\thinmuskip x`, `a,\mspace{3mu}`,
`ab: \mspace{3mu}=y`, `a\mspace{ 2mu }b`, `a\mspace{2mu}b\mspace{ 2mu }c`, `a\thinmuskip b`) were then added to
`cases-stack.txt` and `cases-mspace.txt` and their results; the comparison of the C6 read-backs as
`OmmlLatexWriterTests.RoundTrip` makes it was run in a scratch copy of the test project during the review
(2027-01-02). Strict inline conversion unless stated; "display" marks display math.
"A ≡ B": A and B give the same `m:oMath` (`XNode.DeepEquals`) in strict conversion and in approximate conversion; "A ≡
B (approximate)": both fail strictly as stated and are equal in approximate conversion.

**C1 — stacks (theory): each input ≡ the spelling after it:**

| Input | ≡ |
|---|---|
| `\sum_{\substack{i<n\\j>0}}a` (inline and display) | `\sum_{\begin{smallmatrix}i<n\\j>0\end{smallmatrix}}a` |
| `\sum_{\begin{subarray}{c}i<n\\j>0\end{subarray}}a` (display) | `\sum_{\substack{i<n\\j>0}}a` |
| `\sum_{\begin{subarray}{ l }i<n\\j>0\end{subarray}}a` (display) | `\sum_{\begin{subarray}{l}i<n\\j>0\end{subarray}}a` |
| `\sum\limits_{\substack{i\\j}}a` | `\sum\limits_{\begin{smallmatrix}i\\j\end{smallmatrix}}a` |
| `\lim_{\substack{x\to0\\y\to0}}f` (display) | `\lim_{\begin{smallmatrix}x\to0\\y\to0\end{smallmatrix}}f` |
| `\prod_{\substack{p\text{ prime}\\p<n}}p` (display) | `\prod_{\begin{smallmatrix}p\text{ prime}\\p<n\end{smallmatrix}}p` |
| `x\substack{a\\b}` (inline and display) | `x\begin{smallmatrix}a\\b\end{smallmatrix}` |
| `\substack{a\\b}` (display) | `\begin{smallmatrix}a\\b\end{smallmatrix}` |
| `x_{\substack{a\\b}}` | `x_{\begin{smallmatrix}a\\b\end{smallmatrix}}` |
| `\sum_{\substack{\frac ab\\c}}` (display) | `\sum_{\begin{smallmatrix}\frac ab\\c\end{smallmatrix}}` |
| `x_{\substack{a}}` | `x_{\begin{smallmatrix}a\end{smallmatrix}}` |
| `x_{\substack{a\\b\\}}` | `x_{\substack{a\\b}}` |
| `x_{\substack{a\\b\\\\}}` | `x_{\begin{smallmatrix}a\\b\\\\\end{smallmatrix}}` |
| `x_{\substack{}}`; `x_{\substack{\\}}` | `x_{\begin{smallmatrix}\end{smallmatrix}}`; `x_{\begin{smallmatrix}\\\end{smallmatrix}}` |
| `x_{\substack a}`; `x_\substack{a\\b}`; `x_{\substack\alpha}` | `x_{\substack{a}}`; `x_{\substack{a\\b}}`; `x_{\substack{\alpha}}` |
| `x_{\substack{a\\*b}}` | `x_{\substack{a\\b}}` |
| `x_{\substack{a\over b\\c}}` | `x_{\begin{smallmatrix}a\over b\\c\end{smallmatrix}}` |
| `x_{\substack{a\over b\\c\over d}}`; `x_{\substack{{a\over b}\\c}}` | `x_{\substack{\frac ab\\\frac cd}}`; `x_{\substack{\frac ab\\c}}` |
| `a\over\substack{b\\c}` | `\frac a{\substack{b\\c}}` |
| `\color{red}\substack{a\\b}`; `\textcolor{red}{\substack{a\\b}}` | the same with `\begin{smallmatrix}a\\b\end{smallmatrix}` |
| `\substack{\color{red}a\\b}`; `\substack{a\color{red}\\b}` | the same with `smallmatrix` |
| `\mathbf{\substack{a\\b}}`; `\left(\substack{a\\b}\right)`; `{\substack{a\\b}}` | the same with `smallmatrix` |
| `\begin{matrix}\substack{a\\b}&c\end{matrix}` | `\begin{matrix}\begin{smallmatrix}a\\b\end{smallmatrix}&c\end{matrix}` |
| `\begin{aligned}x&=\sum_{\substack{i\\j}}a\\y&=b\end{aligned}` (display) | the same with `smallmatrix` |
| `\substack{a\\b}\tag{1}` (display) | `\begin{smallmatrix}a\\b\end{smallmatrix}\tag{1}` |
| `\sin\substack{a\\b}`; `\substack{a\\b}'`; `\substack{a\\b}^2` | the same with `smallmatrix` |
| `\displaystyle\substack{a\\b}`; `\scriptstyle\substack{a\\b}`; `\substack{\displaystyle a\\b}` | the same with `smallmatrix` |
| `\substack{\substack{a\\b}\\c}` | `\begin{smallmatrix}\begin{smallmatrix}a\\b\end{smallmatrix}\\c\end{smallmatrix}` |
| `x_{\begin{subarray}{c}a\\b\end{subarray}}`; `x_{\begin{subarray}{c}\end{subarray}}` | `x_{\substack{a\\b}}`; `x_{\substack{}}` |
| `x_{\begin{subarray}{c}a\over b\end{subarray}}` | `x_{\substack{\frac ab}}` |
| `x_{\begin{array}{@{}l@{}}a\\b\end{array}}` | `x_{\begin{subarray}{l}a\\b\end{subarray}}` |
| `x_{y_{\begin{subarray}{c}a\end{subarray}}}` (approximate) | `x_{y_{\begin{smallmatrix}a\end{smallmatrix}}}` |
| `x_{y_{\substack{a\\b}}}`, `x_{\scriptscriptstyle\substack{a\\b}}`, display `\substack{\frac ab\\c}`, display `\substack{\sum_i a\\c}` (approximate) | the same with `smallmatrix` |

**C2 — stack errors and approximations (theory, both modes unless an approximation is given):**

| Input | Strict | Approximate |
|---|---|---|
| `x_{y_{\substack{a\\b}}}` | `UnsupportedCommand` at 6, `\substack` | `\substack` StyleNotApplied |
| `x_{\scriptscriptstyle\substack{a\\b}}` | `UnsupportedCommand` at 21, `\substack` | `\substack` StyleNotApplied |
| `\substack{\frac ab\\c}` (display) | `UnsupportedCommand` at 0, `\substack` | `\substack` StyleSizeOnly |
| `\substack{\sum_i a\\c}` (display) | `UnsupportedCommand` at 0, `\substack` | `\substack` StyleSizeOnly |
| `x_{\substack{a\\[2pt]b}}` | `UnsupportedCommand` at 14, `\\[2pt]` | `\\[…]` → `\\`; ≡ `x_{\substack{a\\b}}` |
| `x_{\substack{[a]\\[b]}}` | `UnsupportedCommand` at 16, `\\[b]` | `\\[…]` → `\\` |
| `x_{y_{\begin{subarray}{c}a\end{subarray}}}` | `UnsupportedEnvironment` at 6, `subarray` | `\begin{subarray}` StyleNotApplied |
| `x_{y_{\begin{subarray}{l}a\\b\end{subarray}}}` | `UnsupportedEnvironment` at 6, `subarray` | `\begin{subarray}` StyleNotApplied |
| `\begin{subarray}{l}\frac ab\\c\end{subarray}` (display) | `UnsupportedEnvironment` at 0, `subarray` | `\begin{subarray}` StyleSizeOnly |
| `x_{\substack}` | `MissingArgument` at 12, `\substack` | same |
| `x_{\substack{a&b}}` | `MisplacedToken` at 14 | same |
| `x_{\substack{a{b\\c}}}` | `MisplacedToken` at 16 | same |
| `\substack{a\end{matrix}}`; `\substack{a\right)}` | `UnbalancedGroup` at 11 | same |
| `\substack{a`; `\substack{a}}` | `UnbalancedGroup` at 10; at 12 | same |
| `x_{\begin{subarray}{r}a\end{subarray}}` | `UnsupportedEnvironment` at 3, `subarray{r}` | same |
| the same with spec `cc`, empty, `@{}l`, `|l` | `UnsupportedEnvironment` at 3, `subarray{cc}`, `subarray{}`, `subarray{@{}l}`, `subarray{|l}` | same |
| `x_{\begin{subarray}a\end{subarray}}`; `x_{\begin{subarray}[t]{c}a\end{subarray}}` | `MissingArgument` at 19, `\begin` | same |
| `x_{\begin{subarray}{c}a&b\end{subarray}}` | `MisplacedToken` at 23 | same |
| `x_{\begin{subarray}{c}a\\b\end{smallmatrix}}` | `UnbalancedGroup` at 43 | same |
| `x_{y_{\substack{a\\b}}}\mspace{2mu}` | `UnsupportedCommand` at 23, `\mspace` | `\substack` StyleNotApplied; `\mspace{2mu}` → `\,` |
| `\substack{a\\b}\mspace{2mu}\begin{subarray}{l}\frac ab\end{subarray}` (display) | `UnsupportedCommand` at 15, `\mspace` | `\mspace{2mu}` → `\,`; `\begin{subarray}` StyleSizeOnly |

**C3 — `\mspace` (theory): each input ≡ the spelling after it:**

| Input | ≡ |
|---|---|
| `a\mspace{3mu}b`, `{4mu}`, `{5mu}`, `{9mu}`, `{18mu}`, `{36mu}` | `a\,b`, `a\:b`, `a\;b`, `a\enspace b`, `a\quad b`, `a\qquad b` |
| `a\mspace{0mu}b`; `a\mspace{-3mu}b`; `a\mspace{-18mu}b`; `a\mspace{- 3mu}b`; `a\mspace{-\thickmuskip}b` | `ab`; `a\!b`; `ab`; `ab`; `ab` |
| `a\mspace{3.0mu}b`, `{3,0mu}`, `{3.mu}`, `{ 3 mu }`, `{3MU}`, `{3Mu}`, `{+3mu}` | `a\,b` |
| `a\mspace{\thinmuskip}b`; `{\medmuskip}`; `{\thickmuskip}`; `{6\thinmuskip}` | `a\,b`; `a\:b`; `a\;b`; `a\quad b` |
| `a\mspace{3mu plus 1mu}b`, `{3mu minus 1mu}`, `{3mu plus 1mu minus 2mu}`, `{3mu plus 1fil}`, `{3mu plus 1fill}`, `{3mu plus 1filll}`, `{3mu plus\thinmuskip}`, `{3muplus1mu}`, `{3mu PLUS 1mu}` | `a\,b` |
| `a\mspace{3mu}{}b`; `\mspace{3mu}` | `a\,{}b`; `\,` |
| `x_{a\mspace{3mu}b}` | `x_{a\,b}` |
| `\sin\mspace{3mu}x`; `\sin\mspace{-3mu}x`; `\sin\mspace{18mu}x` | `\sin\,x`; `\sin\!x`; `\sin\quad x` |
| `a\mspace\thinmuskip b`; `\sin\mspace\thinmuskip x` (an unbraced argument counts as no width in a function argument) | `a\,b`; `\sin{\,x}` |
| `a,\mspace{3mu}`; `ab: \mspace{3mu}=y` (skipped by the punctuation space and the relation correction) | `a,\,`; `ab: \,=y` |
| `\operatorname{a\mspace{3mu}b}`; `\operatorname{a\mspace{-3mu}b}` | `\operatorname{a\,b}`; `\operatorname{a\!b}` |
| `\mathrm{a\mspace{3mu}b}`; `\color{red}a\mspace{3mu}b` | `\mathrm{a\,b}`; `\color{red}a\,b` |
| `\begin{aligned}a&\mspace{18mu}b\end{aligned}` (display) | `\begin{aligned}a&\quad b\end{aligned}` |
| `a\mspace{3mu}\over b`; `\sqrt[\mspace{3mu}n]{x}`; `\frac{\mspace{3mu}}{b}`; `\xrightarrow{\mspace{3mu}}` | `a\,\over b`; `\sqrt[\,n]{x}`; `\frac{\,}{b}`; `\xrightarrow{\,}` |
| `\text{a\mspace{3mu}b}` | as on main (text) |

**C4 — `\mspace` errors and approximations:**

| Input | Strict | Approximate (list; ≡) |
|---|---|---|
| `a\mspace{2mu}b` | `UnsupportedCommand` at 1, `\mspace` | `\mspace{2mu}` → `\,`; ≡ `a\,b` |
| `a\mspace{1mu}b`; `{1.5mu}`; `{.5mu}` | same | `\mspace{1mu}` → (empty) etc.; ≡ `ab` |
| `a\mspace{1.6mu}b` | same | → `\,`; ≡ `a\,b` |
| `a\mspace{ 2mu }b`; `a\mspace{2mu}b\mspace{ 2mu }c` | same | `\mspace{2mu}` → `\,` (once); ≡ `a\,b`; `a\,b\,c` |
| `a\mspace{6mu}b`; `{7mu}`; `{2\thinmuskip}` | same | → `\;`; ≡ `a\;b` |
| `a\mspace{1.5\thinmuskip}b` | same | → `\:`; ≡ `a\:b` |
| `a\mspace{8mu}b`; `{13.5mu}` | same | → `\enspace`; ≡ `a\enspace b` |
| `a\mspace{27mu}b`; `a\mspace{100mu}b` | same | → `\quad`; → `\qquad` |
| `x_{a\mspace{2mu}b}` | `UnsupportedCommand` at 4, `\mspace` | → `\,`; ≡ `x_{a\,b}` |
| `\sin\mspace{2mu}x` | `UnsupportedCommand` at 4, `\mspace` | → `\,`; ≡ `\sin\,x` |
| `a\mspace{2mu}b\mspace{2mu}c\mspace{7mu}d\mspace{1mu}e` | `UnsupportedCommand` at 1, `\mspace` | `\mspace{2mu}` → `\,`, `\mspace{7mu}` → `\;`, `\mspace{1mu}` → (empty); ≡ `a\,b\,c\;de` |
| `a\mspace{--3mu}b`, `{\THINMUSKIP}`, `{\muskip0}`, `{3mu plus 1fillll}`, `{3mu plus 1pt}`, `{3mu minus 1mu plus 1mu}`, `{3pt}`, `{3em}`, `{3}`, `{mu}`, `{}`, `{ }`, `{3 m u}`, `{3mu 4mu}` | `MisplacedToken` at 9 | same |
| `a\mspace3mub` | `MisplacedToken` at 8 | same |
| `a\mspace{3mu` | `UnbalancedGroup` at 12 | same |
| `a\mspace` | `MissingArgument` at 8, `\mspace` | same |
| `a\thinmuskip b` (as on main) | `UnsupportedCommand` at 1, `\thinmuskip` | same |

**C5 — macros** (definitions as in 3.2, after C): the pairs and the error of 3.2 "Macros".

**C6a — structure:** `x\begin{subarray}{l}ab\\c\end{subarray}`, inline and display, converts to the run `x` and
an `m:box` whose `m:e` holds `m:argPr` with `m:argSz` -1 and the `m:m` with `m:mPr`/`m:mcs`/`m:mc`/`m:mcPr`
(`m:count` 1, `m:mcJc` `left`) and the rows `ab` and `c` (the first row's `m:e` holds the two runs `a` and `b`, as
for `smallmatrix`); `x_{\begin{subarray}{l}ab\\c\end{subarray}}` gives the same
`m:m` as the subscript, without a box.

**C6 — read-back (`OmmlLatexWriter.Write` of the strict result; each read-back converts to the same OMML, compared as
`OmmlLatexWriterTests.RoundTrip` compares, see 3.2 D):** the examples of 3.2 D, `\scriptstyle z\substack{a\\b}` → itself,
`x_{\substack{a\\{}[b]}}` → itself, `x_{\substack{a\\{}*b}}` → itself, and `\sum_{\begin{subarray}{l}i<n\\j>0\end{subarray}}a` (display) →
"`\sum_{\begin{subarray}{l}`⏎`  i<n\\`⏎`  j>0`⏎`\end{subarray}}a`"; `\begin{subarray}{l}ab\\c\end{subarray}` →
"`\begin{subarray}{l}`⏎`  ab\\`⏎`  c`⏎`\end{subarray}`"; `x\begin{subarray}{l}a\end{subarray}` →
`x\begin{subarray}{l}a\end{subarray}`; `x_{\begin{subarray}{l}a\end{subarray}}` →
`x_{\begin{array}{@{}l@{}}a\end{array}}`; `x_{\substack{a\\*}}` → `x_{\begin{matrix}a\end{matrix}}`;
`x_{\substack{a\\{}}}` → itself; `x_{\substack{\textstyle a\\b}}` → itself;
`x_{\substack{a\\\begin{matrix}b\\c\end{matrix}}}` → `x_{\substack{a\\\substack{b\\c}}}`;
`x_{\begin{subarray}{l}a\\\begin{matrix}b&c\\d&e\end{matrix}\end{subarray}}` →
"`x_{\begin{subarray}{l}`⏎`  a\\`⏎`  \begin{smallmatrix}`⏎`    b & c\\`⏎`    d & e`⏎`  \end{smallmatrix}`⏎`\end{subarray}}`";
`x_{\begin{subarray}{l}a\\\substack{b\\c}\end{subarray}}` →
"`x_{\begin{subarray}{l}`⏎`  a\\`⏎`  \substack{b\\c}`⏎`\end{subarray}}`";
`x_{\substack{a\\\begin{subarray}{l}b\\c\end{subarray}}}` →
"`x_{\substack{a\\\begin{subarray}{l}`⏎`  b\\`⏎`  c`⏎`\end{subarray}}}`";
`\begin{array}{l}\begin{subarray}{l}a\\b\end{subarray}\end{array}` →
"`\enspace\begin{array}{@{}l@{}}\begin{subarray}{l}`⏎`  a\\`⏎`  b`⏎`\end{subarray}\end{array}\enspace`";
`x_{\begin{array}[t]{c}a\\b\end{array}}` → as on main; every existing writer test passes unchanged. ("⏎" is the
editor's line break, `EditorIndent.NewLine`.)

**C7 — nesting** (`probes/nesting.ps1`, `result-nesting-proto.txt`; strict inline, inside `x_{…}`). Nested
`\substack` and `subarray` stop at the same depth as nested `smallmatrix` (the 82nd matrix for Word's matrix limit,
the 254th level for the limit of 255 item levels):

| n | n times `\substack{a\\`, `b`, n times `}` | n times `\begin{subarray}{c}a\\`, `b`, n times `\end{subarray}` | n times `\substack ` then `b` |
|---|---|---|---|
| 70 | converts | converts | `MissingArgument` at 22, `\substack` |
| 85, 130 | `NestingLimit` at 1066 | `NestingLimit` at 1804 (as `smallmatrix`) | the same |
| 300, 2000 | `NestingLimit` at 3302 | `NestingLimit` at 5588 (as `smallmatrix`) | the same |

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C7 | as above | as above | R1–R4 | Automated |
| C8 | `LatexCompletionTests` V1 | 640 commands; `substack` and `mspace` offered, `thinmuskip`, `medmuskip`, `thickmuskip` not; `subarray` among the environments | R5 | Automated |
| C9 | `LatexSuggestionsTests` / `EquationCorrectionTests`: the inputs of 3.2 E | the suggestions (in that order) and corrections stated there | R5 | Automated |
| C10 | Structure-mode find (`LatexFindTests`): the finds and replacements of 3.2 F | as stated | R1 | Automated |
| C11 | `ReferenceConsistencyTests` and `DocumentLinksTests` with the new text | pass | R6 | Automated |
| C12 | The full Core suite | every existing test passes unchanged, except the three of section 4 | R4, R5 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | every differing case has an input holding `\substack`, `\mspace` or `subarray` (the string literals of the new tests) | R5 | Automated (Claude) |
| V2 | Claude: `probes/core-equiv.ps1` with the implementation's Core on `cases-stack.txt`, `cases-mspace.txt`, `cases-extra.txt`, `cases-macros.txt` (with `-Macros` holding the definitions of 3.2 "Macros"); `find-structure.ps1` on `cases-find.txt`; `nesting.ps1`; `suggestions.ps1` (with and without `-Environments`) | the same output as `result-*-proto.txt` | R1–R5 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, new rows | see below | R4 | Automated (Claude, Word checks) |
| W2 | Claude, Word closed, test automation build of the implementation: `probes/stack-storage.ps1` and `probes/stack-editing.ps1` run through `Invoke-OnOwnDesktop.ps1` | `result-stack-storage.txt` and `result-stack-editing.txt` unchanged (`git diff --exit-code` on the two files, which are committed with this spec) | R1, R4 | Automated (Claude) |

W1 rows (`Test-ReadBack` source and expected initial text; inline unless stated; "itself" when the expected text is
the source; "⏎" is the line break written as "`n" in the script). Run with the prototype on 2027-01-02, with R85 and
R86: all pass (`probes/readback-rows.diff.txt`).

| Row | Source | Expected initial text |
|---|---|---|
| R134 | `\sum_{\substack{i<n\\j>0}}a` | itself |
| R135 | `\sum_{\begin{subarray}{c}i<n\\j>0\end{subarray}}a` | `\sum_{\substack{i<n\\j>0}}a` |
| R136 | `\sum_{\begin{subarray}{l}i<n\\j>0\end{subarray}}a`, display | `\sum_{\begin{subarray}{l}`⏎`  i<n\\`⏎`  j>0`⏎`\end{subarray}}a` |
| R137 | `x\begin{subarray}{l}ab\\c\end{subarray}` | `x\begin{subarray}{l}`⏎`  ab\\`⏎`  c`⏎`\end{subarray}` |
| R138 | `x_{\begin{matrix}a\\b\end{matrix}}` | `x_{\substack{a\\b}}` |
| R139 | `a\mspace{3mu}b\mspace{18mu}c` | `a\,b\quad c` |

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

None open. The question below was decided by the human (2027-01-02, as recommended):

- Q1, read-back of stacks in scripts (3.2 D): A, as 3.2 D states. A (the prototype, recommended) writes a one-column matrix of two or more
  lines in a script as `\substack` or `subarray{l}`, which is what LaTeX needs for script-size lines and what is
  usually typed; `x_{\begin{matrix}a\\b\end{matrix}}` then reads back as `x_{\substack{a\\b}}` (R138), and a
  two-line one-column `smallmatrix` inside a `smallmatrix` as `\substack`. B keeps main's read-back there
  (`\begin{matrix}`, `\begin{array}{@{}l@{}}`, `smallmatrix`) and writes `subarray{l}` only in the text-level size
  box, where main refuses the OMML; `\sum_{\substack{i<n\\j>0}}a` then reads back as
  `\sum_{\begin{matrix}`⏎`  i<n\\`⏎`  j>0`⏎`\end{matrix}}a`, which LaTeX sets with text-size lines.
