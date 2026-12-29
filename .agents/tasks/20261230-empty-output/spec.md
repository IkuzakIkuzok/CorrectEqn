# Refuse LaTeX that gives an empty equation (issue #63)

- Status: Approved
- Task ID: 20261230-empty-output
- Branch: agents/empty-equation

---

## 1. Objective

Converting `$\!$`, `$\displaystyle$`, `$\label{e}$`, `${}$` or a paragraph `\notag` deletes the LaTeX, inserts
nothing and shows no message; one undo restores the text (issue #63). The converter turns each of these into an
`m:oMath` with no content, and Word drops such an equation when the add-in inserts it. Pasting LaTeX and inserting
from the LaTeX editor do the same. When an equation is replaced (pasted over, or opened in the editor and replaced),
the equation is deleted; a labelled numbered equation loses its label's bookmark too.

Probes in Word (`probes/empty-output.ps1`, results `probes/result-current.txt` on main at bdad8fb and
`probes/result-prototype.txt` on the prototype `probes/prototype.diff.txt`) show where Word draws the line: it drops
an equation whose only content is runs without text (no child at all, or `m:r` elements with an empty `m:t`), and
keeps any equation with a character (a space included) or a structure (an empty script, fraction, root, delimiter,
array shows empty placeholders). The prototype refuses the first kind with a message, in every path, and leaves the
document unchanged.

Success means no conversion, paste or editor insertion removes LaTeX or an equation and inserts nothing.

No earlier spec lists this as a limitation. 20261228-tag-escapes (`\tag*{$ $}`) keeps an empty math run inside a
numbered equation; that equation has its number and is not affected.

## 2. Requirements

Terms:

- *Converted paragraph*: the `w:p` returned by `OmmlConverter.Convert` or `OmmlConverter.ConvertApproximately`
  (`ApproximateConversion.Paragraph`) for the input.
- *Empty equation*: a converted paragraph in which no `m:oMath` (the one directly in `w:p`, or the one in
  `m:oMathPara`) has a child element other than `m:r`, and every `m:r` child has an empty string value (no text in
  its `m:t`). `<m:oMath/>` is empty; `<m:oMath><m:r><m:rPr><m:nor/></m:rPr><m:t></m:t></m:r></m:oMath>`
  (`\text{}`) is empty; an `m:r` holding a space is not; any other child (`m:sSup`, `m:f`, `m:d`, `m:eqArr`,
  `m:phant`, …) is not.

- R1: When strict conversion of the input succeeds and its converted paragraph is an empty equation,
  `EquationSource.Read` returns a reading of kind `Error` whose `Error.Kind` is `LatexErrorKind.EmptyEquation`, with
  `Error.Position` 0, `ErrorSource` the input body, `ErrorPosition` the offset of the body in the normalised text
  (`InputOffset`), and `Input` the input. `Paragraph` and `Approximation` are null.
- R2: When strict conversion fails and approximate conversion gives an empty equation with at least one
  approximation, `EquationSource.Read` returns the same `Error` reading as R1 (kind `EmptyEquation`, position 0,
  no `Approximation`), so no approximation question is asked.
- R3: Every other reading is unchanged: inputs whose strict or approximate paragraph is not an empty equation, errors
  of strict and approximate conversion (an input that expands to nothing, such as `$\hfill$`, `$\vspace{1em}$`, a macro
  defined as empty or a comment, keeps `LatexErrorKind.Empty`), references, logos and reader errors.
- R4: In Word, converting a selection or at the caret, pasting LaTeX (at a caret, over a selection, over a selected
  equation) and inserting from the LaTeX editor (at a caret, over a selected equation, or replacing the equation the
  editor was opened on) with LaTeX that gives an
  empty equation show the message `<EmptyEquation text>` + newline + the error context, as for other conversion
  errors, and leave the document and the selection unchanged; `Paste` and `InsertFromEditor` return false.
- R5: The LaTeX editor's live check shows the error in the status line in the editor's error format
  (`EditorErrorAt`, no approximation or correction note) and underlines the error mark at `ErrorPosition`.
- R6: A correction (`EquationCorrection`) is no longer offered when the corrected input gives an empty equation:
  `$\displaystlye$` reads as `UnsupportedCommand` with the suggestion `\displaystyle` and no correction. (On main a
  correction to `\displaystyle` is offered, and accepting it deletes the LaTeX.)
- R7: The LaTeX editor's find and replace in structure mode is unchanged: a text that gives an empty equation is
  searched as on main, and a replacement whose result gives an empty equation is made as on main. The text is still
  being edited there; inserting it is refused by R1.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
// CorrectEqn.Core/LatexInput.cs: one new member, added after NestingLimit
public enum LatexErrorKind { …, NestingLimit, EmptyEquation, }
```

```csharp
// CorrectEqn/UI/UiStrings.cs: one new entry, declared after NestingLimit in each of the three places
internal abstract string EmptyEquation { get; }
// Japanese
internal override string EmptyEquation => "この LaTeX は空の数式になります。";
// English
internal override string EmptyEquation => "This LaTeX gives an empty equation.";
```

```csharp
// CorrectEqn.Core/EquationSource.cs: one new internal method, next to Read
// Reads as Read does but without the empty-equation check; for the editor's structure find and replace (R7).
internal static EquationReading ReadAllowingEmpty(string text, Func<bool> coversWholeParagraphs, LatexMacros macros)
```

No other public or internal member is added or changed: these three (the enum member, the string, and
`ReadAllowingEmpty`) are the only signature changes.

### 3.2 Behavioral contract

- `EquationSource.Read` (`CorrectEqn.Core/EquationSource.cs`), after `ConversionAttempt.Run`:
  - strict paragraph present: if it is an empty equation (section 2), return
    `new EquationReading(new LatexConversionException(LatexErrorKind.EmptyEquation, 0), text, macros, covers, input, offset)`;
    otherwise the reading as today;
  - strict failed and `approximation` (as computed today: `Approximate` with at least one approximation) is not null:
    if `approximation.Paragraph` is an empty equation, return the same `EmptyEquation` reading; otherwise as today;
  - everything else as today.
  The `text` argument is the one the current error path passes (the original text), so `ErrorSource` is the body
  (`input.Body`) and `ErrorPosition` is `offset + 0`.
- `EquationSource.ReadAllowingEmpty` returns, for every input, the reading `EquationSource.Read` returns on main
  (bdad8fb): the steps of `Read` without the two checks above. It validates its arguments as `Read` does
  (`ArgumentNullException` for a null argument). `Read` and `ReadAllowingEmpty` share one implementation; how they
  share it is free (section 6).
- `StructureReader.ReadText` (`CorrectEqn.Core/Editor/StructureReader.cs`) calls `EquationSource.ReadAllowingEmpty`
  instead of `EquationSource.Read`; nothing else in that file changes. No other caller uses `ReadAllowingEmpty`:
  `LatexSelectionConverter`, `EditorWindow`, `LastEditorInsertion` and `EquationCorrection` keep calling `Read`.
- The empty-equation test is a private static method of `EquationSource` that reads only the converted paragraph,
  by the definition in section 2. It does not change `OmmlConverter`, `ConversionAttempt`, the parser or the writer:
  `OmmlLatexWriter` and `LatexSuggestions` call `OmmlConverter` directly, and `StructureReader.ReadFragment` calls
  `ConversionAttempt.Run` directly; they keep accepting empty output.
- `LatexErrorText.Message` (`CorrectEqn/Conversion/LatexErrorText.cs`) maps `LatexErrorKind.EmptyEquation` to
  `UiStrings.Current.EmptyEquation` for every origin, as `NestingLimit` is mapped (one arm, placed after it).
- Exceptions: no new exception escapes `EquationSource.Read`; the error is a reading, as for other conversion errors.
- Thread safety: unchanged (`EquationSource.Read` runs on the editor's worker as today).

### 3.3 Structure

- `CorrectEqn.Core/LatexInput.cs`: the enum member.
- `CorrectEqn.Core/EquationSource.cs`: the two checks, the private test and `ReadAllowingEmpty`.
- `CorrectEqn.Core/Editor/StructureReader.cs`: the one call in `ReadText`.
- `CorrectEqn/UI/UiStrings.cs`, `CorrectEqn/Conversion/LatexErrorText.cs`: the string and its mapping.
- `CorrectEqn.Core.Tests/Conversion/EquationSourceTests.cs`: the cases A1–A6 and A9 of section 7 (new test methods;
  the existing ones stay).
- `CorrectEqn.Core.Tests/Editor/LatexFindTests.cs`: the cases A7 and A8 (new test methods; the existing ones stay).
- `tools/checks/Test-EditorWindow.ps1`: the new checks W60–W62 of section 7, after W59.
- User guide:
  - `docs/USAGE.md`, section "Converting LaTeX in the document" (the one with "On an error, a message shows the reason …"): a new paragraph
    right after the paragraph that ends "… and the document is left unchanged.":
    "LaTeX that gives an empty equation is an error, since Word does not keep an empty equation: for example
    `$\displaystyle$`, `${}$`, `$\label{e}$` or a paragraph holding only `\notag`. An equation that holds only a space,
    such as `$\,$`, or an empty structure, such as `${}^{}$`, is converted."
  - `docs/USAGE.ja.md`, section 「文書中の LaTeX を変換する」: a new paragraph right after the paragraph that ends 「…メッセージに表示され、文書は変更されません。」:
    「空の数式になる LaTeX（`$\displaystyle$`、`${}$`、`$\label{e}$`、`\notag` だけの段落など）はエラーになります。
    Word は空の数式を残さないためです。空白だけの数式（`$\,$` など）や、中身が空の構造（`${}^{}$` など）は変換します。」
- No change to the README, the LaTeX reference or DEVELOPMENT.md.

## 4. Constraints

- **Compatibility:** one new public enum member at the end of `LatexErrorKind`, one new internal string
  (`UiStrings.EmptyEquation`) and one new internal method (`EquationSource.ReadAllowingEmpty`, 3.1); no other API,
  setting or message change.
- **Dependencies:** none added.
- **Do not modify:**
  - `OmmlConverter`, `ConversionAttempt`, the parser, the writer, `LatexInputReader` and every other Core file apart
    from the three of 3.3 (in `StructureReader.cs`, only the call named in 3.2);
  - any add-in file apart from the two of 3.3;
  - the existing tests and checks (new test methods and the new W60–W62 only);
  - the probes and results under `.agents/tasks/` (this task's included), `docs/WORD-BEHAVIOR.md` and past specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English.
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." The empty-equation decision is in Core;
    the add-in only maps the kind to its message.
  - "Code and comments are in English. User-facing strings live in the add-in's string table, in Japanese and English,
    not in Core." The message is in `UiStrings` only.
  - From "User documentation": each language version stands on its own and describes the same behaviour; one feature
    per paragraph; describe the current behaviour without release-note wording.
- **Existing tests whose expectations change:** none.
  - Core tests on the prototype (`probes/prototype.diff.txt`): 6369 passed, 0 failed (2026-12-30).
  - The focus-taking checks and every Word check of DEVELOPMENT.md "Story conversion checks" on a test automation
    build of the prototype (log `probes/suite-prototype.log`, 2026-12-30): all passed. Six checks first failed on
    tracked deletions (LabelRename, PasteReplace, UnavailableDocuments, PrimeSpacing, TrackedParagraphEnd,
    SectionBreaks) because the Word profile's markup view had been left in Simple Markup; after it was set back to
    All Markup they passed (the rerun at the end of the log).

## 5. Non-goals

- Inputs that expand to nothing keep their current error, `LatexErrorKind.Empty` with the message for an empty
  selection ("No LaTeX is selected." when converting): `$\hfill$` and `$\vspace{1em}$` after approximation, a macro
  defined as empty, and LaTeX holding only a comment. They are refused and nothing is lost; their wording is not
  changed here.
- Equations that Word keeps but that show nothing visible: a space (`$\,$`, `$\quad$`, `$\ $`), `\phantom`,
  `\mathstrut`. They are inserted as today.
- Empty structures (`${}^{}$`, `$\frac{}{}$`, `$\sqrt{}$`, `\begin{align*}\end{align*}`): inserted as today, with
  Word's placeholders.
- No change to the writer (`OmmlLatexWriter`), which may still read or write an empty equation, or to what find and
  replace in the editor does (structure mode reads with `ReadAllowingEmpty`; `StructureReader.ReadFragment` is
  unchanged).
- Issue #61 (a space selected with the LaTeX is deleted).

**Later note (2026-12-30)**: The item "Issue #61 (a space selected with the LaTeX is deleted)." is resolved in task 20261230-selected-space (issue #61). A conversion of a selection whose result is an inline equation, a reference or a logo now keeps the white space selected around the LaTeX.

## 6. Implementation freedom

- The name and form of the private empty-equation test, whether the two checks share a helper, and how `Read` and
  `ReadAllowingEmpty` share their implementation (within 3.2).
- The names and grouping of the new test methods.

## 7. Acceptance criteria

`Read(text, covers)` is `EquationSource.Read(text, () => covers, LatexMacros.Empty)` unless a case names macros. The
expected values of A1–A6 come from `EquationSource.Read` on the prototype's Core build (2026-12-30); the main values
quoted in A5 from the same calls on main at bdad8fb.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Read` with covers false: `$\!$`, `$\displaystyle$`, `$\textstyle$`, `$\label{e}$`, `${}$`, `${}{}$`, `$\color{red}$`, `$\mathrm{}$`, `$\text{}$`, `$\mathrm{\text{}}$`, `$\textcolor{red}{}$`; and `\displaystyle`, `{}` without delimiters | Kind `Error`; `Error.Kind` `EmptyEquation`; `Error.Position` 0; `ErrorPosition` 1 for the delimited inputs and 0 for the two without; `ErrorSource` the text between the delimiters (`\!`, `\displaystyle`, …; the whole text without delimiters); `Input.Body` equal to `ErrorSource`; `Paragraph` and `Approximation` null | R1 | Automated |
| A2 | `Read` with covers true: `\notag`, `\nonumber`, `\label{e}`, `\begin{equation*}\end{equation*}` (ErrorPosition 0); `\[\displaystyle\]`, `\[\label{e}\]`, `\[\notag\]`, `\[\text{}\]` (ErrorPosition 2); and `  $\displaystyle$ ` with covers false (ErrorPosition 3) | As A1, with the given `ErrorPosition` and `Input.Mode` `Display` for the covers-true inputs | R1 | Automated |
| A3 | `Read` with covers false: `$\,$`, `$\ $`, `$~$`, `$\quad$`, `$\phantom{x}$`, `$\mathstrut$`, `${}^{}$`, `$\left.\right.$`, `$\begin{aligned}\end{aligned}$`, `$\sqrt{}$`, `$\frac{}{}$`, `$\text{ }$`, `$\mathrm{x}\!$`, `$\label{e}x$`; covers true: `\begin{equation}\end{equation}`, `\begin{align*}\end{align*}`, `\[{}^{}\]` | Kind `Equation`, `Error` null | R3 | Automated |
| A4 | `Read("$\color{red}\hfill$", false)`; `Read("$\hfill\,$", false)` | First: kind `Error`, `Error.Kind` `EmptyEquation`, `ErrorPosition` 1, `Approximation` null. Second: kind `Approximable`, `Error.Kind` `UnsupportedCommand`, `Error.Detail` `\hfill`, one approximation with `Command` `\hfill` | R2, R3 | Automated |
| A5 | `Read("$\displaystlye$", false)` | Kind `Error`; `Error.Kind` `UnsupportedCommand`, `Error.Detail` `\displaystlye`; `ErrorPosition` 1; `Suggestions` exactly [`\displaystyle`]; `Correction` null (main: not null) | R6 | Automated |
| A6 | `Read("$\hfill$", false)`, `Read("$\vspace{1em}$", false)`, `Read("$ % c$", false)`, and `Read("$\x$", false)` with macros `LatexMacros.Parse(@"\newcommand{\x}{}")` | Kind `Error`, `Error.Kind` `Empty`, `ErrorPosition` 7, 13, 5 and 3 | R3 | Automated |
| A7 | `LatexFind.Find` with `LatexFindOptions(LatexFindMode.Structure, matchCase: true, coversWholeParagraphs: false, LatexMacros.Empty)`: text `\displaystyle` find `\displaystyle`; text `{}` find `{}`; text `\label{e}` find `e` | `Failure` `None` in all three; matches (start, length) (0, 13); (0, 2); none | R7 | Automated |
| A8 | `LatexFind.ReplaceAll` with the options of A7: text `\displaystyle x`, find `x`, replacement empty; text `{x}`, find `x`, replacement empty | `Failure` `None`; `Replaced` 1, `Skipped` 0; `Edit` (14, 1) and (1, 1); `EditText` empty | R7 | Automated |
| A9 | `EquationSource.ReadAllowingEmpty("$\!$", () => false, LatexMacros.Empty)` and the same for `\notag` with covers true; each argument null in turn | Kind `Equation`, `Error` null, `Paragraph` not null (where `Read` gives the A1 / A2 error); a null argument throws `ArgumentNullException` | R7, 3.2 | Automated |
| W60 | Test-EditorWindow, common start of the existing checks: set the text to `\displaystyle` and wait for the status (`SetAndWait`); then put the caret at 13 (`input.Select(13, 0)`) and click the status (as W1 does) | Status `Line 1, character 1: This LaTeX gives an empty equation.`; the status cursor is the hand; after the click the selection is 0, length 0 | R5 | Automated |
| W61 | Test-EditorWindow: type `\displaystyle` (as W51–W54 do with `TypeAndCheck`) | One underline from 0, length 13, in the default error colour (index 6, red, as W51) (`TypeAndCheck(@"\displaystyle", 0, 13, 6)`) | R5 | Automated |
| W62 | Test-EditorWindow: set the text to `$\displaystlye$` and wait for the status | Status `Line 1, character 2: Unsupported command: \displaystlye (did you mean \displaystyle?)` (no correction note) | R5, R6 | Automated |
| M1 | Claude, hidden Word: `probes/empty-output.ps1` on a test automation build of the implementation | Every case's message, returned value, text, `OMaths` count, selection and bookmarks equal those in `probes/result-prototype.txt`. In particular: converting `$\!$` in `see $\!$ here` records `This LaTeX gives an empty equation.` + newline + `⟨here⟩\!`, and the text stays `see $\!$ here` with the selection 4–8; pasting `$\displaystyle$` over the equation of `see 𝑎 here` returns false and keeps the equation; the editor opened on the numbered equation `\begin{equation}x\label{eq:a}\end{equation}` and replaced with `\[\label{eq:a}\]` returns false and keeps the equation, its number and the bookmark `CEq_eq_ca` 7–35 (main: equation and bookmark deleted) | R4 | Manual (Claude) |
| M2 | Word, below | Below | R4 | Manual |
| M3 | Word, below | Below | R4, R5 | Manual |

A7 and A8 values come from `LatexFind` on main at bdad8fb (2026-12-30); on the prototype, which read structure
text with `Read`, A7 gave `TextUnreadable` at 0 with `EmptyEquation` and A8 replaced 0 and skipped 1.

The probe's English messages come from `UiStrings.UseForTests(false)`; M2 and M3 check the Japanese text.

**Common start of M2 and M3:** close Word. Start Word with a blank document, the Office display language Japanese.
On the 校閲 tab, turn 変更履歴の記録 off if it is on. Set the input mode to half-width alphanumeric (any way).
"Type" means press the keys of the given text, exactly those characters, without clicking first; "wait one second"
means one second without input.
**Common end:** close Word without saving.

**M2:** in the document type `see $\displaystyle$ here`, then click between `\` and `d`. Press 挿入 → LaTeX →
**LaTeX → 数式**.
Expected: a message box whose text is two lines, 「この LaTeX は空の数式になります。」 and 「⟨ここ⟩\displaystyle」.
Press OK. The document line still holds the text `$\displaystyle$` between `see` and `here` (Word may have
capitalized the first letter to `See`), and no equation is in it.

**M3:** press 挿入 → LaTeX → **LaTeX エディタ**. In the editor's text box type `\displaystyle` and wait one second
without input.
Expected: the line under the text box reads 「1 行 1 文字目: この LaTeX は空の数式になります。」 and `\displaystyle` has
a wavy underline in the error colour (red, unless `editor.json` sets `errorUnderline`). Then press **Ctrl+Enter**: a message box whose first line is 「この LaTeX は空の数式になります。」
appears; press OK. The editor is still open and its text box holds `\displaystyle`. Press **Esc**; in the box
「入力した内容は失われます。エディタを閉じますか？」 press **はい**. The document is empty.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release
# every command of DEVELOPMENT.md "Story conversion checks"
# M1: tools/harness/Invoke-OnOwnDesktop.ps1 .agents/tasks/20261230-empty-output/probes/empty-output.ps1 -Bin CorrectEqn/bin/Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`, and nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1`, the Word checks and M1,
  Claude asks the human for a standing task not to type and not to start Word until Claude reports the end.
- The last two commands restore the normal add-in build.
- M2 and M3 are run by the human on the normal build, after the automated validation.

## 9. Open questions

- None.

Decided on 2026-12-30: Q1 of the spec review (the editor's structure-mode find and replace read text with
`EquationSource.Read`, so on the prototype `LatexFind` reported `TextUnreadable` for a text giving an empty equation
and skipped replacements whose result gives one) was decided by the human as option B, keep find and replace as on
main: R7, `ReadAllowingEmpty` (3.1, 3.2) and A7–A9.
