# Function operand extent for LaTeX-like spacing

- Status: Approved
- Task ID: 20261214-function-operand
- Branch: agents/function-operand

---

## 1. Objective

A function name (`\sin`, `\lim`, `\operatorname{…}`, …) becomes an OMML `m:func` whose argument `m:e` today holds
only the one atom after the name. Word puts space after the `m:func` and treats a minus right after it as binary, so
`\sin(-x)` shows "sin( − x)", `\lim_{x\to0}f(x)` shows "f (x)", `\det A^{-1}B` and `\sin 2x` show a gap, although LaTeX
sets none of these spaces. Success: these inputs look as in LaTeX in Word, by a rule that only reproduces LaTeX's
spacing and never decides what the function mathematically applies to.

Principle (binding for every decision below): the argument `m:e` is a layout container. Its extent is decided only
from the classes TeX itself uses for spacing (the math atom classes of the source tokens) and from bracket matching.
No visible character is added, removed or reordered, nothing is regrouped across an operator, relation or
punctuation, and where the source does not settle a boundary syntactically, the current (shorter) extent is kept
instead of guessing. One deliberate exception to the class rule: text commands (`\text` and the like) are ordinary
atoms in TeX but end the argument, so that prose written after a function is not put into its argument.

## 2. Requirements

- R1: The function argument extends over the atoms that TeX sets with no space between them (ordinary atoms,
  brackets and their contents), and ends before an atom that TeX separates by its own spacing (binary operator,
  relation, punctuation, operator, fraction-like inner atom) or before an explicit spacing command. Deliberate
  exception: text commands end the argument although TeX classes them as ordinary.
- R2: A bracket pair is never split by the argument boundary.
- R3: When the boundary cannot be decided from the source alone (unmatched bracket, a later `|`), the argument
  ends at the shorter extent.
- R4: The first item after the function name is chosen exactly as today; only what may follow it changes.
- R5: Large-operator operands, and everything not following a function name, are unchanged.
- R6: The README describes the effect users see (no extra gap after a function name in the examples), that the
  argument Word shows only sets spacing and does not say what the function applies to, and the remaining limitation
  (the gap before a comma); it does not spell out the extent rule.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

