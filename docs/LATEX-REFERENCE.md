# CorrectEqn LaTeX reference

[日本語](LATEX-REFERENCE.ja.md) · [README](../README.md) · [User guide](USAGE.md)

This reference lists the LaTeX that CorrectEqn converts and how it is converted. How to convert is described in the
[user guide](USAGE.md).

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
| Other symbols | `\infty \partial \nabla \forall \exists \emptyset \varnothing \hbar \ell \Re \Im \aleph \angle \prime \dots \ldots \cdots \vdots \ddots`; `\clubsuit \diamondsuit \heartsuit \spadesuit \flat \natural \sharp \wp \surd \triangle \imath \jmath \mathdollar \mathparagraph \mathsection \mathsterling \mathellipsis \tcohm \tcmu \tcperthousand \tcpertenthousand \tccelsius \tccentigrade \tcdegree \cdotp \colon \dotsb \dotsi \dotsm \dotsc \dotso \hdots` |
| AMS symbols | All `amssymb` symbols except those listed under "Not supported" |
| Escaped characters | `\{ \} \# \% \& \_ \$`, and backslash + vertical bar (= `\Vert`) |
| Spacing | `\, \: \; \! \quad \qquad ~ \thinspace \medspace \thickspace \negthinspace \negmedspace \negthickspace \nobreakspace \enspace \mspace{…}`, and backslash + space |
| Fractions | `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom \genfrac`; between numerator and denominator `\over \atop \above \overwithdelims \atopwithdelims \abovewithdelims \choose \brace \brack` |
| Boxes | `\boxed{…}` |
| Cancellation | `\cancel{…} \bcancel{…} \xcancel{…}` |
| Negation | `\not` only where a negated character exists, e.g. `\not=` `\not\in` `\not\subseteq`; others such as `\not\leqslant` are rejected because Word cannot overlay the slash. |
| Roots | `\sqrt{x}`, `\sqrt[n]{x}`, `\root n\of x` (`\leftroot` and `\uproot` in the degree need approximate conversion) |
| Scripts | `x^a`, `x_a`, `x_a^b`, scripts without a base (`{}^{14}C`), and `\prescript{sup}{sub}{base}` |
| Large operators | `\sum \prod \coprod \int \iint \iiint \oint \bigcup \bigcap \bigoplus \bigotimes`, with limits and `\limits` / `\nolimits`; `\bigodot \bigsqcup \biguplus \bigvee \bigwedge \iiiint`; corner scripts with `\sideset{_a^b}{_c^d}\sum` |
| Functions | `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \coth \log \ln \lg \exp \dim \ker \deg \arg \hom`, `\operatorname{…}` |
| Functions with limits | `\lim \max \min \sup \inf \liminf \limsup \Pr \det \gcd \injlim \projlim`, `\operatorname*{…}` (also `\operatornamewithlimits{…}`); limits go below and above the name in display style and beside it otherwise, unless `\limits` or `\nolimits` follows |
| Delimiters | `\left … \middle … \right` (growing), `\big \Big \bigg \Bigg` and their `l` / `r` / `m` variants (shown at normal size); `\ab(…)` (physics2; also `[ ] \{ \} < > \lbrace \langle \vert \Vert`, vertical bar and backslash + vertical bar; `\ab*`, `\ab\big` … `\ab\Biggg`), `\pab \bab \Bab \vab \aab \Vab` |
| Delimiter characters | `( ) [ ] / . \{ \} \langle \rangle \lfloor \rfloor \lceil \rceil \lvert \rvert \lVert \rVert \vert \Vert`, the vertical bar, and backslash + vertical bar; `\lbrace \rbrace \backslash` |
| Accents | `\hat \widehat \bar \tilde \widetilde \vec \dot \ddot \acute \grave \breve \check`; `\mathring \dddot \ddddot`; `\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` |
| Over/under | `\overline \underline \overbracket \underbracket \overparen \underparen \overbrace{…}^{…} \underbrace{…}_{…} \overset \stackrel \underset \overrightarrow \overleftarrow \overleftrightarrow \underrightarrow \underleftarrow \underleftrightarrow` |
| Modulo | `\bmod \pmod{n} \mod{n} \pod{n}` |
| Phantoms | `\phantom \hphantom \vphantom \mathstrut \smash \mathrlap` |
| Math groups | `\ensuremath{…}` |
| Color | `\color{spec}`, `\textcolor{spec}{x}`; xcolor base names: red, green, blue, brown, lime, orange, pink, purple, teal, violet, cyan, magenta, yellow, olive, black, darkgray, gray, lightgray, white; models `rgb`, `RGB`, `HTML`, `gray` via `[model]{values}` |
| Fonts | `\mathrm \mathit \mathbf \mathsf \mathtt \mathbb \mathcal \mathfrak \boldsymbol \bm \mathnormal` |
| Text | `\text{…} \textrm{…} \mbox{…} \textbf{…} \textit{…}` (spaces kept) |
| Matrices | `matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix smallmatrix array` (`l c r`, `*{n}{…}`, `[t]`/`[b]`/`[c]`, `@{}` at the edges) |
| Stacks | `\substack{…}`, `subarray` (`{c}` or `{l}`) |
| Cases | `cases` (left-aligned columns, growing brace) |
| Multi-line | `align align* alignat alignat* gather gather* equation equation* xalignat xalignat*` (display only, as the whole equation); `aligned alignedat gathered split` (anywhere). `&` aligns rows as in LaTeX. |
| Numbering | `\tag{…} \tag*{…} \notag \nonumber \label{…}` |
| Math styles | `\displaystyle \textstyle \scriptstyle \scriptscriptstyle` |

