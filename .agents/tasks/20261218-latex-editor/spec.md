# LaTeX editor with brace completion, inserting at the cursor

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261218-latex-editor
- Branch: agents/latex-editor

---

## 1. Objective

Brackets cannot be completed while typing in a Word document (task 20261218-paste-latex, history). A new ribbon
button, **LaTeX Editor**, opens a small editor window over Word in which `{` brings its `}` (except for an escaped
`\{`); **Ctrl+Enter** inserts the LaTeX at the cursor exactly as **Paste LaTeX** inserts the clipboard's text, and
closes the editor. Success: writing in the editor and inserting gives the same document as pasting the same text, the
target is checked when the editor opens and again when inserting, and text that cannot be inserted stays in the
editor.

## 2. Requirements

- R1: A ribbon button **LaTeX Editor** (JA 「LaTeX エディタ」) right after **Paste LaTeX** checks the selection with
  `ConversionTarget.CheckInsertionTarget`. On a refusal it shows that message and does not open the editor; otherwise
  it opens the editor as a modal window owned by Word's window, with an empty text.
- R2: **Ctrl+Enter** or the **Insert** button inserts the editor's text through `LatexSelectionConverter.Paste`, which
  reads the selection again and makes every check of a paste again (the target may have changed while the editor was
  open: co-authoring, automation, other add-ins). On success the editor closes; on any refusal or error its message is
  shown, the editor stays open, its text and caret are kept, and the document is unchanged.
- R3: An empty or whitespace-only text is not passed to `Paste`; the message `EditorEmpty` is shown and the editor
  stays open.
- R4: **Esc** or the **Close** button closes the editor without changing the document. The text is not kept for the
  next opening.
- R5: Brace completion, decided by `BraceCompletion.Apply` (3.1) from the text, the selection and the typed key:
  - `{` not escaped (an even number of `\` right before the selection, zero included): inserts `{}` with the caret
    between them; with a selection, wraps it as `{…}` and keeps the selection inside the braces.
  - `{` escaped (an odd number of `\` right before the selection, as in `\{`): typed normally (only `{`).
  - `}` with no selection, right before a `}`, not escaped: moves past that `}` instead of inserting one. Escaped (an
    odd number of `\` right before the caret, as in `\}`): typed normally.
  - Backspace with no selection between `{` and `}`, the `{` not escaped: deletes both. Otherwise Backspace is normal.
  - Every other key and case is the text box's normal behaviour.
- R6: **Ctrl+A** selects all text. Enter inserts a line break; Tab moves the focus as in any dialog.
- R7: `Paste` returns whether it inserted an equation or a reference; nothing else about pasting changes.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

`CorrectEqn.Core` (BCL only), new file `CorrectEqn.Core/BraceCompletion.cs`:

```csharp
namespace CorrectEqn.Core;

// One edit of a text box: replace [ReplaceStart, ReplaceStart + ReplaceLength) by Replacement, then select
// [SelectionStart, SelectionStart + SelectionLength) of the new text.
public sealed class BraceEdit
{
    public int ReplaceStart { get; }
    public int ReplaceLength { get; }
    public string Replacement { get; }
    public int SelectionStart { get; }
    public int SelectionLength { get; }
}

public static class BraceCompletion
{
    // The edit for typing key ('{', '}' or '\b' for Backspace) with the given selection, or null when the key is left
    // to the text box's normal handling.
    // ArgumentNullException: text is null. ArgumentOutOfRangeException: selectionStart < 0, selectionLength < 0, or
    // selectionStart + selectionLength > text.Length.
    public static BraceEdit? Apply(string text, int selectionStart, int selectionLength, char key);
}
```

`BraceEdit` has an internal constructor taking the five values in the order above; it is created only by
`BraceCompletion`.

Rules of `Apply` (s = `selectionStart`, l = `selectionLength`, n = `text.Length`; "escaped at p" means an odd number
of consecutive `\` immediately before position p, counted back to the first character that is not `\` or the start):

| Key | Condition | Result |
|---|---|---|
| `{` | not escaped at s | replace (s, l) by `{` + text[s, s+l) + `}`; select (s + 1, l) |
| `{` | escaped at s | null |
| `}` | l = 0, s < n, text[s] = `}`, not escaped at s | replace (s, 0) by `""`; select (s + 1, 0) |
| `\b` | l = 0, 0 < s < n, text[s − 1] = `{`, text[s] = `}`, not escaped at s − 1 | replace (s − 1, 2) by `""`; select (s − 1, 0) |
| any | every other case (other keys included) | null |

Add-in (`CorrectEqn`), internal:

```csharp
namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    // Changed: returns true when an equation or a reference was inserted, false on every refusal, conversion error,
    // declined approximation and failed insertion (after its rollback). Messages are shown as before.
    internal static bool Paste(Word.Application application, string text);
}

