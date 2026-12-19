# Ask before the LaTeX Editor closes with text in it

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-editor-close-confirm
- Branch: agents/editor-close-confirm

---

## 1. Objective

Closing the LaTeX Editor without inserting (Esc, Close, ×, Alt+F4) discards what was typed, with no way back. When
the text contains anything other than white space, the editor asks first, and the human can return to the text
unchanged. Success: an accidental Esc no longer loses the text, and closing an empty editor or inserting is as
quick as today.

## 2. Requirements

- R1: Closing the editor without inserting, by Esc, the Close button, the window's × or Alt+F4, while the text has a
  character that is not white space, shows the confirmation of 3.2 before the editor closes.
- R2: 「はい」 (Yes) closes the editor as today; the focus then returns to the document (the window-focus behaviour).
- R3: 「いいえ」 (No), the default button, leaves the editor open with the same text, caret and selection, and the
  focus in the text box.
- R4: No confirmation when the text is empty or white space only, when the editor closes after a successful
  insertion, or when Windows ends the session or Task Manager ends Word.
- R5: Both READMEs describe the confirmation.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public API (the add-in's types are internal). New internal members:

```csharp
// CorrectEqn/Messages.cs: a Yes/No question over a window, with No as the default button.
internal static bool Ask(IWin32Window owner, string message);

// CorrectEqn/UiStrings.cs: the question text.
internal abstract string EditorDiscardQuestion { get; }
```

### 3.2 Behavioral contract

- **When it asks.** In `EditorWindow`'s closing (`OnFormClosing`), the confirmation is shown when all of these hold:
  - `DialogResult` is not `OK` (a successful insertion sets `OK`);
  - `CloseReason` is neither `WindowsShutDown` nor `TaskManagerClosing` (so Esc and the Close button, which close
    through `DialogResult.Cancel`, and × and Alt+F4 all ask);
  - `string.IsNullOrWhiteSpace(input.Text)` is false (white space as .NET defines it, which includes spaces,
    tabs, line breaks and the full-width space U+3000).
- **The box.** `MessageBox.Show(owner: the editor, text: EditorDiscardQuestion, caption: Messages.Caption
  ("CorrectEqn"), MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2)`, through the
  new `Messages.Ask(owner, message)`. Text:
  - Japanese: 「入力した内容は失われます。エディタを閉じますか？」
  - English: "The text you typed will be lost. Close the editor?"
  A Yes/No message box has no Cancel: Esc and its × do nothing there; the human picks 「はい」 or 「いいえ」.
- **Yes.** The closing goes on; the editor closes with `DialogResult.Cancel` as today, and `WordDialog.Show` returns
  the focus to the document.
- **No.** The closing is cancelled (`e.Cancel = true`); the editor stays open and the focus is put back in the text
  box (`input.Focus()`), keeping its text, caret and selection.
- The existing `Messages.Ask(string)` (no owner, Yes as the default) is unchanged; the approximation and update
  questions keep using it.
- Exceptions: an exception from the confirmation is handled like the editor's other failures (logged with
  `DebugLog.Exception`, shown with `Messages.Unexpected`), and the editor then stays open.
- Null / empty: covered by the white-space rule.
- Thread safety: Word's UI thread only, as today.
- Ownership / lifetime: none new.
- Async: none.

### 3.3 Structure

- Project / namespace: the add-in `CorrectEqn`; files `CorrectEqn/LatexEditorCommand.cs` (`EditorWindow`),
  `CorrectEqn/Messages.cs`, `CorrectEqn/UiStrings.cs` (both languages).
- Relationship to existing code: `LatexEditorCommand` opens the editor through `WordDialog.Show`, which is unchanged.
- README changes:
  - `README.md`, the LaTeX Editor paragraph: replace the sentence "**Esc** closes the editor without inserting."
    with "**Esc** closes the editor without inserting; if it contains text other than spaces, it asks first, and
    **No** returns to the text."
  - `README.ja.md`, the LaTeX エディタ paragraph: replace 「**Esc** を押すと、挿入せずに閉じます。」 with
    「**Esc** を押すと、挿入せずに閉じます。空白以外の文字が入力されている場合は閉じる前に確認し、**いいえ** を選ぶと入力に戻ります。」

## 4. Constraints

- Compatibility: net472. No new references or packages.
- Do not modify: `WordDialog`, `BraceCompletion` and the rest of Core, the conversion and paste code, the Labels
  window, generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings,
  `docs/WORD-BEHAVIOR.md`, `.agents/`, `tools/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments.
- Design rules (docs/DEVELOPMENT.md):
  - User-facing strings live in the add-in's string table, in Japanese and English, not in Core.
  - The add-in writes nothing to the document except through the existing insertion code.
  - README wording rules: user-facing, each language complete on its own, the same functionality in both, current
    behaviour only; `ReadmeConsistencyTests` must stay green.
  - Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
- Existing tests whose expectations change: none (the add-in has no unit tests; the change is in the add-in only).
  All Core and Update tests and the Word scripts pass unchanged.

## 5. Non-goals

- Keeping the text between openings, or restoring it after a discard.
- A confirmation in the Labels window or other windows.
- An OK/Cancel box, custom button captions, or a "don't ask again" setting.
- Giving the approximation question an owner or changing its default button.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private methods in `EditorWindow`; `DebugLog.Write` lines for the answer, if any.

## 7. Acceptance criteria

Every manual case starts the same way: close every Word window, start Word, open a new blank document, press
**Insert → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first. "The box" is
a message box titled 「CorrectEqn」 with the text 「入力した内容は失われます。エディタを閉じますか？」 and the
buttons 「はい」 and 「いいえ」.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Section 8 | Every command passes | all | Automated |
| A2 | Type `x`, press Esc | The box is shown; the editor is still open behind it | R1 | Manual |
| A3 | Type `x`, click the editor's 「閉じる」 | The box is shown | R1 | Manual |
| A4 | Type `x`, click the editor's × | The box is shown | R1 | Manual |
| A5 | Type `x`, press Alt+F4 | The box is shown | R1 | Manual |
| A6 | Type `x`, press Esc, then press Enter | The box closes and the editor stays open; then type `y`: the editor's text is `xy` | R3 | Manual |
| A7 | Type `abc`, press Shift+Left twice, press Esc, click 「いいえ」, then type `z` | The editor's text is `az` | R3 | Manual |
| A8 | Before pressing **Insert → LaTeX → LaTeX エディタ**, click the document and set Word's input mode to 「A」 (IME off). Then open the editor, type `x`, press Esc, click 「はい」, then type `a` | The editor closes; the document's paragraph is `a` | R2 | Manual |
| A9 | Press Esc without typing | The editor closes and no box is shown | R4 | Manual |
| A10 | Type Space, Enter, Space, press Esc | The editor closes and no box is shown | R4 | Manual |
| A11 | Type `$y$`, press Ctrl+Enter | The editor closes, no box is shown, and the document has an inline equation `y` | R4 | Manual |
| A12 | Type `\foo`, press Ctrl+Enter, close the error message with OK, then press Esc | The box is shown | R1 | Manual |
| A13 | `README.md` and `README.ja.md` | The sentences of 3.3; `ReadmeConsistencyTests` passes | R5 | Automated |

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
Release build again. The `MSBuild` commands and the Word script are run by Claude. A2–A12 are checked by the human
with the Release build registered (restart Word after the build).

## 9. Open questions

- None.
