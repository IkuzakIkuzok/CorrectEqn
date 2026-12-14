# TeX math classes and spacing corrections for symbols Word spaces differently

- Status: Approved
- Task ID: 20261214-math-classes
- Branch: agents/math-classes

---

## 1. Objective

The parser knows TeX's math classes (Bin, Rel, Punct, ...) only as scattered lists: `LatexSymbols.Relations`,
`RelationCharacters`, the operator part of `FunctionEndingCommands`, and literal tokens in `OperandEnd` and
`FunctionEndingItem`. Word applies its own classes, and for a few symbols they differ from TeX, so the spacing differs
from LaTeX: `:` is spaced like punctuation, `!` sometimes gets a gap after it, `\triangle` is spaced like a binary
operator, and `\xrightarrow` / `\xleftarrow` get no relation spacing. This task puts the TeX class of every symbol in
one table, makes the existing consumers read it, and corrects those four cases. Success: the four cases render as in
LaTeX in Word, and every other output is unchanged except the intended changes listed in 3.4.

## 2. Requirements

- R1: The TeX class of every symbol command, of the ASCII symbol characters and of `RelationCharacters` is defined in
  one place in `CorrectEqn.Core`, with the values of `classes.md` and 3.1. The relation and binary-operator knowledge
  in `OperandEnd` and `FunctionEndingItem` is read from it; no second list of relations or binary operators remains.
- R2: Outputs are unchanged except for the changes listed in 3.4.
- R3: An ASCII `!` item and a `\triangle` item are each wrapped in an `m:box`, in every style.
- R4: An ASCII `:` item is wrapped in an `m:box` in every style; in display and text style, relation spaces are added
  around it as in 3.3.
- R5: `\xrightarrow` and `\xleftarrow` get relation spaces as in 3.3 (no box).
- R6: Relations next to a corrected relation (R4, R5) are boxed, and relation spaces are added only around the whole
  run, as in 3.3. A binary operator right next to a corrected run (`x:=-1`) is boxed so that Word does not space it as
  a binary operator (TeX treats it as ordinary there).
- R7: The README describes the added spaces and boxes (3.5).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Classes

No public API changes. The classes are `Bin`, `Rel`, `Open`, `Close`, `Punct`, and `Other` (TeX's Ord, Op and Inner,
which the converter treats alike).

- Symbol commands: `classes.md` in this task folder lists every command of `LatexSymbols.Characters` whose TeX class is
  Bin, Rel, Open, Close or Punct (read from TeX Live 2024 with amsmath and amssymb). Every other command of
  `LatexSymbols.Characters` is `Other`. Copy the table; do not derive classes from code points.
- Other commands and characters:

  | Item | Class |
  |---|---|
  | `+`, `-`, `−` (U+2212), `*` | Bin |
  | `=`, `<`, `>`, `:`, every character of `RelationCharacters` | Rel |
  | `,`, `;` | Punct |
  | `(`, `[`, `\{` | Open |
  | `)`, `]`, `\}`, `!`, `?` | Close |
  | `\not` (with what follows it), `\xrightarrow`, `\xleftarrow`, `\bigm`, `\Bigm`, `\biggm`, `\Biggm` | Rel |
  | `\bigl`, `\Bigl`, `\biggl`, `\Biggl` | Open |
  | `\bigr`, `\Bigr`, `\biggr`, `\Biggr` | Close |
  | anything else (letters, digits, groups `{…}`, fractions, roots, accents, `\left…\right`, large operators, functions, `\big`, …) | Other |- An item's class is the class of the token that starts it; scripts attached to it do not change it (`:^a` is Rel).
- Spacing commands, `\label`, `\color`, `\tag`, `\notag`, `\nonumber` and style switches are not items (the existing
  `IsNonAtom` set plus the tokens `SequenceContent` handles before `Atom()`); they are skipped when looking for a
  neighbor, as the comma rule already does.

Consumers (behavior of both stays the same except 3.4):

- `OperandEnd()`: ends at a `Rel` item, at `+`, `-`, `−`, and at the structural tokens it ends at today
  (`""`, `}`, `&`, `\\`, `\end`, `\right`, `\middle`, `\tag`, `\notag`, `\nonumber`, `]`, a style change).
- `FunctionEndingItem()`: `OperandEnd()`, or a `Bin`, `Rel` or `Punct` item, or the non-class entries it has today
  (`~`, `\ `, spacing commands, `\bmod`, `\pmod`, `\mod`, `\pod`, `\operatorname`, `\sideset`, `\overbrace`,
  `\underbrace`, `\overset`, `\underset`, `\stackrel`, fractions, `\left`, text commands, functions, large operators).
  `FunctionEndingCommands` keeps only those non-class entries.
