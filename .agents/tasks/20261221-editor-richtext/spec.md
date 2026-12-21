# Move the LaTeX editor to a RichTextBox with multi-level undo

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-editor-richtext
- Branch: agents/editor-richtext

---

## 1. Objective

The editor's text box is a Win32 edit control: one level of undo, and a second **Ctrl+Z** redoes. The human wants
more undo history, and later syntax highlighting and highlighting of matching brackets, which need a rich edit
control. This task moves the editor to a Windows Forms `RichTextBox` with its own multi-level undo and redo, and keeps everything else
the editor does today. Prototypes and checks are in probes/ (manual-results.md summarizes the human's checks).

## 2. Requirements

- R1: **Ctrl+Z** undoes changes one at a time (typing, the editor's aids, paste, cut, delete), up to the control's
  limit; **Ctrl+Y** and **Ctrl+Shift+Z** redo them; a new change clears what could be redone. The initial text of an
  edited equation is not undoable.
- R2: Every edit the editor makes (brace completion, wrapping, pair deletion, `\end` completion, Tab, Shift+Tab,
  Enter) gives the same text and selection as today, with line breaks counted as one character `\n` (3.2).
- R3: Paste (**Ctrl+V**, **Shift+Insert**, the context menu) inserts plain text only: no fonts, colors, pictures or
  objects.
- R4: Shortcuts that change formatting do nothing; standard editing and navigation keys, window keys
  (**Ctrl+Enter**, **Ctrl+Tab**, **Esc**), AltGr characters and every IME key keep working.
- R5: An IME composition is never committed or broken by the editor, inside Word too: nothing reads the text box while
  a composition is open, the live error check runs after it ends, and the editor keeps responding however long a
  composition stays open.
- R6: Right-clicking the text box shows a menu with Undo, Redo, Cut, Copy, Paste, Delete and Select All (not while a
  composition is open).
- R7: Opening an existing equation and closing the editor without a change does not ask whether to discard, also
  for an equation written over several lines.
- R8: The user guide describes undo, redo and plain paste; docs/DEVELOPMENT.md records the composition rule.
- R9: ASCII text stays in Consolas wherever it is (also right after Japanese text), so `\` is shown as a backslash;
  Japanese text is shown in a font that has its glyphs, without overlapping.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API changes. Core: `EditorIndent.NewLine` (internal) becomes `"\n"`. Add-in: `UiStrings` gains seven
abstract strings (3.3).

### 3.2 Behavioral contract

**Text box.** `LatexEditorCommand.LatexTextBox` derives from `System.Windows.Forms.RichTextBox` and creates a
RichEdit 4.1 control: `CreateParams` loads `msftedit.dll` (`LoadLibrary`, once) and sets `ClassName` to
`RICHEDIT50W`. There is no fallback: `msftedit.dll` is part of every Windows that runs .NET Framework 4.7.2; if
`LoadLibrary` fails, `CreateParams` throws `Win32Exception`, and the editor command's existing handler logs it and
shows the unexpected-error message (`Messages.Unexpected`), as for any failure to open the editor. The Windows Forms
default (RichEdit 3.0) is not used because there text set through `Text` keeps a Japanese font after the first Japanese character, and no language option
fixes that (probes/manual-results.md, Fonts). Settings:
`Multiline = true`, `AcceptsTab = false`, `WordWrap = false`, `ScrollBars = RichTextBoxScrollBars.Both`,
`DetectUrls = false`, `ImeMode = ImeMode.Off`; `MaxLength`, `ShortcutsEnabled`, `EnableAutoDragDrop` (false) and
`AllowDrop` (false) keep the `RichTextBox` defaults. There is no `AcceptsReturn` (Enter is handled in
`ProcessCmdKey` as today).

**Font.** The editor font stays Consolas 11 pt but is created with `gdiCharSet` 0 (ANSI_CHARSET):
`new Font("Consolas", 11, FontStyle.Regular, GraphicsUnit.Point, 0)` in `LatexEditorCommand` (today
`new Font("Consolas", 11)`, whose charset 1 makes RichEdit 4.1 type ASCII in its own Latin font, Calibri). The
language options (`EM_SETLANGOPTIONS`) keep their defaults: RichEdit gives Japanese characters a Japanese font that it
chooses (游ゴシック on the machine probed); the add-in names no Japanese font.

**Line breaks.** The control holds a line break as one character and its `Text` returns `\n`. `EditorIndent.NewLine`
becomes `"\n"`, so Enter inserts `\n` and the caret positions it returns match the control. `OmmlLatexWriter` uses the
same constant, so an edited equation's initial text uses `\n` and equals the control's `Text` after it is set
(R7). Core still accepts `\r\n` in its inputs. The text given to `InsertFromEditor` and the live check uses `\n`; Core
gives the same result and the same error line and column as for `\r\n` (probes/newline.ps1: four samples).

**Edits.** `TryApplyEdit` replaces the text with the `SelectedText` setter, which is undoable in a `RichTextBox`
(`Paste(string)` does not exist there). The rest of the method is unchanged.

**Keys.** `LatexTextBox.ProcessCmdKey`, in this order:

1. New, first: while `IsComposing`, **Shift+F10** and the Application key return true (see Context menu).
   As today: **Ctrl+A** select all; **Ctrl+Tab** / **Ctrl+Shift+Tab** move the focus; **Tab**, **Shift+Tab**,
   **Enter** through `EditorIndent`.
2. New: **Ctrl+V** and **Shift+Insert** paste plain text (below); **Ctrl+Shift+Z** calls `Redo()`. Each returns
   true.
3. `base.ProcessCmdKey` (the window's keys, such as **Ctrl+Enter**); true if it handled the key.
4. A blocked shortcut returns true without any action, so the control never sees it.
5. Anything else returns false and the control handles it (typing, navigation, **Ctrl+Z**, **Ctrl+Y**, **Ctrl+C**,
   **Ctrl+X**, **Ctrl+Insert**, **Shift+Delete**, **Ctrl+Backspace**, **Ctrl+Delete**, IME keys).

A blocked shortcut is a key with Control down and Alt up whose key code is a letter (`A`–`Z`), a digit (`D0`–`D9`), a
number-pad key (`NumPad0`–`Divide`, 0x60–0x6F) or a punctuation key (`OemSemicolon`–`Oemtilde`, 0xBA–0xC0, and
`OemOpenBrackets`–`OemBackslash`, 0xDB–0xE2), with or without Shift, except **Ctrl+A**, **Ctrl+C**, **Ctrl+X**,
**Ctrl+V**, **Ctrl+Y** (without Shift) and **Ctrl+Z** (with or without Shift). Keys with Alt (AltGr is Ctrl+Alt and
types characters on some layouts), function keys, Space, Backspace, Delete, Insert, navigation keys, modifier keys
alone, `ProcessKey` (0xE5, keys the IME is processing) and the IME keys are never blocked. Results of the prototype:
probes/result-prototype-v3-cmdkeys.txt.

**Plain paste.** **Ctrl+V**, **Shift+Insert** and the menu's Paste call `PastePlain(Clipboard.GetDataObject())`.
`internal void PastePlain(IDataObject? data)` (on `LatexTextBox`): if the control is not read-only and `data` holds
`DataFormats.UnicodeText` (with conversion), the selection is replaced (through `SelectedText`, one undo step) with
that string; otherwise (null, no text, only a picture, read-only) nothing happens and nothing is added to the undo
history. No other format (RTF, HTML, pictures, objects) is read. A clipboard that cannot be read
(`ExternalException`) does nothing; the exception is written with `DebugLog.Exception`. Line breaks in the pasted
text are stored by the control as one character, like typed ones.

**Context menu.** `LatexTextBox.ContextMenuStrip`: Undo, Redo, separator, Cut, Copy, Paste, Delete, separator,
Select All, with the strings of 3.3. When it opens: Undo enabled if `CanUndo`, Redo if `CanRedo`, Cut / Copy /
Delete if `SelectionLength > 0`, Paste if `Clipboard.ContainsText()`, Select All always. Cut, Copy and Select All call
the control's methods; Paste is the plain paste above; Delete sets `SelectedText = ""` (undoable). All are ignored
for a read-only control except Copy and Select All.

A right-click or the menu key (**Shift+F10**, the Application key) while a composition is open does not open the menu:
`Opening` is cancelled when `IsComposing` is true, before anything is read, and the composition stays as it is. The
user commits or cancels it first (Enter, Esc), then opens the menu. In Word the IME does not commit a composition on a
right-click (probes/manual-results.md, "IME inside Word"); the editor does not end a composition itself.
While a composition is open, `ProcessCmdKey` also takes **Shift+F10** and the Application key (`Keys.Apps`) and
returns true without any action, so they neither request the menu nor, once the menu is cancelled, leave F10 to put
the window into its menu mode (pointer switching to an arrow, Space opening the window's system menu; observed in A16
before this rule).

**IME composition.** `LatexTextBox.IsComposing` is true when either signal says a composition is open:

- the control has received `WM_IME_STARTCOMPOSITION` (0x010D) and not yet `WM_IME_ENDCOMPOSITION` (0x010E), tracked in
  `WndProc` (set before the base call, cleared after it): the IMM32 path, seen in a stand-alone window;
- `EM_GETIMECOMPMODE` (0x047A) returns a value other than `ICM_NOTOPEN` (0): the TSF path, which is the one inside
  Word. There no `WM_IME_STARTCOMPOSITION` / `WM_IME_ENDCOMPOSITION` arrives; the query returns `ICM_CTF` (5) while a
  composition is open and 0 otherwise, and asking it does not disturb the composition;
- the control is handling a message (in `WndProc`, including everything raised from inside it, such as
  `WM_CONTEXTMENU` and `Opening` raised while handling **Shift+F10**) and `EM_GETIMECOMPMODE` was not 0 when the
  outermost of the nested `WndProc` calls began. Inside Word the query briefly returns 0 while a key is handled during
  a composition (**Shift+F10**, **Alt**, sometimes a typed key) and 5 again right after; a value read at the top
  level (the timer of the live check, between messages) was never 0 during a composition (probes/manual-results.md,
  "Composition state inside Word"). `WndProc` therefore samples the query once when it is entered at depth 0, keeps a
  nesting depth, and clears the sample when the outermost call returns.

While a composition is open, no code reads `Text`, `TextLength`, `SelectionStart`, `SelectionLength`, `Rtf` or any
other content of the control. On the IMM32 path such a read commits the composition; inside Word it does not, but
every read raises `TextChanged` (twice) while the composition is open (probes/manual-results.md, "What breaks an IME
composition" and "IME inside Word").

The live check:

- `StartCheck`: if `IsComposing`, it reads nothing and restarts the 300 ms timer, so the check is tried again until
  the composition has ended (the end itself raises no event inside Word). There is no separate composition-end event.
- `FinishCheck`: when the text changed while the check ran (`version != revision`), it calls `ScheduleCheck()` (a new
  check 300 ms later), never `StartCheck()` directly. A check therefore never starts sooner than 300 ms after the
  last `TextChanged`, whatever raises it.

Key handlers need no check: keys the IME processes reach `ProcessCmdKey` as `ProcessKey` (observed with Microsoft IME
and ATOK), which matches none of the editor's keys.

**Undo.** The control's own undo: multi-level, limit left at the control's default (100 actions). Observed with the
prototype (probes/result-prototype-v3-spec-cases.txt): typing runs are one step each, each editor aid is one step, a
redo puts the caret after the redone text, and setting `Text` (the initial text) clears the history.

Exceptions, null, thread safety: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/Editor/EditorIndent.cs`: `NewLine = "\n"`. Nothing else in Core changes.
- `CorrectEqn/Commands/LatexEditorCommand.cs`: `LatexTextBox` as in 3.2 (the `LoadLibrary` declaration is a private
  `DllImport` in it, as is the `SendMessage` used for `EM_GETIMECOMPMODE`; no `imm32.dll` import); the editor font as
  in 3.2; `EditorWindow.StartCheck` and `FinishCheck` as in 3.2.
- `CorrectEqn/UI/UiStrings.cs`: new abstract strings and their Japanese / English values: `EditorMenuUndo` 元に戻す /
  Undo, `EditorMenuRedo` やり直し / Redo, `EditorMenuCut` 切り取り / Cut, `EditorMenuCopy` コピー / Copy,
  `EditorMenuPaste` 貼り付け / Paste, `EditorMenuDelete` 削除 / Delete, `EditorMenuSelectAll` すべて選択 / Select All.
- `tools/checks/Test-EditorUndo.ps1` → renamed (`git mv`) to `tools/checks/Test-EditorTextBox.ps1`, rewritten for 7.1:
  same mechanism (hidden control created by reflection, `WM_CHAR` for typing, `ProcessCmdKey` for keys), the control
  typed as `TextBoxBase` / `RichTextBox`, redo through `RichTextBox.Redo()` or the Ctrl+Shift+Z key, `PASS` / `FAIL`
  lines, a summary line, exit 1 on any failure. It never writes the clipboard; only U24 reads it.
- docs/DEVELOPMENT.md:
  - Validation block and tools table: the new script name; table text "Checks the LaTeX editor's text box (edits,
    undo and redo, blocked shortcuts) in a hidden control of the built add-in".
  - Design rules, a new bullet after the one on user-facing strings: "The LaTeX editor's text box is a
    `RichTextBox` holding a RichEdit 4.1 control, with Consolas created with ANSI_CHARSET so that ASCII stays in
    Consolas next to Japanese. While an IME composition is open (`WM_IME_STARTCOMPOSITION` outside Word,
    `EM_GETIMECOMPMODE` other than `ICM_NOTOPEN` inside Word, where the IME uses TSF), nothing reads its text,
    selection or formatting: outside Word such a read commits the composition, inside Word it raises `TextChanged`.
    Work done while the user types (the live check, and any later highlighting) waits until the composition ends and
    never reruns itself from `TextChanged` sooner than its delay. Check IME behaviour inside Word, not in a test
    window: the IME path differs."
- User guide, the LaTeX editor paragraph (replacing the sentence added for Issue #10):
  - docs/USAGE.md: "**Ctrl+Z** undoes changes one at a time, whether typed or made by these aids, and **Ctrl+Y** or
    **Ctrl+Shift+Z** redoes them. Pasting inserts the text without its formatting." (two lines, wrapped after
    `**Ctrl+Shift+Z**`, as in probes/prototype-v3.diff).
  - docs/USAGE.ja.md: 「**Ctrl+Z** で変更（入力したものも、これらの補助によるものも）を 1 つずつ元に戻し、**Ctrl+Y** または **Ctrl+Shift+Z** でやり直します。貼り付けでは、書式を除いた文字列だけが入ります。」
- README: no change.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2; Windows Forms; Windows PowerShell 5.1 for the script.
- Dependencies: none new.
- Do not modify: `BraceCompletion`, `BraceEdit`, `EditorIndent` other than `NewLine`, `OmmlLatexWriter`; generated
  files (`ThisAddIn.Designer.*`, `Properties/*`); the signing settings in `CorrectEqn.csproj`.
- Conventions: keep each file's encoding and line endings; follow `.editorconfig`; `dotnet format` reports no
  changes. Code and comments in English.
- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Core` must not reference Office or VSTO assemblies and depends only
  on the BCL; user-facing strings live in the add-in's string table in Japanese and English, not in Core; do not edit
  generated files. Tests use xUnit only.
- Existing tests whose expectations change: the 79 test cases listed in probes/core-tests-failing-with-lf.txt (a run
  of the full Core suite with only `NewLine = "\n"` changed): `EditorIndentTests.Enter`, `EnterSplitsEnvironment`,
  `EnterFallsBackToOneLineBreak`, `EnterAfterEndCompletionPlacesTypedTextInTheBody`, and in `OmmlLatexWriterTests`
  `CanonicalSpelling`, `DisplayNumbering`, `DisplayConstructs`, `SupportedAndNested`, `WordProbe`,
  `TopLevelDisplayArrayUsesAnUnnumberedEnvironment`, `WordSequenceWithLabelIgnoresTheDisplayedResult`. In each, only
  `\r\n` in expected writer or Enter output becomes `\n`, and `RoundTrip` splits lines on `"\n"`. Inputs that contain
  `\r\n` stay (Core still reads them). With the guide sentences of 3.3 applied, the documentation tests pass. All
  other tests pass unchanged.

## 5. Non-goals

- Syntax highlighting is not added in this task.
- Highlighting matching brackets (showing the partner of the bracket at the caret) is not added; this is unrelated
  to the existing brace completion, which stays as it is.
- No other formatting of the text (colors, fonts, styles).
- Changing which keys complete, wrap or indent, or what they produce other than the line break character.
- Drag and drop into the editor (not accepted today; stays off).
- Changing the undo limit, how the control groups typing into undo steps, or the selection after undo and redo.
- Word's own undo, and the insertion into the document.

## 6. Implementation freedom

- How the composition state and its end are exposed between `LatexTextBox` and `EditorWindow` (property and event,
  callback), and the names of private helpers.
- How the context menu is built and where its strings are read.
- Layout of `Test-EditorTextBox.ps1` (inline C# helper or PowerShell), as long as it meets 3.3 and shows no window.

## 7. Acceptance criteria

### 7.1 Check script cases

Each case starts from a new hidden text box. "Type" sends `WM_CHAR`; "press" calls `ProcessCmdKey`; "set text" uses
the `Text` setter; "select a, n" uses `Select(a, n)`; "undo" is `Undo()`; "redo" is `Redo()`. Texts use `⏎` for `\n`.
"`t` s,n" means the text is `t` with `SelectionStart` s and `SelectionLength` n; the script checks both.
Values from probes/result-prototype-v3-spec-cases.txt, probes/result-prototype-v3-cmdkeys.txt and
probes/result-font-binding-prototype-v3.txt (section "charset", gdiCharSet 0). The script creates the box with the
same font as the editor for every case.

| ID | Actions | Expected text and selection after each checked step |
|----|---------|----------------------------------------|
| U1 | type `x+y`; select 0, 3; type `(`; undo; redo | `(x+y)` 1,3; `x+y` 0,3; `(x+y)` 5,0 |
| U2 | type `a+b+c`; select 2, 1; type `[`; undo; redo | `a+[b]+c` 3,1; `a+b+c` 2,1; `a+[b]+c` 5,0 |
| U3 | type `x+y`; select 0, 3; type `{`; undo; redo | `{x+y}` 1,3; `x+y` 0,3; `{x+y}` 5,0 |
| U4 | type `\frac`; type `{`; undo; redo | `\frac{}` 6,0; `\frac` 5,0; `\frac{}` 7,0 |
| U5 | type `a{` (gives `a{}` 2,0); type Backspace; undo; redo | `a` 1,0; `a{}` 1,2; `a` 1,0 |
| U6 | type `\begin{cases` (gives `\begin{cases}` 12,0); type `}`; undo; redo | `\begin{cases}\end{cases}` 13,0; `\begin{cases}` 12,1; `\begin{cases}\end{cases}` 24,0 |
| U7 | type `  a`; press Enter; undo; redo | `  a⏎  ` 6,0; `  a` 3,0; `  a⏎  ` 6,0 |
| U8 | type `\begin{cases}` (gives `\begin{cases}\end{cases}` 13,0); press Enter; undo; redo | `\begin{cases}⏎  ⏎\end{cases}` 16,0; `\begin{cases}\end{cases}` 13,0; `\begin{cases}⏎  ⏎\end{cases}` 17,0 |
| U9 | type `ab`; press Tab; undo; redo | `ab  ` 4,0; `ab` 2,0; `ab  ` 4,0 |
| U10 | set text `a⏎b`; select 0, 3; press Tab; undo; redo | `  a⏎  b` 0,7; `a⏎b` 0,3; `  a⏎  b` 7,0 |
| U11 | set text `  a`; select 3, 0; press Shift+Tab; undo; redo | `a` 1,0; `  a` 0,2; `a` 0,0 |
| U12 | set text `\frac{a}{b}`; select 11, 0; undo | `\frac{a}{b}` 11,0, `CanUndo` false |
| U13 | type `ab`; press Enter; type `cd`; undo ×3; redo ×3 | after each undo `ab⏎` 3,0, `ab` 2,0, (empty) 0,0; after each redo `ab` 2,0, `ab⏎` 3,0, `ab⏎cd` 5,0 |
| U14 | type `ab`; press Enter; type `cd`; undo ×2; press Ctrl+Shift+Z ×2 | after the undos `ab` 2,0; each press returns true; after the presses `ab⏎` 3,0, `ab⏎cd` 5,0 |
| U15 | set text `x⏎\begin{cases}\end{cases}⏎y`; select 15, 0; press Enter; type `z` | `x⏎\begin{cases}⏎  ⏎\end{cases}⏎y` 18,0; `x⏎\begin{cases}⏎  z⏎\end{cases}⏎y` 19,0 |
| U16 | type `ab`; press Enter; type `cd`; undo; type `X`; redo | after `X`: `ab⏎X` 4,0; after redo: `ab⏎X` 4,0 |
| U17 | set text `x+y`; select 0, 3; press each of Ctrl+E, Ctrl+R, Ctrl+L, Ctrl+J, Ctrl+1, Ctrl+2, Ctrl+5, Ctrl+I, Ctrl+B, Ctrl+U, Ctrl+Shift+A, Ctrl+OemPlus, Ctrl+Shift+OemPlus, Ctrl+OemMinus, Ctrl+Shift+OemMinus, Ctrl+Shift+OemPeriod, Ctrl+Shift+Oemcomma, Ctrl+Shift+L, Ctrl+Shift+C, Ctrl+Shift+Y, Ctrl+NumPad1 (a new box for each) | each returns true; text `x+y`; `SelectionAlignment` Left |
| U18 | set text `x+y`; select 0, 3; press each of Ctrl+C, Ctrl+X, Ctrl+Z, Ctrl+Y, Ctrl+Left, Ctrl+Shift+Right, Ctrl+Home, Ctrl+End, Ctrl+Back, Ctrl+Delete, Ctrl+Insert, Shift+Delete, Ctrl+Space, ProcessKey, Ctrl+ProcessKey, Ctrl+Alt+D7, Ctrl+Alt+OemPlus, Ctrl+F6, F6, Ctrl+ControlKey, Ctrl+Shift+ShiftKey (a new box for each) | each returns false; text `x+y` |
| U19 | set the font to Consolas 11 with gdiCharSet 0; type `ab`, `漢`, `\c`; check each character's `SelectionFont.Name` | `a`, `b`, `\`, `c`: Consolas; `漢`: not Consolas |
| U20 | set the font as in U19; set text `p漢\q`; then select all, type Backspace, type `x漢y` | after the set: `p`, `\`, `q` Consolas, `漢` not Consolas; after the typing: `x`, `y` Consolas, `漢` not Consolas |
| U21 | set text `x`; select 0, 1; call `PastePlain` with a `DataObject` holding `abc` as UnicodeText and as RTF with bold red 16 pt `abc` (`{\rtf1{\fonttbl{\f0 Times New Roman;}}{\colortbl;\red255\green0\blue0;}\f0\fs32\b\cf1 abc}`); undo | `abc` 3,0, and `Rtf` has one font entry, no `\colortbl`, no `\b `; after undo `x` 0,1 |
| U22 | set text `x`; select 0, 1; call `PastePlain` with a `DataObject` holding only a 4×4 `Bitmap`; then with `null` | `x` 0,1 after each; `CanUndo` false; `Rtf` has no `\pict` |
| U23 | call `PastePlain` with a `DataObject` holding `a\r\nb` as UnicodeText; undo | `a⏎b` 3,0; after undo (empty) 0,0 |
| U24 | set text `x`; select 0, 1; press Ctrl+V; new box, same steps with Shift+Insert (reads the user's clipboard, never writes it) | each returns true; `Rtf` has no `\colortbl`, `\pict` or `\object` |

### 7.2 Cases

Common start for the manual cases unless a case says otherwise: close every Word window, start Word, open a new blank
document, press **挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first (the
editor's text box has the keys when the editor opens, with the input mode off). "The editor's text" is what the
editor's text box shows. "Wait" means two seconds without input.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | 7.1 U1–U24 | `tools/checks/Test-EditorTextBox.ps1 -Configuration Release` prints `PASS` for every case and exits with 0 | R1, R2, R4, R9 | Automated (script) |
| A2 | Core tests | The 79 cases of section 4 pass with `\n`; all other tests pass unchanged | R2, R7 | Automated |
| A3 | Existing tests and checks (section 8) | All pass | R2 | Automated |
| A4 | Type `ab`, press **Enter**, type `cd`. Press **Ctrl+Z** three times, then **Ctrl+Y** three times, then **Ctrl+Z** once and **Ctrl+Shift+Z** once | After each **Ctrl+Z**: `ab` and an empty second line; `ab`; empty. After each **Ctrl+Y**: `ab`; `ab` and an empty second line; `ab` / `cd` on two lines. After the last two keys: `ab` / `cd` on two lines | R1 | Manual |
| A5 | Start: close every Word window, start Word, open a new blank document, type `abc`, select it, make it bold and red (any way), press **Ctrl+C**, press **挿入 → LaTeX → LaTeX エディタ**. Press **Ctrl+V**; press **Shift+Insert**; right-click the editor's text box and choose **貼り付け** | The editor's text is `abcabcabc`, all in the same fixed-width font as text typed in the editor, black, not bold, same size | R3, R6 | Manual |
| A5b | Start: close every Word window, start Word, open a new blank document, insert any picture (**挿入 → 画像**), click the picture, press **Ctrl+C**, click below the picture, press **挿入 → LaTeX → LaTeX エディタ**. Type `x`; press **Ctrl+V**; press **Shift+Insert** | The editor's text stays `x`; no picture appears | R3 | Manual |
| A6 | Type `x+y`, press **Ctrl+A**, then **Ctrl+E**, **Ctrl+R**, **Ctrl+2**, **Ctrl+I**, **Ctrl+Shift+>** | The editor's text stays `x+y`, left-aligned, single-spaced, upright, same size | R4 | Manual |
| A7 | Set the IME to Microsoft IME and the input mode to 「あ」 (any way). Type `kanji`; wait. Press **Space**, then **Enter**. Type `test`; press **Space** twice; wait. Press **Esc** once at a time, waiting a second after each, and stop as soon as no uncommitted text is shown | After the first wait, 「かんじ」 is shown, all of it uncommitted (underlined). After **Enter**, the first conversion candidate is committed, with no new line. After the second wait the conversion of `test` is still shown, uncommitted, and the editor responds. Each **Esc** steps the conversion back as in Notepad until no uncommitted text is left; the editor stays open, with no question shown | R5 | Manual |
| A8 | Set the IME to ATOK and the input mode to 「あ」 (any way). Type `kanji`; wait. Press **Space**, then **Enter**. Type `test`; press **Space** twice; wait. Press **Esc** once at a time, waiting a second after each, and stop as soon as no uncommitted text is shown | After the first wait, 「かんじ」 is shown, all of it uncommitted (underlined). After **Enter**, the first conversion candidate is committed, with no new line. After the second wait the conversion of `test` is still shown, uncommitted, and the editor responds. Each **Esc** steps the conversion back as in Notepad until no uncommitted text is left; the editor stays open, with no question shown | R5 | Manual |
| A9 | Set the input mode to 「あ」 (any way), type `kanji`, press **Space**, **Enter**; set the input mode off (any way); type `\foo`; wait | The line under the text box shows a message that starts with `1 行` | R5 | Manual |
| A10 | Type `alpha beta`; select `beta` (any way); right-click the editor's text box. Choose **切り取り**; right-click, **元に戻す**; right-click, **やり直し**; right-click, **貼り付け** | The menu lists 元に戻す, やり直し, 切り取り, コピー, 貼り付け, 削除, すべて選択. After 切り取り: `alpha `; after 元に戻す: `alpha beta`; after やり直し: `alpha `; after 貼り付け: `alpha beta` | R6 | Manual |
| A11 | Type `x`, press **Ctrl+Tab**, press **Space** | The editor closes and an inline equation `x` is inserted in the document | R4 | Manual |
| A12 | Start: close every Word window, start Word, open a new blank document, type `$\begin{pmatrix}a&b\\c&d\end{pmatrix}$`, select the whole line (any way), press **挿入 → LaTeX → LaTeX → 数式**, click inside the equation, press **挿入 → LaTeX → LaTeX エディタ**. Press **Esc** | The editor opens with four lines, the first `\begin{pmatrix}` and the last `\end{pmatrix}`; after **Esc** it closes without asking | R7 | Manual |
| A13 | docs/USAGE.md, docs/USAGE.ja.md, docs/DEVELOPMENT.md, `UiStrings` | The text of 3.3 | R6, R8 | Review (Claude) |
| A14 | Type `a`; set the input mode to 「あ」 (any way), type `kanji`, press **Space**, **Enter**; set the input mode off (any way); type `\frac{a}{b}` | 「漢字」 is drawn without overlapping characters; `\` is shown as a backslash, not `¥`; the first `a` and the `a` in `\frac{a}{b}` look the same, and `\frac{a}{b}` is in the same fixed-width font as the first `a` | R9 | Manual |
| A15 | Start: close every Word window, start Word, open a new blank document, type `$\text{漢字}\alpha$`, select the whole line (any way), press **挿入 → LaTeX → LaTeX → 数式**, click inside the equation, press **挿入 → LaTeX → LaTeX エディタ**. Press **Esc** | The editor shows `\text{漢字}\alpha` with `\alpha` in the same fixed-width font as `\text` and `\` shown as a backslash; after **Esc** it closes without asking | R7, R9 | Manual |
| A16 | Set the IME to Microsoft IME and the input mode to 「あ」 (any way). Type `kanji`; right-click on 「かんじ」 three times; press **Shift+F10** five times, waiting a second after each; press **Space**. Press **Enter**; right-click the editor's text box | After every right-click and every **Shift+F10**: no menu, 「かんじ」 still uncommitted (underlined), the mouse pointer over the text box stays the text cursor. Then pressing **Space** converts 「かんじ」 (no window menu opens). After **Enter** and the last right-click: the menu opens; the editor's text is the committed conversion | R5, R6 | Manual |
| A17 | Set the IME to Microsoft IME and the input mode to 「あ」 (any way). Type `kanji`, press **Space**, **Enter**. Type `test`, press **Space** twice; wait 10 seconds. Press **Esc** until no uncommitted text is left. Set the input mode off (any way); type `\foo`; wait | During the 10 seconds and after: the editor responds (the candidate list can be moved with the arrow keys). After the last wait the line under the text box shows a message that starts with `1 行` | R5 | Manual |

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

Codex cannot run MSBuild, so it cannot run `Test-EditorTextBox.ps1` against a new build; Claude runs it.
A4–A12, A5b and A14–A17 are checked by the human in Word.

## 9. Open questions

Resolved by the human on 2026-12-21: **Ctrl+Shift+Z** also redoes; the context menu has the seven items of 3.2; drag
and drop stays off.

Q4 resolved by the human on 2026-12-21: while a composition is open the context menu does not open (3.2).
