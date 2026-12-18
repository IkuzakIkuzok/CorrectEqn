# Return the focus to the document after CorrectEqn's windows close (issue #4)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-window-focus
- Branch: agents/window-focus

---

## 1. Objective

After the LaTeX Editor (1.14.0) or the Labels window (1.7.0) closes, keys typed next reach nothing until the document
is clicked: Word leaves the keyboard focus on its frame window instead of the document pane (issue #4,
docs/WORD-BEHAVIOR.md "Focus after a modal window"). Both windows return the focus to the document when they close,
so typing continues where the caret is.

## 2. Requirements

- R1: After the LaTeX Editor closes, in every way it closes (Esc, the Close button, the window's close box, Ctrl+Enter
  or the Insert button after a successful insertion), the next key goes to the document at the caret.
- R2: The same for the Labels window, however it closes.
- R3: If returning the focus fails, nothing is shown to the user; the window's own result (an insertion, a copied
  reference, an added label) is unaffected.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

Add-in (`CorrectEqn`), new file `CorrectEqn/WordDialog.cs`, internal:

```csharp
namespace CorrectEqn;

internal static class WordDialog
{
    // The owner for windows and message boxes shown over Word: Word's active window (Application.ActiveWindow.Hwnd).
    internal static IWin32Window OwnerOf(Word.Application application);

    // Shows dialog modally over Word's active window, then returns the keyboard focus to the document
    // (Application.ActiveWindow.SetFocus()), also when ShowDialog throws. Returns ShowDialog's result.
    internal static DialogResult Show(Word.Application application, Form dialog);
}
```

- `OwnerOf` wraps the handle in a private `IWin32Window` class, replacing the private `WordWindow` classes of
  `EquationLabelView` and `LatexEditorCommand` (both removed).
- `Show` calls `dialog.ShowDialog(OwnerOf(application))` and then, in a `finally`, returns the focus:
  `application.ActiveWindow.SetFocus()`. A `COMException` from that call is caught, written with
  `DebugLog.Write(() => $"Focus: SetFocus failed: {exception.Message}")`, and ignored (R3). Other exceptions are not
  caught there.
- `LatexEditorCommand.Show` shows the editor with `WordDialog.Show(application, window)`.
- `EquationLabelView.Show` uses `WordDialog.OwnerOf(application)` for its message boxes and shows the Labels window
  with `WordDialog.Show(application, window)`.
- The Labels window's own child dialog (shown with `ShowDialog(this)`, owner the Labels window) is unchanged: the focus
  returns to the Labels window as before.

### 3.2 Behavioral contract

