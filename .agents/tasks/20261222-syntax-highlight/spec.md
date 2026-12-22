# Syntax colours in the LaTeX editor

- Status: Approved
- Task ID: 20261222-syntax-highlight
- Branch: agents/syntax-highlight

---

## 1. Objective

The LaTeX editor shows all text in one colour. This task colours four kinds of text:
- LaTeX commands;
- environment names;
- the syntax symbols `&`, `^`, `_`, `$`;
- comments.

The colouring must work on incomplete input while the user types. It uses a light lexical scan in Core that never
expands macros or converts. The add-in applies the colours through TOM, with the colours from `editor.json`.

Success means:
- the colours follow every edit, including undo and redo;
- the colouring never adds an undo step, disturbs a redo or an IME composition;
- its cost stays constant over a session.

## 2. Requirements

- **R1 (scan):** `LatexHighlight.Scan` returns the coloured ranges of any text, complete or not, by the rules in 3.2.
- **R2 (colours):** After every change of the text, the editor shows each range in its kind's colour and every other
  character in the default text colour. The change includes typing, pasting, edits by the aids, undo and redo.
- **R3 (settings):** `editor.json` accepts four new colours:
  - the keys are `commandForeground`, `environmentForeground`, `syntaxForeground` and `commentForeground`;
  - each takes the `#RRGGBB` format and has a default;
  - an invalid value is ignored and named, like the existing items.
- **R4 (editing unchanged):** Colouring adds no undo step, keeps a pending redo and raises no `TextChanged`. A
  character typed after a caret move starts in the default colour.
- **R5 (cost):** One refresh costs about the same at the start and after many refreshes.
- **R6 (unchanged):**
  - With a high-contrast theme no colour is applied.
  - The bracket highlight, plain copy and paste, the live check and IME input behave as today.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core.Editor;

public enum HighlightKind { Command, Environment, Syntax, Comment }

public sealed class HighlightSpan
{
    public int Start { get; }        // UTF-16 index into the scanned text
    public int Length { get; }       // > 0
    public HighlightKind Kind { get; }
}

public static class LatexHighlight
{
    // Spans in text order, not overlapping. Never throws for any non-null text.
    public static IReadOnlyList<HighlightSpan> Scan(string text);
}

