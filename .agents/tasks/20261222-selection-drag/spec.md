# Select by character when dragging in the LaTeX editor (#24)

- Status: Approved
- Task ID: 20261222-selection-drag
- Branch: agents/selection-drag
- Issue: #24

---

## 1. Objective

Dragging with the mouse in the LaTeX editor extends the selection by whole words. When the drag goes back, the start
of the selection jumps to the start of a word. The cause is RichEdit's automatic word selection
(`ECO_AUTOWORDSELECTION`). WinForms turns this option on when it creates the handle, although
`RichTextBox.AutoWordSelection` reads `false`: it changes the option with `ECOOP_XOR`, which toggles it
(WORD-BEHAVIOR.md, issue #24).

This task turns the option off in the editor's text box after every handle creation, so that a drag selects
character by character. Nothing else changes.

## 2. Requirements

- **R1:** After the handle of `LatexTextBox` is created, and after every re-creation, `ECO_AUTOWORDSELECTION` is
  off. All other bits of `EM_GETOPTIONS` keep their current values.
- **R2:** In Word, a mouse drag in the editor selects character by character in both directions.
- **R3:** Double click, Shift+click, keyboard selection and everything else in the text box behave as today. This
  includes the high-contrast theme, where the colours are skipped.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None. The change is internal to `CorrectEqn/Editor/LatexTextBox.cs`.

### 3.2 Behavioral contract

- In `LatexTextBox.OnHandleCreated`, right after `base.OnHandleCreated(e)`, send
  `EM_SETOPTIONS` (`0x0400 + 77`) with `wParam = ECOOP_AND` (3) and `lParam = ~ECO_AUTOWORDSELECTION` (`~1`).
  - This comes before the language options and before the high-contrast `return`, so that it applies in every
    appearance.
  - `OnHandleCreated` runs again on every re-creation, so the option is cleared again each time.
- Nothing reads or sets `RichTextBox.AutoWordSelection`. WinForms changes the option with `ECOOP_XOR`, so setting
  the property toggles the option instead of setting it (WORD-BEHAVIOR.md).
- The result of `EM_SETOPTIONS` is not checked. The message has no failure result for this use; the check in 7
  verifies the outcome.
- Measured values (probe `editor-options.ps1`, normal Release build of main 8929913):
  - the default and the dark appearance both read `0xC1` at creation and after `RecreateHandle`;
  - after the clearing they read `0xC0`.

### 3.3 Structure

- **`CorrectEqn/Editor/LatexTextBox.cs`:** two constants (`EM_SETOPTIONS`, `ECO_AUTOWORDSELECTION`; `ECOOP_AND`
  may be a third, or a named argument) and the one call in `OnHandleCreated`, with a one-line comment that WinForms
  toggles the option.
- **`tools/checks/Test-EditorTextBox.ps1`:** the new case U25 (7).
- **`docs/DEVELOPMENT.md`**, design rule on the editor's text box: after "the font is set before the handle exists and
  the colours after, …" (the sentence ending "… so that ASCII stays in the chosen font next to Japanese (see
  WORD-BEHAVIOR.md)."), add: "The text box clears `ECO_AUTOWORDSELECTION` with `EM_SETOPTIONS` and `ECOOP_AND`
  after every handle creation and never uses `RichTextBox.AutoWordSelection`: WinForms changes the option with
  `ECOOP_XOR`, which toggles it, and turns it on when it creates the handle."
- **`docs/WORD-BEHAVIOR.md`:** already has the rows of this task (8bddaec).
- No change to the user guides: they do not describe drag selection.

## 4. Constraints

- **Compatibility:** no change to settings, files or strings.
- **Dependencies:** none added.
- **Do not modify:**
  - `EditorHighlighter`, `EditorWindow`, Core;
  - the other parts of `OnHandleCreated`;
  - `.githooks/` and `.claude/settings.json`.
- **Conventions:** `.editorconfig`, the analyzers, `-warnaserror`. Code and comments in English. Write any LaTeX in
  tracked files as verbatim strings with single backslashes: the pre-commit hook reads a doubled backslash before a
  word as a UNC path (lessons.md, 20261222-error-jump).
- **Design rules (DEVELOPMENT.md, the editor's text box):**
  - The font is set before the handle exists and the colours after.
  - The text colour is set through `EM_SETCHARFORMAT`, never the `ForeColor` property.
  - A font of an East Asian charset is created with that charset and `IMF_AUTOFONT` cleared.

  The new call does not touch any of these.
- **Existing tests:** none changes. No test or check reads `EM_GETOPTIONS` or `AutoWordSelection` (grep of
  `CorrectEqn`, `tools` and the tests, 2026-12-22). The 105 text-box cases and the 10 window cases do not drag with
  the mouse.

## 5. Non-goals

- Changing double-click or triple-click selection.
- Any other `EM_SETOPTIONS` bit, or other RichEdit options.
- `RichTextBox` instances outside the editor.

## 6. Implementation freedom

- The names of the constants and whether `ECOOP_AND` is a constant.

## 7. Acceptance criteria

The expected values are from `probes/editor-options.ps1` (`result-editor-options.txt`) and, for the drags,
`probes/drag-visible.ps1` (`result-drag-visible.txt`, run by hand on 2026-12-22).

### Automated (`tools/checks/Test-EditorTextBox.ps1`)

| ID | Steps | Expected | Req. |
|----|-------|----------|------|
| U25 | New text box as in `Check` (default appearance); read `EM_GETOPTIONS`; call `RecreateHandle` by reflection; read `EM_GETOPTIONS` again. Repeat in an appearance case with the dark appearance (`Dark` of the check) | `0xC0` both times in both appearances (today `0xC1`) | R1 |

U25 fails today: `0xC1` has the option on. It also fails if any other bit changes.

### Manual (Word)

**Common start:**
1. Close every Word window.
2. Start Word, open a new blank document and click in its text.
3. Open the editor: **挿入 → LaTeX → LaTeX エディタ**.
4. With the input mode set to half-width alphanumeric (any way), type `alpha beta gamma delta`. Type means pressing
   the keys in the editor's text box, which has the focus when it opens, without clicking first.

**Common end:**
1. Press **Esc** in the editor and, when asked, **はい**.
2. Close Word and choose **保存しない**.

| ID | Steps | Expected result | Req. | Verification |
|----|-------|-----------------|------|--------------|
| M1 | Press the left mouse button between `l` and `p` of `alpha`. Holding it, move at your usual speed, in one movement, to the right until the pointer is between the two `m` of `gamma`, then release. Type `X` | The selection ends where the button was released, not at the end of `gamma`, and starts where it was pressed, not at the start of `alpha`. After typing, the text is `alXma delta` (with the option on it would be `alX delta` or `X delta`) | R2 | Manual |
| M2 | Press the left mouse button between the two `m` of `gamma`. Holding it, move at your usual speed, in one movement, to the left until the pointer is between `l` and `p` of `alpha`, then release. Type `X` | The selection starts where the button was released, not at the start of `alpha`, and ends where it was pressed, not at the end of `gamma`. After typing, the text is `alXma delta` | R2 | Manual |
| M3 | Double-click `beta`. Type `X` | The double click selects `beta` (with or without the space after it). After typing, the text is `alpha X gamma delta` or `alpha Xgamma delta` | R3 | Manual |

M1 and M2 are run at the usual speed: with the option on, a slow drag can still select letter by letter (seen by the
human on the unfixed build), so a slow drag would not show the fault. If the pointer cannot be put exactly between the
letters, the case still passes when the kept letters of `alpha` and `gamma` match where the button was pressed and
released, and neither word is removed whole. Report the actual text.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

- No Word check is needed.
- Codex cannot run MSBuild; Claude runs it.
- The human runs M1–M3 in Word on the final normal Release build.

## 9. Open questions

-
