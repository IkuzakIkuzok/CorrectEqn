# Read equations back in the form Word returns (issue #20)

- Status: Approved
- Task ID: 20261222-word-math-normalization
- Branch: agents/word-math-normalization

---

## 1. Objective

The LaTeX editor reads an existing equation from Word (`OMath.Range.WordOpenXML`) and writes it as LaTeX with
`OmmlLatexWriter`. What `WordOpenXML` returns differs from the OMML the converter inserted:

- In math runs, immediately after insertion, `WordOpenXML` returns U+002D instead of U+2212, U+002A instead of U+2217
  and U+0027 instead of U+2032, even before the document is saved. The same characters are found in the saved .docx
  (`word/document.xml`) and after reopening it. Equations Word builds up from linear text give the same characters.
- Immediately after insertion, `WordOpenXML` returns `m:barPr` and `m:groupChrPr` without `m:pos` = `bot` and
  `m:groupChrPr` without `m:vertJc` = `top`, their default values. (The saved .docx was not examined for this.)

The writer refuses these forms. As a result, every equation with a minus sign, an asterisk or a single prime cannot
be edited, nor can `\underline` chains and `\xrightarrow`, however the equation was made. Of 657 converted samples
read back through `WordOpenXML`, 36 were refused (`probes/result-read-back-sweep.txt`, WORD-BEHAVIOR.md
"Characters of a math run read back from Word").

Success means the writer reads these forms as the converter's. The verification covers two scopes:
- **Writing back, all 657 samples:** every sample is inserted, read back through `WordOpenXML` and written as LaTeX
  with no failure, refusal or skip (`probes/read-back-sweep.ps1`; with a prototype of this rule:
  `result-read-back-sweep-prototype.txt`). The sweep does not replace the equations.
- **Unedited replacement, 12 representative cases (R1–R12 in section 7):** each is read by `ReadEquation` and
  replaced unedited, and `OMath.Type`, `m:oMathPara`, `Content.Text` and the `m:oMath` (XNode.DeepEquals) are the
  same before and after (with the prototype: `result-replace-unedited-prototype.txt`). The other samples are not
  checked for an unchanged replacement.

## 2. Requirements

- **R1 (characters):** In the `m:t` of a math run, the writer treats U+002D as U+2212, U+002A as U+2217 and U+0027 as
  U+2032. This holds both when it checks that its LaTeX converts back to the equation and when it writes the
  equation. A math run is an `m:r` without `m:rPr/m:nor` and not inside `m:fName`.
  - Such equations are written with `-`, `*` and `'`. Example: `x^{-1}+a*b+f'` read back from Word is written
    `x^{-1}+a*b+f'`.
- **R2 (`*` spelling):** U+2217 is written `*`, whether it comes from Word (U+002A) or from the converter. Today the
  converter's U+2217 is written `\ast`.
- **R3 (omitted defaults):** These missing properties mean their default values, for the check and for writing:
  - a missing `m:pos` in `m:barPr` means `bot`, and so does a missing `m:barPr` in `m:bar`;
  - a missing `m:pos` in `m:groupChrPr` means `bot`;
  - a missing `m:vertJc` in `m:groupChrPr` means `top`.
- **R4 (unchanged):** These are written exactly as today:
  - text runs (`m:nor`, `\text{…}`) and operator names (`m:fName`), whose characters are kept as they are;
  - every other character the writer refuses today (for example U+005E `^` and U+007E `~` in `m:t`).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. `OmmlLatexWriter.Write(XElement, MathMode)` and `Write(XElement, MathMode, LatexMacros)` keep their
signatures.

### 3.2 Behavioral contract

**`OmmlLatexWriter`'s normalization** applies both to the source `m:oMath` and to every `m:oMath` it converts back for
its check, so the two always compare in the same form.

- **R1 mapping:**
  - In every `m:t` whose `m:r` has no `m:rPr/m:nor` and has no `m:fName` ancestor, replace U+002D with U+2212,
    U+002A with U+2217, and U+0027 with U+2032.
  - Do this before runs are merged and before writing, so the writer only ever sees U+2212, U+2217 and U+2032 there.
  - Consecutive primes then follow the existing prime handling. Example: three U+0027 give `'''`, as `f'''` does
    today.
- **R3 defaults** are filled in, not removed, because the writer reads `pos` and `vertJc` when it chooses
  `\underline`, `\overline`, `\xrightarrow`, `\overbrace` and similar:
  - `m:bar` without `m:barPr` gets an `m:barPr`;
  - `m:barPr` without `m:pos` gets `m:pos` `bot`;
  - `m:groupChrPr` without `m:pos` gets `m:pos` `bot`;
  - `m:groupChrPr` without `m:vertJc` gets `m:vertJc` `top`.
  - Inside `m:groupChrPr` the order is `m:chr` (if present), `m:pos`, `m:vertJc`, as the converter writes them.
    `m:ctrlPr` is removed as today.
