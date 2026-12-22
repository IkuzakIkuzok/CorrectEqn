# Fix the conversion conditions of an editor session (issue #18)

- Status: Approved (revised 2026-12-22 after the manual checks: `EditorMacroNotWritable` wording, approved by the human)
- Task ID: 20261222-editor-session-conditions
- Branch: agents/editor-session-conditions

---

## 1. Objective

Today the LaTeX editor reads its conditions in different ways at different times:

- When it opens on an existing equation, it writes the equation without the user's macros (`macros.tex`). It uses
  the equation's own type (display or inline) as the mode.
- The live check uses the macros and paragraph coverage read when the editor opened.
- The insertion reads `macros.tex` again and computes the paragraph coverage again.

As a result, an equation can be opened, left unedited and replaced, and still come out different. This happens when
`macros.tex` redefines a command the equation uses (`\renewcommand{\vec}[1]{\mathbf{#1}}`), and when the equation's
type differs from its paragraph's coverage (an inline `\lim` between spaces gets its limits moved below). Issue #18
has the details.

This task makes one rule hold: **within one editor session, the conversion conditions are fixed**. The conditions are
the macro definitions and the default mode (whether the selection covers whole paragraphs). They are read once when
the editor opens, and the opening check, the live check and the insertion all use them. Explicit delimiters in the
text decide the mode as they do today.

Success means two things:
- An existing equation opens only if its text, inserted unchanged under the session's conditions, gives the same
  equation back.
- Nothing typed in a session is ever converted under conditions other than those it was checked with.

## 2. Requirements

- **R1 (the conditions are read once):** When the editor opens (new or existing equation), the macro file is read
  once, with the same rules and error messages as a conversion.
  - If the file cannot be used (an error in it, or unreadable), the add-in shows that error and the editor does not
    open.
  - Otherwise the session's conditions are:
    - the macros read;
    - whether the selection covers whole paragraphs, computed once on the selection the editor works on (the
      equation, for an existing equation).
- **R2 (one set of conditions per session):** The opening check, the live check and the insertion all use the
  session's conditions.
  - A change saved to `macros.tex` while the editor is open is used from the next time the editor opens.
  - The insertion never reads the macro file, so it never shows the macro file's errors (`MacroErrorAtLine`,
    `MacroCannotRead`).
  - Errors that come from the text and the macros together are still reported at the insertion and by the live
    check, as today. Examples: a missing argument of a user macro, and an unsupported command in a macro's
    expansion.
- **R3 (default mode):** The coverage only decides the default mode: display when it covers whole paragraphs, inline
  otherwise. As today, explicit delimiters (`$…$`, `\(…\)`, `$$…$$`, `\[…\]`) and the display environments decide
  the mode when present. A display delimiter or environment where the coverage is false is the same error as today
  (`DisplayRequiresWholeParagraph`).
- **R4 (opening an existing equation):** The equation is written as LaTeX in the session's default mode, and the
  writer's check converts the text back with the session's macros. If that check fails, the editor does not open:
  - If the equation can be written without macros (with `LatexMacros.Empty`, in the same mode), the add-in shows the
    new message `EditorMacroNotWritable`. It names no construct: with macros that depend on each other, the
    redefinition at fault cannot be told reliably. The construct of the failed check with macros goes to the debug
    log only.
  - Otherwise it shows `EditorNotWritable` with the construct of the attempt without macros, as today.
- **R5 (the live check always runs):** Every open editor has conditions, so the "check unavailable" status
  (`EditorCheckUnavailable`) no longer exists.
