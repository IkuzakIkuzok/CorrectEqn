# `\sideset`

- Status: Approved
- Task ID: 20261212-sideset
- Branch: agents/sideset

---

## 1. Objective

Support amsmath's `\sideset{left}{right}\op` (task 5 of docs/OMML-COVERAGE.md): scripts at the four corners of a large
operator, with the operator's limits above and below it. Today `\sideset` is rejected as an unsupported command.
Word has no structure for this, so the layout below was chosen by a Word probe; success is that common uses such as
`\sideset{}{'}\sum_{n<k}` and `\sideset{_a^b}{_c^d}\prod_{i=1}^{n}` render as in LaTeX.

## 2. Requirements

- R1: `\sideset{L}{R}\op` converts when `L` and `R` contain only scripts (`_x`, `^x`, primes) and `\op` is a large
  operator command of the Large operators row of the README.
- R2: `L`'s scripts appear before the operator, `R`'s after it, at the operator's corners; the limits written after
  `\op` go above and below the operator in display style and beside the block otherwise, as LaTeX does; `\limits` /
  `\nolimits` override this.
- R3: The operand after the operator follows the block without a gap.
- R4: Malformed input is rejected with the errors in 3.2 in both conversion modes.
- R5: amsmath sets the operator and the corner scripts in display style (`\@mathmeasure…\displaystyle` in
  `amsmath.sty`). Where Word cannot reproduce that (the operator outside display style), strict conversion rejects
  the input and approximate conversion converts it and says in its dialog, on its own, that the operator size is not
  reproduced: `\sideset → （演算子の大きさの指定は反映されません）` / `\sideset → (operator size not applied)`.
- R6: Existing conversions and dialog lines are unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
public enum ApproximationKind
{
    Replacement,
    StyleSizeOnly,
    StyleSizePartly,
    StyleNotApplied,
    OperatorSizeNotApplied, // new, appended: the display-size operator of \sideset is not reproduced
}
```

Add-in (internal): `UiStrings.ApproximationOperatorSizeNotApplied` (abstract, with the Japanese and English overrides
next to `ApproximationStyleNotApplied`):
- JA: `（演算子の大きさの指定は反映されません）`
- EN: `(operator size not applied)`

`LatexSelectionConverter.ConfirmApproximation` maps the new kind to that string, like the other style kinds.

### 3.2 Behavioral contract

**Word findings this design relies on** (probe of 2026-12-12, cases in `tools/omml-probe-cases.py`, see 3.3):
- An `m:nary` with an empty `m:e` followed by the operand as a sibling leaves a visible gap (about one em) between the
  operator's scripts and the operand. A hidden phantom with zero width, ascent and descent in `m:e`
  (`phantPr`: `show=0`, `zeroWid=1`, `zeroAsc=1`, `zeroDesc=1`; empty `m:e`) removes the gap; the operand then sits as
  close as in a native `m:nary`.
- `m:sPre` with an `m:nary` (`limLoc=subSup`) as its base draws all four corner scripts around the operator.
- `m:limLow` / `m:limUpp` around that `m:sPre` put the limits centred under / over the operator, in display and inline
  math. Putting the operand inside the `m:nary`'s `m:e` instead would centre the limits over operator and operand.
- An `m:nary` inside these structures keeps Word's own size: large in display math, text size in inline math.
- Everything survives insertion and a save and reopen.

**Syntax.** `\sideset` takes three arguments:
1. `{L}`, 2. `{R}`: each must be a brace group (the next non-whitespace token is `{`); otherwise `MissingArgument`
   with detail `\sideset` at that token's position (end of input: at the end).
   Inside the group, whitespace is ignored and only these items are allowed, in any order:
   - `_` followed by an argument, as an ordinary subscript (at most once; a second `_` → `DoubleScript` at it);
   - `^` followed by an argument, as an ordinary superscript (at most once; a second `^` → `DoubleScript` at it);
   - `'` (one or more; `''` is read as one token as elsewhere). Primes must come before `^`; a `'` after `^` →
     `DoubleScript` at the `'` (as TeX's "double superscript").
   - Anything else (including `\color`, letters, `{`) → `MisplacedToken` at its position.
   Script arguments are parsed exactly as the arguments of ordinary scripts (script style, so the existing style
   rules apply). Primes become the start of the superscript: the prime runs exactly as the parser reads `'` / `''`
   elsewhere (U+2032 PRIME, U+2033 DOUBLE PRIME), followed by the `^` argument's content if any. Checked against the
   current build: the superscript of `y^{'x}` is the runs `′`, `x`, and of `y^{''}` the run `″`; so the superscript
   of `{'^x}` deep-equals the superscript of `y^{'x}`, of `{'}` that of `y^{'}`, and of `{''}` that of `y^{''}`.
