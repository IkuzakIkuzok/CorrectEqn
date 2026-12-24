# Put the focus in the replace field when Ctrl+H takes the find text from the selection

- Status: Approved
- Task ID: 20261225-editor-replace-focus
- Branch: agents/editor-replace-focus

---

## 1. Objective

In the LaTeX editor, Ctrl+H / Ctrl+Shift+H with a one-line selection in the text box put that selection into the
find field, and then put the focus in the find field (20261224-editor-replace, 3.2 key table). The find text is
already what the person wants in that case, so the next thing to type is the replacement. The focus should go to the
replace field instead, with its text selected so that typing replaces it.

This supersedes, for that case only, the rule of 20261224-editor-replace that Ctrl+H "puts the focus in the find text
box and selects its content". That spec stays as the record of what was approved then.

## 2. Requirements

- R1: When Ctrl+H or Ctrl+Shift+H takes the find text from the text box's selection, the focus goes to the replace
  field and its whole text is selected.
- R2: In every other case the keys behave as today: the focus goes to the find field with its text selected (no
  selection, a selection over several lines, or the focus not in the text box, e.g. pressing the key again in the
  panel to change the mode).
- R3: Nothing else changes: which text becomes the find text, the mode chosen, the replace field's text (kept, not
  cleared), Enter / Esc / F3 and the buttons.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None (the add-in has no public API).

### 3.2 Behavioral contract

`EditorFindPanel.HandleKey`, keys `Ctrl+H` and `Ctrl+Shift+H` (after the composing check, unchanged):

1. As today: when the focus is in the editor's text box and its selection is not empty and has no `\r`, `\n` or
   `\v`, the selection becomes the find text. Call this "the find text was taken from the selection" — it holds even
   when the selection equals the find text already there.
2. As today: the mode (text for Ctrl+H, structure for Ctrl+Shift+H) is chosen and the panel is shown.
3. New: when the find text was taken from the selection, the replace field gets the focus (`Select()`) and
   `SelectAll()`; otherwise the find field does, as today.

The text box's selection is not changed by the keys (as today), so Enter in the replace field right afterwards does
**Replace** on that selection, as today's Enter in the replace field (20261224-editor-replace: when the selection is a
match, it is replaced and the next match is selected). Prototype, 2026-12-25: text `ab ab`, `ab` selected, Ctrl+H,
replace field `cd`, Enter → text `cd ab`, selection 3+2, focus still in the replace field.

Thread safety: UI thread only, as the rest of the panel.

### 3.3 Structure

- `CorrectEqn/Editor/EditorFindPanel.cs`: `HandleKey` only.
- `tools/checks/Test-EditorWindow.ps1`: W11 and W24 changed, W37–W40 new (section 7).
- Documentation:
  - `docs/USAGE.md`, after "Press **Ctrl+H** to find and replace plain text or **Ctrl+Shift+H** to search by LaTeX
    structure.": "With text selected on one line, the selection becomes the text to find and the cursor goes to the
    replacement box."
  - `docs/USAGE.ja.md`, at the same place (after the sentence on Ctrl+H / Ctrl+Shift+H):
    「1 行の中の文字列を選択してから押すと、その文字列が検索する文字列になり、カーソルは置換後の文字列の欄に移ります。」
  - `docs/DEVELOPMENT.md`: no change.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2 WinForms; no new references.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments.
- Design rules (docs/DEVELOPMENT.md): editor UI code stays in `CorrectEqn/Editor`; checks of the editor window run in a
  hidden window (Test-EditorWindow), with real keyboard focus only in manual cases.
- Existing tests whose expectations change (prototype run 2026-12-25: exactly these two fail with "Expected focus in
  Field", the other 34 pass):
  - W11 (`x+y`, `x` selected, Ctrl+H): the find text is `x`, the focus is in the replace field.
  - W24, its last step (`input.Select()` with `x_{i}` selected after Enter, then Ctrl+H): the find text is `x_{i}`,
    text mode, the focus is in the replace field.

## 5. Non-goals

- Clearing the replace field, or filling it from anything.
- Changing which selections become the find text, or the find panel's other keys and buttons.
- The editor's other windows and the main text box.

## 6. Implementation freedom

- How the "taken from the selection" condition is passed to the focus step (a local is enough).

## 7. Acceptance criteria

Automated, in `Test-EditorWindow.ps1` (hidden window). Values from the prototype of 3.2 run on 2026-12-25.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| W11 | (changed) `x+y`, selection 0+1, Ctrl+H | text mode; find text `x`; focus in the replace field | R1 | Automated |
| W24 | (changed, last step) as today up to `input.Select()`; Ctrl+H | find text `x_{i}`; text mode; focus in the replace field | R1 | Automated |
| W37 | replace field `old`; text `ab ab`, selection 0+2; Ctrl+H | focus in the replace field; find text `ab`; the replace field's selected text is `old` (all of it) | R1, R3 | Automated |
| W38 | continuing W37: replace field `cd`; Enter in the replace field | text `cd ab`; selection 3+2; focus still in the replace field | R3 | Automated |
| W39 | find field `keep`; text `a` + newline + `b`, selection 0+3; Ctrl+Shift+H | find text `keep`; focus in the find field; its selected text is `keep` | R2 | Automated |
| W40 | `x+y`, selection 2+1; Ctrl+Shift+H | structure mode; find text `y`; focus in the replace field | R1 | Automated |

Unchanged and still required: W13 (no selection: focus in the find field), W24's middle step (Ctrl+Shift+H pressed in
the find field keeps the find text and the focus there), W26.

Manual cases. **Common start (every case):** close Word; start Word with a blank document; on the Insert tab click
「LaTeX」→「LaTeX エディタ」; the editor window opens with the caret in its text box. Type `ab ab` (the input mode is
direct input; the editor sets it off). "Type" means pressing the keys without clicking first. **Common end:** press
Esc twice (the first closes the find panel, the second asks 「入力した内容は失われます。エディタを閉じますか？」); click
「はい」; close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Press Home. Press Shift+Right twice (`ab` at the start is selected). Press Ctrl+H. Type `cd`. Press Enter. | After Ctrl+H the find panel is open with 「検索する文字列」 reading `ab`. After Enter, 「置換後の文字列」 reads `cd` and the text box reads `cd ab` with the second `ab` selected. | R1, R3 | Manual |
| M2 | Press Ctrl+H (nothing is selected). Type `ab`. Press Tab. Type `zz`. Press Esc (the panel closes; the caret is in the text box). Press Home. Press Shift+Right twice. Press Ctrl+H. Type `cd`. | 「置換後の文字列」 reads `cd` (not `zzcd`); 「検索する文字列」 reads `ab`; the text box still reads `ab ab`. | R1, R2 | Manual |

M1 walked against the code: Home / Shift+Right are handled by the text box; Ctrl+H reaches `EditorWindow`'s key
handling with the text box active, so `HandleKey` gets `active == input`; the typed `cd` goes to the focused replace
field; Enter in the replace field runs Replace (`ActiveControl == replacement`). M2: the first Ctrl+H has an empty
selection, so the focus goes to the find field (R2), and Tab moves to the replace field (directed select, all text
selected by 20261224-find-field-select-all).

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

No Word check covers the find panel; the Word checks are not needed (only `EditorFindPanel.HandleKey` changes).
Manual cases M1–M2 by the human.

## 9. Open questions

- (none)
