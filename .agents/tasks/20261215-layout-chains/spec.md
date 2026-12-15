# Break chains of single-structure arguments instead of limiting nested radicals

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261215-layout-chains
- Branch: agents/layout-chains
- Revision 2 (after implementation 262d8e2): M3 found that the outer accents of an `m:acc` chain over an italic
  letter move; probes showed no breaker placement avoids it (1, M3). M1's expectation now accounts for the task's own
  sample files. Design and code are unchanged.
- Revision 3 (human's decision after M4): each broken level costs two extra caret stops in Word (1). The steps left
  unbroken per path go from 3 to 6, so only chains of 8 or more levels get breakers; the breaker stays the hidden
  phantom. Values in 1, 2, 3.1, 3.2, 4, 6 and 7 are recomputed on a prototype with 6.

---

## 1. Objective

Task 20261215-nesting-limit (released in 1.11.1) rejects more than 18 nested `m:rad`, because nested radicals made
Word exponentially slow. New probes (2026-12-15, hidden Word, timing `Range.InsertXML`, then layout
(`Information` + `ComputeStatistics`), then rendering (`EnhMetaFileBits`) separately) show that this limit has the
wrong shape:

- `InsertXML` itself takes 0.1 s at any depth. The cost is in Word's layout and rendering, also in a visible Word: the
  human typed `√(√(…))` in Word's equation editor and saw lag from about 10 levels and a long delay at about 15. The
  human saw the same slowdown at 15 levels on another PC with Word 365 and without CorrectEqn, so it is Word's
  behaviour, not this machine's.
- The cost doubles with each **step**: a structure whose base argument (`m:e`) holds nothing but one other structure
  of the kinds `m:rad`, `m:sSup`, `m:sSub`, `m:sSubSup`, `m:sPre` (base), `m:acc`, `m:bar`, `m:borderBox`, `m:limLow`,
  `m:limUpp`. Layout: `\sqrt{R}` 14 levels 0.7 s, 18 10.4 s; `\sqrt{R^2}` (two steps per level) 8 levels 0.7 s,
  12 levels 166 s; `\hat{R}`, `\overline{R}`, `\boxed{R}`, `{R}_2`, `\underset{2}{R}` alone 22 levels 0.7 s.
- Steps multiply along a path even when they are not adjacent: breaking only every 4th step left `\sqrt{R}` at 18
  levels 1.0 s and `\sqrt{R^2}` at 10 levels 1.3 s.
- Not steps (24 levels within 0.2 s): `1+\sqrt{2+\sqrt{…}}` (the human's sample, also made in Word's editor),
  `\sqrt{R+1}`, `\sqrt{\left(R\right)}`, `\sqrt{\frac{R}{2}}`, `\left(R\right)`, `\frac{R}{2}`, `x^{R}`,
  `\left(R\right)^2`, radicals alternating with `\left(…\right)`, `m:groupChr`, `m:box`, `m:phant`, `m:func`,
  `m:nary`, and nesting in a radical degree, a lower limit or a left subscript.
- So 1.11.1 rejects inputs that are fast (the human's `1+\sqrt{2+…}` with 19 or more radicals) and accepts inputs that
  hang Word: `\sqrt{`…`^2}` with 18 radicals has 35 steps (12 levels already took 166 s).

An invisible element next to the inner structure ends a step. The hidden zero-size phantom that `\sideset` already
emits (`m:phant` with `show` 0, `zeroWid`, `zeroAsc`, `zeroDesc` 1 and an empty `m:e`) made every chain above fast at
24 levels (layout 0.2 s or less), rendered pixel-identical to the plain chain for every kind except `m:acc`, and was
kept by a save and reopen. For `m:acc` over a letter (`\hat{` ×6 `x`, also `A`), each accent whose base holds a breaker
moves left by about a sixth of the accent's width: Word no longer aligns it with the letter's slant (the accents below
it keep their place). The same happens with the breaker after the inner structure, with a zero-width space before or
after it, with `m:box`, and with a shown `m:phant`; it does not happen over a radical (`\sqrt{\hat{` …). Leaving
`m:acc` out of the chain structures is no option: `\hat{` alone takes 0.7 s at 22 levels and doubles further. This
affects only accents stacked eight or more deep over a letter (at least 7 steps).

Every breaker costs caret stops: in Word, Left / Right needs three presses instead of one to leave a level whose
radicand starts with the breaker (the human, `\sqrt{` ×24; a hidden-Word count over `\sqrt{` ×8 with 4 broken levels
gave 25 positions instead of 17). A zero-width space costs one extra stop, `m:d` without delimiters and `m:box` two;
the human chose to keep the phantom, which adds no character to the equation, and to break fewer levels.

Leaving the outermost steps unbroken is much slower (`\sqrt{R}` 24 levels, 8 outermost unbroken: 0.5 s vs 0.1 s).
Leaving the innermost `T` steps unbroken (prototype of 3.2) costs `2^T` on the innermost part only. Worst layout of
the M2 inputs by `T`: 3: 4.2 s, 4: 4.3 s, 5: 5.0 s, 6: 5.1 s, 8: 8.6 s, 10: 22.5 s, 12: 78.1 s (all `\sqrt{` ×123;
for comparison Word's own breaker-free `1+\sqrt{2+…}` with 122 radicals: 3.4 s to 3.6 s). The same `T` also multiplies
a large equation inside an unbroken chain: `1+\sqrt{2+…}` with 40 radicals (0.4 s) inside `\sqrt{` × (`T`+1) took
1.2 s at 6, 3.9 s at 8 and 57 s at 12. `T` = 6 is the value chosen (3.2).

Success: no output limit on radicals; the deepest accepted inputs measured in M2 lay out in Word within 6 seconds each
(prototype: worst `\sqrt{` ×123, 5.1 s, where the human's breaker-free `1+\sqrt{2+…}` ×122 takes 3.5 s); equations
that `main` (f55a1e0) converts and that have at most 6 steps on every path convert exactly as on `main`.
The 6 seconds are an acceptance criterion for the measured inputs, not a guarantee for arbitrary inputs: other
combinations of structures, long equations with many deep parts, or a slower PC can take longer (5. Non-goals).

## 2. Requirements

- R1: The radical nesting limit (`MaxRadicalNesting` = 18) is removed. An input is rejected with `NestingLimit` only by
  the parser limit (255, unchanged), the stack check (unchanged) and the paragraph depth limit (251, unchanged).
- R2: After parsing, the converter inserts the breaker of 3.2 into steps so that no path from the paragraph down has
  more than 6 steps, choosing the outermost steps (3.2). This applies to strict and approximate conversion, display
  and inline mode.
- R3: An input that `main` (f55a1e0) converts, and whose paragraph has no path with more than 6 steps, converts to the
  same OMML and approximation list as on `main`; an input that `main` rejects for a reason other than the radical limit
  gets the same error as on `main`.
  - Inputs that `main` rejects only because of the radical limit now convert, also when they have at most 6 steps on
    every path and therefore get no breaker. Examples (3.2): the human's `1+\sqrt{2+…}` with 23 radicals,
    `\frac{\sqrt{` ×19, `\sqrt[` ×19 (degrees), and in general any 19 or more nested radicals separated by text,
    `\left … \right`, fractions or other structures that are not steps. Their output is what `main` would produce
    without the radical limit.
- R4: Errors: the paragraph depth check runs on the paragraph after the breakers are inserted, with positions as in
  20261215-nesting-limit (the breakers carry no position and do not change which element is first too deep in the
  prototype's cases); parse errors still come first.
- R5: Both READMEs no longer mention a limit on roots (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API change. `OmmlNesting.MaxRadicalNesting` is removed; `OmmlNesting` gets the internal constant
`MaxUnbrokenSteps = 6` (name free, value fixed).

### 3.2 Behavioral contract

Definitions (OMML namespace `m`):

- A **chain structure** is an element named `m:rad`, `m:sSup`, `m:sSub`, `m:sSubSup`, `m:sPre`, `m:acc`, `m:bar`,
  `m:borderBox`, `m:limLow` or `m:limUpp`.
- A **step** is a chain structure whose `m:e` child has exactly one child element, and that element is a chain
  structure. (Only the `m:e` counts: `m:deg`, `m:sub`, `m:sup`, `m:lim` never make a step. No other element of
  CorrectEqn's output, such as `m:argPr`, occurs in these `m:e`.)
- The **breaker** is exactly the element `\sideset` emits in its `m:nary` (`LatexParser.Sideset`):
  `<m:phant><m:phantPr><m:show m:val="0"/><m:zeroWid m:val="1"/><m:zeroAsc m:val="1"/><m:zeroDesc m:val="1"/></m:phantPr><m:e/></m:phant>`.
  Inserting it as the first child of a step's `m:e` makes that element no longer a step.

Insertion (R2):

- Process the paragraph's elements children before parents (for example the reverse of document order). For each
  element, `h` = the largest `h` of its child elements (0 if it has none). If the element is a step: when `h` ≥ 6,
  insert the breaker as the first child of its `m:e` and keep `h`; otherwise `h` + 1. The result: no path has more than
  6 steps, and the steps left unbroken are the innermost ones.
- It runs in `OmmlConverter`'s shared conversion path (`ConvertExpanded`), on the finished `w:p` (after the
  `m:oMath` / `m:oMathPara` wrapper is added), before the paragraph depth check, inside the existing `try`.
- It must not recurse per level: before the depth check the tree can be over 700 elements deep.
- The breaker gets no source-position annotation; the depth check's position rule (nearest annotated ancestor) is
  unchanged.

Depth check: unchanged except that the radical count is removed.

Observed on a prototype of exactly this contract (f55a1e0 plus the insertion with 6, radical limit removed; display
mode unless stated; strict and approximate give the same result). "Breakers in" lists the elements whose `m:e` gets a
breaker, from the outermost (`rad@0` is the outermost `m:rad` of the equation, `@1` the next structure inside it):

| Input | Result |
|---|---|
| `\sqrt{` ×7 `x` `}` ×7 (6 steps) | converts, no breaker (identical to `main`) |
| `\sqrt{` ×8 `x` `}` ×8, display and inline | converts, breaker in rad@0 |
| `\sqrt{` ×9 `x` `}` ×9 | breakers in rad@0, rad@1 |
| `\sqrt[3]{` ×8 `x` `}` ×8 | breaker in rad@0 |
| `\hat{` ×8 `x` `}` ×8; `\overline{` ×8; `\boxed{` ×8; `\underset{2}{` ×8; `\overset{2}{` ×8; `\prescript{1}{2}{` ×8; `{` ×8 `x` `}_2` ×8; `{` ×8 `x` `}_2^3` ×8 | converts, one breaker in the outermost `acc` / `bar` / `borderBox` / `limLow` / `limUpp` / `sPre` / `sSub` / `sSubSup` |
| `\sqrt{` ×3 `x` `^2}` ×3 (rad, sSup, … : 5 steps) | no breaker |
| `\sqrt{` ×4 `x` `^2}` ×4 (7 steps) | breaker in rad@0 |
| `\sqrt{` ×5 `x` `^2}` ×5 (9 steps) | breakers in rad@0, sSup@1, rad@2 |
| `\underline{` ×5 `x` `}_2` ×5 (9 steps) | breakers in sSub@0, bar@1, sSub@2 |
| `\sqrt{\textcolor{red}{` ×8 `x` `}}` ×8 | breaker in rad@0 (colour adds no structure) |
| `\sqrt{` ×5 `\frac{` + `\sqrt{` ×4 `x` `}` ×4 + `}{2}` `}` ×5 | breaker in rad@0 (steps count across the fraction: 4 + 3) |
| `\sqrt{` ×4 `\frac{` + `\sqrt{` ×4 `x` `}` ×4 + `}{2}` `}` ×4 | no breaker (3 + 3; the radical holding the fraction is not a step) |
| `\sqrt{` + `\sqrt{` ×4 `x` `}` ×4 + `+` + `\sqrt{` ×8 `y` `}` ×8 + `}` | breaker in the outermost radical of the second term only |
| `\sqrt{\sqrt{x}}^{` + `\sqrt{` ×6 `y` `}` ×6 + `}`; the same with ×7 | no breaker; breaker in the `sSup` (its superscript path has 7 steps) |
| The human's `1+\sqrt{2+\sqrt{` … `23+\sqrt{24}` … `}}` | converts, no breaker (was NestingLimit at 156) |
| `\sqrt{` ×19 (display and inline), `\sqrt ` ×19, `\sqrt[3]{` ×19 | converts, 12 breakers (were NestingLimit) |
| `\sqrt[` ×19 `x` `]{x}` ×19; `\sqrt[` ×123 | converts, no breaker (degrees are not steps) |
| `\frac{\sqrt{` ×19 `x` `}}{2}` ×19 | converts, no breaker (was NestingLimit at 222) |
| `\sqrt{` ×18 `x^{\sqrt{y}}` `}` ×18 | converts, 12 breakers (was NestingLimit at 111) |
| `\sqrt{` ×123 `x` `}` ×123, display and inline | converts, 116 breakers, depth 251 (inline 250) |
| `\sqrt{` ×124 | NestingLimit at 738 (display), 744 (inline) |
| `\sqrt ` ×123 / ×124 | as `\sqrt{`: converts / NestingLimit at 738 |
| `\sqrt[` ×124 `x` `]{x}` ×124 | NestingLimit at 738 |
| `\sqrt{` ×61 `x` `^2}` ×61 | converts, 115 breakers |
| `\sqrt{` ×62 `x` `^2}` ×62 | NestingLimit at 372 |
| `\hat{` ×123 / ×124 | converts with 116 breakers / NestingLimit at 615 |
| `x^{` ×124 `x` `}` ×124 + `+` + `\frac{` ×123 `x` `}{2}` ×123 | NestingLimit at 369 (first in document order) |
| `\frac{` ×123 `x` `}{2}` ×123 + `+` + `x^{` ×124 `x` `}` ×124 | NestingLimit at 738 |
| `\frac{` ×123 `x` `}{2}` ×123 + `}` | UnbalancedGroup at 1231 (parse error first) |
| `\sqrt{` ×19 + `+` + `\frac{` ×123 | NestingLimit at 873 (only the fractions are too deep now) |
| Every string literal of the Core tests and every render sample (`tools/Compare-ConversionOutputs.ps1`, 12764 cases, before this task's sample files; prototype with 3) | 0 differ from f55a1e0 |

Layout and rendering in a hidden Word of the prototype's deepest accepted inputs (display, prototype with 6):

| Input | Insert | Layout | Rendering |
|---|---|---|---|
| `\sqrt{` ×123 | 0.5 s | 5.1 s | 3.0 s |
| `\sqrt{` ×61 `x` `^2}` ×61 | 0.2 s | 2.8 s | 1.6 s |
| `\sqrt{` ×61 `x` `}^2` ×61 | 0.1 s | 3.0 s | 1.9 s |
| `\hat{` ×123; `\overline{` ×123 | 0.1 s | 0.3 s | 0.2 s |
| `\boxed{` ×123 | 0.1 s | 0.8 s | 0.4 s |
| `\sqrt{\hat{` ×61 `x` `}}` ×61 | 0.1 s | 0.8 s | 0.7 s |
| `\underline{` ×61 `x` `}_2` ×61 | 0.1 s | 0.4 s | 0.3 s |
| `1+\sqrt{2+…` with 23 radicals; `\sqrt{` ×18 `x^{\sqrt{y}}` | 0.1 s | 0.2 s or less | 0.2 s |
| For comparison, breaker-free `1+\sqrt{2+…` with 122 radicals | 0.1 s | 3.5 s | 2.1 s |

Add-in: unchanged. `NestingLimit` and its message stay; only fewer inputs reach it.

Exceptions / null / threading / ownership / async: unchanged.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`: `OmmlNesting.cs` (insertion and the removed radical count),
  `OmmlConverter.cs` (calls the insertion). Whether the breaker element is built by a helper shared with
  `LatexParser.Sideset` is free, as long as both emit the same element.
- README changes (Codex):
  - `README.md`, section "Not supported", the bullet starting "**Very deep nesting**": delete the sentence
    "Roots (`\sqrt`) are limited to 18 levels, because each further level doubles the time Word takes to show the
    equation." and the space before it. Nothing else changes.
  - `README.ja.md`, section 「対応していないもの」, the bullet starting 「**深すぎる入れ子**」: delete the sentence
    「根号（`\sqrt`）は、1 段増えるごとに Word の表示にかかる時間が倍になるため、18 段までとしています。」.
    Nothing else changes.
- Claude's work, committed separately before Codex runs:
  - `docs/WORD-BEHAVIOR.md`, "Nesting depth": replace the "Nested radicals" row with the findings of section 1
    (steps, what is not a step, the cost being in layout and rendering, not `InsertXML`, and the human's confirmation
    in Word's equation editor on this PC and on another PC with Word 365 without CorrectEqn), and add a row for the
    breaker (times, pixel comparison, save and reopen). The row of 2026-12-15 measured "insertion time" through the
    render script and is corrected.
  - `tools/Measure-EquationLayout.ps1`: converts the LaTeX samples of a tab-separated file (as
    `tools/Invoke-ConversionRender.ps1` reads them) with a given `CorrectEqn.Core.dll`, inserts each into its own
    document of a hidden Word, and writes one log line per sample (time, id, insert / layout / rendering seconds) and a
    PNG of its rendering. Word must be closed; the script refuses to run otherwise. Listed in `docs/DEVELOPMENT.md`'s
    tool table. Samples for this task in `tools/render-samples/layout-chains.tsv`.

## 4. Constraints

- Compatibility: no public API change; net472.
- Dependencies: none added.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings,
  the add-in project `CorrectEqn`, `CorrectEqn.Update`, `docs/`, `tools/`, `LatexParser.cs` except for sharing the
  breaker with `Sideset` (if chosen; 3.3).
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md): all OMML knowledge stays in `CorrectEqn.Core`; `ReadmeConsistencyTests` stay
  green (the deleted sentences name `\sqrt`, which the Supported section still names); both README versions say the
  same thing.
- Existing tests whose expectations change (a prototype of 3.2 run against the full Core suite failed exactly these;
  all other Core tests pass unchanged; the Update tests are not affected), all in
  `CorrectEqn.Core.Tests/NestingLimitTests.cs`:
  - `RadicalNestingBoundary` (both modes): `\sqrt{` ×19 now converts;
  - `ReportsFirstItemBeyondLimit`, the four rows with count 19 (`\sqrt `, `\sqrt[3]{`, `\sqrt[`, `\frac{\sqrt{`);
  - `RadicalInsideSuperscriptCountsTowardNesting`;
  - `FirstOutputViolationInDocumentOrderWins` (its radicals no longer violate anything).
  - `LaterParseErrorTakesPrecedenceOverOutputLimit` still passes but its input (`\sqrt{` ×19 + `}`) no longer exceeds
    an output limit; it changes to the `\frac{` ×123 + `}` case of 3.2.
  These are replaced by the acceptance criteria below; the other tests of the class keep their values.
- Revision 3: the tests added for this task in 262d8e2 that encode the value 3 (`BreaksOutermostSteps`,
  `StepsCountAcrossFractionsButFractionsAreNotSteps`, `OnlyTheSecondTermNeedsABreaker`,
  `ScriptUsesTheLongerOfItsBaseAndSuperscriptPaths`, `DeepChainsKeepThreeSteps`, `RadicalsCanExceedEighteenLevels`,
  `RadicalInsideSuperscriptDoesNotMakeAStep`; 27 cases fail on the prototype with 6) take the inputs and values of
  the revised 3.2. Test names that state the value (`…KeepThreeSteps`) change with it.

## 5. Non-goals

- Reducing the remaining polynomial cost of very deep radicals (3.5 s for Word's own breaker-free form at 122
  radicals); it does not depend on the breakers.
- Removing the extra caret stops at broken levels (1); no breaker tried avoids them.
- A time limit or guarantee for arbitrary inputs. The breakers remove the doubling per step; the time of other deep or
  long equations is Word's own and is not bounded by CorrectEqn. M2's 6 seconds apply to its listed inputs only. Up to
  6 unbroken steps still double the time of what they contain (1).
- Breaking chains through structures not listed as chain structures (`m:groupChr`, `m:box`, `m:phant`, `m:d`, `m:f`,
  `m:func`, `m:nary`, `m:m`, `m:eqArr`); none was slow in the probes.
- Changing the parser limit, the depth limit, the stack check or the error message.
- Any change to the add-in.

## 6. Implementation freedom

- Name and placement of the insertion method and of the constant `MaxUnbrokenSteps` (value fixed at 6).
- How children-before-parents order and `h` are computed (dictionary, annotations, a stack), within 3.2.
- Whether to share the breaker construction with `LatexParser.Sideset`.
- Test names and placement; how tests find the breakers.
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | All existing Core and Update tests, with the tests listed in 4 replaced | Pass; no other test of `main` is changed | R3 | Automated |
| A2 | The breaker rows of the table in 3.2 (`\sqrt{` ×7, ×8 display and inline, ×9, `\sqrt[3]{` ×8, the eight one-breaker kinds ×8, `\sqrt{`…`^2}` ×3, ×4 and ×5, `\underline{`…`}_2` ×5, `\textcolor` ×8, the two fraction rows, the sum row, the superscript row), strict and approximate | Converts; the elements whose `m:e` starts with the breaker are exactly those listed (none where none is listed); each breaker is deep-equal to the element of 3.2; strict and approximate paragraphs deep-equal | R2 | Automated |
| A4 | For `\sqrt{` ×123, `\sqrt{`…`^2}` ×61 and `\hat{` ×123: the number of steps on the deepest path after insertion, and the number of breakers | 6 steps; 116, 115, 116 breakers | R2 | Automated |
| A5 | The "converts" rows of 3.2 that were NestingLimit on `main` (human's sample, `\sqrt{` ×19 display and inline, `\sqrt ` ×19, `\sqrt[3]{` ×19, `\sqrt[` ×19 and ×123, `\frac{\sqrt{` ×19, `\sqrt{` ×18 `x^{\sqrt{y}}`, `\sqrt{` ×123 display and inline, `\sqrt ` ×123, `\sqrt{`…`^2}` ×61, `\hat{` ×123), strict and approximate | Convert without error; depth of `\sqrt{` ×123 is 251 (inline 250); the human's sample, `\frac{\sqrt{` ×19 and `\sqrt[` ×19 get no breaker (R3's exception) | R1, R3 | Automated |
| A6 | The NestingLimit and UnbalancedGroup rows of 3.2 (`\sqrt{` ×124 display 738 / inline 744, `\sqrt ` ×124 738, `\sqrt[` ×124 738, `\sqrt{`…`^2}` ×62 372, `\hat{` ×124 615, the two document-order inputs 369 / 738, `\frac{` ×123 + `}` UnbalancedGroup 1231, `\sqrt{` ×19 + `\frac{` ×123 873), strict and approximate | That kind and position, no detail | R1, R4 | Automated |
| A7 | Review: the insertion does not recurse per level; it runs before the depth check inside the `try`; `MaxRadicalNesting` and its count are gone | As stated | R1, R2, R4 | Manual: review |
| M1 | `tools/Compare-ConversionOutputs.ps1`, f55a1e0 build vs new build | Only inputs of the task's sample files `tools/render-samples/layout-chains.tsv` and `layout-chains-deep.tsv` differ (all have more than 6 steps or more than 18 radicals); 0 others (prototype before those files: 12764 cases, 0 differ) | R3 | Manual: Claude runs it |
| M1a | The A2 inputs converted (strict and approximate, display) with the f55a1e0 build and the new build; every breaker element removed from the new build's paragraph | Deep-equal to the f55a1e0 paragraph: the breakers are the only change | R2, R3 | Manual: Claude runs it |
| M2 | `tools/Measure-EquationLayout.ps1` with the new build on the inputs of the layout table in 3.2 (hidden Word, Word closed first) | Every sample inserts; each layout 6 s or less on this PC. A criterion for these inputs only, not a guarantee for other inputs (5) | R2 | Manual: Claude runs it |
| M3 | `tools/Measure-EquationLayout.ps1` with the f55a1e0 build and the new build on `\sqrt{` ×8, `\sqrt[3]{` ×8, `\hat{` ×8, `\overline{` ×8, `\boxed{` ×8, `\underset{2}{` ×8, `\prescript{1}{2}{` ×8, `{` ×8 `x` `}_2` ×8, `\sqrt{`…`^2}` ×4, `\underline{`…`}_2` ×4 (all accepted by both, one breaker each) | The PNGs of the two builds are pixel-identical, except `\hat{` ×8, whose outermost accent (the one with a breaker) moves left by about a sixth of the accent's width (1) | R2 | Manual: Claude runs it |
| M4 | In Word with the add-in: convert `$$` + `\sqrt{` ×24 + `x` + `}` ×24 + `$$`, `$$` + `\sqrt{` ×10 + `x` + `^2}` ×10 + `$$`, and the human's `1+\sqrt{2+…}` with 23 radicals. In the first equation (23 steps; breakers in the 17 outermost radicals, none in the 7 innermost: the 6 unbroken steps and the innermost radical, which holds only `x`): (a) type a character into the innermost radicand; (b) put the caret at the start of the outermost radicand, where its breaker is, and move with Left / Right through the outer levels and on into the 7 innermost ones; (c) press Backspace at the start of an outer radicand (with a breaker) and at the start of an innermost one (without), undoing after each; then save, close and reopen the document | Each conversion finishes and the equation shows without a noticeable delay; typing shows no noticeable lag; no placeholder box or extra space appears in any equation; the reopened document shows the same. Leaving a level with Left / Right takes one press at the 7 innermost levels and three at the 17 outer ones (the accepted cost of 1); Backspace has the same visible result at both (any difference, such as a Backspace that deletes nothing visible, is reported to the human before completion, category 4) | R1, R2 | Manual: the human, with steps from Claude |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M2 and M3 need Word closed; M4 is done by the human in Word.

## 9. Open questions

None.
