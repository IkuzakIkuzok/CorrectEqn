# Underline the live check's error in the LaTeX Editor

- Status: Approved
- Task ID: 20261227-editor-error-underline
- Branch: agents/editor-error-underline

---

## 1. Objective

While the user types, the LaTeX Editor's status line shows the first conversion error and its line and character
(20261222-error-jump added the move to it). The text itself shows nothing, so the user has to count lines and
characters or press F8. A wavy underline under the token at the error, as in other editors, shows the place at a
glance. Its colours can be set in `editor.json` like the other colours, by name (the text box offers only 15 underline
colours; `docs/WORD-BEHAVIOR.md`, "Error underlines in the editor's text box").

## 2. Requirements

- R1: When the status line shows an error of the current text, the token at the error's position is underlined with a
  wavy line: red by default for an error, blue by default for text that converts only approximately.
- R2: The underline is removed by any change of the text, never appears on typed or pasted characters, never touches
  an open IME composition, and never enters the undo history.
- R3: `editor.json` items `errorUnderline` and `approximationUnderline` set the two colours by name; values not valid
  are ignored as other items are.
- R4: Nothing else changes (status line, F8, colours, copy, undo, completion).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core.Editor;

// The range to underline for an error at position in text, or null when nothing is underlined.
public static class LatexErrorMark
{
    public static (int Start, int Length)? Find(string text, int position);
}