Scope: the argument of every `m:func` the parser builds (`LatexParser.Function`): the functions and limit functions
of `LatexSymbols.Functions` / `LatexSymbols.LimitFunctions`, `\operatorname{…}`, `\operatorname*{…}`, and user
operators from `\DeclareMathOperator` (they expand to `\operatorname`). Style and color handling before the argument
(`Function`'s loop over `\color` and no-op style switches) is unchanged.

Terms (all checked on the token stream after macro expansion, in the same list as the function, i.e. one
`SequenceContent` call; tokens inside a nested group `{…}` or command argument are never inspected):

- **Item**: what one `Atom()` call reads, including attached scripts and primes. Non-atom items (`\color…`, `\label…`,
  no-op style switches, `\!`, `\negthinspace`, `\negmedspace`, `\negthickspace`) produce no item and neither end nor
  start anything; they stay where they are written.
- **Opener**: `(`, `[`, `\{`, `\lbrace`, `\langle`, `\lfloor`, `\lceil`. **Closer**: `)`, `]`, `\}`, `\rbrace`,
  `\rangle`, `\rfloor`, `\rceil`. Openers and closers match across kinds (so half-open intervals such as `[0,1)` pair
  up); matching counts depth over all of them.
- **Bar**, in two kinds that never match each other: **single** `|`, `\vert`, `\lvert`, `\rvert`; **double** `\|`,
  `\Vert`, `\lVert`, `\rVert`. (`\mid` is a relation, not a bar.)
- A sized delimiter `\big` `\Big` `\bigg` `\Bigg` `\bigl` `\Bigl` `\biggl` `\Biggl` `\bigr` `\Bigr` `\biggr` `\Biggr`
  followed by a delimiter is one item and counts as opener, closer or bar of the kind of that delimiter (the `l` / `r`
  suffix does not change it). `\bigm` `\Bigm` `\biggm` `\Biggm` are ending items.
- **Ending item** (TeX classes Bin, Rel, Punct, Op, Inner, and explicit space):
  - the tokens that end a large-operator operand today (`OperandEnd`: end of list, `}`, `&`, `\\`, `\end`, `\right`,
    `\middle`, `\tag`, `\notag`, `\nonumber`, `+`, `-`, `−`, `=`, `<`, `>`, `]`, relation commands and characters, a
    style switch that changes the style);
  - `:` (a relation in LaTeX), `,`, `;`, `\colon`, `\cdotp`;
  - `*` and the binary operator commands: `\pm \mp \times \div \cdot \ast \circ \bullet \oplus \ominus \otimes
    \oslash \odot \cap \cup \wedge \land \vee \lor \setminus \smallsetminus \amalg \bigtriangledown \bigtriangleup
    \dagger \ddagger \diamond \star \triangleleft \triangleright \uplus \wr \bigcirc \sqcap \sqcup \Cap \Cup
    \doublecap \doublecup \barwedge \veebar \doublebarwedge \boxdot \boxminus \boxplus \boxtimes \centerdot
    \circledast \circledcirc \circleddash \curlyvee \curlywedge \divideontimes \dotplus \intercal \leftthreetimes
    \rightthreetimes \ltimes \rtimes` (the converter's commands of class `\mathbin` in LaTeX/amssymb; `\triangle`,
    `\neg` / `\lnot` and `\blacklozenge` are ordinary and do **not** end the argument);
  - `\bmod`, `\pmod`, `\mod`, `\pod`;
  - another function name, `\operatorname`, a large operator (`LatexSymbols.Nary`), `\sideset`, `\overbrace`,
    `\underbrace`;
  - `\overset`, `\underset`, `\stackrel`, `\xrightarrow`, `\xleftarrow`, `\bigm` `\Bigm` `\biggm` `\Biggm`;
  - `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom` and `\left`;
  - spacing commands `\, \: \; \quad \qquad \thinspace \medspace \thickspace \nobreakspace \enspace`, backslash +
    space, `~`;
  - text: `\text`, `\textrm`, `\mbox`, `\textbf`, `\textit` (deliberate exception to the TeX classes, see 1. Objective:
    prose after a function is not taken into its argument).
  Every other item continues the argument (letters, digits, ordinary symbols, `!`, `/`, `'`, `{…}` groups, accents,
  `\sqrt`, `\mathrm{…}` and other math font commands, `\phantom`, matrices, scripts on any of these).

Rule:

1. First item (unchanged): if an ending item from the existing `OperandEnd` set comes first, the argument is empty as
   today; otherwise the first item is read as today. If that first item is itself an ending item of the extended set
   (e.g. `,` in `\sin,x`, `\cdot`, a fraction, `\left…\right`, another function), the argument is that item alone.
2. If the first item is an opener: when a matching closer exists later in the same list (count openers and closers of
   any kind; depth back to 0), the argument runs through that closer; if no closer matches, the argument is the
   opener alone (today's behavior) and stops.
   If the first item is a bar: when a bar **of the same kind** exists later in the same list at bracket depth 0, the
   argument runs through the next such bar (bars of the other kind in between are ordinary content); otherwise the
   argument is the bar alone and stops. So `|x\|y\||` pairs the outer single bars, and `\lvert x\rVert` does not pair.
   In both unmatched cases rule 3 is not applied.
3. After that, items are added while none of these holds, checked before each item at bracket depth 0:
   - the item is an ending item;
   - the item is a closer (it closes an enclosing bracket, e.g. `(\sin x)`);
   - the item is a bar of either kind;
   - the item is an opener with no matching closer later in the same list.
   An opener with a match is added together with everything through its matching closer (inside, nothing ends the
   argument except the end of the list).
4. The items that are not added stay after the `m:func`, exactly as today.

Consequences: `\sin(-x)` → `e` = `(−x)`; `\exp(-x)+\Pr[X]` → `(−x)`, then `+`, then `\Pr` with `[X]`;
`\lim_{x\to0}f(x)` → `f(x)`; `\det A^{-1}B` → `A⁻¹B`; `\sin 2x` → `2x`; `\max(a,b)` → `(a, b)` with the automatic
thin space after the comma inside `e`; `\sin x+1`, `\sin x\cos x`, `\sin x,y`, `\sin x\,dx` keep `e` = `x`.

- The automatic punctuation space (20261213-punct-spacing) follows its own rule inside the argument list; a comma
  that ends the argument is outside it, as today.
- Strict and approximate conversion produce the same structure; no approximation entry is added.
- Exceptions / null / threading / ownership / async: unchanged (no new error paths; an unbalanced group is reported
  as today).

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`, `LatexParser` (`Function` and a new private helper). Tables of ending
  commands may live in `LatexSymbols`. No other code file changes.
- Relationship to existing code: `Nary` keeps `SequenceContent(OperandEnd)`; `OperandEnd` itself is unchanged.
  The argument is read with `SequenceContent` so number runs, colors, style boxes and the punctuation space behave as
  in any list.
- README changes:
  - README.md, section "Supported LaTeX", directly after the paragraph that starts "A `,` or `;` in display or text
    style is followed by a thin space" add a new paragraph:
    "Brackets, letters, and digits written right after a function name such as `\sin` or `\lim` are spaced as in LaTeX: `\sin(-x)`, `\lim_{x\to0} f(x)`, and `\sin 2x` show no extra gap. In Word they become the function's argument; this only sets the spacing and does not say what the function applies to. In `\sin x, y`, Word still leaves a small gap before the comma."
  - README.ja.md, directly after the paragraph that starts "ディスプレイスタイルまたはテキストスタイルの `,` と `;` の後には"
    add a new paragraph:
    "`\sin` や `\lim` などの関数名の直後に書いた括弧・文字・数字は、LaTeX と同じ間隔で表示されます。たとえば `\sin(-x)`、`\lim_{x\to0} f(x)`、`\sin 2x` に余分な隙間は入りません。Word ではこれらが関数の引数になりますが、間隔を合わせるためのもので、関数が何に作用するかを表すものではありません。`\sin x, y` では、カンマの前に Word によって小さな隙間が入ります。"
  - Both paragraphs name the same commands in backticks (`\sin \lim \to`), all already in Supported, so C1 and C6
    hold.
- docs/WORD-BEHAVIOR.md (Claude writes these rows; Codex does not edit this file):
  - "Not shown as intended": `m:func` followed by `[(][−][x][)]` with only `(` in `m:e` → the minus gets binary
    spacing ("sin( − x)") → the whole bracket pair goes into `m:e`.
  - "Not shown as intended": items after `m:func` (`f(x)` after `lim`, `B` after `det A⁻¹`) → Word leaves a gap after
    the function → items TeX sets without space go into `m:e`.
- `tools/render-samples/function-operand.tsv` (new): the render samples of M1.

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, `docs/WORD-BEHAVIOR.md` (Claude writes it).
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no Office/VSTO references there.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's LaTeX build-up.
  - `ReadmeConsistencyTests` (C1–C6) must stay green; EN and JA name the same commands.
  - README wording rules ("README wording" in DEVELOPMENT.md): user-facing, current behavior, one feature per
    paragraph; use the README text above verbatim.
- Existing tests: a prototype of this rule passed every Core test except the three rows of
  `LimitFunctionTests.Placement` whose source is `\lim_{x\to0}f(x)` (lines 44, 48, 49): their expected operand
  changes from `"f"` to `"f(x)"`. Change only those three expected values; every other existing test must pass
  unchanged (in particular `PunctuationSpacingTests` rows `\sin,x` and `\sin x,y`).

## 5. Non-goals

- The gap Word leaves before a comma (or other punctuation) right after the argument (`\sin x, y`): including the
  comma would claim `sin(x, y)`; it stays as documented in WORD-BEHAVIOR.md.
- Large-operator operands (`\sum`, `\int`, …) and their rule.
- Spacing of `:`, `!`, `\xrightarrow`, `\iff`, multi-column `aligned`/`align`, `\triangle` found in the same audit
  (separate tasks).
- Inferring meaning: no invisible function-application character (U+2061), no added brackets, no grouping by
  semantics (e.g. `\sin x\cos x` stays two separate functions with `e` = `x` each).
- Word's own spacing between items inside the argument, and the gap Word leaves after an argument that ends at an
  ending item (it stands where TeX also has space).
- Refactoring `OperandEnd`, `Nary`, or other parser code.

## 6. Implementation freedom

- Splitting and naming of private / internal types and methods; where the ending-command tables live.
- How the bracket lookahead is implemented (it must not consume tokens or change parser state).
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

`e` lists the text of the `m:func`'s `m:e` (runs joined, U+2009 shown as ␣); "after" is the text of what follows the
`m:func` in the same list. Display mode unless noted.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\sin(-x)` | e `(−x)`; after empty | R1, R2 | Automated |
| A2 | `\exp(-x)+\Pr[X]` | exp e `(−x)`; then `+`; Pr e `[X]` | R1, R2 | Automated |
| A3 | `\lim_{x\to0}f(x)` display, inline, and `\textstyle` display (existing Placement rows) | e `f(x)` | R1 | Automated |
| A4 | `\lim_{x\to0}f(x)=1` inline | e `f(x)`; after `=1` | R1 | Automated |
| A5 | `\det A^{-1}B` | e = `m:sSup`(A, −1) then `B` | R1 | Automated |
| A6 | `\sin 2x`, `\sin xy`, `\sin x!`, `\sin x/y`, `\sin{x}y`, `\sin x'` | e `2x`, `xy`, `x!`, `x/y`, `xy`, `x′` | R1 | Automated |
| A7 | `\max(a,b)` | e `(a,␣b)` | R1, R2 | Automated |
| A8 | `\sin x+1`, `\sin x-1`, `\sin x=1`, `\sin x<1`, `\sin x\le 1`, `\sin x:y` | e `x`; after starts with the operator / relation | R1 | Automated |
| A9 | `\sin x,y`, `\sin x;y`, `\sin x\colon y` | e `x`; punctuation after (row `\sin x,y` of PunctuationSpacingTests unchanged) | R1 | Automated |
| A10 | `\sin x\times y`, `\sin x\cdot y`, `\sin x*y`, `\sin x\pm y`, `\sin x\setminus y`, `\sin x\bmod y`, `\sin x\pmod{n}` | e `x` | R1 | Automated |
| A11 | `\sin x\triangle y`, `\sin x\neg y` | e `x△y`, `x¬y` (ordinary symbols continue) | R1 | Automated |
| A12 | `\sin x\cos x`, `\sin x\log y`, `\sin x\operatorname{tr}A`, `\sin x\sum_i a_i`, `\sin x\int f` | e `x`; the next function / operator follows as a sibling | R1 | Automated |
| A13 | `\sin x\frac12`, `\sin x\binom{n}{k}`, `\lim f\left(x\right)` | e `x` / `x` / `f`; the fraction / delimiter follows | R1 | Automated |
| A14 | `\sin x\,dx`, `\sin x\quad y`, `\sin x~y`, `\sin x\ y` | e `x`; the space and rest follow | R1 | Automated |
| A15 | `\sin x\!y`, `\sin\color{red}x y`, `\sin x\label{a}y` in `equation` | e `xy` (the non-atom does not end it; color applied as written) | R1 | Automated |
| A16 | `\sin x\scriptstyle y` | e `x` (style change ends it, as today) | R4 | Automated |
| A17 | `\sin x\overset{!}{=}y`, `\sin x\xrightarrow{f}y`, `\sin x\mid y`, `\sin x\bigm| y` | e `x` | R1 | Automated |
| A18 | `\max[0,1)`, `\sin\bigl(x-1\bigr)`, `\sin\langle x,y\rangle`, `\sin\{x\}` | e = the whole bracket pair with contents | R2 | Automated |
| A19 | `\log|x-1|`, `\log\Vert x-y\Vert`, `\log\lvert x\rvert`, `\log\bigl|x\bigr|` | e `|x−1|`, `‖x−y‖`, `|x|`, `|x|` | R2 | Automated |
| A19b | `\log|x\|y\||`, `\log\|x|y|\|` | e = the whole input after the name (inner bars of the other kind are content) | R2 | Automated |
| A20 | `\sin x|y|`, `\sin(x)|y|`, `\sin x\|y\|` | e `x`, `(x)`, `x`; the bars follow | R3 | Automated |
| A21 | `\sin(x`, `\sin|x`, `\log|x\|`, `\log\lvert x\rVert` | e `(` / `|` / `|` / `|` only (no same-kind partner; today's output, deep-equal to current build) | R3 | Automated |
| A21b | `\sin x\text{ for all }y`, `\sin(x)\mbox{ if }y` | e `x`, `(x)`; the text follows | R1 | Automated |
| A22 | `\sin x(y` | e `x`; `(y` follows | R3 | Automated |
| A23 | `(\sin x)^2`, `\left(\sin x\right)`, `\sqrt{\sin x}y`, `\sin(x)\sin(y)` | e `x` / `x` / `x` / `(x)` then a second func with `(y)` | R1, R2 | Automated |
| A24 | First items unchanged: `\sin,x`, `\sin+x`, `\sin\left(x\right)y`, `\sin\frac{\pi}{2}x`, `\sin\cdot x` | e `,`; empty; `(x)` delimiter alone; `π/2` fraction alone; `⋅` alone | R4 | Automated |
| A25 | Inside scripts and other lists: `e^{\sin(-x)}`, `\frac{\sin(-x)}{2}`, `\begin{pmatrix}\sin(-x)&1\end{pmatrix}` | e `(−x)` in each | R1 | Automated |
| A26 | `\operatorname{tr}(-A)`, `\operatorname*{argmax}_x f(x)`, `\tr(-A)` with `\DeclareMathOperator{\tr}{tr}` | e `(−A)`, `f(x)`, `(−A)` | R1 | Automated |
| A27 | Approximate conversion of `\exp(-x)` | same OMML as strict; no approximation entries | 3.2 | Automated |
| A28 | Large operators unchanged: `\sum_i a_i,b_i`, `\int(-x)` | deep-equal to the current build's output | R5 | Automated |
| A29 | README paragraphs present verbatim in both languages; ReadmeConsistencyTests green | | R6 | Automated |
| M1 | Render `tools/render-samples/function-operand.tsv` with `tools/Invoke-ConversionRender.ps1` (Word closed): A1, A2, A3, A5, A6 (`\sin 2x`), A7, A8 (`\sin x+1`), A12 (`\sin x\cos x`), A19, the inline `\lim` | no gap between the argument's items; minus in `(−x)` without binary spacing; spacing at `+`, `\cos` as before | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 runs in a hidden Word (Word must be closed).

## 9. Open questions

None. (Resolved with the human: `\text` and the other text commands end the argument; bars match only bars of the
same kind, single with single and double with double.)
