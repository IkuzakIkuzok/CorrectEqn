# Read back function scripts, \underbrace and \middle| in Word's form (issues #57, #59)

- Status: Approved
- Task ID: 20261229-word-default-forms
- Branch: agents/word-default-forms

---

## 1. Objective

The LaTeX editor writes an existing equation back as LaTeX from the `m:oMath` that `OMath.Range.WordOpenXML` returns
(`OmmlLatexWriter`). Task 20261222-word-math-normalization taught the writer some of the ways this differs from the
converter's OMML. Three more differences make common equations uneditable. The editor refuses them with "This
equation cannot be written as LaTeX (…)", right after conversion and after saving and reopening:

- **Scripts and limits of a function (#57):** `\sin^{-1}x`, `\lim_{x\to-1}f(x)`, `\max_{x^{*}}f`, `\inf_{x'}f`.
  Word returns U+2212, U+2217 and U+2032 as U+002D, U+002A and U+0027 there too. The writer maps them back in every
  math run except under `m:fName`, and a function's scripts and limits are under `m:fName`.
- **`\underbrace` (#59):** Word returns its `m:groupChr` with no `m:groupChrPr`, because all three properties are
  defaults (`m:chr` U+23DF, `m:pos` `bot`, `m:vertJc` `top`).
- **`\middle|` (#59):** Word returns `m:dPr` without `m:sepChr` `|`, the default.

Of 25 equations probed in Word (`probes/word-forms.ps1`), the current writer refuses 18. With a prototype of this
spec (`probes/prototype.diff.txt`) it reads all 25. Each unedited replacement leaves the `m:oMath` and the text
unchanged, and so does saving and reopening (`probes/result-word-forms-current.txt`, `result-word-forms-prototype.txt`).

Success means the writer reads these three forms as the converter's, and it writes everything else as it does today.

No earlier spec lists these as limitations. This task narrows the `m:fName` exception of 20261222-word-math-normalization
R1 to the operator name proper. It also corrects that task's simulated Word form in the Core tests, which kept `m:chr`
and so let test N3 (`\underbrace{a+b}_{n}`) pass on a form Word never returns.

## 2. Requirements

- **R1 (function scripts and limits):** U+002D, U+002A and U+0027 in a math run read as U+2212, U+2217 and U+2032,
  as in other math runs, when the run is in an `m:sub`, `m:sup` or `m:lim` inside an `m:fName`, unless it is in the
  name of a function nested there (R2; 3.2 defines the operator name by the nearest `m:fName`).
  - Example: `\sin^{-1}x` and `\lim_{x\to-1}f(x)` read back from Word are written `\sin^{-1}x` and `\lim_{x\to-1}f(x)`.
- **R2 (operator names unchanged):** The characters of the operator name itself are kept as they are. Neither the
  check nor the writing maps them.
  - Example: `\operatorname{a-b}x` keeps its hyphen, as does the inner name of `\sin^{\operatorname{a-b}}x`.
  - Text runs (`m:nor`) are unchanged.
- **R3 (group character defaults):** An `m:groupChr` without `m:groupChrPr` means `m:chr` U+23DF, `m:pos` `bot` and
  `m:vertJc` `top`. An `m:groupChrPr` without `m:chr` means `m:chr` U+23DF.
  - Example: `\underbrace{a+b}` and `\underbrace{a+b}_{2}` read back from Word are written as they were typed.
- **R4 (delimiter separator default):** An `m:dPr` without `m:sepChr` means `m:sepChr` `|`.
  - Example: `\left(a\middle|b\right)` read back from Word is written `\left(a\middle|b\right)`.
- **R5 (no other change):** For the converter's own OMML, the writer's output is the same as today for every input.
  Every refusal other than those above stays.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `OmmlLatexWriter.Write(XElement, MathMode)` and `Write(XElement, MathMode, LatexMacros)` keep their
signatures.

### 3.2 Behavioral contract

`OmmlLatexWriter`'s normalization (`Normalize`) applies to the source `m:oMath` and to every `m:oMath` it converts
back for its check, as today. So both always compare in the same form.

- **R1 and R2: which runs are mapped.**
  - A run is in the *operator name* when it has an `m:fName` ancestor and no `m:sub`, `m:sup` or `m:lim` element
    lies between the run and the nearest such ancestor.
  - The existing mapping of U+002D, U+002A and U+0027 to U+2212, U+2217 and U+2032 applies to every `m:t` whose
    `m:r` has no `m:rPr/m:nor` and is not in the operator name.
    Today it skips every run with an `m:fName` ancestor.
- **R3: group characters.** Defaults are filled in, not removed: the writer reads `m:chr` and `m:pos` when it
  chooses `\underbrace`, `\overbrace` and similar commands.
  - An `m:groupChr` without `m:groupChrPr` gets one holding `m:chr` U+23DF, `m:pos` `bot` and `m:vertJc` `top`, in
    that order.
  - An `m:groupChrPr` without `m:chr` gets `m:chr` U+23DF as its first child. A missing `m:pos` or `m:vertJc` is filled
    as today.
  - The converter's own `m:groupChrPr` always holds `m:chr`, so its form is unchanged.
- **R4: delimiter separator.** `m:sepChr` `|` joins `m:begChr` `(` and `m:endChr` `)` among the defaults that are
  removed from `m:dPr`. The writer already reads a missing `m:sepChr` as `|`.
- **Exceptions:** unchanged. `OmmlNotWritableException` is thrown for what is still not writable, and
  `ArgumentNullException` for null arguments.
  - Example: the converter's `\overbrace{a+b}` with its `m:chr` removed now means U+23DF with `m:pos` `top`. The
    writer refuses it with `Construct` `m:chr`; today it is `m:groupChr`.

### 3.3 Structure

- **Core:** only `CorrectEqn.Core/Writing/OmmlLatexWriter.cs` changes. The add-in does not change.
- **Word check:** `tools/word-checks/Test-EditorReadBack.ps1` gets cases R13–R21 (section 7), after R12.
  - Its synopsis line reads "(R1-R21)" instead of "(R1-R12)".
  - Nothing else in the script changes.
- **`docs/DEVELOPMENT.md` "Design rules":** in the `OmmlLatexWriter` bullet, replace the sentence that starts
  "Immediately after insertion" with:
  > Immediately after insertion, `WordOpenXML` returns U+002D, U+002A and U+0027 in math runs where the converter
  > wrote U+2212, U+2217 and U+2032, the scripts and limits of a function name included, and leaves out default
  > properties: `m:pos` / `m:vertJc`, `m:chr` U+23DF (with it the whole `m:groupChrPr` of `\underbrace`), and
  > `m:begChr` / `m:sepChr` / `m:endChr` (see WORD-BEHAVIOR.md).
  The rest of the bullet is unchanged.
- **`docs/WORD-BEHAVIOR.md`:** the probe of this spec is already recorded, as the last row of "Reading and replacing
  an existing equation". Codex does not change it.
- **User documents:** no change. `docs/USAGE.md` already says that equations with parts that cannot be written as
  LaTeX cannot be edited, and fewer are refused now.

## 4. Constraints

- **Compatibility:** no API change, and no change in the writer's output for the converter's own OMML.
  - Checked with `probes/writer-sweep.ps1` on 2026-12-29 (`probes/result-writer-sweep.txt`). It covers 5137 inputs:
    the string literals of `CorrectEqn.Core.Tests` and the render samples.
  - Of 6769 cases that convert strictly, the prototype changes no converter-form result.
  - In the simulated Word form it accepts all 32 cases that the current writer refuses and the converter's form
    accepts. Each gives the same text as the converter's form.
- **Dependencies:** none added.
- **Do not modify:**
  - the converter (`OmmlConverter`, `LatexParser*`, `LatexSymbols`);
  - the add-in's C# code;
  - the other Word checks;
  - the probes and results under `.agents/tasks/` (this task's included);
  - past task specs under `.agents/tasks/`.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - Write U+23DF as a `\uXXXX` escape with the Unicode name in a trailing comment (`// BOTTOM CURLY BRACKET`).
    DEVELOPMENT.md states this rule for lookup tables: "write characters that cannot be told apart by eye (combining
    marks, look-alikes of other entries or of ASCII) as `\uXXXX` escapes with the Unicode name in a trailing comment".
    U+23DF is a look-alike of U+23DE, and the existing U+2212 mapping in `Normalize` is written the same way.
- **Design rules** (from DEVELOPMENT.md):
  - Core references no Office or VSTO assembly.
  - Code and comments are in English.
  - Check writer changes against equations read back from Word, not only against the converter's OMML. This is the
    Word check of section 7.
- **Existing tests whose expectations change:** none.
  - The full Core suite was run on 2026-12-29 with the new test helper of section 7 and every case of N1–N6 added.
    Against the prototype, all 6369 tests passed: the 6343 existing tests and 26 new ones.
  - Against the current writer with the same tests, 23 fail. They are the 22 new cases that are refused today and the
    existing `WordAndConverterFormsHaveSameSpelling(Inline, \underbrace{a+b}_{n})`, which the old helper let pass.
    Its expected text does not change. The other new cases pass on both: the three added N2 cases and
    `\left(a\middle/b\right)`.

## 5. Non-goals

- Issue #60 (a `\mathbb`, `\mathcal` or `\mathfrak` letter before an equation number, merged with `#(` in one run).
- Issue #62 (inputs whose converter form cannot be written at all) and issue #44 (bold and italic text runs).
- Other default properties. The probes found no other omitted default that the writer refuses (WORD-BEHAVIOR.md,
  20261222-word-math-normalization and this task's row).
- Equations Word builds itself or that were edited by hand in Word.
- Any change to conversion, to how the writer spells what it already writes, or to the add-in.
- Refactoring `Normalize` or other writer code beyond the rules of 3.2, and changes to the tests' own `Normalize`
  helper in `OmmlLatexWriterTests.cs` (its default list, which has no `m:sepChr`, stays as it is).

**Later note (2026-12-31)**: The first item (issue #60, a math alphabet letter merged with `#(`) is resolved: the writer's normalization keeps `m:scr` only on letters, digits and a decimal point between digits of a run without `m:sty`, in task 20261231-script-letter-number (issue #60).

**Later note (2026-12-31)**: In the item "Issue #62 (inputs whose converter form cannot be written at all) and issue #44 (bold and italic text runs).", issue #44 was resolved and the inputs listed in issue #62 read back, in task 20261231-writer-roundtrip-gaps (issues #44 and #62); the inputs listed in its §5 Non-goals still do not.

## 6. Implementation freedom

- Where in `Normalize` the new rules go, within 3.2, and the helper names.
- How the test helper is structured, within section 7.

## 7. Acceptance criteria

The expected values come from these runs, all on 2026-12-29:
- `probes/core-word-form.ps1` with `probes/core-cases.tsv`:
  - current Core (c098bb5): `result-core-word-form-current.txt`, which shows today's refusals;
  - prototype: `result-core-word-form-prototype.txt`.
- `probes/word-forms.ps1`, hidden Word 16.0.20625 started with `/a`, through the add-in's own `Paste`,
  `ReadEquation` and `InsertFromEditor`:
  - add-in and Core of c098bb5: `result-word-forms-current.txt`;
  - the same add-in with the prototype Core: `result-word-forms-prototype.txt`.
  - Every read-back equals the simulated Word form of `probes/word-form.ps1` once adjacent runs are merged, and
    saving and reopening changes nothing.
- `probes/writer-sweep.ps1`: `result-writer-sweep.txt` (see section 4).

### Core tests (Automated, `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs`)

**Test helper.** `WordForm` builds the form `WordOpenXML` returns from the converter's `m:oMath`, as
`probes/word-form.ps1` does. It does not call the writer's normalization. Compared with today, it changes in three
ways:
- **Runs mapped:** U+2212, U+2217 and U+2032 become `-`, `*` and `'` in every run without `m:nor` that is not in the
  operator name, as 3.2 defines it. Today it skips every run under `m:fName`.
- **Properties removed:** the following properties are removed when they have these values.
  - Removed today: `m:pos` `bot` from `m:barPr` and `m:groupChrPr`, and `m:vertJc` `top` from `m:groupChrPr`.
  - Added: `m:chr` U+23DF from `m:groupChrPr`, and `m:begChr` `(`, `m:sepChr` `|` and `m:endChr` `)` from `m:dPr`.
- **Empty elements removed:** an `m:groupChrPr` or `m:dPr` left with no child is removed. (`probes/word-form.ps1`
  removes only an empty `m:groupChrPr` and keeps an empty `m:dPr`; the writer's normalization removes empty property
  elements either way, so the written text is the same.)

In the tables of this section, `\|` inside a cell is the Markdown escape for the character `|`: `\middle\|` is
`\middle|`. No case uses the command `\|`.

"Both forms" below means that `Write(WordForm(equation), mode)` and `Write(equation, mode)` both return the expected
text, where `equation` is the converter's `m:oMath` of the source. The cases N1–N4 extend the existing theory
`WordAndConverterFormsHaveSameSpelling`; a case the theory already has (inline `\operatorname{a-b}x` and inline
`\underbrace{a+b}_{n}`) stays as it is and is not added a second time (analyzer xUnit1025: "InlineData should be unique within the Theory it belongs to").
"Today" is the current writer (c098bb5) on the row's input: the new helper's Word form for N1–N4, the edited
converter form for N5 and N6 (`result-core-word-form-current.txt`, its "chr only" column for N5 and N6). Today's
helper leaves the runs under `m:fName`, `m:chr` and the `m:dPr` defaults in place, so on its form the current writer
would pass N1–N4.

| ID | Mode, source | Expected | Today | Req. |
|----|--------------|----------|-------|------|
| N1 | Inline `\sin^{-1}x`, `\log_{-1}x`, `\lim_{x\to-1}f(x)`, `\lim_{x\to0^{-}}f`, `\max_{x^{*}}f`, `\inf_{x'}f`, `\sin^{-1}_{-2}x`, `\operatorname{a-b}^{-1}x`; Display `\lim_{x\to-1}f(x)`, `\inf_{x'}f`, `\operatorname*{arg\,max}_{x\ge-1}f` | Both forms: `\sin^{-1}x`, `\log_{-1}x`, `\lim_{x\to-1}f(x)`, `\lim_{x\to0^{-}}f`, `\max_{x^{*}}f`, `\inf_{x'}f`, `\sin_{-2}^{-1}x`, `\operatorname{a-b}^{-1}x`; `\lim_{x\to-1}f(x)`, `\inf_{x'}f`, `\operatorname*{arg\,max}_{x\geq-1}f` | Word form refused (`U+002D` / `U+002A` / `U+0027 in m:t`) | R1, R2 |
| N2 | Inline `\operatorname{a-b}x` (the existing case stays), `\sin^{\operatorname{a-b}}x`, `\sin_{\text{e-mail}}x`, `\sin x-\cos x` | Both forms: the source text | Same | R2 |
| N3 | Inline `\underbrace{a+b}`, `\underbrace{a+b}_{2}`; Display `\underbrace{a+b}_{n}` (the existing inline `\underbrace{a+b}_{n}` case stays) | Both forms: the source text | Word form refused (`m:groupChr`) | R3 |
| N4 | Inline `\left(a\middle\|b\right)`, `\left\{x\,\middle\|\,y\right\}`, `\left.a\middle\|b\right.`, `\left(a\middle/b\right)`; Display `\left(a\middle\|b\middle\|c\right)` | Both forms: the source text | The four `\middle\|` cases refused (`m:e` or `m:endChr`); `\middle/` already written | R4 |
| N5 | The converter's `m:oMath` of inline `\underbrace{a+b}`, `\underbrace{a+b}_{2}` and display `\underbrace{a+b}_{n}`, each with only `m:chr` removed from its `m:groupChrPr` | `\underbrace{a+b}`, `\underbrace{a+b}_{2}`, `\underbrace{a+b}_{n}` | Refused (`m:groupChr`) | R3 |
| N6 | The converter's `m:oMath` of inline `\overbrace{a+b}` with only `m:chr` removed | `OmmlNotWritableException` with `Construct` `m:chr` (a missing `m:chr` is U+23DF, not ignored) | Refused with `m:groupChr` | R3, 3.2 |

- The existing tests `MissingBarPropertiesMeanUnderline`, `OperatorNamePreservesMinusSign` and the refusal tests
  for `^` and `~` (`UnsupportedMathCharactersRemainLiteralInText`) pass unchanged (R5).

### Word check (Automated, `tools/word-checks/Test-EditorReadBack.ps1`, run by Claude)

The new cases use the script's existing `Test-ReadBack` and its expectations:
- inserting through `InsertFromEditor`;
- `ReadEquation` returns null and the text in the table;
- an unedited replacement returns true with no messages;
- `OMath.Type`, `m:oMathPara`, `Content.Text` and the `m:oMath` (`XNode.DeepEquals`) are unchanged.

| ID | Mode, source | Text | Req. |
|----|--------------|------|------|
| R13 | Inline `\sin^{-1}x` | `\sin^{-1}x` | R1 |
| R14 | Display `\lim_{x\to-1}f(x)` | `\lim_{x\to-1}f(x)` | R1 |
| R15 | Inline `\max_{x^{*}}f` | `\max_{x^{*}}f` | R1 |
| R16 | Inline `\inf_{x'}f` | `\inf_{x'}f` | R1 |
| R17 | Inline `\operatorname{a-b}^{-1}x` | `\operatorname{a-b}^{-1}x` | R1, R2 |
| R18 | Inline `\underbrace{a+b}` | `\underbrace{a+b}` | R3 |
| R19 | Display `\underbrace{a+b}_{n}` | `\underbrace{a+b}_{n}` | R3 |
| R20 | Inline `\left(a\middle\|b\right)` | `\left(a\middle\|b\right)` | R4 |
| R21 | Inline `\left\{x\,\middle\|\,y\right\}` | `\left\{x\,\middle\|\,y\right\}` | R4 |

- `word-forms.ps1` gives these texts. It inserted the equations with Paste LaTeX, where the check uses the editor's
  `InsertFromEditor`; both insert the converter's output through `InsertionState`.
- Today (`result-word-forms-current.txt`) all nine are refused. With the prototype all nine are read, and each
  unedited replacement keeps the `m:oMath` and the text.
- The script's existing cases R1–R12 pass unchanged.

### Sweep (Automated, run by Claude)

| ID | Check | Expected | Req. |
|----|-------|----------|------|
| S1 | `writer-sweep.ps1` with the main build's Core (`<scratchpad>/main`) and with the final build's Core, each to its own file in `<scratchpad>`, compared line by line | Each converter-form column is equal in the two files. Every Word-form column of the final build equals its converter-form column, unless the converter form is refused. The Word-form columns that differ are the 32 lines of `result-writer-sweep.txt`, plus lines whose input is a string literal this task adds to `CorrectEqn.Core.Tests` (both runs read the inputs from the working tree, so the new N1–N6 sources are swept too); on each of those extra lines the main build's Word-form column is a refusal | R5 |

### Review case (Claude)

| ID | Check | Req. |
|----|-------|------|
| A1 | The R1 rule stops at the nearest `m:fName` and looks only for `m:sub`, `m:sup` and `m:lim`. The group defaults are filled, not removed. The test helper builds the Word form without the writer's code. U+23DF is an escape with its name. The DEVELOPMENT.md text matches 3.3 | R1–R4 |

No manual case: the add-in does not change, and the Word check runs the editor's own read and replacement in Word.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File .agents/tasks/20261229-word-default-forms/probes/writer-sweep.ps1 -Dll <scratchpad>/main/CorrectEqn.Core.dll -Out <scratchpad>/sweep-main.tsv
powershell -ExecutionPolicy Bypass -File .agents/tasks/20261229-word-default-forms/probes/writer-sweep.ps1 -Dll CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -Out <scratchpad>/sweep-final.tsv
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-EditorReadBack.ps1 -Configuration Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format, `dotnet test`, and nothing that needs MSBuild, Word or `<scratchpad>`.
- The editor's text box and window scripts and the harness self-test are left out: the add-in does not change.
- Claude runs the rest, with Word closed for the Word check.
  - Before the sweeps, Claude puts `CorrectEqn.Core.dll` built in Release from `main` (c098bb5) in `<scratchpad>/main`.
  - Before the Word check, Claude asks the human for a standing task not to start Word until Claude reports the end.
  - The last two commands restore the normal add-in build.

## 9. Open questions

-
