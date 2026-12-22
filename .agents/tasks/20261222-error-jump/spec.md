# Move to the error from the LaTeX editor's status line

- Status: Approved
- Task ID: 20261222-error-jump
- Branch: agents/error-jump

---

## 1. Objective

The LaTeX editor's status line names the first conversion error by line and character ("Line 1, character 11: …"),
and the user has to count to find it. This task lets the user move the caret to the error by clicking the status
line or by pressing **F8**. It changes nothing else.

Success means that the caret lands on the reported position whenever the status line shows the error of the current
text, and nothing happens otherwise.

## 2. Requirements

- **R1:** When the status line shows the error of the current text, clicking it moves the caret to the error's
  position, collapsed, focuses the text box and scrolls the caret into view.
- **R2:** **F8** does the same from anywhere in the editor window (the text box or a button).
- **R3:** In the following states, neither the click nor F8 does anything, and F8 is passed on as today:
  - the status line shows no error (empty, or the `editor.json` notice);
  - the text has changed since the error shown was found;
  - an IME composition is open.
- **R4:** The mouse pointer over the status line is a hand exactly when a click would move the caret (R1), and the
  default arrow otherwise. In particular it becomes the arrow as soon as the text changes.
  Exception: from the start of an IME composition until its first `TextChanged`, the hand can remain although a
  click does nothing (R3). Nothing watches the IME state to avoid this.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None. All changes are internal to the add-in (`EditorWindow`). Core does not change.

### 3.2 Behavioral contract

**The error that can be jumped to:**
- When `FinishCheck` shows an error (`EditorErrorAt` or `EditorApproximationAt`), the window keeps two values:
  - the error's position, `reading.ErrorPosition`, which indexes the checked text;
  - the `revision` the check ran for.

  Both kinds of reading count: an error and an approximable one.
- Whether the kept values are cleared when the status line stops showing an error is left to the implementation
  (6). It makes no observable difference: `FinishCheck` shows a result only for the current `revision`, and every
  later result belongs to a later revision. An old kept error can therefore never apply again.

**When the kept error applies:**
- The kept error applies only while `revision` still equals the kept revision. `revision` changes on every
  `TextChanged` (`ScheduleCheck`). An edit therefore makes the error stale at once, before the next check shows
  its result.
- Nothing compares texts.
- The position indexes `input.Text` as checked. It is between 0 and the text length (`EquationReading` clamps it),
  and RichEdit selection positions match `Text` indexes one to one (`Text` uses LF for line breaks; the syntax
  colours rely on the same).

**Jumping:**
- A click is the status label's `Click` event. F8 is `Keys.F8` without modifiers, in `EditorWindow.ProcessCmdKey`,
  next to the existing Ctrl+Enter.
- On either one:
  1. If `input.IsComposing`, do nothing. F8 is then passed on (`base.ProcessCmdKey`). Read nothing from the text
     box first: this follows the DEVELOPMENT rule that nothing reads the text, selection or formatting while a
     composition is open.
  2. If no kept error applies, do nothing; F8 is passed on.
  3. Otherwise:
     - `input.Select(position, 0)`;
     - `input.ScrollToCaret()`;
     - `input.Focus()`;
     - F8 is handled (`ProcessCmdKey` returns `true`).
- The jump does not change the text, the status line, the undo stack or the formatting.

Typing into a composition changes the text, so the kept error is normally stale by then. The `IsComposing` check
still comes first, so that the jump never reads or moves the selection during a composition.

**Pointer:**
- The status label's `Cursor` is `Cursors.Hand` exactly while a kept error applies, and `Cursors.Default` otherwise.
  - `FinishCheck` sets it to `Hand` when it shows an error.
  - Every `TextChanged` (`ScheduleCheck`) sets it to `Default`, before any check result.
  - Any status line without an error (no error found, empty text, the `editor.json` notice) has `Default`.
- Once a composition has changed the text, the pointer is `Default`. Between the start of the composition and its
  first `TextChanged` it can still be `Hand` (the exception in R4); nothing watches the IME state for the pointer.

**Unchanged:** the status texts, the check's timing, the label's layout (`AutoEllipsis` keeps its own tooltip for a
cut-off message), the tab order (the label takes no focus), and all keys other than F8.

### 3.3 Structure

- **`CorrectEqn/Editor/EditorWindow.cs`:** the kept error, the label's `Click` handler and `Cursor`, F8 in
  `ProcessCmdKey`.