`equation`, `equation*`, `align`, `align*`, `alignat`, `alignat*`, `xalignat`, `xalignat*`, `gather` and `gather*`, and
`multline`, `multline*`, `flalign`, `flalign*` and `xxalignat` in approximate conversion, must each be the whole equation: only `\color` can come before the environment, and nothing after it. Write
a period or comma that ends the equation inside the environment, before `\end`, as in
`\begin{equation}x=1.\end{equation}`. Text before or after the environment, a second environment, or an environment
inside another command such as `\frac` gives an error. How a selection becomes a display equation is described in the
user guide ([Inline and display equations](USAGE.md#inline-and-display-equations)).

In `aligned`, `alignedat`, `gathered` and `split`, `\tag` and `\tag*` work only when the environment is the whole display
equation: nothing else in the equation may produce a math item. Braces, `\label` and `\color` produce none, nor
does a `\textcolor` or font command around the environment; symbols, text, spaces such as `\,` and `\quad`,
`\mathstrut` and a second environment do, and with them the `\tag` gives an error.

`\begin{alignat}{n}`, `\begin{alignat*}{n}` and `\begin{alignedat}{n}` align their rows like `align`, `align*` and `aligned`, in at most n column pairs and with no space between the pairs: write the space you want at the start of a pair, as in `a &= b &\quad c &= d`. n is a number from 1 to 999; a row with more than 2n cells gives an error. `alignedat` accepts `[t]`, `[b]` or `[c]` before `{n}`, as `aligned` does. Word spreads the column pairs of an equation with numbers across the line, so `alignat` and `alignat*` with an equation number, and `alignedat` with a `\tag` inside it, need approximate conversion when a row has more than one pair (see [Approximate conversion](#approximate-conversion)); without numbers, or with one pair in every row, they are exact. `\begin{xalignat}{n}` and `\begin{xalignat*}{n}` are `align` and `align*` with the same limit on the cells. An equation read back into LaTeX shows pairs without space between them as `alignat*` (the whole display equation) or `alignedat`, and pairs a `\quad` apart as `align`, `align*` or `aligned`.

Nested font commands follow LaTeX: the inner command wins, while `\boldsymbol` / `\bm` add bold.
Digits in `\mathit` stay upright, and `\mathnormal` digits are not old-style: Word has no such digits.

`\!`, `\negthinspace`, `\negmedspace`, and `\negthickspace` are ignored because Word equations have no negative space.

`\mspace{…}` takes a width in mu (18mu is 1 em). 3mu, 4mu, 5mu, 9mu, 18mu and 36mu give the spaces of `\,`, `\:`, `\;`, `\enspace`, `\quad` and `\qquad`; `\mspace{\thinmuskip}`, `\mspace{\medmuskip}` and `\mspace{\thickmuskip}` stand for 3mu, 4mu and 5mu, also after a factor, as in `\mspace{6\thinmuskip}` (18mu). Stretch and shrink (`plus …`, `minus …`) are ignored, because Word sets an equation at its natural width. A width of zero or less gives no space, as `\!` does. Other widths need approximate conversion.

A `,` or `;` in display or text style is followed by a thin space when another math item follows it in the same group, cell, or equation (spacing commands, `\label`, `\color`, `\tag`, and style switches are skipped when looking for it). No space is added in script or scriptscript style, or at the end of a group, cell, equation, `\left…\right` part, or large-operator operand. Write `{,}` or `{;}` to suppress the space, as in `1{,}5`. Other spacing between math items is left to Word, except as described in the next three paragraphs.

Word spaces a few symbols differently from LaTeX, so the add-in corrects them: `:` is spaced as a relation as in LaTeX (`f : A \to B`, `x := y`; `\colon` stays a punctuation colon), `!` and `\triangle` are spaced as ordinary symbols, and `\xrightarrow` / `\xleftarrow` are spaced as relations. The spaces around `:` and the arrows are inserted as space characters, which you can see and delete in Word. No space is added in script or scriptscript style.

`\iff`, `\implies`, and `\impliedby` include the spaces amsmath puts around their arrows, as `\;` does. In `align`, `align*`, and `aligned`, a `\quad` space separates the column pairs (`a &= b & c &= d`). In `align` and `align*`, LaTeX spreads the pairs across the line; Word shows them a `\quad` apart, or spreads them itself when the rows have equation numbers.

`\And` is an ampersand with the spaces amsmath gives it: a `\;` on each side and, since amsmath makes it a relation, the space of a relation outside those in display and text style (none next to another relation, after an opening bracket or punctuation, before a closing bracket or punctuation, at the start or end of a group, or in script and scriptscript style). Word gives `&` no relation spacing, so these spaces are space characters, as around `:`, and the ampersand and its two `\;` spaces are kept together in a box. In `align`, `aligned` and the other alignment environments this ampersand is not an alignment point. An equation read back into LaTeX shows `\And`.

In `align`, `align*`, `aligned`, `split`, `gather`, `gather*` and `gathered`, and in a display equation with a number or `\tag`, `\&` gives an ampersand and is not an alignment point. In equations converted there by earlier versions of CorrectEqn, such an ampersand was taken as an alignment point and was not shown; write the equation again in the LaTeX Editor.

In the same environments and equations, `\#` gives a `#` that is shown, and the equation number stays after it. In equations converted there by earlier versions of CorrectEqn, such a `#` was not shown, or the rest of the row was shown as part of the number; these equations do not read back to LaTeX, so write them again in the LaTeX Editor.

Brackets, letters, and digits written right after a function name such as `\sin` or `\lim` are spaced as in LaTeX: `\sin(-x)`, `\lim_{x\to0} f(x)`, and `\sin 2x` show no extra gap. In Word they become the function's argument; this only sets the spacing and does not say what the function applies to. In `\sin x, y`, Word still leaves a small gap before the comma.

`\sfrac` and `\nicefrac` produce skewed fractions.

`\over`, `\atop`, `\choose` and the other commands written between numerator and denominator divide the group they stand in, as in LaTeX: everything before the command in the same braces, `\left … \right` part (between `\left`, `\middle` and `\right`), environment cell or equation is the numerator, and everything after it the denominator. `a+b\over c` is the fraction of `a+b` and `c`; write `a+{b\over c}` for `a+\frac{b}{c}`. Only one such command can stand in one group, and a `\color` before it in the same group gives an error, because in LaTeX it would also colour the rule and the denominator. In `\genfrac{l}{r}{t}{s}{a}{b}`, the delimiters l and r are both empty or both given (`.` for none), the rule thickness t is empty (normal rule) or `0pt` (no rule), and the style s is empty or 0 to 3 (display, text, script, scriptscript); `\above` and `\abovewithdelims` take the thickness after the command (`a\above 0pt b`).

`\smash{x}` (or `[tb]`) removes ascent and descent; `[t]` removes only ascent and `[b]` only descent. `\mathrlap{x}` keeps visible content with zero width.

`\mathstrut` is `\vphantom{(}`.

The `mathcomp` symbols `\tcohm` and `\tcmu` are the upright ohm sign (U+2126) and micro sign (U+00B5), and `\tcperthousand`, `\tcpertenthousand`, `\tccelsius` (`\tccentigrade`) and `\tcdegree` are the per mille sign (U+2030), the per ten thousand sign (U+2031), the degree Celsius sign (U+2103) and the degree sign (U+00B0). An equation read back into LaTeX shows these characters, not the commands (the ohm and micro signs inside `\mathrm{…}`).

In an equation read back into LaTeX, `\mathbb{…}`, `\mathcal{…}`, `\mathfrak{…}` and `\mathtt{…}` hold only letters, digits and decimal points between digits; other characters are written outside them, since these fonts do not change them: `\mathbb{A+B}` reads back as `\mathbb{A}+\mathbb{B}`, and `\mathbb{\in}x` as `\in x`. This does not apply inside `\boldsymbol{…}` or `\bm{…}`, nor to `\mathsf{…}`. A function whose name is set in one of these fonts reads back with the whole function inside the command: `\mathcal{\sin x}` reads back as `\mathcal{\sin\mathcal{x}}`.

`\liminf`, `\limsup` and the amsmath names `\injlim` and `\projlim` are the function names “lim inf”, “lim sup”, “inj lim” and “proj lim”, with a thin space (U+2009) in the name. Equations converted by earlier versions of CorrectEqn hold “liminf” and “limsup” without the space; they read back as `\operatorname*{liminf}` (`\operatorname{liminf}` where the limits are beside the name) and keep their look. To give such an equation the new look without moving its limits, change `\operatorname*{liminf}` to `\liminf` and `\operatorname{liminf}` to `\liminf\nolimits` in the LaTeX Editor, and likewise for `limsup`. `\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` are the same accents as `\hat` … `\vec`, and `\hdots` is `\ldots`; an equation read back into LaTeX shows the lowercase accents and `\dots` (or `\ldots`, as described below).

`\dots` chooses its dots from the token after it, as in LaTeX with amsmath. It gives centred dots (like `\cdots`) before `+`, `-`, `*`, `=`, `<`, `>`, `:`, a binary operator or relation command (such as `\times`, `\cdot`, `\le`, `\in`, `\mid`, `\to` or `\implies`), `\not`, `\And`, a large operator (such as `\sum`, `\prod`, `\bigcup` or `\int`), and such a token written as `\boldsymbol{…}` or `\bm{…}`. It gives low dots (like `\ldots`) everywhere else: before `,`, letters, digits, brackets, other commands (also `\xrightarrow`, `\xleftarrow`, `\bigm|`, `\stackrel` and `\overset`, which act as relations), at the end of a group, and as a command's argument written without braces (`\hat\dots`). As in LaTeX, `\neq`, `\ne`, `\cong`, `\notin`, `\bowtie`, `\models` and the vertical arrows `\uparrow`, `\downarrow`, `\Uparrow`, `\Downarrow`, `\updownarrow` and `\Updownarrow` give low dots. Typed relation characters such as `≤` and `→` and the minus sign `−` give centred dots; other typed characters, such as `×`, give low dots. Macros are expanded first, so `\dots` before a macro follows the macro's definition. `\ldots`, `\hdots`, `\mathellipsis`, `\dotsc` and `\dotso` always give low dots, and `\cdots`, `\dotsb`, `\dotsm` and `\dotsi` centred dots. An equation read back into LaTeX shows centred dots as `\cdots`, and low dots as `\dots`, or as `\ldots` where `\dots` would give centred dots (`a+\ldots+b`).

`\DOTSB`, `\DOTSI` and `\DOTSX`, which amsmath puts at the start of a macro's definition to choose the dots before the macro, produce nothing: `\dots` right before `\DOTSB` or `\DOTSI` gives centred dots, and before `\DOTSX` low dots. Written directly in an equation rather than at the start of a macro, `\DOTSB` and `\DOTSI` also give centred dots, where LaTeX gives low dots. They cannot be a command's argument without braces, also through a macro that starts with one (`x^\DOTSB b`); write the argument in braces (`x^{\DOTSB b}`).

The argument of `\operatorname{…}`, `\operatorname*{…}` and `\operatornamewithlimits{…}` is the function's name, set upright as one name. Its characters are kept as typed: `-`, `*` and `'` stay a hyphen, an asterisk and an apostrophe (Word draws them as math signs). Spaces are ignored; to put a space in the name, write `\,` (as in `\operatorname*{arg\,max}`), `\:`, `\;`, `\ `, `~`, `\enspace`, `\quad` or `\qquad`. `\{ \} \# \% \& \_ \$` give those characters, and symbols such as `\alpha` and `\backslash` give the symbol. Other commands, `\\` and `^ _ & # $` cannot be used in the name. Equations converted by earlier versions of CorrectEqn hold the argument as typed, commands included (“arg\,max”); they read back with `\backslash` for each backslash and `\ ` for each space (`\operatorname*{arg\backslash,max}`) and keep their look. To give such a name the intended look, write the name again in the LaTeX Editor as it was meant, for example `\operatorname*{arg\,max}` in place of `\operatorname*{arg\backslash,max}`. A name holding `~` or `^` cannot be read back.

In the argument of `\text{…}`, `\textrm{…}`, `\mbox{…}`, `\textbf{…}` and `\textit{…}`, `\& \% \$ \# \_ \{ \}` give those characters and `\textbackslash` gives a backslash; an ampersand written `\&` and a `#` written `\#` are shown in the environments listed above for `\&` too. Everything else in the argument is kept as typed: `%` is a character there, not a comment, and commands such as `\alpha` are kept as typed, backslash included. In equations converted by earlier versions of CorrectEqn, these escapes were kept with their backslash (“a\&b”); they read back with `\textbackslash` for each backslash (`\text{a\textbackslash\&b}`) and keep their look. To give such text the intended look, write it again in the LaTeX Editor as it was meant, for example `\text{a\&b}` in place of `\text{a\textbackslash\&b}`.

The argument of `\tag{…}` and `\tag*{…}` is read the same way: the escapes above give their characters, and everything else is kept as typed, except `$`. Text between `$` signs is set as math, as in LaTeX: `\tag{A}` shows an upright A and `\tag{$A$}` an italic A. Between the `$` signs, write letters, digits, symbols and spacing commands, also in a math font such as `\mathrm{d}` or `\mathbf{A}` or in a color; fractions, scripts, roots, accents, `\left…\right`, size commands such as `\scriptstyle`, and functions such as `\sin` cannot be written there. When the equation has a `\label`, its number cannot hold an ampersand or `#` on its own, such as `\tag{\&}`, `\tag{\&$A$}` or one written between `$` signs (`\tag{$\#$1}`), because Word cannot show it in a reference. In equations converted by earlier versions of CorrectEqn, the number was math, so it reads back between `$` signs (`\tag{$1$}`) and keeps its look; a number holding an ampersand or `#` does not read back. To give such a number the new look, write it again in the LaTeX Editor, for example `\tag{1}` in place of `\tag{$1$}`.

In an equation read back into LaTeX, bold text reads back as `\textbf{…}` and italic text as `\textit{…}`, also when the bold or italic was set in Word. Text that is both bold and italic does not read back to LaTeX, so the LaTeX Editor does not open an equation that holds it.

`\overbracket`, `\underbracket`, `\overparen`, and `\underparen` take labels with `^` for over forms and `_` for under forms, like `\overbrace` and `\underbrace`.

`\prescript{sup}{sub}{base}` places scripts before the base; empty scripts and ordinary scripts after the command are supported.

`\sideset{_a^b}{_c^d}\sum` places scripts at the corners of a large operator (primes such as `{'}` are allowed). Limits written after the `\sideset` operator go above and below it in display style and beside it otherwise, unless `\limits` or `\nolimits` follows. Outside display style `\sideset` needs approximate conversion (see [Approximate conversion](#approximate-conversion)).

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

The style argument s of `\genfrac{l}{r}{t}{s}{a}{b}` sets the style of the whole fraction: 0 works as `\dfrac`, 1 as `\tfrac`, and 2 and 3 as `\scriptstyle` and `\scriptscriptstyle` before the fraction. It is exact or approximated in the same cases as these commands.

`\substack{…}` and `subarray` stack lines in script style in one column, for the limits of large operators such as `\sum_{\substack{0<i<m\\0<j<n}}`. `\substack` and `\begin{subarray}{c}` centre the lines, and `\begin{subarray}{l}` left-aligns them. Lines are separated by `\\`, and `&` gives an error. They are exact or approximated in the same cases as `smallmatrix`.

`array` supports `l c r` columns, nested `*{n}{…}` repetition (up to 255 columns), and vertical position `[t]`/`[b]`/`[c]`. Columns have a 1em gap and outer edges have 0.5em padding, removed by edge `@{}`. Vertical rules, row-start `\hline` and `\cline`, and `@{}` between columns are rejected in strict conversion and dropped in approximate conversion. Other column types and `@{text}` are unsupported.

`\mathrlap[style]{x}` accepts any one of the four style commands (surrounding whitespace is allowed), or an empty option. Other options are rejected by strict conversion and dropped by approximate conversion. `\mathllap` and `\mathclap` need approximate conversion, which loses the overlap but keeps a style switch in their option.

`\cfrac[c]{a}{b}` is `\cfrac{a}{b}`; the options `l` and `r` need approximate conversion, and other options give an error.
## Macro definitions

These rules apply to the macro file that **Insert → LaTeX → Macros** opens (see [Macros](USAGE.md#macros) in the
user guide). An example:

```latex
\newcommand{\R}{\mathbb{R}}
\newcommand\abs[1]{\left|#1\right|}
\DeclareMathOperator{\tr}{tr}
```

The file accepts whitespace, `%` comments, `\newcommand`, `\renewcommand`, and `\DeclareMathOperator` (with `*`, the operator takes limits like `\lim`: below and above in display style, beside it otherwise). The name given to `\DeclareMathOperator` is read as the argument of `\operatorname` (see the paragraph on `\operatorname` above).
Command names contain ASCII letters and are case-sensitive. `\newcommand` and `\renewcommand` accept a name
with or without braces, a `*` (accepted, but it changes nothing), and zero arguments or `[1]`–`[9]` arguments referenced as `#1`–`#9`.
Use `\renewcommand` to replace an existing macro or built-in command; `\newcommand` rejects known names.
Arguments may be braced groups or single tokens. Nested macros expand too, including inside text and tags;
expansion is limited to 1000 calls per selection.

Use `[n][default]` to make the first of the n arguments optional, as in LaTeX:
`\newcommand{\name}[2][D]{(#1|#2)}`. A call `\name[value]{x}` supplies the first argument;
`\name{x}` uses the default. A `[` right after such a macro always starts the optional argument;
write `{[}` for a literal bracket.

Definitions such as `\newcommand` inside a selection are unsupported. `\def`, `\let`,
and `\newenvironment` are not accepted in the file.

## Approximate conversion

Approximate conversion is offered when strict conversion fails; the dialog is described in
[Approximate conversion](USAGE.md#approximate-conversion) in the user guide. It applies the rules below.

Unsupported color specifications are dropped; the dialog warns about this. Commands in the list below that take an argument do not accept optional arguments or star forms. `\mathllap` and `\mathclap` are the exception: a style switch in their optional argument is applied, but the overlap is lost.

Options of `\sfrac[instance]{a}[separator]{b}`, `\nicefrac[font]{a}{b}`, `\overbracket[thickness][height]{x}`, `\underbracket[thickness][height]{x}` are rejected in strict conversion. Approximate conversion drops the options and lists each affected command once. Invalid `\smash` options remain errors in both modes.

A rule thickness other than zero in `\genfrac`, `\above` or `\abovewithdelims` is rejected in strict conversion. Word draws a fraction rule in one thickness only, so approximate conversion draws the normal rule and lists each command once: `\genfrac{…}{…}{…}{…}{a}{b}` → `\genfrac{…}{…}{}{…}{a}{b}`, `\above…` → `\over`, `\abovewithdelims…` → `\overwithdelims…`.

`\leftroot{n}` and `\uproot{n}` in the degree of `\sqrt[…]` or `\root … \of` are rejected in strict conversion. Word cannot move a root's degree, so approximate conversion drops them and lists each command once.

Row spacing `\\[length]` and `\\*[length]` is rejected in strict conversion. Approximate conversion drops the spacing
and lists `\\[…]` → `\\` once, even for multiple rows. Word sets spacing for the whole array rather than individual rows.
An option missing its closing `]` remains an error in both modes.

`\mspace{…}` with a width above zero other than 3mu, 4mu, 5mu, 9mu, 18mu and 36mu is rejected in strict conversion. Approximate conversion uses the nearest of these spaces, or no space when zero is nearer, taking the narrower at a tie, and lists each different argument once, such as `\mspace{2mu}` → `\,` and `\mspace{1mu}` → removed.

In `array`, vertical rules, `\hline`, `\cline`, and `@{}` between columns are rejected in strict conversion. Approximate conversion drops them and lists each kind once, in order of first occurrence.

`multline` and `multline*` are rejected in strict conversion. Approximate conversion sets their lines as the rows of `gather`, all centred (LaTeX sets the first line on the left and the last line on the right), and lists `\begin{multline}` → `\begin{gather}` (or `\begin{multline*}` → `\begin{gather*}`) once. `multline` keeps its one number, on the last line. `\tag`, `\label` and `\notag` may be on any line; `\tag` and `\label` at most once.

`flalign`, `flalign*` and `xxalignat` are rejected in strict conversion. Word cannot set the first column pair flush left and the last flush right, so approximate conversion sets them as `align`, `align*` and `align*`, and lists `\begin{flalign}` → `\begin{align}`, `\begin{flalign*}` → `\begin{align*}` or `\begin{xxalignat}{…}` → `\begin{align*}` once. As in LaTeX, `\tag` gives an error in `xxalignat`.

`alignat` and `alignat*` with an equation number (from `alignat` or `\tag`), and `alignedat` with a `\tag` inside it, are rejected in strict conversion when a row has more than one column pair, because Word spreads the pairs of a numbered equation across the line. Approximate conversion sets them as `align`, `align*` and `aligned` and lists `\begin{alignat}{…}` → `\begin{align}`, `\begin{alignat*}{…}` → `\begin{align*}` or `\begin{alignedat}{…}` → `\begin{aligned}` once.

`\cfrac[l]{a}{b}` and `\cfrac[r]{a}{b}` are rejected in strict conversion, because Word cannot set a numerator flush left or right. Approximate conversion centres the numerator, as `\cfrac` does, and lists `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` once.

`\hdotsfor{n}` is rejected in strict conversion, because Word cannot draw one row of dots across several cells. In approximate conversion it must be alone in a cell of a matrix, `array` or `cases` (not in `subarray`); it fills that cell and the next n − 1 cells with low dots, as `\ldots & … & \ldots`, and lists each different argument once, such as `\hdotsfor{3}` → `\ldots & \ldots & \ldots`. Its spacing option (`\hdotsfor[1.5]{3}`) is dropped.

`\displaybreak` may carry its option (`\displaybreak[4]`), which is removed with it.

`\sideset` draws its operator at display size, as amsmath does. Where Word cannot (inline math, fractions in text style, scripts), strict conversion rejects it; approximate conversion keeps Word's operator size and lists `\sideset` with "(operator size not applied)".

- `\shortmid` → `\mid`; `\shortparallel` → `\parallel`; `\nshortmid` → `\nmid`; `\nshortparallel` → `\nparallel`; `\thicksim` → `\sim`; `\thickapprox` → `\approx`; `\smallsmile` → `\smile`; `\smallfrown` → `\frown`; `\smallsetminus` → `\setminus`; `\varpropto` → `\propto`
- `\varsubsetneq` → `\subsetneq`; `\varsupsetneq` → `\supsetneq`; `\varsubsetneqq` → `\subsetneqq`; `\varsupsetneqq` → `\supsetneqq`; `\lvertneqq` → `\lneqq`; `\gvertneqq` → `\gneqq`; `\lhd` → `\vartriangleleft`; `\rhd` → `\vartriangleright`; `\unlhd` → `\trianglelefteq`; `\unrhd` → `\trianglerighteq`
- `\arrowvert` → `\vert`; `\Arrowvert` → `\Vert`; `\bracevert` → `\vert`; `\lgroup` → `(`; `\rgroup` → `)`; `\ldotp` → `.`; `\smallint` → `\int`; `\idotsint` → `\int\cdots\int`; `\varlimsup` → `\limsup`; `\varliminf` → `\liminf`; `\varinjlim` → `\injlim`; `\varprojlim` → `\projlim`
- `\pmb{x}` → `\boldsymbol{x}`; `\mathpunct{x}` → `x\,`; `\mathord{x}` → `x`; `\mathopen{x}` → `x`; `\mathclose{x}` → `x`; `\tcdigitoldstyle{x}` → `\mathrm{x}`; `\mathclap{x}` → `x`; `\mathllap{x}` → `x`; `\vspace{…}` → removed; `\hfill` → removed; `\displaybreak` → removed; `\raisetag{…}` → removed; `\shoveleft{x}` → `x`; `\shoveright{x}` → `x`

`\dots` before `\hfill` or `\vspace{…}`, which approximate conversion leaves out, chooses its dots from the token after that command. Before `\smallint` and `\pmb{…}`, `\dots` chooses its dots as before their replacements `\int` and `\boldsymbol{…}`: `a\dots\smallint b` gives centred dots, where LaTeX gives low dots.

## Not supported

These are rejected with an error message (“Unsupported command: …” or “Unsupported environment: …”) unless noted.

- **Environments**: `multline`, `flalign`, `flalign*` and `xxalignat` (offered through approximate conversion), `eqnarray`, and any environment not listed above.
- **Array features**: `\multicolumn`; in the column specification, `@{text}`, `!{…}`, `>{…}`, `<{…}`, and the column
  types `p{…}`, `m{…}`, `b{…}`, `w{…}{…}`. These are errors in both conversion modes.
- **Commands**: `\mathop`, and any command not listed above. `\ref`, `\eqref` and `\pageref` are supported only outside math
  (see [References and labels](USAGE.md#references-and-labels) in the user guide), not inside it. `\limits` / `\nolimits` anywhere but after a large operator or a function with limits are rejected as misplaced
  (“This symbol or command is not allowed here.”).
- **Unsupported AMS symbols and optional `latexsym` names**: `\varpropto \smallsmile \smallfrown \shortmid \shortparallel \nshortmid \nshortparallel \thicksim \thickapprox \varsubsetneq \varsupsetneq \varsubsetneqq \varsupsetneqq \lvertneqq \gvertneqq \smallsetminus \nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq \lhd \unlhd \rhd \unrhd`. These are offered through approximate conversion, except the eight negations below. The eight negations `\nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq` require U+0338 COMBINING LONG SOLIDUS OVERLAY, which Word displays as a separate slash instead of an overlay.
- **Other excluded symbols**: `\arrowvert` `\Arrowvert` `\bracevert` (no character of their own); `\lgroup` `\rgroup` `\lmoustache` `\rmoustache` (do not stretch in Word); `\ldotp` (plain period); `\smallint` (size variant); `\idotsint` (not one symbol). These are offered through approximate conversion except `\lmoustache` and `\rmoustache`.
- **Color**: color expressions (e.g. `red!50`), other models, and named-color sets such as dvipsnames / svgnames are unsupported; unsupported color specifications are dropped in approximate conversion. `\definecolor`, `\colorbox` / `\fcolorbox` are unsupported. In `\left … \right`, all delimiters (including `\middle`) use the color at `\left`: Word has one color for the whole delimiter structure, while LaTeX can change it at each delimiter.
- **Fonts**: `\textsf` / `\texttt` are not supported because the font is a document choice.
- **Script font**: `\mathscr` is unsupported because Word shows `\mathcal` and `\mathscr` alike.
- **Packages**: `siunitx`, chemistry packages (`mhchem` etc.), `physics` and physics2 modules other than `ab` (only physics2's `ab` commands are supported).
- **Delimiter sizes**: `\big` … `\Bigg` give the delimiter at normal size (use `\left … \right` for growing delimiters).
- **Very deep nesting**: an equation nested too deeply is rejected (“The equation is nested too deeply.”). Word accepts about 120 levels of fractions, scripts, large operators, `\left … \right` or functions, and about 80 levels of matrices. Apart from these, at most 255 levels of items are read: each item (a character, symbol, command, braced group, `\left … \right` or environment) counts as one level, and the items in a command's arguments or inside a group, `\left … \right` or environment are one level deeper than it (the `x` in `{x}` is at level 2, and in `\frac{x}{y}` at level 3).
