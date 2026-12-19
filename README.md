# CorrectEqn

[日本語](README.ja.md)

A Word add-in that converts LaTeX math into native Word equations.

![Typing LaTeX in Word, selecting it, and pressing LaTeX → Equation turns it into a Word equation](docs/images/demo.gif)

Ribbon buttons, dialogs, error messages, and the page opened by **Help** are in Japanese when Office's display language is Japanese, and in English otherwise.

Select LaTeX text in a document, press **Insert → LaTeX → LaTeX → Equation**, and the selection is replaced by a
Word equation (OMML). The result is an ordinary Word equation: the document does not depend on CorrectEqn, and anyone
can open and edit it later with Word's own equation editor.

## Usage

Conversion works in the main text, footnotes, endnotes, text boxes, headers and footers.
Conversion is not available in comments, in Read Mode, or in documents whose editing is restricted to filling in forms.
Automatic equation numbers are available only in the main text; use `\tag{…}` elsewhere.

1. Type the LaTeX in the document, e.g. `$\frac{a}{b}$` or `\begin{align} x &= 1 \end{align}`.
2. Select it.
3. Press **LaTeX → Equation** on the Insert tab.

With nothing selected, the math around the cursor (`$…$`, `$$…$$`, `\(…\)`, or `\[…\]`) is converted when the cursor
is inside or right after it.

To insert LaTeX written elsewhere, copy it and press **Insert → LaTeX → Paste LaTeX**. The LaTeX on the clipboard
is converted and inserted at the cursor, or replaces the selected text. It is read as plain text, and the
clipboard is left as it is. Everything that can be converted from a selection can be pasted, including
`\ref{…}` / `\eqref{…}`, where conversion is possible, with the same rules for inline and display equations
(below): a display equation needs the cursor in an empty paragraph or the whole paragraph selected. The cursor
cannot be inside an equation or a field. A paste is one undo step, and with Track Changes on the equation is
recorded as an insertion.

To write LaTeX with help for braces, press **Insert → LaTeX → LaTeX Editor**, write the LaTeX, and press
**Ctrl+Enter** (or **Insert**). It is inserted as **Paste LaTeX** inserts the clipboard's text: at the cursor or in
place of the selected text, with the same rules and checks. When it cannot be inserted, the editor stays open
with your text. Typing `{` also types the closing `}` (around the selected text, if any), except for an escaped
brace such as `\{`; typing `}` right before a `}` moves past it, and Backspace between `{` and `}` deletes both.
Typing the `}` that closes `\begin{…}` also types the matching `\end{…}` after the cursor, unless the text
already has an `\end` for it.
**Tab** inserts two spaces at the cursor, or indents every selected line by two spaces, and **Shift+Tab** removes one
level. **Enter** keeps the current line's indentation; between `\begin{…}` and its `\end{…}` it puts the
`\end{…}` on its own line, with an indented line in between. **Ctrl+Tab** moves to the buttons.
With the cursor in an equation (or the equation selected), **LaTeX Editor** opens with that equation written as
LaTeX, and **Ctrl+Enter** (**Replace**) replaces it. Environments are written one row per line, indented by two spaces.
Equation numbers, `\tag` and `\label` are written back too, and a replacement keeps references to the labels it keeps;
it cannot remove a label that is referenced in the document.
Equations with tracked changes, or with parts that cannot be written as LaTeX, cannot be edited this way.
While you type, the line under the text shows the first conversion error and where it is (line and character);
the document-dependent checks, such as undefined labels, are made when inserting.
**Esc** closes the editor without inserting; if it contains text other than spaces, it asks first, and
**No** returns to the text.

After a conversion the caret is placed where you continue writing: right after an inline equation or a reference,
or at the start of the paragraph after a display equation (an empty paragraph is added when there is none).

