# Make the LaTeX editor's own edits undoable

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-editor-undo
- Branch: agents/editor-undo
- Issue: #10

---

## 1. Objective

In the LaTeX editor, **Ctrl+Z** does nothing after an edit the editor makes itself (brace completion, bracket
wrapping, pair deletion, indentation), and the typing before that edit can no longer be undone either (Issue #10).
`LatexTextBox.TryApplyEdit` replaces text with the `TextBoxBase.SelectedText` setter, which in .NET Framework makes
the replacement non-undoable and clears the text box's undo buffer. After this change these edits are undone like
typing, through the text box's own one-level undo.

## 2. Requirements

- R1: After any edit made through `TryApplyEdit` (the keys listed in 3.2), one **Ctrl+Z** in the editor's text box
  restores the text as it was right before that key, and a second **Ctrl+Z** restores the edited text (the text
  box's own undo/redo toggle).
- R2: Everything else is unchanged: the text and selection each key produces, keys that change no text (`}` moving
  past a `}`), typing, and the initial text of an edited equation, which **Ctrl+Z** right after opening does not
  remove.
- R3: A check script, run against the built add-in without Word, covers R1 and the initial-text case of R2, and fails
  on the current build.
- R4: The user guide (docs/USAGE.md and docs/USAGE.ja.md) says that **Ctrl+Z** undoes the last change, including
  those made by the editor's aids.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None. `BraceCompletion`, `EditorIndent` and `BraceEdit` are unchanged.

### 3.2 Behavioral contract

`CorrectEqn/Commands/LatexEditorCommand.cs`, `LatexTextBox.TryApplyEdit`: replace the text with
`Paste(edit.Replacement)` instead of `this.SelectedText = edit.Replacement`. Everything else in the method (the
`ReadOnly` and `MaxLength` checks, `Select` before and after, skipping the replacement when both lengths are 0) stays.
`TextBoxBase.Paste(string)` replaces the selection as an undoable edit; it does not read or change the clipboard.

Edits covered (all go through `TryApplyEdit`):

- `OnKeyPress`: `{` (completion or wrap), `(` and `[` (wrap), `}` (`\end{…}` completion), Backspace (pair deletion).
- `ProcessCmdKey`: **Tab**, **Shift+Tab**, **Enter**.

Undo is the Win32 edit control's own: one level; **Ctrl+Z** again redoes. Observed with a prototype of this change
(probes/result-paste-prototype.txt), and accepted as is:

- After an undo, the restored text is selected (for example the original selection after undoing a wrap, the
  restored `{}` after undoing a pair deletion).
- Text typed right after an edit, continuing at its end, is undone together with it (Tab then `yz`: one undo removes
  `  yz`). Text typed inside a completed pair is a separate step (`{` then `a`: one undo removes only `a`), as today.
- Typing before an edit is a separate step from it (`\frac` then `{`: one undo gives `\frac`).

The text set when the editor opens on an existing equation (`this.input.Text = initialText`) is not undoable, as
today. Exceptions, null, thread safety: unchanged.

### 3.3 Structure

- `CorrectEqn/Commands/LatexEditorCommand.cs`: the one-line change of 3.2.
- New `tools/checks/Test-EditorUndo.ps1`, parameter `-Configuration` (`Debug` or `Release`, mandatory), as
  `Test-DebugLog.ps1`. It loads `CorrectEqn/bin/<Configuration>/CorrectEqn.dll` (path relative to `$PSScriptRoot`),
  creates the private nested `CorrectEqn.Commands.LatexEditorCommand+LatexTextBox` by reflection, creates its handle
  without showing it (no window, no focus, no real keyboard or mouse input), and drives it:
  - "type `s`": send `WM_CHAR` for each character of `s` to the handle (this goes through `OnKeyPress`; Backspace is
    `\b`);
  - "press K": call the protected `ProcessCmdKey` with K (`Tab`, `Shift+Tab`, `Enter`);
  - "set text `s`": the `Text` setter, as the editor sets its initial text; "select a, n": `Select(a, n)`;
  - "undo": `TextBox.Undo()` (what **Ctrl+Z** does in the edit control).

  It prints `PASS <id>` or `FAIL <id>: <expected> / <actual>` per case of 7.1, then a summary line, and exits with 1
  when any case fails. The probe in probes/ (EditorUndoProbe.cs, run.ps1) shows the mechanism; the script is a clean
  rewrite, not a copy.
- docs/DEVELOPMENT.md:
  - Validation block: add `powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorUndo.ps1 -Configuration Release`
    right after the `Test-TestAutomation.ps1` line.
  - Tools file table: add, after the `tools/checks/Test-TestAutomation.ps1` row,
    `| \`tools/checks/Test-EditorUndo.ps1\` | Checks that the LaTeX editor's own edits can be undone, in a hidden text box of the built add-in |`.
- User guide, the LaTeX editor paragraph:
  - docs/USAGE.md: after the line ending "**Ctrl+Tab** moves to the buttons.", a new line:
    "**Ctrl+Z** undoes the last change, whether typed or made by these aids; pressing it again redoes it."
  - docs/USAGE.ja.md: after 「ボタンへは **Ctrl+Tab** で移動します。」, insert
    「**Ctrl+Z** で直前の変更（入力したものも、これらの補助によるものも）を元に戻し、もう一度押すとやり直します。」
- README: no change.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2; Windows Forms `TextBox`; Windows PowerShell 5.1 for the script.
- Dependencies: none new.
- Do not modify: `CorrectEqn.Core` (no change is needed there); `BraceEdit`, `BraceCompletion`, `EditorIndent`;
  generated files (`ThisAddIn.Designer.*`, `Properties/*`); the signing settings in `CorrectEqn.csproj`.
- Conventions: keep each file's encoding and line endings (the repository's files are CRLF in the working tree);
  follow `.editorconfig`; `dotnet format` reports no changes. Code, comments and script output in English.
- Design rules (docs/DEVELOPMENT.md): the add-in handles undo; no new user-facing strings (the guide text is
  documentation, not a string table entry). Scripts under `tools/` find the repository relative to their own folder
  (`$PSScriptRoot`).
- Existing tests whose expectations change: none. With the prototype (the 3.2 change and the 3.3 guide sentences),
  all 4181 Core tests and 77 Update tests passed unchanged, including the documentation tests that read the guides.

## 5. Non-goals

- Multi-level undo, a custom undo stack, or a redo key other than the text box's own.
- Changing which keys complete, wrap or indent, or the text and selection they produce.
- Changing the selection the edit control leaves after an undo, or how it groups typing with an edit (3.2).
- Undo of the initial text, or of the insertion into the document (Word's undo is separate and unchanged).
- Replacing the other `Text` / `Select` uses in the editor.

## 6. Implementation freedom

- Internal layout of `Test-EditorUndo.ps1` (inline C# helper or PowerShell only, helper names), as long as it meets
  3.3 and leaves no window shown.

## 7. Acceptance criteria

### 7.1 Check script cases

Each case starts from a new hidden text box. "Before" is the text right before the last action; "after" is the text
right after it. Each case checks: text after the actions = Edited; after one undo, text = Before; after a second undo,
text = Edited. E12 checks only that one undo leaves the text unchanged. Texts use `⏎` for `\r\n`. All values were
taken from the prototype run (probes/result-paste-prototype.txt); on the current build (probes/result-main-418736f.txt)
E1–E11 fail and E12 passes.

| ID | Actions | Before | Edited |
|----|---------|--------|--------|
| E1 | type `x+y`; select 0, 3; type `(` | `x+y` | `(x+y)` |
| E2 | type `a+b+c`; select 2, 1; type `[` | `a+b+c` | `a+[b]+c` |
| E3 | type `x+y`; select 0, 3; type `{` | `x+y` | `{x+y}` |
| E4 | type `\frac`; type `{` | `\frac` | `\frac{}` |
| E5 | type `a{`; type Backspace | `a{}` | `a` |
| E6 | type `\begin{cases` (the `{` completes `}`: `\begin{cases}`, caret before the `}`); type `}` | `\begin{cases}` | `\begin{cases}\end{cases}` |
| E7 | type `  a` (two spaces, `a`); press Enter | `  a` | `  a⏎  ` |
| E8 | type `\begin{cases}`; press Enter | `\begin{cases}\end{cases}` | `\begin{cases}⏎  ⏎\end{cases}` |
| E9 | type `ab`; press Tab | `ab` | `ab  ` |
| E10 | set text `a⏎b`; select 0, 4; press Tab | `a⏎b` | `  a⏎  b` |
| E11 | set text `  a`; select 3, 0; press Shift+Tab | `  a` | `a` |
| E12 | set text `\frac{a}{b}`; select 11, 0; undo | `\frac{a}{b}` | (unchanged: `\frac{a}{b}`) |

### 7.2 Cases

Every manual case starts the same way: close every Word window, start Word, open a new blank document, press
**挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first (the editor's text box
has the keys when the editor opens, with the input mode off). "The editor's text" is what the editor's text box shows.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | 7.1 E1–E12 | `tools/checks/Test-EditorUndo.ps1 -Configuration Release` prints `PASS` for all and exits with 0 | R1–R3 | Automated (script) |
| A2 | The same script against the build of main before this change | It exits with 1 and prints `FAIL` for E1–E11 | R3 | Automated (Claude, once, with the main build) |
| A3 | Existing tests and checks (section 8) | All pass | R2 | Automated |
| A4 | Type `x+y`; press **Ctrl+A**; type `(`; press **Ctrl+Z**; press **Ctrl+Z** | After the first **Ctrl+Z** the editor's text is `x+y`; after the second it is `(x+y)`; the document stays empty | R1 | Manual |
| A5 | Type `ab`; press **Tab**; press **Ctrl+Z** | The editor's text is `ab` (no spaces after `b`) | R1 | Manual |
| A6 | docs/USAGE.md, docs/USAGE.ja.md, docs/DEVELOPMENT.md | The text of 3.3 | R4 | Review (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorUndo.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Codex cannot run MSBuild, so it cannot run `Test-EditorUndo.ps1` against a new build; Claude runs it. A4 and A5 are
checked by the human in Word.

## 9. Open questions

(none)
