# One source of grammar knowledge for the function-argument lookahead

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261214-parser-grammar
- Branch: agents/parser-grammar

---

## 1. Objective

The function-argument lookahead added in 20261214-function-operand (`LatexParser`, `FunctionLookaheadToken`,
`FunctionLookaheadBracket`, `FunctionBracketEnd`, `FunctionLookaheadArgument`, about 140 lines) keeps its own copy of
the grammar: a second tokenizer, a table of argument counts, which commands take `[…]` options or `*`, and special
cases for `\left`, `\begin`, `\ab`, `\not` and sized delimiters. The parser's command handlers already are the only
other definition of that grammar, and the copy does not follow when a command is added or changed. The token rules
(control words are ASCII letters, `%` comments) are also implemented separately in `LatexParser` and `LatexMacros`.

Success: the lookahead asks the parser itself where each item ends, so command syntax is defined only by the
parser's handlers; the token rules exist once; the conversion output is unchanged except for the regression below,
which is fixed.

Regression to fix (introduced by 20261214-function-operand): `\begin{equation}\sin(x\tag{1})\end{equation}` converted
before that task and now fails with MisplacedToken, because the bracket pair (containing `\tag`) became the function
argument, where `\tag` is not allowed.

The aim is unified grammar knowledge and maintainability, not method splitting or complexity metrics.

## 2. Requirements

