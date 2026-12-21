# Split the LaTeX editor's window and text box out of LatexEditorCommand.cs

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-editor-split
- Branch: agents/editor-split

---

## 1. Objective

`CorrectEqn/Commands/LatexEditorCommand.cs` (540 lines) holds the editor command, the editor window and the text box
as private nested classes. Features such as syntax highlighting will grow the text box further. This task moves the
window and the text box into their own files in a new folder `CorrectEqn/Editor/`, and splits the text box's
self-contained parts (IME composition state, blocked shortcuts, context menu) into their own types. Behavior does not
change at all.

## 2. Requirements

- R1: The add-in behaves exactly as before (keys, edits, undo and redo, paste, menu, IME handling, live check,
  closing, insertion).
- R2: Each moved member keeps its body; the only edits are the ones listed in 3.3.
- R3: docs/DEVELOPMENT.md describes the new folder and files; the check script finds the text box under its new name.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API. All new types are `internal` in the add-in assembly, namespace `CorrectEqn.Editor` (file-scoped).

```csharp
namespace CorrectEqn.Editor;

// The editor window: today's LatexEditorCommand.EditorWindow, unchanged apart from its header.
internal sealed class EditorWindow : Form
{
    internal EditorWindow(Word.Application application, Font editorFont, (bool Covers, LatexMacros Macros)? checkInputs, string? initialText);
}

// The text box: today's LatexEditorCommand.LatexTextBox without the parts below.
internal sealed class LatexTextBox : RichTextBox
{
    internal LatexTextBox();
    internal bool IsComposing { get; }             // composition.IsComposing
    internal void PastePlain(IDataObject? data);   // unchanged
    internal void PasteFromClipboard();            // today private; internal for the context menu
}

// The IME composition state of one text box (today's immComposing, wndProcDepth, composingAtEntry and IsComposing).
internal sealed class ImeCompositionState
{
    // query: whether EM_GETIMECOMPMODE reports a composition; the text box passes
    // () => this.IsHandleCreated && SendMessage(this.Handle, EM_GETIMECOMPMODE, ...) != IntPtr.Zero.
    internal ImeCompositionState(Func<bool> query);
    internal bool IsComposing { get; }        // started && not ended, or (depth > 0 && sampled at entry), or query()
    internal void Enter(int message);         // WndProc entry, before the base call: depth++, sample at depth 1, WM_IME_STARTCOMPOSITION
    internal void Handled(int message);       // after the base call returned: WM_IME_ENDCOMPOSITION
    internal void Exit();                     // in finally: depth--, clear the sample at depth 0
}

// Today's LatexTextBox.IsBlockedShortcut, unchanged.
internal static class EditorShortcuts
{
    internal static bool IsBlocked(Keys keyData);
}

// Today's LatexTextBox.CreateEditorMenu, as a static factory for one text box.
internal static class EditorContextMenu
{
    internal static ContextMenuStrip Create(LatexTextBox box, UiStrings strings);
}
```

`LatexEditorCommand` stays `internal static class` in `CorrectEqn.Commands` (`Commands/LatexEditorCommand.cs`) with
`Show`, `ReadEquation`, `WouldCutComment` and `ReadCheckInputs` unchanged (`tools/word-checks/Test-EditorComments.ps1`
calls `ReadEquation` by reflection under that type name).

### 3.2 Behavioral contract

No change. In particular:

- `LatexTextBox.WndProc` becomes:
  `composition.Enter(m.Msg); try { base.WndProc(ref m); composition.Handled(m.Msg); } finally { composition.Exit(); }`
  — the same order as today: the depth is increased before the sample is taken (the sample's own `SendMessage`
  re-enters `WndProc`), `WM_IME_STARTCOMPOSITION` sets the flag before the base call, `WM_IME_ENDCOMPOSITION` clears
  it only after the base call returned normally, and the depth and sample are restored in `finally`.
- `ImeCompositionState.IsComposing` equals today's `LatexTextBox.IsComposing` for every state: the query delegate
  includes the `IsHandleCreated` check, which today guards the whole expression; with no handle, the flag and the
  sample are false (the sample is taken through the same delegate).
- `EditorContextMenu.Create` builds the same items in the same order with the same enabling and the same `Opening`
  handler; the text box keeps the menu in `ContextMenuStrip` and disposes it as today.
- The comments that explain the Word behaviour (TSF sends no composition messages; the brief 0 while a key is handled;
  `SendMessage` re-entering `WndProc`; AltGr; the cancelled menu and F10) move with the code they explain.

Exceptions, null, thread safety, ownership: unchanged.

### 3.3 Structure

New files (folder `CorrectEqn/Editor/`, each added to `CorrectEqn/CorrectEqn.csproj` as a one-line
`<Compile Include="Editor\….cs" />` item next to the `Commands\LatexEditorCommand.cs` item; the csproj keeps its
format and has no final newline):

| File | Content |
|---|---|
| `Editor/EditorWindow.cs` | `EditorWindow`, moved |
| `Editor/LatexTextBox.cs` | `LatexTextBox`: RichEdit class, constructor, `Dispose`, `WndProc`, `ProcessCmdKey`, paste, `OnKeyPress`, `TryApplyEdit`, the `EM_GETIMECOMPMODE` query |
| `Editor/ImeCompositionState.cs` | `ImeCompositionState` |
| `Editor/EditorShortcuts.cs` | `EditorShortcuts.IsBlocked` |
| `Editor/EditorContextMenu.cs` | `EditorContextMenu.Create` |

Permitted edits to moved code (and no others):

- type headers and access modifiers as in 3.1; `this.`-qualified calls that become calls on `box` in
  `EditorContextMenu` (`box.Undo`, `box.IsComposing`, …);
