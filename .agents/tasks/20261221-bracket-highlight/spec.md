# Highlight matching brackets in the LaTeX editor, and copy and cut plain text

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-bracket-highlight
- Branch: agents/bracket-highlight

---

## 1. Objective

When the cursor is next to a bracket in the LaTeX editor, the bracket and its partner get a background colour, so
that the user sees which brackets belong together. `\left…` and `\right…` are matched with each other, apart from
ordinary brackets, and highlighted as a whole (command and delimiter). The highlight must never reach undo or redo,
the next typed character, the notifications the editor reacts to, an IME composition, or the clipboard: copy and cut
put plain text only. The mechanics were probed first (docs/WORD-BEHAVIOR.md, "Formatting characters in the editor's
text box"; probes/).

## 2. Requirements

- R1: With a collapsed selection, the bracket element next to the cursor and its partner have the highlight
  background; nothing else in the text has a background. With a non-empty selection, nothing has a background.
- R2: Ordinary brackets `{}` `()` `[]` and `\left`/`\right` pairs are found by the rules of 3.2.
- R3: Highlighting adds no undo step and does not discard what can be redone; undo and redo give the same text and
  selections as without it.
- R4: A typed or committed character never takes the highlight background, wherever the cursor came from, also
  when it is typed before the posted refresh has run.
- R5: Highlighting raises no `TextChanged` and no `SelectionChanged`, so it starts neither the live error check nor
  itself.
- R6: While an IME composition is open, highlighting neither reads nor changes the text box; it runs after the
  composition ends. Inside Word the composition stays uncommitted and has no background.
- R7: Copy and cut (**Ctrl+C**, **Ctrl+Insert**, **Ctrl+X**, **Shift+Delete**, the context menu's Cut and Copy) put
  only Unicode text on the clipboard. Cut deletes the selection as one undoable change. While a composition is open
  they read nothing and do nothing.
- R8: The user guide (USAGE.md, USAGE.ja.md) describes the highlight and plain copy; docs/DEVELOPMENT.md records the
  formatting rules.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
// CorrectEqn.Core/Editor/BracketMatch.cs (new)
namespace CorrectEqn.Core.Editor;

public sealed class BracketPair
{
    // The opening element (an ordinary opening bracket or a \left span) and the closing one; positions in the text.
    public int OpenStart { get; }
    public int OpenLength { get; }
    public int CloseStart { get; }
    public int CloseLength { get; }
}

public static class BracketMatch
{
    // The element at the caret and its partner, or null. ArgumentNullException for a null text,
    // ArgumentOutOfRangeException for a caret outside 0..text.Length.
    public static BracketPair? Find(string text, int caret);
}
```

The add-in's new types are internal (3.3). `LatexTextBox` gains, for the checks only:

```csharp
// Writes copied or cut data; the default puts it on the system clipboard (Clipboard.SetDataObject(data, true)).
// Tests replace it so that no check writes the user's clipboard.
internal Action<IDataObject> SetClipboard { get; set; }
```

### 3.2 Behavioral contract

**Elements** (`BracketMatch`). The text is read from its start, as the converter's lexer does
(`LatexLexer`, `LatexParser.ReadDelimiter`):

- `%` starts a comment to the end of the line (`LatexLexer.CommentEnd`): nothing in it is an element.
- `\` starts a control sequence (`LatexLexer.ControlSequenceEnd`: `\` and a run of letters, or `\` and one other
  character). So `\{`, `\}`, `\(`, `\)`, `\[`, `\]` and `\%` are not elements and do not start a comment, and
  backslash parity follows (`\\(` is `\\` then an ordinary `(`).
- `\left` and `\right` (exactly these names, so not `\leftarrow`) followed by a delimiter form one element, the
  **span**, from the `\` of the command to the end of the delimiter, including what lies between them. The delimiter
  is read as `ReadDelimiter` reads it: after `LatexLexer.SkipTrivia` (white space and comments), `.`, one of
  `LatexSymbols.SimpleDelimiters` (`( ) [ ] / |`), or a control sequence whose name is in `LatexSymbols.Delimiters`
  (`\{`, `\}`, `\langle`, `\|`, …). Without such a delimiter the command is not an element and reading goes on right
  after the command name (so in `\left{a}` the braces are ordinary).
- `\middle` followed by a delimiter (read the same way) is not an element, and its delimiter is not an ordinary
  bracket. Any other command, including `\bigl`, `\bigr` and the other sized-delimiter commands, is skipped by name
  only, so a bracket after it is ordinary.
- Every other `{`, `}`, `(`, `)`, `[`, `]` is an **ordinary** element of length 1.

**The element at the caret**, in this order: an element that ends at the caret; else a span that contains the caret
strictly inside; else an element that starts at the caret. If that element has no partner, the result is null (no
other element is tried).

**Partners.** Opening elements search forward, closing ones backward, counting nesting of their own kind:

- `{` and `}` count only braces.
- `(`/`)`, `[`/`]` and spans (`\left` opening, `\right` closing) count only their own kind and stay inside the brace
  group they are in: a brace that opens a nested group in the search direction is skipped together with its whole
  group (no partner for it → null); a brace that closes the current group in the search direction ends the search
  (null). Other kinds are ignored (`(a[b)c]` pairs `(`–`)` and `[`–`]`).
- A span's partner is the other span, whatever its delimiters (`\left(` … `\right]`, `\left.` … `\right|`).

Results (from the prototype run, probes/result-prototype-match.txt; `s+l` is start and length):

| Text | Caret | Result |
|---|---|---|
| `\frac{a}{b}` | 5, 6, 7, 8 | 5+1, 7+1 |
| `\frac{a}{b}` | 11 | 8+1, 10+1 |
| `\frac{a}{b}` | 4 | null |
| `(a)(b)` | 3 | 0+1, 2+1 |
| `((a))` | 1, 5 | 0+1, 4+1 |
| `[0,1)` | 0, 5 | null |
| `(a[b)c]` | 0 / 3 | 0+1, 4+1 / 2+1, 6+1 |
| `{(}a)` | 1 | 0+1, 2+1 |
| `(a{)}b)` | 0, 7 | 0+1, 6+1 |
| `{a(b}c)` | 2 | null |
| `\{a\}` | 0, 2 | null |
| `\\(a)` | 2, 5 | 2+1, 4+1 |
| `a%(b⏎(c)` | 2 / 5, 8 | null / 5+1, 7+1 |
| `\%(a)` | 2 | 2+1, 4+1 |
| `\left(a\right)` | 0, 3, 6, 7, 9, 14 | 0+6, 7+7 |
| `\left( a \right]` | 0 | 0+6, 9+7 |
| `\left.a\right\|` | 0 | 0+6, 7+7 |
| `\left\{a\right\}` | 0 | 0+7, 8+8 |
| `\left\langle a\right\rangle` | 0 | 0+12, 14+13 |
| `\left\| a \right\|` | 16 | 0+7, 10+8 |
| `\left(a\middle\|b\right)` | 0 | 0+6, 16+7 |
| `\left(a\middle(b\right)` | 14 | null |
| `\left(\left[a\right]\right)` | 0, 6 | 0+6, 20+7 |
| `\left(a)` | 0, 8 | null |
| `(\right)` | 0 | null |
| `\left{a}` | 5 / 0 | 5+1, 7+1 / null |
| `\leftarrow(a)` | 10 | 10+1, 12+1 |
| `\left (a\right )` | 0 | 0+7, 8+8 |
| `\left%c⏎(a\right)` | 0 | 0+9, 10+7 |
| `\right)(` | 7 | null |
| `\bigl(a\bigr)` | 5, 13 | 5+1, 12+1 |
| `{a⏎}` | 0, 4 | 0+1, 3+1 |
| `\left(\frac{a}{b}\right)` | 0 | 0+6, 17+7 |
| `{\left(a}\right)` | 1 | 0+1, 8+1 |
| (empty) | 0 | null |
| `a` | 1 | null |

(`⏎` is `\n`. In the table `\|` stands for `|` escaped for Markdown; the three texts are `\left.a\right|`,
`\left\| a \right\|` (LaTeX `\|` twice) and `\left(a\middle|b\right)`.)

**Highlighter** (`BracketHighlighter`, owned by `LatexTextBox`):

- Background: `#FFE38C` (TOM `BackColor` `0x8CE3FF`, a COLORREF). The text colour is unchanged. When
  `SystemInformation.HighContrast` is true, no highlight is applied (the clearing below still runs).
- Trigger: every `TextChanged` and `SelectionChanged` of the text box requests one refresh, posted with `BeginInvoke`
  (requests while one is pending are merged). No refresh is posted when the handle does not exist; a posted refresh
  does nothing after the control is disposed or its handle destroyed. No exception escapes.
- While a composition is open (`LatexTextBox.IsComposing`), a refresh reads and changes nothing and tries again
  100 ms later, until the composition has ended (a timer, disposed with the text box).
- **Synchronous step.** In the `SelectionChanged` handler itself, before posting the refresh, and only when no
  composition is open and no refresh or synchronous step is running: with `ENM_CHANGE` masked and undo suspended (as
  below), set `BackColor` of the ranges the last refresh highlighted (those still inside the text) to
  `tomAutoColor`, forget them, and, when the selection is collapsed, set the selection's `Font.BackColor` to
  `tomAutoColor`. This step reads only the selection length and the text length, never the text. Without it a
  character typed before the posted refresh takes the highlight (probe: docs/WORD-BEHAVIOR.md); painting comes after
  the posted refresh, so the cleared highlight does not flicker.
- A refresh, with `ENM_CHANGE` removed from the event mask (`EM_GETEVENTMASK` / `EM_SETEVENTMASK`) and between TOM
  `ITextDocument.Undo(tomSuspend)` and `Undo(tomResume)`, both restored in a `finally`:
  1. sets `BackColor` of the whole text (`Range(0, TextLength)`) to `tomAutoColor` and forgets the last ranges;
  2. when the selection is collapsed (and not high contrast) and `BracketMatch.Find(Text, SelectionStart)` gives a
     pair, sets `BackColor` of the range of each of its two elements to the highlight and remembers the two ranges;
  3. when the selection is collapsed, sets the selection's `Font.BackColor` to `tomAutoColor` (the format of the next
     typed character).
  Formats change only through TOM ranges (`EM_GETOLEINTERFACE` → `ITextDocument.Range`); the selection is never
  moved. Positions are those of `Text` (line breaks one character, `\n`), which are TOM's positions too (prototype
  P4, P5).
- A `COMException` from TOM (refresh or synchronous step) is logged with `DebugLog.Exception`; that step then
  leaves the formats as they are.
- Cost (prototype, hidden text box, `probes/result-prototype-typing-cost.txt`): one keystroke with its refresh took
  1.4 ms at about 900 characters, 1.5 ms at 4,600, 3.0 ms at 18,500 and 9.7 ms at 92,500 (a plain `RichTextBox`
  0.7–1.7 ms); most of it is clearing the whole text (`Find` 2.9 ms at 92,500). Accepted as it is.

**Copy and cut** (`LatexTextBox`):

- Order: every copy and cut path (the four keys and the two menu items) first checks `IsComposing`, which reads
  nothing from the text box (it is sampled at `WndProc` entry). While a composition is open the key returns true
  (handled) and nothing is read, written or put on the clipboard. Only after that check is the selection read.
  Inside Word these keys do not reach `ProcessCmdKey` during a composition at all (probe, docs/WORD-BEHAVIOR.md);
  the check covers the paths where they do. The context menu does not open during a composition (unchanged).

- **Ctrl+C** and **Ctrl+Insert**, and the context menu's Copy: with a non-empty selection, `SetClipboard` receives a
  `DataObject` whose only format is `DataFormats.UnicodeText` (`GetFormats(false)`), holding the selected text with
  each `\n` written as `\r\n`. With an empty selection nothing happens (the clipboard is not touched).
- **Ctrl+X** and **Shift+Delete**, and the context menu's Cut: as copy, then the selection is deleted as one change
  that **Ctrl+Z** undoes (the selection comes back selected, as the existing edits do). Not when the text box is read
  only. With an empty selection nothing happens.
- When `SetClipboard` throws `ExternalException`, it is logged with `DebugLog.Exception` and a cut deletes nothing.
- These keys return true from `ProcessCmdKey` (handled), so RichEdit's own RTF copy never runs.

Thread safety: UI thread only, as the rest of the editor.

### 3.3 Structure

- `CorrectEqn.Core/Editor/BracketMatch.cs` (new; uses `LatexLexer`, `LatexSymbols`) and
  `CorrectEqn.Core.Tests/BracketMatchTests.cs` (new).
- `CorrectEqn/Editor/BracketHighlighter.cs` (new, internal) and the TOM interop (`ITextDocument`, `ITextRange`,
  `ITextFont`; declared in the vtable order of the probes' `HighlightProbe.cs`) in it or in a new internal file
  under `CorrectEqn/Editor/`. New files are added to `CorrectEqn.csproj` as one-line `Compile` items next to the
  other `Editor\` items (the file keeps its layout: no final newline).
- `CorrectEqn/Editor/LatexTextBox.cs`: creates the highlighter; copy and cut; `SetClipboard`.
  `CorrectEqn/Editor/EditorContextMenu.cs`: Cut and Copy call the text box's new copy and cut.
- `tools/checks/Test-EditorTextBox.ps1`: new cases (7.1); U18 changes (section 4).
- docs/USAGE.md, editor paragraph: after `Pasting inserts the text without its formatting.` add
  `When the cursor is next to a bracket, the bracket and its partner are highlighted; \left… and \right… are matched with each other, as a whole. Copying and cutting also take the text only.`
  (with `\left…` and `\right…` in code spans). docs/USAGE.ja.md, same place, after
  `貼り付けでは、書式を除いた文字列だけが入ります。` add
  `カーソルが括弧の隣にあるときは、その括弧と対応する括弧に背景色が付きます。\left… と \right… は、通常の括弧とは別に、コマンド全体どうしで対応します。コピーと切り取りも文字列だけを扱います。`
  (with `\left…` and `\right…` in code spans).
- docs/DEVELOPMENT.md: in the editor bullet of the design rules, after `Check IME behaviour inside Word, not in a
  test window: the IME path differs.` add
  `Formatting in the text box (the bracket highlight) changes only TOM ranges, never the selection, between ITextDocument.Undo(tomSuspend) and Undo(tomResume) and with ENM_CHANGE masked; each refresh clears the whole text first, since undo and redo bring back old formats, and resets the format of the next typed character. Copy and cut put Unicode text only on the clipboard.`
  (identifiers in code spans). File table: after the `BraceCompletion.cs` row
  `| `CorrectEqn.Core/Editor/BracketMatch.cs` | Which brackets and \left/\right spans belong together in the editor |`;
  after the `EditorContextMenu.cs` row
  `| `CorrectEqn/Editor/BracketHighlighter.cs` | Background highlight of the matching brackets, through TOM |`
  (and the interop file's row if it is separate). The `Test-EditorTextBox.ps1` row becomes
  `Checks the LaTeX editor's text box (edits, undo and redo, blocked shortcuts, bracket highlight, plain copy) in a hidden control of the built add-in`.
- README: no change.

## 4. Constraints

- Compatibility: Core `net472` BCL only; the add-in is the legacy VSTO csproj.
- Dependencies: none new (TOM is declared with `ComImport`, no interop assembly).
- Do not modify: the editor's existing edits (`BraceCompletion`, `EditorIndent`), paste, the live check, the
  composition detection (`ImeCompositionState`), `EditorWindow` (the highlighter belongs to the text box), and
  generated files.
- Conventions: `.editorconfig`; `dotnet format` reports no changes; keep each file's encoding and line endings; code
  and comments in English.
- Design rules (docs/DEVELOPMENT.md): while a composition is open nothing reads the text box's text, selection or
  formatting; work done while the user types waits until the composition ends and never reruns itself from
  `TextChanged` sooner than its delay (the highlighter: `ENM_CHANGE` masked, 100 ms retry); check IME behaviour
  inside Word. Core holds the rules (`BracketMatch`), the add-in only applies them. No absolute local paths in
  tracked files.
- Existing tests whose expectations change (from the prototype of 3.1–3.2, 2026-12-21, reverted; probes/prototype.diff,
  probes/prototype-new-files.cs.txt; the second prototype with the synchronous step and the composition check,
  probes/prototype-v2.diff, changes no check further): `Test-EditorTextBox.ps1` gave 61 passed, 4 failed: U18 for Ctrl+C, Ctrl+X,
  Ctrl+Insert and Shift+Delete, which now return true. U18 drops these four keys (they move to H7); that is the only
  change to existing checks. The Core tests (4182 with the prototype's extra test) and the Release build passed.

## 5. Non-goals

- `\middle`, `\big…` pairs as their own kind, `\{`/`\}` pairs, `\begin`/`\end` pairs, `$`, `\(`/`\)`,
  `\[`/`\]`: not matched (a bracket after `\bigl` etc. is ordinary).
- Showing an unmatched bracket (nothing happens for now), other syntax highlighting, configurable colours, a
  high-contrast highlight.
- Drag and drop (unchanged), the context menu's Delete (unchanged).
- Performance work for very long texts (each refresh scans the whole text once).

## 6. Implementation freedom

- Internal structure of `BracketMatch` (as long as 3.2 and its table hold) and of the add-in classes.
- Where the TOM interop lives (one file or two).
- Test helpers.

## 7. Acceptance criteria

### 7.1 Check script cases (`tools/checks/Test-EditorTextBox.ps1`)

A new box for each case, as the existing cases. "Pump" means `Application.DoEvents()` until no refresh is pending
(at least once). "Backgrounds" means, per character, whether its TOM `Font.BackColor` is `0x8CE3FF`; "the pair's
characters" are those of `BracketMatch.Find(Text, SelectionStart)`. `SetClipboard` is replaced in every case that
copies or cuts.

| ID | Steps | Expected |
|----|-------|----------|
| H1 | type `\frac{a}{b}`; select 8, 0; reset the counters of `TextChanged` and `SelectionChanged`; pump | backgrounds exactly at 5 and 7; no `TextChanged`, no `SelectionChanged` during the pump; `CanUndo` true |
| H2 | as H1, then type `x` (before pumping again); check; pump | before the pump: `x` (position 8) has no background; after: backgrounds exactly at 9 and 11 (`\frac{a}x{b}`, caret 9) |
| H3 | type `(a)`; select 1, 1; pump | no character has a background |
| H4 | type `(a)`; pump; `EM_UNDO` once | text empty (the highlight added no undo step) |
| H5 | type `(a)`; press Home (`WM_KEYDOWN`); type `b`; `EM_UNDO`; select 3, 0; pump; `EM_CANREDO`; `EM_REDO`; pump | before the redo: text `(a)`, backgrounds exactly at 0 and 2, `EM_CANREDO` true; after: text `b(a)`, backgrounds exactly the pair's characters (none elsewhere) |
| H6 | set text `x⏎\left(a⏎\right)`; select 2, 0; pump | backgrounds exactly at 2–7 and 10–16 |
| H7 | for each of Ctrl+C, Ctrl+Insert: set text `(a)⏎b`; select 0, 5; press the key | returns true; `SetClipboard` called once with a `DataObject` whose `GetFormats(false)` is exactly `UnicodeText` and whose text is `(a)\r\nb`; text unchanged |
| H8 | for each of Ctrl+X, Shift+Delete: set text `x(a)`; select 1, 3; press the key; then `EM_UNDO` | returns true; `SetClipboard` once with `(a)` as in H7; text `x`, selection 1, 0; after the undo text `x(a)`, selection 1, 3 (as for a deleted selection in the current build, probe of 2026-12-21) |
| H9 | for each of Ctrl+C, Ctrl+X: set text `ab`; select 1, 0; press the key | returns true; `SetClipboard` not called; text `ab` |
| H10 | Ctrl+X with a `SetClipboard` that throws `ExternalException`; text `ab`, select 0, 2 | returns true; no exception; text `ab` |
| H11 | the context menu's Copy, then Cut (`PerformClick` on the items), text `ab`, selection 0, 2 | Copy: `SetClipboard` once with `ab`, text `ab`; Cut: `SetClipboard` once with `ab`, text empty |
| H12 | dispose the box with a refresh pending (type `(`, dispose, pump) | no exception |
| H13 | type `(a)`; pump; press Home, then Right (`WM_KEYDOWN`); type `y` without pumping | `y` (position 1) has no background; after a pump no character has a background (`(ya)`, caret 2) |
| H14 | type `(a)`; pump; select 1, 0; type `z` without pumping | `z` has no background |
| H15 | type `(a)`; pump; select 0, 1; type `w` without pumping | `w` has no background |
| H16 | type `(a)`; pump; `EM_UNDO`; `EM_REDO`; type `v` without pumping | `v` has no background |

### 7.2 Cases

Common start for the manual cases: close every Word window, start Word, open a new blank document, press
**挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first (the editor's text
box has the keys when it opens, with the input mode off). "Highlighted" means drawn on a pale yellow background.
"Wait" means two seconds without input.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | 7.1 H1–H16 and the existing U1–U24 (U18 as in section 4) | `tools/checks/Test-EditorTextBox.ps1 -Configuration Release` prints `PASS` for every case and exits with 0 | R1, R3–R5, R7 | Automated (script) |
| A2 | `BracketMatchTests`: every row of the table in 3.2 (each caret of a row is one case), the two argument exceptions | As in the table | R2 | Automated |
| A3 | Existing tests and checks (section 8) | All pass | — | Automated |
| A4 | Type `\frac{a}{b}`. Press **←** once | In the editor's text, the `{` and `}` around `b` are highlighted; no other character is | R1 | Manual |
| A5 | Type `\left(a\right)`. Press **Home** | `\left(` and `\right)` are highlighted, each as a whole (all its characters); `a` is not | R1, R2 | Manual |
| A6 | Type `(a)`. Press **Shift+Home** | No character is highlighted | R1 | Manual |
| A7 | Type `x{`. Set the input mode to 「あ」 (any way). Type `kanji`; wait. Press **Space**, then **Enter** | After the wait: 「かんじ」 is shown between `{` and `}`, all of it uncommitted (underlined) and not highlighted. After **Enter**: 「漢字」 (or the first candidate) is committed between the braces, not highlighted, and the `{` and `}` are highlighted | R4, R6 | Manual |
| A8 | Type `(a)`. Set the input mode to 「あ」 (any way). Type `kanji`; wait. Press **Space**, then **Enter** | After the wait: 「かんじ」 is shown after `)`, uncommitted (underlined) and not highlighted. After **Enter**: the committed text after `)` is not highlighted | R4, R6 | Manual |
| A9 | Type `(a)`. Press **Home**, **→**. Type `y`. Press **End**. Type `x` | The editor's text is `(ya)x`; `y` and `x` are not highlighted | R4 | Manual |
| A10 | Type `(a)`. Press **Home**. Type `x`. Press **Ctrl+Z**. Press **End**, then **Home**. Press **Ctrl+Shift+Z** | After **Ctrl+Z**: `(a)`. After **Ctrl+Shift+Z**: `x(a)` | R3 | Manual |
| A11 | Type `(a)`. Press **Ctrl+A**, **Ctrl+C**. Press **Esc**, then **はい** in the question. In the document, press **Ctrl+V** | The document shows `(a)` in the document's font (not the editor's fixed-width font), without a background | R7 | Manual |
| A12 | Type `(a)`. Press **Ctrl+A**, **Ctrl+X**. Press **Ctrl+Z**. Press **Ctrl+A**, **Shift+Delete**. Press **Esc**. In the document, press **Ctrl+V** | After **Ctrl+X**: the editor's text is empty. After **Ctrl+Z**: `(a)`. After **Shift+Delete**: empty, and **Esc** closes the editor without a question. The document shows `(a)` in the document's font, without a background | R7 | Manual |
| A13 | `BracketHighlighter`, `LatexTextBox`, `EditorContextMenu` | 3.2 as written (event mask and undo suspension restored in `finally`, the composition retry, high contrast, the selection never moved) | R1–R7 | Review (Claude) |
| A14 | USAGE.md, USAGE.ja.md, DEVELOPMENT.md | The sentences and rows of 3.3 | R8 | Review (Claude) |
| A15 | Type `(a)`. Press **Ctrl+A**, **Ctrl+C**, **End**. Set the input mode to 「あ」 (any way). Type `kanji`; wait. Press **Ctrl+C**, **Ctrl+Insert**, **Ctrl+X**, **Shift+Delete**, one at a time. Then press **Esc** once at a time, waiting a second after each, and stop as soon as no uncommitted text is shown. Press **Esc** again, then **はい** in the question. In the document, press **Ctrl+V** | After each of the four keys: 「かんじ」 is still shown after `(a)`, uncommitted (underlined), and the rest of the text is `(a)`. After the Esc presses the editor's text is `(a)`. The document shows `(a)` (the clipboard still holds what was copied before the composition) | R6, R7 | Manual |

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

Then A4–A12 and A15 by the human (Word closed before the build; the normal Release build registered).

## 9. Open questions

None. Decided on 2026-12-21 by the human: copy and cut plain text only; background highlight; nothing for an
unmatched bracket; `\left`/`\right` matched apart from ordinary brackets and highlighted as command plus delimiter;
`\middle` excluded. Chosen in this draft for the human's review: the colour `#FFE38C`, no highlight in high contrast,
brackets after `\bigl` etc. ordinary, the caret rule (ending at the caret first), the brace-group limit for `()`,
`[]` and spans, `\r\n` line breaks on the clipboard.