public sealed class EditorAppearanceSettings   // existing; four properties added
{
    public int? CommandForeground { get; }      // 0xRRGGBB, like Background
    public int? EnvironmentForeground { get; }
    public int? SyntaxForeground { get; }
    public int? CommentForeground { get; }
}
```

`HighlightSpan`'s constructor is internal.

### 3.2 Behavioral contract

#### Scan

`Scan(null)` throws `ArgumentNullException`. The scan runs once from left to right. In this section, "letter" means
an ASCII letter (`a`–`z`, `A`–`Z`), as `LatexLexer.IsLetter` defines it, and "line end" means `\n` or `\r`.

1. **Comment:** `%` starts a comment that runs up to the next line end (excluded) or the end of the text. Nothing
   inside a comment is scanned further.
2. **Command:** `\` starts a command.
   - It is followed by one or more letters: the command is `\` and all those letters. `\alpha2` gives `\alpha`.
   - It is followed by any other character except a line end: the command is `\` and that one character. A
     surrogate pair counts as one character. This covers `\\`, `\$`, `\&`, `\_`, `\^`, `\%`, `\{` and `\ `.
   - Otherwise (`\` at the end of the text or before a line end): the command is the `\` alone.
3. **Environment name:** after the command `\begin` or `\end` (exactly these names), skip spaces and tabs.
   - If the next character is `{`, the name is the longest run of letters and `*` right after it. If the run is not
     empty, it is an Environment span, whether or not a `}` follows: `\begin{ali` gives `ali`.
   - The scan continues after the run. Neither `{` nor `}` is coloured.
   - A line end, any other character or the end of the text after `\begin` gives no name.
4. **Syntax:** each `&`, `^`, `_` and `$` outside commands and comments is its own Syntax span of length 1. `$$`
   gives two spans.
5. Every other character is not in any span.

The scan does not depend on macros, math mode or the conversion. Its result for a text is the same as for the text
box's `Text` with the same characters. RichEdit's `Text` uses `\n` for line breaks, and its positions match the TOM
positions one to one.

#### Settings

`EditorAppearanceSettings` reads the four new keys exactly like `background`:
- the value is a string `#` followed by six hex digits;
- `null` means not set;
- any other value adds the key to `IgnoredItems`.

`EditorAppearance` adds `Color CommandForeground`, `EnvironmentForeground`, `SyntaxForeground` and
`CommentForeground`. Each uses its setting, or its default when the setting is missing or invalid:

| Kind | Default |
|------|---------|
| Command | `#0000FF` |
| Environment | `#267F99` |
| Syntax | `#AF00DB` |
| Comment | `#008000` |

The defaults are the same with a dark `background`. Users who choose dark colours set these four as well (the
guide's example shows them).

#### Applying the colours

`BracketHighlighter` becomes `EditorHighlighter`. One class keeps both formats, so that they share one refresh, one
suspension and one event mask. `LatexTextBox` passes it the whole `EditorAppearance`.

- **The default text colour** is the appearance's `Foreground` as a COLORREF. If none is set, it is `tomAutoColor`.
  `tomAutoColor` must not be used when a foreground is set: it draws #696969 instead (WORD-BEHAVIOR.md).
- **When to recolour:** in the posted refresh (the existing `Format(refresh: true)` path), when a flag is set. The
  flag is set by every `TextChanged`, including the ones of undo and redo, and when the handle is created or
  recreated. It is cleared when a recolouring has run.
  - Nothing compares the text with the text of the last recolouring. Text that has been put back can read the same
    and still carry other colours: in S11, `ab` is cut from `\ab` and put back before the refresh, and it comes back
    in the default colour.
  - A refresh caused only by a caret move does not recolour. While an IME composition is open, the refresh waits and
  retries as today.
- **How to recolour:** inside the existing suspension (`Undo(tomSuspend)` … `Undo(tomResume)`, `ENM_CHANGE` masked):
  1. `ITextDocument.Freeze`;
  2. set the whole text's `ForeColor` to the default colour;
  3. set each span's `ForeColor` to its kind's colour;
  4. `Unfreeze` in a `finally`.

  Background colours stay as they are.
- **Insertion colour:** whenever the selection is collapsed and the bracket code resets the insertion background,
  the selection's `ForeColor` is also set to the default colour. This happens both in `SelectionChanged` itself and
  in the refresh. With a selection, nothing is changed: a character typed over a coloured selection keeps that colour
  until the refresh that follows.
- **Releasing TOM objects:** every TOM object obtained in the class is released with `Marshal.ReleaseComObject`
  right after use. This covers the document, the selection, every range and every font, the existing bracket code
  included. RichEdit updates every live range on each change. Objects left to the garbage collector make each
  refresh slower than the one before (WORD-BEHAVIOR.md: 500 tokens 6 → 157 ms over ten refreshes).
  The release also happens when an exception is thrown while the object is in use (for example a `COMException`
  from a TOM call): each object obtained is released in a `finally`, and a failure part way through a recolouring
  leaves no object unreleased.
- **High contrast:** with `SystemInformation.HighContrast`, nothing sets a foreground (neither the recolouring nor
  the insertion colour), as for the background today.
- **Errors:** TOM failures are caught and logged as today and never interrupt editing.

### 3.3 Structure

- **Core:**
  - New file `CorrectEqn.Core/Editor/LatexHighlight.cs` (the enum, `HighlightSpan`, `LatexHighlight`). It may call
    `LatexLexer`; `LatexLexer`'s behaviour does not change.
  - `EditorAppearanceSettings.cs` gains the four properties.
- **Add-in:**
  - `CorrectEqn/Editor/BracketHighlighter.cs` is renamed to `EditorHighlighter.cs` (class `EditorHighlighter`). The
    TOM `ITextFont` declaration gains `Bold`, `Emboss`, `ForeColor` in vtable order.
  - `EditorAppearance.cs` gains the four colours.
  - `LatexTextBox.cs` creates the highlighter with the appearance.
  - `CorrectEqn/CorrectEqn.csproj`: the `Compile` item is renamed in place. The project file is a legacy VSTO
    project: keep each item on one line and keep the file without a final newline.
- **`docs/DEVELOPMENT.md`:**
  - In the Core file table, after the `BracketMatch.cs` row, add:
    `| \`CorrectEqn.Core/Editor/LatexHighlight.cs\` | Which ranges of the editor's text are commands, environment
    names, syntax symbols and comments, for the editor's colours |`
  - Replace the `BracketHighlighter.cs` row with:
    `| \`CorrectEqn/Editor/EditorHighlighter.cs\` | The editor's text colours by kind and the background highlight of
    the matching brackets, through TOM |`
  - In the `Test-EditorTextBox.ps1` row, change "bracket highlight" to "bracket highlight, syntax colours".
  - In the design rule on the editor's text box:
    - replace "Formatting in the text box (the bracket highlight)" with "Formatting in the text box (the bracket
      highlight and the syntax colours)";
    - after "resets the format of the next typed character.", add: "The default text colour is the configured
      foreground, or `tomAutoColor` only when none is set. Every TOM object is released right after use: RichEdit
      keeps every live range up to date, and unreleased ranges make each refresh slower than the last."
- **User guide, `docs/USAGE.md`:**
  - After the sentence ending "matched with each other, as a whole.", add: "Commands, environment names (in
    `\begin{…}` and `\end{…}`), the symbols `&`, `^`, `_` and `$`, and comments are shown in their own colours."
  - In the `editor.json` example, after `"bracketBackground": "#264F78"` (which gets a comma), add the lines
    `"commandForeground": "#569CD6"`, `"environmentForeground": "#4EC9B0"`, `"syntaxForeground": "#C586C0"`,
    `"commentForeground": "#6A9955"`.
  - In the paragraph after it:
    - replace "and `background`, `foreground` and `bracketBackground`, written as `#RRGGBB`, are the colours of the
      background, the text and the highlighted brackets." with "and `background`, `foreground`,
      `bracketBackground`, `commandForeground`, `environmentForeground`, `syntaxForeground` and `commentForeground`,
      written as `#RRGGBB`, are the colours of the background, the text, the highlighted brackets, commands,
      environment names, the symbols and comments.";
    - replace "(Consolas, 11, the Windows colours, and pale yellow for the brackets)" with "(Consolas, 11, the Windows
      colours, pale yellow for the brackets, and blue, teal, purple and green for commands, environment names, the
      symbols and comments)".
