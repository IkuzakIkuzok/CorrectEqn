# Show conversion errors in the LaTeX Editor while typing

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-editor-live-check
- Branch: agents/editor-live-check

---

## 1. Objective

In the LaTeX Editor, a mistake is found only when Ctrl+Enter shows an error message. The editor checks the text
while it is typed and shows the first error and its line and character in a line under the text box. The check and
the insertion read the LaTeX through one Core function, so their rules cannot drift apart; the check runs off the UI
thread, so typing stays responsive however long the text is; and it calls Word only once, when the editor opens.

## 2. Requirements

- R1: About 300 ms after the last change to the text, the editor checks it and shows the result in a status line
  between the text box and the buttons (3.2).
- R2: One Core function, `EquationSource.Read`, decides how a text is read: reference or equation, math delimiters
  and the inline/display rule, conversion, and the approximation offer. Both the insertion (`LatexSelectionConverter`)
  and the editor's check use it; neither keeps its own copy of these rules.
- R3: The insertion's behaviour is unchanged: the same results, the same messages (including their context lines),
  the same approximation question, for both **LaTeX → Equation** and **Paste LaTeX** / the editor.
- R4: The line and character of an error are those of the editor's text as typed (before delimiters and leading
  white space are removed).
- R5: The check runs on a thread-pool thread, touches neither Word nor the window there, and never blocks the UI
  thread waiting for it.
- R6: While the editor is open, the check makes no call to Word: the one Word-dependent input ("covers whole
  paragraphs") is read once when the editor opens, before the window is shown.
- R7: Both READMEs describe the status line.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

New public types in `CorrectEqn.Core` (file `CorrectEqn.Core/EquationSource.cs`):

```csharp
public enum EquationReadingKind { Reference, Equation, Approximable, Error }

public sealed class EquationReading
{
    public EquationReadingKind Kind { get; }
    public EquationReference? Reference { get; }        // Reference only
    public LatexInput? Input { get; }                   // Equation and Approximable; Error when the reader succeeded
    public XElement? Paragraph { get; }                 // Equation only: the converted paragraph
    public ApproximateConversion? Approximation { get; } // Approximable only (has at least one approximation)
    // Approximable: the exact conversion's error. Error: the error the insertion shows. Otherwise null.
    public LatexConversionException? Error { get; }
    // The string Error.Position refers to, which the insertion's message quotes: the normalised text for a reader
    // error, Input.Body for a converter error. Null when Error is null.
    public string? ErrorSource { get; }
    // Error.Position mapped into the text given to Read, clamped to 0..text.Length; 0 when Error is null.
    public int ErrorPosition { get; }
}

public static class EquationSource
{
    // Reads text as an insertion does. coversWholeParagraphs is called at most once, and only for a non-reference.
    public static EquationReading Read(string text, Func<bool> coversWholeParagraphs, LatexMacros macros);
    // 1-based line and character (UTF-16 code units) of position; a line ends at '\n'.
    public static (int Line, int Column) LineAndColumn(string text, int position);
}
```

Internal additions are free (6), e.g. the body's start offset recorded by `LatexInputReader.Read`. Public members of
existing types do not change.

### 3.2 Behavioral contract

**`EquationSource.Read`** moves the reading steps of `LatexSelectionConverter.ConvertOrPaste` and `ReadEquation`
into Core, in the same order:

1. `EquationReference.TryRead(text)` not null: `Reference` (`coversWholeParagraphs` is not called).
2. Normalise: `'\r'` and `'\v'` become `'\n'`, `'\t'` becomes `' '` (lengths are kept).
3. `LatexInputReader.Read(normalised, coversWholeParagraphs())`. Its `LatexConversionException` gives `Error` with
   `ErrorSource` = the normalised text; its position is already in `text`.
4. `OmmlConverter.Convert(input, macros)`: `Equation` with `Input` and `Paragraph`.
5. A `LatexConversionException` from step 4 whose `Kind` is not `NestingLimit`: `OmmlConverter.ConvertApproximately`.
   - It throws a `LatexConversionException`: `Error` with that exception.
   - It returns no approximations: `Error` with the exception of step 4.
   - Otherwise: `Approximable` with `Approximation` and the exception of step 4.
   A `NestingLimit` error gives `Error` with it, without the approximation.
   In step 5 `ErrorSource` is `input.Body`, and `ErrorPosition` adds the body's start in `text` (leading white space
   plus the opening delimiter).