- `FunctionBracketKind` / `CurrentFunctionBracket` stay as they are (non-goal).

### 3.2 Boxes

- An ASCII `!` item and a `\triangle` item (not `\bigtriangleup`, `\vartriangle`) are wrapped, as a whole (including
  attached scripts), in an `m:box` with no `m:boxPr`, in every style, wherever they occur (also in limits such as
  `\overset{!}{=}`).
- An ASCII `:` item is wrapped the same way, in every style. `\colon` is not changed (plain `:` run).
- The box contains the item exactly as it is converted today (runs keep their style and color).

### 3.3 Relation runs and relation spaces

- A *relation run* is a maximal sequence of consecutive `Rel` items in one list (group, argument, cell, equation,
  `\left…\right` part, large-operator operand, function operand), skipping non-items (3.1).
- A run is *corrected* when it contains an ASCII `:` or an `\xrightarrow` / `\xleftarrow`. In a corrected run, every
  `Rel` item except the x-arrows is wrapped in its own `m:box` (as in 3.2). Runs that are not corrected are unchanged.
- Relation space: a run `m:r` holding U+2004 (the converter's `\;`), formatted like a `\;` written at that place
  (same color and style as a `\;` there).
- For a corrected run whose items are in display or text style:
  - a relation space is inserted directly before the run's first item when the item before the run (in the same
    list) is `Other`, `Bin` or `Close`;
  - a relation space is inserted directly after the run's last item when the item after the run (in the same list) is
    `Other`, `Bin` or `Open`;
  - no space when there is no such item (start or end of the list), or it is `Open` / `Punct` (before) or
    `Close` / `Punct` (after).
  - In `align`, `align*`, `aligned` and `split`, a cell that follows an odd-numbered `&` of its row (the right-hand side
    of a pair) behaves as if it started with an `Other` item (amsmath inserts `{}` there); the space goes after the
    `&` run.
  - Inside the run no space is added.
- Binary operator next to a corrected run: a `Bin` item directly before the run's first item or directly after its
  last item (in the same list, skipping non-items) is wrapped, as a whole, in its own `m:box`, in every style. TeX
  makes such a Bin an Ord (unary sign); Word spaces a sign after a boxed item as a binary operator (probe F2/F5:
  `x := − 1`), and a boxed sign renders as a unary sign (probe F3). For the relation spaces, such a boxed `Bin` counts
  as `Bin` (a space is still added between it and the run).
- In script and scriptscript style no relation space is added (boxes still are).
- The space is placed relative to the run's items in the output list: across a style switch it stays in the list
  where the neighbor is, like the comma rule's thin space.

Examples (inline, current output → new output; `▢x` is `m:box` holding `x`, `⎵` is a U+2004 run):

| LaTeX | Current | New |
|---|---|---|
| `a:b` | `[a][:][b]` | `[a]⎵▢[:]⎵[b]` |
| `x:=y` | `[x][:][=][y]` | `[x]⎵▢[:]▢[=]⎵[y]` |
| `a=:b` | `[a][=][:][b]` | `[a]⎵▢[=]▢[:]⎵[b]` |
| `x::y` | `[x][:][:][y]` | `[x]⎵▢[:]▢[:]⎵[y]` |
| `x:=-1` | `[x][:][=][−][1]` | `[x]⎵▢[:]▢[=]⎵▢[−][1]` |
| `a:-1` | `[a][:][−][1]` | `[a]⎵▢[:]⎵▢[−][1]` |
| `a\xrightarrow{f}-b` | `[a]groupChr[−][b]` | `[a]⎵groupChr⎵▢[−][b]` |
| `\{x:x>0\}` | `[{][x][:][x][>][0][}]` | `[{][x]⎵▢[:]⎵[x][>][0][}]` |
| `(:)` | `[(][:][)]` | `[(]▢[:][)]` |
| `x_{a:b}` | `sSub{[x]}{[a][:][b]}` | `sSub{[x]}{[a]▢[:][b]}` |
| `n!=m` | `[n][!][=][m]` | `[n]▢[!][=][m]` |
| `\triangle ABC` | `[△][A][B][C]` | `▢[△][A][B][C]` |
| `a\xrightarrow{f}b` | `[a]groupChr[b]` | `[a]⎵groupChr⎵[b]` |
| `\sum_i a_i:b` | `nary{… e{a_i [:][b]}}` | `nary{… e{a_i}}⎵▢[:]⎵[b]` |
| `x\colon y` | `[x][:][y]` | unchanged |

### 3.4 Intended output changes

Only these differ from the 48e70d1 build:

1. Inputs containing ASCII `!`, `:` or `\triangle` in math (boxes, spaces, boxed signs next to a corrected run,
   3.2–3.3).
