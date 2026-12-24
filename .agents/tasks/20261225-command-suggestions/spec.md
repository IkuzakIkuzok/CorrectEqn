# Suggest close names for an unsupported command or environment

- Status: Approved
- Task ID: 20261225-command-suggestions
- Branch: agents/command-suggestions

---

## 1. Objective

An unsupported command or environment is reported only as "Unsupported command: \alhpa". When the name is a typo of a
supported one, the message should say which: "Unsupported command: \alhpa (did you mean \alpha?)". The names are found
by asking the converter itself whether each close spelling is accepted, so no second list of supported names is kept
next to the parser.

## 2. Requirements

- R1: When an equation reading fails with an unsupported command or environment whose name is a bare name of 3–20
  letters (an environment may end with `*`) and is itself unknown, the reading offers up to three known names that
  are one edit away (one character inserted, removed or replaced, or two neighbouring characters swapped).
- R2: A name is known exactly when the converter accepts it (strictly or approximately) in at least one of the probe
  contexts of 3.2, with the session's macros; there is no separate list of names.
- R3: The conversion and paste error message and the editor's status line show the suggestions; with none, every
  message is unchanged.
- R4: Nothing else changes: which texts are accepted, approximated or refused, the error kind, position and source,
  and every other message.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

`CorrectEqn.Core.EquationReading` gains:

```csharp
// Known names one edit away from the unsupported command or environment of an Error reading, best first, at most
// three; empty otherwise. A command keeps its backslash (@"\alpha"); an environment is its name ("matrix").
// Computed on first read and kept.
public IReadOnlyList<string> Suggestions { get; }
```

Internal `CorrectEqn.Core.Latex.LatexSuggestions`:

```csharp
internal static class LatexSuggestions
{
    internal static IReadOnlyList<string> For(LatexConversionException error, LatexMacros macros);
}
```

### 3.2 Behavioral contract

**When.** `EquationReading.Suggestions` is `LatexSuggestions.For(Error, macros)` (the macros passed to
`EquationSource.Read`) for a reading of kind `Error`, and empty for every other kind (an `Approximable` reading
included). `For` returns empty unless one of:
- `error.Kind == UnsupportedCommand` and `error.Detail` matches `^\\[A-Za-z]{3,20}$`; the name is the detail without
  its backslash;
- `error.Kind == UnsupportedEnvironment` and `error.Detail` matches `^[A-Za-z]{3,20}\*?$`; the name is the detail.
A detail with an option or argument (`\cfrac`'s `[`, `\\[2pt]`, `array{…}`, `name[opt]`) never matches.

**Known names (R2).** Let `m = macros.WithApproximations()`, computed once per `For` call. With `X` the name:
- a command `\X` is known unless each of these three throws a `LatexConversionException` of kind
  `UnsupportedCommand` with `Detail == @"\X"`: `OmmlConverter.ConvertApproximately` of `\X{a}{b}` in Inline mode, of
  `\X{a}{b}` in Display mode, and of `\begin{array}{c}\X{a}{b}\end{array}` in Inline mode, each with `m`;
- an environment `X` is known unless both `\begin{X}a\end{X}` in Inline and in Display mode throw a
  `LatexConversionException` of kind `UnsupportedEnvironment` with `Detail == "X"`.
Any other outcome (success, another kind, another detail) counts as known. Any other exception type from a probe
counts the name as not known (a suggestion never breaks the error report).

**Candidates.**
1. If the name itself is known, the result is empty (it was refused for another reason, e.g. an option).
2. The spellings one edit away from the name: every insertion and every replacement of one character of
   `A–Z a–z` (and `*` for an environment), every removal of one character, every swap of two neighbouring characters;
   the name itself excluded; only spellings matching `^[A-Za-z]+$` (command) or `^[A-Za-z]+\*?$` (environment) are kept.
3. The known ones, ordered by kind of edit, then by ordinal comparison of the spelling:
   0 a change of letter case only; 1 a swap of two neighbouring characters; 2 a replacement of one character;
   3 an insertion or removal. The first three are returned, commands with their backslash.

**Cost.** Probing takes about 50–170 ms per call for names up to 20 letters on the prototype (measured 2026-12-25,
Release build). To keep the editor's repeated checks of an unchanged error cheap, `For` keeps the last result keyed by
(macros instance, error kind, name) and returns it for the same key; the cache is guarded for thread safety.
`EquationReading.Suggestions` is computed only when read.

**Messages (add-in).**
- `LatexErrorText.Message(exception, origin, suggestions)` and `Describe(exception, context, origin, suggestions)`
  take an optional `IReadOnlyList<string>? suggestions` (default null). With a non-empty list and kind
  `UnsupportedCommand` / `UnsupportedEnvironment`, the message uses the new strings below with `{1}` the suggestions
  joined by `UiStrings.Current.SuggestionSeparator`; otherwise it is today's message.
- `LatexSelectionConverter` passes `reading.Suggestions` where it reports a reading's error (today's
  `ReportConversionError(reading.Error, reading.ErrorSource, origin)`); the other call (an exception during
  insertion) passes none. `EditorWindow`'s status line passes `reading.Suggestions`.