internal static class LatexEditorCommand
{
    // Ribbon entry (R1).
    internal static void Show(Word.Application application);
}
```

The editor window and its text box are private or internal types of the add-in (6). The text box is a multiline
`TextBox` subclass (`AcceptsReturn = true`, `AcceptsTab = false`, `WordWrap = false`, `ScrollBars = Both`) that, in
`OnKeyPress` after `base.OnKeyPress`, unless `e.Handled` or `ReadOnly`, for the keys `{`, `}` and `\b` calls
`BraceCompletion.Apply(Text, SelectionStart, SelectionLength, e.KeyChar)`; on a non-null edit whose resulting length
does not exceed `MaxLength` (when `MaxLength > 0`) it sets `e.Handled = true`, selects the replaced range, sets
`SelectedText = Replacement` (skipped when both the length and the replacement are empty), and selects the new
selection. **Ctrl+A** is handled in the text box (`ProcessCmdKey`): `SelectAll()`.

Ribbon (`LatexRibbon.GetCustomUI`), a new button right after `PasteLatex`:

```xml
<button id="LatexEditor" label="{UiStrings.Current.EditorLabel}" size="large" imageMso="TextBoxInsert"
  screentip="{UiStrings.Current.EditorScreenTip}" onAction="OpenLatexEditor" />