- **R2 spelling:** the character `∗` (U+2217) is written `*`.
  - The converter reads `*` as U+2217, so the check still holds.
  - The `\ast` command is unchanged for input.
- **Exceptions:** unchanged (`OmmlNotWritableException` for what is still not writable, `ArgumentNullException` for
  null arguments).

### 3.3 Structure

- **Core:**
  - Only `CorrectEqn.Core/Writing/OmmlLatexWriter*.cs` change.
  - The add-in does not change: `LatexEditorCommand.ReadEquation` already passes Word's `m:oMath` to the writer.
- **New Word check:** `tools/word-checks/Test-EditorReadBack.ps1`, in the style of `Test-EditorConditions.ps1`:
  - hidden Word through the harness, add-in methods by reflection;
  - one block per case, `FAIL` lines, a closing count line, exit code 1 on failure, a `-Case` parameter.
  - It makes every equation through `InsertFromEditor` with `EditorConditions` it builds
    (`LatexMacros.Empty`). It never calls the harness's conversion or paste, and never reads `macros.tex`.
  - **Docs for the check:** add it to `docs/DEVELOPMENT.md` "Story conversion checks", after
    `Test-EditorConditions.ps1`, and add a file-table row after that script's row:
    `| \`tools/word-checks/Test-EditorReadBack.ps1\` | Checks that the LaTeX editor opens equations as `WordOpenXML`
    returns them and that an unedited replacement keeps them (see Story conversion checks) |`.
- **`docs/DEVELOPMENT.md` "Design rules":** after the `EditorConditions` bullet, add:
  > - `OmmlLatexWriter` reads equations in the form `WordOpenXML` returns, not only as the converter writes them.
  >   Immediately after insertion, `WordOpenXML` returns U+002D, U+002A and U+0027 in math runs where the converter
  >   wrote U+2212, U+2217 and U+2032, and leaves out default `m:pos` / `m:vertJc` values (see WORD-BEHAVIOR.md). The writer's normalization maps these forms back before checking and writing. Check
  >   writer changes against equations read back from Word, not only against the converter's OMML.
- **User documents:** no change. The guide already lists the equations that cannot be edited, and fewer are refused
  now.

## 4. Constraints

- **Compatibility:** no API change. The only output change for the converter's own OMML is R2 (`\ast` becomes `*`).
- **Dependencies:** none added.
- **Do not modify:**
  - the converter (`OmmlConverter`, `LatexParser*`, `LatexSymbols`);
  - the add-in's C# code;
  - `Test-EditorConditions.ps1` and the other existing checks.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - In lookup tables and code, write characters that cannot be told apart by eye (U+2212, U+2217, U+2032 next to
    `-`, `*`, `'`) as `\uXXXX` escapes, with the Unicode name in a trailing comment (DEVELOPMENT.md design rule).
- **Design rules** (from DEVELOPMENT.md):
  - Core references no Office or VSTO assembly.
  - Code and comments are in English.
- **Existing tests:**
  - The full Core test suite passes unchanged against a prototype of R1–R3 (run on 2026-12-22: 4307 passed).
  - No Core test pins `\ast` as output (grep of `CorrectEqn.Core.Tests`).

## 5. Non-goals

- How `\ell`, `\Re`, `\Im` and `\Bbbk` are written back. `WordOpenXML` returns them as script, fraktur or
  double-struck letters, and they come back as `\mathcal{l}`, `\mathfrak{R}`, `\mathfrak{I}` and `\mathbb{k}`. They render the
  same and are editable today; choosing the named commands would need further normalization.
- Other spellings the writer chooses today, for example `\lVert … \lVert` for a `\Vert` pair.
- Equations edited by hand in Word into other forms.
- Keeping the OMML of an equation Word built itself. Word's own build-up adds properties the converter does not
  write, so an unedited replacement of such an equation gives the converter's OMML, as it does today for any
  editable Word-built equation (`probes/result-replace-unedited-prototype.txt`, W-build-up).
- Any change to conversion.

## 6. Implementation freedom

- Where in `Normalize` the mapping and the default filling go, within the order rule in 3.2; helper names.
- How the Core tests build the Word-form OMML, within the rule in section 7.

## 7. Acceptance criteria

The expected values come from these runs:
- `probes/core-word-form.ps1`:
  - with the prototype: `result-core-word-form-prototype.txt`;
  - without it: `result-core-word-form-current.txt`, which shows today's refusals.
- `probes/read-back-sweep.ps1`, hidden Word, add-in at 67a036d with test automation:
  - without the prototype: `result-read-back-sweep.txt`;
  - with the prototype: `result-read-back-sweep-prototype.txt`.
