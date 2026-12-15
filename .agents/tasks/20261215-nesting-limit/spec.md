# Reject deeply nested equations instead of overflowing the stack

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261215-nesting-limit
- Branch: agents/nesting-limit

---

## 1. Objective

`LatexParser` reads nested constructs by recursion and has no bound on the nesting depth. Each level takes 0.8–1.5 KiB
of stack (measured at depth 1000 on f779efa+array-columns, conversion and `FlatOpcPackage.Create` together: `{…}` 0.81,
`\left(` 0.91, `\sin(` 0.92, `x^{…}` 1.18, `\sqrt{…}` / `\mathbf{…}` / `\textcolor` / `matrix` about 1.25, `\frac{…}`
1.39 (also through a user macro), `\sum_{…}` 1.48). The add-in converts on Word's UI thread, whose stack is 1 MiB
(`WINWORD.EXE` stack reserve, 64-bit), part of it already used by Word. A few hundred levels of nesting therefore end
Word with a `StackOverflowException`, which cannot be caught.

Success: no input ends the process by a stack overflow; an input nested deeper than a fixed limit is rejected with its
own error kind and message; every input within the limit converts as before.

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
- R4: Every input within the limit converts to the same OMML, approximation list and error as on `main` at 71f77d7.
- R5: The add-in shows the new error with its own message in English and Japanese, followed by the error context, as
  for the other kinds. A strict conversion that fails with NestingLimit is not retried in approximate conversion:
  approximations replace or drop single items and do not reduce nesting, and a retry would repeat the slow cases of
  the Non-goals.
- R6: Both READMEs describe the limit.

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

`LatexParser` (internal) gets `internal const int MaxNesting = 255;`.

### 3.2 Behavioral contract

- `Primary()`:
  1. remember the current position;
  2. if the parser's nesting count equals `MaxNesting`, throw `Error(LatexErrorKind.NestingLimit, position)`;
  3. call `RuntimeHelpers.EnsureSufficientExecutionStack()`; on `InsufficientExecutionStackException`, throw
     `Error(LatexErrorKind.NestingLimit, position)`;
  4. increment the count, run the existing body, and decrement the count in a `finally`.
  The error has no detail. Its position goes through the usual macro position mapping (an error inside a macro's
  expansion is reported at the outermost call, as for other errors).
- The probe created by the function-argument lookahead starts with its creator's nesting count minus one, and
  `FunctionBracketEnd` catches only the probe's other `LatexConversionException`s (`when` the kind is not
  NestingLimit), so a NestingLimit in the probe propagates (R3).
- Nothing else changes: within the limit the output is unchanged (R4).

Observed on a prototype of exactly this contract (strict and approximate give the same error):

| Input (display) | Result |
|---|---|
| `{` ×254 `x` `}` ×254 | converts |
| `{` ×255 `x` `}` ×255 | NestingLimit at 255 (the `x`) |
| `\frac{` ×127 `x` `}{2}` ×127 | converts |
| `\frac{` ×128 `x` `}{2}` ×128 | NestingLimit at 767 (the `{` of the 128th `\frac`) |
| `\sqrt ` ×254 `x` | converts |
| `\sqrt ` ×255 `x` | NestingLimit at 1530 (the `x`) |
| `x^{` ×255 `x` `}` ×255 | NestingLimit at 765 (the innermost `x`) |
| `\sin(` ×254 `x` `)` ×254 | converts |
| `\sin(` ×255 `x` `)` ×255 | NestingLimit at 1274 (the `(` of the 255th `\sin`) |
| `\sin(\frac{` ×84 `x` `}{2})` ×84 | converts (84 `m:func`) |
| `\sin(\frac{` ×85 `x` `}{2})` ×85 | NestingLimit at 935 (the `x`) |
| `{` ×200 `\sin(` `{` ×54 `x` `}` ×54 `)` `}` ×200 | NestingLimit at 259 (the `x`; the real parse) |
| `{` ×200 `\sin(` `{` ×300 `x` `}` ×300 `)` `}` ×200 | NestingLimit at 260 (inside the bracket, reached by the probe one level shallower than the real parse). With the probe starting at 0 instead, the probe goes 255 levels deeper and the error is at 460 |
| `{` ×200 `\sin(` `{` ×54 `x` `}` ×54 `}` ×200 (no closing bracket) | converts, as `{` ×200 `x(` `{` ×54 `x` `}` ×54 `}` ×200 does. With the probe starting at its creator's count, NestingLimit at 259 |
| `{` ×200 `\sin(` `{` ×55 `x` `}` ×55 `}` ×200 (no closing bracket) | NestingLimit at 260, the same item as for `x(` (257, three characters earlier) |
| The two rows above with `\sin^2(`, `\operatorname{f}(`, `\lim_{x}(`, `\sin\|`, `\log[` in place of `\sin(` | ×54 converts; ×55 gives NestingLimit at the same item as with `x(`, `x\|`, `x[` |
| `\newcommand{\f}[1]{\frac{#1}{2}}`, then `\f{` ×128 `x` `}` ×128 | NestingLimit at 0 (the outermost call) |
| 100000 levels of `{`, `\frac{`, `\sqrt `, `\left(`, `\begin{matrix}` | NestingLimit within 0.4 s |
| `matrix` ×254 on a thread with 256 KiB stack | NestingLimit (R2), no crash |

