# Show conversion errors in the LaTeX Editor while typing

- Status: Draft  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-editor-live-check
- Branch: agents/editor-live-check

---

## 1. Objective

In the LaTeX Editor, a mistake is found only when Ctrl+Enter shows an error message. The editor checks the text
while it is typed, with the same conversion rules as the insertion, and shows the first error and its line and
character in a line under the text box. Success: the line shows the error that Ctrl+Enter would show for the
LaTeX itself, and is blank when the LaTeX converts.

## 2. Requirements

- R1: About 300 ms after the last change to the text, the editor checks it and shows the result in a status line
  between the text box and the buttons (3.2).
- R2: The check gives the same outcome as an insertion at the same place for everything decided by the LaTeX and the
  macro file: the math delimiters and the inline/display rule (with the place's "covers whole paragraphs" value),
  the conversion, and the approximation offer. It does not check what depends on the document (3.2, "Not checked").
- R3: The line and character of an error are those of the editor's text as typed (before delimiters and leading
  white space are removed).
- R4: Ctrl+Enter, the Insert button, closing, and every message shown by an insertion are unchanged.
- R5: Both READMEs describe the status line.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

New public types in `CorrectEqn.Core` (file `CorrectEqn.Core/LatexCheck.cs`):

```csharp
public enum LatexCheckOutcome { Converts, Approximates, Fails }

public sealed class LatexCheckResult
{
    public LatexCheckOutcome Outcome { get; }
    // Converts: null. Approximates: the exact conversion's error. Fails: the error an insertion would show.
    public LatexConversionException? Error { get; }
    // Error's position mapped into the checked text, clamped to 0..text.Length; 0 when Error is null.
    public int Position { get; }
}

public static class LatexCheck
{
    // Checks text as the editor's insertion would read it.
    public static LatexCheckResult Check(string text, bool coversWholeParagraphs, LatexMacros macros);
    // 1-based line and character (UTF-16 code units) of position; a line ends at '\n'.
    public static (int Line, int Column) LineAndColumn(string text, int position);
}
```

Internal additions are free (6), e.g. the body's start offset recorded by `LatexInputReader.Read`. Public members of
existing types do not change.

### 3.2 Behavioral contract

**`LatexCheck.Check`**, in this order (it mirrors `LatexSelectionConverter.ConvertOrPaste` and `ReadEquation`):

1. If `EquationReference.TryRead(text)` is not null: `Converts` (a reference's label is checked against the document
   at insertion only).
2. Normalise as the insertion does: `'\r'` and `'\v'` become `'\n'`, `'\t'` becomes `' '` (lengths are kept, so
   positions stay valid for `text`).
3. `LatexInputReader.Read(normalised, coversWholeParagraphs)`. A `LatexConversionException` from it (`Empty`,
   `DisplayRequiresWholeParagraph`) gives `Fails` with that error; its position is already in `text`.
4. `OmmlConverter.Convert(input, macros)`: success gives `Converts`.
5. On a `LatexConversionException` whose `Kind` is not `NestingLimit`: `OmmlConverter.ConvertApproximately(input,
   macros)`.
   - If it throws a `LatexConversionException`: `Fails` with that exception (the one the insertion shows).
   - If it returns no approximations: `Fails` with the exception of step 4.
   - Otherwise: `Approximates` with the exception of step 4.
   A `NestingLimit` error gives `Fails` with it, without step 5.
6. A converter error's position is relative to `input.Body`; `Position` adds the body's start in `text` (leading
   white space plus the opening delimiter). Then it is clamped to `0..text.Length`.

- Exceptions: `ArgumentNullException` for a null `text` or `macros`. Exceptions other than
  `LatexConversionException` from the reader or the converter propagate.
- `LineAndColumn`: `Line` = 1 + the number of `'\n'` in `text[0..position)`; `Column` = `position` − (the index after
  the last `'\n'` before `position`, or 0) + 1. A `'\r'` before a `'\n'` counts as a character of its line.
  `ArgumentNullException` for null `text`; `ArgumentOutOfRangeException` for `position` outside `0..text.Length`.
- Thread safety: pure static functions.

**The editor** (`CorrectEqn/LatexEditorCommand.cs`, `EditorWindow`):

- **Status line.** A `Label` docked between the text box and the button row, one line high in the window's font,
  `AutoEllipsis = true` (a cut text shows in full as a tooltip), default colours. It is visible at the window's
  minimum size (the minimum height grows by its height).
- **When it checks.** Every change of the text box's text restarts a `System.Windows.Forms.Timer` of 300 ms; on its
  tick the timer stops and the text is checked once. The status keeps its previous text until then. The timer is
  disposed with the window.