public sealed class EditorAppearanceSettings
{
    // New: the RichEdit underline colour index (1-15) named by the item, or null when the item is missing,
    // null or not valid.
    public int? ErrorUnderline { get; }
    public int? ApproximationUnderline { get; }
}
```

### 3.2 Behavioral contract

**The range (`LatexErrorMark.Find`).** `text` must not be null (`ArgumentNullException`). With `p = position`:
- `p < 0` or `p >= text.Length`: null (an error at the end of the text, such as `x^`, is not underlined).
- `text[p]` is `\r` or `\n`: null.
- `text[p]` is `\`:
  - followed by an ASCII letter: `\` and the longest run of ASCII letters after it (`\alhpa*` gives `\alhpa`);
  - followed by any other character that is not `\r` or `\n`: `\` and that character (a surrogate pair counts as one
    character: 3 UTF-16 units);
  - else (`\` last, or before a line break): `\` alone.
- otherwise: the character at `p` (a high surrogate followed by a low surrogate: both units).

Positions are those of `EquationReading.ErrorPosition` (indexes of the editor's text). Values from
`EquationSource.Read(text, () => false, LatexMacros.Empty)` on main 63fb284 (2026-12-27, `probes/positions.ps1`), with
the range this rule gives:

| Text | Kind | ErrorPosition | Range (start, length) |
|---|---|---|---|
| `\alhpa + x` | Error | 0 | (0, 6) |
| `x \alhpa*` | Error | 2 | (2, 6) |
| `\,\alhpa` | Error | 2 | (2, 6) |
| `a}b` | Error | 1 | (1, 1) |
| `x^2^3` | Error | 3 | (3, 1) |
| `\\x` | Error | 0 | (0, 2) |
| `$x$ $y` | Error | 0 | (0, 1) |
| `a & b` | Error | 2 | (2, 1) |
| `\begin{foo}x\end{foo}` | Error | 0 | (0, 6) |
| U+1D465 `}` | Error | 2 | (2, 1) |
| `x^` | Error | 2 | null |
| `x^` LF | Error | 2 | null |
| `\frac{a}` | Error | 8 | null |
| `\color{blah}{x}` | Approximable | 0 | (0, 6) |
| `\sqrt[\uproot{2}3]{x}` | Approximable | 6 | (6, 7) |

**When the underline is shown.**
- The editor window underlines exactly when its status line shows an error message for the current text: in
  `FinishCheck`, when the check's revision is the current one and the reading has an error, after the status line is
  set. The range is `LatexErrorMark.Find(text, reading.ErrorPosition)`; null gives no underline.
- Colour: `EquationReadingKind.Approximable` uses the approximation colour; every other kind with an error (including
  an error with a correction offer) uses the error colour.
- If an IME composition is open at that moment, nothing is underlined for this check (the status line is still set);
  the next change of the text starts a new check.
- The underline is TOM `ITextFont.Underline = 8 | (index << 8)` (wavy, colour index) on the range, set suspended
  (`Undo(tomSuspend)` / `Undo(tomResume)`, `ENM_CHANGE` masked), through TOM ranges only, never the selection and never
  `EM_SETCHARFORMAT` (`docs/WORD-BEHAVIOR.md`: `EM_SETCHARFORMAT` enters the undo history). After setting it, the
  collapsed selection's underline is set to none (the insertion format).

**When it is removed.**
- On every change of the text (`TextChanged`, including undo, redo, paste, completion, find and replace): the whole
  text's underline is set to none before the next check, in the same refresh that clears the bracket highlight (the
  highlighter's refresh after `TextChanged`), suspended. Undo and redo can bring back underlined characters; the same
  clearing removes them.
- On every selection change, in the highlighter's synchronous step that already resets the insertion format's
  colours: the insertion format's underline is set to none, so a character typed at the caret is never underlined.
- Nothing is read or formatted while a composition is open (the highlighter's existing skip and retry apply).
- When the check finds no error, no underline remains (the text changed since the last underline, so it was cleared).

**Colours (`editor.json`).**
- Items `errorUnderline` (default `red`, index 6) and `approximationUnderline` (default `blue`, index 2).
- Value: a JSON string, compared exactly (lower case, no spaces), one of: `black` 1, `blue` 2, `aqua` 3, `cyan` 3,
  `lime` 4, `fuchsia` 5, `magenta` 5, `red` 6, `yellow` 7, `white` 8, `navy` 9, `teal` 10, `green` 11, `purple` 12,
  `maroon` 13, `olive` 14, `gray` 15 (the RichEdit underline colours, which are the CSS basic colours without
  `silver`; WORD-BEHAVIOR.md).
- Any other value (`Red`, `"#FF0000"`, `silver`, `grey`, `""`, a number) is not valid: the item is listed in
  `IgnoredItems` and the default is used, as for the other items. `null` is omitted, as for the other items.
- With a high-contrast theme the colour settings are not used (as for the other colours); the underline is still shown,
  in the default colours.

### 3.3 Structure

- Core: `CorrectEqn.Core/Editor/LatexErrorMark.cs` (new); `EditorAppearanceSettings` (two items).
- Add-in: `EditorAppearance` (`ErrorUnderline`, `ApproximationUnderline`: resolved indexes, defaults 6 and 2, defaults
  in high contrast); `EditorHighlighter` (shows and clears the underline; TOM `ITextFont` gains members through
  `Underline`); `LatexTextBox` (passes the call to its highlighter); `EditorWindow.FinishCheck` (asks for it).
- `docs/DEVELOPMENT.md`: the file table gains `LatexErrorMark.cs`; the text box formatting paragraph ("Formatting in the
  text box (the bracket highlight and the syntax colours) …") names the error underline too.
- `docs/USAGE.md`, after "the line under the text shows the first conversion error and where it is (line and
  character);" sentence's paragraph, after "…the document-dependent checks, such as undefined labels, are made when
  inserting.": "The text at the error is underlined with a wavy line (red, or blue when the text converts only
  approximately) until you change the text." The `editor.json` example gains `"errorUnderline": "red"` and
  `"approximationUnderline": "blue"` after `commentForeground`; after the paragraph on `fontFamily` …: "`errorUnderline`
  and `approximationUnderline` are the colours of the error underline, written as one of the names `black`, `blue`,
  `aqua` (or `cyan`), `lime`, `fuchsia` (or `magenta`), `red`, `yellow`, `white`, `navy`, `teal`, `green`, `purple`,
  `maroon`, `olive` and `gray` in lower case (defaults `red` and `blue`)."
- `docs/USAGE.ja.md`, same places: after 「入力中は、テキストの下の行に最初の変換エラーとその位置（行と文字）が表示されます。」:
  「エラーの位置の文字には、テキストを変更するまで波線が引かれます（近似でしか変換できない場合は青、それ以外は赤）。」;
  the example gains the same two lines; after the colour paragraph: 「`errorUnderline` と `approximationUnderline` は
  エラーの波線の色で、`black`・`blue`・`aqua`（または `cyan`）・`lime`・`fuchsia`（または `magenta`）・`red`・
  `yellow`・`white`・`navy`・`teal`・`green`・`purple`・`maroon`・`olive`・`gray` のいずれかの名前を小文字で書きます
  （既定値は `red` と `blue`）。」

## 4. Constraints

- Compatibility: Core net472 BCL only; add-in .NET 4.7.2, legacy csproj (one-line items, no final newline, keep the BOM).
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments.
- Design rules (docs/DEVELOPMENT.md, "Formatting in the text box"):
  - formatting changes only TOM ranges, never the selection, suspended, with `ENM_CHANGE` masked;
  - release every TOM object right after use (`Marshal.ReleaseComObject`);
  - while a composition is open nothing reads the text, selection or formatting; work waits until it ends;
  - LaTeX knowledge (the token rule) in Core; the add-in only applies it.
- Existing tests whose expectations change: none expected (not run against a prototype: the change adds formatting
  that no existing test or check reads). No test or check uses the two new item names (grep 2026-12-27);
  `EditorAppearanceSettingsTests` and `Test-EditorTextBox.ps1` check named properties only; no check in
  `Test-EditorWindow.ps1` reads formatting. If any existing test changes, stop and report it.

## 5. Non-goals

- Underlining more than the first error, or the whole extent of a construct.
- A tooltip on the underline; changing the status line or F8.
- RGB underline colours (not available, WORD-BEHAVIOR.md).

## 6. Implementation freedom

- How the highlighter keeps the request (a field read in its refresh, or a direct format call); helper names.
- How checks read the underline back (`EM_GETCHARFORMAT` per character, or `Rtf`).

## 7. Acceptance criteria

Core (xUnit):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| L1 | each row of the 3.2 table: `Find(text, Read(...).ErrorPosition)`, also asserting Kind and ErrorPosition | the table's values | R1 | Automated |
| L2 | `Find("ab", -1)`, `Find("ab", 2)`, `Find("a\r\nb", 1)`, `Find("a\r\nb", 2)` | null | R1 | Automated |
| L3 | `Find(@"x\", 1)`; `Find("\\\n", 0)`; `Find("\\" + "\U0001D465", 0)`; `Find("\U0001D465", 0)`; `Find("\U0001D465", 1)` (low surrogate alone) | (1,1); (0,1); (0,3); (0,2); (1,1) | R1 | Automated |
| L4 | `Find(null, 0)` | `ArgumentNullException` | 3.2 | Automated |
| P1 | `Parse` of `{"errorUnderline": N, "approximationUnderline": N}` for each of the 17 names | both properties = the name's index; no ignored items | R3 | Automated |
| P2 | `errorUnderline` / `approximationUnderline` set to `"Red"`, `"#FF0000"`, `"silver"`, `"grey"`, `""`, `" red"`, `6` | property null; the item in `IgnoredItems` | R3 | Automated |
| P3 | both items `null`; both missing | properties null; no ignored items | R3 | Automated |

`Test-EditorTextBox.ps1` (hidden control), case E15 (IDs continue the existing checks' numbering): `DefaultValues` also expects `ErrorUnderline` 6 and
`ApproximationUnderline` 2; a new appearance case loads `{"errorUnderline": "green", "approximationUnderline": "navy"}`
and expects 11 and 9, and `{"errorUnderline": "Red"}` gives 6 with `errorUnderline` ignored.

`Test-EditorWindow.ps1` (hidden window; IDs continue after the existing W50; "the underline" = per character, underline type and colour index read back;
"wait for the status" = the existing wait for the status line to change; "after the next status" = after the
check of the current text has finished, whether or not the status text changed (`\alhpa + xy`, `\alhpa, + x` and
`\alhpa + x` all give "Line 1, character 1: …" for `\alhpa`, checked with `EquationSource.Read` on main 63fb284), so
the check waits for that check itself, not for a change of the status text):

| ID | Steps | Expected result | Requirement | Verification |
|----|-------|-----------------|-------------|--------------|
| W51 | type `\alhpa + x`; wait for the status | characters 0–5 wavy (type 8) colour 6; 6–9 none | R1 | Automated |
| W52 | type `\color{blah}{x}`; wait for the status | 0–5 wavy colour 2; others none | R1 | Automated |
| W53 | type `\sqrt[\uproot{2}3]{x}`; wait | 6–12 wavy colour 2; others none | R1 | Automated |
| W54 | type `x^`; wait | no character underlined | R1 | Automated |
| W55 | W51, then type `y` at the end and pump messages once (the highlighter's posted refresh runs; the check's 300 ms delay has not passed) | text `\alhpa + xy`, no character underlined; after the next status 0–5 wavy colour 6, `y` none | R2 | Automated |
| W56 | W51, then `Select(6, 0)` (caret right after the underlined `\alhpa`), type `,` | right after typing, before any message is pumped (the posted refresh that clears the whole text has not run): text `\alhpa, + x`, `\alhpa` still wavy and `,` (index 6) not underlined, read through a TOM range (`ITextFont.Underline` is 0) without moving the selection; then pump messages once: `,` not underlined; after the next status 0–5 wavy colour 6 and `,` still not underlined (the token is `\alhpa` alone, 3.2) | R2 | Automated |
| W57 | W51, type `y`, wait until after the next status, Ctrl+Z | text `\alhpa + x` (the `y` removed, not a format step); after the next status 0–5 wavy | R2 | Automated |
| W58 | W51, select all, type `\alpha + x`; wait for the status to become empty | no character underlined | R2 | Automated |
| W59 | appearance `{"errorUnderline": "green"}`; W51 | 0–5 wavy colour 11 | R3 | Automated |

Manual cases. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document; on the Insert tab click 「LaTeX」→「LaTeX エディタ」. "Type" = press the keys in the editor's text box without
clicking first; "wait" = two seconds without input. **Common end:** close the editor with Esc, answer 「はい」, and
close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | With the input mode 「A」 (any way), type `\alhpa + x`; wait. | `\alhpa` has a red wavy underline; ` + x` has none; the status line starts with 「1 行 1 文字目:」. | R1 | Manual |
| M2 | With the input mode 「A」, type `\alhpa`; wait. Set the input mode to 「あ」 (any way); type `kanji`, then Space, then Enter; wait. | While composing, 「かんじ」/「漢字」 has no red wavy line; after Enter the text is `\alhpa漢字`, only `\alhpa` has a red wavy underline. | R2 | Manual |
| M3 | Before the common start, create `%APPDATA%\CorrectEqn\editor.json` (UTF-8) with `{"errorUnderline": "green", "approximationUnderline": "fuchsia"}` (rename an existing file to keep it). After the common start, with the input mode 「A」, type `\color{blah}{x}`; wait; press Ctrl+A, type `\alhpa`; wait. After the common end, delete the file (and rename the kept one back). | `\color` has a fuchsia (pink-purple) wavy underline; after the second wait `\alhpa` has a green wavy underline. | R3 | Manual |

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

No Word check: the change is in the editor only. M1–M3 by the human.

## 9. Open questions

- (none)