- **User guide, `docs/USAGE.ja.md`:**
  - After 「`\left…` と `\right…` は、通常の括弧とは別に、コマンド全体どうしで対応します。」, add
    「コマンド、環境名（`\begin{…}`・`\end{…}` の中）、記号 `&`・`^`・`_`・`$`、コメントは、それぞれの色で表示します。」
  - Make the same four additions to the example as in English.
  - In the paragraph after it:
    - replace 「`background`・`foreground`・`bracketBackground` には、背景、文字、強調する括弧の背景の色を」 with
      「`background`・`foreground`・`bracketBackground`・`commandForeground`・`environmentForeground`・`syntaxForeground`・`commentForeground`
      には、背景、文字、強調する括弧の背景、コマンド、環境名、記号、コメントの色を」;
    - replace 「（Consolas、11、Windows の配色、括弧は淡い黄色）」 with
      「（Consolas、11、Windows の配色、括弧は淡い黄色、コマンドは青、環境名は青緑、記号は紫、コメントは緑）」.
- **`docs/WORD-BEHAVIOR.md`:** already has the rows of this task (written with the probes).

## 4. Constraints

- **Compatibility:** an existing `editor.json` keeps working. The new keys are optional.
- **Dependencies:** none added. Core depends only on the BCL; tests use xUnit only.
- **Do not modify:**
  - `LatexLexer`, `BracketMatch`, `BraceCompletion`, `EditorIndent`;
  - the conversion;
  - `EditorWindow`'s live check;
  - `.githooks/` and `.claude/settings.json`.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments are in
  English. Core has no user-facing strings.