- New strings:

  | Key | Japanese | English |
  |---|---|---|
  | `UnsupportedCommandSuggestions` | `対応していないコマンドです: {0}（候補: {1}）` | `Unsupported command: {0} (did you mean {1}?)` |
  | `UnsupportedEnvironmentSuggestions` | `対応していない環境です: {0}（候補: {1}）` | `Unsupported environment: {0} (did you mean {1}?)` |
  | `SuggestionSeparator` | `、` | `, ` |

- Not changed: the approximation question, the find panel's messages, macro-file messages, the Debug log lines.

**Exceptions / null.** `For` throws `ArgumentNullException` for null arguments. `Suggestions` never returns null.

### 3.3 Structure

- New `CorrectEqn.Core/Latex/LatexSuggestions.cs`; `CorrectEqn.Core/EquationSource.cs` (`Suggestions`, the reading
  keeps the macros for it).
- `CorrectEqn/Conversion/LatexErrorText.cs`, `LatexSelectionConverter.cs`, `CorrectEqn/Editor/EditorWindow.cs`,
  `CorrectEqn/UI/UiStrings.cs`.
- Documentation:
  - `docs/USAGE.md`, "Converting LaTeX in the document", after the paragraph ending "…and the document is left
    unchanged.": a new paragraph: "When an unsupported command or environment is one character away from a supported
    name (one character added, removed or changed, or two neighbouring characters swapped), the message suggests up
    to three such names, for example `\alhpa` (did you mean `\alpha`?). Names defined in `macros.tex` count."
  - `docs/USAGE.ja.md`, 「文書中の LaTeX を変換する」, after the paragraph ending 「…文書は変更されません。」:
    「対応していないコマンドや環境の名前が、対応している名前と 1 文字違い（1 文字の追加・削除・置き換え、または隣り合う
    2 文字の入れ替え）のときは、その名前を最大 3 つまで候補としてメッセージに表示します（例: `\alhpa` に対して
    `\alpha`）。`macros.tex` で定義した名前も候補になります。」
  - `docs/DEVELOPMENT.md`, Core file table, after the `EquationSource.cs` row: `CorrectEqn.Core/Latex/LatexSuggestions.cs`
    | "Suggests known names one edit away from an unsupported command or environment, asking the converter".

## 4. Constraints

- Compatibility: Core net472, BCL only; the add-in .NET 4.7.2. `EquationReading` gains a member only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; UiStrings in both languages.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge stays in Core; the add-in only formats; no list of supported
  names is added anywhere (R2).
- Existing tests whose expectations change:
  - `tools/checks/Test-EditorWindow.ps1` W2: `@"Line 2, character 1: Unsupported command: \alpah"` becomes
    `@"Line 2, character 1: Unsupported command: \alpah (did you mean \alpha?)"` (prototype: `\alpah` → `\alpha`).
  - Unchanged, checked on the prototype: Test-PasteLatex A14 (`\foo`: no suggestion), A15 (`\shortmid`: approximable),
    Test-TexLogo line 184 (`\LaTeX` in math: no suggestion), Test-StoryConversions and Test-TrackedRevisions (prefix
    "Unsupported command" only).

## 5. Non-goals

- Names two or more edits away; names shorter than 3 or longer than 20 letters.
- Applying a suggestion (click to fix), using suggestions in completion.
- Suggestions for approximable readings, the find panel, the macro file, `\ref`/label errors.

## 6. Implementation freedom

- How the variants are generated and the cache is stored, within 3.2.
- Test file names.

## 7. Acceptance criteria

