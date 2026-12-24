# Reopen the equation just inserted from the editor with the text it was written in

- Status: Approved
- Task ID: 20261224-editor-source-restore
- Branch: agents/editor-source-restore

---

## 1. Objective

When the human inserts an equation from the LaTeX editor, notices a mistake in it (for example a subscript written
without braces) and opens the editor on it again, the editor shows the LaTeX written back from the equation, with
braces added to every argument and its own spacing and line breaks, not the text the human wrote. For the equation
inserted last from the editor, the editor now shows the text exactly as it was written (spaces and line breaks
included).
This is an aid, not a record of sources: the text is shown only when it is certain that it belongs to that equation
and would give it again. In every other case the editor opens exactly as today.

## 2. Requirements

- R1: The add-in remembers one text: the one from the last successful insertion of an equation from the editor
  (inserting or replacing), with that equation.
- R2: Opening the editor on that equation shows the remembered text instead of the written-back LaTeX, when every
  condition of 3.2 holds; a line under the text says so.
- R3: In every other case (another equation, the same equation after it changed, another story, text box or document,
  other macros, another default mode, anything that cannot be checked) the editor opens exactly as today.
- R4: Remembering never changes the result of an insertion: a failure while remembering leaves the insertion, its
  undo, its messages and its result as they are today, and only forgets the text.
- R5: Nothing is written to the document or to a file; the text is forgotten when Word quits.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

Core (`CorrectEqn.Core`, namespace `CorrectEqn.Core.Latex`), one addition:

```csharp
public sealed class LatexMacros
{
    // True when both define the same commands the same way: the same set of names, and for each name the same
    // number of arguments, the same body token by token (token text, ordinal), the same default argument (both none,
    // or the same tokens), and the same approximation (both none, or equal). Comparing names alone is not enough.
    // Comments, spacing between definitions and their order do not matter.
    public bool DefinesSameAs(LatexMacros other);   // ArgumentNullException for null
}
```

Add-in (internal), new file `CorrectEqn/Editor/LastEditorInsertion.cs`:

```csharp
// The text of the last equation inserted from the LaTeX editor, held in memory for the Word session.
internal static class LastEditorInsertion
{
    // Remembers text for the equation the insertion made. Never throws: on any failure it forgets and logs.
    // It finds the equation itself (InsertionState.InsertedEquation) inside its own try, so no Word call is made to
    // compute its arguments.
    internal static void Remember(InsertionState insertion, string text, EditorConditions conditions, EquationReading reading);
    // Never throws.
    internal static void Forget();
    // True, with the remembered text, when every condition of 3.2 holds for this equation. Never throws.
    internal static bool TryRestore(Word.OMath equation, EditorConditions conditions, out string text);
    // Forgets when the held range belongs to this document. Never throws.
    internal static void DocumentClosing(Word.Document document);
}
```

Changed signatures (internal):

- `LatexEditorCommand.ReadEquation(Word.OMath equation, EditorConditions conditions, out string? initialText, out bool restored)`.
- `EditorWindow` gets a constructor `(Word.Application application, EditorAppearance appearance, EditorConditions conditions, string? initialText, bool restored)`;
  the existing four-parameter constructor stays and passes `false`.

### 3.2 Behavioral contract

**What is remembered** (`Remember`):

- After `LatexSelectionConverter.ConvertOrPaste` has inserted an equation for `LatexOrigin.Editor` (inserting or
  replacing) and ended the undo record (`insertion.EndRecord`), and before it returns true, the add-in remembers:
  - the editor's text exactly as passed to `InsertFromEditor` (`text`);
  - the inserted equation's `OMath.Range` (a `Word.Range` held in memory; the equation is the last `OMath` of the
    inserted range, the one `InsertionState.PlaceCaretAfterEquation` chooses);
  - the equation's `m:oMath` element read from that range's `WordOpenXML`, as a string
    (`XElement.ToString(SaveOptions.DisableFormatting)`);
  - the session's macros (`conditions.Macros`) and the mode the text was read in (`reading.Input.Mode`).
- It replaces whatever was remembered before.
- Remembering runs after the record has ended, so its read is not part of the insertion's undo (one Ctrl+Z still
  undoes the insertion: docs/WORD-BEHAVIOR.md, "Following an inserted equation with a held Range").
