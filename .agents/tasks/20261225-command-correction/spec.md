# Offer to correct a misspelled command or environment name

- Status: Approved
- Task ID: 20261225-command-correction
- Branch: agents/command-correction

---

## 1. Objective

Since 20261225-command-suggestions, an unsupported command or environment one edit away from a known name gets
suggestions in the error message. When the fix is unambiguous and makes the whole input convert, the person should be
able to apply it in one step: "This cannot be converted as written, but it can after correcting this name: \alhpa →
\alpha. Correct it and convert?" — as the approximation offer does for approximable input. The rules are deliberately
much stricter than the suggestions: the correction is offered only when it is certain to touch nothing but the
misspelled name at places the converter reads it as that name, and it applies only when the person explicitly says
Yes; No is the default answer.

## 2. Requirements

- R1: A correction is offered only under every condition of 3.2 (one suggestion; only places the converter reads as
  the name; environments replaced in pairs; nothing in comments; the corrected text converts strictly, in the same
  mode). Otherwise the behaviour is today's (the error with its suggestions).
- R2: The corrected text equals the original text with exactly the replaced names changed; every other character is
  kept.
- R3: Conversion, paste and insertion from the editor ask before correcting; No is the default button; Yes inserts the
  equation of the corrected text; No (or closing the box) shows today's error and changes nothing.
- R4: Everything else is unchanged: which texts convert, are approximated or refused, every other message, undo
  (one conversion is one undo step), and the error kind, position and source of a reading.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core;