- **What it shows.**
  - Text empty or white space only (`string.IsNullOrWhiteSpace`): blank, without calling `Check`.
  - `Converts`: blank.
  - `Fails`: `string.Format(UiStrings.Current.EditorErrorAt, line, column, message)`.
  - `Approximates`: `string.Format(UiStrings.Current.EditorApproximationAt, line, column, message)`.
  `line` and `column` come from `LatexCheck.LineAndColumn(text, result.Position)`. `message` is the message part of
  `LatexErrorText.Describe` for the error with `paste = true` (the text before the error context; factor it out so
  that `Describe`'s output does not change).
- **Strings** (`UiStrings`, both languages):
  - `EditorErrorAt`: 「{0} 行 {1} 文字目: {2}」 / "Line {0}, character {1}: {2}"
  - `EditorApproximationAt`: 「{0} 行 {1} 文字目: {2}（挿入時に置き換えを提案します）」 /
    "Line {0}, character {1}: {2} (a replacement is offered when inserting)"
  - `EditorCheckUnavailable`: 「マクロ定義ファイルを読み込めないため、入力中の確認は行いません。」 /
    "The macro file cannot be read, so the text is not checked while typing."
- **Inputs of the check.**
  - `coversWholeParagraphs`: `ConversionTarget.CoversWholeParagraphs(application.Selection.Range.Duplicate)`, read
    when the editor opens and again after an insertion attempt that leaves the editor open (then the text is checked
    again at once).
  - `macros`: the macro file read once when the editor opens, **without any message**. A missing file means no
    macros, as for insertion. If the file cannot be used (read error or a definition error), the status line shows
    `EditorCheckUnavailable` and no check runs while the editor is open. Insertion still reads the file and shows its
    messages as today. Changes to the file while the editor is open are used by insertion, not by the check.
    `MacroFile` gets a quiet variant of `TryLoad` sharing its reading code; `TryLoad`'s behaviour does not change.
- **Failures.** Any exception from a check or from reading `coversWholeParagraphs` is logged with
  `DebugLog.Exception` and leaves the status line blank; no message box.
- **Not checked** (insertion still checks them): undefined `\ref`/`\eqref` labels, labels already used in the
  document, display math in a paragraph with a shape anchor, automatic numbers outside the main text, and whether the
  place can take an equation at all (comments etc., checked when the editor opens).

### 3.3 Structure

- Core: `CorrectEqn.Core/LatexCheck.cs` (new), `LatexInputReader` (internal offset only).
- Add-in: `LatexEditorCommand.cs` (status line, timer, inputs), `LatexErrorText.cs` (message part factored out),
  `MacroFile.cs` (quiet variant), `UiStrings.cs` (three strings in both languages). A new add-in `.cs` file, if any,
  needs its `<Compile Include>` line in `CorrectEqn.csproj` (legacy format: one-line items, CRLF, no final newline).
- README changes, in the LaTeX Editor paragraph, as a new sentence right before the sentence about **Esc**:
  - `README.md`: "While you type, the line under the text shows the first conversion error and where it is (line and
    character); the document-dependent checks, such as undefined labels, are made when inserting."
  - `README.ja.md`: 「入力中は、テキストの下の行に最初の変換エラーとその位置（行と文字）が表示されます。未定義のラベルなど文書に関わる確認は、挿入するときに行います。」

## 4. Constraints

