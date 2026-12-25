# Complete command and environment names while typing in the LaTeX editor

- Status: Approved
- Task ID: 20261225-editor-completion
- Branch: agents/editor-completion

---

## 1. Objective

The LaTeX editor reports an unsupported name only after it has been typed (and, since 20261225-command-suggestions,
suggests close names). While typing, a list of the names that start with what has been typed — `\al` → `\aleph`,
`\alpha` — saves typing and avoids the misspelling in the first place.

The list must not be a second list of names kept by hand next to the parser (the person asked for this in
20261225-command-suggestions). Prototype, 2026-12-25 (main 9c5f9fd): the names in Core's symbol tables plus the
string literals in Core's own code, each kept only when the converter accepts it, give 600 commands and 18
environments in 279 ms, and include every command of `docs/LATEX-REFERENCE.md` the converter accepts strictly. A
prototype window with the real `LatexTextBox` and a list overlaid in the window was tried by the person (keyboard,
mouse, IME, bottom edge): all as expected.

## 2. Requirements

- R1: The vocabulary is gathered from the converter's own data and code and filtered by the converter; no list of
  names is kept by hand. Only names that convert strictly (without approximation) are offered. Names defined in the
  session's `macros.tex` are included.
- R2: Typing `\` and letters shows the commands that start with those letters; after `\begin{`, the environments. The
  list never takes the focus from the text box.
- R3: While the list is shown, Up / Down choose, Tab / Enter accept, Esc closes the list (only), a click accepts.
  Every other key behaves as today.
- R4: Accepting replaces only the typed letters with the name (for an environment, it then acts as typing `}`); one
  Ctrl+Z undoes the whole acceptance.
- R5: Nothing else changes when the list is not shown (keys, undo, IME, find panel, the live check).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core.Editor;

// Names the editor offers while typing (spec 20261225-editor-completion).
public sealed class LatexVocabulary
{
    public static LatexVocabulary Build(LatexMacros macros);
    public IReadOnlyList<string> Commands { get; }      // without backslash, ordinal order
    public IReadOnlyList<string> Environments { get; }  // ordinal order; may end with '*'
}

public sealed class CompletionContext
{
    public int Start { get; }            // index of the first typed letter (after '\' or "\begin{")
    public string Prefix { get; }        // the typed letters (may be empty for an environment)
    public bool Environment { get; }
    public IReadOnlyList<string> Names { get; } // the offered names, ordinal order, at least one
}

public static class LatexCompletion
{
    public static CompletionContext? Find(string text, int selectionStart, int selectionLength, LatexVocabulary vocabulary);
    public static BraceEdit Accept(string text, int caret, CompletionContext context, string name);
}
```

Arguments are checked as in `BraceCompletion.Apply` (`ArgumentNullException`, `ArgumentOutOfRangeException`);
`Accept` throws `ArgumentException` when `name` is not in `context.Names`.

### 3.2 Behavioral contract

**Vocabulary (`LatexVocabulary.Build`).**
- Candidates: (a) the string keys of every static collection field of `LatexSymbols` (dictionaries' keys, sets'
  items), (b) every string literal (`ldstr`) in the methods and constructors of the Core assembly, read through
  reflection on Core's own assembly at run time, (c) the names defined in `macros`. A leading backslash is removed.
  Kept as candidates: ASCII letters only, or (environments only) ASCII letters followed by one `*`.