- **Nothing added for this feature can change an insertion's result** (R4). The only code added to the insertion
  path is one call of `Remember` after an editor equation and one call of `Forget` after an editor reference or logo,
  each after `EndRecord` and right before `return true`. Their arguments are objects the insertion already holds
  (`insertion`, the text, `conditions`, `reading`); computing them makes no Word call and cannot throw. Every Word
  call the feature makes, including finding the inserted equation (`InsertionState.InsertedEquation`, which reads
  `OMaths`), reading its range and `WordOpenXML`, and `reading.Input.Mode`, happens inside `Remember`'s own
  `try`/`catch`, which catches every exception, forgets, writes the exception to the debug log and shows no message.
  `Forget` likewise catches everything (including a failing `ReleaseComObject`). `ConvertOrPaste` therefore returns
  true, shows the same messages and leaves the same undo as today; no exception from the feature can reach its
  `catch` blocks, `ReportInsertionFailure` or `CloseRecord`.
- When the editor inserts a reference or a TeX logo successfully, the remembered text is forgotten (`Forget`).
- A failed or refused insertion, a closed editor, Paste LaTeX and conversion of a selection leave the remembered text
  as it is.

**Restoring never bypasses an existing check.** `ReadEquation` runs every check it runs today, in today's order and
with today's refusals: several equations in the paragraph, tracked revisions, a comment that would be cut, and
`OmmlLatexWriter.Write` with its not-writable and macro refusals. Only when all of them pass (the editor would open
today) is `TryRestore` called; its result can only replace the written-back text, never turn a refusal into an
opening. The insertion from a restored editor goes through `InsertFromEditor` with all its checks, as any replacement.

**When it is restored** (`TryRestore`). All of these must hold:

1. Something is remembered.
2. The equation is the remembered one: `rememberedRange.IsEqual(equation.Range)` is true. `IsEqual` tells stories,
   text boxes, notes and documents apart; an equation that was edited inside, undone and redone, or cut and pasted is
   not equal (docs/WORD-BEHAVIOR.md).
