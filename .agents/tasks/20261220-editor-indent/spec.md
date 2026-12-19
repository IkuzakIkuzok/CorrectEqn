# Indentation keys in the LaTeX editor

- Status: Approved
- Task ID: 20261220-editor-indent
- Branch: agents/editor-indent

---

## 1. Objective

In the LaTeX editor, Tab moves the focus to the buttons and Enter starts every line at column 0, so indenting an
environment's body is manual work. Make the editor indent like a common code editor: Tab and Shift+Tab indent and
unindent by two spaces, Enter keeps the current line's indentation, and Enter between `\begin{…}` and its `\end{…}`
(as end completion leaves them) puts the `\end` on its own line with an indented empty line in between.

## 2. Requirements

- R1: Tab inserts two spaces at the caret, or indents every line of a selection by two spaces (3.2).
- R2: Shift+Tab removes one level of indentation from the caret's line or from every line of a selection (3.3).
- R3: Enter starts the new line with the current line's indentation (3.4).
- R4: Enter between `\begin{X}` (and its arguments) and `\end{X}` splits them over three lines with the middle one indented (3.5).
- R5: Ctrl+Tab and Ctrl+Shift+Tab move the focus as Tab and Shift+Tab did (3.6).
- R6: The READMEs describe the keys (3.7).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Terms and structure