- **Design rules** (DEVELOPMENT.md, the editor's text box):
  - change formats only through TOM ranges, never the selection, inside the suspension with `ENM_CHANGE` masked;
  - never read the text, selection or formatting while an IME composition is open;
  - set the text colour through TOM or `EM_SETCHARFORMAT`, never the `ForeColor` property;
  - copy and cut put Unicode text only on the clipboard.
- **Existing tests:**
  - With a prototype of 3.2 (`probes/prototype.diff.txt`; scan, colours, release, freeze, insertion colour), these
    passed unchanged on 2026-12-22:
    - `Test-EditorTextBox.ps1` (93 cases, including the H and E cases);
    - Core (4338).
  - New assertions are added to E8's `DefaultValues` (see 7); no existing assertion changes.

## 5. Non-goals

- Bold, italic or background for the kinds; colouring braces, digits, `#`, `~` or math against text mode.
- Colouring by meaning: unknown commands, macros from `macros.tex`, errors.
- Following high-contrast changes while the editor is open.
- Changing the bracket highlight's behaviour or colours.
- Colouring text anywhere else than the editor.

## 6. Implementation freedom

- How `Scan` is written, within 3.2, and whether it uses `LatexLexer`.
- How `EditorHighlighter` tracks "changed since the last recolouring", and how release is factored (a helper).
- Names of private members.

## 7. Acceptance criteria

The expected values below come from these runs:
- the scan values from the prototype scan (`probes/prototype.diff.txt`) and the rules in 3.2;
- the L values and the S1, S4–S6 and S8–S11 results from `probes/spec-cases.ps1` (`result-spec-cases.txt`), run
  with the prototype (CR also ending a comment);
- the colours after caret moves, undo and redo from `probes/prototype-colors.ps1` (`result-prototype-colors.txt`);
- the TOM mechanics from `probes/forecolor-mechanics.ps1` (`result-forecolor-mechanics.txt`).

### Core (Automated, xUnit, new `CorrectEqn.Core.Tests/Editor/LatexHighlightTests.cs`)

Spans are written as `kind start+length`, with C for Command, E for Environment, S for Syntax and M for Comment.
Each test asserts the whole list, in order.

| ID | Text (C# literal) | Spans |
|----|-------------------|-------|
| L1 | `@"\alpha2"` | C 0+6 |
| L2 | `@"\$\&\_\^\%\\"` | C 0+2, C 2+2, C 4+2, C 6+2, C 8+2, C 10+2 |
| L3 | `"a^b_c&d$e$"` | S 1+1, S 3+1, S 5+1, S 7+1, S 9+1 |
| L4 | `@"% x \alpha $"` | M 0+12 |
| L5 | `"a%b\nc^"` | M 1+2, S 5+1 |
| L6 | `"%a\rb^"` | M 0+2, S 4+1 |
| L7 | `@"\begin{align*}x\end{align*}"` | C 0+6, E 7+6, C 15+4, E 20+6 |
| L8 | `@"\begin {pmatrix}"` | C 0+6, E 8+7 |
| L9 | `@"\begin{ali"` | C 0+6, E 7+3 |
| L10 | `@"\begin{"`, `@"\begin"`, `@"\begin{1}"` | C 0+6 (each) |
| L11 | `"\\begin\n{a}"` | C 0+6 |
| L12 | `@"\beginx{a}"` | C 0+7 |
| L13 | `@"\end{x y}"` | C 0+4, E 5+1 |
| L14 | `@"\"`, `"a\\"`, `"\\\nx"` | C 0+1; C 1+1; C 0+1 |
| L15 | `"\\\U0001D465"` (`\` and a surrogate pair) | C 0+3 |
| L16 | `@"\ x"` | C 0+2 |
| L17 | `"$$"` | S 0+1, S 1+1 |
| L18 | `"{}[]()#~"`, `""` | none |
| L19 | `@"\begin{align*} a_1 & b^2 \\ $x$ \% % c"` | C 0+6, E 7+6, S 16+1, S 19+1, S 22+1, C 25+2, S 28+1, S 30+1, C 32+2, M 35+3 |
| L20 | null | `ArgumentNullException` |

### Core (Automated, `CorrectEqn.Core.Tests/EditorAppearanceSettingsTests.cs`)

| ID | Input | Expected | Req. |
|----|-------|----------|------|
| A1 | `{"commandForeground": "#569CD6", "environmentForeground": "#4EC9B0", "syntaxForeground": "#C586C0", "commentForeground": "#6A9955"}` | `0x569CD6`, `0x4EC9B0`, `0xC586C0`, `0x6A9955`; no ignored items | R3 |
| A2 | the same four keys with `"blue"`, `"#FFF"`, `1`, `"#GGGGGG"` | all four properties null; `IgnoredItems` is the four keys in ordinal order | R3 |
| A3 | the four keys with `null` | null, no ignored items | R3 |

### Text box (Automated, `tools/checks/Test-EditorTextBox.ps1`, new cases S1–S11, E8 additions and E14)

**Notation:**
- Colours are read per character with TOM `Font.ForeColor`.
- C, E, S and M are the kind colours, as COLORREF: default appearance C `0xFF0000`, E `0x997F26`, S `0xDB00AF`,
  M `0x008000`.
- D is the default text colour: `tomAutoColor` without a foreground, `0xD4D4D4` with `foreground` #D4D4D4.
- "Pump" is the check's `Pump()`.

The text `T` is `\begin{align*} a_1 & b^2 \\ $x$ \% % c` (L19). Its expected colour string is
`CCCCCCDEEEEEEDDDSDDSDDSDDCCDSDSDCCDMMM`, one letter per character.

| ID | Steps | Expected | Req. |
|----|-------|----------|------|
| S1 | default appearance; `box.Text = T`; Pump | the colour string of `T` | R1, R2 |
| S2 | appearance `{"foreground": "#D4D4D4", "background": "#1E1E1E", "commandForeground": "#569CD6", "environmentForeground": "#4EC9B0", "syntaxForeground": "#C586C0", "commentForeground": "#6A9955"}`; `box.Text = T`; Pump | the same string with C `0xD69C56`, E `0xB0C94E`, S `0xC086C5`, M `0x55996A`, D `0xD4D4D4` | R2, R3 |
| S3 | appearance `{"foreground": "#D4D4D4"}`; `box.Text = @"\a x"`; Pump | `\a` C (default `0xFF0000`), space and `x` `0xD4D4D4` | R2, 3.2 default colour |
| S4 | default appearance; type `\alpha x` by `WM_CHAR`; Pump; `Select(6, 0)`; Pump; type `y` | before the next Pump: text `\alphay x`, colours `CCCCCCDDD` (`y` D); after it: `CCCCCCCDD` | R4 |
| S5 | default appearance; type `\a b`; Pump; `EM_UNDO`; Pump | text empty; `EM_CANREDO` true; then `EM_REDO`; Pump: text `\a b`, colours `CCDD` | R2, R4 |
| S6 | default appearance; type `\a`; Pump; count `TextChanged` and `SelectionChanged`; `box.Text = @"\b $"`; reset the counts; Pump | the Pump raises neither event; colours `CCDS` | R4 |
| S7 | default appearance; type `\frac{a}{b}`; `Select(8, 0)`; Pump | backgrounds at 5 and 7 as H1; colours `CCCCC` for `\frac`, D for the rest | R6 |
| S8 | default appearance; `box.Text` = 400 lines of `\frac{a_1}{b^2} & x % c` joined by `\n` (2000 spans); Pump; then 20 times, alternately: `Select(0, 1)` and type `x` (odd times), `Select(0, 1)` and type `\` (even times); Pump; time each select + type + Pump | after every time, the first line's colours are `DDDDDDDSDDDDSDDDSDDDMMM` (odd) or `CCCCCDDSDDDDSDDDSDDDMMM` (even), and the last line's `CCCCCDDSDDDDSDDDSDDDMMM`; each of the 20 times is below 200 ms | R2, R5 |
| S9 | default appearance; `box.Text = T`; Pump; `Select(0, 6)` (`\begin`); type `r`; Pump | text `r{align*} a_1 & b^2 \\ $x$ \% % c`, colours `DDDDDDDDDDDSDDSDDSDDCCDSDSDCCDMMM` | R2 |
| S10 | default appearance; type `\a b`; Pump; `EM_UNDO`; `EM_REDO` (no Pump between); Pump | text `\a b`, colours `CCDD` | R2 |
| S11 | default appearance; type `\ab`; Pump; `Select(1, 2)`; `SelectedText = ""`; `SelectedText = "ab"` (no Pump between); Pump | before the Pump: text `\ab`, colours `CDD`; after it: `CCC` | R2, 3.2 when to recolour |

S8 changes the colours on every step, so it fails if a step is not recoloured. Its limit is generous. Results of the
prototype and of faulty variants (`result-spec-cases.txt`, `result-spec-cases-faulty.txt`):

| Variant | S8 times (ms) | S8 colours | S11 after the Pump |
|---------|---------------|------------|--------------------|
| prototype | 11–43 | all as expected | `CCC` |
| recolours only when the text differs from the last recoloured text | 11–35 | all as expected | `CDD` (fails) |
| recolours only on the first refresh | 2–5 | first line wrong on every odd step (fails) | `CDD` (fails) |
| leaves ranges and fonts to the garbage collector | 68–3567 (fails) | all as expected | `CCC` |

S10 is the case of undo and redo before the refresh. In the prototype the redo brings the colours back with the text,
so S10 also passes with a text comparison; S11 is the case that tells them apart.

**E8 additions** (`DefaultValues` and the invalid file):
- `DefaultValues` also expects `CommandForeground` #0000FF, `EnvironmentForeground` #267F99, `SyntaxForeground`
  #AF00DB and `CommentForeground` #008000.
- A new case E14 loads the A2 values. It expects those defaults, and the ignored items `commandForeground`,
  `commentForeground`, `environmentForeground`, `syntaxForeground`.

### Manual cases (Word)

**Common start:**
1. Close every Word window.
2. Press **Win+R**, enter `%APPDATA%\CorrectEqn` and press **Enter**. If Windows says the folder does not exist, go to
   step 4.
3. In the folder, with file name extensions shown (エクスプローラーの **表示 → 表示 → ファイル名拡張子**), look for
   `editor.json`:
   - if it is not there, go to step 4;
   - if `editor.json.bak` is also there, stop: report the case as not run, and leave both files as they are;
   - otherwise rename `editor.json` to `editor.json.bak`.
4. Start Word and open a new blank document.

**Common end:**
1. If the editor is open, press **Esc** in it and, when asked, **はい**.
2. Close Word and choose **保存しない**.
3. If step 3 of the start renamed `editor.json`, rename `editor.json.bak` in `%APPDATA%\CorrectEqn` back to
   `editor.json`.

**Definitions:**
- "Open the editor" is **挿入 → LaTeX → LaTeX エディタ** in the ribbon.
- "Type" means pressing the keys in the editor's text box without clicking first.
- Each manual case needs a Windows theme that is not high contrast; otherwise report it as not run. "Black" is the
  Windows text colour.

| ID | Steps | Expected result | Req. | Verification |
|----|-------|-----------------|------|--------------|
| M1 | Open the editor. With the input mode set to half-width alphanumeric (any way), type `\alpha_1 & b^2 \$x % c`, press **Enter**, type `\end{align}` | The text is two lines, `\alpha_1 & b^2 \$x % c` and `\end{align}`. Line 1: `\alpha` and `\$` blue; `_`, `&`, `^` purple; `1`, `b`, `2`, `x` and the spaces black; `% c` green. Line 2: `\end` blue, `align` teal, `{` and `}` black | R2 | Manual |
| M2 | Open the editor and type `\alpha`. Set the input mode to 「あ」 (any way), type `kanji`, press **Space**, look, then press **Enter**. Set the input mode back to half-width alphanumeric (any way) and type `x`. Then press **Ctrl+Z** until the text is empty, and **Ctrl+Y** until the text no longer changes | While converting, the underlined 「漢字」 is black, not blue. After Enter and `x`, the text is `\alpha漢字x`: `\alpha` blue, 「漢字」 and `x` black. After Ctrl+Z the text is empty; after Ctrl+Y it is `\alpha漢字x` again, with the same colours | R4, R6 | Manual |

### Review case (Claude)

| ID | Check | Req. |
|----|-------|------|
| R1r | Every TOM object in `EditorHighlighter` is released right after use, in a `finally` that also runs when a TOM call throws; the recolouring is inside the existing suspension and mask; no foreground with high contrast; the csproj item is renamed on one line, without a final newline; DEVELOPMENT.md and both guides match 3.3 | R4–R6 |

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

- No Word check is needed: the change is inside the editor's text box.
- Codex cannot run MSBuild; Claude runs it.
- The human checks M1 and M2 in Word on the final normal Release build.

## 9. Open questions

-
