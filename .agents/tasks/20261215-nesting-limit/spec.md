# Reject deeply nested equations instead of overflowing the stack or being refused by Word

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261215-nesting-limit
- Branch: agents/nesting-limit
- Revision 2. Revision 1 (Approved, implemented in 16debae) limited only the parser's nesting. Its M2 found that Word
  refuses to insert most of the inputs it accepts, and that nested radicals make Word's insertion exponentially slow
  (`docs/WORD-BEHAVIOR.md`, "Nesting depth"). Revision 2 keeps revision 1 (R1–R3, R5) and adds the output limits (R7),
  with new values in 3.2 and 7.

---

## 1. Objective

`LatexParser` reads nested constructs by recursion and has no bound on the nesting depth. Each level takes 0.8–1.5 KiB
of stack (measured at depth 1000 on f779efa+array-columns, conversion and `FlatOpcPackage.Create` together: `{…}` 0.81,
`\left(` 0.91, `\sin(` 0.92, `x^{…}` 1.18, `\sqrt{…}` / `\mathbf{…}` / `\textcolor` / `matrix` about 1.25, `\frac{…}`
1.39 (also through a user macro), `\sum_{…}` 1.48). The add-in converts on Word's UI thread, whose stack is 1 MiB
(`WINWORD.EXE` stack reserve, 64-bit), part of it already used by Word. A few hundred levels of nesting therefore end
Word with a `StackOverflowException`, which cannot be caught.

Word itself has two limits on what the add-in inserts (`docs/WORD-BEHAVIOR.md`, "Nesting depth", 2026-12-15):

- `Range.InsertXML` refuses a package nested more than 256 elements deep, that is a paragraph more than 251 elements
  deep counting `w:p` as 1, wherever it is inserted (main text, table cells at any table nesting, text boxes). The
  add-in then shows its generic insertion failure, which does not say why.
- Each further level of nested radicals doubles the time Word takes to insert the equation (18 levels 1.6 s, 20 6.2 s,
  24 99 s), with Word not responding meanwhile.

Success: no input ends the process by a stack overflow; an input nested deeper than the parser's limit or than Word
accepts, or with more than 18 nested radicals, is rejected with its own error kind and message; every other input
converts as before.

## 2. Requirements

- R1: Nesting is limited to `MaxNesting` = 255 levels (as TeX limits grouping levels to 255). A level is one active
  call of `LatexParser.Primary`, which every nested construct passes through: a braced group, a command and each of its
  arguments (braced or not), `\left … \right`, `\begin … \end`, and the bracket pair of a function argument such as
  `\sin(…)`. Entering a 256th level throws `LatexConversionException` with the new kind
  `LatexErrorKind.NestingLimit` at the position of the item that would open it, in strict and approximate conversion.
- R2: Before entering a level, the parser also checks the remaining stack with
  `RuntimeHelpers.EnsureSufficientExecutionStack()`; `InsufficientExecutionStackException` becomes the same
  `NestingLimit` error at the same position. This covers callers whose thread has less stack left than Word's UI thread.
- R3: The function-argument lookahead's probe parser starts at the nesting level of the list that holds the function
  (its creator's count minus one, the function's own level). Then it reads every item at most as deep as the real
  parse will: the items after an unmatched opener at the same level as the real parse (which reads them as siblings of
  the function), and the bracket's contents one level shallower than the real parse (which reads them inside the
  function and its delimiter). The stack holds at most 256 levels in all. A NestingLimit error in a probe ends the
  conversion with that error; other probe errors still mean "no match".
  - Starting the probe at its creator's count made it reach the limit one level before the real parse after an
    unmatched opener, rejecting inputs that convert (prototype: `{` ×200 `\sin(` `{` ×54 `x` `}` ×54 `}` ×200).
  - Treating the limit in a probe as "no match" would let the real parse go on with the bracket outside the function
    argument, a structure different from 71f77d7, instead of an error.