```

with callback `public void OpenLatexEditor(Office.IRibbonControl control)`, and the action passed in through the
`LatexRibbon` constructor from `ThisAddIn` (`() => LatexEditorCommand.Show(this.Application)`), after `paste`.

New strings in `UiStrings` (abstract property, Japanese, English), after `PasteDisplayRequiresWholeParagraph`:

| Property | Japanese | English |
|---|---|---|
| `EditorLabel` | `LaTeX エディタ` | `LaTeX Editor` |
| `EditorScreenTip` | `LaTeX を書いて、カーソル位置に数式として挿入するエディタを開きます` | `Open an editor to write LaTeX and insert it as an equation at the cursor` |
| `EditorWindowTitle` | `LaTeX エディタ` | `LaTeX Editor` |
| `EditorInsertButton` | `挿入 (Ctrl+Enter)` | `Insert (Ctrl+Enter)` |
| `EditorEmpty` | `挿入する LaTeX を入力してください。` | `Type the LaTeX to insert.` |

The close button uses the existing `Close` string.

### 3.2 Behavioral contract

`LatexEditorCommand.Show(application)`:

1. `var refusal = ConversionTarget.CheckInsertionTarget(application.Selection.Range.Duplicate)`. Not null:
   `Messages.ShowError(refusal)` and return. (The debug log line of the refusal is written by the check.)
2. Open the editor with `ShowDialog(owner)`, the owner being Word's active window
   (`new IntPtr(application.ActiveWindow.Hwnd)` wrapped in an `IWin32Window`, as `EquationLabelView` does).
3. Any exception in steps 1–2: `DebugLog.Exception`, then `Messages.ShowError(Messages.Unexpected(exception))`, as in
   `EquationLabelView.Show`.

The editor window:

- Title `EditorWindowTitle`; `Font = SystemFonts.MessageBoxFont`, `AutoScaleMode = Font`, `StartPosition =
  CenterParent`, `ShowInTaskbar = false`, no minimize or maximize box, sizable (`FormBorderStyle.Sizable`) with a
  client size of 560 × 260 and a minimum size so that both buttons stay visible.
- The text box fills the window above a right-aligned row of the two buttons (`EditorInsertButton`, `Close`); its
  font is `Consolas`, 11 pt. It has the focus when the window opens.
- `CancelButton` is the close button (Esc closes). There is no `AcceptButton` (Enter is a line break).
- **Ctrl+Enter** anywhere in the window (`ProcessCmdKey` of the form) does what the Insert button does.
- Insert: if `string.IsNullOrWhiteSpace(text)`, show `EditorEmpty` (owner: the editor) and return. Otherwise call
  `LatexSelectionConverter.Paste(application, text)`; when it returns true, close with `DialogResult.OK`; when it
  returns false, keep the window open and return the focus to the text box with its selection unchanged.
- Messages shown by `Paste` while the editor is open have the editor as their owner (they are shown from its thread
  while it is the active window; no change to `Messages` is needed for that).
- The window keeps nothing after it closes; the next opening starts empty.

`Paste`:

- Returns true exactly when `InsertionState.EndRecord` was reached after `Insert` (equation) or `InsertReference`
  (reference); false on every other path. `Convert` and `PasteClipboard` ignore the value; their behaviour is
  unchanged.

Other contract points:

- Exceptions: none escape the ribbon callback or the window's handlers; unexpected exceptions while inserting are
  reported by `Paste` as today.
- Thread safety: everything runs on Word's STA UI thread.
- Ownership / lifetime: the window is created per opening and disposed when `ShowDialog` returns (`using`).
- Logging: `DebugLog.Write(() => "Editor: opened")` after a successful step 1, and
  `DebugLog.Write(() => "Editor: empty text")` for R3; `Paste` logs as today. Release builds have no `DebugLog` calls.

### 3.3 Structure

- `CorrectEqn.Core/BraceCompletion.cs` (new; SDK-style project, no item list to edit).
- `CorrectEqn.Core.Tests/BraceCompletionTests.cs` (new): the cases of 7 (A1–A20).
- `CorrectEqn/LatexEditorCommand.cs` (new): the command, the window and the text box (or the text box in a second new
  file). Each new add-in file is one `<Compile Include="…" />` line in `CorrectEqn/CorrectEqn.csproj`, next to the
  other add-in items; the csproj keeps its format (one-line items, no final newline).
- `EquationLabelView`'s private `WordWindow` may be moved to an internal type shared by both windows (its behaviour
  unchanged); no other change to `EquationLabelView`.
- `LatexSelectionConverter`: `ConvertOrPaste` returns the result of R7; `Paste` returns it.
- `tools/ConversionHarness.ps1`: `Invoke-Paste` also stores the value `Paste` returned in `$script:HarnessPasteResult`
  (`$null` when it threw); its return value (the messages) is unchanged.
- `tools/Test-PasteLatex.ps1`: every case also checks `$script:HarnessPasteResult` after each `Invoke-Paste`: `$true`
  for a success, `$false` for a refusal (A21).
- `docs/DEVELOPMENT.md` file table: add rows after `CorrectEqn/LatexSelectionConverter.cs`:
  `| CorrectEqn/LatexEditorCommand.cs | LaTeX editor window with brace completion; inserts through the paste path |`
  and after the `CorrectEqn.Core/LatexMathLocator.cs` row:
  `| CorrectEqn.Core/BraceCompletion.cs | Brace completion rules of the LaTeX editor (escaped braces by backslash parity) |` (paths in backticks, like the
  other rows).
- README (English `README.md`, Japanese `README.ja.md`), Usage section, a new paragraph right after the paragraph
  about **Paste LaTeX** (EN "To insert LaTeX written elsewhere, …" / JA 「別の場所で書いた LaTeX は、…」). Each
  Japanese paragraph is one line in the file (line breaks below are only for this spec).

  EN:
  > To write LaTeX with help for braces, press **Insert → LaTeX → LaTeX Editor**, write the LaTeX, and press
  > **Ctrl+Enter** (or **Insert**). It is inserted as **Paste LaTeX** inserts the clipboard's text: at the cursor or in
  > place of the selected text, with the same rules and checks. When it cannot be inserted, the editor stays open
  > with your text. Typing `{` also types the closing `}` (around the selected text, if any), except for an escaped
  > brace such as `\{`; typing `}` right before a `}` moves past it, and Backspace between `{` and `}` deletes both.
  > **Esc** closes the editor without inserting.

  JA (one line in the file):
  > 波括弧の入力を補助するエディタで LaTeX を書くこともできます。**挿入 → LaTeX → LaTeX エディタ** を押し、LaTeX
  > を書いて **Ctrl+Enter**（または **挿入**）を押すと、「LaTeX を貼り付け」と同じ規則と確認で、カーソル位置に
  > （文字列を選択している場合は選択範囲と置き換えて）挿入します。挿入できない場合は、書いた内容を残したまま
  > エディタが開いています。`{` を入力すると閉じる `}` も入ります（文字列を選択している場合はそれを囲みます）。
  > ただし `\{` のようにエスケープした `{` では、`{` だけが入ります。`}` の直前で `}` を入力するとその `}` の後ろへ
  > 移動し、`{` と `}` の間で Backspace を押すと両方を消します。**Esc** を押すと、挿入せずに閉じます。

## 4. Constraints

- Compatibility: net472; Core stays BCL-only (no WinForms there). No new references or packages
  (`System.Windows.Forms` and `System.Drawing` are already referenced by the add-in).
- Do not modify: the conversion and paste behaviour other than R7; `ConversionTarget`; `Messages`; generated files
  (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`); signing settings; `docs/WORD-BEHAVIOR.md`;
  `.agents/`; the existing `tools/Test-*.ps1` scripts other than `Test-PasteLatex.ps1`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments (the prototype
  `artifacts/EquationEditor.cs` has Japanese comments: do not copy them).
