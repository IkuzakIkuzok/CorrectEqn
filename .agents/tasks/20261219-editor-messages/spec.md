# Messages worded for the LaTeX Editor

- Status: Draft  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-editor-messages
- Branch: agents/editor-messages

---

## 1. Objective

The LaTeX Editor inserts through the paste code, so some of its messages talk about selecting or pasting
(「変換する LaTeX が選択されていません。」, 「…貼り付けてください。」). The editor gets its own wording for the four
messages that assume another command, in its status line and in its insertion messages; **Paste LaTeX** gets its
own wording for empty LaTeX and for a display equation in a paragraph with a shape's anchor. Success: no message seen in the editor asks to select or paste, and every other message
of every command is unchanged.

## 2. Requirements

- R1: Each message of 3.2's table is chosen by the command the text comes from: **LaTeX → Equation** (selection),
  **Paste LaTeX** (clipboard) or the LaTeX Editor (editor).
- R2: The editor's status line and its Ctrl+Enter / Insert messages use the editor wording.
- R3: Every message not in 3.2's table, and every table entry marked "unchanged", is byte-for-byte as today.
- R4: The Word scripts' entry point `LatexSelectionConverter.Paste(Word.Application, string)` keeps its signature and
  stays a clipboard paste.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No public API (add-in types are internal). New internal members:

```csharp
// CorrectEqn/LatexOrigin.cs (new add-in file): where the LaTeX of an insertion comes from.
internal enum LatexOrigin { Selection, Clipboard, Editor }

// LatexSelectionConverter: the editor's insertion. Paste(application, text) stays, with LatexOrigin.Clipboard.
internal static bool InsertFromEditor(Word.Application application, string text);

// ConversionTarget: the origin chooses the wording of the blocked-caret refusal.
internal static string CheckInsertionTarget(Word.Range range, LatexOrigin origin);

// LatexErrorText: the bool paste parameter becomes the origin.
internal static string Describe(LatexConversionException exception, string source, LatexOrigin origin);
internal static string Message(LatexConversionException exception, LatexOrigin origin);
```

`InsertFromEditor` behaves exactly as `Paste` does today, except for the wording of 3.2. `ConvertOrPaste` takes the
origin instead of deriving `paste` from a null clipboard text; every place that used `paste` uses
`origin != LatexOrigin.Selection` (the paste behaviour, such as the caret-to-paragraph range of a display paste, is
the same for the clipboard and the editor).

### 3.2 Behavioral contract

The messages and their wording by origin (Japanese / English). "unchanged" means today's string.

| Situation | Selection | Clipboard | Editor |
|---|---|---|---|
| `LatexErrorKind.Empty` (e.g. `$$$$`, `$ $`) | unchanged: 「変換する LaTeX が選択されていません。」 / "No LaTeX is selected." | new `PasteEmpty`: 「貼り付ける LaTeX がありません。」 / "There is no LaTeX to paste." | existing `EditorEmpty`: 「挿入する LaTeX を入力してください。」 / "Type the LaTeX to insert." |
| `LatexErrorKind.DisplayRequiresWholeParagraph` | unchanged (`DisplayRequiresWholeParagraph`) | unchanged (`PasteDisplayRequiresWholeParagraph`) | new `EditorDisplayRequiresWholeParagraph`: 「別行立て数式を挿入するには、空の段落にカーソルを置くか段落全体を選択してから、エディタを開いてください。」 / "To insert a display equation, place the cursor in an empty paragraph or select the whole paragraph before opening the editor." |
| Caret inside an equation, a field or at an end-of-row mark (`CheckInsertionTarget`) | — (not used) | unchanged (`PasteInsideEquationOrField`) | new `EditorInsideEquationOrField`: 「数式やフィールドの中には挿入できません。」 / "Cannot insert inside an equation or a field." |
| Display math in a paragraph with a shape's anchor | unchanged (`DisplayWithShapeAnchor`) | new `PasteDisplayWithShapeAnchor`: 「図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから貼り付けてください。」 / the English text of `DisplayWithShapeAnchor` | new `EditorDisplayWithShapeAnchor`: 「図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから挿入してください。」 / the English text of `DisplayWithShapeAnchor` |

- The editor's status line formats `LatexErrorText.Message(reading.Error, LatexOrigin.Editor)`.
- `LatexEditorCommand.Show` calls `CheckInsertionTarget(range, LatexOrigin.Editor)`; the Paste LaTeX button's path
  calls it with `LatexOrigin.Clipboard`.
- The DebugLog lines keep their text (`Paste: selection …` for both the clipboard and the editor).
- Exceptions, null handling, threading: unchanged.

### 3.3 Structure