- Exceptions: `ArgumentNullException` for a null argument. Any other exception (from `coversWholeParagraphs`, the
  reader or the converter) propagates.
- `LineAndColumn`: `Line` = 1 + the number of `'\n'` in `text[0..position)`; `Column` = `position` − (the index after
  the last `'\n'` before `position`, or 0) + 1; a `'\r'` counts as a character of its line. `ArgumentNullException`
  for null `text`; `ArgumentOutOfRangeException` for `position` outside `0..text.Length`.
- Thread safety: `Read` and `LineAndColumn` are safe to call from any thread at the same time (Core has no mutable
  shared state; `LatexMacros` is not changed after `Parse`); `Read` calls `coversWholeParagraphs` on the calling
  thread.

**The insertion** (`CorrectEqn/LatexSelectionConverter.cs`) calls `EquationSource.Read(context, () =>
ConversionTarget.CoversWholeParagraphs(range), macros)` where it now calls `EquationReference.TryRead` and
`ReadEquation`, and acts on the kind:

- `Reference`: the existing reference branch, with `reading.Reference`.
- `Equation`: `paragraph = reading.Paragraph`.
- `Approximable`: `LatexErrorText.ConfirmApproximation(reading.Approximation)`; Yes: `paragraph =
  reading.Approximation.Paragraph`; No: as `Error`.
- `Error`: as the `LatexConversionException` catch does now: `DebugLog.Exception`, the `Refused: <Kind>` log line,
  and `Messages.ShowError(LatexErrorText.Describe(reading.Error, reading.ErrorSource, paste))`; return false.
- Everything after the paragraph is known (display checks, labels, insertion, caret, records) is unchanged, and the
  existing `catch (LatexConversionException)` stays for errors raised later. The `ReadEquation` log lines
  (`ReadEquation: mode …`, `approximation offered true, accepted …`) are kept with the same text.

**The editor** (`CorrectEqn/LatexEditorCommand.cs`):