- The focus is returned once, after `ShowDialog` returns, on Word's UI thread. Nothing else changes in the windows,
  the insertion, or the caret position (`SetFocus` does not move the selection: WORD-BEHAVIOR "Focus after a modal
  window").
- Message boxes shown directly over Word (conversion errors, refusals, and the Labels and editor refusals before a
  window opens) are not changed: Windows returns the focus to the document pane when they close (WORD-BEHAVIOR
  "Focus after a modal window").
- Thread safety: everything runs on Word's STA UI thread. Logging: only the failure line of 3.1; Release builds have
  no `DebugLog` calls.

### 3.3 Structure

- `CorrectEqn/WordDialog.cs` (new): one `<Compile Include="WordDialog.cs" />` line in `CorrectEqn/CorrectEqn.csproj`,
  next to the other add-in items; the csproj keeps its format (one-line items, no final newline).
- `CorrectEqn/LatexEditorCommand.cs`, `CorrectEqn/EquationLabelView.cs`: use `WordDialog`; their `WordWindow` classes
  are removed.
- `docs/DEVELOPMENT.md` file table: a row after `CorrectEqn/EquationLabelView.cs`:
  `| `CorrectEqn/WordDialog.cs` | Shows windows over Word and returns the focus to the document when they close |`.
- No README change (the README does not describe the focus; the fix makes Word behave as users expect).

## 4. Constraints

- Compatibility: net472; no new references or packages. No Win32 calls: the fix uses Word's object model only
  (WORD-BEHAVIOR "Focus after a modal window").
- Do not modify: conversion, paste and label behaviour; `Messages`; generated files (`ThisAddIn.Designer.cs`,
  `ThisAddIn.Designer.xml`, `Properties/*`); signing settings; `docs/WORD-BEHAVIOR.md`; `.agents/`; `tools/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments. A short comment at the
  `SetFocus` call says why it is needed (Word leaves the focus on its frame window after a modal window; see
  docs/WORD-BEHAVIOR.md "Focus after a modal window").
- Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
- Existing tests whose expectations change: none.

## 5. Non-goals

- Message boxes shown directly over Word: they return the focus already (3.2).
- A posted comment that leaves editing when a refusal message box over it closes (the next key reaches nothing until
  the comment is clicked again; WORD-BEHAVIOR "Focus after a modal window"). It is not a window-focus problem, and
  conversion, paste and the editor are refused in comments anyway.
- The IME change of the editor (branch `agents/editor-ime-off`, merged after this task).
- Any other change to the two windows.

## 6. Implementation freedom

- The name of the private `IWin32Window` class in `WordDialog`.
- Whether `Show` uses `try`/`finally` or another form with the same effect.

## 7. Acceptance criteria

Every manual case starts from scratch: Word closed and started again after the Release build of this branch was
registered, a new blank document, the input mode 「A」 (IME off) unless the case says otherwise. "Type `a`" means
pressing the `a` key once without clicking anywhere first.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Format, build, Core and Update tests, Test-DebugLog, and the Word scripts of 8 | All pass with the counts unchanged | — | Automated |
| A2 | In the document type `see`. Press **Insert → LaTeX → LaTeX エディタ**, press Esc, type `a` | The paragraph reads `seea` | R1 | Manual |
| A3 | In the document type `see`. Press **Insert → LaTeX → LaTeX エディタ**, click its 「閉じる」 button, type `a` | The paragraph reads `seea` | R1 | Manual |
| A4 | In the document type `see`. Press **Insert → LaTeX → LaTeX エディタ**, click the window's close box (×) at its top-right corner, type `a` | The paragraph reads `seea` | R1 | Manual |
| A5 | In the document type `see `. Press **Insert → LaTeX → LaTeX エディタ**, type `$y$` in its text box, press Ctrl+Enter, type `a` | The paragraph reads `see `, the inline equation `y`, then `a` | R1 | Manual |
| A6 | In the document type `see `. Press **Insert → LaTeX → LaTeX エディタ**, type `$y$` in its text box, click its 「挿入 (Ctrl+Enter)」 button, type `a` | The paragraph reads `see `, the inline equation `y`, then `a` | R1 | Manual |
| A7 | In the document type `see`, then switch the input mode to 「あ」. Press **Insert → LaTeX → LaTeX エディタ**, press Esc, press the `a` key once | The composition 「あ」 appears in the paragraph right after `see`, not at the screen's top-left corner | R1 | Manual |
| A8 | Double-click the top margin of the page to edit the header. Press **Insert → LaTeX → LaTeX エディタ**, press Esc, type `a` | `a` is in the header | R1 | Manual |
| A9 | Press **Insert → テキスト ボックス → シンプル - テキスト ボックス**, press Delete to remove its sample text. Press **Insert → LaTeX → LaTeX エディタ**, type `$y$` in its text box, press Ctrl+Enter, type `a` | The text box holds the inline equation `y` followed by `a` | R1 | Manual |
| A10 | Press **Insert → LaTeX → LaTeX エディタ**, type `\begin{equation} x \end{equation}` in its text box, press Ctrl+Enter. Click the equation `x`. Press **Insert → LaTeX → ラベル**, press Esc in the window, type `a` | `a` is typed in the document (where the caret was when the window opened: in or next to the equation), not lost | R2 | Manual |
| A11 | As A10, but close the Labels window with its 「閉じる」 button | Same as A10 | R2 | Manual |
| A12 | Press **Insert → LaTeX → LaTeX エディタ**, type `\begin{equation} x \label{eq:a} \end{equation}` in its text box, press Ctrl+Enter. Click the equation `x`. Press **Insert → LaTeX → ラベル**, click 「\eqref をコピー」 in the window (the window closes), type `a` | `a` is typed in the document (in or next to the equation), not lost; pasting with Ctrl+V elsewhere gives `\eqref{eq:a}` | R2 | Manual |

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
Release build again. A2–A12 are checked by the human with the Release build registered.

## 9. Open questions

- None. Message boxes were probed on 2026-12-19 (WORD-BEHAVIOR "Focus after a modal window"): they return the focus,
  so they are out of scope (3.2, 5).