- A command candidate `n` is kept when the converter accepts it strictly: with the probes of
  `LatexSuggestions.IsKnown` (`\n{a}{b}` inline, display, and inside `\begin{array}{c}…\end{array}` inline; for an
  environment `\begin{n}a\end{n}` inline and display), but with `OmmlConverter.Convert(input, macros)` (strict, the
  given macros, no `WithApproximations`). "Strictly" means the probes run without approximations, not that the probe
  text converts: as in `IsKnown`, the name is known when the converter does not report that name itself as unknown.
  Each probe's outcome:
  - the conversion returns: the probe accepts;
  - it throws `LatexConversionException` of another kind, or of kind `UnsupportedCommand` (command) /
    `UnsupportedEnvironment` (environment) with another `Detail`: the probe accepts (for example `\begin{a}{b}`
    fails on its environment name `a`, so `begin` is known);
  - it throws `LatexConversionException` of that kind with `Detail` equal to `\n` (command) or `n` (environment): the
    probe rejects;
  - it throws any other exception: the probe rejects (an unexpected failure never adds a name).
  The name is kept when at least one probe accepts. The probe logic is shared with `LatexSuggestions` (one place, a
  strict / approximate switch), not copied.
- Prototype values (empty macros, main 9c5f9fd; corrected 2026-12-25 after implementation found that the first
  prototype had not applied the letters-only rule to the symbol table keys): 867 candidates, 600 commands (letters
  only; the symbol commands `\|` `\{` `\}` `\#` `\%` `\&` `\_` `\$` are not candidates), 18 environments in ordinal
  order `Bmatrix Vmatrix align align* aligned array bmatrix cases equation equation* gather gather* gathered matrix
  pmatrix smallmatrix split vmatrix`. Names that only convert approximately (`\shortmid`, `\hline`, `\texttt`, …) and
  names that are not math commands (`\ref`, `\newcommand`, …) are not offered.
- The editor builds the vocabulary once per editor window, on a background task started when the window opens, with
  the window's macros. Until it is ready no list is shown. A failure is logged (`DebugLog.Exception`) and the editor
  works without completion.