3. The equation is unchanged: the `m:oMath` of `equation.Range.WordOpenXML`, as a string the same way, is ordinally
   equal to the remembered one. (A renumbered equation differs in its number field, and an equation whose label was
   renamed differs in its label bookmark's name, which is inside the `m:oMath`; neither is restored.)
4. The macros are the same: `conditions.Macros.DefinesSameAs(remembered macros)`.
5. The mode is the same: `EquationSource.Read(text, () => conditions.CoversWholeParagraphs, conditions.Macros)`
   gives `Equation` or `Approximable` with `Input.Mode` equal to the remembered mode. (Explicit delimiters keep the
   mode; a text without them changes mode when the equation's paragraph coverage changed.)

- When any check fails, or reading the range throws (a `COMException` when its document was closed, or any other
  exception), `TryRestore` returns false and writes the reason to the debug log; the remembered text is kept (it may
  still apply to its equation later), except that it is forgotten when the remembered range is no longer usable.
- When it returns true, `ReadEquation` returns no refusal, `initialText` is the remembered text and `restored` is
  true. Otherwise `ReadEquation` behaves exactly as today with `restored` false.
- The editor opened with `restored` true shows, in the status line under the text, 「この数式を挿入したときの入力を表示しています。」 /
  "Showing the text this equation was inserted from." in the same way as the `editor.json` notice: set when the window
  opens, cleared on the first change of the text. **It never hides an error:** the live check's error or approximation
  message replaces it whenever the check finds one (also for the text as opened), and once replaced it is not shown
  again. When the `editor.json` notice is also present, only the `editor.json` notice is shown.
- Everything else in the editor (title 「数式の編集」, the replace button, the close confirmation compared with the
  initial text, the live check) is as for an equation opened today.
- Thread safety: used only on Word's UI thread.
- **Lifetime of the held range.** `Remember` holds its own `Duplicate` of the equation's range and nothing else from
  Word (no `OMath`, `Document` or other COM object; the rest is strings and the `LatexMacros`). The held range is
  released (`Marshal.ReleaseComObject` on that duplicate) whenever it is replaced or forgotten, and it is forgotten:
  - when its document is closing: the add-in handles `Application.DocumentBeforeClose` (subscribed in
    `ThisAddIn_Startup`, unsubscribed in `ThisAddIn_Shutdown`) and forgets when the closing document is the held range's
    document. Even if the close is then cancelled, the text stays forgotten;
  - when any use of the held range throws (its document already gone);
  - when the add-in shuts down.
  Nothing else keeps a reference to a closed document because of this feature.

### 3.3 Structure

- Core: `LatexMacros.DefinesSameAs` in `CorrectEqn.Core/Latex/LatexMacros.cs`.
- Add-in: `CorrectEqn/Editor/LastEditorInsertion.cs` (new; the project file lists it on one line, no final newline);
  calls in `LatexSelectionConverter.ConvertOrPaste` (remember after an editor equation, forget after an editor
  reference or logo), `LatexEditorCommand.ReadEquation` and `Show` (pass `restored` to the window), `EditorWindow`
  (the notice). String in `CorrectEqn/UI/UiStrings.cs` (`EditorRestoredNotice`, Japanese and English as in 3.2).
- `InsertionState` exposes the equation `PlaceCaretAfterEquation` chooses (the last `OMath` of the inserted range)
  without moving the caret, for `Remember`.
- Test automation: under `#if TEST_AUTOMATION` only, `LastEditorInsertion` has an internal static switch that makes
  the next `Remember` throw inside its own `try` (for E12), and an internal read-only property that tells whether a
  range is held (for E20). Release builds without `EnableTestAutomation` have no such
  switch.
- docs/USAGE.md, section "Editing an existing equation": after the paragraph that ends "…then add the comment
  again.", a new paragraph: "Within the same Word session, opening the editor on the equation you inserted last from it
  shows the text as you wrote it, spaces and line breaks included, but only when the add-in can be sure the text
  belongs to that equation: the equation itself, the macro file and the equation's place (inline or on its own
  line) must not have changed since, and the equation must not have been moved, undone and redone, or renumbered.
  Otherwise, and after Word is restarted, the editor shows the equation written back as LaTeX, as for any other
  equation."
- docs/USAGE.ja.md, section 「既存の数式の編集」: after the paragraph that ends 「…数式の編集後にコメントを付け直してください。」,
  「同じ Word セッションの中で、エディタで最後に挿入した数式をエディタで開くと、入力したとおりの LaTeX（空白や
  改行を含む）が表示されます。ただし、その入力がその数式のものだと確かめられる場合に限ります。数式そのもの、
  マクロ定義ファイル、数式の置き方（文中か別行か）が挿入後に変わっておらず、数式の移動、元に戻してからのやり直し、
  番号の振り直しもしていないことが条件です。それ以外の場合や Word を起動し直した後は、ほかの数式と同じく、数式を
  LaTeX に戻したものが表示されます。」
- Limitations bullet "Original LaTeX" (USAGE.md) gets, after "…may differ from what you typed: macros are expanded
  and the spelling is normalized.", the sentence "Only the equation inserted last from the editor, in the same Word
  session and when it can be restored, reopens with the text as typed (see above)."; USAGE.ja.md 「元の LaTeX」 gets, after 「…同じになるとは限りません。」,
  「同じ Word セッションの中でエディタで最後に挿入した数式だけは、復元できる場合に限り、入力したとおりに開きます（上記）。」
- docs/DEVELOPMENT.md: a Project layout row for `CorrectEqn/Editor/LastEditorInsertion.cs` ("The text of the last
  equation inserted from the LaTeX editor and the checks that restore it"); a row for the new Word check of 7; the
  check's command line in the Word checks list. Design rules: add a bullet: "The text of the last equation inserted from the
  LaTeX editor is held only in memory, with the equation's `Range`; it is offered only when `Range.IsEqual`, the
  equation's `m:oMath`, the macros and the mode all match, and remembering it never fails an insertion."
- No README change.

## 4. Constraints

- Compatibility: no change to existing public Core members; `CorrectEqn.Core` stays net472, BCL only. The add-in
  stays .NET 4.7.2.
- Dependencies: none added.
- Do not modify: `ThisAddIn.Designer.*`, `Properties/*`, signing settings, `.githooks/`, `.claude/settings.json`.
  `CorrectEqn.csproj` items stay one per line, no final newline.
- Conventions: `.editorconfig`, analyzers with `-warnaserror`; namespace matches folder; code and comments in English;
  user strings only in `UiStrings`.
- Design rules (docs/DEVELOPMENT.md) for this task:
  - The add-in writes nothing to the document beyond what it does today.
  - A LaTeX editor session reads its conditions once (`EditorConditions`); `TryRestore` uses the session's conditions
    and never reads `macros.tex` or the coverage itself.
  - Positions and ranges come from the equation's own story; comparisons of equations use `Range.IsEqual`, never
    offsets or story type alone.
  - `CorrectEqn.Core` must not reference Office.
- Existing checks whose code changes (expected values unchanged):
  - `tools/word-checks/Test-EditorReadBack.ps1` and `Test-EditorComments.ps1` call `ReadEquation` by reflection with
    three arguments: they pass the new `out` argument, and call `LastEditorInsertion.Forget` (by reflection) before
    every `ReadEquation`, since they insert through `InsertFromEditor` and test the written-back LaTeX.
  - Any other Word check that calls `ReadEquation` gets the same change (Codex greps for it).
  - `tools/checks/Test-EditorWindow.ps1` keeps using the four-parameter constructor.
  Every other test and check passes unchanged.

## 5. Non-goals

- Remembering more than one text, keeping texts across Word sessions, or storing them in the document.
- Restoring for equations made by Paste LaTeX or by converting a selection.
- Following an equation after undo and redo, cut and paste, or renumbering; restoring when `Range.IsEqual` or the
  `m:oMath` comparison fails for any reason.
- A way in the editor to switch between the remembered and the written-back text.
- Any change to `OmmlLatexWriter`, the conversion, or the editor's refusals.

## 6. Implementation freedom

- How `DefinesSameAs` compares tokens and approximations (within 3.1).
- How `InsertionState` exposes the equation; where in `ConvertOrPaste` the calls sit (within 3.2).
- The debug log wording.
- The name and shape of the test automation switch.

## 7. Acceptance criteria

Core tests (xUnit, `CorrectEqn.Core.Tests`):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | `Parse("\\newcommand{\\vect}[1]{\\mathbf{#1}}")` and `Parse("% c\n\\newcommand{\\vect}[1]{\\mathbf{#1}}\n")` | `DefinesSameAs` true both ways | R2 | Automated |
| C2 | Same name `\vect` in both, differing only in: the body (`\mathbf{#1}` vs `\boldsymbol{#1}`); the number of arguments (one vs two, same body text); the default argument (`[a]` vs `[b]`, and `[a]` vs none); and a set with one extra definition | false for each pair, both ways | R3 | Automated |
| C3 | `LatexMacros.Empty` vs `Parse("")` vs `Parse("% only a comment")` | true for every pair | R2 | Automated |
| C4 | `DefinesSameAs(null)` | `ArgumentNullException` | 3.1 | Automated |

Word check `tools/word-checks/Test-EditorRestore.ps1` (new; hidden Word through the harness, test automation build).
Each case starts from a new document. "Insert T" means `InsertFromEditor(application, T, replacing, conditions)` with
conditions `(CoversWholeParagraphs, macros)` as given (default: false, `LatexMacros.Empty`; display cases true), at the
caret described. "Open E" means `ReadEquation(E, conditions', out text, out restored)` with conditions' built as
`LatexEditorCommand.Show` builds them for E: E's range selected, `CoversWholeParagraphs` of that range, and the macros
given (default `LatexMacros.Empty`). "Restored" means: no refusal, `restored` true, `text` ordinally equal to T.
"Written back" means: no refusal, `restored` false, and `text` equal to `OmmlLatexWriter.Write` of E's `m:oMath` with
conditions' default mode and macros (today's result). Every case also checks that the insertion returned true with no
message, except where the row gives another result (E17's refused insertion). The source text `S` is `x_i  +\n  \frac12` (two spaces, a line feed, two spaces) unless stated.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| E1 | Main text `ab cd`, caret at 2; insert S; open the equation | Restored | R1, R2 | Automated |
| E2 | As E1, then `InsertBefore("zz")` at 0, then type `qq` at 0 through `Selection`, then delete 2 characters at 0 (`Range.Text = ""`); open the equation | Restored | R2 | Automated |
| E3 | As E1, then type `k` inside the equation (caret at its start + 1, `Selection.TypeText`); open the equation | Written back | R3 | Automated |
| E4 | As E1, then `Undo(1)`, then `Redo(1)`; open the equation | after the Undo the main text is `ab cd`; then Written back | R3 | Automated |
| E5 | As E1, then cut the equation and paste it at the end of the paragraph; open it | Written back | R3 | Automated |
| E6 | Two text boxes anchored in the first paragraph, both `ab cd`. Paste S (`Invoke-Paste`, Paste LaTeX, which does not touch what is remembered) at offset 2 of box B; then insert S at offset 2 of box A. Check that both equations have the same story type, start and end, and the same `m:oMath`. Open B's equation; open A's | B: Written back; A: Restored | R2, R3 | Automated |
| E7 | Footnotes 1 and 2 hold `ab cd`. Paste S at offset 2 of footnote 2; insert S at offset 2 of footnote 1. Check that both have the same `m:oMath` (their offsets differ: notes share one story). Open footnote 2's equation; open footnote 1's | footnote 2: Written back; footnote 1: Restored | R2, R3 | Automated |
| E8 | Main text and primary header hold `ab cd`. Paste S at 2 in the main text; insert S at 2 in the header. Check that both equations have the same start and end and the same `m:oMath`. Open the main text's equation; open the header's | main: Written back; header: Restored | R2, R3 | Automated |
| E9 | Documents A and B hold `ab cd`. Paste S at 2 in B; insert S at 2 in A. Check that both have the same start, end and `m:oMath`. Open B's equation; open A's | B: Written back; A: Restored | R2, R3 | Automated |
| E10 | As E1; open the equation with macros `Parse("\\newcommand{\\vect}[1]{\\mathbf{#1}}")` | Written back | R3 | Automated |
| E11 | Main text `ab cd`, caret at 2; insert `\vect x  +y` with macros `Parse("\\newcommand{\\vect}[1]{\\mathbf{#1}}")`; open the equation with macros `Parse("% c\n\\newcommand{\\vect}[1]{\\mathbf{#1}}")` | Restored | R2 | Automated |
| E12 | The test switch set so that the next `Remember` throws; main text `ab cd`, caret at 2; insert S; open the equation; then `Undo(1)` | the insertion returns true with no message and the equation is present; opening it: Written back; after one Undo the main text is `ab cd` | R4 | Automated |
| E13 | Main text `ab cd`, caret at 2; insert `x` (no delimiters); set the text before and after the equation in its paragraph to `""` (`Range.Text`); open it | Written back (its default mode is now Display) | R3 | Automated |
| E14 | As E13 but insert `$x  $` | Restored (explicit delimiters keep the mode) | R2 | Automated |
| E15 | Paragraphs `before`, (empty), `after`; caret in the empty paragraph, conditions covering whole paragraphs; insert `\begin{equation}x \label{eq:b}\end{equation}`; open it. Then add an empty first paragraph and, with the caret there, paste (`Invoke-Paste`) `\begin{equation}a\label{eq:a}\end{equation}`; open the `eq:b` equation (now number 2) | first: Restored; after the paste: Written back | R2, R3 | Automated |
| E16 | As E1; open the equation (Restored); with it selected, insert `y_j ` with `replacing` true; open the new equation | Restored with the text `y_j ` | R1, R2 | Automated |
| E17 | As E1; with the caret at the end of the main text's paragraph, insert `\ref{eq:none}` | the insertion returns false with the message "CorrectEqn: Label not found: eq:none" (UI in English); then opening the S equation: Restored | R1 | Automated |
| E18 | Paragraphs (empty), `ab cd`. Paste `\begin{equation}a\label{eq:a}\end{equation}` into the empty paragraph; insert S at offset 2 of `ab cd`; then, caret at the end of that paragraph, insert `\eqref{eq:a}` from the editor; open S's equation | the reference insertion returns true; then Written back (a reference insertion forgets) | R1 | Automated |
| E20 | Document A `ab cd`, insert S at 2; call `LastEditorInsertion.DocumentClosing(B)` for another open document B, read the held-range property; then `DocumentClosing(A)`, read it again; close A | held after B; nothing held after A. (The harness runs the add-in's code in PowerShell, where `ThisAddIn` does not run: the handler is called directly; the subscription is checked by E22) | 3.2 | Automated |
| E21 | `ReadEquation` and `LastEditorInsertion` read | `TryRestore` is called only after every check of today's `ReadEquation` has passed, including `OmmlLatexWriter.Write`; a refusal is returned before it, unchanged | 3.2 | Review |
| E22 | `ThisAddIn.cs` read | `Application.DocumentBeforeClose` is subscribed in `ThisAddIn_Startup` to a handler that calls `LastEditorInsertion.DocumentClosing(document)` and is unsubscribed in `ThisAddIn_Shutdown`, which also calls `Forget` | 3.2 | Review |
| E23 | Paragraphs `before`, (empty), `after`; caret in the empty paragraph, conditions covering whole paragraphs; insert `\begin{equation}x \label{eq:b}\end{equation}`; rename the label to `eq:c` with `EquationLabelView.RenameLabel` (as the Labels window does); open the equation | Written back (the label's bookmark is inside the `m:oMath`, whose name changes: `probes/result-label-rename.txt`) | R3 | Automated |
| E19 | Document A `ab cd`, insert S at 2; close A. Document B `ab cd`, paste S at 2; open B's equation | Written back, no exception | R3 | Automated |

The editor window (added to `tools/checks/Test-EditorWindow.ps1` after its existing W1–W27, hidden window, no Word;
the five-parameter constructor with the initial text and `restored` given):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| W28 | initial text `x_i  + y`, restored true, no `editor.json` notice. Read the status line at once; then wait until the live check of the opened text has run (setting the initial text raises `TextChanged`, which schedules the check about 300 ms later; wait as the existing rows do with `Pump`, 1.5 s) and read it again; then type one character (`input.SelectedText = "z"` at the end) and wait again | text box `x_i  + y`; status "Showing the text this equation was inserted from." at once **and still after the opened text's check has run**; empty after the typed character's check | R2, 3.2 | Automated |
| W29 | initial text `x`, restored false; wait for the opened text's check | status line empty before and after | R3 | Automated |
| W30 | initial text `x`, restored true, `editor.json` settings with an ignored item (as W7); read at once and after the opened text's check | the `editor.json` notice only, both times | 3.2 | Automated |
| W31 | initial text `x_i  + y`, restored true; then `SetAndWait("x^", …)` as the existing error rows | status shows the error for `x^` (the same text as W5's), not the restore notice | 3.2 | Automated |

Manual check in Word (common start: close Word; start Word with a new blank document; the add-in's UI in Japanese).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | In the document type `ab`. Press **挿入 → LaTeX → LaTeX エディタ**. In the editor's text box type `x_i` then two spaces then `+y`. Press Ctrl+Enter. Click inside the inserted equation. Press **挿入 → LaTeX → LaTeX エディタ**. | The editor's text box shows `x_i  +y` (two spaces before `+`), and the line under it shows 「この数式を挿入したときの入力を表示しています。」. Press Esc: the editor closes without asking. | R2 | Manual |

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

Word checks (Claude, Word closed, after the human's go-ahead): test automation build, `-Expect Present`, the new
`Test-EditorRestore.ps1` and every Word check of docs/DEVELOPMENT.md, then `Test-ReadingLayoutDefault.ps1`, a normal
build and `-Expect Absent`.

Where the expected values come from: every E row (E1–E20) was run against a prototype of 3.1–3.3 (`probes/prototype.diff`,
reverted; `probes/prototype-rows.ps1`, `result-prototype-rows.txt`) on the test automation build of a79ef10 plus the
prototype, and gave the result written here, including the preconditions: Paste LaTeX gives the same `m:oMath` as the
editor for S, in the same text box offsets (2-15), header and main text offsets (2-15) and documents; the two
footnotes' equations have the same `m:oMath` at different offsets (4-17, 25-38: notes share one story); the E17
message; E13 opens with coverage true and is written back as `x`; E15 after renumbering is written back. With the
prototype, the existing Core tests (4533), `Test-EditorWindow.ps1` (27) and `Test-EditorTextBox.ps1` (107) passed.
The underlying Word behaviour (IsEqual, m:oMath stability, coverage) is in docs/WORD-BEHAVIOR.md, "Following an
inserted equation with a held Range".

## 9. Open questions

- (none)