One conversion is one undo step (“LaTeX → Equation” in Word's undo list). On an error, a message shows the reason and the
place in the input (`⟨here⟩`), and the document is left unchanged.

With Track Changes on, a conversion is recorded as a change: the equation as an insertion and the LaTeX as a
deletion. LaTeX that already has tracked changes, including inserted or deleted paragraph marks, is converted as it
reads with all changes accepted, whichever markup view is shown. Rejecting the conversion later leaves the earlier
changes as they were; only a deletion of your own made just before converting may be joined with the
conversion's and restored with it.

LaTeX with tracked changes is not converted while Track Changes is off, since the conversion would accept the
changes. While Track Changes is on, nothing is converted in the Original view, which would not show the result.

**Insert → LaTeX → Help** opens this page in your browser, as it stands for the installed version.

### Inline and display equations

| Selection | Result |
|---|---|
| `$…$`, `\(…\)` | Inline equation |
| `$$…$$`, `\[…\]` | Display equation |
| `\begin{equation}…\end{equation}` (also `equation*`, `align`, `align*`, `gather`, `gather*`) | Display equation |
| No delimiters, whole paragraph selected | Display equation |
| No delimiters, part of a paragraph selected | Inline equation |

When pasting, a cursor in an empty paragraph counts as the whole paragraph selected.

An inline equation converted or pasted right next to another equation, with nothing between them, joins it:
Word makes the two one equation. Word also joins two equations when the text between them is deleted later. Leave
a space or other text between equations that should stay separate.

A display equation occupies its own paragraph, so it must be converted by selecting the whole paragraph (or
paragraphs). The paragraph's style and formatting are kept.

### Equation numbers

- Rows of `equation`, `align` and `gather` are numbered automatically; `\notag` / `\nonumber` suppress the number
  of a row. Starred environments are not numbered.
- `\tag{X}` gives `(X)`; `\tag*{X}` gives `X`. Both work in any display equation.
- Numbers are placed at the right margin, as in equations numbered in Word itself.
- Automatic numbers are Word `SEQ Equation` fields. They are renumbered in document order after every conversion of an equation with automatic numbers.
  After moving or deleting equations by hand, update them with Word's field update (select all, then F9).

### References

Put `\label{eq:energy}` in a numbered equation row, then select `\ref{eq:energy}` or
`\eqref{eq:energy}` written outside math (or place the caret inside it) and press **Convert**.
These become a Word REF field showing `1` or `(1)`. References can be converted wherever equations can. Convert the labeled equation first:
undefined references and labels already used in the document are refused without changes.
Labels in inline or unnumbered rows are ignored; empty labels are errors. References inside math are not supported.

Place the cursor in a converted equation, or select several equations, and press **Insert → LaTeX → Labels**
to see each numbered row and its decoded label, such as `(2)  eq:energy`, in document order.
Rows without a label appear as `(2)  (no label)`. Select one and press **Add Label...** (also Enter or
double-click) to add a label, using the same rules as `\label`; one undo removes it.
Select a labeled row and press **Copy \eqref** (also Enter or double-click) or **Copy \ref** to copy the reference
and close the window. **Close** or Esc copies nothing.
Only **Add Label...** changes the document; the selection never changes.
A number in parentheses is labeled inside the parentheses, as for `\tag{…}`. For an equation converted
with `\tag*{(A)}`, `\ref` to the added label therefore shows `A`.

Label text is preserved exactly, including case and spaces. Names use the reserved `CEq_` prefix
and a reversible ASCII encoding: lowercase letters and digits stay unchanged; `: - . _` become
`_c _h _d _u`; uppercase letters become `_k` plus the lowercase letter; every other UTF-16 code
unit becomes `_x` plus four hexadecimal digits. The encoded part must fit **36 characters**
(for example, `eq:energy` becomes `CEq_eq_cenergy`). These visible bookmark names appear in
Word's **Bookmark** and **Cross-reference** dialogs. Do not use `CEq_` names for your own bookmarks.

After inserting automatic equation numbers, CorrectEqn updates its equation number fields in
the main text and then its reference fields everywhere in the document (main text, footnotes, endnotes, comments,
text boxes, headers and footers). Equation number fields exist only in the main text. It updates only its exact
field forms; caption fields outside math and other fields are not updated.
References survive saving and reopening the document.

## Supported LaTeX

Whitespace between tokens is ignored, and `%` starts a comment. Characters follow the mapping of the `unicode-math`
package. Other characters (e.g. `α`, `→`, Japanese text) are passed through as they are.

| Category | Supported |
|---|---|
| Letters, digits, symbols | `+ - = < > ( ) [ ] , . ; : ! / ' ''` and the vertical bar (`-` becomes a minus sign, `'` a prime) |
| Greek | `\alpha` … `\omega`, `\varepsilon \vartheta \varpi \varrho \varsigma \varphi`, `\Gamma \Delta \Theta \Lambda \Xi \Pi \Sigma \Upsilon \Phi \Psi \Omega` (upright); `\varGamma \varDelta \varTheta \varLambda \varXi \varPi \varSigma \varUpsilon \varPhi \varPsi \varOmega` (italic) |
| Binary operators | `\pm \mp \times \div \cdot \ast \circ \bullet \oplus \ominus \otimes \cap \cup \wedge \land \vee \lor \neg \lnot \setminus`; `\amalg \bigtriangledown \bigtriangleup \dagger \ddagger \odot \oslash \sqcap \sqcup \star \triangleleft \triangleright \uplus \wr \diamond \bigcirc` |
| Relations | `\leq \le \geq \ge \neq \ne \approx \equiv \sim \simeq \cong \propto \ll \gg \subset \subseteq \supset \supseteq \in \notin \ni \perp \parallel \mid`; `\asymp \bowtie \dashv \doteq \frown \smile \models \prec \preceq \succ \succeq \sqsubseteq \sqsupseteq \vdash \owns` |
| Arrows | `\xrightarrow[…]{…} \xleftarrow[…]{…}` (when both labels are present, editing the lower label in Word afterwards does not change the arrow's width); `\to \rightarrow \leftarrow \gets \Rightarrow \Leftarrow \Leftrightarrow \leftrightarrow \longrightarrow \longleftarrow \Longrightarrow \Longleftrightarrow \mapsto \implies \iff \uparrow \downarrow`; `\hookleftarrow \hookrightarrow \leftharpoondown \leftharpoonup \rightharpoondown \rightharpoonup \Longleftarrow \longleftrightarrow \longmapsto \nearrow \nwarrow \searrow \swarrow \Uparrow \Downarrow \updownarrow \Updownarrow \impliedby` |
| Other symbols | `\infty \partial \nabla \forall \exists \emptyset \varnothing \hbar \ell \Re \Im \aleph \angle \prime \dots \ldots \cdots \vdots \ddots`; `\clubsuit \diamondsuit \heartsuit \spadesuit \flat \natural \sharp \wp \surd \triangle \imath \jmath \mathdollar \mathparagraph \mathsection \mathsterling \mathellipsis \cdotp \colon \dotsb \dotsi \dotsm \dotsc \dotso` |
| AMS symbols | All `amssymb` symbols except those listed under "Not supported" |
| Escaped characters | `\{ \} \# \% \& \_ \$`, and backslash + vertical bar (= `\Vert`) |
| Spacing | `\, \: \; \! \quad \qquad ~ \thinspace \medspace \thickspace \negthinspace \negmedspace \negthickspace \nobreakspace \enspace`, and backslash + space |
| Fractions | `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom` |
| Boxes | `\boxed{…}` |
| Cancellation | `\cancel{…} \bcancel{…} \xcancel{…}` |
| Negation | `\not` only where a negated character exists, e.g. `\not=` `\not\in` `\not\subseteq`; others such as `\not\leqslant` are rejected because Word cannot overlay the slash. |
| Roots | `\sqrt{x}`, `\sqrt[n]{x}` |
| Scripts | `x^a`, `x_a`, `x_a^b`, scripts without a base (`{}^{14}C`), and `\prescript{sup}{sub}{base}` |
| Large operators | `\sum \prod \coprod \int \iint \iiint \oint \bigcup \bigcap \bigoplus \bigotimes`, with limits and `\limits` / `\nolimits`; `\bigodot \bigsqcup \biguplus \bigvee \bigwedge \iiiint`; corner scripts with `\sideset{_a^b}{_c^d}\sum` |
| Functions | `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \log \ln \lg \exp \dim \ker \deg \arg \hom`, `\operatorname{…}` |
| Functions with limits | `\lim \max \min \sup \inf \liminf \limsup \Pr \det \gcd`, `\operatorname*{…}`; limits go below and above the name in display style and beside it otherwise, unless `\limits` or `\nolimits` follows |
| Delimiters | `\left … \middle … \right` (growing), `\big \Big \bigg \Bigg` and their `l` / `r` / `m` variants (shown at normal size); `\ab(…)` (physics2; also `[ ] \{ \} < > \lbrace \langle \vert \Vert`, vertical bar and backslash + vertical bar; `\ab*`, `\ab\big` … `\ab\Biggg`), `\pab \bab \Bab \vab \aab \Vab` |
| Delimiter characters | `( ) [ ] / . \{ \} \langle \rangle \lfloor \rfloor \lceil \rceil \lvert \rvert \lVert \rVert \vert \Vert`, the vertical bar, and backslash + vertical bar; `\lbrace \rbrace \backslash` |
| Accents | `\hat \widehat \bar \tilde \widetilde \vec \dot \ddot \acute \grave \breve \check`; `\mathring \dddot \ddddot` |
| Over/under | `\overline \underline \overbracket \underbracket \overparen \underparen \overbrace{…}^{…} \underbrace{…}_{…} \overset \stackrel \underset \overrightarrow \overleftarrow \overleftrightarrow \underrightarrow \underleftarrow \underleftrightarrow` |
| Modulo | `\bmod \pmod{n} \mod{n} \pod{n}` |
| Phantoms | `\phantom \hphantom \vphantom \smash \mathrlap` |
| Math groups | `\ensuremath{…}` |
| Color | `\color{spec}`, `\textcolor{spec}{x}`; xcolor base names: red, green, blue, brown, lime, orange, pink, purple, teal, violet, cyan, magenta, yellow, olive, black, darkgray, gray, lightgray, white; models `rgb`, `RGB`, `HTML`, `gray` via `[model]{values}` |
| Fonts | `\mathrm \mathit \mathbf \mathsf \mathtt \mathbb \mathcal \mathfrak \boldsymbol \bm \mathnormal` |
| Text | `\text{…} \textrm{…} \mbox{…} \textbf{…} \textit{…}` (spaces kept) |
| Matrices | `matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix smallmatrix array` (`l c r`, `*{n}{…}`, `[t]`/`[b]`/`[c]`, `@{}` at the edges) |
| Cases | `cases` (left-aligned columns, growing brace) |
| Multi-line | `align align* gather gather* equation equation*` (display only); `aligned gathered split` (anywhere). `&` aligns rows as in LaTeX. |
| Numbering | `\tag{…} \tag*{…} \notag \nonumber \label{…}` |
| Math styles | `\displaystyle \textstyle \scriptstyle \scriptscriptstyle` |

Nested font commands follow LaTeX: the inner command wins, while `\boldsymbol` / `\bm` add bold.
Digits in `\mathit` stay upright, and `\mathnormal` digits are not old-style: Word has no such digits.

`\!`, `\negthinspace`, `\negmedspace`, and `\negthickspace` are ignored because Word equations have no negative space.

A `,` or `;` in display or text style is followed by a thin space when another math item follows it in the same group, cell, or equation (spacing commands, `\label`, `\color`, `\tag`, and style switches are skipped when looking for it). No space is added in script or scriptscript style, or at the end of a group, cell, equation, `\left…\right` part, or large-operator operand. Write `{,}` or `{;}` to suppress the space, as in `1{,}5`. Other spacing between math items is left to Word, except as described in the next two paragraphs.

Word spaces a few symbols differently from LaTeX, so the add-in corrects them: `:` is spaced as a relation as in LaTeX (`f : A \to B`, `x := y`; `\colon` stays a punctuation colon), `!` and `\triangle` are spaced as ordinary symbols, and `\xrightarrow` / `\xleftarrow` are spaced as relations. For this, `:`, `!`, `\triangle`, relations written next to `:`, `\xrightarrow`, or `\xleftarrow` (as in `x := y`), and a sign written right after or before them (as in `x := -1`) are placed in a box (`m:box`). The spaces around `:` and the arrows are inserted as space characters, which you can see and delete in Word. No space is added in script or scriptscript style.

`\iff`, `\implies`, and `\impliedby` include the spaces amsmath puts around their arrows, as `\;` does. In `align`, `align*`, and `aligned`, a `\quad` space separates the column pairs (`a &= b & c &= d`). In `align` and `align*`, LaTeX spreads the pairs across the line; Word shows them a `\quad` apart, or spreads them itself when the rows have equation numbers.

Brackets, letters, and digits written right after a function name such as `\sin` or `\lim` are spaced as in LaTeX: `\sin(-x)`, `\lim_{x\to0} f(x)`, and `\sin 2x` show no extra gap. In Word they become the function's argument; this only sets the spacing and does not say what the function applies to. In `\sin x, y`, Word still leaves a small gap before the comma.

`\sfrac` and `\nicefrac` produce skewed fractions.

`\smash{x}` (or `[tb]`) removes ascent and descent; `[t]` removes only ascent and `[b]` only descent. `\mathrlap{x}` keeps visible content with zero width.

`\overbracket`, `\underbracket`, `\overparen`, and `\underparen` take labels with `^` for over forms and `_` for under forms, like `\overbrace` and `\underbrace`.

`\prescript{sup}{sub}{base}` places scripts before the base; empty scripts and ordinary scripts after the command are supported.

`\sideset{_a^b}{_c^d}\sum` places scripts at the corners of a large operator (primes such as `{'}` are allowed). Limits written after the `\sideset` operator go above and below it in display style and beside it otherwise, unless `\limits` or `\nolimits` follows. Outside display style `\sideset` needs approximate conversion (see Approximate conversion).

The environments `aligned` and `gathered` accept `[t]`, `[b]`, or `[c]` after `\begin{…}`:
the first row, last row, or center aligns with the surrounding math. Omitting the option is the same as `[c]`.
Whitespace and comments may precede the option. Other values are errors in both conversion modes.
Where `\\` ends a row, `\\*` is also supported without approximation: Word keeps the equation array on one page.
An optional row-spacing argument is recognized even after whitespace or comments; write `\\ {[}…` when the next row starts with a literal bracket.

`\displaystyle`, `\textstyle`, `\scriptstyle`, and `\scriptscriptstyle` apply through the rest of the enclosing group, argument, matrix cell, or alignment cell. Size changes are preserved, including nested switches. A switch already matching the current style is exact.

Strict conversion rejects a style change that Word cannot reproduce (for fractions, see the exceptions in display math below):

- a fraction in its scope
- a large operator in the scope of a switch to or from display style, unless it has a style of its own there: in a fraction's numerator or denominator, a subscript or superscript (also limits, `\underset`, `\overset` and arrow labels) or a radical's degree, and after `\textstyle` in `\boxed` or in `aligned`, `gathered` or `split`
- `\boxed` or an environment such as a matrix in the scope of a size change
- enlarging scriptscript style by two levels

Approximate conversion applies the available size change and lists whether text size alone, part of the size change, or nothing was applied. Entries are listed once per command and kind.

`\dfrac` / `\dbinom` / `\cfrac` select display style and `\tfrac` / `\tbinom` select text style for the fraction; as in amsmath, the parts of `\cfrac` are in text style, like those of `\dfrac`. They are exact in the matching style; otherwise they follow the same approximation policy. In display math, outside script and scriptscript style, Word draws a fraction inside a fraction or a matrix cell at full size. There `\dfrac`, `\dbinom` and `\cfrac` are exact too (for example the continued fraction `\cfrac{1}{1+\cfrac{1}{x}}`), and so is `\displaystyle` when its scope contains no large operator. A fraction in text style there, such as the inner fraction of `\frac{1}{1+\frac{1}{x}}`, a fraction in a matrix cell, or `\tfrac`, gets its parts at script size as in LaTeX, and `\textstyle` before a fraction there is exact when its scope contains no large operator. `smallmatrix` sets its cells in script style, using Word's default matrix spacing. In scriptscript style it requires approximation and keeps the smaller size; fractions or display-style large operators in its cells may also require approximation.

`array` supports `l c r` columns, nested `*{n}{…}` repetition (up to 255 columns), and vertical position `[t]`/`[b]`/`[c]`. Columns have a 1em gap and outer edges have 0.5em padding, removed by edge `@{}`. Vertical rules, row-start `\hline` and `\cline`, and `@{}` between columns are rejected in strict conversion and dropped in approximate conversion. Other column types and `@{text}` are unsupported.

`\mathrlap[style]{x}` accepts any one of the four style commands (surrounding whitespace is allowed), or an empty option. Other options are rejected by strict conversion and dropped by approximate conversion. `\mathllap` and `\mathclap` need approximate conversion, which loses the overlap but keeps a style switch in their option.

`\cfrac`'s alignment option is not supported.

## Macros

Use **Insert → LaTeX → Macros** to open `%APPDATA%\CorrectEqn\macros.tex` in Notepad. The button creates
the UTF-8 file with commented examples if it is missing. Save your definitions; they are read again on every
conversion, without restarting Word. A missing or empty file leaves conversion unchanged. Definitions apply in
every document, and converted equations contain the expansion, so they do not depend on the file.

```latex
\newcommand{\R}{\mathbb{R}}
\newcommand\abs[1]{\left|#1\right|}
\DeclareMathOperator{\tr}{tr}
```

The file accepts whitespace, `%` comments, `\newcommand`, `\renewcommand`, and `\DeclareMathOperator` (with `*`, the operator takes limits like `\lim`: below and above in display style, beside it otherwise).
Command names contain ASCII letters and are case-sensitive. `\newcommand` and `\renewcommand` accept a name
with or without braces, a `*` (accepted, but it changes nothing), and zero arguments or `[1]`–`[9]` arguments referenced as `#1`–`#9`.
Use `\renewcommand` to replace an existing macro or built-in command; `\newcommand` rejects known names.
Arguments may be braced groups or single tokens. Nested macros expand too, including inside text and tags;
expansion is limited to 1000 calls per selection.

Use `[n][default]` to make the first of the n arguments optional, as in LaTeX:
`\newcommand{\name}[2][D]{(#1|#2)}`. A call `\name[value]{x}` supplies the first argument;
`\name{x}` uses the default. A `[` right after such a macro always starts the optional argument;
write `{[}` for a literal bracket.

If the file has an error, nothing is converted until it is fixed; the message shows the line and the place.

Definitions such as `\newcommand` inside a selection are unsupported. `\def`, `\let`,
and `\newenvironment` are not accepted in the file.

## Approximate conversion

When strict conversion fails, the add-in tries approximate conversion by the rules below. Only a successful result is offered in a Yes/No dialog listing every approximation. Yes inserts it with the usual single undo; No shows the original error. If the retry fails, its error is shown instead. User macros take precedence, and the substitutions also apply to their expansions. Unsupported color specifications are dropped; the dialog warns about this. Commands in the list below that take an argument do not accept optional arguments or star forms. `\mathllap` and `\mathclap` are the exception: a style switch in their optional argument is applied, but the overlap is lost.

Options of `\sfrac[instance]{a}[separator]{b}`, `\nicefrac[font]{a}{b}`, `\overbracket[thickness][height]{x}`, `\underbracket[thickness][height]{x}` are rejected in strict conversion. Approximate conversion drops the options and lists each affected command once. Invalid `\smash` options remain errors in both modes.

Row spacing `\\[length]` and `\\*[length]` is rejected in strict conversion. Approximate conversion drops the spacing
and lists `\\[…]` → `\\` once, even for multiple rows. Word sets spacing for the whole array rather than individual rows.
An option missing its closing `]` remains an error in both modes.

In `array`, vertical rules, `\hline`, `\cline`, and `@{}` between columns are rejected in strict conversion. Approximate conversion drops them and lists each kind once, in order of first occurrence.

`multline` and `multline*` are rejected in strict conversion. Approximate conversion sets their lines as the rows of `gather`, all centred (LaTeX sets the first line on the left and the last line on the right), and lists `\begin{multline}` → `\begin{gather}` (or `\begin{multline*}` → `\begin{gather*}`) once. `multline` keeps its one number, on the last line. `\tag`, `\label` and `\notag` may be on any line; `\tag` and `\label` at most once.

`\sideset` draws its operator at display size, as amsmath does. Where Word cannot (inline math, fractions in text style, scripts), strict conversion rejects it; approximate conversion keeps Word's operator size and lists `\sideset` with "(operator size not applied)".

- `\shortmid` → `\mid`; `\shortparallel` → `\parallel`; `\nshortmid` → `\nmid`; `\nshortparallel` → `\nparallel`; `\thicksim` → `\sim`; `\thickapprox` → `\approx`; `\smallsmile` → `\smile`; `\smallfrown` → `\frown`; `\smallsetminus` → `\setminus`; `\varpropto` → `\propto`
- `\varsubsetneq` → `\subsetneq`; `\varsupsetneq` → `\supsetneq`; `\varsubsetneqq` → `\subsetneqq`; `\varsupsetneqq` → `\supsetneqq`; `\lvertneqq` → `\lneqq`; `\gvertneqq` → `\gneqq`; `\lhd` → `\vartriangleleft`; `\rhd` → `\vartriangleright`; `\unlhd` → `\trianglelefteq`; `\unrhd` → `\trianglerighteq`
- `\arrowvert` → `\vert`; `\Arrowvert` → `\Vert`; `\bracevert` → `\vert`; `\lgroup` → `(`; `\rgroup` → `)`; `\ldotp` → `.`; `\smallint` → `\int`; `\idotsint` → `\int\cdots\int`; `\varlimsup` → `\limsup`; `\varliminf` → `\liminf`
- `\pmb{x}` → `\boldsymbol{x}`; `\mathpunct{x}` → `x\,`; `\mathord{x}` → `x`; `\mathopen{x}` → `x`; `\mathclose{x}` → `x`; `\mathclap{x}` → `x`; `\mathllap{x}` → `x`; `\vspace{…}` → removed; `\hfill` → removed

## Not supported

These are rejected with an error message (“Unsupported command: …” or “Unsupported environment: …”) unless noted.

- **Environments**: `multline` (offered through approximate conversion), `eqnarray`, and any environment not listed above.
- **Array features**: `\multicolumn`; in the column specification, `@{text}`, `!{…}`, `>{…}`, `<{…}`, and the column
  types `p{…}`, `m{…}`, `b{…}`, `w{…}{…}`. These are errors in both conversion modes.
- **Commands**: `\mathop`, and any command not listed above. `\ref` and `\eqref` are supported only outside math
  (see References), not inside it. `\limits` / `\nolimits` anywhere but after a large operator or a function with limits are rejected as misplaced
  (“This symbol or command is not allowed here.”).
- **Unsupported AMS symbols and optional `latexsym` names**: `\varpropto \smallsmile \smallfrown \shortmid \shortparallel \nshortmid \nshortparallel \thicksim \thickapprox \varsubsetneq \varsupsetneq \varsubsetneqq \varsupsetneqq \lvertneqq \gvertneqq \smallsetminus \nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq \lhd \unlhd \rhd \unrhd`. These are offered through approximate conversion, except the eight negations below. The eight negations `\nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq` require U+0338 COMBINING LONG SOLIDUS OVERLAY, which Word displays as a separate slash instead of an overlay.
- **Other excluded symbols**: `\arrowvert` `\Arrowvert` `\bracevert` (no character of their own); `\lgroup` `\rgroup` `\lmoustache` `\rmoustache` (do not stretch in Word); `\ldotp` (plain period); `\smallint` (size variant); `\idotsint` (not one symbol). These are offered through approximate conversion except `\lmoustache` and `\rmoustache`.
- **Color**: color expressions (e.g. `red!50`), other models, and named-color sets such as dvipsnames / svgnames are unsupported; unsupported color specifications are dropped in approximate conversion. `\definecolor`, `\colorbox` / `\fcolorbox` are unsupported. In `\left … \right`, all delimiters (including `\middle`) use the color at `\left`: Word has one color for the whole delimiter structure, while LaTeX can change it at each delimiter.
- **Fonts**: `\textsf` / `\texttt` are not supported because the font is a document choice.
- **Script font**: `\mathscr` is unsupported because Word shows `\mathcal` and `\mathscr` alike.
- **Packages**: `siunitx`, chemistry packages (`mhchem` etc.), `physics` and physics2 modules other than `ab` (only physics2's `ab` commands are supported).
- **Delimiter sizes**: `\big` … `\Bigg` give the delimiter at normal size (use `\left … \right` for growing delimiters).
- **Very deep nesting**: an equation nested too deeply is rejected (“The equation is nested too deeply.”). Word accepts about 120 levels of fractions, scripts, large operators, `\left … \right` or functions, and about 80 levels of matrices. Apart from these, at most 255 levels of items are read: each item (a character, symbol, command, braced group, `\left … \right` or environment) counts as one level, and the items in a command's arguments or inside a group, `\left … \right` or environment are one level deeper than it (the `x` in `{x}` is at level 2, and in `\frac{x}{y}` at level 3).
- **More than one equation per selection**: `$a$ and $b$` is not split into two equations; convert each one separately.
- **Selections with non-text content**: equations, fields and shapes cannot be part of the selection.
  Math inside one table cell can be converted, but a selection cannot cross cell boundaries or contain a table.
  A display equation cannot be converted in a paragraph that holds the anchor of a text box or other floating shape: Word cannot show display math there. Anchor the shape to another paragraph first.
- **Whole-document conversion**: there is no command that finds and converts every `$…$` in a document.
- **Reverse conversion**: Word equation → LaTeX is not supported, and the original LaTeX is not kept in the document.
  Keep the source elsewhere if you need it.

## Requirements

- Windows, Word 2013 or later (desktop, 32- or 64-bit)
- .NET Framework 4.7.2 and the Visual Studio 2010 Tools for Office Runtime (VSTO runtime)

## Installing

1. Download `CorrectEqn-<version>.zip` from the [Releases](https://github.com/IkuzakIkuzok/CorrectEqn/releases) page.
2. Extract the whole zip file (any folder will do).
3. Run `install.cmd` in the extracted folder. When Windows says the publisher cannot be verified, choose **Install**.
4. Restart Word if it is running. The **LaTeX → Equation** button appears on the Insert tab.

Administrator rights are not needed unless .NET Framework 4.7.2 or the VSTO runtime is missing; `setup.exe` then
installs them first. The installer keeps its files in `%LOCALAPPDATA%\CorrectEqn`.

**If installation fails** with "the certificate is not trusted, or the application is not in a trusted location":
Windows marks files downloaded from the internet, and Office refuses such an add-in signed with a self-signed
certificate. `install.cmd` removes the mark from its copy, but the `install.cmd` of release 1.0.0 does not. Right-click
the zip → Properties → General → check **Unblock** → OK, extract it again, and run `install.cmd` again.
If Windows asks whether to run `install.cmd` itself, choose **Run**.

**Updating**: click **Check for Updates** in the LaTeX ribbon group and accept the update, then restart Word to use it.
At Word start, CorrectEqn also checks silently in the background, at most once a day. A newer version changes the
button to **Update Available**; nothing is downloaded until you accept. Turn off **Check at Startup** to disable the
automatic check. Settings and the last check result are saved in `%LOCALAPPDATA%\CorrectEqn\update.json`.
You can still install a newer zip using the same steps above; there is no need to uninstall first, and the zip may
be extracted to a different folder.

**Uninstalling**: Windows Settings → Apps → *CorrectEqn* → Uninstall, then restart Word.
The folder `%LOCALAPPDATA%\CorrectEqn` can be deleted afterwards.

Developers can also build the add-in from source; see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