**When a list is shown (`LatexCompletion.Find`).** All of the following hold, else `null`:
- `selectionLength == 0`; let `caret = selectionStart`.
- The character at `caret`, if any, is not an ASCII letter (the caret is at the end of a name).
- Let `i` be the start of the run of ASCII letters ending at `caret` (possibly `i == caret`).
  - Command: `caret > i`, the character at `i - 1` is `\` and it is not escaped (an even number of backslashes before
    it). `Prefix` is the letters.
  - Environment: the seven characters before `i` are `\begin{` and that `\begin` is not escaped. `Prefix` may be empty.
- The caret is not in a `%` comment: no unescaped `%` between the start of the line and `i`.
- There is no rule for groups: inside `\text{…}`, `\label{…}` or any other argument the same rules apply (typing
  `\text{\al` shows the list as `\al` does).
- `Names` are the vocabulary names (commands or environments) that start with `Prefix` (ordinal, case-sensitive) and
  are not equal to it; there is at least one; and `Prefix` itself is not a vocabulary name (typing a complete name,
  such as `\sin` or `\in`, closes the list so that Enter and Tab keep their meaning).

**Accepting (`LatexCompletion.Accept`).**
- Command: the edit replaces `Prefix` (from `Start`) with `name`; the caret ends after it.
- Environment: the result is that of typing the rest of `name` and then `}`: `Prefix` is replaced with `name`, then
  `BraceCompletion.Apply(text', caret', 0, '}')` is applied when it returns an edit (skipping an existing `}`, adding
  `\end{name}` when needed), else `}` is inserted. One `BraceEdit` covers both.
- Prototype (2026-12-25, the real `BraceCompletion`): `\begin{ma}` caret 9, `matrix` → `\begin{matrix}\end{matrix}`
  caret 14; `\begin{ma` caret 9 → the same; `\begin{ma}x\end{matrix}` caret 9 → `\begin{matrix}x\end{matrix}` caret 14;
  `\begin{}` caret 7, `align*` → `\begin{align*}\end{align*}` caret 14; `a \begin{pm}b` caret 11, `pmatrix` →
  `a \begin{pmatrix}\end{pmatrix}b` caret 17.

**The list (add-in).**
- A list box inside the editor window, over the text box, never focusable (not selectable, not a tab stop, no
  activation on click). Font: the text box's font. Rows: the names without backslash; at most 8 visible, the rest by
  scrolling. Width: that of the longest shown name (borders and a vertical scroll bar included when shown), but at most
  the text box's client width; a longer name is cut at the list's right edge (no horizontal scroll bar).
- Rows and side: let `wanted = min(8, Names.Count)`, `below` = the rows that fit between the bottom of the caret line
  and the bottom of the text box's client area, `above` = the rows that fit between its top and the top of the caret
  line (whole rows of the list's item height, borders included). When `below >= wanted`: below, `wanted` rows.
  Otherwise on the side with more rows (below on a tie), `min(wanted, that side's rows)` rows. When that is 0, the
  list is not shown. The list always lies inside the text box's client area. The first name is selected when the list appears or changes.
- Position: its left edge at the first typed letter's left (`GetPositionFromCharIndex(Start)`), moved left when needed
  so that its right edge stays inside the text box's client area (with the width cap, a left edge of 0 always fits);
  the side and rows as above.
- It is recomputed (`Find`) after every text change and caret move of the text box. It is hidden when `Find` returns
  null, while the IME composes (`IsComposing`), while the window's active control is not the text box (the find panel or a button has the focus), when the text box
  scrolls, when the window is resized, and before the vocabulary is ready.
- Keys, only while the list is shown, handled first in `LatexTextBox.ProcessCmdKey` (before its Tab / Enter handling,
  and so before the window's Esc / find panel handling). Only these five, each with no modifier (`keyData` equal to
  `Keys.Down`, `Keys.Up`, `Keys.Tab`, `Keys.Enter`, `Keys.Escape` exactly): Down / Up move the selection by one
  (stopping at the ends); Tab and Enter accept the selected name; Esc hides the list (the editor stays open). Every
  other key, including the same keys with Shift, Ctrl or Alt (Shift+Tab, Ctrl+Enter, Shift+Up, …), goes on as today,
  and the list is recomputed after it.
- A left click on a row accepts that name; the focus stays in the text box.
- Accepting applies the edit as `TryApplyEdit` does (one replacement of the text box's selection, then the caret), so
  one Ctrl+Z restores the text before acceptance. The list is then recomputed (normally hidden).
- Thread safety: the vocabulary is built on a worker; it is handed to the UI thread through the window's existing
  marshalling (as the live check); `LatexVocabulary` is immutable after `Build`.

### 3.3 Structure

- Core: new `CorrectEqn.Core/Editor/LatexVocabulary.cs`, `CorrectEqn.Core/Editor/LatexCompletion.cs`;
  `Latex/LatexSuggestions.cs` (probe shared, strict switch); `Latex/LatexMacros.cs` (an internal accessor for the
  defined names).
- Add-in: new `CorrectEqn/Editor/EditorCompletionList.cs` (the list control and its placement);
  `Editor/LatexTextBox.cs` (key hook); `Editor/EditorWindow.cs` (vocabulary task, wiring).
- Checks: `tools/checks/Test-EditorTextBox.ps1` and / or `Test-EditorWindow.ps1` (section 7).
- Documentation: `docs/USAGE.md`, in the LaTeX editor part after the sentence on syntax colours:
  "While you type `\` and letters, a list shows the commands that start with them, and after `\begin{` the
  environments. **Up** and **Down** choose, **Tab** or **Enter** inserts the name (for an environment also `}` and its
  `\end{…}`), and **Esc** closes the list. Names defined in `macros.tex` are included; names that only convert
  approximately are not." `docs/USAGE.ja.md` at the same place:
  「`\` に続けて英字を入力すると、その文字で始まるコマンドの一覧が、`\begin{` の後では環境名の一覧が表示されます。
  **↑**・**↓** で選び、**Tab** または **Enter** で名前を入力します（環境名では `}` と対応する `\end{…}` も入ります）。
  **Esc** で一覧を閉じます。`macros.tex` で定義した名前も含まれ、近似でしか変換できない名前は含まれません。」
  `docs/DEVELOPMENT.md`, Core file table after `LatexSuggestions.cs`: `CorrectEqn.Core/Editor/LatexVocabulary.cs` |
  "Names the editor completes, gathered from the symbol tables and Core's string literals and kept when the converter
  accepts them strictly"; `CorrectEqn.Core/Editor/LatexCompletion.cs` | "When the editor shows the completion list and
  what accepting a name does".

## 4. Constraints

- Compatibility: Core net472 BCL only (reflection on its own assembly; no `System.Reflection.Metadata` package).
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge in Core, UI in `CorrectEqn/Editor`; no list of supported names;
  editor window checks run hidden, real keyboard focus and IME only in manual cases.
- Existing tests whose expectations change: none (the list is never shown by the current checks' inputs unless a check
  ends with `\` and letters; any that does is reported, not silently changed).

## 5. Non-goals

- `\end{` completion; suppressing the list inside `\text{…}` or other arguments; completing arguments, labels or
  colours.
- Ranking by use, fuzzy matching, descriptions or previews in the list.
- Names that only convert approximately, `\ref` / `\eqref` / `\pageref`, macro-file commands.

## 6. Implementation freedom

- Internal shapes of the probe sharing and the IL scan; the list's colours (system colours); how the background task
  is joined in tests.

## 7. Acceptance criteria

Core (xUnit). `V` is `LatexVocabulary.Build(LatexMacros.Empty)`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| V1 | `V` | 600 commands; the 18 environments of 3.2, in that ordinal order | R1 | Automated |
| V2 | every `\name` in `docs/LATEX-REFERENCE.md` that the strict probe accepts | is in `V.Commands` (read from the file at test time; fails when a new name is reachable only through a source the vocabulary does not read) | R1 | Automated |
| V3 | `shortmid`, `hline`, `texttt`, `ref`, `newcommand` | not in `V.Commands` | R1 | Automated |
| V4 | `Build(LatexMacros.Parse(@"\newcommand\myop{x}"))` | `myop` in `Commands`; not in `V.Commands` | R1 | Automated |
| C1 | `\al`, caret 3 | command context, `Start` 1, `Prefix` `al`, `Names` `aleph alpha` | R2 | Automated |
| C2 | `\in`, caret 3; `\sin`, caret 4 | null (complete names) | R2 | Automated |
| C3 | `\\al` caret 4 (escaped backslash); `% \al` caret 5 (comment); `\alx` caret 3 (a letter after the caret); `\al` with selection 1+2 | null each | R2 | Automated |
| C4 | `\begin{` caret 7 | environment context, `Prefix` empty, `Names` the 18 environments | R2 | Automated |
| C5 | `\begin{ma}` caret 9 | environment, `Prefix` `ma`, `Names` `matrix` | R2 | Automated |
| C7 | `\text{\al` caret 9 | command context, `Prefix` `al` (no group rule) | R2 | Automated |
| V5 | `begin`, `end` | in `V.Commands` (the probe accepts other errors than the name's own) | R1 | Automated |
| C6 | `\math` caret 5 | 16 names starting with `mathbb mathbf mathcal mathdollar mathellipsis mathfrak mathit mathnormal` | R2 | Automated |
| A1 | `\al` caret 3, `alpha` | edit gives `\alpha`, caret 6 | R4 | Automated |
| A2 | the five environment rows of 3.2 | results and carets as listed there | R4 | Automated |
| A3 | `name` not in `Names` | `ArgumentException` | 3.1 | Automated |

Editor (hidden window, `Test-EditorTextBox.ps1` / `Test-EditorWindow.ps1`; the vocabulary task is awaited before the
case):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| W41 | text `\al`, caret 3 | list shown with `aleph`, `alpha`, `aleph` selected; the text box keeps the focus | R2 | Automated |
| W42 | W41, then Down, Tab | text `\alpha`, caret 6, list hidden; one Undo gives `\al` | R3, R4 | Automated |
| W43 | W41, then Enter | text `\aleph`, caret 6 (Enter did not insert a line break) | R3 | Automated |
| W44 | W41, then Esc | list hidden; the editor window still open; text `\al` | R3 | Automated |
| W45 | text `\begin{ma}`, caret 9, Tab | text `\begin{matrix}\end{matrix}`, caret 14; one Undo gives `\begin{ma}` | R4 | Automated |
| W46 | text `\sin`, caret 4, Enter | text `\sin` + line break (today's Enter); no list | R2, R5 | Automated |
| W48 | text `  \al` (two spaces), caret 5, list shown; Shift+Tab | today's Shift+Tab (`EditorIndent.ShiftTab`, prototype 2026-12-25: removes 0+2): text `\al`, caret 3; the list is shown again for `\al` after the recomputation | R3, R5 | Automated |
| W49 | text box client height set so that it holds 4 lines; text `\a`, caret 2 (more than 8 names) | list shown with fewer than 8 visible rows, entirely inside the text box's client area | 3.2 | Automated |
| W50 | macros `\newcommand\zz` + 78 × `q` + `{x}` (one command named `zz` followed by 78 `q`, 80 letters); text box client width 200 pixels; text `\zz`, caret 3 | list shown with that one name; its width is at most the text box's client width and it lies entirely inside the client area | 3.2 | Automated |
| W47 | text `\al`, caret 3, the focus moved to the find panel (Ctrl+H) | list hidden | R2 | Automated |

Manual cases. **Common start (every case):** close Word; start Word with a blank document; on the Insert tab click
「LaTeX」→「LaTeX エディタ」; the editor window opens with the caret in its text box (input mode direct input, the
editor sets it). "Type" means pressing the keys in the text box without clicking first. **Common end:** press Esc
until the question 「入力した内容は失われます。エディタを閉じますか？」 appears (the first Esc may only close the list);
click 「はい」; close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `\al`. Press Down. Press Tab. Type `+\be`. Press Enter. | After `\al` a list under the text shows `aleph`, `alpha` with `aleph` highlighted; after Down `alpha` is highlighted; after Tab the text reads `\alpha` and the list is gone. After `+\be` a list starting with `begin` is shown; after Enter the text reads `\alpha+\begin` with no line break. | R2, R3, R4 | Manual |
| M2 | Type `\begin{ma`. Press Tab. Press Ctrl+Z. | After Tab the text reads `\begin{matrix}\end{matrix}` with the caret between `}` and `\end`; after Ctrl+Z it reads `\begin{ma}` (the `}` added when `{` was typed). | R4 | Manual |
| M3 | Type `\al`. Click `alpha` in the list. Type `x`. | After the click the list is gone and the text reads `\alpha`; after typing, the text reads `\alphax` (the caret stayed in the text box). | R2, R3 | Manual |
| M4 | Set the input mode to 「あ」 (any way). Type `\a` and then `い` without confirming (the IME shows its underlined composition). | While the composition is shown, no completion list is visible. | R2, R5 | Manual |
| M5 | Press Enter 12 times. Type `\al`. | The list is shown above the line with `\al`, fully inside the text box. | R2 | Manual |

M1–M5 walked against the code: the text box has the focus after opening (`ActiveControl = input`); Down / Tab /
Enter / Esc reach `LatexTextBox.ProcessCmdKey` first; `{` typed in M2 inserts `{}` by `BraceCompletion` (caret before
`}`), so the context is `\begin{ma}` caret 9; M4: with the IME on, `\` and `a` may be composed too — the case checks
only that no list is visible during composition; M5: 12 line breaks pass the bottom of the default 260-pixel-high
client area (prototype window: list placed above).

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

Word checks (Claude, with the human's go-ahead): the editor ones of DEVELOPMENT.md's list (EditorConditions,
EditorReadBack, EditorRestore, EditorComments, EditorReferences) with the test automation build, then the normal
Release build and `-Expect Absent`. M1–M5 by the human.

## 9. Open questions

- (none)