- **New `tools/checks/Test-EditorWindow.ps1`:** checks the editor window hidden, without Word.
  - Parameter: `-Configuration Debug|Release`, like `Test-EditorTextBox.ps1`.
  - It creates the window by reflection: `new EditorWindow(null, EditorAppearance.From(settings), new
    EditorConditions(false, LatexMacros.Empty), null)`. The Word application is only used by `Insert`, which the
    check never calls.
  - It creates the handles by reading `Handle` of the window, the text box and the label. `CreateControl` does
    nothing for a hidden top-level form (probe below).
  - Waiting for a check result means pumping messages (`Application.DoEvents` and 10 ms sleeps) until the status
    text changes, for at most 5 s. Waiting for no result means pumping for 1.5 s.
  - A click is the label's protected `OnClick(EventArgs.Empty)` called by reflection. Mouse messages sent to the
    hidden label raise no `Click` (probe below).
  - F8 is the window's protected `ProcessCmdKey(ref Message, Keys.F8)` called by reflection.
  - It prints `PASS <id>` / `FAIL <id>: <reason>`, then the totals, and exits 1 on any failure, like
    `Test-EditorTextBox.ps1`. It never shows a window and never touches the clipboard.
- **`docs/DEVELOPMENT.md`:**
  - In the Validation block, after the `Test-EditorTextBox.ps1` line, add
    `powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release`.
  - In the tools table, after the `Test-EditorTextBox.ps1` row, add
    `| \`tools/checks/Test-EditorWindow.ps1\` | Checks the LaTeX editor window's move to the error (status line click
    and F8) in a hidden window of the built add-in |`.
  - In the `EditorWindow.cs` row of the add-in file table, change "LaTeX editor window: buttons, live error check,
    closing and insertion" to "LaTeX editor window: buttons, live error check and the move to the error, closing
    and insertion".
- **`docs/USAGE.md`:** after "the document-dependent checks, such as undefined labels, are made when inserting.",
  add the sentence: "Click that line, or press **F8**, to move the cursor to the error; this does nothing while the
  line still shows the error of text you have changed since."
- **`docs/USAGE.ja.md`:** after 「入力中は、テキストの下の行に最初の変換エラーとその位置（行と文字）が表示されます。」, add
  「この行をクリックするか **F8** を押すと、エラーの位置にカーソルが移動します（表示の後に入力を変更し、表示がまだ更新されていない間は移動しません）。」

## 4. Constraints

- **Compatibility:** no change to any setting, file or string table entry.
- **Dependencies:** none added.
- **Do not modify:**
  - Core;
  - `LatexTextBox`, `EditorHighlighter`, `EditorShortcuts`;
  - the status texts;
  - `.githooks/` and `.claude/settings.json`.
