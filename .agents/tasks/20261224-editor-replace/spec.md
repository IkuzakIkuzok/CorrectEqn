# Find and replace in the LaTeX editor

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261224-editor-replace
- Branch: agents/editor-replace

<!--
Written on 2026-12-23 and 2026-12-24 and approved by the human on 2026-12-24. Probes ran on copies of the Release
CorrectEqn.Core.dll built from main (TeX logo rows after 0e483b0); no change in CorrectEqn.Core, CorrectEqn/Editor,
the README or USAGE since then (rechecked at fcfd6fc). Every A row was also run against a throwaway prototype of
3.1-3.6 and 3.9 (probes/prototype.diff, product code only); with its parser hooks the existing Core tests passed (4422)
and Compare-ConversionOutputs found no difference (4297 inputs, 17188 cases). The prototype is a reference, not a
design: where it differs from this spec, the spec wins, and its code is not meant to be copied as it is.
The editor window rows follow a hidden WinForms probe (Visible, Select/Focus and Esc in a form never shown). The panel's
IME rule (3.7.2) was probed in Word (probes/Show-ImeProbe.ps1, result-ime-word.log, docs/WORD-BEHAVIOR.md);
Shift+Enter, Ctrl+H and F3 during a composition were not probed.
-->

---

## 1. Objective

The LaTeX editor gets a find-and-replace panel with two modes: plain text, and LaTeX structure. The structure mode
finds what a general text editor cannot: `x` does not match inside `\exp`, `x_i` matches `x_{i}`, and a replacement
keeps the LaTeX around it intact (braces where an argument needs them, a space where a command would run into a
letter, and no replacement that would change how the text around it is read).
Success: both modes work from Ctrl+H / Ctrl+Shift+H inside Word, every replacement can be undone, and the conversion
of any LaTeX is exactly as before.

## 2. Requirements

- R1: Ctrl+H opens the find panel in the editor in text mode, Ctrl+Shift+H in structure mode; the mode can be changed
  in the panel.
- R2: The panel finds the next and the previous match, replaces one match, and replaces all matches; each replacement
  action is undone by one Ctrl+Z.
- R3: Text mode compares characters (case-sensitive or not, by the check box) and inserts the replacement as written.
- R4: Structure mode compares the LaTeX items the parser reads (3.4), with the equivalences and exclusions of 3.4.
- R5: Structure mode corrects braces and command boundaries at the replaced ranges (3.5) and replaces no match whose
  replacement would change how the rest of the text is read (3.6); Replace All judges each match against the text
  with the earlier replacements made.
- R6: Structure mode is unavailable, with a message, while the text cannot be read as an equation, and refuses a find
  or replacement string that is not a complete sequence of items.
- R7: Esc closes the panel when it is open, wherever the focus is; otherwise it closes the editor as before.
- R8: The conversion path is unchanged: every LaTeX input converts to the same OMML, errors and approximations as
  before.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API (`CorrectEqn.Core`, namespace `CorrectEqn.Core.Editor`)

```csharp
public enum LatexFindMode { Text, Structure }

// Why a structure-mode operation could not run. None in text mode, and when it ran.
public enum LatexFindFailure { None, NotAnEquation, TextUnreadable, FindUnreadable, ReplacementUnreadable }

public sealed class LatexFindOptions
{
    // macros and coversWholeParagraphs are the editor session's conditions (EditorConditions); text mode ignores them.
    public LatexFindOptions(LatexFindMode mode, bool matchCase, bool coversWholeParagraphs, LatexMacros macros);
    public LatexFindMode Mode { get; }
    public bool MatchCase { get; }           // structure mode always compares case-sensitively and ignores this
    public bool CoversWholeParagraphs { get; }
    public LatexMacros Macros { get; }
}

public readonly struct TextSpan
{
    public TextSpan(int start, int length);
    public int Start { get; }
    public int Length { get; }
}

public sealed class LatexFindResult
{
    public LatexFindFailure Failure { get; }
    // Index into the string Failure names (the text, the find string or the replacement string); 0 for NotAnEquation and None.
    public int FailurePosition { get; }
    // The conversion error behind TextUnreadable / FindUnreadable / ReplacementUnreadable; null otherwise.
    public LatexConversionException? Error { get; }
    // All matches, in text order, not overlapping (3.3, 3.4.5). Empty when Failure is not None.
    public IReadOnlyList<TextSpan> Matches { get; }
}

public sealed class LatexReplaceResult
{
    public LatexFindFailure Failure { get; }
    public int FailurePosition { get; }
    public LatexConversionException? Error { get; }
    // One edit that makes every accepted replacement: replace text[Edit.Start, Edit.Start + Edit.Length) with EditText.
    // Edit spans from the first accepted match to the last; Length 0 and EditText "" when nothing was replaced.
    public TextSpan Edit { get; }
    public string EditText { get; }
    public int Replaced { get; }
    public int Skipped { get; }              // matches not replaced because they were unsafe (3.6)
    // Index, in the text after the edit, just after the last accepted replacement; -1 when nothing was replaced.
    public int End { get; }
}

public static class LatexFind
{
    public static LatexFindResult Find(string text, string find, LatexFindOptions options);
    // Replaces the one match that starts at match.Start and has match.Length (a match Find returned for the same text).
    public static LatexReplaceResult ReplaceOne(string text, string find, string replacement, TextSpan match, LatexFindOptions options);
    public static LatexReplaceResult ReplaceAll(string text, string find, string replacement, LatexFindOptions options);
}
```

### 3.2 Behavioral contract

- Exceptions: `ArgumentNullException` for any null argument; `ArgumentException` when `find` is empty;
  `ArgumentException` from `ReplaceOne` when `match` is not one of `Find(text, find, options).Matches`.
  LaTeX errors are never thrown: they are reported through `Failure`, `FailurePosition` and `Error`.
  `NestingLimit` is reported like any other reading error.
- Null / empty: `replacement` may be empty (deletes the match). `text` may be empty (no matches).
- Thread safety: all members are static and keep no state; safe to call from any thread.
- Ownership / lifetime: no `IDisposable`; nothing is cached between calls.
- Positions are UTF-16 indexes into the string the caller passed, before any normalization.

### 3.3 Text mode

- A match is an occurrence of `find` in `text`, compared ordinally (`StringComparison.Ordinal`, or
  `StringComparison.OrdinalIgnoreCase` when `MatchCase` is false). Line breaks and comments are ordinary characters.
- Matches are taken from the start of the text, each search starting at the end of the previous match (not
  overlapping): in `aaaa`, `aa` matches at 0 and 2.
- The replacement is inserted as written. `Skipped` is always 0.

