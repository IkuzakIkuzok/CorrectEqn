# amsmath alignments: `alignat`, `alignedat`, `xalignat`, `flalign` and the multi-line helpers

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-amsmath-alignments
- Branch: agents/amsmath-alignments

---

## 1. Objective

The remaining amsmath alignment environments are all rejected today ("Unsupported environment"):
`alignat`/`alignat*`, `alignedat`, `xalignat`/`xalignat*`, `xxalignat` and `flalign`/`flalign*`. The multi-line
helpers `\displaybreak`, `\raisetag`, `\shoveleft` and `\shoveright`, `\cfrac`'s options `[l]`/`[r]` and `\hdotsfor`
are rejected too. After this task:

- `alignat`, `alignat*` and `alignedat` convert exactly: their column pairs touch, as in LaTeX, because the
  converter leaves out the U+2003 run that `align` puts between pairs. An array whose pairs touch reads back as
  `alignat*` or `alignedat`. Today the writer refuses such OMML.
- `xalignat` and `xalignat*` convert exactly, as `align` and `align*`.
- The constructs Word cannot draw are offered through approximate conversion, with a nearby construct in their place:
  - `flalign`, `flalign*` and `xxalignat`, set as `align` or `align*`;
  - numbered `alignat` and `alignat*`, and `alignedat` with a `\tag` inside it, with more than one pair in a row, set
    as `align`, `align*` and `aligned`;
  - `\cfrac[l]`/`[r]`, set as `\cfrac`;
  - `\hdotsfor`, set as `\ldots` in each cell it spans;
  - `\displaybreak` and `\raisetag`, removed;
  - `\shoveleft` and `\shoveright`, replaced by their argument.

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261227-amsmath-names`, §5, the item "`\root … \of`, `\genfrac`, `\over` and the other infix fractions,
  `\substack`, `subarray`, `\mspace` (task 2); `alignat` and the other environments, `\displaybreak`, `\raisetag`,
  `\shoveleft` / `\shoveright`, `\cfrac[l]`, `\hdotsfor` (task 3).": the part "`alignat` and the other environments, …
  (task 3)". Its Later notes of 2027-01-02 say that only task 2 was resolved.
- `20261212-omml-leaf-commands`, §5 (Non-goals), the item "`\cfrac[…]`, `\sideset`, `\wideparen`, `\utilde`, units'
  `\unitfrac`, other xfrac instances.": the part `\cfrac[…]`.
- `20261214-explicit-spaces`, §5 (Non-goals), the item "Column gaps in `gather`, `cases`, matrices, `array`,
  `alignat`, `flalign`.": the part `alignat`. (`flalign` is only approximated, with `align`'s gaps, so its part is
  not counted as resolved.)
- `20261217-multline-approximation`, §5 (Non-goals), the item "`\shoveleft`, `\shoveright` and `\multlinegap` (still
  rejected as unknown commands).": the parts `\shoveleft` and `\shoveright`.
- `20270101-amsmath-dots`, §5 (Non-goals), the item "`\dots` in text (`\text{…}`), `\textellipsis`, `\hdotsfor`,
  `\And`, …": the part `\hdotsfor`.
- `20270101-amsmath-and`, §5 (Non-goals), the item "Other amsmath commands (`\genfrac`, `\over`, `\substack`, the
  environments of the earlier plan) …": the part "the environments of the earlier plan".

## 2. Requirements

- R1: `alignat`, `alignat*`, `alignedat`, `xalignat` and `xalignat*` take a number of column pairs. They give the OMML
  of 3.2 A in strict and approximate conversion, except as R2 says, and wherever math is read: insertion, paste, the
  LaTeX editor, and find in structure mode.
- R2: `flalign`, `flalign*` and `xxalignat` are rejected in strict conversion, and so are numbered `alignat` and
  `alignat*`, and `alignedat` with a `\tag` inside it, when a row has more than one pair. Approximate conversion sets
  them as 3.2 B says.
- R3: `\cfrac[c]` is `\cfrac`. `\cfrac[l]`, `\cfrac[r]`, `\hdotsfor`, `\displaybreak`, `\raisetag`, `\shoveleft` and
  `\shoveright` are rejected in strict conversion and approximated as 3.2 C and D say. Other `\cfrac` options stay
  errors.
- R4: The writer reads back an `m:eqArr` whose pairs touch as `alignat*` or `alignedat` (3.2 E). Everything else
  reads back as on main.
- R5: Nothing else changes, except as 3.2 F and section 4 say. This covers other commands, errors and their
  positions, approximations, and the conversion output of every input without the new names. The new names become
  known names, so the suggestions and corrections for unknown names near them change as 3.2 F says.
- R6: The LaTeX reference, English and Japanese, describes the new environments and commands (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change.

### 3.2 Behavioural contract

**Sources of the examples.** The prototype results are:

- `probes/result-align-proto.txt`, `result-hints-proto.txt`, `result-dots-proto.txt`, `result-order-proto.txt`,
  `result-writer-proto.txt`, `result-find-proto.txt`, `result-structure-proto.txt` and
  `result-suggestions*-proto.txt`;
- `result-vocabulary-proto.txt`.

They come from `probes/prototype.diff.txt` applied to main c9a1c05. The matching `result-*-main.txt` files are main's
results.

**Notation.**

- "≡" means the same `m:oMath` (`XNode.DeepEquals`) in strict conversion and in approximate conversion.
- Positions count UTF-16 code units from the start of the input.
- "Display" means display math. Everything else is inline.

**Word's layout, probed for this task.** See `docs/WORD-BEHAVIOR.md`, "Column pairs without space between them".

- In an `m:eqArr` without the U+2003 run before every second `&`, Word lets the column pairs touch, as LaTeX's
  `alignat*` does.
- With `m:maxDist`, Word spreads the pairs across the line. Every numbered array needs `m:maxDist`, so numbered
  arrays always spread their pairs.

**A. The environments `alignat`, `alignat*`, `alignedat`, `xalignat` and `xalignat*`.**

*Reading the column count.*

- `\begin{name}{n}` takes n, the number of column pairs. `alignedat` takes `[t]`, `[b]` or `[c]` before `{n}`, as
  `aligned` does, with the same meaning and the same errors for other options. The error detail is
  `alignedat[x]` for the option `[x]`.
- n is read as a raw braced group. Once trimmed it must be 1 to 3 decimal digits with a value from 1 to 999:
  `{ 2 }` ≡ `{2}`, and `{02}` ≡ `{2}`.
- Any other content gives `UnsupportedEnvironment` at the `\begin`, in both modes, with the detail
  `<name>{<group as written>}`. For example: `alignat*{0}`, `alignat*{x}`, `alignat*{}`, `alignat*{1000}`.
- An unbraced n gives `MissingArgument` at the token after `\begin{name}`, in both modes, with the detail `\begin`.
  For example, `\begin{alignat*}2a&=b\end{alignat*}` gives it at 16. So does `\begin{alignat*}[t]{2}…` (at 16),
  because only `alignedat` takes an option.

*Cells.*

- A row holds at most 2n cells. The `&` that would start cell 2n + 1 gives `MisplacedToken` at that `&`, in both
  modes:
  - `\begin{alignat*}{2}a&=b&c&=d&e&=f\end{alignat*}` gives it at 28;
  - `\begin{alignedat}{1}a&=b&c&=d\end{alignedat}` gives it at 24.
- The `&` inside a nested environment counts for that environment only.
- Rows with fewer cells are allowed.

*Rows.*

- The rows follow `align` (for `alignat`, `alignat*`, `xalignat` and `xalignat*`) and `aligned` (for `alignedat`) in
  everything else: cells and relations around `&`, `\\` and its options, colours, fonts, nesting and numbering.
  - `\tag`, `\notag`, `\label` and automatic numbers follow `align` and `align*`. `alignat` and `xalignat` number
    every row, as `align` does.
  - `\tag` in `alignedat` follows `aligned`, except as B says for a `\tag` inside an `alignedat` with more than one
    pair in a row.
- There is one difference from `align`. `alignat`, `alignat*` and `alignedat` put no U+2003 run before the even
  `&` markers (the "pair gap" of task 20261214-explicit-spaces). `xalignat` and `xalignat*` keep it.

*Placement.*

- `alignat`, `alignat*`, `xalignat` and `xalignat*` are display environments, like `align`. They must be the whole
  display equation, and they give the same errors as `align` elsewhere:
  - inline: `MisplacedToken` at the `\begin`;
  - text before them: `DisplayEnvironmentNotAlone` at the `\begin` (`x\begin{alignat*}{2}a&=b\end{alignat*}` gives it
    at 1);
  - text after them: `DisplayEnvironmentNotAlone` at the text after them (at 37 for the same source with `x` after
    it);
  - a selection that does not cover whole paragraphs: `DisplayRequiresWholeParagraph` at the `\begin`.
    `LatexInputReader` detects them as undelimited display equations.
- `alignedat` can stand wherever `aligned` can.

*Equivalences.* Display unless stated. "≡ (approximate)" means that strict conversion fails as stated under B.

| Input | ≡ |
|---|---|
| `\begin{alignat*}{2}a&=b\\c&=d\end{alignat*}` (one pair per row) | `\begin{align*}a&=b\\c&=d\end{align*}` |
| `\begin{alignat}{1}a&=b\\c&=d\end{alignat}` | `\begin{align}a&=b\\c&=d\end{align}` |
| `\begin{alignat}{2}a&=b&c&=d\notag\end{alignat}` | `\begin{alignat*}{2}a&=b&c&=d\end{alignat*}` |
| `\begin{alignat*}{2}a&=b\quad&c&=d\end{alignat*}` | `\begin{align*}a&=b&c&=d\end{align*}` (the `\quad` gives the run `align` puts there) |
| `\begin{alignedat}[b]{2}a&=b\\e&=f\end{alignedat}` (inline) | `\begin{aligned}[b]a&=b\\e&=f\end{aligned}` |
| `\begin{alignedat}[c]{1}a&=b\\e&=f\end{alignedat}` (inline) | `\begin{aligned}a&=b\\e&=f\end{aligned}` |
| `\begin{xalignat}{2}a&=b&c&=d\end{xalignat}` | `\begin{align}a&=b&c&=d\end{align}` |
| `\begin{xalignat*}{2}a&=b&c&=d\end{xalignat*}` | `\begin{align*}a&=b&c&=d\end{align*}` |

*Structure (without the pair gap).* `\begin{alignat*}{2}a&=b&c&=d\end{alignat*}` (display) gives the `m:eqArr` of
`\begin{align*}a&=b&c&=d\end{align*}` without the U+2003 run before the second `&`. It gives no `m:maxDist`, the same
as `align*`. `\begin{alignedat}{2}a&=b&c&=d\end{alignedat}` (inline) gives the `m:eqArr` of the same `aligned`
without that run.

**B. The environments that need approximate conversion.**

*`flalign`, `flalign*` and `xxalignat`.* Strict conversion gives `UnsupportedEnvironment` at the `\begin` with the
name as detail. Approximate conversion reads them as follows and lists the entry below once, in order of position
with the other approximations (kind `Replacement`):

| Environment | Read as | Listed entry |
|---|---|---|
| `flalign` | `align` | `\begin{flalign}` → `\begin{align}` |
| `flalign*` | `align*` | `\begin{flalign*}` → `\begin{align*}` |
| `xxalignat` | `xalignat*` | `\begin{xxalignat}{…}` → `\begin{align*}` |

- The reading covers the pair count, the cell limit, the pair gap and numbering. For `xxalignat`, n and the cell limit
  are as in A.
- `\tag` in `xxalignat` gives `MisplacedToken` at the `\tag`, as amsmath does, because `xxalignat` is never numbered.
  `\begin{xxalignat}{2}a&=b&c&=d\tag{1}\end{xxalignat}` gives it at 29. `\notag` is accepted.
- Examples, display:
  - `\begin{flalign}a&=b&c&=d\end{flalign}` ≡ (approximate) `\begin{align}a&=b&c&=d\end{align}`;
  - `\begin{flalign*}a&=b&c&=d\end{flalign*}` ≡ (approximate) `\begin{align*}…`;
  - `\begin{flalign}a&=b\\c&=d\notag\end{flalign}` ≡ (approximate) `\begin{align}a&=b\\c&=d\notag\end{align}`;
  - `\begin{xxalignat}{2}a&=b&c&=d\end{xxalignat}` ≡ (approximate) `\begin{align*}a&=b&c&=d\end{align*}`;
  - `\begin{xxalignat}{1}a&=b&c&=d\end{xxalignat}` gives, in approximate conversion, `MisplacedToken` at 24.
- They are display environments, like `align`. Approximate conversion gives the same placement errors as A:
  - inline `\begin{flalign*}a&=b\end{flalign*}` gives `MisplacedToken` at 0;
  - display with `x` after it gives `DisplayEnvironmentNotAlone` at 34.
  `LatexInputReader` detects them as undelimited display equations. Strict conversion rejects them first, at the
  `\begin`.

*Numbered `alignat`, `alignat*` and `alignedat`.* This applies when at least one row carries a number (an automatic
number of `alignat`, or a `\tag` inside the environment) and at least one row has more than one `&` marker of its own.
A `\tag` after `\end{alignedat}` does not count: `\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\tag{1}` is exact (the
inner array is not spread, WORD-BEHAVIOR.md), and so is `alignedat` inside a numbered `equation`.

- Strict conversion gives `UnsupportedEnvironment` at the `\begin` with the detail `alignat`, `alignat*` or
  `alignedat`.
  - Strict conversion reports this error once the rows are read. An error in the rows comes first, but this error
    comes before the check of the `\end{…}` name and of text after the environment:
    `\begin{alignat}{2}a&=b&c&=d\end{align}` and `\begin{alignat}{2}a&=b&c&=d\end{alignat}x` give
    `UnsupportedEnvironment` at 0 in strict conversion, and `UnbalancedGroup` at 38 and `DisplayEnvironmentNotAlone`
    at 40 in approximate conversion.
  - The rows with numbers and the rows with several pairs may be different rows:
    `\begin{alignat}{2}a&=b&c&=d\notag\\e&=f\end{alignat}` and
    `\begin{alignat*}{2}a&=b\tag{1}\\c&=d&e&=f\end{alignat*}` are rejected, and so is display
    `\begin{alignedat}{2}a&=b\tag{1}\\c&=d&e&=f\end{alignedat}`.
- Approximate conversion adds the pair gap, the U+2003 run before every even `&` of every row, as `align` does.
  It lists `\begin{alignat}{…}` → `\begin{align}`, `\begin{alignat*}{…}` → `\begin{align*}` or
  `\begin{alignedat}{…}` → `\begin{aligned}` once.
  - The entry's position is the `\begin`, so it is listed in that order with the other approximations.
  - Examples, display:
    - `\begin{alignat}{2}a&=b&c&=d\end{alignat}` ≡ (approximate) `\begin{align}a&=b&c&=d\end{align}`;
    - `\begin{alignat*}{2}a&=b&c&=d\tag{1}\end{alignat*}` ≡ (approximate) `\begin{align*}a&=b&c&=d\tag{1}\end{align*}`;
    - `\begin{alignedat}{2}a&=b&c&=d\tag{1}\end{alignedat}` ≡ (approximate)
      `\begin{aligned}a&=b&c&=d\tag{1}\end{aligned}`.
- Without a number, or with one pair in every row, they are exact (A).
- So strict conversion writes no numbered `alignat`, `alignat*` or `alignedat` array without the pair gaps, which the
  writer refuses (E).

**C. `\cfrac` options.**

- `\cfrac[opt]{a}{b}`: the option is read as a raw optional argument and trimmed.
- `c`: `\cfrac[c]{1}{2+x}`, `\cfrac[ c ]{1}{2+x}` and `\cfrac [c]{1}{2+x}` ≡ `\cfrac{1}{2+x}` (display).
- `l` or `r`:
  - Strict conversion gives `UnsupportedCommand` at the `[` (position 6 in `\cfrac[l]{1}{2+x}`) with the detail
    `\cfrac`. These are main's position and detail.
  - Approximate conversion reads `\cfrac{a}{b}` and lists `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` once. The entry's
    position is the `\cfrac`. Its `Command` and `Original` are both `\cfrac[…]{a}{b}`, so that it is listed apart from
    the style entries of `\cfrac` itself (Command `\cfrac`), which stay as on main: inline `x+\cfrac[l]{1}{2}` lists
    `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` and then `\cfrac` → `\frac` (as inline `x+\cfrac{1}{2}` does on main), and
    `\frac{1}{1+\cfrac[l]{1}{x}}` lists `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` and then `\cfrac` (StyleSizeOnly).
    With the prototype's first form (Command `\cfrac` for both), the list would merge the two entries and hide
    `\cfrac` → `\frac`, also for another, plain `\cfrac` in the equation (found by the second spec review).
  - Examples: `\cfrac[l]{1}{2+\cfrac[r]{1}{x}}` ≡ (approximate) `\cfrac{1}{2+\cfrac{1}{x}}`, listing the one entry;
    inline `x+\cfrac[l]{1}{2}` fails strictly at 8.
- Any other option gives `UnsupportedCommand` at the `[` with the detail `\cfrac`, in both modes, as on main.
  For example: `[x]`, `[]`, `[lr]`, `[L]`.
- An option without its `]` gives `UnclosedOptionalArgument` at the `[` with the detail `\cfrac`, in both modes
  (`\cfrac[`, `\cfrac[l{1}{2}`). Main gives `UnsupportedCommand` there.

**D. `\hdotsfor`, `\displaybreak`, `\raisetag`, `\shoveleft`, `\shoveright`.**

*`\hdotsfor[f]{n}`.*

- Strict conversion gives `UnsupportedCommand` at the first `\hdotsfor` with the detail `\hdotsfor`, wherever it
  stands.
- In approximate conversion, `\hdotsfor` must be the whole content of a cell of a matrix environment: `matrix`,
  `smallmatrix`, the delimited matrices, `array` or `cases`. Spaces around it are allowed. It is not allowed in
  `subarray`.
- n:
  - n is read as a raw argument, braced or a single token, and trimmed. It must be 1 to 3 decimal digits with a value
    from 1 to 999: `\hdotsfor 2` ≡ `\hdotsfor{2}`, and `\hdotsfor{ 2 }` ≡ `\hdotsfor{2}`.
  - Otherwise the error is `MisplacedToken` at the argument: `{0}` and `{x}` at the first character inside the
    braces; a missing argument (`\hdotsfor\end{matrix}`) at the token read as the argument.
- The optional f must be a decimal number (digits with an optional `.`, surrounded by optional spaces), and it is
  dropped. Otherwise the error is `MisplacedToken` at the first character inside the brackets.
- `\hdotsfor` fills its cell and the next n − 1 cells, each with the run of `\ldots`:
  - `\begin{matrix}a&b&c\\d&\hdotsfor{2}\end{matrix}` ≡ (approximate)
    `\begin{matrix}a&b&c\\d&\ldots&\ldots\end{matrix}`;
  - `\begin{matrix}\hdotsfor{2}&c\end{matrix}` ≡ (approximate) `\begin{matrix}\ldots&\ldots&c\end{matrix}`.
- Colour, fonts and style act on those runs as on `\ldots` written in the cells: `\color{red}`, `\textcolor{red}{…}`
  and `\mathbf{…}` around the matrix, a script, and `smallmatrix` (`probes/result-dots-proto.txt`).
- It lists `\hdotsfor{n}` → `\ldots & … & \ldots` (n times `\ldots`, joined by ` & `), kind `Replacement`.
  - The entry's `Command` and `Original` are both `\hdotsfor{<n as trimmed>}`.
  - There is one entry per different trimmed argument text, in order of position
    (`\begin{matrix}a&\hdotsfor{02}\\b&\hdotsfor{2}\end{matrix}` lists `\hdotsfor{02}` and `\hdotsfor{2}`, both →
    `\ldots & \ldots`, as `\mspace` lists each different argument):
    `\begin{matrix}a&b\\\hdotsfor{2}\\c&\hdotsfor{1}\\\hdotsfor{3}\end{matrix}` lists `\hdotsfor{2}`, then
    `\hdotsfor{1}`, then `\hdotsfor{3}`.
- Errors in approximate conversion, all `MisplacedToken` with no detail:
  - text after the argument in the same cell: at that text (`\begin{matrix}\hdotsfor{2}x\end{matrix}`: 26);
  - anything but spaces before it in the cell, text or a command such as `\color{red}`: at the `\hdotsfor`
    (`\begin{matrix}x\hdotsfor{2}\end{matrix}`: 15; `\begin{matrix}a&\color{red}\hdotsfor{1}\end{matrix}`: 27).
    Commands that approximate conversion removes through `LatexApproximations.Entries`, such as `\vspace{…}`, do
    not count (C6);
  - inside a group in the cell: at the `\hdotsfor` (`\begin{matrix}{\hdotsfor{2}}\end{matrix}`: 15);
  - more cells than an `array`'s columns: at the `\hdotsfor` (`\begin{array}{cc}a&\hdotsfor{2}\end{array}`: 19);
  - outside a matrix cell, at the `\hdotsfor`:
    - at the top level (`\hdotsfor{2}`: 0);
    - in `subarray` (at 19);
    - in `\substack` (`x_{\substack{\hdotsfor{1}}}`: 13);
    - in `aligned` (`\begin{aligned}a&\hdotsfor{2}\end{aligned}`: 17).

*Commands removed or replaced.* These become entries of `LatexApproximations.Entries`, the table of the existing
macro-definition approximations, so they behave as `\vspace` and `\hfill` do: anywhere in math, with no check of
where they stand. Strict conversion gives `UnsupportedCommand` at the command with the command as detail.

| Command | Approximate conversion | Listed entry |
|---|---|---|
| `\displaybreak` and `\displaybreak[n]` | removed, with the optional argument (any text) | `\displaybreak` → (empty) |
| `\raisetag{len}` | removed, with its argument | `\raisetag{…}` → (empty) |
| `\shoveleft{x}` | `{x}` | `\shoveleft{x}` → `x` |
| `\shoveright{x}` | `{x}` | `\shoveright{x}` → `x` |

- The entries' definitions are `[1][]{}`, `[1]{}`, `[1]{{#1}}` and `[1]{{#1}}`.
- Examples, display:
  - `\begin{align}a&=b\displaybreak[2]\\c&=d\end{align}` ≡ (approximate) `\begin{align}a&=b\\c&=d\end{align}`;
  - `\begin{align}a&=b\tag{1}\raisetag{2pt}\\c&=d\end{align}` ≡ (approximate)
    `\begin{align}a&=b\tag{1}\\c&=d\end{align}`;
  - `\begin{multline}a\\\shoveleft{b}\\c\end{multline}` ≡ (approximate) `\begin{multline}a\\{b}\\c\end{multline}`;
  - `a\displaybreak b` (inline) ≡ (approximate) `ab`.
- *Order of the list.* Entries of `LatexApproximations.Entries` come before the parser's own entries, as on main
  (`\begin{multline}a\\\vspace{1pt}b\end{multline}` lists `\vspace{…}` first). So
  `\begin{flalign}a&=b\displaybreak\\\cfrac[l]{1}{x}&=d\end{flalign}` lists `\displaybreak`, then `\begin{flalign}`,
  then `\cfrac[…]{a}{b}` (`result-order-proto.txt`).

**E. Read-back (`OmmlLatexWriter`).**

*When an array counts as gapless.*

- An `m:eqArr` counts as gapless when any of its rows has an even alignment marker (the second, fourth and so on
  `&` of the row's math runs, not in normal text) whose character before it, in the same run, is not U+2003. A marker
  that is the first character of its run has no character before it and counts as unpadded; the test runs after the
  writer's normalization, which merges neighbouring math runs of the same properties (L16, section 4).
- When an `m:eqArr` is gapless, every `&` of the array's math runs is a marker. No U+2003 is removed: a U+2003 run
  or character in a cell reads back as `\quad`, as anywhere else.
- Main has a special case for such arrays: an even `&` without U+2003 before it is kept as a literal `&`. Main
  produces that OMML only for `split` and for the OMML of old versions. Main then refuses the array (`m:t`). That
  special case goes away, so `split` with more than one pair in a row reads back as `alignat*` or `alignedat`
  (`probes/structure.ps1`, `result-structure-proto.txt`):
  - display `\begin{split}a&=b&c&=d\end{split}` → "`\begin{alignat*}{2}`⏎`  a &= b & c &= d`⏎`\end{alignat*}`";
  - display `\begin{equation}\begin{split}a&=b&c&=d\end{split}\end{equation}` →
    "`\begin{equation}`⏎`  \begin{alignedat}{2}a &= b & c &= d\end{alignedat}`⏎`\end{equation}`".

  Main refuses both. `split` with one pair per row reads back as on main (`align*`).

*How a gapless array reads back.* n is the largest number of markers in a row, divided by 2 and rounded down, plus 1
(5 markers give 3, as in L13). That is the number of pairs the widest row needs.

- Inline, or not the whole display equation: `\begin{alignedat}{n}…\end{alignedat}`, with the `[t]`/`[b]` option of
  `m:baseJc` as `aligned` has it. It is written as `aligned` is, on one line or one line per row, and coloured or
  styled as `aligned`.
- The whole display equation, not numbered: `\begin{alignat*}{n}…\end{alignat*}`, written as `align*` is.
- Numbered, that is with `m:maxDist` 1 (which the converter writes for every numbered array), as main's writer
  decides it: refused with
  `OmmlNotWritableException`, construct `m:eqArr`. Main refused such OMML with `m:t`. The editor's message quotes the
  construct.

*Arrays that are not gapless* read back as on main: `align`, `align*`, `aligned`, `gather` and the rest.

*Examples.*

- Read-backs of converted sources (`result-align-proto.txt`, "W="). Each converts back to the same OMML ("R=SAME").
  "⏎" is the editor's line break, `EditorIndent.NewLine`.
  - Display `\begin{alignat*}{2}a&=b&cc&=d\\aaa&=bbb&c&=ddd\end{alignat*}` →
    "`\begin{alignat*}{2}`⏎`  a &= b & cc &= d\\`⏎`  aaa &= bbb & c &= ddd`⏎`\end{alignat*}`".
  - Inline `\begin{alignedat}{2}a&=b&c&=d\end{alignedat}` → `\begin{alignedat}{2}a &= b & c &= d\end{alignedat}`.
    The same source, display → "`\begin{alignat*}{2}`⏎`  a &= b & c &= d`⏎`\end{alignat*}`".
  - Inline `x+\begin{alignedat}{2}a&=b&c&=d\\e&=f\end{alignedat}` →
    "`x+\begin{alignedat}{2}`⏎`  a &= b & c &= d\\`⏎`  e &= f`⏎`\end{alignedat}`".
  - Inline `\begin{alignedat}[t]{2}…` → `\begin{alignedat}[t]{2}` followed by the same rows.
  - Display `\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\tag{1}` → itself with spaces around `&`:
    `\begin{alignedat}{2}a &= b & c &= d\end{alignedat}\tag{1}`.
  - Display `\begin{alignat*}{2}&a=b&&c=d\\&aaa=bbb&&c=ddd\end{alignat*}` →
    "`\begin{alignat*}{2}`⏎`  & a=b & & c=d\\`⏎`  & aaa=bbb & & c=ddd`⏎`\end{alignat*}`".
  - Display `\begin{alignat*}{2}a&=b&\quad c&=d\end{alignat*}` →
    "`\begin{alignat*}{2}`⏎`  a &= b & \quad c &= d`⏎`\end{alignat*}`".
  - Display `\begin{alignat*}{3}a&=b&c&=d&e&=f\end{alignat*}` → `alignat*` with `{3}`.
  - Display `\color{red}\begin{alignat*}{2}…` and inline `\textcolor{red}{\begin{alignedat}{2}…}` read back coloured,
    as `align*` and `aligned` do. Inline `\mathbf{\begin{alignedat}{2}…}` reads back with `\mathbf` around each
    cell's content, as `aligned` does.
  - Exact sources that are not gapless read back as `align`, `align*` or `aligned`:
    - `\begin{alignat}{1}a&=b\\c&=d\end{alignat}` → `align`;
    - `\begin{xalignat}{2}a&=b&c&=d\end{xalignat}` → `align`;
    - `\begin{alignat*}{999}a&=b\end{alignat*}` → `align*`;
    - `\begin{alignedat}{2}[t]a&=b\end{alignedat}` (inline) → `\begin{aligned}{}[t]a &= b\end{aligned}`.
- Hand-built OMML (`result-writer-proto.txt`). Each read-back converts to OMML that reads back the same ("again:
  same"):

| Id | OMML (rows of `m:eqArr`; mode) | Main | Read-back |
|---|---|---|---|
| L1 | `a&b&=c` (inline; the OMML of `a\&b&=c` from versions before #37) | refused `m:t` | `\begin{alignedat}{2}a & b &= c\end{alignedat}` |
| L2 | `a&=b&c&=d` (inline) | refused `m:t` | `\begin{alignedat}{2}a &= b & c &= d\end{alignedat}` |
| L3 | `a&=b` U+2003 `&c&=d` (inline) | `aligned` | unchanged |
| L4 | `a&=b&c&=d` (display) | refused | "`\begin{alignat*}{2}`⏎`  a &= b & c &= d`⏎`\end{alignat*}`" |
| L5 | `a&=b` U+2003 `&c&=d`; `e&=f&g&=h` (display) | refused | "`\begin{alignat*}{2}`⏎`  a &= b\quad & c &= d\\`⏎`  e &= f & g &= h`⏎`\end{alignat*}`" |
| L6 | `a&=b&c` (inline) | refused | `\begin{alignedat}{2}a &= b & c\end{alignedat}` |
| L8 | `a&=b` U+2003 `&c&=d`; `e&=f` (display) | `align*` | unchanged |
| L9 | `a&=b&c&=d#(1)` with `m:maxDist` 1 (display) | refused `m:t` | refused `m:eqArr` |
| L10 | `a&=b&c&=d`; `e&=f`, `m:baseJc` `top` (inline) | refused | "`\begin{alignedat}[t]{2}`⏎`  a &= b & c &= d\\`⏎`  e &= f`⏎`\end{alignedat}`" |
| L11 | the run `x+`, then `a&=b&c&=d` (inline) | refused | `x+\begin{alignedat}{2}a &= b & c &= d\end{alignedat}` |
| L12 | `a&&b` (display) | refused | "`\begin{alignat*}{2}`⏎`  a & & b`⏎`\end{alignat*}`" |
| L13 | `&a&&b&&c` (display) | refused | "`\begin{alignat*}{3}`⏎`  & a & & b & & c`⏎`\end{alignat*}`" |
| L14 | `a&=b` U+2003 `&c&=d&e&=f` (display) | refused | "`\begin{alignat*}{3}`⏎`  a &= b\quad & c &= d & e &= f`⏎`\end{alignat*}`" |
| L15 | `a&=b&` U+2003 `c&=d` (display) | refused | "`\begin{alignat*}{2}`⏎`  a &= b & \quad c &= d`⏎`\end{alignat*}`" |
| L16 | the runs `a&=b`, U+2003, `&c&=d` (display) | `align*` | unchanged |
| L17 | the runs `a&=b`, U+2003, `z&c&=d` (inline; what typing `z` after the U+2003 of an `aligned` leaves) | refused | `\begin{alignedat}{2}a &= b\quad z & c &= d\end{alignedat}` |

(L7, `a&=b` U+2003 `&c`, reads back unchanged as `aligned`.)

**F. Vocabulary, suggestions, editor and find.**

*Vocabulary.*

- The environments `alignedat`, `alignat`, `alignat*`, `xalignat` and `xalignat*` become `LatexSymbols.Environments`.
  All of them except `alignedat` also become `LatexSymbols.DisplayEnvironments`.
- `flalign`, `flalign*` and `xxalignat` are read only as B says. They are not added to those sets, the same as
  `multline`.
- The editor's environment list (`result-vocabulary-proto.txt`) becomes
  `Bmatrix Vmatrix align align* alignat alignat* aligned alignedat array bmatrix cases equation equation* gather
  gather* gathered matrix pmatrix smallmatrix split subarray vmatrix xalignat xalignat*`.
- The command list stays at 640 names. `hdotsfor`, `displaybreak`, `raisetag`, `shoveleft` and `shoveright` are not
  offered, because they need approximate conversion.

*Suggestions* (`probes/suggestions.ps1`; the variants are every name one edit away from the new names).

- Command variants (`\hdotsfor`, `\displaybreak`, `\raisetag`, `\shoveleft`, `\shoveright`): all 5143 had no
  suggestion on main. Each now gets the one new name it is near. Examples:
  - `\hdotfor`, `\Hdotsfor` and `\hdotsfr` → `[\hdotsfor]`;
  - `\displaybrak` → `[\displaybreak]`;
  - `\raisetg` → `[\raisetag]`;
  - `\shovelft` → `[\shoveleft]`;
  - `\shoverigt` → `[\shoveright]`.

  None gets a correction, because the corrected text still fails in strict conversion.
- Environment variants (`alignat`, `alignedat`, `xalignat`, `xxalignat`, `flalign`; each written
  `\begin{v}{c}a\end{v}`): 4250 of 4253 change. 4242 of them had no suggestion and now get new names. Examples:
  - `Alignat` and `lignat` → `[alignat]`;
  - `flalig` → `[flalign]`;
  - `alignats` → `[alignat* alignat]`;
  - `flalignn` → `[flalign* flalign]`;
  - `salignat` → `[xalignat alignat]`;
  - `alignt` → `[align* align alignat]`;
  - `falign` → `[align flalign]`.

  Four of the eight that had suggestions (`aligna`, `alignt`, `falign`, `lalign`) keep them in their order, and the
  new names come after them. The other four are the next item.
- Four environment variants lose their correction to `aligned`, because they now have two candidates:
  - `alignad` and `alignet`: `[aligned]` becomes `[alignat aligned]`;
  - `aligneda` and `alignedt`: `[aligned]` becomes `[aligned alignedat]`.

  No other correction changes. No correction is added, because every corrected text (with `{c}`) fails.
- The three variants that are themselves names (`alignat`, `xalignat` and `xxalignat`, with the invalid argument
  `{c}`) keep `[]`.

*Editor and find.*

- Structure-mode find reads the new constructs as their readings do (`result-find-proto.txt`, covers=False):
  - `d` in inline `x+\begin{alignedat}[t]{2}a&=b&c&=d\end{alignedat}` is found at 33 and replaced by `e`;
  - `a` in `\begin{matrix}a&\hdotsfor{2}\end{matrix}` is found at 14;
  - `x` in `\cfrac[l]{1}{x}` is found at 13 and replaced by `y`;
  - `b` in `a\displaybreak b` is found at 15.
- Find text `\hdotsfor{2}` alone cannot be read (`FindUnreadable` at 0).
- A display `alignat*` as the text gives `TextUnreadable` at 0, as `align*` does. The error becomes
  `DisplayRequiresWholeParagraph` (main: `UnsupportedEnvironment`).

### 3.3 Structure

- Project and namespace: `CorrectEqn.Core` only (`Parsing`, `Writing`, `Latex`, `LatexInput.cs`); tests in
  `CorrectEqn.Core.Tests`.
- Relationship to existing code. `prototype.diff.txt` shows one way; its `docs/WORD-BEHAVIOR.md` part is already
  committed with this spec and is not applied again.
  - `LatexParser.Environment` reads the pair count and gives B's approximations. The `&` handling of `Sequence` gets
    the cell limit and the choice of pair gaps. The matrix cell loop calls the `\hdotsfor` reader.
  - `Fraction` reads `\cfrac`'s option. `\tag` is refused in `xxalignat`.
  - The approximation suffix and replacement switches in `LatexParser.cs` get the new entries.
  - `LatexApproximations.Entries` gets the four rows of D.
  - `LatexSymbols` and `LatexInputReader.DisplayEnvironments` get the names of F and A/B.
  - `OmmlLatexWriter.EquationArray` writes E.
  - `OmmlLatexWriterTests.Commands()` gives `alignedat` the argument `{1}`, as it gives `array` `{c}`: see section 4.
- `docs/LATEX-REFERENCE.md` and `docs/LATEX-REFERENCE.ja.md` get the texts of the prototype diff. The items:
  1. The table row "Multi-line" / 「複数行」 becomes:
     "| Multi-line | `align align* alignat alignat* gather gather* equation equation* xalignat xalignat*` (display
     only, as the whole equation); `aligned alignedat gathered split` (anywhere). `&` aligns rows as in LaTeX. |" /
     「| 複数行 | `align align* alignat alignat* gather gather* equation equation* xalignat xalignat*`（別行立てのみ、数式全体として）、`aligned alignedat gathered split`（どこでも）。`&` で LaTeX と同じように位置を揃えます。 |」.
  2. The whole-equation paragraph ("`equation`, `equation*`, `align`, … must each be the whole equation" /
     「`equation`、`equation*`、… は、それぞれ数式全体として書きます。」) lists the new names:
     "`equation`, `equation*`, `align`, `align*`, `alignat`, `alignat*`, `xalignat`, `xalignat*`, `gather` and
     `gather*`, and `multline`, `multline*`, `flalign`, `flalign*` and `xxalignat` in approximate conversion, …" /
     「`equation`、`equation*`、`align`、`align*`、`alignat`、`alignat*`、`xalignat`、`xalignat*`、`gather`、`gather*` と、近似変換での `multline`、`multline*`、`flalign`、`flalign*`、`xxalignat` は、…」.
     The rest of the paragraph is unchanged.
  3. The `\tag` paragraph names `alignedat`: "In `aligned`, `alignedat`, `gathered` and `split`, …" /
     「`aligned`・`alignedat`・`gathered`・`split` の中の…」.
  4. After that paragraph (before "Nested font commands follow LaTeX" / 「書体コマンドの入れ子は」), a new paragraph:
     - EN: "`\begin{alignat}{n}`, `\begin{alignat*}{n}` and `\begin{alignedat}{n}` align their rows like `align`,
       `align*` and `aligned`, in at most n column pairs and with no space between the pairs: write the space you
       want at the start of a pair, as in `a &= b &\quad c &= d`. n is a number from 1 to 999; a row with more than
       2n cells gives an error. `alignedat` accepts `[t]`, `[b]` or `[c]` before `{n}`, as `aligned` does. Word
       spreads the column pairs of an equation with numbers across the line, so `alignat` and `alignat*` with an
       equation number, and `alignedat` with a `\tag` inside it, need approximate conversion when a row has more
       than one pair (see [Approximate conversion](#approximate-conversion)); without numbers, or with one pair in
       every row, they are exact.
       `\begin{xalignat}{n}` and `\begin{xalignat*}{n}` are `align` and `align*` with the same limit on the cells.
       An equation read back into LaTeX shows pairs without space between them as `alignat*` (the whole display
       equation) or `alignedat`, and pairs a `\quad` apart as `align`, `align*` or `aligned`."
     - JA: 「`\begin{alignat}{n}`・`\begin{alignat*}{n}`・`\begin{alignedat}{n}` は、`align`・`align*`・`aligned` と同じように行を揃えます。列の組は n 個までで、組の間に空白は入りません。空白が必要なら、`a &= b &\quad c &= d` のように組の先頭に書いてください。n は 1 から 999 までの数で、2n 個より多いセルのある行はエラーになります。`alignedat` には、`aligned` と同じく `{n}` の前に `[t]`・`[b]`・`[c]` を付けられます。Word は式番号のある数式の列の組を行全体に広げるため、2 組以上ある行を含み、式番号がある `alignat`・`alignat*` と、中に `\tag` を書いた `alignedat` には近似変換が必要です（[近似変換](#近似変換)を参照）。式番号がない場合と、どの行も 1 組以下の場合は、そのまま変換できます。`\begin{xalignat}{n}` と `\begin{xalignat*}{n}` は、セルの数の制限が同じ `align` と `align*` です。数式を LaTeX に戻したときは、間に空白のない組は `alignat*`（別行立ての数式全体のとき）または `alignedat` に、`\quad` 分の間隔のある組は `align`・`align*`・`aligned` になります。」
  5. The sentence "`\cfrac`'s alignment option is not supported." / 「`\cfrac` の配置オプションには対応しません。」 is
     replaced by "`\cfrac[c]{a}{b}` is `\cfrac{a}{b}`; the options `l` and `r` need approximate conversion, and other
     options give an error." / 「`\cfrac[c]{a}{b}` は `\cfrac{a}{b}` と同じです。オプション `l` と `r` には近似変換が必要で、その他のオプションはエラーになります。」.
  6. Approximate conversion, right after the `multline` paragraph ("`multline` and `multline*` are rejected in strict
     conversion. …" / 「`multline` と `multline*` は通常の変換ではエラーになります。…」), five new paragraphs, each
     on its own:
     - EN:
       - "`flalign`, `flalign*` and `xxalignat` are rejected in strict conversion. Word cannot set the first column
         pair flush left and the last flush right, so approximate conversion sets them as `align`, `align*` and
         `align*`, and lists `\begin{flalign}` → `\begin{align}`, `\begin{flalign*}` → `\begin{align*}` or
         `\begin{xxalignat}{…}` → `\begin{align*}` once. As in LaTeX, `\tag` gives an error in `xxalignat`."
       - "`alignat` and `alignat*` with an equation number (from `alignat` or `\tag`), and `alignedat` with a `\tag`
         inside it, are rejected in strict conversion when a row has more than one column pair, because Word spreads
         the pairs of a numbered equation across the line. Approximate conversion sets them as `align`, `align*` and
         `aligned` and lists `\begin{alignat}{…}` → `\begin{align}`, `\begin{alignat*}{…}` → `\begin{align*}` or
         `\begin{alignedat}{…}` → `\begin{aligned}` once."
       - "`\cfrac[l]{a}{b}` and `\cfrac[r]{a}{b}` are rejected in strict conversion, because Word cannot set a
         numerator flush left or right. Approximate conversion centres the numerator, as `\cfrac` does, and lists
         `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` once."
       - "`\hdotsfor{n}` is rejected in strict conversion, because Word cannot draw one row of dots across several
         cells. In approximate conversion it must be alone in a cell of a matrix, `array` or `cases` (not in
         `subarray`); it fills that cell and the next n − 1 cells with low dots, as `\ldots & … & \ldots`, and lists
         each different argument once, such as `\hdotsfor{3}` → `\ldots & \ldots & \ldots`. Its spacing option
         (`\hdotsfor[1.5]{3}`) is dropped."
       - "`\displaybreak` may carry its option (`\displaybreak[4]`), which is removed with it."
     - JA:
       - 「`flalign`・`flalign*`・`xxalignat` は通常の変換ではエラーになります。Word では最初の列の組を左端に、最後の組を右端に寄せられないため、近似変換ではそれぞれ `align`・`align*`・`align*` として変換し、一覧には `\begin{flalign}` → `\begin{align}`、`\begin{flalign*}` → `\begin{align*}`、`\begin{xxalignat}{…}` → `\begin{align*}` を一度だけ表示します。LaTeX と同じく、`xxalignat` の中の `\tag` はエラーになります。」
       - 「式番号（`alignat` の番号または `\tag`）がある `alignat` と `alignat*`、および中に `\tag` を書いた `alignedat` は、2 組以上ある行を含むと、Word が式番号のある数式の列の組を行全体に広げるため、通常の変換ではエラーになります。近似変換ではそれぞれ `align`・`align*`・`aligned` として変換し、一覧には `\begin{alignat}{…}` → `\begin{align}`、`\begin{alignat*}{…}` → `\begin{align*}`、`\begin{alignedat}{…}` → `\begin{aligned}` を一度だけ表示します。」
       - 「`\cfrac[l]{a}{b}` と `\cfrac[r]{a}{b}` は、Word では分子を左端や右端に寄せられないため、通常の変換ではエラーになります。近似変換では `\cfrac` と同じく分子を中央に置き、一覧には `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` を一度だけ表示します。」
       - 「`\hdotsfor{n}` は、Word では複数のセルにまたがる点の並びを描けないため、通常の変換ではエラーになります。近似変換では、行列・`array`・`cases` のセル（`subarray` は除く）にそれだけを書きます。そのセルと続く n − 1 個のセルを `\ldots & … & \ldots` のようにベースライン上の点で埋め、一覧には異なる引数ごとに一度ずつ、`\hdotsfor{3}` → `\ldots & \ldots & \ldots` のように表示します。間隔のオプション（`\hdotsfor[1.5]{3}`）は削除します。」
       - 「`\displaybreak` にはオプション（`\displaybreak[4]`）を付けられ、コマンドと一緒に削除されます。」
  7. The bullet of approximations that ends with "`\vspace{…}` → removed; `\hfill` → removed" /
     「`\vspace{…}` → 削除; `\hfill` → 削除」 gets, at its end, "; `\displaybreak` → removed; `\raisetag{…}` →
     removed; `\shoveleft{x}` → `x`; `\shoveright{x}` → `x`" / 「; `\displaybreak` → 削除; `\raisetag{…}` → 削除;
     `\shoveleft{x}` → `x`; `\shoveright{x}` → `x`」.
  8. Not supported, the item "**Environments**: `multline` (offered through approximate conversion), …" /
     「**環境**: `multline`（近似変換で変換できます）、…」 becomes "**Environments**: `multline`, `flalign`, `flalign*`
     and `xxalignat` (offered through approximate conversion), `eqnarray`, and any environment not listed above." /
     「**環境**: `multline`・`flalign`・`flalign*`・`xxalignat`（近似変換で変換できます）、`eqnarray`、および上の表にない環境」.
- `tools/word-checks/Test-EditorReadBack.ps1` gets rows R140–R145 of section 7 (W1). In its synopsis, "(R1-R139)"
  becomes "(R1-R145)" (`probes/readback-rows.diff.txt`).

## 4. Constraints

- **Compatibility:**
  - No change to the public API, settings, messages or file formats. Targets: net472, C# as now.
  - Inputs convert differently only when they hold the new names, or `\cfrac[`. Those were errors before.
  - Only the arrays of E read back differently.
- **Dependencies:** none added.
- **Do not modify:**
  - anything not named in 3.3, and, in the named files, anything the change does not need;
  - the add-in, the probes and results under `.agents/tasks/`, past specs, `docs/WORD-BEHAVIOR.md`, `README*`,
    `docs/USAGE*`;
  - the paragraph of `docs/LATEX-REFERENCE*.md` that starts "`\iff`, `\implies`, and `\impliedby` include the spaces"
    / 「`\iff`・`\implies`・`\impliedby`」. `ExplicitSpacingTests.ReferenceDocumentsSpaces` checks it word for word.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers. The build uses `-warnaserror`.
  - Code and comments are in English.
  - The Core targets net472 without `System.Index`, so no list patterns.
  - Write U+2026 and U+2003 in code as `\u2026` and `\u2003`, as the parser does.
  - Number parsing is culture-invariant.
  - The pre-commit check for local paths (`.githooks/check-local-paths.sh`) reports, in every tracked file:
    - a letter (not after another letter), a colon and a slash or backslash, as a drive path;
    - exactly two backslashes followed by a name of two or more letters or digits, a backslash and another such name,
      as a network path, also with every backslash doubled (a regular C# string), even in a verbatim string.

    So a row break `\\` followed by a row that starts with two or more letters and then a command (a backslash and
    a name) is reported. The inputs of this spec are not: in `\\aaa&=bbb` the `&` ends the name, and `eq:x` in a
    `\label` has no slash after the colon.
    - Write LaTeX in C# as verbatim strings.
    - Respell any new test input that the rule reports.
    - Never add entries to `.githooks/local-path-allowlist`.
  - From DEVELOPMENT.md, "Design rules": "In lookup tables, write characters that cannot be told apart by eye
    (combining marks, look-alikes of other entries or of ASCII) as `\uXXXX` escapes with the Unicode name in a
    trailing comment."
  - A check script is read by Windows PowerShell 5.1 as ANSI without a BOM, so keep `Test-EditorReadBack.ps1` ASCII.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
    that needs to know where an item ends asks the parser (a throwaway `LatexParser` on the same source) instead of
    keeping its own table; token rules live in `LatexLexer`." The pair count, `\hdotsfor`'s arguments and `\cfrac`'s
    option are read by the parser's handlers, with the existing raw readers (`RawGroup`, `RawArgument`,
    `RawOptionalArgument`).
  - "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
    recorder is null during conversion and is never passed to the parser's probes." `\hdotsfor` is recorded as one
    item, from the command to the end of its argument.
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". All changes
    are in Core.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." W1 and W2 check the read-back from Word.
    - Word merges a row's runs into one run and keeps a U+2003 run separate (WORD-BEHAVIOR.md).
    - E's test for an even marker looks at the character before it in the same run, as main's gap test does. It runs
      after the writer's normalization, which merges neighbouring math runs of the same properties. So a U+2003 run
      of its own before `&c…` (L16) counts as padded, and L16 reads back as `align*`.
  - From DEVELOPMENT.md, "User documentation":
    - describe the current behaviour for users;
    - "Keep one feature per paragraph; start a new paragraph rather than appending to an existing one.";
    - "Use one term per concept in each language";
    - the English and Japanese versions describe the same behaviour;
    - no release-note wording.
  - From DEVELOPMENT.md, the LaTeX reference checks (`ReferenceConsistencyTests` C1–C6) must pass with the new text.
    Names in Supported work in strict conversion; names in Not supported fail there; approximate pairs match the
    implementation.
- **Existing tests whose expectations change:** the full Core suite was run against the prototype, with the
  reference texts of 3.3: 7602 of 7608 passed. These six failed and change:
  - `ExactCommandTests.UnsupportedCommandsReportDetail`, the row `\cfrac[`: now `UnclosedOptionalArgument` (C).
    Replace the row with `\cfrac[x]{1}{2}`, detail `\cfrac`.
  - `CfracStyleTests.InvalidArgumentsKeepTheirErrors`:
    - the row `\cfrac[l]{1}{x}` is now approximated, so it becomes `\cfrac[x]{1}{x}`, `UnsupportedCommand`;
    - the row `\cfrac[` becomes `UnclosedOptionalArgument`, detail `\cfrac` in both modes
      (`result-hints-proto.txt`).
  - `LatexSuggestionsTests.ReturnsNoSuggestions`, the row `\cfrac[l]{a}{b}`: its reading is now `Approximable`, not
    `Error`. It becomes `\cfrac[x]{a}{b}` with detail `\cfrac` and position 6, whose reading is `Error` with no
    suggestions.
  - `LatexCompletionTests.OffersStrictNamesInOrdinalOrder` and `LatexCompletionTests.FindsEnvironments`: the expected
    environment list (the `environments` field) gains `alignat`, `alignat*`, `alignedat`, `xalignat` and `xalignat*`,
    in the ordinal order of F. The command count stays 640.

  `OmmlLatexWriterTests.EveryCommand` would fail for `\begin{alignedat}a\end{alignedat}` without the change of 3.3:
  its data generator, `Commands()`, writes every non-display environment without arguments. All other tests pass
  unchanged.

  `Compare-ConversionOutputs.ps1 -Readers`, main against the prototype's Core (the inputs read from main's tests),
  gives 6797 inputs, 61173 cases and 23 that differ. All of them have the inputs `\cfrac[`, `\cfrac[l]{1}{x}` or `\cfrac[l]{a}{b}` (`probes/result-compare.txt`).

## 5. Non-goals

- Drawing `flalign`'s flush-left and flush-right pairs, `\cfrac[l]`/`[r]`, `\hdotsfor`'s one dotted line, a page
  break (`\displaybreak`), a raised tag (`\raisetag`), or `multline`'s shoved lines. Word has no layout for them.
- Setting `align*` with `m:maxDist`, so that its pairs spread as in LaTeX. A possible later issue: the writer takes
  `m:maxDist` as the mark of a numbered array.
- Checking where `\displaybreak`, `\raisetag`, `\shoveleft` and `\shoveright` stand (amsmath allows them only in
  some environments). They are removed or replaced anywhere, as `\vspace` and `\hfill` are.
- `\multlinegap`, `\minalignsep`, `\intertext`, `\shortintertext`, `eqnarray`, `\multicolumn`, `\hdotsfor` in
  `subarray` or `\substack`.
- A column limit for `split`, `aligned` or `align`.
- `split` with more than one pair in a row and a `\tag`: strict conversion writes a numbered array without the pair
  gaps, which the writer refuses, as on main (where the refusal names `m:t`; now `m:eqArr`).
- Changing the message for `DisplayEnvironmentNotAlone` or the other placement errors.
- Refactoring the environment reader, `Sequence` or the writer's array code beyond what the change needs.

**Later note (2027-01-02)**: The item "`split` with more than one pair in a row and a `\tag`: …" was checked after the merge of task 20270102-amsmath-alignments and does not hold: the number goes on an outer numbered array and the `split` rows on an inner array without `m:maxDist`, so the writer reads them back as `alignedat{n}` with `\tag` (or inside `equation`, `align` and `gather`) and nothing is refused.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private or internal types and methods. A new partial file of `LatexParser` is allowed.
- How the cell limit and the pair-gap choice reach `Sequence`: fields saved and restored, or parameters.
- How gapless rows are detected and how the numbered-`alignat` rows get their gaps, as long as A, B and E hold.
- The test classes and their names.

## 7. Acceptance criteria

**Sources.**

- Expected values come from the prototype: `probes/result-align-proto.txt`, `result-hints-proto.txt`,
  `result-dots-proto.txt`, `result-order-proto.txt`, `result-writer-proto.txt`, `result-find-proto.txt`,
  `result-suggestions-proto.txt`, `result-suggestions-env-proto.txt` and `result-vocabulary-proto.txt`.
- The matching `result-*-main.txt` files are main's results.
- `result-structure-proto.txt` (`structure.ps1`) holds the OMML of C1's structure rows, the `split` read-backs of
  3.2 E and the `LatexInputReader` results of C11.
- The case files are `cases-align.txt`, `cases-hints.txt`, `cases-dots.txt`, `cases-order.txt`, `cases-writer.txt` and
  `cases-find.txt`.
- The rows added during the spec review (the C3 rows with `\end{align}`, text after `\end{alignat}` and the
  `alignedat` rows, the C5 rows with `\color{red}` and `\hdotsfor{02}`) are at the end of `cases-align.txt` and
  `cases-hints.txt`.

**Notation.**

- Strict inline conversion unless stated; "display" marks display math.
- "A ≡ B": A and B give the same `m:oMath` (`XNode.DeepEquals`) in strict conversion and in approximate conversion.
- "A ≡ B (approximate)": A fails strictly as stated, and the two are equal in approximate conversion.

**C1 — exact environments (theory):** the equivalences of 3.2 A. In addition:

- display `\begin{alignat*}{ 2 }a&=b&c&=d\end{alignat*}` and `\begin{alignat*}{02}…` ≡
  `\begin{alignat*}{2}a&=b&c&=d\end{alignat*}`;
- display `\begin{alignat*}{2}a&=b&c&=d\end{alignat*}` gives one `m:eqArr` without `m:eqArrPr`. Its one `m:e` holds
  only math runs whose texts joined are `a&=b&c&=d`, with no U+2003;
- inline `\begin{alignedat}{2}a&=b&c&=d\end{alignedat}` gives the same `m:eqArr` as the display `alignat*` above;
- display `\begin{xalignat*}{2}a&=b&c&=d\end{xalignat*}` holds U+2003 before the second `&`, as `align*` does.

**C2 — errors of the exact environments (both modes):**

| Input | Mode | Error |
|---|---|---|
| `\begin{alignat*}{2}a&=b&c&=d&e&=f\end{alignat*}` | display | `MisplacedToken` at 28 |
| `\begin{alignedat}{1}a&=b&c&=d\end{alignedat}` | inline | `MisplacedToken` at 24 |
| `\begin{xalignat*}{1}a&=b&c&=d\end{xalignat*}` | display | `MisplacedToken` at 24 |
| `\begin{alignat*}{0}a\end{alignat*}`; `{x}`; `{}`; `{1000}` | display | `UnsupportedEnvironment` at 0, detail `alignat*{0}`; `alignat*{x}`; `alignat*{}`; `alignat*{1000}` |
| `\begin{alignat*}2a&=b\end{alignat*}`; `\begin{alignat*}[t]{2}a&=b\end{alignat*}` | display | `MissingArgument` at 16, detail `\begin` |
| `\begin{alignedat}[x]{1}a&=b\end{alignedat}` | inline | `UnsupportedEnvironment` at 0, detail `alignedat[x]` |
| `\begin{alignat*}{2}a&=b&c&=d\end{alignat*}` | inline | `MisplacedToken` at 0 |
| `\begin{xalignat}{2}a&=b\end{xalignat}` | inline | `MisplacedToken` at 0 |
| `x\begin{alignat*}{2}a&=b\end{alignat*}` | display | `DisplayEnvironmentNotAlone` at 1 |
| `\begin{alignat*}{2}a&=b\end{alignat*}x` | display | `DisplayEnvironmentNotAlone` at 37 |
| `\begin{alignat*}{2}a&=b\end{alignat}` | display | `UnbalancedGroup` at 36 |
| `\begin{alignat*}{999}a&=b\end{alignat*}` | display | converts (≡ `\begin{align*}a&=b\end{align*}`) |

**C3 — approximated environments:**

| Input (display unless stated) | Strict | Approximate (list; ≡) |
|---|---|---|
| `\begin{alignat}{2}a&=b&c&=d\end{alignat}` | `UnsupportedEnvironment` at 0, `alignat` | `\begin{alignat}{…}` → `\begin{align}`; ≡ `\begin{align}a&=b&c&=d\end{align}` |
| `\begin{alignat}{2}a&=b&c&=d\notag\\e&=f\end{alignat}` | the same | `\begin{alignat}{…}` → `\begin{align}`; ≡ `\begin{align}a&=b&c&=d\notag\\e&=f\end{align}` |
| `\begin{alignat*}{2}a&=b&c&=d\tag{1}\end{alignat*}` | `UnsupportedEnvironment` at 0, `alignat*` | `\begin{alignat*}{…}` → `\begin{align*}`; ≡ `\begin{align*}a&=b&c&=d\tag{1}\end{align*}` |
| `\begin{alignat*}{2}a&=b\tag{1}\\c&=d&e&=f\end{alignat*}` | the same | `\begin{alignat*}{…}` → `\begin{align*}` |
| `\begin{alignat}{2}a&=b&c&=d\end{align}` | `UnsupportedEnvironment` at 0, `alignat` | `UnbalancedGroup` at 38 |
| `\begin{alignat}{2}a&=b&c&=d\end{alignat}x` | `UnsupportedEnvironment` at 0, `alignat` | `DisplayEnvironmentNotAlone` at 40 |
| `\begin{alignedat}{2}a&=b&c&=d\tag{1}\end{alignedat}` | `UnsupportedEnvironment` at 0, `alignedat` | `\begin{alignedat}{…}` → `\begin{aligned}`; ≡ `\begin{aligned}a&=b&c&=d\tag{1}\end{aligned}` |
| `\begin{alignedat}{2}a&=b\tag{1}\\c&=d&e&=f\end{alignedat}` | the same | the same entry; ≡ `\begin{aligned}a&=b\tag{1}\\c&=d&e&=f\end{aligned}` |
| `\begin{alignedat}{2}a&=b&c&=d\notag\end{alignedat}`; `\begin{equation}\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\end{equation}` | converts; reads back as "`\begin{alignat*}{2}`⏎`  a &= b & c &= d`⏎`\end{alignat*}`" and as "`\begin{equation}`⏎`  \begin{alignedat}{2}a &= b & c &= d\end{alignedat}`⏎`\end{equation}`" | the same |
| `\begin{xxalignat}{2}a&=b&c&=d\end{xxalignat}` | `UnsupportedEnvironment` at 0, `xxalignat` | `\begin{xxalignat}{…}` → `\begin{align*}`; ≡ `\begin{align*}a&=b&c&=d\end{align*}` |
| `\begin{xxalignat}{2}a&=b&c&=d\notag\end{xxalignat}` | the same | the same entry |
| `\begin{xxalignat}{2}a&=b&c&=d\tag{1}\end{xxalignat}` | the same | `MisplacedToken` at 29 |
| `\begin{xxalignat}{1}a&=b&c&=d\end{xxalignat}` | the same | `MisplacedToken` at 24 |
| `\begin{flalign}a&=b&c&=d\end{flalign}` | `UnsupportedEnvironment` at 0, `flalign` | `\begin{flalign}` → `\begin{align}`; ≡ `\begin{align}a&=b&c&=d\end{align}` |
| `\begin{flalign*}a&=b&c&=d\end{flalign*}` | `UnsupportedEnvironment` at 0, `flalign*` | `\begin{flalign*}` → `\begin{align*}`; ≡ `\begin{align*}a&=b&c&=d\end{align*}` |
| `\begin{flalign}a&=b\\c&=d\notag\end{flalign}` | `UnsupportedEnvironment` at 0, `flalign` | ≡ `\begin{align}a&=b\\c&=d\notag\end{align}` |
| `\begin{flalign*}a&=b\end{flalign*}` (inline) | `UnsupportedEnvironment` at 0, `flalign*` | `MisplacedToken` at 0 |
| `\begin{flalign*}a&=b\end{flalign*}x` | the same | `DisplayEnvironmentNotAlone` at 34 |

**C4 — `\cfrac` options (display unless stated):**

| Input | Strict | Approximate |
|---|---|---|
| `\cfrac[c]{1}{2+x}`; `\cfrac[ c ]{1}{2+x}`; `\cfrac [c]{1}{2+x}` | ≡ `\cfrac{1}{2+x}` | the same |
| `\cfrac[l]{1}{2+x}`; `\cfrac[r]{1}{2+x}` | `UnsupportedCommand` at 6, `\cfrac` | `\cfrac[…]{a}{b}` → `\cfrac{a}{b}`; ≡ `\cfrac{1}{2+x}` |
| `\cfrac[l]{1}{2+\cfrac[r]{1}{x}}` | `UnsupportedCommand` at 6, `\cfrac` | one entry `\cfrac[…]{a}{b}` → `\cfrac{a}{b}`; ≡ `\cfrac{1}{2+\cfrac{1}{x}}` |
| `x+\cfrac[l]{1}{2}` (inline); `x+\cfrac[l]{1}{2}+\cfrac{1}{3}` (inline) | `UnsupportedCommand` at 8, `\cfrac` | `\cfrac[…]{a}{b}` → `\cfrac{a}{b}`, then `\cfrac` → `\frac` |
| `x+\cfrac{1}{2}+\cfrac[l]{1}{3}` (inline) | `UnsupportedCommand` at 21, `\cfrac` | `\cfrac` → `\frac`, then `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` |
| `\frac{1}{1+\cfrac[l]{1}{x}}` (inline) | `UnsupportedCommand` at 17, `\cfrac` | `\cfrac[…]{a}{b}` → `\cfrac{a}{b}`, then `\cfrac` (StyleSizeOnly) |
| `\cfrac[x]{1}{2}`; `[]`; `[lr]`; `[L]` | `UnsupportedCommand` at 6, `\cfrac` | the same error |
| `\cfrac[l{1}{2}`; `\cfrac[` (inline and display) | `UnclosedOptionalArgument` at 6, `\cfrac` | the same error |

**C5 — `\hdotsfor` (strict: `UnsupportedCommand` at the first `\hdotsfor`, detail `\hdotsfor`, for every row):**

| Input (inline unless stated) | Strict position | Approximate |
|---|---|---|
| `\begin{matrix}a&b&c\\d&\hdotsfor{2}\end{matrix}` (display) | 23 | `\hdotsfor{2}` → `\ldots & \ldots`; ≡ `\begin{matrix}a&b&c\\d&\ldots&\ldots\end{matrix}` |
| `\begin{pmatrix}a&b&c\\\hdotsfor{3}\\d&e&f\end{pmatrix}` (display) | 22 | `\hdotsfor{3}` → `\ldots & \ldots & \ldots`; ≡ the same with `\ldots&\ldots&\ldots` |
| `\begin{matrix}\hdotsfor{2}&c\end{matrix}`; `\hdotsfor[2]{2}&c` | 14 | `\hdotsfor{2}` → `\ldots & \ldots`; ≡ `\begin{matrix}\ldots&\ldots&c\end{matrix}` |
| `\begin{matrix}\hdotsfor[1.5]{2}\end{matrix}`; `\hdotsfor 2`; `\hdotsfor{ 2 }` | 14 | ≡ `\begin{matrix}\ldots&\ldots\end{matrix}` |
| `\begin{matrix} \hdotsfor{2} \end{matrix}` | 15 | ≡ `\begin{matrix}\ldots&\ldots\end{matrix}` |
| `\begin{array}{ccc}a&\hdotsfor{2}\end{array}` | 20 | ≡ `\begin{array}{ccc}a&\ldots&\ldots\end{array}` |
| `\begin{smallmatrix}a&\hdotsfor{2}\end{smallmatrix}` | 21 | ≡ `\begin{smallmatrix}a&\ldots&\ldots\end{smallmatrix}` |
| `\begin{cases}a&\hdotsfor{1}\end{cases}` | 15 | `\hdotsfor{1}` → `\ldots`; ≡ `\begin{cases}a&\ldots\end{cases}` |
| the rows of `cases-dots.txt` (colour, `\textcolor`, `\mathbf`, a script, rows before and after) | as in `result-dots-proto.txt` | ≡ the `\ldots` spelling |
| `\begin{matrix}a&b\\\hdotsfor{2}\\c&\hdotsfor{1}\\\hdotsfor{3}\end{matrix}` | 19 | `\hdotsfor{2}`, `\hdotsfor{1}`, `\hdotsfor{3}` in that order |
| `\begin{matrix}\hdotsfor[x]{2}\end{matrix}`; `{0}`; `{x}` | 14 | `MisplacedToken` at 24 |
| `\begin{matrix}\hdotsfor\end{matrix}` | 14 | `MisplacedToken` at 23 |
| `\begin{matrix}\hdotsfor{2}x\end{matrix}` | 14 | `MisplacedToken` at 26 |
| `\begin{matrix}x\hdotsfor{2}\end{matrix}` | 15 | `MisplacedToken` at 15 |
| `\begin{matrix}a&\color{red}\hdotsfor{1}\end{matrix}` | 27 | `MisplacedToken` at 27 |
| `\begin{matrix}a&\hdotsfor{02}\\b&\hdotsfor{2}\end{matrix}` | 16 | `\hdotsfor{02}` → `\ldots & \ldots`, then `\hdotsfor{2}` → `\ldots & \ldots` |
| `\begin{matrix}{\hdotsfor{2}}\end{matrix}` | 15 | `MisplacedToken` at 15 |
| `\begin{array}{cc}a&\hdotsfor{2}\end{array}` | 19 | `MisplacedToken` at 19 |
| `\begin{subarray}{c}\hdotsfor{1}\end{subarray}` | 19 | `MisplacedToken` at 19 |
| `x_{\substack{\hdotsfor{1}}}` | 13 | `MisplacedToken` at 13 |
| `\hdotsfor{2}` | 0 | `MisplacedToken` at 0 |
| `\begin{aligned}a&\hdotsfor{2}\end{aligned}` | 17 | `MisplacedToken` at 17 |

**C6 — removed and replaced commands:**

| Input (display unless stated) | Strict | Approximate |
|---|---|---|
| `\begin{align}a&=b\displaybreak\\c&=d\end{align}`; `\displaybreak[2]`; `\displaybreak[9]` | `UnsupportedCommand` at 17, `\displaybreak` | `\displaybreak` → (empty); ≡ `\begin{align}a&=b\\c&=d\end{align}` |
| `\begin{equation}a=b\displaybreak\end{equation}` | `UnsupportedCommand` at 19 | ≡ `\begin{equation}a=b\end{equation}` |
| `a\displaybreak b` (inline) | `UnsupportedCommand` at 1 | ≡ `ab` |
| `\begin{alignat*}{2}a&=b\\\displaybreak c&=d\end{alignat*}` | `UnsupportedCommand` at 25 | `\displaybreak` → (empty) |
| `\begin{align}a&=b\tag{1}\raisetag{2pt}\\c&=d\end{align}` | `UnsupportedCommand` at 24, `\raisetag` | `\raisetag{…}` → (empty); ≡ `\begin{align}a&=b\tag{1}\\c&=d\end{align}` |
| `a\raisetag{1ex}b` (inline) | `UnsupportedCommand` at 1, `\raisetag` | ≡ `ab` |
| `\begin{multline}a\\\shoveleft{b}\\c\end{multline}` | `UnsupportedEnvironment` at 0, `multline` | `\shoveleft{x}` → `x`, then `\begin{multline}` → `\begin{gather}`; ≡ `\begin{multline}a\\{b}\\c\end{multline}` |
| `\begin{multline*}a\\\shoveright{b+c}\\c\end{multline*}` | `UnsupportedEnvironment` at 0, `multline*` | `\shoveright{x}` → `x`, then `\begin{multline*}` → `\begin{gather*}`; ≡ `\begin{multline*}a\\{b+c}\\c\end{multline*}` |
| `\shoveleft{x}` (inline) | `UnsupportedCommand` at 0, `\shoveleft` | ≡ `{x}` |
| `\begin{align}a&=b\displaybreak\\c&=d\raisetag{2pt}\end{align}` | `UnsupportedCommand` at 17 | `\displaybreak`, then `\raisetag{…}` |
| `\begin{flalign}a&=b\displaybreak\\\cfrac[l]{1}{x}&=d\end{flalign}` | `UnsupportedEnvironment` at 0, `flalign` | `\displaybreak`, `\begin{flalign}`, `\cfrac[…]{a}{b}` in that order |
| `\begin{matrix}\hdotsfor{2}\\\cfrac[r]{1}{x}&\vspace{1pt}\hdotsfor{1}\end{matrix}` (inline) | `UnsupportedCommand` at 14, `\hdotsfor` | `\vspace{…}`, `\hdotsfor{2}`, `\cfrac[…]{a}{b}`, `\cfrac` → `\frac`, `\hdotsfor{1}` in that order |

**C7 — read-back (`OmmlLatexWriter.Write`):**

- The strict results of the "W=" rows of `result-align-proto.txt`: each read-back as stated there, and each converts to
  the same OMML as the source ("R=SAME"), compared as `OmmlLatexWriterTests.RoundTrip` compares. This covers the
  examples of 3.2 E.
- The hand-built OMML of 3.2 E (L1–L17): each read-back or refusal as in its table. Each read-back converts to OMML
  that reads back the same.
- The two `split` sources of 3.2 E: the read-backs stated there, each converting to the same OMML as the source.

Every existing writer test passes unchanged.

**C8 — structure-mode find:** the finds and replacements of 3.2 F (`LatexFindTests`).

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1–C8 | as above | as above | R1–R4 | Automated |
| C9 | `LatexCompletionTests` V1 | 640 commands; the environment list of 3.2 F; `hdotsfor`, `displaybreak`, `raisetag`, `shoveleft`, `shoveright`, `flalign`, `xxalignat` not offered | R5 | Automated |
| C10 | `LatexSuggestionsTests` / `EquationCorrectionTests` with the inputs of 3.2 F, written as the probe writes them (`$\hdotfor$`, `$\begin{alignad}{c}a\end{alignad}$`, …) | the suggestions (in that order) and corrections stated there | R5 | Automated |
| C11 | `ConversionTests.ReaderSelectsModeAndBody` / `ReaderRejectsInvalidSelection` with `\begin{alignat*}{2}a&=b\end{alignat*}`, `\begin{flalign}a&=b\end{flalign}` and `\begin{xxalignat}{1}a&=b\end{xxalignat}` | covering whole paragraphs: display, body unchanged; not covering: `DisplayRequiresWholeParagraph` at 0 (main: inline) | R1, R2 | Automated |
| C12 | `ReferenceConsistencyTests`, `DocumentLinksTests` and `ExplicitSpacingTests` with the new text | pass | R6 | Automated |
| C13 | The full Core suite | every existing test passes unchanged, except the six of section 4 and `Commands()` (3.3) | R4, R5 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | every differing case has an input holding a new name, `\cfrac[`, or a string literal of the new tests | R5 | Automated (Claude) |
| V2 | Claude: `probes/core-equiv.ps1` with the implementation's Core on `cases-align.txt`, `cases-hints.txt`, `cases-dots.txt` and `cases-order.txt`; `writer-omml.ps1` on `cases-writer.txt`; `find-structure.ps1` on `cases-find.txt`; `structure.ps1`; `vocabulary.ps1`; `suggestions.ps1`, with and without `-Environments` | the same output as `result-*-proto.txt` | R1–R5 | Automated (Claude) |
| W1 | `Test-EditorReadBack.ps1`, new rows | see below | R4 | Automated (Claude, Word checks) |
| W2 | Claude, with Word closed and a test-automation build of the implementation: `probes/align-storage.ps1` and `probes/align-editing.ps1`, run through `Invoke-OnOwnDesktop.ps1` | `result-align-storage.txt` and `result-align-editing.txt` unchanged: `git diff --exit-code` on the two files, which are committed with this spec; the runs append to `progress-align-*.log`, which Claude restores afterwards | R1, R4 | Automated (Claude) |

W1 rows are below.

- Each row gives the `Test-ReadBack` source and the expected initial text. Sources are inline unless stated.
- "⏎" is the line break written as "`n" in the script.
- The rows were run with the prototype on 2027-01-02, together with R85 and R86, and all passed
  (`probes/readback-rows.diff.txt`).

| Row | Source | Expected initial text |
|---|---|---|
| R140 | `\begin{alignat*}{2}a&=b&cc&=d\\aaa&=bbb&c&=ddd\end{alignat*}`, display | `\begin{alignat*}{2}`⏎`  a &= b & cc &= d\\`⏎`  aaa &= bbb & c &= ddd`⏎`\end{alignat*}` |
| R141 | `x+\begin{alignedat}{2}a&=b&c&=d\end{alignedat}` | `x+\begin{alignedat}{2}a &= b & c &= d\end{alignedat}` |
| R142 | `x+\begin{alignedat}[t]{2}a&=b&c&=d\\e&=f\end{alignedat}` | `x+\begin{alignedat}[t]{2}`⏎`  a &= b & c &= d\\`⏎`  e &= f`⏎`\end{alignedat}` |
| R143 | `\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\tag{1}`, display | `\begin{alignedat}{2}a &= b & c &= d\end{alignedat}\tag{1}` |
| R144 | `\begin{alignat*}{2}a&=b\quad&c&=d\\e&=f&g&=h\end{alignat*}`, display | `\begin{alignat*}{2}`⏎`  a &= b\quad & c &= d\\`⏎`  e &= f & g &= h`⏎`\end{alignat*}` |
| R145 | `\begin{xalignat}{2}a&=b&c&=d\end{xalignat}`, display | `\begin{align}`⏎`  a &= b & c &= d`⏎`\end{align}` |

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

Claude then runs V1 and V2 (section 7). It uses main's Core built outside the repository (`git archive main
CorrectEqn.Core Compatibility`) and the implementation's Core, each copied to a scratch folder before it is loaded.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, then run:

1. `Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1 -Configuration Release`;
2. every script of DEVELOPMENT.md "Story conversion checks", and `Test-EditorReadBack.ps1` with W1 included;
3. W2;
4. a rebuild of the normal Release, and `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None open. The question below was decided by the human (2027-01-02): A, as recommended and as 3.2 B states.

- **Q1: numbered arrays whose rows have more than one column pair** (3.2 B): `alignat` and `alignat*` with an
  equation number, and `alignedat` with a `\tag` inside it (the last was found by the spec review; a `\tag` after
  `\end{alignedat}` is not affected). Word spreads the pairs of every numbered array across the line: `m:maxDist` is
  needed for the number at the right margin, and it spreads the pairs (`docs/WORD-BEHAVIOR.md`). LaTeX keeps them
  touching. Without the pair gaps, the writer cannot read such an array back (3.2 E).
  - A (the prototype, recommended): strict conversion rejects them, and approximate conversion sets them as `align`,
    `align*` and `aligned`, listing `\begin{alignat}{…}` → `\begin{align}` and the others. The user learns that the
    look differs, as for `flalign`, and the result reads back (as `align`, `align*` or `aligned`).
  - B: strict conversion accepts them, sets them as `align`, `align*` and `aligned` (with the pair gaps, so they read
    back as those), and the reference says that numbered `alignat` is drawn as `align`. No approximation notice.

Settled during the spec reviews (no question left for them):

- the `\hdotsfor` entries for `\hdotsfor{02}` and `\hdotsfor{2}`: one entry per different trimmed argument text, as
  the prototype and `\mspace` do (3.2 D);
- the list for `\cfrac[l]`/`[r]` where `\cfrac` itself is approximated: both entries, with the option entry's own
  `Command` (3.2 C), so that no entry hides another;
- the `flalign` part of the `20261214-explicit-spaces` limitation: not counted as resolved (section 1).