Stack used at the deepest accepted input, on a 64-bit thread (conversion and `FlatOpcPackage.Create`): at most
354 KiB (`matrix` ×254; `x^{…}` ×254 329 KiB, `\sin(` ×254 265 KiB, `\frac` ×127 207 KiB).

Add-in (`CorrectEqn`):

- `UiStrings`: new abstract `NestingLimit` with English "The equation is nested too deeply." and Japanese
  「数式の入れ子が深すぎます。」.
- `LatexSelectionConverter.Describe`: `LatexErrorKind.NestingLimit => UiStrings.Current.NestingLimit`.
- `LatexSelectionConverter.ReadEquation`: a strict failure with NestingLimit is rethrown without trying approximate
  conversion (R5). Other strict failures are retried as today; if the retry fails with NestingLimit, that error is
  shown, as any retry error is.

Exceptions / null / threading / ownership / async: unchanged apart from the new kind.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` (`LatexInput.cs` enum, `LatexParser.cs`); `CorrectEqn` (`UiStrings.cs`,
  `LatexSelectionConverter.cs`).
- README changes:
  - `README.md`, section "Not supported", new bullet before "**More than one equation per selection**":
    "- **Very deep nesting**: an equation nested more than 255 levels deep is rejected (“The equation is nested too
    deeply.”). Each item (a character, symbol, command, braced group, `\left … \right` or environment) counts as one
    level, and the items in a command's arguments or inside a group, `\left … \right` or environment are one level
    deeper than it: the `x` in `{x}` is at level 2, and in `\frac{x}{y}` at level 3."
  - `README.ja.md`, section 「対応していないもの」, new bullet before 「**1 つの選択範囲に複数の式**」:
    「- **深すぎる入れ子**: 入れ子が 255 段を超える数式は「数式の入れ子が深すぎます。」というエラーになります。数式の
    要素（文字、記号、コマンド、波かっこのグループ、`\left … \right`、環境）はそれぞれ 1 段と数え、コマンドの引数や、
    グループ・`\left … \right`・環境の中にある要素は、それより 1 段深くなります。たとえば `{x}` の `x` は 2 段目、
    `\frac{x}{y}` の `x` は 3 段目です。」
  - Each bullet is one line in the file (the existing bullets of these lists are not wrapped).
  - A prototype with both bullets passed `ReadmeConsistencyTests` (`\frac` is named in Supported).

## 4. Constraints

- Compatibility: the new enum member is added last; no other public API change; net472.
- Dependencies: none added.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings,
  `CorrectEqn.Update`, `docs/`, `tools/`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean. The add-in project
  enables nullable per file (`#nullable enable`); keep that.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge stays in `CorrectEqn.Core`; the add-in only maps the kind to
  a message; `ReadmeConsistencyTests` stay green; both README versions say the same thing (README wording rules).
- Existing tests whose expectations change: one. A prototype of 3.2 with the README bullets, run against the full
  suite, failed only `ParserGrammarTests.LookaheadDoesNotGrowExponentially` row `(@"\sin(\frac{", "}{2})", 100, true)`
  (`CorrectEqn.Core.Tests/ParserGrammarTests.cs` line 52): 100 levels of `\sin(\frac{` are over the limit (84 is the
  most that converts). Change that row's count to 80; the test still checks that the lookahead does not grow
  exponentially. All 2984 other Core tests pass unchanged; the Update tests are not affected.