### 3.4 Structure mode: reading and matching

#### 3.4.1 Reading the text

- The text is read as the editor's live check reads it (`EquationSource.Read` with the session's `coversWholeParagraphs`
  and `macros`): the same delimiters (`$…$`, `\[…\]` and the others decide the mode and are not part of the
  structure), the same normalization (`\r`, `\v` → `\n`, `\t` → space), the same mode.
- When that reading is a reference or a TeX logo (`EquationReadingKind.Reference` or `EquationReadingKind.Logo`),
  `Failure` is `NotAnEquation`. The reading is a logo only when the whole text, trimmed, is `\TeX` or `\LaTeX`,
  optionally followed by `{}` (`TexLogo.TryRead`); elsewhere `\TeX` and `\LaTeX` are unsupported commands, so a text
  such as `\TeX x` or `$\TeX$` is `TextUnreadable`.
- When it is an error (`EquationReadingKind.Error`), `Failure` is `TextUnreadable`, `FailurePosition` is the reading's
  `ErrorPosition` and `Error` its error. A text that converts only approximately (`Approximable`) is readable.

#### 3.4.2 Items

The text body is read into **sequences of items**. A sequence is the content of one of: the body, a `{…}` group, a
math argument, a math optional argument (`[…]` the parser reads as math, such as `\sqrt[3]`), the content between
`\left…` and `\right…` (`\middle…` is an item in it), and the body of an environment. An item is one of:

| Item | Example |
|------|---------|
| one character (a surrogate pair is one character), except a digit or `.` in a number run | `x`, `+`, `'`, `α` |
| a number run: a maximal run of the characters `0`–`9` and `.` in one sequence | `12`, `3.14` |
| a command with everything the parser reads for it: star, optional and required arguments, delimiters | `\frac{1}{2}`, `\sqrt[3]x`, `\operatorname*{lim}`, `\color{red}`, `\label{a}`, `\\[2pt]`, `\left( x \right)` |
| `_` or `^` with its argument | `_i`, `^{2}` |
| a `{…}` group | `{a+b}` |
| an environment, from `\begin{…}` to `\end{…}` | `\begin{pmatrix}a\end{pmatrix}` |
| `&` and `\\` (with its star and option) | |

- The extent of every item and argument comes from the parser's handlers (docs/DEVELOPMENT.md Design rules: command
  syntax is defined only by the parser). So a part a handler reads belongs to its item even where it looks like an item
  of its own: the label `^{n}` of `\overbrace{x}^{n}` is part of the `\overbrace` item (it is not a `^` item), and
  in a matrix the `&` and `\\` the environment reads are items of its body like those of `aligned`. Layout operands that the converter decides are not sequences: the operand of
  a function (`\sin x`), of a large operator (`\sum_i a_i`), and the extent of a style switch or `\color` belong to the
  enclosing sequence. In `\sin a+b`, the items `\sin`, `a`, `+`, `b` are one sequence.
- A number run counts only characters next to each other in one sequence: `x_12` is `x`, `_1`, `2` (the parser reads
  the argument of `_` as the single character `1`).