// A correction of one misspelled command or environment name, offered for an Error reading (spec 20261225-command-correction).
public sealed class EquationCorrection
{
    public string Original { get; }            // @"\alhpa" or "matrx"
    public string Replacement { get; }         // @"\alpha" or "matrix"
    public IReadOnlyList<int> Positions { get; } // ascending starts, in the original text, of the replaced names'
                                                 // letters (after the backslash, or after "\begin{" / "\end{")
    public string Text { get; }                // the corrected text
    public EquationReading Reading { get; }    // the reading of Text; its Kind is Equation
}
```

`EquationReading` gains `public EquationCorrection? Correction { get; }`: null unless offered; computed on first read
and kept (like `Suggestions`).

### 3.2 Behavioral contract

Let `text` be the text given to `EquationSource.Read`, `covers` the value its `coversWholeParagraphs` returned (the
correction reuses it; it is not called again), `macros` the macros. A correction exists only if every step succeeds;
any failed step means `Correction` is null.

1. The reading's `Kind` is `Error`, its error is `UnsupportedCommand` or `UnsupportedEnvironment`, and
   `Suggestions.Count == 1`. `N` is the misspelled name (without backslash), `S` the suggestion's name.
2. **Places read as the name.** Starting from `t = text`, repeat at most 20 times while the reading of `t` (same
   `covers`, same `macros`) is not `Equation`:
   - its error has the same kind and the same `Detail` as the first one, else stop (fail);
   - at its `ErrorPosition` in `t` the text is exactly `\N` not followed by a letter (command), or exactly `\begin{N}`
     (environment; no spaces or other spelling), else fail;
   - replace those letters `N` by `S` and record the place.
   Only places the converter reports are replaced, so a name in a comment, in `\text{…}`, `\label{…}`,
   `\operatorname{…}` or coming from a macro's expansion is never replaced (the last fails the exact-text test).
   At most 20 places are replaced this way: 20 identical misspellings are corrected; with 21, the reading after the
   20th replacement is still an error and there is no correction.
3. **Environment ends.** For an environment, before step 2, every `\end{N}` in `text` outside comments is replaced
   (`\end` read as a control sequence, `{N}` right after it). A comment runs from an unescaped `%` to the end of the
   line, and a control sequence is `\` followed by letters or by one other character, as in `LatexLexer`. After step 2
   each replaced end must:
   - pair, by nesting of all `\begin{…}` / `\end{…}` outside comments in the corrected text (which must nest
     consistently), with a `\begin` replaced in step 2; and
   - be needed because of its name: restoring only that end's old name `N` gives a reading of `Kind == Error` whose
    error is `UnbalancedGroup` at `ErrorPosition` equal to the index just after that `\end{N}`'s closing brace in the
    restored text. This is the converter's environment-name mismatch (`LatexParser.Environments.cs`: `RawGroup(@"\end")
    != name` throws `UnbalancedGroup` at the index after the group); probe 2026-12-25: `\begin{matrix}a\end{matrx}` →
    26, inner end of `\begin{matrix}\begin{matrix}a\end{matrx}\end{matrix} + 1` → 40, outer end of
    `\begin{matrix}\begin{matrix}a\end{matrix}\end{matrx} + 1` → 52, `$\begin{matrix}a\end{matrx}$ ` → 27.
  At most 20 ends are replaced; with more, no correction.
   A replaced `\begin` may pair with an end that already read `\end{S}`.
   **Lengths.** For a command, `Original` and `Replacement` keep their backslash, but the replaced span at each
   position is the name's letters only: its length is `Original.Length - 1`, and the inserted text is
   `Replacement.Substring(1)`. For an environment, the span is the name: length `Original.Length`, inserted
   `Replacement`. `Positions` point at the first letter of the name in each case.
4. **The result.** The reading of the corrected text has `Kind == Equation` (strict; no approximation) and the same
   `Input.Mode` as the first reading's input. `Text` is `text` with exactly the recorded places' letters `N` replaced by
   `S`; every other character is kept (R2). `Positions` are the recorded places in `text` coordinates.

Examples (prototype, 2026-12-25, main build 694a7ad):

| Text | Correction |
|---|---|
| `\alhpa` | `\alhpa` → `\alpha`, 1 place, `\alpha` |
| `\alhpa + \alhpa^2 % \alhpa` | 2 places, `\alpha + \alpha^2 % \alhpa` (comment kept) |
| `\text{\alhpa} + \alhpa` | 1 place, `\text{\alhpa} + \alpha` |
| `\begin{matrx}a\end{matrx} % \end{matrx}` | 2 places, `\begin{matrix}a\end{matrix} % \end{matrx}` |
| `\begin{matrx}\begin{matrx}a\end{matrx}\end{matrx}` | 4 places |
| `\begin{matrx}a\end{matrix}` | 1 place |
| `$\alhpa$`; `$$\alhpa$$` (covers) | 1 place each; mode kept |
| `\sinn x` (two suggestions); `\alhpa + \bteta`; `\alhpa \shortmid` (corrected text is approximable); `\begin {matrx}a\end{matrx}`; `\text{\end{matrx}} \begin{matrx}a\end{matrx}` (the environments do not nest outside comments: the `\end` inside `\text` has no `\begin`); `\begin{matrx}a\end{matrx} + \begin{matrix}b\end{matrx}` (an end pairs with an unchanged begin); `\foo` with `\newcommand\foo{\alhpa}` | none |

**Asking (add-in).**
- Conversion and paste (`LatexSelectionConverter.GetEquationParagraph`): when the paragraph is null and
  `reading.Kind == Error` and `reading.Correction` is not null, ask the correction question. Yes: the paragraph is
  `Correction.Reading.Paragraph` and the conversion goes on with the corrected reading in place of the original one
  (its input body is the context for later error reports; display checks, labels and numbers use the corrected
  paragraph). No: today's error report (`ReportConversionError` with the suggestions).
- The question is a Yes/No message box with **No as the default button** (`MessageBoxDefaultButton.Button2`) and the
  question icon: `Messages.Ask` gains this default for this question (a new method or parameter; the approximation
  question keeps its current default). Text:
  `CorrectionIntro` + "\n\n" + (`CorrectionOne` with Original, Replacement when 1 place, else `CorrectionMany` with
  Original, Replacement, count) + "\n" + `CorrectionNote` + "\n" + `CorrectionQuestion`.

  | Key | Japanese | English |
  |---|---|---|
  | `CorrectionIntro` | `このままでは変換できませんが、次の名前を直すと変換できます。` | `This cannot be converted as written, but it can after correcting this name:` |
  | `CorrectionOne` | `{0} → {1}` | `{0} → {1}` |
  | `CorrectionMany` | `{0} → {1}（{2} か所）` | `{0} → {1} ({2} places)` |
  | `CorrectionNote` | `ほかの部分は変更しません。` | `Nothing else is changed.` |
  | `CorrectionQuestion` | `直して変換しますか？` | `Correct it and convert?` |
  | `EditorCorrectionAt` | `{0} 行 {1} 文字目: {2}（挿入時に修正を提案します）` | `Line {0}, character {1}: {2} (a correction is offered when inserting)` |

- Editor: the status line of an Error reading with a correction uses `EditorCorrectionAt` (the message `{2}` is
  today's, with suggestions). Insertion (Ctrl+Enter / the Insert button) asks the same question; Yes inserts the
  corrected equation and `LastEditorInsertion.Remember` gets the corrected text and the corrected reading; No shows
  today's error. The editor's text box is not changed either way.
- Debug log (Debug builds): `ReadEquation: correction offered <Original> -> <Replacement> (<count>), accepted <bool>`.
- Undo: one conversion is one undo step, as today (the correction happens before insertion; the document receives
  only the equation).

**Performance.** `Correction` is computed only when read, after `Suggestions`; it re-reads the text at most 20 + (ends)
+ 1 times. The editor reads it on its background check (as `Suggestions`).

### 3.3 Structure

- New `CorrectEqn.Core/EquationCorrection.cs` (type and the rule of 3.2, internal static factory); `EquationSource.cs`
  (`Correction`, `covers` kept in the reading).
- Add-in: `LatexSelectionConverter.cs`, `LatexErrorText.cs` (the question), `UI/Messages.cs` (No default),
  `UI/UiStrings.cs`, `Editor/EditorWindow.cs` (status), `Editor/LastEditorInsertion.cs` only if needed to pass the
  corrected reading.
- `tools/harness/ConversionHarness.ps1`: the dialog watcher (a) records, for each Yes/No box, which button is the
  default (readable by the checks; today's message lines unchanged), and (b) can be told to answer Yes to the next
  Yes/No box (default: No, as today).
- Documentation: `docs/USAGE.md` / `docs/USAGE.ja.md`, after the suggestions paragraph added by
  20261225-command-suggestions:
  - en: "When exactly one such name fits and correcting it at every place the name is read (not in comments, not
    inside `\text`) makes the whole input convert, CorrectEqn asks whether to correct it and convert. The default
    answer is No; nothing else in the input is changed."
  - ja: 「候補が 1 つだけで、その名前として読まれる箇所（コメントや `\text` の中を除く）をすべて直すと全体が変換できる場合は、
    直して変換するかを確認します。既定の答えは「いいえ」で、ほかの部分は変更しません。」
  `docs/DEVELOPMENT.md`, Core file table, after the `LatexSuggestions.cs` row: `CorrectEqn.Core/EquationCorrection.cs` |
  "Offers a correction of one misspelled name when it is certain (places the converter reads, paired environments,
  strict conversion)".

## 4. Constraints

- Compatibility: Core net472 BCL only; `EquationReading` gains a member; new public type `EquationCorrection`.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; UiStrings in both languages.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge in Core; no list of supported names (the suggestions' probing
  is reused); Word checks through the harness.
- Existing tests whose expectations change:
  - Test-PasteLatex A38 (`$\alhpa$`): the correction question (answered No) now comes before the error:
    `CorrectEqn: This cannot be converted as written, but it can after correcting this name: /  / \alhpa → \alpha / Nothing else is changed. / Correct it and convert? [answered No]`
    then today's A38 error line.
  - Test-EditorWindow W2 (`a\n\alpah b`, prototype: corrected) and W35 (`\begin{matrx}a\end{matrx}`, corrected):
    status `Line 2, character 1: Unsupported command: \alpah (did you mean \alpha?) (a correction is offered when inserting)`
    and `Line 1, character 1: Unsupported environment: matrx (did you mean matrix?) (a correction is offered when inserting)`.
  - Unchanged: W36 (`\foo`), A14, A15, StoryConversions, TrackedRevisions, TexLogo.

## 5. Non-goals

- Correcting without asking; choosing among several suggestions; correcting two different names; correcting an
  `\end` whose `\begin` is right.
- Approximation after correction (a corrected text that only converts approximately gets no offer).
- Changing the editor's text, the find panel, the macro file.

## 6. Implementation freedom

- How the scans and pairing are written; private helpers; test file names; the harness API shape within 3.3.

## 7. Acceptance criteria

Core (xUnit). `Read(text)` is `EquationSource.Read(text, () => false, LatexMacros.Empty)` unless stated.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| K1 | each offering row of the 3.2 table | `Correction` not null; `Original`, `Replacement`, `Positions.Count`, `Text` as in the table; `Reading.Kind == Equation`; `Reading.Input.Mode` equals the original's | R1 | Automated |
| K2 | each K1 case | `Text` equals `text` rebuilt independently in the test: at each of `Positions`, the span of the name's letters (command: `Original.Length - 1`, the backslash excluded; environment: `Original.Length`) replaced by the replacement's letters (command: `Replacement.Substring(1)`); every other character compares equal | R2 | Automated |
| K3 | each "none" row of the 3.2 table | `Correction` is null | R1 | Automated |
| K4 | `\alhpa + \alhpa^2 % \alhpa` | `Positions` = [1, 10] | R1 | Automated |
| K5 | a reading of each other kind (`x^2`, `\color{blah}{x}`, `\ref{eq:a}`, `\LaTeX`) | `Correction` is null | R4 | Automated |
| K6 | `Read` of every S1–S17 input of LatexSuggestionsTests | `Kind`, `Error`, `ErrorSource`, `ErrorPosition`, `Suggestions` unchanged (existing tests pass) | R4 | Automated |
| K8 | `\alhpa` joined by ` + ` 20 times; the same 21 times | 20 times: `Correction` with 20 positions, `Text` is `\alpha` joined by ` + ` 20 times; 21 times: null | 3.2 step 2 | Automated |
| K9 | `\begin{matrx}a\end{matrx} + \begin{matrix}b\end{matrx}`; `\begin{matrx}\begin{matrx}a\end{matrx}\end{matrx}` | null (an end pairs with an unchanged begin); a correction with 4 positions | 3.2 step 3 | Automated |
| K7 | `\alhpa`, with a `coversWholeParagraphs` that counts its calls | called once (the correction reuses the value) | 3.2 | Automated |

Add-in and Word:

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A38 | (existing, changed) paste `$\alhpa$`, answer No | messages as in 4 (question, then error); document unchanged; the question's default button is No | R3 | Automated (Word) |
| A39 | at `ab |cd`, paste `$\alhpa$`, answer Yes | no error message; the document holds the same equation as A1-style paste of `$\alpha$` at the same place (same OMML text), one undo restores `ab cd` | R3, R4 | Automated (Word) |
| A40 | convert the selected text `$\begin{matrx}a\end{matrx}$` (paragraph alone), answer Yes | one equation whose text equals that of converting `$\begin{matrix}a\end{matrix}$` | R3 | Automated (Word) |
| A41 | paste `$\alhpa + \bteta$` | no question; today's error with suggestions (`\alpha`) | R1 | Automated (Word) |
| E24 | Test-EditorRestore (new case E24; E1–E20 and E23 are taken): insert `$\alhpa$` from the editor, answer Yes; reopen the inserted equation in the editor | the editor opens with `$\alpha$` (the corrected text is remembered) | R3 | Automated (Word) |
| W2, W35 | (existing, changed) | statuses as in 4 | R3 | Automated |
| W36 | (existing) `\foo` | unchanged | R4 | Automated |
| A42 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | no differing case | R4 | Automated (validation) |
| M1, M2 | Manual, below | — | R3 | Manual |

**Manual cases.** Common start (each case): close Word; with the Office display language Japanese, start Word with a
blank document. Common end: close Word without saving.

- **M1 (default No):** type `$\alhpa$` in the document, select it with Ctrl+A, and on the Insert tab click
  「LaTeX」→「数式」. Expected: a question box reading
  `このままでは変換できませんが、次の名前を直すと変換できます。`, a blank line, `\alhpa → \alpha`,
  `ほかの部分は変更しません。`, `直して変換しますか？`, with 「いいえ」 focused as the default. Press Enter.
  Expected: the box closes, then an error box whose first line is `対応していないコマンドです: \alhpa（候補: \alpha）`;
  after OK the document still holds `$\alhpa$` and no equation.
- **M2 (Yes):** type `$\alhpa + \alhpa$` in the document, select it with Ctrl+A, and click 「LaTeX」→「数式」.
  Expected: the question shows `\alhpa → \alpha（2 か所）`. Click 「はい」. Expected: the document holds one equation
  reading α+α; pressing Ctrl+Z once brings back the text `$\alhpa + \alhpa$`.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/base/CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Word checks (Claude, with the human's go-ahead): the test automation build and every script of DEVELOPMENT.md's
Word-check list; then the normal Release build and `-Expect Absent`. M1–M2 by the human.

## 9. Open questions

- (none)