- **Conventions:** `.editorconfig`, the analyzers, `-warnaserror`. Code and comments in English.
- **Design rules (DEVELOPMENT.md, the editor's text box):**
  - While an IME composition is open, nothing reads its text, selection or formatting: inside Word such a read
    raises `TextChanged`, outside it commits the composition. Check `IsComposing` before anything else.
  - Check IME behaviour inside Word, not in a test window: the IME path differs (manual M3, M4).
- **Existing tests:** none changes. No existing check creates `EditorWindow` (grep of `tools/` and the tests,
  2026-12-22). `Test-EditorTextBox.ps1` covers the text box only and its key lists (U17, U18) do not contain F8.

## 5. Non-goals

- Marking the error in the text (underline, colour).
- Showing the caret's line and column.
- Moving to errors other than the first, or to an error's end.
- Changing the status texts, the check's delay, or the window's layout.

## 6. Implementation freedom

- How the kept error is stored (fields, a small private type) and named.
- Whether the kept error is cleared when the status line stops showing an error (3.2).
- How the click handler and F8 share the code.

## 7. Acceptance criteria

The expected texts and positions are from `probes/window-hidden.ps1` (`result-window-hidden.txt`, normal Release
build of main 8929913). That probe created the window hidden as in 3.3 and read the status line in English, the UI
language outside Word. It also found that `CreateControl` creates no handle and that mouse messages raise no
`Click` there.

### Automated (`tools/checks/Test-EditorWindow.ps1`)

**Common start of each case:** a new window with the default appearance (`EditorAppearanceSettings.Empty`) unless
the case says otherwise, with its handles created.

**Definitions:**
- "Set T" means `input.Text = T`.
- "Wait for the result" means pumping until the status text changes.
- "Click" is `OnClick` of the label.
- "F8" is `ProcessCmdKey` with `Keys.F8`; its return value is checked where given.
- "Selection" is `input.SelectionStart` and `SelectionLength`.

| ID | Steps | Expected | Req. |
|----|-------|----------|------|
| W1 | Set `\frac{a}{b`; wait for the result; `input.Select(0, 0)`; Click | status `Line 1, character 11: Unbalanced brackets ({ } / \begin…\end / \left…\right).`; label `Cursor` is `Cursors.Hand`; after the click selection (10, 0); text unchanged | R1, R4 |
| W2 | Set `a` + LF + `\alpah b`; wait for the result; `input.Select(0, 3)`; Click | status `Line 2, character 1: Unsupported command: \alpah`; selection (2, 0) | R1 |
| W3 | Set `x^`; wait for the result; `input.Select(0, 0)`; F8 | status `Line 1, character 3: Missing argument: ^`; F8 returns true; selection (2, 0) | R2 |
| W4 | Set `a` + LF + `\color{blah}{x}`; wait for the result; `input.Select(0, 0)`; Click | status `Line 2, character 1: Unsupported color specification: {blah} (a replacement is offered when inserting)`; selection (2, 0) | R1 |
| W5 | Set `x^`; wait for the result; `input.Select(2, 0)`; `input.SelectedText = "2"` (no pump); `input.Select(0, 0)`; Click; then F8 | text `x^2`; the status still shows the `x^` error; `Cursor` is `Cursors.Default`; after the click and after F8 selection (0, 0); F8 returns false | R3, R4 |
| W6 | Set `x^2`; pump 1.5 s; `input.Select(1, 0)`; Click; F8 | status empty; `Cursor` is `Cursors.Default`; selection (1, 0) after both; F8 returns false | R3, R4 |
| W7 | Window with `EditorAppearanceSettings.Parse("{\"x\": 1}")`; Click; F8 | status `These items of editor.json were not used: x`; `Cursor` is `Cursors.Default`; selection unchanged; F8 returns false | R3, R4 |
| W8 | Set `x^`; wait for the result; set `x^2`; wait for the result (the status clears); `input.Select(1, 0)`; Click; F8 | after the second result: status empty, `Cursor` is `Cursors.Default`; selection (1, 0); F8 returns false | R3, R4 |
| W9 | Set `x^`; wait for the result; set empty text; pump 1.5 s; Click; F8 | status empty; `Cursor` is `Cursors.Default`; F8 returns false | R3, R4 |
| W10 | Set `x^`; wait for the result; `input.Select(2, 0)`; `input.SelectedText = "2"`; `input.Select(2, 1)`; `input.SelectedText = ""` (no pump between any of these); `input.Select(0, 0)`; Click; then F8 | text `x^`, the same as the text the error was found for; the status still shows the `x^` error; `Cursor` is `Cursors.Default`; after the click and after F8 selection (0, 0); F8 returns false | R3, R4 |

- W5 and W10 fail if the jump uses a stale error. W10 also fails if the jump compares the current text with the
  checked one, since the two are equal there.
- W8 and W9 check the state after the error has gone from the status line: the arrow pointer, and no jump. The
  clearing of the kept values itself is not observable (3.2), so no case reads it.

### Manual (Word)

**Common start:**
1. Close every Word window.
2. Start Word, open a new blank document and click in its text.

**Common end:**
1. If the editor is open, press **Esc** in it and, when asked, **はい**.
2. Close Word and choose **保存しない**.

**Definitions:**
- "Open the editor" is **挿入 → LaTeX → LaTeX エディタ** in the ribbon.
- "Type" means pressing the keys in the editor's text box, which has the focus when the editor opens, without
  clicking first.
- "Wait" means waiting until the line under the text shows the message given.
- "The status line" is that line, under the text and above the buttons.

| ID | Steps | Expected result | Req. | Verification |
|----|-------|-----------------|------|--------------|
| M1 | Open the editor. With the input mode set to half-width alphanumeric (any way), type `x^`. Wait for a message starting `1 行 3 文字目`. Press **Home**. Move the mouse over the status line, then click it. Type `y` | Over the status line the pointer is a hand. After typing, the text is `x^y`, and after a moment the status line is empty | R1, R4 | Manual |
| M2 | Open the editor. With the input mode set to half-width alphanumeric (any way), type `x^`, then press **Enter** 15 times. Wait for the message starting `1 行 3 文字目`. Without resizing the window, press **Ctrl+Tab** (the focus moves to the **挿入** button), then **F8**. Type `y` | After F8 the first line is in view and the caret is right after `^`. After typing, the first line is `x^y` | R2 | Manual |
| M3 | Needs Microsoft IME with its default key settings (F8 converts a composition to half-width katakana); otherwise report the case as not run. Open the editor. With the input mode set to half-width alphanumeric (any way), type `x^`. Wait for the message starting `1 行 3 文字目`. Press **Home**. Set the input mode to 「あ」 (any way) and type `ka`. Press **F8**, look, then press **Enter** | After F8, the underlined composition at the start of the line reads 「ｶ」 (half-width katakana) instead of 「か」: the IME received F8. After Enter, the text is 「ｶx^」 on one line | R3 | Manual |
| M4 | Open the editor. With the input mode set to half-width alphanumeric (any way), type `x^`. Wait for the message starting `1 行 3 文字目`. Press **Home**. Set the input mode to 「あ」 (any way) and type `ka`. Click the status line once. Look at the text box, then press **Enter** | The text is either one line 「かx^」 (the composition stayed open through the click and Enter committed it) or two lines 「か」 and 「x^」 (the click committed it and Enter broke the line after 「か」). The caret was never moved to after `^`. Report which of the two it is | R3 | Manual (the tester reports which) |

The Japanese message is the add-in's `EditorErrorAt` format `{0} 行 {1} 文字目: {2}`.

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

- No Word check is needed: the change is inside the editor window.
- Codex cannot run MSBuild; Claude runs it.
- The human runs M1–M4 in Word on the final normal Release build.

## 9. Open questions

-