- A call of a user macro (from the session's `macros`) is one item: the command and the arguments as `LatexMacros`
  reads them. Macros are not expanded: `\vect{x}` does not match `\mathbf{x}`. Inside an argument of a user macro,
  items are found by reading the argument's text as a find string is read (3.4.4); an argument that is not readable
  that way is opaque. When the text is read approximately (`Approximable`), a call of a command the converter
  approximates through a macro definition (such as `\mathclap`, `\pmb`) is an item in the same way: in
  `\mathclap{x}+x`, `\mathclap{x}` is found at (0,12) and `x` at (10,1) and (13,1).
- When the expansion of a macro call is not a run of whole items of one sequence (for example `\left(` from one macro
  and `\right)` from another), the items it overlaps match nothing.
- **Opaque arguments**: an argument the parser reads as raw text (`RawGroup`: `\text` and the other text commands,
  `\operatorname` names, `\label`, `\tag`, color specifications, environment names, `array` column specifications,
  `\cline`; `RawOptionalArgument`: options of `\\`, of environments, of `\smash`, of `\mathrlap`, and the options
  dropped by approximation) is not a sequence. Nothing matches inside it; it is equal to another opaque argument only
  when their raw text is ordinally equal (spaces included).

#### 3.4.3 Equality of items

- Whitespace, line breaks and comments between items are not part of any item and are ignored.
  `\alpha x` equals `\alpha  x` and `\alpha
  x`; it does not equal `\alpha{}x` (a group is an item).
- Characters and command names are always compared case-sensitively (`LatexFindOptions.MatchCase` is ignored).
- **An argument that is one TeX token equals the same token in braces**: `x_i` equals `x_{i}`, `\frac12` equals
  `\frac{1}{2}`, `\sqrt x` equals `\sqrt{x}`, `\sqrt[3]x` equals `\sqrt[3]{x}`, `x_\alpha` equals `x_{\alpha}`,
  `\vect x` equals `\vect{x}`. A TeX token is one character other than whitespace, `{`, `}`, `%` and `\`, or one
  control sequence (`\` with a run of letters, or `\` with one other character). This is not the item of 3.4.2:
  `10` is one item but two tokens. It applies to the arguments the parser reads as math arguments (and to arguments of
  user macros); the parser reads the argument of `\pab` and the other named auto-brace commands as the content
  between delimiters, so `\pab x` does not equal `\pab{x}`.
- A `{…}` group that is not an argument is an item of its own: `{x}` does not equal `x`, and `a{+}b` does not equal
  `a+b`.
- Not equal (non-goals, section 5): `x_i^2` and `x^2_i`; `\le` and `\leq` and other synonyms; `α` and `\alpha`;
  U+2212 and `-`; `x'` and `x^\prime`.

#### 3.4.4 The find and replacement strings

- Each is read as a sequence of items with the session's macros. It is readable when it has no conversion error
  either on its own in Display mode or as the body of `\begin{aligned}` … LF `\end{aligned}` in Display mode (strict or
  approximate conversion; the line feed keeps a trailing comment from hiding `\end{aligned}` [P]), and every group, `\left`/`\right` and `\begin`/`\end` in it is closed within it. So `&`,
  `\\`, `_i`, `\tag{1}` and `\label{a}` are readable; `\left(`, `\middle|`, `\frac{a}`, `{a` and
  `\end{aligned}\begin{aligned}` are not (so a `\middle` item can be replaced only as part of the whole `\left`
  item).
- An unreadable find string gives `FindUnreadable`, an unreadable replacement string `ReplacementUnreadable`, with the
  position in that string. Find reads the text first, then the find string; ReplaceOne and ReplaceAll then read the
  replacement string. The first failure is reported.
- A find string with no items (only spaces or comments) is `FindUnreadable` with the error of reading it on its own
  (kind `Empty`, at its end [P: ` % c` gives `Empty` at 4]).
  An empty or blank replacement string is readable (a deletion).

#### 3.4.5 Matches

- A match is a run of consecutive items of one sequence that equals the items of the find string. A match never
  crosses the edge of a sequence: `{a+}b` has no match for `a+b`.
- A match whose source range contains a comment is not a match (it is neither found nor replaced).
- Matches are listed in text order of their start. When candidates overlap, the one that starts first wins; of two
  that start at the same item, the longer (outer) one wins; nothing inside or overlapping a winner is listed.
- The source range of a match runs from the first character of its first item to the last character of its last
  item, including the braces of a braced argument inside it (`x_{i}` matched by `x_i` is the whole `x_{i}`).
- The braces of an argument are not a `{…}` group item: they belong to the argument, whose content is a sequence of
  its own (3.4.2). So a find string `{i}` (one group item) matches nothing in `x_{i}`, `x_i` or `\frac{1}{2}` (for
  `{1}`), but matches the group in `x_{{i}}` and in `x_{i}+{i}` [prototype: (3,3); (6,3) only]. It follows that a find
  string equal to the whole content of a braced argument matches the content without the braces (`i` in `x_{i}` is
  (3,1)), and the braces stay (3.5).

### 3.5 Structure mode: replacing one match

The replacement string is inserted as written, with these corrections only. Both apply also when the replacement is
empty.

1. **Braces.** When the match is a whole argument written without braces (one token), and the replacement, ignoring
   leading and trailing whitespace, is neither one TeX token nor one `{…}` group (its first `{` and last `}` are
   partners), the replacement is put in `{` `}`.
   - `x_i`, `i` → `ij`: `x_{ij}`
   - `\frac12`, `1` → `10`: `\frac{10}2`
   - `x_i`, `i` → (empty): `x_{}`
   - `\frac12`, `1` → `\alpha`: `\frac\alpha2`
   - `x_i`, `i` → `{jk}`: `x_{jk}`; `i` → `{j}`: `x_{j}` (as written, never turned into `x_j`)
   - `x_i`, `i` → `{a}{b}`: `x_{{a}{b}}`
2. **Braces of the text are kept.** When the match lies inside a braced argument, the braces stay and only the content
   changes: `x_{i}`, `i` → `j`: `x_{j}`; `i` → `jk`: `x_{jk}`; `i` → (empty): `x_{}`; `x_{ij}`, `i` → `k`: `x_{kj}`.
   When the match starts outside the argument, the braces are part of the match: `x_{i}`, `x_i` → `y`: `y`;
   `x_{i}`, `_i` → `_j`: `x_j`.
3. **Command boundaries.** After 1, at each end of the replaced range: when the text on the left ends with a control
   word (`\` and letters) and the text on the right starts with a letter, one space is put between them.
   - `ab`, `a` → `\alpha`: `\alpha b`
   - `\alpha\beta`, `\beta` → `x`: `\alpha x`
   - `\alpha+x`, `+` → (empty): `\alpha x`
   - `\alpha{}x`, `{}` → (empty): `\alpha x`
4. Nothing else is added. The base of a script is not grouped: `x^2`, `x` → `a+b`: `a+b^2`.

### 3.6 Structure mode: the safety check

A replacement is **safe** when the text with it made (and, in Replace All, with the earlier accepted replacements made)

1. is readable as in 3.4.1 (`Equation` or `Approximable`, same mode; a result that reads as `Reference` or `Logo` is
   not), and
2. reads, outside the replaced ranges, into the same items as before: every item that does not contain a replaced range
   has the same source extent (shifted by the edits) and is the same kind of item with the same arguments; every item
   that contains a replaced range is the same command, group, environment or delimiter pair with the same arguments,
   one of which now holds the replacement's items in place of the matched ones. Which base a `_` / `^` item attaches to
   is not compared (scripts are items of the sequence, 3.4.2).

Probed on the current build (Display mode unless noted), these are unsafe:

| Text, match → replacement | Result | Why unsafe |
|---|---|---|
| `x_1 y_2`, `y` → (empty) | `x_1 _2` | unreadable: `DoubleScript` at 4 |
| `x_1`, `x` → `a_1` | `a_1_1` | unreadable: `DoubleScript` at 3 |
| `\begin{aligned}a\\ x[1pt] b\end{aligned}`, `x` → (empty) | `…a\\ [1pt] b…` | `[1pt]` (four items) becomes the option of `\\` (strict conversion: `UnsupportedCommand` `\\[1pt]` at 16) |
| `\begin{aligned}a\\ x*b\end{aligned}`, `x` → (empty) | `…a\\ *b…` | `*` becomes the star of `\\` (output `a`,`b` instead of `a`,`x`,`*`,`b`) |
| `1+2` (Inline), `+` → (empty) | `12` | two number runs become one (output `12`) |

and these are safe: `x^2`, `x` → `a+b` (`a+b^2`); `x_1 yy_2` (Inline), first `y` → (empty) (`x_1 y_2`).

**ReplaceOne** makes the replacement when it is safe; otherwise it makes no change (`Replaced` 0, `Skipped` 1).

**ReplaceAll** takes the matches of `Find` in text order and, for each, judges the replacement against the text with
the replacements accepted so far; it accepts the safe ones and skips the others. Example: `x_1 yy_2` (Inline), `y` →
(empty): the first `y` is replaced (`x_1 y_2`), the second is skipped (it would give `x_1 _2`); `Replaced` 1,
`Skipped` 1, text `x_1 y_2`.

### 3.7 The find panel (add-in)

#### 3.7.1 Layout

- A panel docked at the top of the editor window, above the text box, hidden until opened. It is one container
  control (so the window's direct children stay one `RichTextBox`, one status `Label` and the button row).
- Controls, in tab order:
  1. Text box 「検索する文字列」/ "Find what" (single line, `TextBox`, no highlighting or completion)
  2. Text box 「置換後の文字列」/ "Replace with" (same)
  3. Check box 「大文字と小文字を区別する」/ "Match case" (initially checked)
  4. Radio buttons 「文字列」/ "Text" and 「LaTeX の構造」/ "LaTeX structure" (one tab stop)
  5. Buttons 「前を検索」/ "Find previous", 「次を検索」/ "Find next", 「置換」/ "Replace", 「すべて置換」/ "Replace all", 「検索を閉じる」/ "Close find" (named apart from the window's 「閉じる」/ "Close", which closes the editor)
  6. A one-line message label (not a tab stop)
- The window's tab order: text box, panel, button row. Ctrl+Tab and Ctrl+Shift+Tab in the editor's text box keep
  their current behaviour (they move to the next and previous control).
- The two text boxes use the editor's font family (`EditorAppearance`), at the size of the window's font. Their IME
  mode is off when the panel opens, as in the editor's text box.
- In structure mode the check box is disabled; its checked state is kept and applies again in text mode.
- The buttons Find previous, Find next, Replace and Replace all are disabled while the find text box is empty.
- The editor's text box always shows its selection when it does not have the focus: `HideSelection` is false, set
  in `LatexTextBox`'s constructor before its handle exists, and never changed afterwards. (Changed after approval,
  2026-12-24: setting `HideSelection` on a created `RichTextBox` recreates its handle, which clears the undo history
  [P: `CanUndo` true before, false after, new handle]; set before the handle exists it keeps both. So the selection also
  stays visible while the panel is closed and a button or a message box has the focus.)
- While the panel is open, the window's minimum height includes the panel's height, so that the editor's text box
  keeps at least the height it has at today's minimum size; when the window is lower than that as the panel opens, it
  grows to that height. The panel's controls fit within the window's minimum width (wrapping as needed). When the
  panel closes, the minimum size is as today and the window keeps its size.

#### 3.7.2 Keys

| Key | Where | Action |
|-----|-------|--------|
| Ctrl+H | anywhere in the window | Opens the panel if it is closed, selects text mode, puts the focus in the find text box and selects its content. Only when the focus is in the editor's text box and its selection is not empty and within one line does that selection become the find text first; with the focus anywhere else (the panel, a button) the find text is kept, so pressing the key again to change the mode never changes the find text. |
| Ctrl+Shift+H | anywhere in the window | As Ctrl+H, with structure mode. |
| Enter | find text box | Find next |
| Shift+Enter | find text box | Find previous |
| Enter | replace text box | Replace |
| F3 / Shift+F3 | anywhere in the window | Find next / Find previous with the panel's current settings, whether the panel is open or not; nothing when the find text is empty. The panel stays as it is, with one exception: when it is closed and the action ends with 「見つかりません」/ "Not found" or a failure message (3.7.3), the panel opens to show the message, and the focus stays where it was. The wrap messages (「先頭から検索しました」, 「末尾から検索しました」) are not shown while the panel is closed and do not open it. |
| Esc | anywhere in the window | When the panel is open: closes it and puts the focus in the editor's text box (the selection stays). When it is closed: closes the editor, as today. |
| Ctrl+Enter, F8 | anywhere in the window | As today (insert / replace; move to the error). |

- While an IME composition is open in the editor's text box, Ctrl+H, Ctrl+Shift+H, F3 and Shift+F3 do nothing.
- While an IME composition is open in the find or replace text box, the panel and the window do nothing on Enter,
  Shift+Enter, Esc, Ctrl+H, Ctrl+Shift+H, F3 and Shift+F3: the keys are left to the IME (Esc does not close the panel,
  Enter does not search or replace). Inside Word, Enter and Esc pressed during a composition in a plain `TextBox`
  reach `ProcessCmdKey` (the box's and the window's) as `Keys.ProcessKey`, never as `Keys.Enter` or `Keys.Escape`
  (docs/WORD-BEHAVIOR.md, "IME composition in a plain TextBox of a modal window"), so handlers of those keys do not
  run then and need no composition check. Shift+Enter, Ctrl+H, Ctrl+Shift+H, F3 and Shift+F3 during such a
  composition were not probed. Should a composition check be needed, the box's own `WM_IME_STARTCOMPOSITION` /
  `WM_IME_ENDCOMPOSITION` tell which box has it; IMM and TSF tell only that the thread has one, and the editor's
  `EM_GETIMECOMPMODE` does not apply to a `TextBox`. M5 and M6 check the behaviour in Word.
- Ctrl+H and Ctrl+Shift+H stay blocked in the text box itself (`EditorShortcuts`): they never reach RichEdit.
- Each button has an access key in its label (Alt+letter); the letters are chosen at implementation and must not
  collide with each other. The window's own buttons (Insert/Replace, Close) have no access keys today and get none.

#### 3.7.3 Actions

The text, selection and messages below refer to the editor's text box (`LatexTextBox`) and the panel's message label.

- **Find next**: `Find` on the current text. Selects the first match whose start is at or after the end of the
  selection; when there is none, the first match, with the message 「先頭から検索しました」/ "Search continued from
  the start". Scrolls the match into view. The focus stays where it was.
- **Find previous**: selects the last match whose start is before the start of the selection; when there is none, the
  last match, with 「末尾から検索しました」/ "Search continued from the end".
- **Replace**: when the selection is exactly a match of `Find`, `ReplaceOne` on it; when it was replaced, selects the
  next match after the replacement as Find next would (no message about wrapping), or puts the caret after the
  replacement when there is none. When the selection is not a match, it only does Find next.
  When the replacement was skipped as unsafe, the text stays and the next match after the skipped one is selected as
  Find next would from the end of the skipped match (no message about wrapping), so that Replace moves on as Replace
  all does; when the skipped match is the only match, it stays selected. Message:
  「置き換えると前後の読みが変わるため、置換しませんでした」/ "Not replaced: it would change how the text around it is read".
- **Replace all**: `ReplaceAll`. When `Replaced` > 0, the edit is made with one `Select` + `SelectedText`, so one Ctrl+Z
  undoes all of it, and the caret is put at `End`. Message: 「n 件置換しました」/ "Replaced n", followed, when
  `Skipped` > 0, by 「（m 件は前後の読みが変わるため置換していません）」/ " (m not replaced: they would change how the
  text around them is read)".
- **No match**: 「見つかりません」/ "Not found"; the selection stays.
- **Failures** (structure mode), with line and character from `EquationSource.LineAndColumn` of the string named:
  - `NotAnEquation`: 「数式ではないため、LaTeX の構造では検索できません」/ "The text is not an equation, so it cannot be searched by LaTeX structure"
  - `TextUnreadable`: 「テキストを LaTeX として読めないため、構造では検索できません（行 {0}、{1} 文字目）」/ "The text cannot be read as LaTeX, so it cannot be searched by structure (line {0}, character {1})"
  - `FindUnreadable`: 「検索する文字列を LaTeX として読めません（{0} 文字目）」/ "The find text cannot be read as LaTeX (character {0})"
  - `ReplacementUnreadable`: 「置換後の文字列を LaTeX として読めません（{0} 文字目）」/ "The replacement cannot be read as LaTeX (character {0})"
- The message label is cleared when the find text, replacement text, mode or check box changes.
- Structure mode reads the text on each action, never while the user types; the live check's result is not reused.
- Every edit goes through the text box's normal `TextChanged`, so the live check, the colours and the close
  confirmation behave as for typed edits.

#### 3.7.4 Session state

The find text, replacement text and check box are kept while the editor is open, also when the panel is closed and
opened again; the mode is set by the key that opens the panel. Nothing is saved when the editor closes.

### 3.8 Structure

- Project / namespace: `CorrectEqn.Core/Editor/LatexFind.cs` (public API and text mode) and further internal files under
  `CorrectEqn.Core/Editor/` for the structure reader; parser hooks inside `CorrectEqn.Core/Parsing/` and
  `CorrectEqn.Core/Latex/LatexMacros.cs`. Add-in: `CorrectEqn/Editor/EditorFindPanel.cs` (the panel), changes in
  `EditorWindow.cs`; strings in `CorrectEqn/UI/UiStrings.cs`.
- The structure reader reads the parser's own view of the items: the parser's argument readers report the source
  ranges they read to an optional recorder (3.9). The structure reader never keeps a table of commands or argument
  counts of its own.
- The add-in calls only `LatexFind`; all LaTeX knowledge stays in Core.
- docs/DEVELOPMENT.md: add rows to the Project layout file table for `LatexFind.cs`, the structure reader's files and
  `EditorFindPanel.cs`; extend the `EditorWindow.cs` row ("…, the find panel's keys") and the `tools/checks/Test-EditorWindow.ps1` row
  ("Checks the LaTeX editor window's move to the error (status line click and F8) and the find panel's keys and
  actions in a hidden window of the built add-in"); add a Design rules bullet:
  "The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
  recorder is null during conversion and is never passed to the parser's probes."
- User documentation:
  - docs/USAGE.md, section "LaTeX Editor": a new paragraph after the paragraph that ends "…**No** returns to the
    text." and before "You can change the editor's font and colours…", describing Ctrl+H / Ctrl+Shift+H, the two modes
    with the examples `x` / `\exp`, `x_i` / `x_{i}`, the corrections (`x_{ij}`, `\alpha b`), skipped replacements,
    F3 / Shift+F3, Esc, and one Ctrl+Z for Replace all.
  - docs/USAGE.ja.md, section 「LaTeX エディタ」: the same paragraph in Japanese, after the paragraph that ends
    「…**いいえ** を選ぶと入力に戻ります。」 and before 「エディタのフォントと色は、…」.
  - README.md feature bullet "Write LaTeX in the **LaTeX Editor**, with brace and environment completion, indentation
    keys and live error display." becomes "…, indentation keys, live error display, and find and replace that
    understands LaTeX structure."; README.ja.md 「…字下げのキー、入力中のエラー表示があります。」 becomes
    「…字下げのキー、入力中のエラー表示、LaTeX の構造を考慮した検索と置換があります。」.

### 3.9 The parser recorder

- `LatexParser` gets one optional recorder, null by default. When it is null, the parser does exactly what it does
  today; the only added work is the null checks.
- The recorder is set only on a parser the structure reader creates; `OmmlConverter`, `EquationSource`, the macro
  reader's `IsBuiltIn` check and the insertion path never set it.
- A probe the parser creates (`FunctionBracketEnd`) never receives the recorder.
- `LatexMacros` reports, through its own optional recorder, the source ranges of each user macro call and of its
  arguments in the original text; null by default, with the same rule.
- No static state is added.

## 4. Constraints

- Compatibility: no change to any public member that exists today. `CorrectEqn.Core` stays `net472`, BCL only.
- Dependencies: none added (docs/DEVELOPMENT.md: no third-party LaTeX libraries; tests use xUnit only).
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`, signing settings
  in `CorrectEqn.csproj`); `.githooks/`; `.claude/settings.json`. `CorrectEqn.csproj` items stay on one line each, with no
  final newline (Visual Studio rewrites it).
- Conventions: `.editorconfig` and analyzers with `-warnaserror`; a file's namespace matches its folder.
- Design rules (docs/DEVELOPMENT.md), for this task:
  - Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers; the
    structure reader asks the parser through the recorder and keeps no table of its own. Token rules live in `LatexLexer`.
  - `CorrectEqn.Core` must not reference Office or VSTO. All LaTeX knowledge (matching, corrections, safety) is in
    Core; the add-in handles only the panel, the keys, the selection and the messages.
  - Code and comments are in English. User-facing strings live in `UiStrings`, in Japanese and English, not in Core.
  - The editor's text box: while an IME composition is open, nothing reads its text, selection or formatting; the
    panel's actions and keys do nothing then. The same holds for a composition in the panel's text boxes (3.7.2). Check
    IME behaviour inside Word, not in a test window: the IME path differs. Edits are made with `Select` +
    `SelectedText` (one undo unit each).
    Formatting and the bracket highlight are not touched by the panel.
  - Never set, after the text box's handle exists, a `RichTextBox` / `TextBoxBase` property that recreates the handle
    (such as `HideSelection`, `Multiline`, `ScrollBars`, `WordWrap`, `RightToLeft`, `BorderStyle`): it clears the undo
    history and the TOM state the colours rely on. W27 checks this for the panel's opening and closing.
  - A LaTeX editor session reads its conditions once: the panel uses `EditorConditions.Macros` and
    `CoversWholeParagraphs` of the session; it never reads `macros.tex` or the coverage again.
- The conversion path must not change (R8): `OmmlConverter.Convert`, `ConvertApproximately`, `EquationSource.Read`
  and the macros give the same results for every input.
- Existing tests whose expectations change: U25 in `tools/checks/Test-EditorTextBox.ps1` expects `EM_GETOPTIONS`
  0x1C0 instead of 0xC0, since `HideSelection` false (3.7.1) adds `ECO_NOHIDESEL` (changed after approval, 2026-12-24,
  by the human's choice; the value stays exact). No other. Confirmed with a prototype of the recorder hooks (all Core tests
  pass; Compare-ConversionOutputs: no difference). `Test-EditorWindow.ps1` finds the window's text box and status label with
  `window.Controls.OfType<RichTextBox>().Single()` and `OfType<Label>().Single()`; the panel is one container
  control so that these stay valid. `Test-EditorTextBox.ps1` U17 does not list Ctrl+H or Ctrl+Shift+H.

## 5. Non-goals

- Highlighting, brace completion or any other editor aid in the panel's text boxes.
- Regular expressions, whole-word matching, finding line breaks or multi-line find text.
- Replacing only in the selection; search history; saving the panel's settings.
- Structure mode: macro expansion; synonyms (`\le` / `\leq`); Unicode characters for commands (`α` / `\alpha`,
  U+2212 / `-`); the order of `_` and `^`; `x'` / `x^\prime`; placeholders that match any argument (`\frac{#1}{#2}`).
- Find and replace in the Word document; a context menu item for the panel; a separate find window.
- Any change to the conversion's output, errors or approximations, and refactoring of the parser beyond the recorder.

## 6. Implementation freedom

- Splitting and naming of internal types and methods; the recorder's interface and how the structure reader builds and
  compares items.
- How the text with an accepted replacement is re-read in Replace All (from scratch each time or otherwise), within
  the performance check of A60.
- The panel's control layout (sizes, spacing, wrapping), within 3.7.1.
- The access-key letters (3.7.2).

## 7. Acceptance criteria

> Expected values marked **[P]** were copied from a probe of the current build (a copy of
> `CorrectEqn/bin/Release/CorrectEqn.Core.dll`, `OmmlConverter.Convert`); they describe how the current parser reads
> the text. Every A row, [P] or not, was also run against a throwaway prototype of 3.1-3.6 and 3.9 built from main,
> and gave the expected value written here.

Core tests (xUnit, `CorrectEqn.Core.Tests/Editor/LatexFindTests.cs`). Matches are written as (start, length). Unless
stated, options are structure mode, `coversWholeParagraphs` false (Inline), no macros.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Text mode, match case: `aaaa`, find `aa` | (0,2), (2,2) | R3 | Automated |
| A2 | Text mode, match case off: `Ab ab`, find `AB` | (0,2), (3,2) | R3 | Automated |
| A3 | Text mode: `\exp x`, find `x`, ReplaceAll `y` | text `\eyp y`; Replaced 2 | R3 | Automated |
| A4 | Text mode: `a % x\nx`, find `x` | (4,1), (6,1) (comments are text) | R3 | Automated |
| A5 | `\exp x`, find `x` | (5,1) only | R4 | Automated |
| A6 | `\leq x`, find `\le` | none (`\leq` is one control word) | R4 | Automated |
| A7 | `x_{i}+x_i`, find `x_i` | (0,5), (6,3) | R4 | Automated |
| A8 | `\frac{1}{2}`, find `\frac12` | (0,11) | R4 | Automated |
| A9 | `\sqrt[3]{x}`, find `\sqrt[3]x` | (0,11) | R4 | Automated |
| A10 | `{x}+x`, find `x` | (1,1), (4,1) | R4 | Automated |
| A11 | `{x}+x`, find `{x}` | (0,3) | R4 | Automated |
| A12 | `a{+}b`, find `a+b` | none | R4 | Automated |
| A13 | `{a+}b`, find `a+b` | none | R4 | Automated |
| A14 | `12+1`, find `1` | (3,1) only | R4 | Automated |
| A15 | `x_12`, find `1` | (2,1) | R4 | Automated |
| A16 | `x_{12}`, find `12` | (3,2) | R4 | Automated |
| A17 | `\alpha x+\alpha  x`, find `\alpha x` | (0,8), (9,9) | R4 | Automated |
| A18 | `\alpha{}x`, find `\alpha x` | none | R4 | Automated |
| A19 | `X+x`, find `x`, options match case **false** | (2,1) only | R4 | Automated |
| A20 | `\sin a+b`, find `a+b` | (5,3) | R4 | Automated |
| A21 | `\text{x}+x`, find `x` | (9,1) only | R4 | Automated |
| A22 | `\label{x}x` Display, find `x` | (9,1) only | R4 | Automated |
| A23 | `\begin{pmatrix}p\end{pmatrix}`, find `p` | (15,1) only | R4 | Automated |
| A24 | `\text{a b}+\text{a  b}`, find `\text{a b}` | (0,10) only | R4 | Automated |
| A25 | `x_%c\ni`, find `x_i` | none (comment inside) | R4 | Automated |
| A26 | `x_i^2`, find `x_i` | (0,3) | R4 | Automated |
| A27 | `x^2_i`, find `x_i` | none | R4 | Automated |
| A28 | `{{x}}`, find `{x}` | (1,3) (the outer group is not equal to `{x}`) | R4 | Automated |
| A29 | `\left( x \right)+x`, find `x` | (7,1), (17,1) | R4 | Automated |
| A30 | `\begin{aligned}a&b\end{aligned}` Display, find `a&b` | (15,3) | R4 | Automated |
| A31 | Macros `\newcommand{\vect}[1]{\mathbf{#1}}`: `\vect x+\vect{x}+\mathbf{x}`, find `\vect{x}` | (0,7), (8,8) | R4 | Automated |
| A32 | Same macros: `\vect{ab}`, find `b` | (7,1) | R4 | Automated |
| A33 | `$x_i$`, find `x_i` | (1,3) | R4 | Automated |
| A34 | `x_i`, find `i` | (2,1) | R4 | Automated |
| A35 | `x_{i}`, find `i` | (3,1) (content, braces outside) | R4 | Automated |
| A36 | `x_{i}+{i}`, find `{i}`; `x_{{i}}`, find `{i}`; `x_i`, find `{i}`; `\frac{1}{2}`, find `{1}` | (6,3) only; (3,3); none; none (argument braces are not a group item) | R4 | Automated |
| A40 | `x^`, find `x`; and `\alphax`, find `x` | Failure TextUnreadable, FailurePosition 2, Error MissingArgument `^` [P]; TextUnreadable at 0, UnsupportedCommand `\alphax` [P] | R6 | Automated |
| A41 | `\ref{a}`, find `a`; ` \TeX `, find `x`; `\LaTeX{}`, find `x`; `\TeX x`, find `x` | Failure NotAnEquation [P: the reading is Reference]; NotAnEquation [P: Logo]; NotAnEquation [P: Logo]; TextUnreadable at 0, UnsupportedCommand `\TeX` [P] | R6 | Automated |
| A42 | `x`, find `\left(` | Failure FindUnreadable, FailurePosition 6, Error kind UnbalancedGroup | R6 | Automated |
| A43 | `x`, find `\frac{a}` | Failure FindUnreadable, FailurePosition 8, Error kind MissingArgument | R6 | Automated |
| A44 | `x`, find `{a` | Failure FindUnreadable, FailurePosition 2, Error kind UnbalancedGroup | R6 | Automated |
| A45 | `x`, find `\end{aligned}\begin{aligned}` | Failure FindUnreadable, FailurePosition 0, Error kind UnbalancedGroup | R6 | Automated |
| A46 | `x`, find ` % c` | Failure FindUnreadable at 4, Error kind Empty [P: ` % c` alone is Empty at 4] | R6 | Automated |
| A47 | `x`, find `x`, ReplaceAll `\frac{a}` | Failure ReplacementUnreadable, FailurePosition 8 | R6 | Automated |
| A48 | `\begin{aligned}a&b\\c\end{aligned}` Display, find `\\` and find `&` | readable; one match each | R6 | Automated |
| A49 | `\begin{aligned}a\\ [1pt] b\end{aligned}` Display (Approximable, UnsupportedCommand `\\[1pt]` at 16 [P]), find `a` | (15,1) | R6 | Automated |
| A50 | `x_i`, `i` → `ij` (ReplaceAll) | `x_{ij}` | R5 | Automated |
| A51 | `\frac12`, `1` → `10` | `\frac{10}2` [P: converts, output `10`,`2`] | R5 | Automated |
| A52 | `x_i`, `i` → (empty) | `x_{}` [P: converts] | R5 | Automated |
| A53 | `\frac12`, `1` → `\alpha` | `\frac\alpha2` [P: converts] | R5 | Automated |
| A54 | `x_i`, `i` → `{jk}`; and `i` → `{j}` | `x_{jk}`; `x_{j}` | R5 | Automated |
| A55 | `x_i`, `i` → `{a}{b}` | `x_{{a}{b}}` [P: converts] | R5 | Automated |
| A56 | `x_{i}`, `i` → `j`; `i` → `jk`; `i` → (empty); `x_{ij}`, `i` → `k` | `x_{j}`; `x_{jk}`; `x_{}`; `x_{kj}` | R5 | Automated |
| A57 | `x_{i}`, `x_i` → `y`; `x_{i}`, `_i` → `_j` | `y`; `x_j` | R5 | Automated |
| A58 | `ab`, `a` → `\alpha`; `\alpha\beta`, `\beta` → `x`; `\alpha+x`, `+` → (empty); `\alpha{}x`, `{}` → (empty) | `\alpha b`; `\alpha x`; `\alpha x`; `\alpha x` [P: `\alpha x` converts to α, x] | R5 | Automated |
| A59 | `x^2`, `x` → `a+b` | `a+b^2`; Replaced 1 [P: converts] | R5 | Automated |
| A60 | The 2713-character text `\begin{aligned}` + LF + 40 rows joined by LF + LF + `\end{aligned}`, where row N (N = 1…40, in decimal) is `x_{N}^2 + \frac{a_N}{b_N} &= \sqrt{c_N} + \sum_{k=1}^{n} k^2 \\` (the `n` of `^{n}` is the letter n); Display, find `k`, ReplaceAll `j` | 80 replaced, 0 skipped (no time limit in the test; the time is measured in section 8) | R5 | Automated |
| A61 | `x_1 y_2`, `y` → (empty), ReplaceOne | unchanged; Replaced 0, Skipped 1 [P: `x_1 _2` is `DoubleScript` at 4] | R5 | Automated |
| A62 | `x_1`, `x` → `a_1` | unchanged; Skipped 1 [P: `DoubleScript` at 3] | R5 | Automated |
| A63 | `\begin{aligned}a\\ x[1pt] b\end{aligned}` Display, `x` → (empty) | unchanged; Skipped 1 [P: result reads `\\[1pt]` as an option] | R5 | Automated |
| A64 | `\begin{aligned}a\\ x*b\end{aligned}` Display, `x` → (empty) | unchanged; Skipped 1 [P: result output `a`,`b`] | R5 | Automated |
| A65 | `1+2`, `+` → (empty) | unchanged; Skipped 1 [P: `12` is one run] | R5 | Automated |
| A66 | `x_1 yy_2`, `y` → (empty), ReplaceAll | `x_1 y_2`; Replaced 1, Skipped 1; End 4; Edit (4,1), EditText "" | R5 | Automated |
| A67 | `a+a+a`, `a` → `b`, ReplaceAll | `b+b+b`; Edit (0,5), EditText `b+b+b`; End 5 | R2 | Automated |
| A68 | ReplaceOne with a span that is not a match | `ArgumentException` | 3.2 | Automated |
| A69 | Null text, find, replacement or options; empty find | `ArgumentNullException`; `ArgumentException` | 3.2 | Automated |
| A70 | `Compare-ConversionOutputs.ps1` with the main build as baseline and the task build as candidate | no differing case, exit code 0 | R8 | Automated (validation) |
| A71 | The existing Core, Update, editor text box and editor window checks | pass unchanged | R8 | Automated (validation) |

Editor window checks (added to `tools/checks/Test-EditorWindow.ps1` after its existing W1–W10, hidden window, no
Word). Each row starts from a new window with no initial text, conditions `coversWholeParagraphs` false and no macros,
sets the text with `input.Text` and the caret or selection with `input.Select`.

The window is never shown, so `Visible` is false for every control and `Focus()` moves nothing [P: a WinForms form that
is never shown, 2026-12-24]. The rows therefore observe:

- whether the panel is open through an internal `IsOpen` property of `EditorFindPanel` (read by reflection);
- the focus through `ActiveControl`: the window and the panel move the focus with `Select()`, which sets the active
  control in a hidden window too [P]. "Focus in X" means the window's `ActiveControl` is X, or is the panel and the
  panel's `ActiveControl` is X;
- the mode, the check box, the two texts and the message through the panel's controls;
- that the window stays open through its `DialogResult` (None). Esc cannot press the Close button of a hidden window
  [P: `ProcessDialogKey(Esc)` returns true and leaves `DialogResult` None], so W15 checks only that Esc is left to it.

Keys are sent through `ProcessCmdKey` of the control that has the focus, where a key from the message loop arrives
first (`LatexTextBox` passes what it does not handle on to the window, a plain `TextBox` to its parents): through the
editor's text box unless the row says "through the find box". "Ctrl+H", "Esc", "Enter" and "F3" below mean that call,
and "returns" its result. In a shown window a key that `ProcessCmdKey` handles (returns true) is neither translated nor
dispatched, so Ctrl+H never reaches the find box as a Backspace (`WM_CHAR` 8); the rows check the return value for
that, since the reflection call runs no message loop. (The existing W3 sends F8 to the window directly; the new rows do
not.) The panel's buttons are pressed by invoking their `OnClick` (as the existing rows do for the status line), which
leaves the focus where it was, and the panel's texts are set through their `Text`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| W11 | Text `x+y`, select (0,1); Ctrl+H | returns true; panel open; text mode; find text `x`, all selected; focus in the find box | R1 | Automated |
| W12 | Text `x+y`, caret at 0; Ctrl+Shift+H | returns true; panel open; structure mode; match case check box disabled | R1 | Automated |
| W13 | Text `ab`, caret at 2; Ctrl+H (focus is then in the find box); Esc through the find box | returns true; panel closed; `DialogResult` None; focus in the editor's text box; selection (2,0) | R7 | Automated |
| W14 | Text `ab`, caret at 2; Ctrl+H; `input.Select()` (focus in the editor's text box); Esc | returns true; panel closed; `DialogResult` None | R7 | Automated |
| W15 | Text empty, panel never opened; Esc | returns false (Esc is left to the window's `CancelButton`, as today); panel closed; the window's `CancelButton` is its button "Close" | R7 | Automated |
| W16 | Text `a+a+a`, caret at 0; Ctrl+H; find text `a`; Find next three times, then once more | selections (0,1), (2,1), (4,1); then (0,1) with the message "Search continued from the start" | R2 | Automated |
| W17 | Text `a+a+a`, caret at 5; Ctrl+H; find text `a`; Find previous twice | (4,1); then (2,1) | R2 | Automated |
| W18 | Text `a+a+a`, caret at 0; Ctrl+H; find text `a`, replace text `b`; Replace all; then `input.Undo()` once | text `b+b+b`, message "Replaced 3"; after the undo `a+a+a` | R2 | Automated |
| W19 | Text `x_1 yy_2`, caret at 0; Ctrl+Shift+H; find text `y`, replace text empty; Replace all | text `x_1 y_2`; message "Replaced 1 (1 not replaced: they would change how the text around them is read)" | R5 | Automated |
| W20 | Text `x^`, caret at 0; Ctrl+Shift+H; find text `x`; Find next | message "The text cannot be read as LaTeX, so it cannot be searched by structure (line 1, character 3)" [P: ErrorPosition 2]; selection (0,0) | R6 | Automated |
| W21 | Text `a+a+a`, caret at 2; Ctrl+H; find text `a`; Esc; F3; then `input.Select(5, 0)`; F3 | first F3 returns true; selection (2,1); panel closed. Second F3: selection (0,1) (wrapped); panel still closed; message text empty | R2 | Automated |
| W22 | Text empty; Ctrl+H; find text `q`; Esc; Ctrl+Shift+H | panel open; find text `q`; structure mode | 3.7.4 | Automated |
| W23 | Text `a`, caret at 0; Ctrl+H; find text `b`; Esc; F3 | F3 returns true; panel open; message "Not found"; focus in the editor's text box; selection (0,0) | R2 | Automated |
| W24 | Text `x_{i}`, caret at 0; Ctrl+Shift+H; find text `x_i`; Enter through the find box; then Ctrl+Shift+H through the find box; then `input.Select()` and Ctrl+H | after Enter: selection (0,5), focus in the find box. After the second Ctrl+Shift+H: find text `x_i`, structure mode. After Ctrl+H from the editor's text box: find text `x_{i}`, text mode | R1 | Automated |
| W25 | Text `x_1 y_2+y`, caret at 0; Ctrl+Shift+H; find text `y`, replace text empty; Find next; Replace | after Find next: selection (4,1). After Replace: text `x_1 y_2+y`; selection (8,1); message "Not replaced: it would change how the text around it is read" [prototype: ReplaceOne at (4,1) is Skipped 1; matches (4,1), (8,1)] | R5 | Automated |
| W26 | Text `x`, caret at 0; Ctrl+H; find text `ab`; Ctrl+H through the find box | returns true; panel open; find text `ab`, all selected; text mode | R1 | Automated |
| W27 | Text empty; `input.SelectedText = "ab"` (an undoable edit); note `input.Handle`; Ctrl+H; Esc; Ctrl+Shift+H; Esc | `input.HideSelection` false throughout; `input.Handle` unchanged; `input.CanUndo` true; then `input.Undo()` once: text empty | R2 | Automated |

The W rows run with the UI in English (the check's existing strings are English).

Manual checks in Word. Common start: close Word; start Word with a new blank document; put the caret in the empty
first paragraph; press **挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys with the editor window active,
without clicking first. The UI language of the add-in is Japanese.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | In the editor's text box, type `x_i+x_{i}`. Press Ctrl+Shift+H. Type `x_i`, Tab, type `y`. Click 「すべて置換」. | The text box shows `y+y`. The panel's message line shows 「2 件置換しました」. | R1, R2, R4 | Manual |
| M2 | Set the input mode to 「あ」 (any way) in the editor's text box. Type `a`, without confirming the composition press Ctrl+H. | The panel does not open. (What the IME itself does with Ctrl+H is not checked.) | 3.7.2 | Manual |
| M3 | In the editor's text box, type `ab`. Press Ctrl+H. Type `a`. Press Esc. | The panel closes and the editor stays open. Type `c`: the editor's text box shows `abc`. | R7 | Manual |
| M4 | In the editor's text box, type `a+a`. Press Ctrl+H. Type `a`, Tab, type `b`. Click 「すべて置換」. Press Ctrl+Enter. | The document's first paragraph holds one equation `b+b`; the editor is closed; typing `z` puts `z` in the document. | R2 | Manual |
| M5 | In the editor's text box, type `ab`. Press Ctrl+H. Set the input mode to 「あ」 (any way) in the find text box. Type `a`; without confirming the composition press Esc. | The panel stays open and the editor stays open. (What the IME does with the composition is not checked.) | 3.7.2 | Manual |
| M6 | In the editor's text box, type `ab`. Press Ctrl+H. Set the input mode to 「あ」 (any way) in the find text box. Type `a`; press Enter once. Then press Enter again. | After the first Enter: the find text box shows 「あ」, the panel's message line is empty, and the editor's text box shows `ab` with nothing selected. After the second Enter: the message line shows 「見つかりません」. | 3.7.2 | Manual |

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

Conversion unchanged (A70; Claude runs it):

```sh
git archive --format=zip -o <scratchpad>/base.zip main; Expand-Archive <scratchpad>/base.zip <scratchpad>/base
MSBuild <scratchpad>/base/CorrectEqn.Core/CorrectEqn.Core.csproj -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Baseline <scratchpad>/base/CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
```

A60 timing (Claude, not a test): call `ReplaceAll` on A60's text once with the task's Release build of
`CorrectEqn.Core.dll` and report the time; 2 s is the guide (the prototype took 0.6–0.8 s; conversion of the text
takes about 2 ms [P]), and a longer time is reported as a concern.

No `Category=UI` tests are added. The manual checks M1–M6 are run by the human in Word.

## 9. Open questions

None.