- Add-in only: `LatexOrigin.cs` (new; add `<Compile Include="LatexOrigin.cs" />` to `CorrectEqn/CorrectEqn.csproj`
  next to the other items, legacy format: one-line items, CRLF, BOM, no final newline), `LatexSelectionConverter.cs`,
  `ConversionTarget.cs`, `LatexErrorText.cs`, `LatexEditorCommand.cs`, `UiStrings.cs` (five new strings in both
  languages: `PasteEmpty`, `PasteDisplayWithShapeAnchor`, `EditorDisplayRequiresWholeParagraph`,
  `EditorInsideEquationOrField`, `EditorDisplayWithShapeAnchor`).
- `docs/DEVELOPMENT.md`: a project-layout row for `CorrectEqn/LatexOrigin.cs` ("Where the LaTeX of an insertion comes
  from: selection, clipboard or editor; chooses the wording of some messages").
- `tools/Test-PasteLatex.ps1`: the expected message of A29 (paste of three spaces) becomes
  `'There is no LaTeX to paste. /    ' + $marker`.
- README: no change (it quotes none of these messages).

## 4. Constraints

- Compatibility: net472. No new references or packages. Core does not change.
- Do not modify: Core, `EquationSource`, `tools/ConversionHarness.ps1`, the other Word scripts, generated files
  (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings, `docs/WORD-BEHAVIOR.md`,
  `.agents/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments.
- Design rules (docs/DEVELOPMENT.md):
  - User-facing strings live in the add-in's string table, in Japanese and English, not in Core.
  - Release builds have no `DebugLog` calls (`tools/Test-DebugLog.ps1`).
- Existing tests whose expectations change: `Test-PasteLatex.ps1` A29 only (above); its A28 reads the English
  shape-anchor text, which does not change. Its other cases, the other six
  Word scripts (they read the selection and clipboard messages), and all Core and Update tests pass unchanged.

## 5. Non-goals

- Rewording any other message of the selection or clipboard commands besides `PasteEmpty` and
  `PasteDisplayWithShapeAnchor`.
- Messages of the macro file, the Labels window, updates, or the close confirmation.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the origin reaches the shape-anchor branch and the error reporting inside `ConvertOrPaste`; private helper names.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Section 8, all seven Word scripts, with `Test-PasteLatex.ps1` A29 changed as in 3.3 | All pass | R3, R4 | Automated |

Manual cases. Each starts the same way: close every Word window, start Word, open a new blank document. "Type"
means pressing the keys without clicking anywhere first. "Open the editor" means pressing
**Insert → LaTeX → LaTeX エディタ**. "Wait" means waiting one second without pressing anything. "The status line" is
the line between the editor's text box and its buttons.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A2 | Open the editor, type `$$$$`, wait | The status line reads 「1 行 3 文字目: 挿入する LaTeX を入力してください。」 | R2 | Manual |
| A3 | Open the editor, type `$$$$`, press Ctrl+Enter | An error message appears whose first line is 「挿入する LaTeX を入力してください。」 and whose second line is `$$⟨ここ⟩$$` | R2 | Manual |
| A4 | Click the document, set the input mode to 「A」 and type `see ` (with one trailing space). Open the editor, type `$$x$$`, wait | The status line reads 「1 行 3 文字目: 別行立て数式を挿入するには、空の段落にカーソルを置くか段落全体を選択してから、エディタを開いてください。」 | R2 | Manual |
| A5 | As A4, but press Ctrl+Enter instead of waiting | An error message appears whose first line is 「別行立て数式を挿入するには、空の段落にカーソルを置くか段落全体を選択してから、エディタを開いてください。」 and whose second line is `$$⟨ここ⟩x$$` | R2 | Manual |
| A6 | Open the editor, type `$xyz$`, press Ctrl+Enter (the caret is now right after the equation). Press ← twice, then open the editor | The editor does not open; a message 「数式やフィールドの中には挿入できません。」 appears | R2 | Manual |
| A7 | Press **挿入 → 図形 → 正方形/長方形** and drag on the page to draw a rectangle. Click the page outside the rectangle, press Ctrl+Home. Open the editor, type `\[a\]`, press Ctrl+Enter | A message 「図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから挿入してください。」 appears and the editor stays open | R2 | Manual |
| A8 | Open Notepad, type `$$$$`, press Ctrl+A, then Ctrl+C. Click Word's blank document and press **Insert → LaTeX → LaTeX を貼り付け** | An error message appears whose first line is 「貼り付ける LaTeX がありません。」 | R1 | Manual |
| A9 | Press **挿入 → 図形 → 正方形/長方形** and drag on the page to draw a rectangle. Click the page outside the rectangle, press Ctrl+Home. Open Notepad, type `\[a\]`, press Ctrl+A, then Ctrl+C. Click Word's document outside the rectangle, press Ctrl+Home, and press **Insert → LaTeX → LaTeX を貼り付け** | A message 「図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから貼り付けてください。」 appears | R1 | Manual |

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
Release build again. The `MSBuild` commands and the Word scripts are run by Claude. A2–A9 are checked by the human
with the Release build registered (restart Word after the build).

## 9. Open questions

- None.