- **Inputs, read once.** `LatexEditorCommand.Show`, after `ConversionTarget.CheckInsertionTarget` passes and before
  the window is created, reads `covers = ConversionTarget.CoversWholeParagraphs(application.Selection.Range.Duplicate)`
  and the macro file **without any message** (a quiet variant of `MacroFile.TryLoad` sharing its reading code;
  `TryLoad`'s behaviour does not change; a missing file means no macros). Both are passed to the window. The check
  calls `EquationSource.Read(text, () => covers, macros)`. No Word object-model call is made for the check after
  this point, also not after an insertion attempt that leaves the editor open.
- **Unavailable check.** If reading `covers` throws, or the macro file cannot be used (read error or definition
  error), the exception is logged with `DebugLog.Exception`, the status line shows `EditorCheckUnavailable`, and no
  check runs while the editor is open. Insertion still reads the macro file and shows its messages as today.
- **Status line.** A `Label` docked between the text box and the button row, one line high in the window's font,
  `AutoEllipsis = true` (a cut text shows in full as a tooltip), default colours, blank at first. It is visible at
  the window's minimum size (the minimum height grows by its height).
- **Scheduling.** Every change of the text restarts a `System.Windows.Forms.Timer` of 300 ms. On its tick (UI
  thread) the timer stops and, if no check is running, a check starts on a thread-pool thread (`Task.Run`) with a
  snapshot of the text. At most one check runs at a time. When a check finishes, its result is passed back to the UI
  thread (`BeginInvoke`, skipped if the window is closed or disposed). There:
  - if the text has changed since the snapshot, the result is dropped and a check of the current text starts at once;
  - otherwise the status line shows the result.
  The status line keeps its previous text until a result is shown. The UI thread never waits for a check; closing
  the window does not wait either, and a later result is ignored. The timer is disposed with the window.
- **What it shows.**
  - Text empty or white space only (`string.IsNullOrWhiteSpace`): blank, without a check.
  - `Reference` or `Equation`: blank.
  - `Error`: `string.Format(UiStrings.Current.EditorErrorAt, line, column, message)`.
  - `Approximable`: `string.Format(UiStrings.Current.EditorApproximationAt, line, column, message)`.
  `line` and `column` come from `EquationSource.LineAndColumn(text, reading.ErrorPosition)`. `message` is the message
  part of `LatexErrorText.Describe` for `reading.Error` with `paste = true` (the text before its context line; factor
  it out so that `Describe`'s output does not change).
- **Failures.** An exception from a check is caught on the worker, passed back, logged with `DebugLog.Exception` on
  the UI thread, and leaves the status line blank; no message box. The worker thread calls nothing but
  `EquationSource.Read` (no `DebugLog`, no Word, no controls).
- **Strings** (`UiStrings`, both languages):
  - `EditorErrorAt`: 「{0} 行 {1} 文字目: {2}」 / "Line {0}, character {1}: {2}"
  - `EditorApproximationAt`: 「{0} 行 {1} 文字目: {2}（挿入時に置き換えを提案します）」 /
    "Line {0}, character {1}: {2} (a replacement is offered when inserting)"
  - `EditorCheckUnavailable`: 「入力中の確認は行えません。挿入するときに確認します。」 /
    "The text cannot be checked while typing; it is checked when inserting."
- **Not checked while typing** (insertion still checks them): undefined `\ref`/`\eqref` labels, labels already
  used in the document, display math in a paragraph with a shape anchor, automatic numbers outside the main text.

### 3.3 Structure

- Core: `CorrectEqn.Core/EquationSource.cs` (new), `LatexInputReader` (internal offset only).
- Add-in: `LatexSelectionConverter.cs` (reads through `EquationSource`; `ReadEquation` is removed or reduced to the
  approximation question), `LatexEditorCommand.cs` (inputs, status line, scheduling), `LatexErrorText.cs` (message
  part factored out), `MacroFile.cs` (quiet variant), `UiStrings.cs` (three strings in both languages). A new add-in
  `.cs` file, if any, needs its `<Compile Include>` line in `CorrectEqn.csproj` (legacy format: one-line items, CRLF,
  BOM, no final newline).
- README changes, in the LaTeX Editor paragraph, as a new sentence right before the sentence about **Esc**:
  - `README.md`: "While you type, the line under the text shows the first conversion error and where it is (line and
    character); the document-dependent checks, such as undefined labels, are made when inserting."
  - `README.ja.md`: 「入力中は、テキストの下の行に最初の変換エラーとその位置（行と文字）が表示されます。未定義のラベルなど文書に関わる確認は、挿入するときに行います。」

## 4. Constraints

- Compatibility: net472; Core stays BCL-only. No new references or packages.
- Do not modify: the converter, `LatexInputReader`'s public behaviour, `ConversionTarget`, `InsertionState`,
  `BraceCompletion`, `WordDialog`, the close confirmation, generated files (`ThisAddIn.Designer.cs`,
  `ThisAddIn.Designer.xml`, `Properties/*`), signing settings, `docs/WORD-BEHAVIOR.md`, `.agents/`, `tools/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core; the add-in handles the selection, insertion, undo, field update, and messages.
  - User-facing strings live in the add-in's string table, in Japanese and English, not in Core.
  - The add-in writes nothing to the document except through the existing insertion code.
  - Word's object model is used on Word's UI thread only.
  - README wording rules: user-facing, each language complete on its own, the same functionality in both, current
    behaviour only; `ReadmeConsistencyTests` must stay green (the new sentence names no command).
  - Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
- Existing tests whose expectations change: none expected. Core gains new types only; the insertion's messages are
  read by `Test-StoryConversions.ps1`, `Test-CaretShapeAnchors.ps1` and others and must stay identical. All Core and
  Update tests and all seven Word scripts pass unchanged.

## 5. Non-goals

- Moving the caret to the error, marking it in the text (colour, underline), or listing more than one error.
- Checks that depend on the document (3.2), rereading the macro file or "covers whole paragraphs" while the editor is
  open, cancelling a running check, a setting to turn the check off.
- Any change to the messages or questions of an insertion.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the body's start offset reaches `EquationSource` (an internal member of `LatexInput` or `LatexInputReader`).
- Private helpers and names in the editor, `LatexSelectionConverter`, `LatexErrorText` and `MacroFile`; the label's
  exact height and padding; how the "text changed" test is done (a counter or a comparison).

## 7. Acceptance criteria

Automated cases go in `CorrectEqn.Core.Tests/EquationSourceTests.cs`. Unless stated, `coversWholeParagraphs` returns
false and `macros` is `LatexMacros.Empty`. `` `r`n `` is CR LF and `\t` a tab character. Each case checks `Kind`,
`Error.Kind`, `ErrorPosition` and `ErrorSource` as listed (and `Error` null for `Reference` and `Equation`).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `x^2` | `Equation`; `Paragraph` equals `OmmlConverter.Convert(new LatexInput("x^2", Inline))` | R2 | Automated |
| A2 | `x^2^3` | `Error`, `DoubleScript`, 3, source `x^2^3` | R2 | Automated |
| A3 | `  $x^2^3$` (two spaces) | `Error`, `DoubleScript`, 6, source `x^2^3` | R4 | Automated |
| A4 | `\[ x^2^3 \]`, covers true | `Error`, `DoubleScript`, 6, source ` x^2^3 ` | R4 | Automated |
| A5 | `$$x$$` | `Error`, `DisplayRequiresWholeParagraph`, 2, source `$$x$$` | R2 | Automated |
| A6 | `$$x$$`, covers true | `Equation`, `Input.Mode` `Display` | R2 | Automated |
| A7 | `\begin{equation}x\end{equation}` | `Error`, `DisplayRequiresWholeParagraph`, 0 | R2 | Automated |
| A8 | `\color{blah}{x}` | `Approximable`, `UnsupportedColor`, 0, `Error.Detail` `{blah}`; `Approximation.Approximations` not empty | R2 | Automated |
| A9 | `\textcolor{blah}{x^2^3}` | `Error`, `DoubleScript`, 20 (the approximation's error) | R2 | Automated |
| A10 | `\hspace{1cm}x` | `Error`, `UnsupportedCommand`, 0 | R2 | Automated |
| A11 | `a` `` `r`n `` `}` | `Error`, `UnbalancedGroup`, 3 | R4 | Automated |
| A12 | `x` `\t` `^2^3` | `Error`, `DoubleScript`, 4, source `x ^2^3` | R4 | Automated |
| A13 | `\ref{eq:a}` with a `coversWholeParagraphs` that fails the test if called | `Reference`, `Reference.Label` `eq:a` | R2, R6 | Automated |
| A14 | `$ $` | `Error`, `Empty`, 1 | R2 | Automated |
| A15 | `\two{a}` with macros `LatexMacros.Parse(@"\newcommand{\two}[1]{#1^}")` | `Error`, `MissingArgument`, 0 | R2 | Automated |
| A16 | `\frac{` repeated 124 times, `x`, `}{2}` repeated 124 times (one level beyond the deepest inline input `NestingLimitTests` accepts) | `Error`, `NestingLimit` | R2 | Automated |
| A17 | `x^2` with a counting `coversWholeParagraphs` | Called exactly once | 3.2 | Automated |
| A18 | `Read(null, …)`, `Read("x", null, …)`, `Read("x", () => false, null)` | `ArgumentNullException` each | 3.2 | Automated |
| A19 | `LineAndColumn`: (`ab`, 0) → (1,1); (`ab`, 2) → (1,3); (`a` `` `r`n `` `bc`, 1) → (1,2); (`a` `` `r`n `` `bc`, 3) → (2,1); (`a` `` `r`n `` `bc`, 5) → (2,3) | As listed | R4 | Automated |
| A20 | `LineAndColumn(null, 0)`; (`ab`, -1); (`ab`, 3) | `ArgumentNullException`; `ArgumentOutOfRangeException` twice | 3.2 | Automated |
| A21 | `Read` of A2 and A8 from 8 threads at once, 200 times each | Every result equals the single-thread result | R5 | Automated |
| A22 | Section 8, including all seven Word scripts and `ReadmeConsistencyTests` | Pass unchanged | R3, R7 | Automated |

Manual cases. Each starts the same way: close every Word window, start Word, open a new blank document, press
**Insert → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first. "The status
line" is the line between the text box and the buttons. "Wait" means waiting one second without pressing anything.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A23 | Wait without typing | The status line is blank | R1 | Manual |
| A24 | Type `x^2^3`, wait | The status line reads 「1 行 4 文字目: 上付き・下付きが二重になっています。{} で囲んでください。」 | R1 | Manual |
| A25 | Type `x^2^3`, wait, press Backspace twice, wait | The text is `x^2` and the status line is blank | R1 | Manual |
| A26 | Type `a`, Enter, `}`, wait | The status line reads 「2 行 1 文字目: 括弧（{ } / \begin…\end / \left…\right）の対応が取れていません。」 | R4 | Manual |
| A27 | Type the keys `\`, `c`, `o`, `l`, `o`, `r`, `{`, `b`, `l`, `a`, `h`, `}`, `{`, `x`, `}`, wait | The text is `\color{blah}{x}` and the status line reads 「1 行 1 文字目: 対応していない色の指定です: {blah}（挿入時に置き換えを提案します）」 | R1 | Manual |
| A28 | Type `$$x$$`, wait | The status line is blank (the caret is in an empty paragraph) | R6 | Manual |
| A29 | Before pressing **Insert → LaTeX → LaTeX エディタ**, click the document, set the input mode to 「A」 and type `see `. Then open the editor, type `$$x$$`, wait | The status line reads 「1 行 3 文字目: 別行立て数式は、空の段落にカーソルを置くか段落全体を選択してから貼り付けてください。」 | R6 | Manual |
| A30 | Type `\ref{eq:a}`, wait | The status line is blank | R1 | Manual |
| A31 | Type `x^2^3`, wait, press Ctrl+Enter | An error message 「上付き・下付きが二重になっています。{} で囲んでください。」 with the second line `x^2⟨ここ⟩^3` appears; after OK the editor is still open with `x^2^3` | R3 | Manual |
| A32 | Type the keys of A27, press Ctrl+Enter | A question ending 「置き換えて変換しますか？」 appears; click 「はい」: the editor closes and the document has one equation that shows `x` | R3 | Manual |
| A33 | Type the keys of A27, press Ctrl+Enter, click 「いいえ」 in the question | An error message whose first line is 「対応していない色の指定です: {blah}」 and whose second line is `⟨ここ⟩\color{blah}{x}` appears; after OK the editor is still open with `\color{blah}{x}` | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
# Word closed (the scripts start their own hidden Word); one powershell process per script:
powershell -ExecutionPolicy Bypass -File tools/Test-PasteLatex.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-SidesetDialog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-CaretShapeAnchors.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-UnavailableDocuments.ps1 -Configuration Release
```

Also the Debug build check (`-p:Configuration=Debug`, then `tools/Test-DebugLog.ps1 -Configuration Debug`), then the
Release build again. The `MSBuild` commands and the Word scripts are run by Claude. A23–A33 are checked by the human
with the Release build registered (restart Word after the build).

## 9. Open questions

- None.