- Compatibility: net472; Core stays BCL-only. No new references or packages.
- Do not modify: the conversion and insertion code (`LatexSelectionConverter`, `ConversionTarget`, the converter),
  `BraceCompletion`, `WordDialog`, the close confirmation, generated files (`ThisAddIn.Designer.cs`,
  `ThisAddIn.Designer.xml`, `Properties/*`), signing settings, `docs/WORD-BEHAVIOR.md`, `.agents/`, `tools/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core; the add-in handles the window and messages.
  - User-facing strings live in the add-in's string table, in Japanese and English, not in Core.
  - The add-in writes nothing to the document except through the existing insertion code.
  - README wording rules: user-facing, each language complete on its own, the same functionality in both, current
    behaviour only; `ReadmeConsistencyTests` must stay green (the new sentence names no command).
  - Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
- Existing tests whose expectations change: none expected (Core gains new types only; the add-in has no unit tests).
  All Core and Update tests and the Word scripts pass unchanged.

## 5. Non-goals

- Moving the caret to the error, marking it in the text (colour, underline), or listing more than one error.
- Checks that depend on the document (3.2 "Not checked"), and rereading the macro file while the editor is open.
- Running the check on another thread, or a setting to turn it off.
- Any change to the messages shown by Ctrl+Enter.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the body's start offset reaches `LatexCheck` (an internal member of `LatexInput` or `LatexInputReader`).
- Private helpers and names in the editor, `LatexErrorText` and `MacroFile`; the label's exact height and padding.

## 7. Acceptance criteria

Automated cases go in `CorrectEqn.Core.Tests/LatexCheckTests.cs`. Unless stated, `coversWholeParagraphs` is false and
`macros` is `LatexMacros.Empty`. `` `r`n `` is CR LF and `\t` a tab character. Each case checks `Outcome`,
`Error.Kind` and `Position` (and `Error` null for `Converts`).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `x^2` | `Converts` | R2 | Automated |
| A2 | `x^2^3` | `Fails`, `DoubleScript`, 3 | R2 | Automated |
| A3 | `  $x^2^3$` (two spaces) | `Fails`, `DoubleScript`, 6 | R3 | Automated |
| A4 | `\[ x^2^3 \]`, covers true | `Fails`, `DoubleScript`, 6 | R3 | Automated |
| A5 | `$$x$$` | `Fails`, `DisplayRequiresWholeParagraph`, 2 | R2 | Automated |
| A6 | `$$x$$`, covers true | `Converts` | R2 | Automated |
| A7 | `\begin{equation}x\end{equation}` | `Fails`, `DisplayRequiresWholeParagraph`, 0 | R2 | Automated |
| A8 | `\color{blah}{x}` | `Approximates`, `UnsupportedColor`, 0; `Error.Detail` `{blah}` | R2 | Automated |
| A9 | `\textcolor{blah}{x^2^3}` | `Fails`, `DoubleScript`, 20 (the approximation's error) | R2 | Automated |
| A10 | `\hspace{1cm}x` | `Fails`, `UnsupportedCommand`, 0 | R2 | Automated |
| A11 | `a` `` `r`n `` `}` | `Fails`, `UnbalancedGroup`, 3 | R3 | Automated |
| A12 | `x` `\t` `^2^3` | `Fails`, `DoubleScript`, 4 | R3 | Automated |
| A13 | `\ref{eq:a}` | `Converts` | R2 | Automated |
| A14 | `$ $` | `Fails`, `Empty`, 1 | R2 | Automated |
| A15 | `\two{a}` with macros `LatexMacros.Parse(@"\newcommand{\two}[1]{#1^}")` | `Fails`, `MissingArgument`, 0 | R2 | Automated |
| A16 | `\frac{` repeated 124 times, `x`, `}{2}` repeated 124 times (one level beyond the deepest inline input `NestingLimitTests` accepts) | `Fails`, `NestingLimit` | R2 | Automated |
| A17 | `Check(null, …)`, `Check("x", false, null)` | `ArgumentNullException` | 3.2 | Automated |
| A18 | `LineAndColumn`: (`ab`, 0) → (1,1); (`ab`, 2) → (1,3); (`a` `` `r`n `` `bc`, 1) → (1,2); (`a` `` `r`n `` `bc`, 3) → (2,1); (`a` `` `r`n `` `bc`, 5) → (2,3) | As listed | R3 | Automated |
| A19 | `LineAndColumn(null, 0)`; (`ab`, -1); (`ab`, 3) | `ArgumentNullException`; `ArgumentOutOfRangeException` twice | 3.2 | Automated |
| A20 | Section 8 and `ReadmeConsistencyTests` | Pass | R4, R5 | Automated |

Manual cases. Each starts the same way: close every Word window, start Word, open a new blank document, press
**Insert → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first. "The status
line" is the line between the text box and the buttons. "Wait" means waiting one second without pressing anything.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A21 | Wait without typing | The status line is blank | R1 | Manual |
| A22 | Type `x^2^3`, wait | The status line reads 「1 行 4 文字目: 上付き・下付きが二重になっています。{} で囲んでください。」 | R1, R2 | Manual |
| A23 | Type `x^2^3`, wait, press Backspace twice, wait | The text is `x^2` and the status line is blank | R1 | Manual |
| A24 | Type `a`, Enter, `}`, wait | The status line reads 「2 行 1 文字目: 括弧（{ } / \begin…\end / \left…\right）の対応が取れていません。」 | R3 | Manual |
| A25 | Type `\color{blah}{x}` (the keys `\`, `c`, `o`, `l`, `o`, `r`, `{`, `b`, `l`, `a`, `h`, `}`, `{`, `x`, `}`), wait | The text is `\color{blah}{x}` and the status line reads 「1 行 1 文字目: 対応していない色の指定です: {blah}（挿入時に置き換えを提案します）」 | R2 | Manual |
| A26 | Type `$$x$$`, wait | The status line is blank (the caret is in an empty paragraph) | R2 | Manual |
| A27 | Before pressing **Insert → LaTeX → LaTeX エディタ**, click the document, set the input mode to 「A」 and type `see `. Then open the editor, type `$$x$$`, wait | The status line reads 「1 行 3 文字目: 別行立て数式は、空の段落にカーソルを置くか段落全体を選択してから貼り付けてください。」 | R2 | Manual |
| A28 | Type `\ref{eq:a}`, wait | The status line is blank | R2 | Manual |
| A29 | Type `x^2^3`, wait, press Ctrl+Enter | The same error message as without this change appears (「上付き・下付きが二重になっています。…」 with the context line) and the editor stays open | R4 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
# Word closed (the scripts start their own hidden Word); one powershell process per script:
powershell -ExecutionPolicy Bypass -File tools/Test-PasteLatex.ps1 -Configuration Release
```

Also the Debug build check (`-p:Configuration=Debug`, then `tools/Test-DebugLog.ps1 -Configuration Debug`), then the
Release build again. The `MSBuild` commands and the Word script are run by Claude. A21–A29 are checked by the human
with the Release build registered (restart Word after the build).

## 9. Open questions

- None.