- **R6 (documents):** The user guide and the development notes describe the rule (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

Core (`CorrectEqn.Core/Writing/OmmlLatexWriter.cs`):

```csharp
public static partial class OmmlLatexWriter
{
    // Unchanged behaviour: Write(oMath, mode, LatexMacros.Empty).
    public static string Write(XElement oMath, MathMode mode);

    // As Write(oMath, mode), but every check that converts written LaTeX back uses these macros
    // (OmmlConverter.Convert(new LatexInput(text, mode), macros)). Throws ArgumentNullException for a null macros.
    public static string Write(XElement oMath, MathMode mode, LatexMacros macros);
}
```

Add-in (all `internal`):

```csharp
// CorrectEqn/Conversion/EditorConditions.cs (new)
namespace CorrectEqn.Conversion;
// The conversion conditions of one LaTeX editor session, read once when the editor opens.
internal sealed class EditorConditions
{
    internal EditorConditions(bool coversWholeParagraphs, LatexMacros macros); // ArgumentNullException for null macros
    internal bool CoversWholeParagraphs { get; }
    internal LatexMacros Macros { get; }
    internal MathMode DefaultMode { get; } // Display when CoversWholeParagraphs, else Inline
}

// CorrectEqn/Commands/LatexEditorCommand.cs
private static string? ReadEquation(Word.OMath equation, EditorConditions conditions, out string? initialText);
// replaces ReadCheckInputs:
private static EditorConditions? ReadConditions(Word.Application application); // null when the macro file cannot be used (its error was shown)

// CorrectEqn/Conversion/LatexSelectionConverter.cs
internal static bool InsertFromEditor(Word.Application application, string text, bool replacing, EditorConditions conditions);

// CorrectEqn/Editor/EditorWindow.cs
internal EditorWindow(Word.Application application, EditorAppearance appearance, EditorConditions conditions, string? initialText);

// CorrectEqn/UI/UiStrings.cs
internal abstract string EditorMacroNotWritable { get; } // new
// EditorCheckUnavailable: removed (both languages)
```

### 3.2 Behavioral contract

**`LatexEditorCommand.Show`**, in this order:

1. `ConversionTarget.CheckEditorTarget`, unchanged. A refusal is shown and nothing else happens.
2. Inside the existing `try` whose `finally` restores the original selection when nothing was replaced:
   1. Select the equation's range, if there is an equation (as today).
   2. Call `ReadConditions`. A null result ends the command; the file's error was already shown.
   3. If there is an equation, call `ReadEquation(equation, conditions, out initialText)`. A refusal is shown with
      `Messages.ShowError` and ends the command.
   4. Load the appearance and show the window with the conditions.
- **Differences from today:**
  - `ReadEquation`'s refusals (multiple equations, tracked changes, comments, not writable) are shown after the
    equation is selected and after the macro file is read. A macro file error is therefore shown before those
    refusals.
  - The original selection is restored as today.
- An exception thrown while computing the coverage is not caught in `ReadConditions`. It reaches `Show`'s handler:
  `Messages.Unexpected` is shown and the editor does not open.

**`ReadConditions`:**
- `MacroFile.TryLoad(out macros)`, the variant that shows errors, as the conversion uses. If it returns false, return
  null.
- Otherwise return `new EditorConditions(ConversionTarget.CoversWholeParagraphs(application.Selection.Range.Duplicate), macros)`.
- The macro file is read before the coverage, as in a conversion.

**`ReadEquation`:**
- The checks for multiple equations, tracked changes and comments are unchanged and come first. They still use the
  equation's own type where they do today, for example the `m:oMathPara` check of a display equation.
- Writing:
  - Write with `OmmlLatexWriter.Write(math, conditions.DefaultMode, conditions.Macros)`. The mode is no longer taken
    from `equation.Type`.
  - On `OmmlNotWritableException` from that call, try `OmmlLatexWriter.Write(math, conditions.DefaultMode)`:
    - if this succeeds, write `Refused: not writable with the macro file's definitions (<construct of the first
      exception>)` to the debug log (`DebugLog.Write`) and return `EditorMacroNotWritable` as it is (no
      `string.Format`);
    - if it throws, return `string.Format(EditorNotWritable, <construct of the second exception>)`.
  - When `conditions.Macros` is `LatexMacros.Empty`, the second attempt may be skipped and the first exception's
    construct used with `EditorNotWritable`. The result is the same.
- Example: an inline ` $\lim_{n\to\infty}a_n$ ` between spaces has coverage true, so it is written as
  `\lim\nolimits_{n\to\infty}a_{n}` and the unedited replacement keeps it (WORD-BEHAVIOR.md, "Replacing
  ` $\lim_{n\to\infty}a_n$ `").

**`InsertFromEditor` → `ConvertOrPaste(…, conditions)`:**
- For the editor origin with conditions, the paste target check `ConversionTarget.CheckInsertionTarget` runs as
  today.
- `MacroFile.TryLoad` is not called; `conditions.Macros` is used.
- The coverage passed to `EquationSource.Read` is `() => conditions.CoversWholeParagraphs`, not computed again.
- Everything else (references, labels, display handling with `IsDisplay(paragraph)`, the shape-anchor check,
  messages) is unchanged.
- `Convert`, `Paste` and `PasteClipboard` are unchanged: they still read the macro file and compute the coverage on
  every call.

**`EditorWindow`:**
- The live check uses `EquationSource.Read(text, () => conditions.CoversWholeParagraphs, conditions.Macros)`. Its
  rules (timer, IME, revision) are unchanged.
- The `checkInputs is null` paths are removed:
  - the live check always runs;
  - when the editor.json notice ends, the status line becomes empty.
- `Insert` passes the conditions to `InsertFromEditor`.

**`EditorConditions`:** immutable. A null `macros` throws `ArgumentNullException`.

**New string:**

| Member | JA | EN |
|---|---|---|
| `EditorMacroNotWritable` | 「マクロの再定義により、この数式を LaTeX から元の数式に戻せないため、編集できません。macros.tex の定義を確認してください。」 | "This equation cannot be edited: with the macros redefined in macros.tex, its LaTeX does not give back the original equation. Check the definitions in macros.tex." |

- Exceptions: `OmmlLatexWriter.Write(…, null)` and `new EditorConditions(…, null)` throw `ArgumentNullException`.
- Thread safety: `EditorConditions` is immutable. `LatexMacros` is already used from the live check's worker thread.

### 3.3 Structure

- **New file:** `CorrectEqn/Conversion/EditorConditions.cs`, added to `CorrectEqn.csproj` as a one-line
  `<Compile Include=…/>` next to the other `Conversion\` items. The file keeps its format: no newline is added at the
  end.
- **`tools/word-checks/Test-EditorComments.ps1`:**
  - Pass an `EditorConditions` to `ReadEquation` and `InsertFromEditor`, built through reflection:
    - coverage: `ConversionTarget.CoversWholeParagraphs` on the selected equation;
    - macros: `LatexMacros.Empty`.
  - Its expectations stay the same.
- **New Word check:** `tools/word-checks/Test-EditorConditions.ps1`, in the style of `Test-EditorComments.ps1`:
  - hidden Word through the harness, add-in methods by reflection;
  - one block per case, `FAIL` lines, a closing count line, exit code 1 on failure, a `-Case` parameter.
  - It is fully separate from the user's macros:
    - it never reads or writes `macros.tex`;
    - it builds `EditorConditions` itself, with `LatexMacros.Parse(<text>)`;
    - it makes every equation, both the cases' equations and the ones they are compared with, through
      `InsertFromEditor` with conditions the case gives;
    - it calls no harness conversion or paste (`Invoke-Conversion`, `Invoke-Paste`, `HarnessAutomation.Convert` or
      `Paste`), and nothing else that reads `macros.tex`.
    With the new insertion path (3.2), a redefinition in the user's `macros.tex` cannot change any of its results.
  - Add it to the list in `docs/DEVELOPMENT.md` "Story conversion checks", after `Test-EditorComments.ps1`.
    Add a file-table row after `Test-EditorComments.ps1`'s: `| \`tools/word-checks/Test-EditorConditions.ps1\` |
    Checks that a LaTeX editor session opens, checks and inserts with the conditions read when it opened (see Story
    conversion checks) |`.
- **`docs/DEVELOPMENT.md` "Project layout" file table:** add, after the `CorrectEqn/Conversion/LatexErrorText.cs`
  row: `| \`CorrectEqn/Conversion/EditorConditions.cs\` | The conversion conditions of one LaTeX editor session (macros and
  paragraph coverage) |`.
- **`docs/DEVELOPMENT.md` "Design rules":** add this bullet after the RichEdit bullet:
  > - A LaTeX editor session reads its conversion conditions once, when the editor opens: the macros and whether the
  >   selection covers whole paragraphs (`EditorConditions`). Opening an existing equation (`ReadEquation`), the live
  >   check and the insertion all use them; nothing in a session reads `macros.tex` or the coverage again. Explicit
  >   delimiters still decide the mode.
- **`docs/USAGE.md`, `docs/USAGE.ja.md`** (wording may be polished within the meaning):
  - In **Macros / マクロ**, after the paragraph that ends "…so they do not depend on the file." / 「…文書は定義ファイルに
    依存しません。」, add a paragraph:
    - EN: "The LaTeX editor reads the file when it opens and uses those definitions until it closes, for the check
      while typing and for inserting. Definitions saved while the editor is open apply from the next time it opens."
    - JA: 「LaTeX エディタは開いたときに定義ファイルを読み込み、閉じるまでその定義を入力中の確認と挿入に使います。エディタを開いて
      いる間に保存した定義は、次にエディタを開いたときから使われます。」
  - Change the error sentence:
    - EN: "If the file has an error, nothing is converted and the LaTeX editor does not open until it is fixed; the
      message shows the line and the place."
    - JA: 「定義ファイルに誤りがあると、直すまで変換できず、LaTeX エディタも開きません。エラーメッセージに行番号と誤りの場所が
      表示されます。」
  - In **Editing an existing equation / 既存の数式の編集**, after the sentence that lists the equations that cannot
    be edited, add:
    - EN: "When the macro file redefines a command, an equation that those definitions would not give back from its
      LaTeX cannot be edited this way either."
    - JA: 「マクロ定義ファイルで既存のコマンドを再定義している場合、その定義では LaTeX から同じ数式に戻らない数式も、この方法では
      編集できません。」

## 4. Constraints

- **Compatibility:**
  - The add-in's internal signatures change as in 3.1.
  - Core keeps `Write(XElement, MathMode)` with its behaviour.
  - No persisted format changes.
- **Dependencies:** none added.
- **Do not modify:**
  - `OmmlConverter`, `EquationSource`, `LatexInputReader`, `MacroFile`, `ConversionTarget`;
  - the conversion and paste paths (`Convert`, `Paste`, `PasteClipboard`);
  - generated files (`ThisAddIn.Designer.*`, `Properties/*`) and the signing settings in `CorrectEqn.csproj`.
- **Conventions:**
  - Follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
  - `CorrectEqn.csproj` is a legacy VSTO project: one-line items, no final newline.
- **Design rules** (from docs/DEVELOPMENT.md):
  - `CorrectEqn.Core` must not reference Office or VSTO. The writer change uses `LatexMacros` only.
  - All LaTeX knowledge lives in Core. The add-in only chooses the conditions and passes them on.
  - User-facing strings live in the add-in's string table, in Japanese and English.
  - Code and comments are in English.
  - In the user documents:
    - describe the current behaviour, without "now" or 「従来どおり」;
    - one feature per paragraph;
    - review the other language for the same meaning.
- **Existing tests whose expectations change:**
  - The full Core test suite passes unchanged against a prototype of the Core change (the `Write` overload with
    macros; run on 2026-12-22: 4297 passed).
  - `Test-EditorComments.ps1` changes only in how it calls `ReadEquation` and `InsertFromEditor` (3.3); its expected
    results stay the same.
  - No other check calls these methods (grep of `tools/`).

## 5. Non-goals

- The refusal of a display equation that holds a shape's anchor (Word makes it inline; the replacement is refused
  with the shape-anchor message). It is unchanged.
- Giving the editor's initial text explicit delimiters (`$…$`) when the equation's type and the coverage differ.
- Re-reading the macro file on request, or watching it for changes.
- Any change to the conversion and paste commands' reading of the macro file.
- Refactoring `LatexEditorCommand`, `LatexSelectionConverter` or `EditorWindow` beyond what 3.2 needs.
- Moving `Test-EditorComments.ps1`'s setup away from the harness's conversion (it changes only its calls, 3.3).

## 6. Implementation freedom

- How `ConvertOrPaste` receives the conditions (an optional parameter, an overload, a small private helper).
- Debug log lines (for example "Refused: macro file not usable" at opening).
- The name of private helpers; how the Core tests are grouped.

## 7. Acceptance criteria

The expected values come from these runs:
- Core probes on the Release Core at f9f15bb, with a prototype of the `Write` overload:
  - `probes/writer-with-macros.ps1` (`result-writer-with-macros.txt`);
  - `probes/mode-mismatch-core.ps1` (`result-mode-mismatch-core.txt`).
- Word probes in hidden Word with the add-in at f9f15bb built with test automation:
  - `probes/mode-agreement.ps1`;
  - `probes/baseline-omml.ps1`;
  - `probes/baseline-messages.ps1`;
  - `probes/replace-types.ps1`.

In every case below, `\vec`-macros means `\renewcommand{\vec}[1]{\mathbf{#1}}`.

### Core tests (Automated, `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs`)

The OMML of each case is the converter's (`OmmlConverter.Convert(new LatexInput(source, mode))`, no macros); each
expected value is the result of `Write(math, mode, LatexMacros.Parse(macros))`.

| ID | Mode, macros, source | Expected | Req. |
|----|----------------------|----------|------|
| C1 | Inline, `\vec`-macros, `\vec{a}+b` | `OmmlNotWritableException`, `Construct` `m:acc` | R4 |
| C2 | Display, `\vec`-macros, `\vec{a}+b` | `OmmlNotWritableException`, `m:acc` | R4 |
| C3 | Inline, `\renewcommand{\alpha}{\nosuchcommand}`, `a+\alpha` | `OmmlNotWritableException`, `\nosuchcommand` | R4 |
| C4 | Inline, `\renewcommand{\frac}[3]{#1#2#3}`, `\frac{a}{b}` | `OmmlNotWritableException`, `\frac` | R4 |
| C5 | Inline, `\renewcommand{\leq}{<}`, `a\le b` | `OmmlNotWritableException`, `m:t` | R4 |
| C6 | Display, `\renewcommand{\sum}{\prod}`, `\sum_{i}x_{i}` | `OmmlNotWritableException`, `m:chr` | R4 |
| C7 | Inline, `\vec`-macros, `a+b` | `a+b` | R4 |
| C8 | Inline, `\newcommand{\R}{\mathbb{R}}`, `x\in\mathbb{R}` | `x\in\mathbb{R}` | R4 |
| C9 | Each of C1–C6 with `LatexMacros.Empty` | The text `Write(math, mode)` returns (C1, C2: `\vec{a}+b`; C3: `a+\alpha`; C4: `\frac{a}{b}`; C5: `a\leq b`; C6: `\sum_{i}x_{i}`) | 3.1 |
| C10 | `Write(math, Inline, null)` | `ArgumentNullException` | 3.2 |
| C11 | OMML converted Inline from `\lim_{n\to\infty}a_n`, written with `Write(math, Display, LatexMacros.Empty)` | `\lim\nolimits_{n\to\infty}a_{n}` | R4 |

### Word check (Automated, `tools/word-checks/Test-EditorConditions.ps1`, run by Claude)

- **Common terms:**
  - "Conditions (c, M)" is `new EditorConditions(c, LatexMacros.Parse(M))`, built by reflection; `M` = "" means
    `LatexMacros.Empty`.
  - "Covers" is `ConversionTarget.CoversWholeParagraphs` of the selection's range after selecting the equation.
  - "Replace unedited" is: select the equation's range, call `InsertFromEditor(application, <ReadEquation's text>,
    true, <the same conditions>)`, wait for the dialog watcher's sweep, and take the messages.
  - "math(x)" is the first `m:oMath` of `x.Range.WordOpenXML`, and "equal" is `XNode.DeepEquals`.
  - "Insert `t` at p with (c, M)" is: select the collapsed range at position p, call
    `InsertFromEditor(application, t, false, <conditions (c, M)>)`, wait for the sweep, and take the messages.
    Every setup insertion must return true with no messages; otherwise the case fails as a setup error.
  - "Insert-math(t)" is math of the only equation after inserting `t` at 0 with (true, "") in a new document
    `` / `end`.
  - Setup: an equation made by inserting at a caret has the same type, `m:oMathPara` and replacement result as one
    made by converting the same text (`probes/replace-types.ps1`, `result-replace-types.txt`).
  - Messages are compared on their first line, after the watcher's `CorrectEqn: ` prefix.
  - Every case closes its documents without saving.
- **Expected values to the left of each →** were seen in the probes named above.

| ID | Setup | Expected | Req. |
|----|-------|----------|------|
| W1 | `see  here` / `end`; insert `$\vec{a}+b$` at 4 with (false, ""); conditions (covers, `\vec`-macros) | `ReadEquation` returns "This equation cannot be edited: with the macros redefined in macros.tex, its LaTeX does not give back the original equation. Check the definitions in macros.tex." | R4 |
| W2 | As W1's document; conditions (covers, "") | `ReadEquation` returns null, text `\vec{a}+b` | R4 |
| W3 | As W1's document, then `Bookmarks.Add` on the equation's `b` (the math italic b, U+1D44F); conditions (covers, `\vec`-macros) | `ReadEquation` returns "This equation cannot be written as LaTeX (w:bookmarkStart)." | R4 |
| W4a | `see  here` / `end`; insert `$\lim_{n\to\infty}a_n$` at 4 with (false, ""); conditions (covers, ""); replace unedited | Before: `OMath.Type` 1, paragraph 1's `WordOpenXML` without `m:oMathPara`. `ReadEquation` returns null, text `\lim_{n\to\infty}a_{n}`; `InsertFromEditor` true, no messages. After: `OMath.Type` 1, no `m:oMathPara`, the document's text (`Content.Text`) equals the text before, math equals math before | R3, R4 |
| W4b | `` / `end`; insert `$$\lim_{n\to\infty}a_n$$` at 0 with (true, ""); conditions (covers, ""); replace unedited | Before: `OMath.Type` 0, paragraph 1 with `m:oMathPara`. `ReadEquation` returns null, text `\lim_{n\to\infty}a_{n}`; `InsertFromEditor` true, no messages. After: `OMath.Type` 0, `m:oMathPara` present, text and math equal before | R3, R4 |
| W4c | `  ` / `end` (two spaces); insert `$\lim_{n\to\infty}a_n$` at 1 with (false, ""); conditions (covers, ""; covers is true here); replace unedited | Before: `OMath.Type` 1, no `m:oMathPara`. `ReadEquation` returns null, text `\lim\nolimits_{n\to\infty}a_{n}`; `InsertFromEditor` true, no messages. After: `OMath.Type` 1, no `m:oMathPara`, text and math equal before. (Today: text `\lim_{n\to\infty}a_{n}`; type and `m:oMathPara` kept but math changed, `result-replace-types.txt`) | R3, R4 |
| W5 | New document `` / `end`, caret in paragraph 1; conditions (true, `\vec`-macros); `InsertFromEditor(application, "\vec{a}", false, conditions)` | True, no messages; math equals Insert-math(`\mathbf{a}`) and differs from Insert-math(`\vec{a}`) | R2 |
| W6 | New document `` / `end`, caret in paragraph 1 (covers true there); conditions (false, ""); `InsertFromEditor(application, "\lim_{n\to\infty}a_n", false, conditions)` | True, no messages; math equals Insert-math(`$\lim_{n\to\infty}a_n$`) and differs from Insert-math(`$$\lim_{n\to\infty}a_n$$`) | R2, R3 |
| W7 | New document `` / `end`, caret in paragraph 1; conditions (true, ""); `InsertFromEditor(application, "$\lim_{n\to\infty}a_n$", false, conditions)` | True, no messages; math equals Insert-math(`$\lim_{n\to\infty}a_n$`) and differs from Insert-math(`$$\lim_{n\to\infty}a_n$$`) | R3 |
| W8 | `see  here` / `end`, caret at 4 (between the spaces); conditions (false, ""); `InsertFromEditor(application, "$$a$$", false, conditions)` | False; first message "To insert a display equation, place the cursor in an empty paragraph or select the whole paragraph before opening the editor."; no equation in the document | R3 |
| W9 | `see  here` / `end`, caret at 4; conditions (false, `\renewcommand{\frac}[3]{#1#2#3}`); `InsertFromEditor(application, "\frac{a}{b}", false, conditions)` | False; first message "Missing argument: \frac"; no equation in the document | R2 |

### Manual cases (Word)

**Common start:**
1. Close every Word window.
2. If `%APPDATA%\CorrectEqn\macros.tex.keep` exists, stop: do not run the case, change no file, and report that the
   file exists.
3. If `%APPDATA%\CorrectEqn\macros.tex` exists, rename it to `macros.tex.keep` and note that this case did so.
4. Make `%APPDATA%\CorrectEqn\macros.tex` as the row says:
   - "no file" means leave it absent;
   - otherwise open Notepad, paste the row's text exactly, save it as `%APPDATA%\CorrectEqn\macros.tex` with the
     encoding "UTF-8", and leave Notepad open.
5. Start Word and open a new blank document.

**Words used in the rows:**
- "Open the editor" means: press **挿入 → LaTeX → LaTeX エディタ** in Word's ribbon.
- "Type" means pressing the keys in the editor's text box without clicking anywhere first; the text box has the keys
  when the editor opens, with the input mode off.

**Common end** (after every row, whatever its result):
1. If the editor is open, press **Esc** in it and, when asked, **はい**.
2. Close Word and choose **保存しない** for the document.
3. Close Notepad without saving.
4. Delete `%APPDATA%\CorrectEqn\macros.tex` if it exists.
5. Only if this case's common start renamed the file, rename `macros.tex.keep` back to `macros.tex`.

| ID | Condition / steps | Expected result | Req. | Verification |
|----|-------------------|-----------------|------|--------------|
| M1 | File text `\newcommand{\x}`. Open the editor | A message box whose first line is 「マクロ定義ファイルの 1 行目に誤りがあります。」 appears. After its **OK**, no LaTeX editor window is open, and Word's document is unchanged (empty) | R1 | Manual |
| M2 | File text `\renewcommand{\vec}[1]{\mathbf{#1}}`. Open the editor. Click Notepad's window, select all its text (**Ctrl+A**), press **Delete**, save (**Ctrl+S**). Click inside the editor's text box, type `\vec{a}` and press **Ctrl+Enter**. Then, without clicking in the document, open the editor again, type `\vec{a}` and press **Ctrl+Enter** | After the first **Ctrl+Enter**: the editor closes and the document holds one equation, a bold upright a with no arrow above it. After the second: the editor closes and the document holds two equations, the first unchanged and the second an italic a with an arrow above it | R2 | Manual |
| M3 | No file. Open the editor, type `\vec{a}+b`, press **Ctrl+Enter**. In Notepad (start it from the Start menu), paste `\renewcommand{\vec}[1]{\mathbf{#1}}`, save it as `%APPDATA%\CorrectEqn\macros.tex` with the encoding "UTF-8". In Word, click inside the inserted equation and open the editor | A message box shows 「マクロの再定義により、この数式を LaTeX から元の数式に戻せないため、編集できません。macros.tex の定義を確認してください。」 (no construct name such as `m:acc`). After its **OK**, no LaTeX editor window is open, and the equation still shows an arrow over a | R4 | Manual |

Review cases (Claude):

| ID | Check | Req. |
|----|-------|------|
| A1 | `docs/USAGE.md`, `docs/USAGE.ja.md` and `docs/DEVELOPMENT.md` match 3.3 in meaning, and each language reads on its own | R6 |
| A2 | Code: `Show`'s order as in 3.2; `EditorMacroNotWritable` is returned without `string.Format` and the construct is written with `DebugLog.Write`; no `MacroFile` call and no coverage computation remain on the editor's insertion path; `EditorCheckUnavailable` and every `checkInputs is null` path are gone; `Convert` / `Paste` are unchanged | R1, R2, R5 |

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
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorConditions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorComments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PasteLatex.ps1 -Configuration Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex cannot run MSBuild or Word; Claude runs those, with Word closed.
- The human checks M1–M3 in Word on the final normal Release build.

## 9. Open questions

-