## 5. Non-goals

- The cost of the function-argument lookahead on deep `\sin(` nesting: each of the up to 255 levels probes to the end
  of the input, so `\sin(` ×10000 takes 5.4 s and ×100000 54 s before the error (on 71f77d7, ×3000 takes 14 s and
  deeper inputs overflow the stack). A separate task.
- Limits on input length, macro expansion (unchanged at 1000 calls), or OMML size.
- Running the conversion on a thread with a larger stack.
- Changing how other recursion-free parts (macro expansion, array column specification) are bounded.

## 6. Implementation freedom

- Name of the nesting count field; whether the stack check is a helper method.
- Test class name and placement; how tests build deep inputs.
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | All existing Core and Update tests, with the one row of `ParserGrammarTests.LookaheadDoesNotGrowExponentially` changed as in 4 (count 100 → 80) | Pass; no other test is changed | R4 | Automated |
| A2 | The "converts" rows of the table in 3.2 (`{` ×254, `\frac{` ×127, `\sqrt ` ×254, `\sin(` ×254), strict and approximate | Convert without error | R1, R4 | Automated |
| A3 | The NestingLimit rows of the table in 3.2 with their positions (`{` ×255 → 255, `\frac{` ×128 → 767, `\sqrt ` ×255 → 1530, `x^{` ×255 → 765, `\sin(` ×255 → 1274, the macro row → 0), strict and approximate | `LatexConversionException`, kind NestingLimit, that position, no detail | R1, R3 | Automated |
| A4 | 100000 levels of `{`, `\frac{`, `\sqrt `, `\left(`, `\begin{matrix}`, strict and approximate | NestingLimit; the test process does not crash; each conversion under 2 seconds | R1 | Automated |
| A5 | `\begin{matrix}` ×254 `x` `\end{matrix}` ×254 converted on a `Thread` with a 256 KiB stack | NestingLimit (from the stack check), no crash; the same input on a 4 MiB thread converts | R2 | Automated |
| A6 | `{` ×200 `\sin(` `{` ×300 `x` `}` ×300 `)` `}` ×200, strict and approximate | NestingLimit at 260. Checked on the prototype: with the probe starting at 0, the position is 460, so this case fails if the probe does not inherit the count | R3 | Automated |
| A6a | The unmatched rows of 3.2: `{` ×200 + head + `{` ×54 `x` `}` ×54 + `}` ×200 for the six heads (`\sin(`, `\sin^2(`, `\operatorname{f}(`, `\lim_{x}(`, `\sin\|`, `\log[`), and the same with ×55 | ×54 converts; ×55 gives NestingLimit at the innermost `x` (position 200 + head length + 55). Checked on the prototype: with the probe starting at its creator's count, ×54 fails, so this case fails if the minus one is lost | R3 | Automated |
| A6b | The `\sin(\frac{` rows of 3.2 (×84 and ×85) | ×84 converts with 84 `m:func`; ×85 gives NestingLimit at 935 | R1, R3 | Automated |
| A7 | Review: `UiStrings` has the English and Japanese texts of 3.2; `Describe` maps the kind; `ReadEquation` does not retry a NestingLimit failure | As stated | R5 | Manual: review |
| M1 | `tools/Compare-ConversionOutputs.ps1`, 71f77d7 build vs new build | 0 cases differ | R4 | Manual: Claude runs it |
| M2 | `tools/Invoke-ConversionRender.ps1` (hidden Word; Word closed first) with the deepest accepted inputs: `{` ×254, `x^{` ×254, `\frac{` ×127, `\sqrt{` ×127, `\left(` ×254, `\begin{matrix}` ×254, `\sin(` ×254, `\sum_{` ×127 | Word inserts and renders each without error | R1 | Manual: Claude runs it |
| M3 | In Word with the add-in (Japanese UI): select and convert `$` + `{` ×300 + `x` + `}` ×300 + `$`, and a 100000-level `\frac{` input | The error 「数式の入れ子が深すぎます。」 with the error context is shown, with no approximation dialog before it; Word keeps running; the document is unchanged | R1, R5 | Manual: the human, with steps from Claude |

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