- Text is the text box's text; a **line break** is `\n`, optionally preceded by `\r`; inserted line breaks are
  `\r\n` (the text box's own). A **line** is the text between line breaks; its **indentation** is its leading run of
  spaces and tabs.
- The **selection** is (start, length); it is **empty** when the length is 0. A non-empty selection's
  **affected lines** are the lines from the one containing the start to the one containing the end, leaving out
  the last one when the end is at its column 0 and it is not the first.
- An **indent unit** is two spaces.
- The text logic is in CorrectEqn.Core: a new `public static class EditorIndent` with
  `public static BraceEdit? Tab(string text, int selectionStart, int selectionLength)`,
  `public static BraceEdit? ShiftTab(string text, int selectionStart, int selectionLength)` and
  `public static BraceEdit? Enter(string text, int selectionStart, int selectionLength)`. They return one
  replacement and the selection after it (the existing `BraceEdit` type, unchanged), or null for no change; argument
  checks as in `BraceCompletion.Apply` (`ArgumentNullException`, `ArgumentOutOfRangeException`).
- The add-in's `LatexTextBox` applies the edit as it applies brace completion: select the replaced range, set the
  selected text, then set the selection.

### 3.2 Tab

- Empty selection: an indent unit is inserted at the caret; the caret is after it.
- Non-empty selection (within one line or across lines): an indent unit is inserted at the start of every affected
  line that is not empty (length 0 lines are left as they are). The selection afterwards runs from the start of the
  first affected line to the end of the last affected line (before its line break). When every affected line is
  empty, nothing changes (null).

| Text (`|` caret, `[…]` selection) | After Tab |
|---|---|
| `a|b` | `a  |b` |
| `a[bc]d` | `[  abcd]` |
| `[a⏎b]` | `[  a⏎  b]` |
| `x[a⏎b]c` | `[  xa⏎  bc]` |
| `[a⏎⏎b]` | `[  a⏎⏎  b]` |
| `[a⏎]b` | `[  a]⏎b` |

(⏎ is `\r\n`.)

### 3.3 Shift+Tab

- Lines: the affected lines of a non-empty selection; for an empty selection, the line containing the caret.
- From each line: a leading tab is removed if the line starts with a tab; otherwise up to two leading spaces.
- No line changes → no edit (null); the key still does nothing else (the focus does not move).
- Non-empty selection: the selection afterwards is the whole affected lines, as for Tab. Empty selection: a caret
  inside the removed characters moves to the line start; a caret after them moves left by the number removed.

| Text | After Shift+Tab |
|---|---|
| `    a|b` | `  a|b` |
| `  a|b` | `a|b` |
| ` |ab` | `|ab` |
| `\t\ta|` (two tabs) | `\ta|` |
| `a|b` | unchanged |
| `[  a⏎    b]` | `[a⏎  b]` |
| `[ a⏎b]` | `[a⏎b]` |
| `  a[b]c` | `[abc]` |

### 3.4 Enter

The selection is replaced with a line break followed by the indentation of the line containing the selection start,
cut at the selection start when the selection start is inside that indentation. The caret is after the inserted
text. Enter without modifiers only; Ctrl+Enter still inserts the LaTeX, and Shift+Enter and Alt+Enter are unchanged.

| Text | After Enter |
|---|---|
| `  ab|` | `  ab⏎  |` |
| `  a|b` | `  a⏎  |b` |
| `␣|␣a` (two spaces, caret after the first) | `␣⏎␣|␣a` |
| `ab|` | `ab⏎|` |
| `  a[b⏎  c]d` | `  a⏎  |d` |

### 3.5 Enter between `\begin{X}` and `\end{X}`

Applies instead of 3.4 when, in the text with the selection removed, the caret position P is

- directly followed by `\end{X}`, and
- directly preceded, on the same line, by `\begin{X}` followed by zero or more argument groups, each `{…}` or `[…]`
  with no line break and no further `{`/`}` or `[`/`]` of its own kind inside,

where X is the same name in both (letters, optionally followed by `*`), the `\begin` is not escaped (escaped means an odd
number of backslashes right before it, as `BraceCompletion` counts them), and no unescaped `%` precedes it on its line.

The selection is replaced with ⏎, I, two spaces, ⏎, I, where I is the indentation of that line (whole, not cut); the caret is
after the two spaces (on the middle line). The text after P (`\end{X}` and the rest) follows the second `I`.

| Text | After Enter |
|---|---|
| `\begin{align}|\end{align}` | `\begin{align}⏎  |⏎\end{align}` |
| `  \begin{pmatrix}|\end{pmatrix}` | `  \begin{pmatrix}⏎    |⏎  \end{pmatrix}` |
| `\begin{array}{cc}|\end{array}` | `\begin{array}{cc}⏎  |⏎\end{array}` |
| `\begin{array}[t]{cc}|\end{array}` | `\begin{array}[t]{cc}⏎  |⏎\end{array}` |
| `\begin{align*}|\end{align*}` | `\begin{align*}⏎  |⏎\end{align*}` |
| `\begin{align}`, then a selection `x`, then `\end{align}` | `\begin{align}⏎  |⏎\end{align}` |
| `\begin{matrix}a|\end{matrix}` | 3.4: `\begin{matrix}a⏎|\end{matrix}` |
| `\begin{matrix}| \end{matrix}` | 3.4 |
| `\begin{matrix}|\end{pmatrix}` | 3.4 |
| `\\begin{matrix}|\end{matrix}` | 3.4 (escaped) |
| `% \begin{matrix}|\end{matrix}` | 3.4 (comment) |

`\begin{…}` end completion itself is unchanged.

### 3.6 Focus keys

Tab and Shift+Tab in the text box no longer move the focus. Ctrl+Tab moves the focus to the next control
(**Insert**), Ctrl+Shift+Tab to the previous (**Close**), as Tab and Shift+Tab did. No other key changes
(Ctrl+Enter, Esc, Ctrl+A, brace completion, live check). Tab on the buttons moves the focus as before.

### 3.7 README

In the LaTeX Editor paragraph of `README.md`, after the sentence on `\end{…}` completion:

> **Tab** inserts two spaces at the cursor, or indents every selected line by two spaces, and **Shift+Tab** removes one
> level. **Enter** keeps the current line's indentation; between `\begin{…}` and its `\end{…}` it puts the
> `\end{…}` on its own line, with an indented line in between. **Ctrl+Tab** moves to the buttons.

`README.ja.md`, at the same place:

> **Tab** でカーソル位置に空白を 2 つ入れ（文字列を選択している場合は選択した各行を空白 2 つ分字下げし）、**Shift+Tab** で 1 段戻します。**Enter** は
> 現在の行の字下げを引き継ぎます。`\begin{…}` と対応する `\end{…}` の間で押すと、`\end{…}` を次の行に移し、間に
> 字下げした行を入れます。ボタンへは **Ctrl+Tab** で移動します。

## 4. Constraints

- Compatibility: .NET Framework 4.7.2; Windows Forms `TextBox`.
- Dependencies: none new.
- Do not modify: `BraceCompletion` and `BraceEdit` (reuse only); generated files (`ThisAddIn.Designer.*`,
  `Properties/*`); the signing settings in `CorrectEqn.csproj`.
- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Core` must not reference Office or VSTO assemblies; Core depends
  only on the BCL; tests use xUnit only. Code and comments are in English. User-facing strings live in the add-in's
  string table (no new strings are expected).
- Conventions: keep each file's encoding and line endings; `CorrectEqn.csproj` is in the legacy format (one-line
  items, no final newline) if it needs a new item.
- Existing checks whose expectations change: none (`BraceCompletionTests` unchanged; README sentences are prose
  outside the checked sections).

## 5. Non-goals

- Undo beyond the text box's own (the text box's undo after these edits behaves as after brace completion).
- Tab stops (Tab always inserts two spaces), converting tabs to spaces, trimming trailing spaces, unindenting when
  typing `\end`, tab to the next `&`.
- A setting for the indent width.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the text box receives the keys (`AcceptsTab`, `ProcessCmdKey`, `OnKeyDown`, `IsInputKey`), as long as 3.6 holds.
- Internal helpers in `EditorIndent`.

## 7. Acceptance criteria

Automated: xUnit tests in `CorrectEqn.Core.Tests/EditorIndentTests.cs` for every row of the tables in 3.2–3.5
(exact resulting text and selection), plus: `\n` line breaks without `\r`, a Shift+Tab over several lines where only some
lines change, Shift+Tab with a tab followed by spaces (only the tab is removed), and the argument checks.

Manual cases. Every manual case starts the same way: close every Word window, start Word, open a new blank document,
press **挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first.
"The editor's text" is what the editor's text box shows; `⏎` is a line break and `␣` a space.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Section 8 | Every command passes | all | Automated |
| A2 | Type `a`, press Tab, type `b` | The editor's text is `a␣␣b`; the editor's text box still has the caret (the buttons do not have the focus) | R1 | Manual |
| A3 | Type `a`, Enter, `b`; press Ctrl+A; press Tab | The editor's text is `␣␣a⏎␣␣b` | R1 | Manual |
| A4 | Type `ab`, press Shift+Left (selects `b`), press Tab, then type `c` | The editor's text is `c` (the indented line `␣␣ab` was selected and typing replaced it) | R1 | Manual |
| A5 | Type Space ×4, `a`; press Shift+Tab; type `b` | The editor's text is `␣␣ab` | R2 | Manual |
| A6 | Type Space ×2, `a`, press Enter, type `b` | The editor's text is `␣␣a⏎␣␣b` | R3 | Manual |
| A7 | Type `\begin{align}` (end completion adds `\end{align}` after the caret), press Enter, type `x` | The editor's text is `\begin{align}⏎␣␣x⏎\end{align}` | R4 | Manual |
| A8 | Type `\begin{align}`, press Enter, type `x=1`, then press Ctrl+Enter | The editor closes; the document has a display equation `x=1` with the number `(1)` | R4 | Manual |
| A9 | Type `$y$`, press Ctrl+Tab, then press Space | The editor closes; the document has the inline equation `y` | R5 | Manual |
| A10 | Type `x`, press Ctrl+Shift+Tab, then press Space | A message box titled 「CorrectEqn」 asks 「入力した内容は失われます。エディタを閉じますか？」 | R5 | Manual |
| A11 | `README.md` and `README.ja.md` | The sentences of 3.7; `ReadmeConsistencyTests` passes | R6 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A2–A10 by the human.

## 9. Open questions

-