- `IsBlockedShortcut(keyData)` → `EditorShortcuts.IsBlocked(keyData)`;
  `CreateEditorMenu(UiStrings.Current)` → `EditorContextMenu.Create(this, UiStrings.Current)`;
- the composition fields and `IsComposing` body replaced by an `ImeCompositionState` field as in 3.2;
- `using` directives each file needs, and nothing else.

`LatexEditorCommand.cs` keeps the command and gains `using CorrectEqn.Editor;`; its unused `using` directives go.

Other files:

- `tools/checks/Test-EditorTextBox.ps1`: the type name `CorrectEqn.Commands.LatexEditorCommand+LatexTextBox` becomes
  `CorrectEqn.Editor.LatexTextBox`. Nothing else in the script changes.
- `docs/DEVELOPMENT.md`:
  - folder table, after the `CorrectEqn/Conversion/` row: `| \`CorrectEqn/Editor/\` | The LaTeX editor's window and
    text box |`; the `CorrectEqn/Commands/` row stays as it is (the editor command stays there);
  - file table: the `CorrectEqn/Commands/LatexEditorCommand.cs` row becomes "LaTeX editor command: checks the
    target, reads an edited equation and opens the editor window"; after it, five rows:
    `CorrectEqn/Editor/EditorWindow.cs` "LaTeX editor window: buttons, live error check, closing and insertion",
    `CorrectEqn/Editor/LatexTextBox.cs` "The editor's RichEdit 4.1 text box: keys, brace and indent edits, plain paste",
    `CorrectEqn/Editor/ImeCompositionState.cs` "Whether an IME composition is open in the text box, inside Word (TSF) and outside",
    `CorrectEqn/Editor/EditorShortcuts.cs` "Ctrl shortcuts the text box blocks",
    `CorrectEqn/Editor/EditorContextMenu.cs` "The text box's context menu".
- README: no change.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2; Windows Forms; legacy (non-SDK) add-in csproj.
- Dependencies: none new.
- Do not modify: `CorrectEqn.Core` and its tests; `UiStrings`; `ThisAddIn.cs` (it calls `LatexEditorCommand.Show`,
  which keeps its name); `tools/word-checks/`; generated files (`ThisAddIn.Designer.*`, `Properties/*`); the signing
  settings in `CorrectEqn.csproj`.
- Conventions: every new file as `CorrectEqn/Commands/LatexEditorCommand.cs`: UTF-8 without BOM, CRLF line endings,
  first line `#nullable enable`; follow `.editorconfig`;
  `dotnet format` reports no changes. Code and comments in English.
- Design rules (docs/DEVELOPMENT.md): a new folder only for an area with at least two files (five here); the
  LaTeX editor's text box rule (no reads during a composition) is unchanged by construction; do not edit generated
  files.
- Existing tests whose expectations change: none. `Test-EditorTextBox.ps1` changes only its type name; all its 65
  cases and all other tests pass unchanged.

## 5. Non-goals

- Any change of behaviour, wording, strings or comments' meaning.
- Moving `ReadEquation`, `WouldCutComment` or `ReadCheckInputs` out of `LatexEditorCommand`.
- Splitting `EditorWindow` further (the live check stays in it).
- New tests, renamed members other than those in 3.1, or tidying code that is only moved.
- Syntax highlighting or other editor features.

## 6. Implementation freedom

- Order of members inside each file, as long as each member's body is unchanged apart from 3.3.
- Names of private fields that hold the `ImeCompositionState` and the query delegate.

## 7. Acceptance criteria

Expected values of A6 come from the probe runner of task 20261221-editor-richtext (`t:\frac{a|u|r`) against the
Release build of main 8f2c1f1; A1 and A2 from the validation run of 8f2c1f1.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `tools/checks/Test-EditorTextBox.ps1 -Configuration Release` | `65 passed, 0 failed`, exit code 0 (as on main 8f2c1f1) | R1, R3 | Automated (script) |
| A2 | Section 8 | All commands succeed; Core 4181 and Update 77 tests pass (as on main 8f2c1f1) | R1 | Automated |
| A3 | `git diff -M --color-moved=dimmed-zebra main` | Apart from the edits listed in 3.3, all removed lines of `LatexEditorCommand.cs` reappear unchanged in the new files | R2 | Review (Claude) |
| A4 | docs/DEVELOPMENT.md, csproj | The rows and items of 3.3 | R3 | Review (Claude) |
| A5 | Close every Word window, start Word, open a new blank document, press **挿入 → LaTeX → LaTeX エディタ**. Set the IME to Microsoft IME and the input mode to 「あ」 (any way). Without clicking, type `kanji`; right-click on 「かんじ」; press **Shift+F10** three times; press **Space**, then **Enter**. Set the input mode off (any way); type `\foo`; wait two seconds | After the right-click and each **Shift+F10**: no menu, 「かんじ」 still uncommitted (underlined), the pointer over the text box stays the text cursor. **Space** converts 「かんじ」 and no window menu opens. After the wait, the line under the text box shows a message that starts with `1 行` | R1 | Manual |
| A6 | Close every Word window, start Word, open a new blank document, press **挿入 → LaTeX → LaTeX エディタ**. Without clicking, type `\frac{a`; press **Ctrl+Z** once, then **Ctrl+Y** once; right-click the editor's text box | After `\frac{a` the editor's text is `\frac{a}` with the caret before `}`. After **Ctrl+Z**: `\frac{}`. After **Ctrl+Y**: `\frac{a}`. The menu lists 元に戻す, やり直し, 切り取り, コピー, 貼り付け, 削除, すべて選択 | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Codex cannot run MSBuild, so it cannot run `Test-EditorTextBox.ps1` against a new build; Claude runs it. A5 and A6
are checked by the human in Word.

## 9. Open questions

-
