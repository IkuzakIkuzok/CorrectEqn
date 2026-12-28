# Read `%` in text arguments as a character in the LaTeX editor

- Status: Draft  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261229-editor-text-comment
- Branch: agents/editor-text-comment

---

## 1. Objective

Issue #53: the converter, and since task 20261228-macro-text-comment (issue #45) macro expansion too, read `%` in a
text argument (`\text{a%b}`, `\label{…}`, the text of `\tag{…}`) as a character. The LaTeX editor's own scanners read
it as the start of a comment, so after `\text{%}` the rest of the line is coloured as a comment and has no bracket
pairs, completion, `\end` completion or indent between environment tags; a structure-mode pattern that holds such a
`%` is never found; and an environment name after it gets no correction (command names are corrected at the places
the converter reports, so `\text{%}\alhpa` is already corrected on main). Structure find also measures item extents
with the same rule, so a replacement that holds `\text{%}` in a script is skipped (`x^a`, `a` → `\text{%}`; found
while writing this spec).

Success: every editor scanner decides what is a comment by one rule, the rule macro expansion uses.

Limitations of earlier specs this task resolves:

- `20261228-macro-text-comment`, 5. Non-goals, the first item ("The editor's own scanners, which read `%` in a text
  argument as a comment: … They are left for issue #53 … Because of `HasComment`, structure find finds no pattern
  that holds a `%` (`\text{%}` in `\text{%}x` has no match on main, without macros); this stays.").

## 2. Requirements

- R1: One rule in `CorrectEqn.Core/Latex/LatexLexer.cs` decides which `%` characters of a text start a comment
  (3.2). Macro expansion (`LatexMacros`) and every scanner of 3.3 use it, and none of them keeps its own test of
  whether a `%` starts a comment.
- R2: In the scanners of 3.3, a `%` that does not start a comment by R1 is an ordinary character (3.3 says what that
  means for each scanner). A `%` that starts a comment behaves as on main.
- R3: Structure find measures item extents (`StructureReader`) with R1 on the expanded text (3.3).
- R4: Macros (3.2): syntax colours, bracket matching, brace completion, indent and completion apply R1 without macros;
  structure find (match test and replacement braces) and command correction apply it with the session's macros, as
  expansion does.
- R5: Unchanged: conversion and macro expansion (results, errors, positions), every scanner's behaviour on text with no
  `%` in a text argument, and the public API.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change. Every public signature of `LatexHighlight`, `BracketMatch`, `BraceCompletion`, `EditorIndent`,
`LatexCompletion`, `LatexFind`, `EquationSource` and `EquationCorrection` stays as on main. The new rule is internal.

### 3.2 Behavioral contract

**The comment rule (R1).** Given a text and, optionally, the macros in effect, a `%` starts a comment unless it is
part of a control sequence or lies in a text argument. The text is read from its start as `LatexLexer` reads tokens:
a backslash and what `LatexLexer.ControlSequenceEnd` gives after it are one control sequence, so the `%` of `\%` is
never a comment start, while after `\\` (a control sequence of its own) a `%` starts one (`a\%b%c`: the comment
starts at 4; `a\\%c`: at 3; A37, A38). Inside a text argument the backslash pairs of `RawGroupEnd` and `TagTextEnd`
apply, and no `%` there starts a comment (item 1). Text arguments are exactly those of task
20261228-macro-text-comment, section 3.2, "Text arguments", items 1 and 2, with its "Only the input text" rules, which expansion applies today
(`LatexMacros.TokenizeInput`):

1. The braced argument directly after `\text`, `\textrm`, `\mbox`, `\textbf`, `\textit` or `\label` (whitespace and
   comments between the command and `{` skipped as `LatexLexer.SkipTrivia` does). It ends at its matching `}` by the
   rule of `RawGroup` (`LatexLexer.RawGroupEnd`: a backslash and the next character are a pair, braces nest). For this
   rule everything in it is text, including a `\tag` or `$` (no `%` in it starts a comment; the scanners still see its
   commands and brackets, section 5).
2. The braced argument of `\tag` / `\tag*` (`LatexLexer.TagArgumentStart`), outside its math parts
   (`LatexLexer.TagTextEnd`): a `$` that is not part of a backslash pair starts a math part at any brace depth; the
   math part ends at the next `$` at the same brace depth, or where `LatexLexer.EndsTagMath` ends it. Inside a math
   part `%` starts a comment and a text command has a text argument by item 1 again.
3. Items 1 and 2 apply in every mode, to the commands as written in the text. A `%` inside a comment starts nothing,
   and a text command inside a comment opens no text argument (`%\text{a` LF `%b}`: both `%` start comments).
4. An unclosed text argument runs to the end of the text (`RawGroupEnd` / `TagTextEnd` return the limit), so no `%`
   after its `{` starts a comment (`\text{a%b` LF `%c`: no comment).
5. With macros, a command of items 1 and 2 that the macros define (for example `\renewcommand{\text}[1]{(#1)}`) is a
   macro call and opens no text argument, as in expansion (task 20261228-macro-text-comment, R7). Without macros,
   every such command opens one.

A comment runs from its `%` to the next line feed (`LatexLexer.CommentEnd`), as on main; `LatexHighlight` keeps
ending its comment span before the next CR or LF, as on main.

**Which scanner uses macros (R4).** Without macros: `LatexHighlight.Scan`, `BracketMatch.Find`, `BraceCompletion.Apply`,
`EditorIndent.Enter`, `LatexCompletion.Find` (they have no macros today, and the add-in is unchanged). With the macros
of the search (`LatexFindOptions.Macros`): structure find's match test and the brace check of a replacement
(`LatexStructure`). With the macros of the reading: command correction (`EquationCorrection`). `StructureReader`'s
extents use the rule without macros on the expanded text, where no macro call is left and text commands produced by
macros are read by the parser as text commands (R3).

**Errors.** No new exception. Argument checks and exceptions of the public methods are as on main.

**Thread safety and lifetime.** The rule is a pure function of its inputs; no state is kept between calls.

**Examples** (prototype `probes/prototype.diff.txt`; `probes/scanners.ps1` on `probes/cases.tsv`; results in
`probes/result-main.txt` and `probes/result-prototype.txt`):

| Input | Scanner | Main | After the change |
|---|---|---|---|
| `\text{a%b}x` | colours | `%b}x` is a comment | no comment |
| `\text{a%b}x` | bracket at the `{` | no pair | `{` 5 with `}` 9 |
| `\text{%}\begin{matrix` then `}` | brace completion | `}` only | `}\end{matrix}` |
| `\text{%}x`, find `\text{%}` | structure find | no match | (0,8) |
| `x^{\text{%}}+y`, find `x^{\text{%}}` | structure find | (0,9) | (0,12) |
| `x^a`, `a` → `\text{%}` | replace all | skipped | `{\text{%}}` |
| `\begin{matrx}\text{%}a\end{matrx}` | correction | none | `matrix` at 7 and 27 |

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` (`CorrectEqn.Core.Latex`, `CorrectEqn.Core.Editor`, `CorrectEqn.Core`).
- The rule is one `internal` method (or a small set of them) in `LatexLexer`, built from the existing `LatexLexer`
  scans (`SkipTrivia`, `TagArgumentStart`, `RawGroupEnd`, `TagTextEnd`, `EndsTagMath`, `CommentEnd`,
  `ControlSequenceEnd`) and the parser's definitions (`LatexParser.HasTextArgument`, `LatexParser.TagCommand`). It
  takes the text and an optional way to know which commands the macros define.
- `LatexMacros.TokenizeInput` stops finding text arguments itself and reads a `%` as a comment exactly when the rule
  (with its own definitions) says so. Its output is unchanged (R5).
- Each scanner, on main and after the change:
  - `LatexHighlight.Scan`: a `%` gives a `Comment` span only when it starts a comment; another `%` is in no span.
  - `BracketMatch` (`Scan`, `DelimiterEnd`): only a `%` that starts a comment skips to the line end, both in the scan
    and when skipping trivia after `\left` / `\right` / `\middle`; another `%` is an ordinary character.
  - `BraceCompletion.NeedsEnd`: `\begin` / `\end` are counted outside comments by the rule, applied to the text
    `NeedsEnd` scans (the text with the typed `}` in place, as on main).
  - `EditorIndent.BetweenEnvironmentTags`: the `\begin` on the caret's line is refused only when it is in a comment by
    the rule. A position `p` is in a comment when a `%` that starts a comment lies before `p` on the same line (after
    the last line feed before `p`).
  - `LatexCompletion.Find`: the list is refused only when the start of the name is in a comment, in the same sense.
  - `LatexStructure.HasComment`: a candidate match is refused when a `%` that starts a comment (rule on the searched
    text, with the search's macros) lies in its range.
  - `LatexStructure.IsGroup`: on the replacement text, only a `%` that starts a comment (rule on the replacement, with
    the search's macros) skips to the line end.
  - `StructureReader.Builder`: every trivia skip on the expanded text (the macro-call regions, the prime items and
    `FixedTokens`) skips only comments by the rule on the expanded text, so an argument's last token is found after
    a `%` in a text argument (`x^{\text{%}}`: the superscript item ends at 12, not 9).
  - `EquationCorrection.EnvironmentNames`: `\begin` / `\end` names are read outside comments by the rule (on the
    normalized text, with the reading's macros). Names inside a text argument are still read, as on main, so a
    `%` there no longer hides them: `\begin{matrx}a\end{matrx}\text{%\end{matrx}` LF `}` gets no correction, as
    `\text{\end{matrx}} \begin{matrx}a\end{matrx}` already gets none on main (existing test
    `EquationCorrectionTests.cs` line 66; task 20261225-command-correction, the table row of "none").
- Earlier specs whose stated comment rule this task refines (no change to them; for the reviewer):
  20261222-syntax-highlight 3.2 item 1, 20261221-bracket-highlight ("`%` starts a comment to the end of the line"),
  20261219-begin-end-completion R3 and 3.3, 20261220-editor-indent ("no unescaped `%` precedes it on its line"),
  20261225-editor-completion ("The caret is not in a `%` comment"), 20261224-editor-replace ("A match whose source
  range contains a comment is not a match"), 20261225-command-correction step 3.
- README and docs changes: none. `docs/USAGE.md` says comments without defining them, and its statement on
  correction ("not in comments, not inside `\text`") is unchanged by this task.

## 4. Constraints

- Compatibility: net472 (Core). No public API change (3.1). No change to conversion or expansion results (R5).
- Dependencies: none added.
- Do not modify: `.githooks/`, `.claude/`, the add-in project (`CorrectEqn/`), `CorrectEqn.Update*`, `tools/`, `docs/`,
  `README*`, past task specs under `.agents/tasks/`. (Codex changes no past spec. After the final validation and
  review, Claude appends the Later note for the item of section 1 to that spec, in a commit of its own, as CLAUDE.md
  §8 allows; nothing else in it changes.)
- Conventions: code and comments in English; `.editorconfig` and analyzers with `-warnaserror`; test files ASCII only
  (non-ASCII as `\uXXXX`).
- Design rules (docs/DEVELOPMENT.md, Design rules, verbatim): "Command syntax (argument counts, options, stars, special
  scanning) is defined only by the parser's handlers. Code that needs to know where an item ends asks the parser (a
  throwaway `LatexParser` on the same source) instead of keeping its own table; token rules live in `LatexLexer`."
  For this task: the rule lives in `LatexLexer` and uses the parser's own definitions of 3.3; no scanner keeps a
  table of text commands. "The find panel's structure mode reads items through a recorder the parser calls from its
  argument readers; the recorder is null during conversion and is never passed to the parser's probes." The recorder
  and its calls do not change. "Core depends only on the BCL; tests use xUnit only."
- Existing tests whose expectations change: none. The prototype (`probes/prototype.diff.txt`) passed all 6304 tests of
  `CorrectEqn.Core.Tests` unchanged.

## 5. Non-goals

- Commands, brackets and environment names inside a text argument: they stay commands, brackets and names for the
  scanners (colours, bracket pairs, `\begin` / `\end` counting, correction), as on main. Only `%` changes.
- Passing the session's macros to colours, bracket matching, brace completion, indent and completion (R4).
- Other arguments the parser reads raw (`\begin` / `\end` names, `array` column specifications, `\cline`, colour
  values), and the macro file.
- Any change to conversion, expansion, the add-in or the documents.
- Refactoring the scanners beyond replacing their `%` tests and trivia skips.

## 6. Implementation freedom

- The shape, name and result type of the rule's method(s) in `LatexLexer` (a set of comment starts, a predicate, a
  scanner object), and how callers pass the macros' defined names, within 3.3.
- Whether a scanner computes the rule once per call or reuses a result within one call.
- Splitting and naming of private / internal members.

## 7. Acceptance criteria

All cases are automated tests in `CorrectEqn.Core.Tests`, in the existing test file of each scanner
(`Editor/LatexHighlightTests.cs`, `BracketMatchTests.cs`, `Editor/BraceCompletionTests.cs`,
`Editor/EditorIndentTests.cs`, `Editor/LatexCompletionTests.cs`, `Editor/LatexFindTests.cs`,
`Conversion/EquationCorrectionTests.cs`) or in one new file `Editor/EditorTextCommentTests.cs`. LF is a line feed
(`\n`); `|` marks the caret and is not part of the text. Spans are `Kind start+length`. Structure find uses
`LatexFindOptions(Structure, matchCase: true, coversWholeParagraphs: false, macros)`; correction uses
`EquationSource.Read(text, () => false, macros).Correction`. Macros are `LatexMacros.Empty` unless the row says R,
which is `LatexMacros.Parse(@"\renewcommand{\text}[1]{(#1)}")`. Every expected value comes from
`probes/result-prototype.txt`, except the selection lengths of A12, A14 and A15 and the name `alpha` of A16, which that
file does not print (read from the same prototype build: every selection length is 0, and A16's only name is `alpha`).
A31–A36 were added by the spec review and A37–A39 after the human's review; their inputs are in
`probes/cases.tsv` under the same IDs. A "(main: …)" value
comes from `probes/result-main.txt`. A row marked "(main)" has the same result on main
and guards behaviour that must not change.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `LatexHighlight.Scan`, `\text{a%b}x` | exactly `Command 0+5` | R2 | Automated |
| A2 | `LatexHighlight.Scan`, `\text{a%b}x%c` | exactly `Command 0+5`, `Comment 11+2` | R2 | Automated |
| A3 | `LatexHighlight.Scan`, `\text %c` LF `{a%b}x` | exactly `Command 0+5`, `Comment 6+2` | R2, 3.2 item 1 | Automated |
| A4 | `LatexHighlight.Scan`, `\text{a%b` LF `%c` (unclosed) | exactly `Command 0+5` | 3.2 item 4 | Automated |
| A5 | `LatexHighlight.Scan`, `\text{\tag{$a%b$}}x` | exactly `Command 0+5`, `Command 6+4`, `Syntax 11+1`, `Syntax 15+1` | 3.2 item 1 | Automated |
| A6 | `LatexHighlight.Scan`, `\tag{$a%b$}` LF `x` (main) | exactly `Command 0+4`, `Syntax 5+1`, `Comment 7+4` | 3.2 item 2 | Automated |
| A7 | `LatexHighlight.Scan`, `\tag{{$a%$}}x` (main) | exactly `Command 0+4`, `Syntax 6+1`, `Comment 8+5` | 3.2 item 2 | Automated |
| A8 | `LatexHighlight.Scan`, `\textcolor{red}{a%b}x` (main) | exactly `Command 0+10`, `Comment 17+4` | R2 | Automated |
| A9 | `LatexHighlight.Scan`, `%\text{a` LF `%b}` (main) | exactly `Comment 0+8`, `Comment 9+3` | 3.2 item 3 | Automated |
| A10 | `BracketMatch.Find`, `\text|{a%b}x` and `\text{a%b|}x` | both: open 5 length 1, close 9 length 1 | R2 | Automated |
| A11 | `BracketMatch.Find`, `\left(\text{%}|\right)` | open 11 length 1, close 13 length 1 | R2 | Automated |
| A12 | `BraceCompletion.Apply`, `\text{%}\begin{matrix|`, key `}` | replace at 21 length 0 with `}\end{matrix}`, selection 22 length 0 | R2 | Automated |
| A13 | `BraceCompletion.Apply`, `%\begin{matrix|`, key `}` (main) | null | R2 | Automated |
| A14 | `EditorIndent.Enter`, `\text{%}\begin{matrix}|\end{matrix}` | replace at 22 length 0 with LF + two spaces + LF, selection 25 length 0 | R2 | Automated |
| A15 | `EditorIndent.Enter`, `%\begin{matrix}|\end{matrix}` (main) | replace at 15 length 0 with LF, selection 16 length 0 | R2 | Automated |
| A16 | `LatexCompletion.Find`, `\text{%}\alp|`, vocabulary `LatexVocabulary.Build(LatexMacros.Empty)` | not null; start 9, prefix `alp`, the names contain `alpha` | R2 | Automated |
| A17 | `LatexCompletion.Find`, `%\alp|`, same vocabulary (main) | null | R2 | Automated |
| A18 | Structure find, text `\text{%}x`, find `\text{%}` | failure `None`; matches exactly (0,8) | R2 | Automated |
| A19 | Structure find, text `\text{a%b}x`, find `\text{a%b}` | failure `None`; matches exactly (0,10) | R2 | Automated |
| A20 | Structure find, text `x^{\text{%}}+y`, find `x^{\text{%}}` | failure `None`; matches exactly (0,12) (main: (0,9)) | R3 | Automated |
| A21 | Structure find, text `x%c` LF `+y`, find `x+y` (main) | failure `None`; no match | R2 | Automated |
| A22 | `LatexFind.ReplaceAll`, text `x^a`, find `a`, replacement `\text{%}` | failure `None`; replaced 1, skipped 0; edit (2,1), edit text `{\text{%}}` (main: replaced 0, skipped 1) | R3 | Automated |
| A23 | `LatexFind.ReplaceAll`, text `x^a`, find `a`, replacement `{\text{%}}` | failure `None`; replaced 1, skipped 0; edit (2,1), edit text `{\text{%}}` (main: replaced 0, skipped 1) | R2, R3 | Automated |
| A24 | Correction, `\begin{matrx}\text{%}a\end{matrx}` | original `matrx`, replacement `matrix`, positions exactly 7, 27, text `\begin{matrix}\text{%}a\end{matrix}` (main: no correction) | R2 | Automated |
| A25 | Correction, `\begin{matrx}a\end{matrx}\text{%\end{matrx}` LF `}` | null (main: a correction at 7, 19) | 3.3 (`EnvironmentNames`) | Automated |
| A26 | R, structure find, text `\text{a%b}` LF `}`, find `\text{a%b}` LF `}` (main) | failure `None`; no match | R4 | Automated |
| A27 | R, correction, `\begin{matrx}a\end{matrx}\text{%\end{matrx}` LF `}` (main) | original `matrx`, replacement `matrix`, positions exactly 7, 19, text `\begin{matrix}a\end{matrix}\text{%\end{matrx}` LF `}` | R4 | Automated |
| A28 | R, `LatexFind.ReplaceAll`, text `x^a`, find `a`, replacement `{\text{%}` LF `}}` (main) | failure `None`; replaced 1, skipped 0; edit (2,1), edit text `{\text{%}` LF `}}` | R4 | Automated |
| A29 | The whole `CorrectEqn.Core.Tests` suite, including `MacroTextCommentTests` (expansion) | all pass; no existing expectation changed | R1, R5 | Automated |
| A30 | `tools/compare/Compare-ConversionOutputs.ps1 -Readers`, baseline main, candidate this branch | no differing case; exit code 0 (prototype: 5101 inputs, 45909 cases, 0 differ; the inputs of A1–A28 without LF added through `-InputList`: 5125 inputs, 46125 cases, 0 differ; the readers search only `x`, which no case here changes) | R5 | Automated (Claude) |
| A31 | `LatexHighlight.Scan`, `\tag{a%b}x` | exactly `Command 0+4` (main: `Command 0+4`, `Comment 6+4`) | R2, 3.2 item 2 | Automated |
| A32 | `LatexHighlight.Scan`, `\tag*{a%b}x` | exactly `Command 0+4` (main: `Command 0+4`, `Comment 7+4`) | R2, 3.2 item 2 | Automated |
| A33 | `LatexHighlight.Scan`, `\label{a%b}x` | exactly `Command 0+6` (main: `Command 0+6`, `Comment 8+4`) | R2, 3.2 item 1 | Automated |
| A34 | `LatexHighlight.Scan`, `\tag{a$b$%c}x` (text after a math part) | exactly `Command 0+4`, `Syntax 6+1`, `Syntax 8+1` (main: also `Comment 9+4`) | R2, 3.2 item 2 | Automated |
| A35 | `LatexHighlight.Scan`, `\tag{$\text{%}$}x` (a text command in a math part) | exactly `Command 0+4`, `Syntax 5+1`, `Command 6+5`, `Syntax 14+1` (main: `Command 0+4`, `Syntax 5+1`, `Command 6+5`, `Comment 12+5`) | R2, 3.2 item 2 | Automated |
| A36 | `BracketMatch.Find`, `\text{\left%` LF `(x|)}` (trivia after `\left`, `DelimiterEnd`) | open 13 length 1, close 15 length 1 (main: null) | R2 | Automated |
| A37 | `LatexHighlight.Scan`, `a\%b%c` (main) | exactly `Command 1+2`, `Comment 4+2` | 3.2 (control sequences) | Automated |
| A38 | `LatexHighlight.Scan`, `a\\%c` (main) | exactly `Command 1+2`, `Comment 3+2` | 3.2 (control sequences) | Automated |
| A39 | `BracketMatch.Find`, `\%(|)` (main) | open 2 length 1, close 3 length 1 | 3.2 (control sequences) | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/main/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
```