- R7 (new): After a conversion has parsed the whole input, its paragraph (the `w:p` that `OmmlConverter.Convert` and
  `ConvertApproximately` return) is checked against two output limits, in strict and approximate conversion:
  - element depth: at most `MaxParagraphDepth` = 251, counting `w:p` as 1. This is Word's `InsertXML` limit: the
    add-in's package puts the paragraph at a fixed depth 6, and Word's limit does not depend on the insertion target;
  - radical nesting: at most `MaxRadicalNesting` = 18 `m:rad` elements on any path from the paragraph down (an
    `m:rad` anywhere inside another `m:rad`, in its `m:e` or `m:deg`, counts).
  A paragraph over either limit throws the same `NestingLimit` error (no detail). The offending element is the first
  element in document order that is deeper than 251 or is the 19th nested `m:rad`. The position is that of the
  innermost item whose output contains the offending element (an item is one call of `Primary`, R1), mapped through
  the macro expansion as usual.
- R4: Every input within all the limits converts to the same OMML, approximation list and error as on `main` at
  71f77d7.
- R5: The add-in shows the new error with its own message in English and Japanese, followed by the error context, as
  for the other kinds. A strict conversion that fails with NestingLimit is not retried in approximate conversion:
  approximations replace or drop single items and do not reduce nesting, and a retry would repeat the slow cases of
  the Non-goals. (Implemented in 16debae; unchanged.)