- Design rules (docs/DEVELOPMENT.md):
  - LaTeX-independent text rules that can be tested without Word live in `CorrectEqn.Core`; the add-in holds the
    Word and WinForms code.
  - User-facing strings live in `UiStrings`, in Japanese and English.
  - The add-in writes nothing to the document except through the existing insertion code (`Paste`).
  - README wording rules: user-facing, each language complete on its own, the same functionality in both, current
    behaviour only, one feature per paragraph; `ReadmeConsistencyTests` must stay green (the new paragraph names no
    command in the Supported / Approximate / Not supported sections).
  - Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
  - Word checks: the scripts start their own hidden Word and need Word closed.
- Existing tests whose expectations change: none; `Test-PasteLatex.ps1` gains the A21 checks. All Core and Update
  tests and the other Word scripts pass unchanged.

## 5. Non-goals

- Completion of other brackets (`[`, `(`, `\left`/`\right`, `\begin`/`\end`, `$`), and pairing `\{` with `\}`.
- Syntax highlighting, a preview, error positions shown in the editor, undo history beyond the text box's own,
  remembering the text, the window size or position between openings.
- Prefilling the editor with the selected text, or editing an existing equation.
- A keyboard shortcut in Word to open the editor; changes to **Paste LaTeX** or **LaTeX → Equation** other than R7.

## 6. Implementation freedom

- Names and placement of the window and text box types (private nested or internal), and whether the text box gets
  its own file.
- Layout code of the window (within 3.2), the minimum size.
- How `ConvertOrPaste` returns its result.
- The layout of `BraceCompletionTests` (theories with inline data are fine).

## 7. Acceptance criteria