2. Inputs with `\xrightarrow` / `\xleftarrow` next to another item (spaces, 3.3).
3. `:` now ends a large-operator operand (`OperandEnd`, now Rel).
4. `\bigm`, `\Bigm`, `\biggm`, `\Biggm` now end a large-operator operand (Rel), like `\mid`.
5. `\lessdot` and `\gtrdot` (TeX Bin, missing from today's list) now end a function operand.

Existing tests whose expected values change (replace the expected value with the new output; keep the input):

- `LatexSymbolTests.cs` line 75 (`\triangle`, `CommandProducesExpectedStructure` expects one `m:r`): expect an
  `m:box` holding the run. Keep the class column as is; add the box expectation for this row only.
- `FunctionOperandTests.cs` line 31 (`\sin x:y`): rest becomes `" : y"`.
- `FunctionOperandTests.cs` line 51 (`\sin x\xrightarrow{f}y`): rest becomes `"  f  y"`.
- `ExtensibleArrowTests.cs` line 95 (`A\xrightarrow{f}B`): children become `r r groupChr r r`
  (`A`, U+2004, arrow, U+2004, `B`).
- `ExtensibleArrowTests.cs` lines 102–103 (`ArrowEndsLargeOperatorOperand`, `\sum_i a_i \xrightarrow{f} b` and
  `\sum_i a_i \xleftarrow[n]{f} b`): children become `nary r groupChr r r` / `nary r limLow r r` (operand, U+2004,
  arrow, U+2004, `b`). Keep the other assertions: the operand holds `a_i`, the arrow element equals the arrow converted
  alone, the last run is `b`. (Added 2026-12-14 after Codex run 1; omitted from the first Approved version.)

All other existing tests must pass unchanged (`FunctionOperandTests` lines 40 and 50, `ConversionTests` line 218 and
`CoverageTests` line 323 compare text only and keep passing).

### 3.5 Structure

- Project / namespace: `CorrectEqn.Core`. The class table lives in `LatexSymbols` (replacing `Relations`); the
  character classes next to it.
- Relationship to existing code: `SequenceContent` adds the boxes and relation spaces (alongside the comma rule's
  pending thin space); `OperandEnd` and `FunctionEndingItem` read the table.
- README changes (`README.md` and `README.ja.md`, "Supported LaTeX", the paragraph on `,` / `;` spacing):
  - Replace its last sentence ("Only this space after punctuation is added; all other spacing between math items is
    left to Word.") with: "Other spacing between math items is left to Word, except for the symbols in the next
    paragraph." / 「それ以外の数式要素間の空白は、次の段落の記号を除いて Word に任せます。」
  - Add a new paragraph directly after it:
    - EN: "Word spaces a few symbols differently from LaTeX, so the add-in corrects them: `:` is spaced as a relation
      as in LaTeX (`f : A \to B`, `x := y`; `\colon` stays a punctuation colon), `!` and `\triangle` are spaced as
      ordinary symbols, and `\xrightarrow` / `\xleftarrow` are spaced as relations. For this, `:`, `!`, `\triangle`,
      relations written next to `:`, `\xrightarrow`, or `\xleftarrow` (as in `x := y`), and a sign written right
      after or before them (as in `x := -1`) are placed in a box (`m:box`). The spaces around `:` and the arrows are
      inserted as space characters, which you can see and delete in Word. No space is added in script or
      scriptscript style."
    - JA: 「Word では一部の記号の空白が LaTeX と異なるため、アドインで補正します。`:` は LaTeX と同じく関係記号として空白が入り（`f : A \to B`、`x := y`。`\colon` は句読点のコロンのまま）、`!` と `\triangle` は通常の記号として、`\xrightarrow` と `\xleftarrow` は関係記号として空白が入ります。このため、`:`、`!`、`\triangle`、`:` や `\xrightarrow`、`\xleftarrow` に隣接する関係記号（`x := y` など）、それらの直前・直後の符号（`x := -1` など）はボックス（`m:box`）に入り、`:` と矢印の前後の空白は空白文字として挿入されます。Word 上で見えるので削除もできます。スクリプトスタイルとスクリプトスクリプトスタイルでは空白を入れません。」
- `docs/WORD-BEHAVIOR.md`: Claude adds the observed Word behavior (`:` punctuation-like, `!` gap, `△` Bin,
  `m:groupChr` and `m:box` treated as ordinary, the gap between a boxed `:` and an unboxed `=`, a sign after a boxed item spaced as binary) in its own commit.

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, `docs/WORD-BEHAVIOR.md`, `tools/` (except the new
  render-sample file in M1).
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge stays in `CorrectEqn.Core`; one source per piece of grammar
  knowledge (here: the class table replaces the scattered lists); `ReadmeConsistencyTests` stay green; README wording
  rules (user-facing, both languages with the same meaning, one feature per paragraph).
- Tests are independent of production tables: copy the expected classes from `classes.md` / 3.1 into the tests.

## 5. Non-goals

- Spacing for any other class mismatch (Unicode Bin characters typed directly, `\colon`'s own TeX spacing, `\mid`,
  operator-name spacing, Inner atoms).
- Changing `FunctionBracketKind` / `CurrentFunctionBracket`, the comma rule, or `\iff` / `\implies` (task
  20261214-explicit-spaces).
- Boxing anything not named in 3.2–3.3; adding symbol commands.
- Refactoring beyond moving the class lists into the table.

## 6. Implementation freedom

- Names and shape of the class enum and table (internal), and how `SequenceContent` tracks runs and neighbors.
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Every row of `classes.md` | the command's class in the table is the listed one; every other command of `LatexSymbols.Characters` is `Other` (internal test via InternalsVisibleTo, or behavior: a Rel command ends `\sum_i a_i`'s operand, a Bin one ends `\sin x`'s operand, an `Other` one ends neither) | R1 | Automated |
| A2 | Each character row of 3.1 | same check as A1 for the characters | R1 | Automated |
| A3 | Every example row of 3.3, inline | exactly the "New" structure (element names, run texts, box positions, U+2004 runs) | R3–R6 | Automated |
| A4 | `a:b` and `x:=y` in display mode | same as inline | R4 | Automated |
| A5 | `x^{a:b}`, `x_{n!}`, `x^{\triangle}` | boxes present, no U+2004 run | R3, R4 | Automated |
| A6 | `\scriptstyle a:b`, then `\textstyle a:b` | no space in the first; spaces in the second | R4 | Automated |
| A7 | `\begin{aligned}f&:A\to B\end{aligned}` | `[f][&]⎵▢[:]⎵[A][→][B]` | R4 | Automated |
| A8 | `\begin{aligned}f:&A\end{aligned}` and `\begin{cases}a&:b\end{cases}` | `[f]⎵▢[:][&][A]`; `[a][&]▢[:]⎵[b]` (cases has no `{}`) | R4 | Automated |
| A9 | `\color{red}a:b` | both U+2004 runs and the `:` run are red | R4 | Automated |
| A10 | `a,:b`, `a:,b`, `[:]` | `[a][,][U+2009]▢[:]⎵[b]`; `[a]⎵▢[:][,][U+2009][b]`; `[[]▢[:][]]` | R4 | Automated |
| A11 | `a\xrightarrow{f}=b` | `[a]⎵groupChr▢[=]⎵[b]` | R6 | Automated |
| A11b | `x:=-1`, `a:-1`, `a\xrightarrow{f}-b` (inline), `x:=-1` in `\scriptstyle`, `x:\pm 1`, `a+:b` | 3.3 example rows; script: `[x]▢[:]▢[=]▢[−][1]` (no spaces); `[x]⎵▢[:]⎵▢[±][1]`; `[a]▢[+]⎵▢[:]⎵[b]` | R6 | Automated |
| A11c | `a=-1`, `a\le -1`, `n!-1` | signs not boxed (run not corrected; `!` is not a relation) | R2, R6 | Automated |
| A12 | `a\le b`, `a=b`, `\sum_i a_i=b`, `a\mid b` | unchanged (no box, no space) | R2 | Automated |
| A13 | `\sum_i a_i\bigm| b`, `\sin x\lessdot y`, `\sin x\gtrdot y` | operand ends before `\bigm|` / `\lessdot` / `\gtrdot` | R1, 3.4 | Automated |
| A14 | `x\colon y`, `\sin x\colon y` | unchanged | R2 | Automated |
| A15 | the six test rows in 3.4 | new expected values | 3.4 | Automated |
| A16 | `tools/Compare-ConversionOutputs.ps1` run from a 48e70d1 checkout (baseline: its build; candidate: the task build) | every reported difference is an input of 3.4 items 1–5 (Claude checks the list) | R2 | Manual (Claude) |
| A17 | README paragraphs of 3.5 in both languages; `ReadmeConsistencyTests` | text present; tests green | R7 | Automated + review |
| M1 | `tools/render-samples/math-classes.tsv` with the 3.3 examples, A5–A8, A11, A11b, plus `f : A \to B` and `\{x : x \in A\}` in display; render with `tools/Invoke-ConversionRender.ps1` (Word closed) | spacing matches LaTeX (compare with a LuaLaTeX rendering of the same inputs) | R3–R6 | Manual (Claude) |

A10 explained: after `,` the comma rule's thin space stays; `Punct` before the run gives no relation space; `:` before
`,` gets none after it; `[` is Open and `]` is Close.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. A16 needs no Word; M1 needs Word closed.

## 9. Open questions

-
