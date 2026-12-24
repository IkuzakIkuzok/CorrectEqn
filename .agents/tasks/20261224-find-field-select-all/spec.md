# Select a find panel field's text when Tab moves into it

- Status: Approved
- Task ID: 20261224-find-field-select-all
- Branch: agents/find-field-select-all

---

## 1. Objective

In the LaTeX editor's find panel, moving into the "replace with" field with Tab keeps whatever caret the field had
last, except the very first time. A person who tabs in to change the replacement must then select the old text by
hand. Windows dialogs select an edit field's text every time Tab moves into it; the find panel's two fields should
do the same.

Current behaviour (probe with a shown form holding two plain `TextBox`es, the find panel's `Field` being a `TextBox`
that only adds IME tracking, run 2026-12-24): the first Tab into a field selects its text (`0+11`); after the caret
has been set in it (`3+0`), Shift+Tab out and Tab back keeps `3+0`. WinForms selects all on focus only while the
selection has never been set.

## 2. Requirements

- R1: Each time Tab or Shift+Tab moves the focus into the find field or the replace field, the field's whole text is
  selected.
- R2: Every other way the focus reaches a field keeps today's behaviour: a mouse click places the caret where
  clicked; re-activating the editor window (Alt+Tab from another application) returns to the field with its previous
  selection; Ctrl+H / Ctrl+Shift+H select the find field's text as today.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None (the add-in has no public API).

### 3.2 Behavioral contract

- `EditorFindPanel.Field` overrides `Control.Select(bool directed, bool forward)`: it calls the base method, then,
  when `directed` is true, `SelectAll()`. WinForms calls this overload with `directed` true only for keyboard
  navigation between controls (Tab, Shift+Tab, `SelectNextControl`); `Control.Select()`, `Focus()` and window
  re-activation use `directed` false, and a mouse click focuses the field through the native control without it.
- An empty field: `SelectAll` selects nothing; the caret is at 0 as today.
- No change to the IME handling (`Composing`), the Enter / Esc / F3 keys, the tab order or anything else in the panel.
- Thread safety: UI thread only, as the rest of the panel.

### 3.3 Structure

- `CorrectEqn/Editor/EditorFindPanel.cs`: the override in the nested `Field` class, with a one-line comment
  (Windows dialogs select an edit field's text when Tab moves into it).
- `tools/checks/Test-EditorWindow.ps1`: the new checks W32–W34 (section 7).
- Documentation:
  - `docs/USAGE.md`, LaTeX editor's find-and-replace part, and `docs/USAGE.ja.md` at the same place: no change (they
    do not describe focus within the panel).
  - `docs/DEVELOPMENT.md`: no change (the Test-EditorWindow row already covers "the find panel's keys").

## 4. Constraints

- Compatibility: .NET Framework 4.7.2 WinForms; no new references.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments.
- Design rules (docs/DEVELOPMENT.md): editor UI code stays in `CorrectEqn/Editor`; checks of the editor window run in a
  hidden window (Test-EditorWindow), with real keyboard focus only in manual cases.
- Existing tests whose expectations change: none (W1–W31 do not move focus with directed selection).

## 5. Non-goals

- The editor's main text box, the buttons, check box and radio buttons of the panel, other windows.
- Selecting on mouse click or on window re-activation.

## 6. Implementation freedom

- Wording of the comment.

## 7. Acceptance criteria

Automated, in `Test-EditorWindow.ps1` (hidden window; the protected `Control.Select(bool, bool)` is called through
reflection, as WinForms calls it for Tab):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| W32 | Panel opened with Ctrl+H; replace field text `replacement`, `Select(3, 0)`; then `Select(true, true)` on it | the replace field is the panel's active control and its selection is `0+11` | R1 | Automated |
| W33 | Same field and text, `Select(3, 0)`; then `Select(false, false)` on it | selection stays `3+0` | R2 | Automated |
| W34 | Find field text `find text`, `Select(2, 0)`; then `Select(true, false)` on it (Shift+Tab) | selection `0+9` | R1 | Automated |

W32–W34's values were taken from a hidden-form prototype (a `TextBox` subclass with the override in 3.2, two fields
`find text` and `replacement` in a `UserControl`) run on 2026-12-24: directed `0+11` with the active control set;
undirected `3+0`; directed backwards on the first field `0+9`. Plain `TextBox`es give `3+0`, `3+0` and `2+0`, so W32
and W34 fail today.

Manual cases. **Common start (every case):** close Word; start Word with a blank document; on the Insert tab click
「LaTeX」→「LaTeX エディタ」; the editor window opens with the caret in its text box. Press Ctrl+H: the find panel
opens with the caret in 「検索する文字列」. "Type" means pressing the keys without clicking first; the fields' input mode
is direct input (the panel sets it off; do not change it). **Common end:** press Esc twice (the first closes the find
panel, the second the editor, which closes without a question because its text box is empty), then close Word without
saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `a`. Press Tab. Type `bc`. Press Left. Press Shift+Tab. Type `x`. Press Tab. Type `d`. | 「検索する文字列」 reads `x` (not `ax` or `xa`); 「置換後の文字列」 reads `d` (not `bdc`) | R1 | Manual |
| M2 | Type `a`. Press Tab. Type `bc`. Press Shift+Tab. Click in 「置換後の文字列」 in the empty area to the right of `bc`. Type `d`. | 「置換後の文字列」 reads `bcd` | R2 | Manual |
| M3 | Type `a`. Press Tab. Type `bc`. Press Left. Start Notepad from the Start menu (it becomes the active window; the editor window may be modal, so clicking Word behind it would not deactivate it). Press Alt+Tab once, so that the editor window is active again. Type `d`. Close Notepad without saving. | 「置換後の文字列」 reads `bdc` | R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No Word check covers the find panel; the Word checks are not needed (only `EditorFindPanel.Field` changes). Manual
cases M1–M3 by the human.

## 9. Open questions

- (none)