`BraceCompletion.Apply` cases (Core tests). "→ (a, b, "r"; c, d)" means an edit replacing (a, b) by `r` and selecting
(c, d); "→ null" means no edit. Texts are C# strings with `\` written as one backslash here.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `""`, (0, 0), `{` | → (0, 0, "{}"; 1, 0) | R5 | Automated |
| A2 | `ab`, (0, 2), `{` | → (0, 2, "{ab}"; 1, 2) | R5 | Automated |
| A3 | `x^`, (2, 0), `{` | → (2, 0, "{}"; 3, 0) | R5 | Automated |
| A4 | `\`, (1, 0), `{` | → null | R5 | Automated |
| A5 | `\\`, (2, 0), `{` | → (2, 0, "{}"; 3, 0) | R5 | Automated |
| A6 | `\\\`, (3, 0), `{` | → null | R5 | Automated |
| A7 | `a\bc`, (2, 2), `{` (selection right after one `\`) | → null | R5 | Automated |
| A8 | `{}`, (1, 0), `}` | → (1, 0, ""; 2, 0) | R5 | Automated |
| A9 | `\}`, (1, 0), `}` (typing `\}` before a `}`) | → null | R5 | Automated |
| A10 | `\\}`, (2, 0), `}` | → (2, 0, ""; 3, 0) | R5 | Automated |
| A11 | `{a}`, (1, 0), `}` (next character is `a`) | → null | R5 | Automated |
| A12 | `{}`, (2, 0), `}` (caret at the end) | → null | R5 | Automated |
| A13 | `{}`, (1, 1), `}` (selection) | → null | R5 | Automated |
| A14 | `{}`, (1, 0), `\b` | → (0, 2, ""; 0, 0) | R5 | Automated |
| A15 | `\{}`, (2, 0), `\b` (escaped `{`) | → null | R5 | Automated |
| A16 | `\\{}`, (3, 0), `\b` | → (2, 2, ""; 2, 0) | R5 | Automated |
| A17 | `{a}`, (2, 0), `\b`; `{}`, (0, 0), `\b`; `{}`, (1, 1), `\b` | → null each | R5 | Automated |
| A18 | `ab`, (1, 0), `a`; `ab`, (1, 0), `[` | → null each | R5 | Automated |
| A19 | text null | `ArgumentNullException` | 3.1 | Automated |
| A20 | `ab` with (−1, 0), (0, −1), (1, 2), (3, 0) | `ArgumentOutOfRangeException` each | 3.1 | Automated |
| A21 | Every case of `tools/Test-PasteLatex.ps1` | `$script:HarnessPasteResult` is `$true` after each successful `Invoke-Paste` and `$false` after each refused one (the first paste of A16 and its `\eqref` paste included) | R7 | Automated |
| A22 | Insert tab | **LaTeX エディタ** (large, text box icon) right after **LaTeX を貼り付け**, with the screen tip of 3.1 | R1 | Manual |
| A23 | Caret in a main-text paragraph `see | here`; press **LaTeX エディタ** | The editor opens centred over Word, titled 「LaTeX エディタ」, empty, focused; Word cannot be clicked while it is open | R1 | Manual |
| A24 | In the editor type `x^`, `{`, `2`, `}`; then select the `x` and type `{`; then press End and type `\`, `{` | `x^{2}` with the caret after `}` (the typed `}` moved past the inserted one); then `{x}^{2}` with `x` still selected; then the line ends in `\{` (no `}` added) | R5 | Manual |
| A25 | Type `{` then Backspace; type `\{}` (typed as `\`, `{`, `}`), caret between `{` and `}`, Backspace | First both braces are gone; then only `{` is deleted (`\}` left) | R5 | Manual |
| A26 | Japanese IME on, half-width input of `{` (direct input mode) and the same with full-width `｛` | Half-width `{` completes to `{}`; full-width `｛` is typed as is | R5 | Manual |
| A27 | Text `\frac{a}{b}` over two lines (Enter between `\frac{a}` and `{b}`), **Ctrl+Enter** | The editor closes; an inline equation is inserted at the caret, as **LaTeX を貼り付け** inserts the same text; the caret is right after it; one Ctrl+Z removes it and the undo list shows 「LaTeX → 数式」 | R2 | Manual |
| A28 | Text `$\foo$`, **Ctrl+Enter** | The error message for `\foo` (with its context); after OK the editor is still open with `$\foo$` and the caret where it was; the document is unchanged | R2 | Manual |
| A29 | Text of spaces only, **Insert** | 「挿入する LaTeX を入力してください。」; the editor stays open | R3 | Manual |
| A30 | Text `$y$`, **Esc**; then open the editor again | The document is unchanged; the editor opens empty | R4 | Manual |
| A31 | **Ctrl+A** in the editor with two lines of text, then type `z` | Only `z` remains | R6 | Manual |
| A32 | Caret in a posted comment being edited (pen button); press **LaTeX エディタ**. Then a new comment being written (unposted); press it | 「コメント内では変換できません。」, then the message `ConversionUnavailable`; no editor opens; the comment card and its input stay | R1 | Manual |
| A33 | Open the editor at `see | here`; while it is open, paste into a separate PowerShell window: `$w = [Runtime.InteropServices.Marshal]::GetActiveObject('Word.Application'); $d = $w.ActiveDocument; $c = $d.Comments.Add($d.Range(0, 3), 'note'); $c.Range.Select()`; then type `$y$` in the editor and press **Ctrl+Enter** | 「コメント内では変換できません。」; the editor stays open with `$y$`; the main text is unchanged (the added comment holds `note` only). Close the editor and delete the test comment afterwards. If PowerShell reports that Word is busy, note it: the re-check is then covered by A21 and review only | R2 | Manual |
| A34 | Resize the editor smaller and larger | The text box follows the window; both buttons stay visible at the minimum size | 3.2 | Manual |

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
Release build again. The `MSBuild` commands and the Word scripts are run by Claude. A22–A34 are checked by the human
with the Release build registered (restart Word after the build).

## 9. Open questions

- None. Decided with the human on 2026-12-18: the editor stays open with its text on a refusal or error; it opens
  empty; only `{}` is completed, with the parity of the preceding backslashes deciding whether `{`, `}` and Backspace
  complete; Ctrl+Enter inserts, Enter is a line break, Esc closes, Ctrl+A selects all, Tab moves the focus.
- Probes: no Word behaviour in a new context. Inserting while a modal window owned by Word is open is what the Labels
  window already does when it adds a label; the insertion is the paste's. A27 and A33 check it by hand.