Core (xUnit). `Read(text, macros)` means `EquationSource.Read(text, () => false, macros)` with `LatexMacros.Empty` unless
stated; the result is `Suggestions` as a list.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| S1 | `\alhpa` | `[\alpha]` | R1 | Automated |
| S2 | `\fracc{a}{b}` | `[\frac]` | R1 | Automated |
| S3 | `\sinn x` | `[\sinh, \sin]` (replacement before removal) | R1, 3.2 order | Automated |
| S4 | `\Rightarow` | `[\Rightarrow]` | R1 | Automated |
| S5 | `\dfarc{a}{b}` | `[\dfrac]` (`\dfrac` is accepted only in Display mode) | R2 | Automated |
| S6 | `\begin{array}{c}a\hlien\end{array}` | `[\hline]` (accepted only in an array, approximately) | R2 | Automated |
| S7 | `\shortmdi` | `[\shortmid]` (an approximation-table name) | R2 | Automated |
| S8 | `\begin{matrx}a\end{matrx}` | `[matrix]` | R1 | Automated |
| S9 | `\begin{algin*}a\end{algin*}` | `[align*]` | R1 | Automated |
| S10 | `\asb{x}` with `LatexMacros.Parse(@"\newcommand\abs[1]{\left|#1\right|}")` | `[\abs, \aab, \ast]` (swap first) | R2, 3.2 order | Automated |
| S11 | `\asb{x}` without macros | `[\aab, \ast, \ab]` | R2 | Automated |
| S12 | `\Alpha` | `[\alpha]` | R1 | Automated |
| S13 | `\Sin` | `[\sin, \min, \in]` (case first, three at most) | 3.2 order | Automated |
| S14 | `$\alhpa$` | `[\alpha]` | R1 | Automated |
| S15 | `\pu`; `\foo`; `\alp`; `\xyzzyabcdefghijklmnopq` (21 letters) | each `[]` | R1 | Automated |
| S16 | `\cfrac[l]{a}{b}` (refused for its option) | `[]` | 3.2 step 1 | Automated |
| S17 | `x^2` (Equation); `\color{blah}{x}` (Approximable); `\LaTeX` (Logo); `$\alhpa` (MisplacedToken) | each `[]` | R1 | Automated |
| S18 | `LatexSuggestions.For(null!, Empty)`, `For(error, null!)` | `ArgumentNullException` | 3.2 | Automated |

Add-in:

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| W2 | (existing, changed) editor text `a\n\alpah b` | status `Line 2, character 1: Unsupported command: \alpah (did you mean \alpha?)` | R3 | Automated |
| W35 | editor text `\begin{matrx}a\end{matrx}` | status `Line 1, character 1: Unsupported environment: matrx (did you mean matrix?)` | R3 | Automated |
| W36 | editor text `\foo` | status `Line 1, character 1: Unsupported command: \foo` (unchanged form) | R3 | Automated |
| A38 | Test-PasteLatex: at `ab |cd`, paste `$\alhpa$` | refused with `Unsupported command: \alhpa (did you mean \alpha?) / ` + marker + `\alhpa` | R3 | Automated (Word) |
| A39 | `Compare-ConversionOutputs.ps1 -Readers`, main build as baseline, task build as candidate | no differing case | R4 | Automated (validation) |
| M1 | Manual, below | — | R3 | Manual |
| M2 | Manual, below | — | R3 | Manual |

S1–S17 values were taken from a prototype of 3.2 run through `EquationSource.Read` on the main Core build (695d4ce),
2026-12-25. The status positions are `EquationSource.LineAndColumn` of the readings' `ErrorPosition` (1:1, 2:1).

**Manual cases (Japanese messages).** Common start (each case): close Word; with the Office display language set to
Japanese, start Word with a blank document. Common end: close Word without saving.

- **M1 (conversion):** in the document type `$\alhpa$`, select it with Ctrl+A, and on the Insert tab click
  「LaTeX」→「数式」. Expected: an error message box whose first line is
  `対応していないコマンドです: \alhpa（候補: \alpha）`; after OK the document still holds `$\alhpa$` and no equation.
- **M2 (editor status line):** on the Insert tab click 「LaTeX」→「LaTeX エディタ」. In the editor's text box type
  `\sinn x` and wait one second without input. Expected: the status line at the bottom of the editor reads
  `1 行 1 文字目: 対応していないコマンドです: \sinn（候補: \sinh、\sin）`. Then press Esc and answer 「はい」 to
  close the editor without inserting.

R4 is covered by A39 (the readings' kind, error, error source and position of every test input are unchanged) and
the existing tests.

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
Word-check list (PasteLatex with A38); then the normal Release build and `-Expect Absent`. M1 by the human.

## 9. Open questions

- (none)