- R1: The function-argument lookahead determines the extent of every item by running the parser's own item reading
  (`Atom()` and the list loop's handling of non-atom items) on the same source, not by a separate token or argument
  table.
- R2: The lookahead has no side effect on the conversion: parser state, approximation entries and errors of the real
  parse are as if no lookahead ran.
- R3: A bracket (or bar) pair that contains `\tag`, `\notag` or `\nonumber` before its matching closer is treated as
  unmatched, so the function argument is the opener alone, as before 20261214-function-operand.
- R4: A lookahead never starts another lookahead (a probe's `Function` does not read an argument, so it never reaches
  `FunctionArgument`), and no lookahead result is kept for later use; each lookahead reads at most to the closer or
  the limit, so conversion time stays at most quadratic in the input length.
- R5: The token rules (what a control sequence is, what a comment is, what a letter is) are defined once and used by
  both `LatexParser` and `LatexMacros`.
- R6: Apart from R3, every input converts to the same OMML, the same approximation list and the same error (kind and
  position) as on `main` at 739265d.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

Lookahead (replaces `FunctionLookaheadToken`, `FunctionLookaheadBracket`, the body of `FunctionBracketEnd`, and
`FunctionLookaheadArgument`, which are deleted):

- To find the closer that matches a bracket or bar item starting at offset `start`, create a second `LatexParser` on
  the same expanded source and mode (a "probe"), positioned at `start`, with `limit`, `style` and `reducedContext`
  copied from the real parser, no numbering row, and an approximation list of its own when the real parser has one
  (so the probe accepts what approximate conversion accepts, and its entries are discarded).
- The probe reads TeX items, not this converter's layout groups: in the probe, a large operator (`Nary`) and a
  function (`Function`) read only their head (the command, its name argument and its scripts or limits) and leave
  their operand empty. The items after them are read by the probe's own loop, as in TeX, where they belong to the same
  list. (The operand of `m:nary` / `m:func` is a layout choice of this converter; reading it in the probe would let a
  large operator's operand swallow the closer, as in `\cos(\sum x)y`, and would make a probe start nested probes.)
  This is a private flag on the probe instance, read in `Nary` and `Function` only.
- The probe reads the opener item with `Atom()` (scripts on it included), then repeatedly, at each item start:
  - the list-ending tokens of `FunctionArgument`'s predicate (`""`, `}`, `&`, `\\`, `\end`, `\right`, `\middle`) and
    `\tag`, `\notag`, `\nonumber` → no match;
  - a style switch is taken and, when it changes the style, applied to the probe as the list loop applies it
    (`StartStyle`); `\color…` is read as a declaration (as the list loop does);
  - otherwise the item's bracket kind is classified exactly as today (`FunctionBracketKind`, with a sized delimiter
    taking the kind of its delimiter and `\bigm`… none), the depth / same-kind-bar rules of 20261214-function-operand
    are applied unchanged, and the item is read with `Atom()`.
  The offset of the matching closer is returned; any `LatexConversionException` in the probe means no match (the real
  parse then reports its own error, if any, at its own position).
- The current item's bracket kind in `FunctionArgument`'s predicate is classified from the parser's own `Peek()` /
  `Take()` at the current position (saving and restoring the index), not from a separate tokenizer.
- Everything else in `FunctionArgument` (first-item rule, ending items, `FunctionEndingCommands`,
  `FunctionEndingItem`, `FunctionBracketKind`, the rule-3 continuation) is unchanged.

Token rules (R5): a new internal static class `LatexLexer` in `CorrectEqn.Core` holds:

- `IsLetter(char)`: ASCII `a`–`z`, `A`–`Z`;
- `ControlSequenceEnd(string source, int start, int limit)`: for `source[start] == '\\'`, the end offset of the
  control sequence (backslash + letters, or backslash + one character, or the lone backslash at `limit`);
- `CommentEnd(string source, int start, int limit)`: for `source[start] == '%'`, the offset of the next `\n` or
  `limit`;
- `SkipTrivia(string source, int start, int limit)`: the offset after whitespace and comments.
`LatexParser.Skip`, `LatexParser.ReadToken`, `LatexParser`'s other uses of its private `IsLetter`, and
`LatexMacros.Tokenize` / `LatexMacros.IsLetter` use these; the private `IsLetter` copies are removed. `LatexMacros`
keeps its own handling of trivia tokens and surrogate pairs (it needs them as tokens); only the shared rules move.

Exceptions / null / threading / ownership / async: unchanged.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`: `LatexParser` (lookahead), new `LatexLexer.cs`, `LatexMacros` (tokenizer
  uses `LatexLexer`).
- Relationship to existing code: the probe is a plain `LatexParser` instance; nothing outside `LatexParser` sees it.
  `LatexMacros.IsBuiltIn` (which already asks a parser instead of keeping a list) is the precedent.
- README: no change (no user-visible change besides the regression fix).
- docs/DEVELOPMENT.md, section "Design rules", add one bullet (Codex writes it):
  "Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
  that needs to know where an item ends asks the parser (a throwaway `LatexParser` on the same source) instead of
  keeping its own table; token rules live in `LatexLexer`."
- `tools/Compare-ConversionOutputs.ps1` (new, Claude writes it; Codex does not): converts a list of inputs with two
  builds of `CorrectEqn.Core.dll` in separate processes (strict and approximate) and reports every input whose OMML,
  approximation list or error differs. Used for M1.

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, `docs/WORD-BEHAVIOR.md`, `tools/` (Claude writes
  the comparison script).
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge stays in `CorrectEqn.Core`; no third-party LaTeX libraries;
  `ReadmeConsistencyTests` stay green.
- Existing tests: a prototype of the probe lookahead passed all 2467 Core tests unchanged. Every existing test must
  pass unchanged.

## 5. Non-goals

- Collecting atom classes (binary operators, relations, punctuation, spacing commands) into one table: a later task,
  together with the spacing follow-ups that use it.
- A table-driven command registry (argument counts, options) that replaces the handlers.
- Changing which items end a function argument, or the bracket kinds.
- The raw scanners inside arguments (`RawGroup`, `RawOptionalArgument`, `ColorSpecification`, `ArrayColumns`,
  `Text`'s `\label` scan) and the document-level scanners (`LatexMathLocator`, `EquationReference`), except that they
  use `LatexLexer.IsLetter` where they test letters.
- Refactoring other parser code.

## 6. Implementation freedom

- Names and placement of private helpers; how the probe is constructed (object initializer, private constructor).
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | All existing Core and Update tests (including `FunctionOperandTests.SyntacticLookahead`) | Pass unchanged | R1, R6 | Automated |
| A2 | `\begin{equation}\sin(x\tag{1})\end{equation}`, `\begin{align}\sin(x\notag)\\y\end{align}`, `\begin{align}\sin|x\nonumber|\\y\end{align}` | Convert without error; the func `e` is the opener alone (`(` / `(` / `|`); the row's tag is `(1)` / suppressed / suppressed; OMML deep-equal to the output of the build before 20261214-function-operand (26c82af), captured as XML snapshots | R3 | Automated |
| A3 | `\sin(x\tag{1})` inline | The same MisplacedToken error (kind and position) as at 739265d | R6 | Automated |
| A4 | 200 nested `\sin(` … `x` … `)` (display), 400 consecutive `\sin(x)`, and 100 nested `\sin(\frac{` … `x` … `}{2})` | Converts in under 5 seconds each (a probe that reads operands and starts nested probes grew about 1.8× per level: 297 ms at depth 16) | R4 | Automated |
| A4b | `\cos(\sum x)y` inline; `\sin(\displaystyle\cos(\sum x\displaystyle)y)` and `\displaystyle\cos(\sum x\displaystyle)y` inline, approximate conversion | The OMML is deep-equal to the output at 739265d: the bracket pair and the large operator are in the func `e` (a probe that read the large operator's operand put only `(` there) | R1, R6 | Automated |
| A5 | Lookahead leaves no trace: `\sin(\textcolor{bad}{x})` and `\sin(x\textcolor{bad}{y})` in approximate conversion (the color is read by both the probe and the real parse) | The approximation list has one `\textcolor` entry, as at 739265d | R2 | Automated |
| A6 | The same two inputs, strict | UnsupportedColor at offset 5 and 6 (the `\textcolor`), as at 739265d | R2 | Automated |
| A6b | `\frac{\sin(\displaystyle x)}{2}`, strict | Converts without error; the func `e` is `(x)`, as at 739265d (the probe takes the style switch inside the pair as the list loop does and goes on to the closer) | R6 | Automated |
| A7 | `LatexLexer`: `\alpha1` → control word `\alpha`; `\,x` → `\,`; `\` at end → `\`; `%c\nx` comment ends before `\n`; `SkipTrivia` over `  % c\n  x` stops at `x` | As stated | R5 | Automated |
| A8 | No private `IsLetter` remains in `LatexParser` or `LatexMacros`; the deleted lookahead members are gone (`FunctionLookaheadToken`, `FunctionLookaheadArgument`) | Checked by review (grep) | R1, R5 | Manual: review |
| M1 | `tools/Compare-ConversionOutputs.ps1` with the 739265d build and the new build over every string literal input of `CorrectEqn.Core.Tests` and every `tools/render-samples/*.tsv` sample, display and inline, strict and approximate | Only the A2 inputs differ | R6 | Manual: Claude runs it |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 needs no Word.

## 9. Open questions

None.