- R6: Both READMEs describe the limits (new wording in 3.3, replacing revision 1's bullet).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
public enum LatexErrorKind
{
    // … existing members unchanged …
    DuplicateLabel, LabelTooLong,
    NestingLimit,   // new, last member
}
```

`LatexParser` (internal) gets `internal const int MaxNesting = 255;` (both in 16debae). The output limits are internal
constants of `CorrectEqn.Core`: `MaxParagraphDepth = 251`, `MaxRadicalNesting = 18`.

### 3.2 Behavioral contract

- `Primary()` (16debae, unchanged):
  1. remember the current position;
  2. if the parser's nesting count equals `MaxNesting`, throw `Error(LatexErrorKind.NestingLimit, position)`;
  3. call `RuntimeHelpers.EnsureSufficientExecutionStack()`; on `InsufficientExecutionStackException`, throw
     `Error(LatexErrorKind.NestingLimit, position)`;
  4. increment the count, run the existing body, and decrement the count in a `finally`.
  The error has no detail. Its position goes through the usual macro position mapping (an error inside a macro's
  expansion is reported at the outermost call, as for other errors).
- The probe created by the function-argument lookahead starts with its creator's nesting count minus one, and
  `FunctionBracketEnd` catches only the probe's other `LatexConversionException`s (`when` the kind is not
  NestingLimit), so a NestingLimit in the probe propagates (R3). (16debae, unchanged.)
- Output check (R7, new):
  - It runs in `OmmlConverter`'s shared conversion path on the finished `w:p`, after `Parse` and after the `m:oMath`
    wrapper (and in display mode `m:oMathPara`) is added. It runs inside the existing `try` whose `catch` maps
    positions through the macro expansion, so its error is mapped like a parser error.
  - It walks the paragraph in document order (pre-order) and stops at the first element that is deeper than 251
    (counting `w:p` as 1) or that is an `m:rad` with 18 `m:rad` ancestors. The walk is iterative: no recursion per
    level (the tree can be over 700 elements deep).
  - Position: the source position of the innermost `Primary` call whose returned elements contain the offending
    element (the element itself or an ancestor). Prototype mechanism: `Primary` adds an internal annotation with its
    start position to each element it returns that has none yet. The check takes the annotation of the nearest
    ancestor-or-self of the offending element, and 0 if there is none (no input in the table below gets 0 this way).
    An element copied by `new XElement(…)` loses its annotation and falls back to its nearest annotated ancestor.
  - Errors found during parsing (R1, R2, any other kind) come first: the output check runs only on a paragraph that
    parsed without error.
- Nothing else changes: within the limits the output is unchanged (R4).

Observed on a prototype of exactly this contract (16debae plus the output check; display mode unless stated; strict
and approximate give the same result):

| Input | Result |
|---|---|
| `{` ×254 `x` `}` ×254 | converts (braced groups add no OMML level) |
| `{` ×255 `x` `}` ×255 | NestingLimit at 255 (the `x`; parser limit) |
| `\frac{` ×122 `x` `}{2}` ×122 | converts |
| `\frac{` ×123 `x` `}{2}` ×123 | NestingLimit at 738 (the innermost `x`; paragraph depth) |
| the same ×123, inline | converts (inline has no `m:oMathPara`, one level less) |
| `\frac{` ×128 `x` `}{2}` ×128 | NestingLimit at 767 (the `{` of the 128th `\frac`; parser limit, found first) |
| `\sqrt{` ×18 `x` `}` ×18 (also inline) | converts |
| `\sqrt{` ×19 `x` `}` ×19 (also inline) | NestingLimit at 108 (the 19th `\sqrt`; radical nesting) |
| `\sqrt ` ×19 `x` | NestingLimit at 108 (the 19th `\sqrt`) |
| `\sqrt[3]{` ×19 `x` `}` ×19 | NestingLimit at 162 (the 19th `\sqrt`) |
| `\frac{\sqrt{` ×18 `x` `}}{2}` ×18 | converts |
| `\frac{\sqrt{` ×19 `x` `}}{2}` ×19 | NestingLimit at 222 (the 19th `\sqrt`) |
| `\sqrt{` ×18 `x^{\sqrt{y}}` `}` ×18 | NestingLimit at 111 (the `\sqrt` in the superscript) |
| `\sqrt{x}` ×30, side by side | converts (not nested) |
| `\sum_{` ×123 `x` `}` ×123 | converts |
| `\sum_{` ×124 `x` `}` ×124 | NestingLimit at 738 (the 124th `\sum`) |
| `x^{` ×123 `x` `}` ×123 | converts |
| `x^{` ×124 `x` `}` ×124 (also inline) | NestingLimit at 369 (the base `x` of the 124th script) |
| `x^{` ×255 `x` `}` ×255 | NestingLimit at 765 (the innermost `x`; parser limit) |
| `\left(` ×123 `x` `\right)` ×123 | converts |
| `\left(` ×124 `x` `\right)` ×124 | NestingLimit at 738 (the 124th `\left`) |
| `\sin(` ×122 `x` `)` ×122 | converts |
| `\sin(` ×123 `x` `)` ×123 | NestingLimit at 610 (the 123rd `\sin`) |
| `\sin(` ×255 `x` `)` ×255 | NestingLimit at 1274 (the `(` of the 255th `\sin`; parser limit) |
| `\begin{matrix}` ×82 `x` `\end{matrix}` ×82 | converts |
| `\begin{matrix}` ×83 `x` `\end{matrix}` ×83 | NestingLimit at 1148 (the 83rd `\begin`) |
| `\sin(\frac{` ×61 `x` `}{2})` ×61 | converts (61 `m:func`) |
| `\sin(\frac{` ×62 `x` `}{2})` ×62 | NestingLimit at 671 (the 62nd `\sin`) |
| `\mathbf{` ×127 `x` `}` ×127 | converts |
| `\mathbf{` ×128 `x` `}` ×128 | NestingLimit at 1023 (the `{` of the 128th `\mathbf`; parser limit) |
| `{` ×200 `\sin(` `{` ×54 `x` `}` ×54 `)` `}` ×200 | NestingLimit at 259 (the `x`; the real parse) |
| `{` ×200 `\sin(` `{` ×300 `x` `}` ×300 `)` `}` ×200 | NestingLimit at 260 (inside the bracket, reached by the probe one level shallower than the real parse). With the probe starting at 0 instead, the probe goes 255 levels deeper and the error is at 460 |
| `{` ×200 `\sin(` `{` ×54 `x` `}` ×54 `}` ×200 (no closing bracket) | converts, as `{` ×200 `x(` `{` ×54 `x` `}` ×54 `}` ×200 does. With the probe starting at its creator's count, NestingLimit at 259 |
| `{` ×200 `\sin(` `{` ×55 `x` `}` ×55 `}` ×200 (no closing bracket) | NestingLimit at 260, the same item as for `x(` (257, three characters earlier) |
| The two rows above with `\sin^2(`, `\operatorname{f}(`, `\lim_{x}(`, `\sin\|`, `\sin|`, `\log[` in place of `\sin(` | ×54 converts; ×55 gives NestingLimit at the same item as with `x(`, `x\|`, `x[` |
| `\newcommand{\f}[1]{\frac{#1}{2}}`, then `\f{` ×122 `x` `}` ×122 | converts |
| the same macro, `\f{` ×123 and ×128 | NestingLimit at 0 (the outermost call; paragraph depth and parser limit) |
| 100000 levels of `{`, `\frac{`, `\sqrt `, `\left(`, `\begin{matrix}` | NestingLimit within 0.4 s (parser limit) |
| `{` ×254 `x` `}` ×254 on a thread with 256 KiB stack (also 64 and 128 KiB) | NestingLimit (R2), no crash; on a 4 MiB thread it converts |

Stack used at the deepest accepted input: at most 354 KiB (measured in revision 1 for `matrix` ×254; the inputs
accepted now are a subset of those accepted then).

Add-in (`CorrectEqn`, 16debae, unchanged):

- `UiStrings`: new abstract `NestingLimit` with English "The equation is nested too deeply." and Japanese
  「数式の入れ子が深すぎます。」.
- `LatexSelectionConverter.Describe`: `LatexErrorKind.NestingLimit => UiStrings.Current.NestingLimit`.
- `LatexSelectionConverter.ReadEquation`: a strict failure with NestingLimit is rethrown without trying approximate
  conversion (R5). Other strict failures are retried as today; if the retry fails with NestingLimit, that error is
  shown, as any retry error is.
- The add-in's package (`FlatOpcPackage.Create(paragraph, paragraphPackage)`) moves the paragraph's children into a new
  `w:p` at the same depth, so R7's check on the converter's paragraph is a check of what Word receives.

Exceptions / null / threading / ownership / async: unchanged apart from the new kind.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` (`LatexInput.cs` enum, `LatexParser.cs`, `OmmlConverter.cs`, and the output
  check in a new internal type); `CorrectEqn` (`UiStrings.cs`, `LatexSelectionConverter.cs`, unchanged since 16debae).
- README changes: replace revision 1's bullet (16debae) in each file, at the same place.
  - `README.md`, section "Not supported", the bullet starting "**Very deep nesting**" becomes:
    "- **Very deep nesting**: an equation nested too deeply is rejected (“The equation is nested too deeply.”). Word
    accepts about 120 levels of fractions, scripts, large operators, `\left … \right` or functions, and about 80 levels
    of matrices. Roots (`\sqrt`) are limited to 18 levels, because each further level doubles the time Word takes to
    show the equation. Apart from these, at most 255 levels of items are read: each item (a character, symbol,
    command, braced group, `\left … \right` or environment) counts as one level, and the items in a command's
    arguments or inside a group, `\left … \right` or environment are one level deeper than it (the `x` in `{x}` is at
    level 2, and in `\frac{x}{y}` at level 3)."
  - `README.ja.md`, section 「対応していないもの」, the bullet starting 「**深すぎる入れ子**」 becomes:
    「- **深すぎる入れ子**: 入れ子が深すぎる数式は「数式の入れ子が深すぎます。」というエラーになります。Word が受け
    付ける入れ子は、分数・添字・大型演算子・`\left … \right`・関数でおよそ 120 段、行列でおよそ 80 段までです。根号
    （`\sqrt`）は、1 段増えるごとに Word の表示にかかる時間が倍になるため、18 段までとしています。このほか、読み取る
    入れ子は 255 段までです。数式の要素（文字、記号、コマンド、波かっこのグループ、`\left … \right`、環境）はそれぞれ
    1 段と数え、コマンドの引数や、グループ・`\left … \right`・環境の中にある要素は、それより 1 段深くなります
    （`{x}` の `x` は 2 段目、`\frac{x}{y}` の `x` は 3 段目です）。」
  - Each bullet is one line in the file (the existing bullets of these lists are not wrapped); the line breaks above
    are only for this spec.
  - A prototype with both bullets passed `ReadmeConsistencyTests`.

## 4. Constraints

- Compatibility: the new enum member is added last; no other public API change; net472.
- Dependencies: none added.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings,
  `CorrectEqn.Update`, `docs/`, `tools/`; the add-in code of 16debae (`UiStrings.cs`, `LatexSelectionConverter.cs`).
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean. The add-in project
  enables nullable per file (`#nullable enable`); keep that.
- Design rules (docs/DEVELOPMENT.md): all LaTeX and OMML knowledge stays in `CorrectEqn.Core`; the add-in only maps the
  kind to a message; `ReadmeConsistencyTests` stay green; both README versions say the same thing (README wording
  rules).
- Existing tests whose expectations change: two rows of `ParserGrammarTests.LookaheadDoesNotGrowExponentially`
  (`CorrectEqn.Core.Tests/ParserGrammarTests.cs` lines 49 and 51), whose inputs are deeper than Word accepts:
  `(@"\sin(", ")", 200, true)` becomes count 120, and `(@"\sin(\frac{", "}{2})", 80, true)` (100 on `main`, 80 since
  16debae) becomes count 60. The test still checks that the lookahead does not grow exponentially. A prototype of 3.2
  run against the full suite failed only these two rows and the revision 1 tests of `NestingLimitTests` whose values
  3.2 changes; all other Core tests pass unchanged; the Update tests are not affected.
- `NestingLimitTests` (added in 16debae) is updated to the acceptance criteria of this revision; its cases that 3.2
  still lists keep their values.

## 5. Non-goals

- The cost of the function-argument lookahead on deep `\sin(` nesting: each of the up to 255 levels probes to the end
  of the input, so `\sin(` ×10000 takes 5.4 s and ×100000 54 s before the error (on 71f77d7, ×3000 takes 14 s and
  deeper inputs overflow the stack). A separate task.
- Limits on input length, macro expansion (unchanged at 1000 calls), or OMML size other than R7.
- Time limits on other OMML constructs: at their deepest accepted nesting all the others measured insert within 0.3 s.
- Running the conversion on a thread with a larger stack.
- Changing how other recursion-free parts (macro expansion, array column specification) are bounded.
- Telling apart the add-in's insertion failures for other reasons Word refuses a package.

## 6. Implementation freedom

- Name of the nesting count field; whether the stack check is a helper method. (Decided in 16debae.)
- Name and placement of the output check and its annotation type, and how positions reach the check, as long as the
  positions of 3.2 hold.
- Test class name and placement; how tests build deep inputs.
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | All existing Core and Update tests, with the two rows of `ParserGrammarTests.LookaheadDoesNotGrowExponentially` changed as in 4 (200 → 120, 80 → 60) | Pass; no other test of `main` is changed | R4 | Automated |
| A2 | The "converts" rows of the table in 3.2 (`{` ×254, `\frac{` ×122, inline `\frac{` ×123, `\sqrt{` ×18 display and inline, `\frac{\sqrt{` ×18, `\sqrt{x}` ×30, `\sum_{` ×123, `x^{` ×123, `\left(` ×123, `\sin(` ×122, `matrix` ×82, `\mathbf{` ×127, the macro `\f{` ×122), strict and approximate | Convert without error | R1, R4, R7 | Automated |
| A3 | The NestingLimit rows of the table in 3.2 with their modes and positions (parser limit: `{` ×255 → 255, `\frac{` ×128 → 767, `x^{` ×255 → 765, `\sin(` ×255 → 1274, `\mathbf{` ×128 → 1023, macro `\f{` ×128 → 0; output limits: `\frac{` ×123 → 738, `\sqrt{` ×19 → 108 display and inline, `\sqrt ` ×19 → 108, `\sqrt[3]{` ×19 → 162, `\frac{\sqrt{` ×19 → 222, `\sqrt{` ×18 `x^{\sqrt{y}}` → 111, `\sum_{` ×124 → 738, `x^{` ×124 → 369 display and inline, `\left(` ×124 → 738, `\sin(` ×123 → 610, `matrix` ×83 → 1148, macro `\f{` ×123 → 0), strict and approximate | `LatexConversionException`, kind NestingLimit, that position, no detail | R1, R3, R7 | Automated |
| A3a | The boundary pairs of R7: for `\frac{` (122/123), `\sum_{` (123/124), `\sin(` (122/123), `matrix` (82/83), the test computes the element depth of the accepted input's strict paragraph itself (`w:p` = 1); for `\sqrt{` (18/19), its nesting of `m:rad` | Depth 251 for `\frac{` ×122, `\sum_{` ×123 and `matrix` ×82, and 250 for `\sin(` ×122 (whose ×123 at 252 is rejected); 18 nested `m:rad` for `\sqrt{` ×18. Together these pin the limits to exactly 251 and 18 (prototype values) | R7 | Automated |
| A4 | 100000 levels of `{`, `\frac{`, `\sqrt `, `\left(`, `\begin{matrix}`, strict and approximate | NestingLimit; the test process does not crash; each conversion under 2 seconds | R1 | Automated |
| A5 | `{` ×254 `x` `}` ×254 converted on a `Thread` with a 256 KiB stack | NestingLimit (from the stack check), no crash; the same input on a 4 MiB thread converts | R2 | Automated |
| A6 | `{` ×200 `\sin(` `{` ×300 `x` `}` ×300 `)` `}` ×200, strict and approximate | NestingLimit at 260. Checked on the prototype: with the probe starting at 0, the position is 460, so this case fails if the probe does not inherit the count | R3 | Automated |
| A6a | The unmatched rows of 3.2: `{` ×200 + head + `{` ×54 `x` `}` ×54 + `}` ×200 for the heads `\sin(`, `\sin^2(`, `\operatorname{f}(`, `\lim_{x}(`, `\sin\|`, `\sin|`, `\log[`, and the same with ×55 | ×54 converts; ×55 gives NestingLimit at the innermost `x` (position 200 + head length + 55) | R3 | Automated |
| A6b | The `\sin(\frac{` rows of 3.2 (×61 and ×62) | ×61 converts with 61 `m:func`; ×62 gives NestingLimit at 671 | R1, R3, R7 | Automated |
| A7 | Review: `UiStrings` has the English and Japanese texts of 3.2; `Describe` maps the kind; `ReadEquation` does not retry a NestingLimit failure (all unchanged since 16debae); the output check is iterative | As stated | R5, R7 | Manual: review |
| M1 | `tools/Compare-ConversionOutputs.ps1`, 71f77d7 build vs new build | 0 cases differ (prototype: 12736 cases, 0 differ) | R4 | Manual: Claude runs it |
| M2 | `tools/Invoke-ConversionRender.ps1` (hidden Word; Word closed first) with the deepest accepted inputs: `{` ×254, `\frac{` ×122, `\sqrt{` ×18, `\sum_{` ×123, `x^{` ×123, `\left(` ×123, `\sin(` ×122, `\begin{matrix}` ×82 (display), and `\frac{` ×123 inline | Word inserts every one (no "InsertXML refused" line in the report) and the run ends within 5 minutes | R7 | Manual: Claude runs it |
| M3 | In Word with the add-in (Japanese UI): select and convert `$` + `{` ×300 + `x` + `}` ×300 + `$`, a 100000-level `\frac{` input, `$$` + `\frac{` ×123 + `x` + `}{2}` ×123 + `$$`, and `$$` + `\sqrt{` ×19 + `x` + `}` ×19 + `$$` | Each shows 「数式の入れ子が深すぎます。」 with the error context, with no approximation dialog before it; Word keeps running; the document is unchanged | R1, R5, R7 | Manual: the human, with steps from Claude |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M2 needs Word closed; M3 is done by the human in Word.

## 9. Open questions

None.
