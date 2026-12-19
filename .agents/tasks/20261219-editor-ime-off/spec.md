# LaTeX editor opens with the IME off

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-editor-ime-off
- Branch: agents/editor-ime-off

---

## 1. Objective

The LaTeX editor (released in 1.14.0) takes over the IME state of Word: when Japanese input was on in Word, it is on
in the editor too, and LaTeX has to be typed after switching it off. The editor's text box opens with the IME off
(`ImeMode.Off`); the IME can still be switched on in the editor with the usual keys.

## 2. Requirements

- R1: Each time the editor opens, the IME is off in its text box, whatever the IME state in Word was.
- R2: The IME can be switched on in the text box in the usual way (whatever key or click the user's IME setup uses), and Japanese
  text can then be typed. The IME is not disabled (`ImeMode.Disable` is not used).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change to any public or internal API. The editor's text box (`LatexEditorCommand.LatexTextBox`) sets
`this.ImeMode = ImeMode.Off;` in its constructor, next to the other settings.

### 3.2 Behavioral contract

- Only the text box's `ImeMode` changes. The window, its buttons, `Paste` and brace completion are unchanged.
- What WinForms does with `ImeMode.Off` after the user switches the IME on (whether a later focus change in the same
  opening keeps the user's choice) is WinForms' behaviour and is not overridden; A3 records it.
- The IME state in Word after the editor closes is not set by the add-in (see 9).

### 3.3 Structure

- `CorrectEqn/LatexEditorCommand.cs`: one line in the `LatexTextBox` constructor.
- No README change: the README does not describe the IME.

## 4. Constraints

- Compatibility: net472. No new references or packages.
- Do not modify: anything outside `CorrectEqn/LatexEditorCommand.cs`; generated files; signing settings;
  `docs/WORD-BEHAVIOR.md`; `.agents/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments.
- Existing tests whose expectations change: none.

## 5. Non-goals

- Changing the IME state of Word, before or after the editor (see 9).
- Settings to choose the editor's IME mode; any other editor change.

## 6. Implementation freedom

- None beyond the placement of the line within the constructor.

## 7. Acceptance criteria

Each manual case starts from scratch: Word started after the Release build was registered, a new blank document, the
Microsoft IME (Japanese) as the input method. "IME on" / "IME off" means the input-mode indicator in the taskbar shows
「あ」 / 「A」.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | In the document, switch the IME on (indicator 「あ」). Press **Insert → LaTeX → LaTeX エディタ**. In the editor's text box, press the keys `x`, `^`, `{` | The indicator shows 「A」 when the editor opens; the editor's text box shows `x^{}` | R1 | Manual |
| A2 | In the document, keep the IME off (indicator 「A」). Press **Insert → LaTeX → LaTeX エディタ** | The indicator shows 「A」 when the editor opens | R1 | Manual |
| A3 | In the document, switch the IME on. Press **Insert → LaTeX → LaTeX エディタ**. In the editor's text box, switch the IME on (with whatever key or click turns it on in the tester's IME setup; the goal is the state, not a particular key), type `a`, Enter, press Tab three times (the focus moves to the Insert button, then the Close button, then back to the text box), then type `i`, Enter | After switching on the indicator shows 「あ」 and the text box shows `あ`; record what the indicator shows after the three Tabs and the text box's final content (WinForms' behaviour, 3.2; no pass/fail on that part) | R2 | Manual |
| A4 | In the document, switch the IME on. Press **Insert → LaTeX → LaTeX エディタ**, then press Esc. In the document, type the keys `a`, Enter | Record what the indicator shows after the editor closes and what is typed in the document (`あ` or `a`); this decides 9 | — | Manual |
| A5 | Press **Insert → LaTeX → LaTeX エディタ**. In the editor's text box, type `$y$` (IME off) and press Ctrl+Enter | The editor closes and an inline equation `y` is inserted at the cursor | — | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-PasteLatex.ps1 -Configuration Release
```

The other Word scripts are not affected (no change outside the editor's text box). A1–A5 are checked by the human with
the Release build registered.

## 9. Open questions

- Closed on 2026-12-19: (a), leave Word's IME state as it ends up. A4 was checked on the Release build of this
  branch after merging the window-focus fix (#4), Word restarted with a new blank document:
  - Word's input mode 「あ」, editor opened (it starts in 「A」) and closed with Esc: the indicator shows 「あ」, and `a`,
    Enter types 「あ」 in the document. Switching the IME off in the text box does not carry over to Word.
  - Word's input mode 「A」, the IME switched on in the editor, editor closed: Word shows 「あ」. Only a switch the user
    makes in the editor carries over.
  Reason: the editor never changes Word's state on its own; (b) would need Win32 IMM calls as a new behaviour.