- `probes/replace-unedited.ps1` (the Word check's cases R1–R12 and Word-built equations, with the prototype):
  `result-replace-unedited-prototype.txt`. Every R case passes.
- `probes/typed-keys.ps1` (normal build): after typing `a-b*c'` into a new math zone, `WordOpenXML` returns `a-b*c` as one run with
  U+002D and U+002A (`result-typed-keys.txt`), which M1 relies on. M1 leaves out the prime: whether Word turns a
  typed `c'` into a superscript (`word-typed-equation.ps1`: its build-up does) depends on keys a script cannot press.
- `probes/operator-name-minus.ps1` (current build) gives N5's value: `result-operator-name-minus.txt`.
- `probes/core-bar-and-refusals.ps1` gives N3b's and N6's values, on the current build
  (`result-core-bar-and-refusals-current.txt`) and with the prototype (`result-core-bar-and-refusals-prototype.txt`).

### Core tests (Automated, `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs`)

- **"Word form":** the converter's `m:oMath` with the differences of `WordOpenXML` applied, as `core-word-form.ps1`'s
  `WordForm` does:
  - in `m:t` of runs without `m:nor` and outside `m:fName`, U+2212, U+2217 and U+2032 become `-`, `*` and `'`;
  - `m:pos` `bot` is removed from `m:barPr` and `m:groupChrPr`;
  - `m:vertJc` `top` is removed from `m:groupChrPr`.
- The test helper builds the Word form itself. It does not call the writer's normalization.

| ID | Mode, source | Expected | Today (current build) | Req. |
|----|--------------|----------|-----------------------|------|
| N1 | Each Inline source: `a-b`, `-1`, `x^{-1}`, `f'`, `f'''`, `f^{\prime}`, `\mathrm{a-b}`, `x^{-1}+a*b+f'`; Display: `a-b`, `x^{-1}+a*b+f'`, `\sum_{i}(-1)^i a_i` | `Write(Word form, mode)` returns: `a-b`, `-1`, `x^{-1}`, `f'`, `f'''`, `f^{'}`, `\mathrm{a-b}`, `x^{-1}+a*b+f'`; `a-b`, `x^{-1}+a*b+f'`, `\sum_{i}(-1)^{i}a_{i}`, the same text as `Write(converter form, mode)` | Word form refused with `U+002D in m:t` or `U+0027 in m:t` | R1 |
| N2 | Inline `a*b`, `a\ast b` | Both `Write(Word form)` and `Write(converter form)` return `a*b` | Word form refused (`U+002A in m:t`); converter form `a\ast b` | R1, R2 |
| N3 | Inline `a\xrightarrow{f}b`, `a\xleftarrow{f}b`, `\underline{x}`, `\overline{x}`, `\overrightarrow{ab}`, `\underrightarrow{ab}`, `\overbrace{a+b}^{n}`, `\underbrace{a+b}_{n}`; Display `\underline{\underline{x}_2}_2` | `Write(Word form)` equals `Write(converter form)`: `a\xrightarrow{f}b`, `a\xleftarrow{f}b`, `\underline{x}`, `\overline{x}`, `\overrightarrow{ab}`, `\underrightarrow{ab}`, `\overbrace{a+b}^{n}`, `\underbrace{a+b}_{n}`, `\underline{\underline{x}_{2}}_{2}` | Refused when Word dropped a default (read back from Word: `m:vertJc` for `\xrightarrow`, `m:e` for the `\underline` chain) | R3 |
| N3b | Inline `\underline{x}` and `\overline{x}`, each with `m:barPr` removed from the converter's `m:oMath` (no `m:barPr` at all) | `\underline{x}` for both (a missing `m:barPr` means `m:pos` `bot`) | Refused (`m:e`) | R3 |
| N4 | Inline `\text{e-mail}`, `\text{a*b}`, `\text{it's}`, `\operatorname{a-b}x` | `\text{e-mail}`, `\text{a*b}`, `\text{it's}`, `\operatorname{a-b}x` for both forms (the text and operator-name characters stay U+002D, U+002A, U+0027) | Same | R4 |
| N5 | The converter's `m:oMath` of `\operatorname{a-b}x` with its operator name's U+002D changed to U+2212 | `\operatorname{a−b}x` with U+2212 (the operator name is not mapped) | Same | R4 |
| N6 | The converter's `m:oMath` of inline `x` with its `m:t` set to `a~b` (U+007E), and to `a^b` (U+005E); the same with the converter's `\text{x}` (an `m:nor` run) | Math run: refused with `OmmlNotWritableException`, `Construct` `U+007E in m:t` and `U+005E in m:t`. `m:nor` run: `\text{a~b}` and `\text{a^b}`. The existing test for `^` passes unchanged | Same | R4 |

### Word check (Automated, `tools/word-checks/Test-EditorReadBack.ps1`, run by Claude)

For each case:
1. **Insert:**
   - inline cases: a new document `see  here` / `end`, caret at 4, `InsertFromEditor(application, "$<source>$",
     false, conditions (false, Empty))`;
   - display cases: a new document `` / `end`, caret at 0, `"$$<source>$$"` with conditions (true, Empty).
   - The insertion must return true with no messages, or the case fails as a setup error.
2. **Open:** select the equation and call `ReadEquation(equation, conditions (covers of the selection, Empty), out
   text)`.
3. **Replace unedited:** call `InsertFromEditor(application, text, true, <the same conditions>)`.

Expected for every case:
- `ReadEquation` returns null and the text in the table.
- The replacement returns true with no messages.
- After it, `OMath.Type`, the presence of `m:oMathPara` in paragraph 1, the document's `Content.Text` and the
  equation's `m:oMath` (XNode.DeepEquals) all equal the values before.

| ID | Mode, source | Text | Req. |
|----|--------------|------|------|
| R1 | Inline `a-b` | `a-b` | R1 |
| R2 | Inline `x^{-1}` | `x^{-1}` | R1 |
| R3 | Inline `a*b` | `a*b` | R1, R2 |
| R4 | Inline `f'` | `f'` | R1 |
| R5 | Inline `f'''` | `f'''` | R1 |
| R6 | Inline `\mathrm{a-b}` | `\mathrm{a-b}` | R1 |
| R7 | Inline `\text{e-mail}` | `\text{e-mail}` | R4 |
| R8 | Inline `\operatorname{a-b}x` | `\operatorname{a-b}x` | R4 |
| R9 | Inline `a\xrightarrow{f}b` | `a\xrightarrow{f}b` | R3 |
| R10 | Display `\underline{\underline{x}_2}_2` | `\underline{\underline{x}_{2}}_{2}` | R3 |
| R11 | Display `\sum_{i}(-1)^i a_i` | `\sum_{i}(-1)^{i}a_{i}` | R1 |
| R12 | Display `x^{-1}+a*b+f'` | `x^{-1}+a*b+f'` | R1, R2 |

- Today, R1–R6, R9–R12 are refused (`result-read-back-sweep.txt` and `result-core-word-form-current.txt`).
- With the prototype, the sweep writes the texts above (`result-read-back-sweep-prototype.txt`,
  `result-core-word-form-prototype.txt`).

### Manual cases (Word)

**Common start:** close every Word window, start Word and open a new blank document.

**Common end:**
1. If the editor is open, press **Esc** in it and, when asked, **はい**.
2. Close Word and choose **保存しない**.

"Open the editor" means: press **挿入 → LaTeX → LaTeX エディタ** in Word's ribbon.

| ID | Steps | Expected result | Req. | Verification |
|----|-------|-----------------|------|--------------|
| M1 | In the document press **Alt+=** (Word inserts an equation) and type `a-b*c` (nothing else). With the caret still inside the equation, open the editor | The editor's title is 「LaTeX エディタ - 数式の編集」 and its text box holds exactly `a-b*c`. Press **Ctrl+Enter**: the editor closes and the document holds one equation with the same characters as before: a, minus, b, asterisk, c | R1, R2 | Manual |
| M2 | Type `see  here` in the document (two spaces between the words) and click between the two spaces. Open the editor, type `$x^{-1}+a*b+f'$` (no clicking first) and press **Ctrl+Enter**. Click inside the inserted equation and open the editor | The title is 「LaTeX エディタ - 数式の編集」 and the text box holds exactly `x^{-1}+a*b+f'`. Press **Ctrl+Enter**: the editor closes and the line still reads "see" , the equation x⁻¹ + a ∗ b + f′, "here" | R1, R2 | Manual |

Review case (Claude):

| ID | Check | Req. |
|----|-------|------|
| A1 | The mapping skips `m:nor` runs and `m:fName`; the defaults are filled, not removed; characters in code are `\uXXXX` escapes with names; the DEVELOPMENT.md text and rows match 3.3 | R1–R4 |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorReadBack.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorConditions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorComments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File .agents/tasks/20261222-word-math-normalization/probes/read-back-sweep.ps1 -ResultFile result-read-back-sweep-final.txt
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- The sweep (`read-back-sweep.ps1`) must end with exit code 0 and its last line must read
  `== planned 657, processed 657 (…), insertion failed 0, read failed 0, errors 0, refused from Word 0, refused from
  converter 0, skipped 0`. Processed counts a case only when its insertion returned true with exactly one equation
  and no message and its read-back gave an `m:oMath`.
- Codex cannot run MSBuild or Word; Claude runs those, with Word closed.
- The human checks M1 and M2 in Word on the final normal Release build.

## 9. Open questions

-