Codex does not run `Test-EditorWindow.ps1` or `Invoke-OnOwnDesktop.ps1` (they show windows); Claude runs them after asking the human for a standing
task not to type until it reports the end. Codex does not run `Compare-ConversionOutputs.ps1` either: it needs a build
of main at `<scratchpad>`, and Claude runs it (A30). No Word check and no manual check are needed: the add-in is
unchanged, and the editor's text box and window scripts cover the add-in's use of these scanners.

## 9. Open questions

- Decided with the human on 2026-12-29: the scanners of display aids apply the rule without macros, structure
  find and correction with the session's macros (R4, option A).
- Q1 (added by the spec review): a line broken by a CR alone. `LatexHighlight` ends a comment at CR or LF
  (20261222-syntax-highlight 3.2: "line end" means `\n` or `\r`; test L6 `"%a\rb^"`), but the rule's comments run to
  the next LF (`CommentEnd`), so a `%` after a lone CR inside such a comment is not a comment start. With the
  prototype, `LatexHighlight.Scan("%a\r%b")` gives `Comment 0+2` only; main gives `Comment 0+2, Comment 3+2`
  (CRLF is unaffected: `"%a\r\n%b"` gives both spans in both builds). This contradicts R5 ("every scanner's behaviour
  on text with no `%` in a text argument" unchanged). The add-in passes the text box's `Text`, which uses LF line
  breaks (`LatexTextBox` turns `\n` into CRLF only when copying), so the editor itself is not affected. Options:
  A: accept the change for lone-CR text and state it as an exception in R5 (and add an acceptance row for
  `"%a\r%b"` with the new result); B: `LatexHighlight` keeps main's behaviour for lone CRs (for example, the rule
  is told that CR also ends a comment when the highlighter asks), with an acceptance row `"%a\r%b"` →
  `Comment 0+2, Comment 3+2`; C: every scanner's rule ends comments at CR too (changes `BracketMatch` and the others
  for lone-CR text, and differs from `CommentEnd`, which the converter uses).
