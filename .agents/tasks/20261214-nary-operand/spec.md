# Keep bracket pairs whole in a large operator's operand

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261214-nary-operand
- Branch: agents/nary-operand

---

## 1. Objective

A large operator's operand (`m:nary`'s `m:e`) ends at the first `+`, `-`, relation, etc. (`OperandEnd`), even inside
brackets. `\int(-x)\,dx` and `\sum_{i}(-1)^i a_i` therefore put only `(` in `m:e`; Word treats the following `−` as a
binary operator and draws "∫( − x)" and "∑( − 1)ⁱ" (render-checked 2026-12-14). The same Word behavior was fixed for
functions in 20261214-function-operand.

Success: a bracket or bar pair that starts in the operand stays whole in `m:e`, so these show as in LaTeX.

Principle (as in 20261214-function-operand): `m:e` is a layout container. Its extent changes only by bracket
matching; characters are never added or moved, and nothing is regrouped beyond the matched pair. When the pair has no
match, keep today's extent.

## 2. Requirements

- R1: In a large operator's operand, when an item at depth 0 is an opener or a bar that has a matching item, the
  operand runs at least through the matching item (with its scripts): items between them never end the operand.
- R2: After the matching item, the operand continues and ends by today's rule.
- R3: An opener or bar without a matching item is an ordinary item, as today.
- R4: Everything else is unchanged: which items end the operand outside a pair, functions, the lookahead probe
  (which reads only a large operator's head), and `\sideset`.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

The operand of `Nary` (today `SequenceContent(OperandEnd)`) is read with this predicate, evaluated at each item start:

1. If the current position is at or before the end of the pair the operand is inside (the matching item found in
   step 3), the operand continues.
2. Otherwise, if `OperandEnd()` holds, the operand ends (today's rule).
3. Otherwise, if the item is an opener or a bar (classified exactly as for function arguments: `FunctionBracketKind`,
   a sized delimiter `\bigl(` etc. taking the kind of its delimiter, `\bigm…` none), find its matching item with the
   existing lookahead (`FunctionBracketEnd`: same openers and closers, openers and closers match across kinds, a bar
   matches only a bar of the same kind, `\tag`/`\notag`/`\nonumber` or a list end before the match means no match).
   If there is a match, remember its start; the operand continues.
4. Otherwise the operand continues.

Examples (current build → required; `e{…}` is the `m:nary` operand, `−` the converted minus):

- `\int(-x)\,dx`: `e{(}` then `−x)  dx` → `e{(−x) dx}` (thin space included).
- `\sum_{i}(-1)^i a_i`: `e{(}` then `−1)ⁱ aᵢ` → everything in `e`.
- `\sum_i (a_i+b_i)`, `\sum_i [a-b]`, `\sum_i |a_i-b|`, `\sum_i \|x-y\|`, `\sum_i \bigl(a-b\bigr)`: the pair in `e`.
- `\int_0^1 (x-1)\,dx+C`: `e{(x−1) dx}`, then `+C` outside (R2).
- `\sum_i(a-b)=c`: `e{(a−b)}`, then `=c` outside.
- `\sum_i(\sum_j(-1)^j)`: the inner operand holds `(−1)ʲ`, and the outer operand holds the inner sum and the final `)`.
- `\sum_i (\displaystyle a-b)` (inline): the style switch inside the pair stays in `e` with `(a−b)`.
- Unchanged: `\sum_i (a-b`, `\sum_i |a-b`, `\sum_i |a-b\|` (no match: `e{(a}` / `e{|a}`); `\sum_i (a_i) b_i - c`;
  `(\sum_i a_i)^2` (a closer at depth 0 still does not end the operand, as today);
  `\begin{equation}\sum_i(a-b\tag{1})\end{equation}` (`e{(a}`, tag `(1)`); `\sum_i \sin(-x_i)`.

All examples above were checked with a prototype of this rule against the current build; across every string literal
of the Core tests and every render sample at 45537be, the prototype changed only `\int(-x)` (4 of 11356 cases; see
7. A12).

Exceptions / null / threading / ownership / async: unchanged.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`, `LatexParser` (`Nary` and a new private predicate or method for its operand).
- Relationship to existing code: reuses `CurrentFunctionBracket`, `FunctionBracketKind` and `FunctionBracketEnd`.
  These private helpers may be renamed to names not tied to functions (for example `CurrentBracket`), since both
  operands now use them; nothing else about them changes.
- README: no change (the large-operator row and the function paragraph need no new wording; this is a display fix).
- `docs/WORD-BEHAVIOR.md` (Claude writes it, Codex does not): one row in "Not shown as intended":
  `−` after an `m:nary` whose `m:e` holds only `(` → binary-operator spacing ("∫( − x)") → a whole bracket pair in
  a large operator's operand goes into `m:e`.

## 4. Constraints

- Compatibility: no breaking changes to the public API; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, the add-in project, `CorrectEqn.Update`, `docs/WORD-BEHAVIOR.md`, `tools/`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge stays in `CorrectEqn.Core`; command syntax is defined only
  by the parser's handlers, and code that needs to know where an item ends asks the parser (here: the existing
  lookahead probe), not a table of its own; `ReadmeConsistencyTests` stay green.
- Existing tests: exactly one existing test row changes:
  `CorrectEqn.Core.Tests/FunctionOperandTests.cs` line 209, `ExistingOutputIsUnchanged` with `\int(-x)` (it pinned the
  large-operator output as out of scope for 20261214-function-operand). Replace its expected XML with the new output
  (`m:e` holding `(−x)`), or move the input to the new tests and delete the row; keep `\sum_i a_i,b_i` there.
  Every other existing test must pass unchanged (the prototype passed the other 2510).

## 5. Non-goals

- Ending the operand at a closer at depth 0 (`(\sum_i a_i)^2` keeps `)²` in `e`; it renders as in LaTeX today).
- Changing `OperandEnd` (which items end an operand outside a pair), function arguments, or the probe.
- The spacing follow-ups (`\xrightarrow`, `\iff`, `:`, `!`, `\triangle`, `aligned`) and an atom-class table.
- Refactoring other parser code.

## 6. Implementation freedom

- Names and placement of the predicate; whether the bracket helpers are renamed (3.3).
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

`e` below is the `m:e` of the `m:nary`. "Only child" means the `m:nary` is the only child of `m:oMath` (nothing of
the operand is left outside).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\int(-x)\,dx` display | Only child; `e`'s text is `(−x)` + U+2009 + `dx` | R1 | Automated |
| A2 | `\sum_{i}(-1)^i a_i`, display and inline | Only child; `e` holds the `−` run, the `m:sSup` on `)`, and the `m:sSub` `aᵢ` | R1 | Automated |
| A3 | `\sum_i (a_i+b_i)`, `\sum_i [a-b]` | Only child; `e` holds the `+` / `−` run and the closer | R1 | Automated |
| A4 | `\sum_i |a_i-b|`, `\sum_i \|x-y\|`, `\sum_i \bigl(a-b\bigr)` | Only child; `e` holds the `−` run and the closing bar / bracket | R1 | Automated |
| A5 | `\int_0^1 (x-1)\,dx+C`; `\sum_i(a-b)=c` | `e`'s text is `(x−1)` + U+2009 + `dx` / `(a−b)`; `+C` / `=c` follow the `m:nary` | R2 | Automated |
| A6 | `\sum_i(\sum_j(-1)^j)` | The outer `e` holds the inner `m:nary` and the final `)`; the inner `e` holds `(`, `−1` and the `m:sSup` | R1 | Automated |
| A7 | `\sum_i (\displaystyle a-b)` inline | Only child; `e` holds `a`, `−`, `b` and `)` | R1 | Automated |
| A8 | `\sum_i (a-b`, `\sum_i |a-b`, `\sum_i |a-b\|`, `\sum_i (a_i) b_i - c`, `(\sum_i a_i)^2`, `\begin{equation}\sum_i(a-b\tag{1})\end{equation}`, `\sum_i \sin(-x_i)` | OMML deep-equal to the output at 45537be (captured as XML snapshots) | R3, R4 | Automated |
| A9 | The same `\tag` input | Converts without error; the row's tag is `(1)` | R4 | Automated |
| A10 | Approximate conversion of `\sum_i(\textcolor{bad}{a}-b)` | One `\textcolor` approximation entry (the probe adds none) | R4 | Automated |
| A11 | Existing tests | All pass; only the `\int(-x)` row of `ExistingOutputIsUnchanged` changes (see 4.) | R4 | Automated |
| A12 | `tools/Compare-ConversionOutputs.ps1` run from a checkout of 45537be (so the inputs are the string literals of the Core tests and the render samples at 45537be, not the new tests), comparing the 45537be build with the new build | Exactly 4 cases differ: `\int(-x)` in Display and Inline, strict and approximate (the prototype gave the same 4 of 11356 cases) | R4 | Manual: Claude runs it |
| M1 | Render (hidden Word, Word closed) `tools/render-samples/nary-operand.tsv` (Claude writes it): the A1–A7 inputs and `(\sum_i a_i)^2` | No gap after `(` and unary `−` in A1/A2 (as in `\sum_i{(-1)^i a_i}`); A3–A7 look as today or tighter; `(\sum_i a_i)^2` unchanged | R1, R2 | Manual: Claude runs it |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. A12 needs no Word; M1 needs Word closed.

## 9. Open questions

None.