3. The next token must be a command in `LatexSymbols.Nary` (`\sum`, `\int`, … , `\iiiint`); anything else, including
   a brace group such as `{\sum}`, a function such as `\lim`, or a letter → `MisplacedToken` at that token's position;
   end of input → `MissingArgument` with detail `\sideset`.
After the operator, scripts and `\limits` / `\nolimits` are read exactly as after a plain large operator (any order,
each script at most once, `DoubleScript` as today). The operand is **not** read by `\sideset`: the following content
is parsed as it would be after any other atom.

**Output.** Let `Lsub`, `Lsup`, `Rsub`, `Rsup` be the corner scripts (each possibly absent), `lo`, `hi` the limits.
1. Core: `m:nary` with `naryPr` = `chr` (the operator's character), `limLoc=subSup`, `subHide`/`supHide` = `1` when
   `Rsub`/`Rsup` is absent, else `0` (same element order and empty-element convention as the existing large operator
   output); `m:sub` = `Rsub`, `m:sup` = `Rsup`; `m:e` = the hidden zero phantom above.
2. If `Lsub` or `Lsup` is present: wrap in `m:sPre` with `m:sub` = `Lsub` (empty if absent), `m:sup` = `Lsup`
   (empty if absent), `m:e` = the core. Otherwise no `m:sPre`.
3. Limit placement: `\limits` → under/over; `\nolimits` → beside; neither → under/over when the current math style is
   display (D), beside otherwise (T, S, SS). This holds for every operator, `\int` included (LaTeX's `\sideset` wraps
   the operator in `\mathop`, which has display limits).
   - Under/over: if `lo` is present, `m:limLow` (`m:e` = the block, `m:lim` = `lo`); then if `hi` is present,
     `m:limUpp` around that (`m:e` = the previous result, `m:lim` = `hi`).
   - Beside: the block gets ordinary scripts as `x_lo^hi` would (`m:sSub` / `m:sSup` / `m:sSubSup` with the block as
     `m:e`).
4. The result is one element in the sequence; the operand follows as siblings. Color (`\color`, `\textcolor`) applies
   to the whole block as to any other atom.

**Display style (R5).** amsmath measures the operator and both corner arguments in `\displaystyle`; the limits
belong to the outer `\mathop` and stay in the current style. The converter models this as `\dfrac` does:
- A style scope with target D starts at `\sideset` (`StartStyle(MathStyle.D, @"\sideset", position)`) and covers the
  corner arguments and the operator; it ends before the scripts and `\limits` / `\nolimits` after the operator are
  read. The operator counts as a large operator (as `Nary` does). The limits are parsed in the style that was current
  before `\sideset`, and the placement rule of Output 3 uses that style.
- The scope is finished with the existing `FinishStyle` and the block (the `m:sPre` or the bare core, before limits)
  is wrapped with the existing `StyleBox`, so reproducibility and the size box follow the existing rules exactly:
  - D (display math at top level, inside `\sqrt` or `\left…\right` there, …): no-op, exact, no box.
  - T (inline math, a display fraction's numerator, the parts of `\dfrac` (text style, as in LaTeX), …): not reproducible (D-ness change with a large operator), no box.
  - S: not reproducible, box `argSz=1` around the block.
  - SS: not reproducible, box as the existing rules give for SS → D.
- When the scope is not reproducible: strict conversion throws `UnsupportedCommand` with detail `\sideset` at the
  position of `\sideset` (what `FinishStyle` already does for a scope's command); approximate conversion lists an
  entry, once per command and kind like the existing style entries (README: "Entries are listed once per command
  and kind"), with `Command` = `Original` = `\sideset`, `Replacement` = empty, and `Kind` =
  `OperatorSizeNotApplied` where the existing rules would give `StyleNotApplied` or `StyleSizeOnly`, and
  `StyleSizePartly` unchanged (SS, where Word's box also leaves the content one level too small).
  `OperatorSizeNotApplied` is used only for `\sideset`; other commands' kinds are unchanged.
- Corner scripts are in script style under D, the same as under T, so in T and S contexts the operator size is the
  only difference left; this is why the entry names only the operator size.
- An explicit switch before `\sideset` still works as today: `$\displaystyle\sideset{}{'}\sum_i a$` gives the same
  strict error (kind, position, detail) as `$\displaystyle\sum_i a$`, from the `\displaystyle` scope; the
  `\sideset` scope inside it is D → D, a no-op.

- Exceptions: only `LatexConversionException` with the kinds above.
- Null / empty: `\sideset{}{}\sum` is valid: no `m:sPre`, both `hide` values `1`.
- Thread safety, ownership, async: unchanged (pure parser code).

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.cs`: a `"sideset"` case in `PrimaryContent` and a method for it, reusing
  `ReadScripts(true)`, `StyleArgument` / the script parsing, `ApplyScripts`, `StartStyle` / `FinishStyle` /
  `StyleBox`. `FinishStyle` may get a parameter (or the caller may map the kind) for the `OperatorSizeNotApplied`
  mapping; its behavior for every existing caller is unchanged.
- `CorrectEqn.Core/ApproximateConversion.cs`: the new enum member (3.1).
- `CorrectEqn/UiStrings.cs`, `CorrectEqn/LatexSelectionConverter.cs`: the new string and its mapping (3.1).
- `tools/Test-SidesetDialog.ps1`: a check script (M3) in the style of `tools/Test-LabelAddition.ps1`: dot-sources
  `tools/ConversionHarness.ps1`, converts the M3 inputs with the built add-in, prints each dialog text, and exits 1
  when an expected line is missing or an unexpected dialog appears. Listed in docs/DEVELOPMENT.md's file table and
  its Story conversion checks section (one command line, like the other two scripts).
- `tools/omml-probe-cases.py`: add two cases after `PRE` (keep the existing ones):
  - `SIDE0`: `limUpp(limLow(sPre(1,2, nary ∑ subSup 3 4, empty e), i=1), n)` followed by run `x` (the gap);
  - `SIDE`: the same with the hidden zero phantom in `m:e` (the chosen layout); keys `m:zeroWid`.
- `tools/render-samples/sideset.tsv`: the render samples of M1 (header comment line like the other sample files).
- docs/OMML-COVERAGE.md: Task ID `20261212-sideset` in row 5 of the plan; in the `sPre` row, say that `\sideset`
  now generates `sPre` (A for `\sideset`; `\prescript` already did since task 1 — keep the rest of the row).
- docs/WORD-BEHAVIOR.md: one row in the table that holds the `m:sPre` row, after it: shape "`m:nary` with an empty
  `m:e` and the operand after it; with a hidden zero phantom in `m:e`; inside `m:sPre` and `m:limLow` / `m:limUpp`",
  result "Empty `m:e` leaves a gap of about one em before the operand; the phantom removes it. Corner scripts sit
  at the operator; limits are centred on it", used for "`\sideset`", "2026-12-12, 20261212-sideset".
- README changes (both files, same structure):
  - Supported table, Large operators row: append to the end of the cell, after `\iiiint`:
    - EN: `; corner scripts with \sideset{_a^b}{_c^d}\sum` — written as `; corner scripts with` followed by the
      span `` `\sideset{_a^b}{_c^d}\sum` ``.
    - JA: `、四隅の添字 ` followed by the span `` `\sideset{_a^b}{_c^d}\sum` ``.
  - Approximate conversion section: a new paragraph after the paragraph about `array` (before the bullet list):
    - EN: `` `\sideset` draws its operator at display size, as amsmath does. Where Word cannot (inline math, fractions in text style, scripts), strict conversion rejects it; approximate conversion keeps Word's operator size and lists `\sideset` with "(operator size not applied)". ``
    - JA: `` `\sideset` は amsmath と同じく演算子をディスプレイの大きさで描きます。Word で再現できない位置（インライン数式、テキストスタイルの分数、添字の中）では通常の変換はエラーになります。近似変換では Word の演算子の大きさのまま変換し、`\sideset` を「（演算子の大きさの指定は反映されません）」として一覧に表示します。 ``
    - Not a bullet: the README check C5 reads substitution pairs only from the bullet lines.
  - The paragraph that starts with `` `\sfrac` and `\nicefrac` `` (EN) / `` `\sfrac` と `\nicefrac` `` (JA): append at
    the end of that paragraph, on the same line:
    - EN: `` `\sideset{_a^b}{_c^d}\sum` places scripts at the corners of a large operator (primes such as `{'}` are allowed). Limits written after the operator go above and below it in display style and beside it otherwise, unless `\limits` or `\nolimits` follows. Outside display style it needs approximate conversion (see Approximate conversion). ``
    - JA: `` `\sideset{_a^b}{_c^d}\sum` は大型演算子の四隅に添字を置きます（`{'}` のようなプライムも使えます）。演算子の後に書いた上下限は、ディスプレイスタイルでは上下に、それ以外では横に置かれます。`\limits` / `\nolimits` を付けるとそれに従います。ディスプレイスタイル以外では近似変換が必要です（「近似変換」を参照）。 ``

## 4. Constraints

- Compatibility: no breaking changes; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings
  in `CorrectEqn.csproj`, `CorrectEqn.Update`; in the add-in project, only `UiStrings.cs` and
  `LatexSelectionConverter.cs` change, as 3.1 says.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; no Office/VSTO references there.
  - No third-party LaTeX/MathML libraries, pandoc, MML2OMML.XSL or Word's LaTeX build-up.
  - In lookup tables, characters that cannot be told apart by eye are written as `\uXXXX` with the Unicode name in a
    trailing comment (applies to any new character literal, e.g. the prime).
  - `ReadmeConsistencyTests` (C1–C6) must stay green: `\sideset` named in Supported must work in strict conversion
    (bare `\sideset` must not raise `UnsupportedCommand` with detail `\sideset`), and EN / JA name the same commands.
  - New OMML shapes are recorded in docs/WORD-BEHAVIOR.md (see 3.3).
  - User-facing strings live in the add-in's string table (`UiStrings`), in Japanese and English, never in Core.
  - Where Word cannot reproduce what the LaTeX asks for, strict conversion rejects it and approximate conversion
    lists it; nothing is silently ignored (docs/OMML-COVERAGE.md, rules for all tasks).
- Existing tests: no existing test mentions `\sideset` (checked with grep), so none is expected to change.

## 5. Non-goals

- `\sideset` with anything other than a single `LatexSymbols.Nary` command as the third argument (amsmath supports
  only large operators); no approximate fallback for it.
- `\cfrac` outside display style: amsmath sets its parts in `\displaystyle` too, but today inline
  `\cfrac{\sum_i a}{2}` converts in strict mode without error or entry, unlike `\dfrac`. Recorded as a fix
  candidate (see the task's completion report), not changed here.
- New dialog wording for other commands; only `\sideset` uses the new kind.
- Changing plain large operators, `\prescript`, `{}^{a}X`, or the `limLoc` rules of plain operators.
- Refactoring `Nary`, `ReadScripts` or the style machinery beyond what this command needs.

## 6. Implementation freedom

- Splitting and naming of private methods; how the corner groups are scanned, within the syntax in 3.2.
- Test file name and organisation (a new `SidesetTests.cs` is expected) and the exact XML comparison helpers.

## 7. Acceptance criteria

Display mode unless the input is marked inline. "block" means the structure of 3.2 Output; `Z` means the hidden zero
phantom. Structure checks compare the whole element (deep-equal against XML built in the test), not just names.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\sideset{_1^2}{_3^4}\sum_{i=1}^{n} x` | oMath children: `limUpp(e: limLow(e: sPre(sub 1, sup 2, e: nary(chr ∑, limLoc subSup, subHide 0, supHide 0, sub 3, sup 4, e: Z)), lim: i=1), lim: n)`, then the run(s) of `x`; sub/sup contents deep-equal the parse of the same scripts on `y_{…}` | R1, R2, R3 | Automated |
| A2 | `\sideset{}{'}\sum_{n<k} a_n` | `limLow(e: nary(subHide 1, supHide 0, sup = sup of y^{'}, e: Z), lim: n<k)` then `sSub(a, n)`; no `sPre`, no `limUpp` | R1, R2 | Automated |
| A3 | `\sideset{^b}{}\prod x` | `sPre(sub empty, sup b, e: nary(chr ∏, subHide 1, supHide 1, e: Z))`, then `x`; no `limLow`/`limUpp` | R1 | Automated |
| A4 | `\sideset{_a}{}\sum` | `sPre` with `sub a`, `sup` empty | R1 | Automated |
| A5 | Primes: `{''}`, `{'^x}`, `{ ' ^ x }` (whitespace) as `R` | `m:sup` deep-equals the sup of `y^{''}`, `y^{'x}`, `y^{'x}` | R1 | Automated |
| A6 | Inline `\sideset{_a}{_b}\sum_{i=1}^{n} x`, approximate conversion | `sSubSup(e: sPre(…nary…), sub i=1, sup n)` then `x`; no box | R2 | Automated |
| A7 | Display `\sideset{}{'}\sum\nolimits_{i} a` (strict); inline `\sideset{}{'}\sum\limits_{i} a` and `\sideset{}{'}\sum_{i}\limits a` (approximate) | display: `sSub(e: nary…, sub i)`; inline: `limLow(…, lim i)` (both orders) | R2 | Automated |
| A8 | Limit placement by outer style, approximate conversion: display `\frac{\sideset{}{'}\sum_i a}{2}` (T), display `x^{\sideset{}{'}\sum_i a}` (S) | beside (`sSub` around the block), beside (`sSub` around `box(argSz=1, block)`) | R2, R5 | Automated |
| A9 | Display `\sideset{}{}\int_a^b f` | `limUpp(limLow(nary chr ∫ …, a), b)`, unlike plain `\int_a^b` | R2 | Automated |
| A10 | Every key of `LatexSymbols.Nary` as `\sideset{_a}{_b}\<op>` | converts; nary `chr` equals the table value | R1 | Automated |
| A11 | `\sideset{}{'}\sum_i a + b = c` | after the block, the remaining oMath children deep-equal the children of `a + b = c` converted alone (operand not inside the nary) | R3 | Automated |
| A12 | `\textcolor{red}{\sideset{_a}{_b}\sum_i} x` | every run inside the block has the red colour; the runs of `x` have none | 3.2 | Automated |
| A13 | `$\displaystyle\sideset{}{'}\sum_i a$` (strict, inline) | same `LatexConversionException` kind, position and detail as for `$\displaystyle\sum_i a$` | 3.2 | Automated |
| A20 | Strict, not reproducible: inline `x+\sideset{}{'}\sum_i a`; display `\frac{\sideset{}{'}\sum_i a}{2}`; display `x^{\sideset{}{'}\sum_i a}` | `UnsupportedCommand`, detail `\sideset`, position of `\sideset` (2, 6, 3) | R5 | Automated |
| A21 | Approximate entries: inline `\sideset{}{'}\sum_i a` → one entry (`\sideset`, `\sideset`, "", `OperatorSizeNotApplied`); display `x^{\sideset{}{'}\sum_i a}` → same kind; display `x_{y_{\sideset{}{'}\sum_i a}}` → `StyleSizePartly`; inline `\sideset{}{}\sum + \sideset{}{}\prod` → one entry (once per command and kind); inline `\dfrac{\sideset{}{'}\sum_i a}{2}` (strict) → `UnsupportedCommand` (the parts of `\dfrac` are T) | as stated; no other entries | R5 | Automated |
| A22 | Exact in D: display `\sideset{}{'}\sum_i a`, display `\sqrt{\sideset{}{'}\sum_i a}`, display `\left(\sideset{}{'}\sum_i a\right)` | strict succeeds, no box around the block, no entries in approximate conversion | R5, R6 | Automated |
| A23 | Existing kinds unchanged: the existing `StyleSwitchTests` rows (e.g. inline `\displaystyle\frac ab` → `StyleNotApplied`) | pass unchanged | R6 | Automated |
| A14 | Missing / non-group arguments: `\sideset`, `\sideset{}`, `\sideset{}{}`, `\sideset_a{}\sum`, `\sideset{} x\sum` | `MissingArgument`, detail `\sideset`, position as 3.2 (each case asserts kind, position, detail) | R4 | Automated |
| A15 | Bad corner content: `\sideset{a}{}\sum`, `\sideset{}{\color{red}'}\sum`, `\sideset{}{{_a}}\sum` | `MisplacedToken` at `a`, `\color`, `{` | R4 | Automated |
| A16 | Double scripts: `\sideset{_a_b}{}\sum`, `\sideset{}{^2'}\sum`, `\sideset{}{^a^b}\sum`, `\sideset{}{}\sum_i_j` | `DoubleScript` at the second `_`, the `'`, the second `^`, the second `_` | R4 | Automated |
| A17 | Bad operator: `\sideset{}{}x`, `\sideset{}{}{\sum}`, `\sideset{}{}\lim`, `\sideset{}{}\sin` | `MisplacedToken` at `x`, `{`, `\lim`, `\sin` | R4 | Automated |
| A18 | A1, A2 through approximate conversion | same XML as strict, no approximations listed; A14–A17 inputs raise the same errors in approximate conversion | R4 | Automated |
| A19 | Existing test suites | all pass unchanged (README consistency included) | R5 | Automated |
| M1 | Render check: `tools/render-samples/sideset.tsv` with A1, A2, A3, A6, A9 inputs and `\sideset{_1^2}{_3^4}\sum_{i=1}^{n}\frac{a+b}{c}` (display and inline) via `tools/Invoke-ConversionRender.ps1` | Corner scripts at the operator's corners, limits centred on the operator (display) or beside (inline), no gap before the operand; matches probe case `SIDE` | R2, R3 | Manual (Claude runs the render, hidden Word) |
| M2 | Probe: `tools/Invoke-OmmlProbe.ps1` | `SIDE0` shows the gap, `SIDE` does not; both report `missing: none` after reopening | 3.2 | Manual (Claude) |
| M3 | `tools/Test-SidesetDialog.ps1` (built add-in, hidden Word, Japanese UI): inline `$\sideset{}{'}\sum_i a$` | the question dialog contains the line `\sideset → （演算子の大きさの指定は反映されません）` (answered No by the harness; the original strict error follows) | R5 | Manual (Claude runs the script) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 and M2 run in a hidden Word (Word must be closed).

## 9. Open questions

<!-- Corrected after approval (human chose option A twice, 2026-12-12): `\dfrac` parts moved from the D to the T
     examples; approximate entries are listed once per command and kind. -->

-
