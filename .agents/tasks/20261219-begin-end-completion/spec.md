# Complete \end{…} after \begin{…} in the LaTeX Editor

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261219-begin-end-completion
- Branch: agents/begin-end-completion

---

## 1. Objective

In the LaTeX Editor, writing an environment means typing the same name twice (`\begin{pmatrix} … \end{pmatrix}`).
When the `}` that closes `\begin{name}` is typed, the editor also types the matching `\end{name}` and leaves the
caret between the two, as brace completion already does for `{}`. Success: the human types `\begin{matrix}` and
gets `\begin{matrix}\end{matrix}` with the caret after `\begin{matrix}`, and no `\end` is added where one is
already there.

## 2. Requirements

- R1: Typing `}` with no selection, where the text before the caret ends with `\begin{name` (the rule in 3.2),
  inserts `}\end{name}` and puts the caret right after the `}`, both when the `}` is typed over an auto-inserted
  `}` and when it is a new `}`.
- R2: R1 does not apply when the text already has as many `\end{name}` as `\begin{name}` after the key; the `}`
  key then behaves as today.
- R3: R1 does not apply to an escaped `\begin`, to a `\begin` in a `%` comment, or to names outside the rule in
  3.2; the key then behaves as today.
- R4: Every other behaviour of `BraceCompletion.Apply` (the `{` key, Backspace, `}` without `\begin`) is unchanged.
- R5: Both READMEs describe the new behaviour.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No new public members. `BraceCompletion.Apply(string text, int selectionStart, int selectionLength, char key)`
and `BraceEdit` keep their signatures; `Apply` returns a new kind of edit for the `}` key (3.2). The add-in's
`LatexTextBox.OnKeyPress` already passes `}` to `Apply` and applies any edit it returns, so the add-in does not
change.

### 3.2 Behavioral contract

The environment rule, checked first for `key == '}'` with `selectionLength == 0` (caret at `selectionStart`):

1. **Opening.** The text before the caret ends with `\begin{` followed by a name, and that `\begin`'s backslash
   is not escaped (an even number of backslashes right before it, the existing `IsEscaped` rule). `\begin` is
   matched exactly: the character before `begin` is that backslash (so `\xbegin{a` does not match) and `{` follows
   `begin` directly (so `\begin {a` does not match).
2. **Name.** One or more ASCII letters `A`–`Z`, `a`–`z`, optionally followed by one `*`, and nothing else
   (`matrix`, `align*`). Any such name counts, whether or not the converter supports the environment. Empty names,
   digits, spaces, a `*` elsewhere or a second `*` do not match.
3. **Not in a comment.** The `\begin` is not in a comment: on its line (the text after the last `\n` before it),
   there is no unescaped `%` before it.
4. **Balance.** In the text as it is after the key (the `}` typed over or inserted), count the occurrences of
   `\begin{name}` and of `\end{name}` with this exact name, each with an unescaped backslash and not in a comment
   (the rule of 3 for its own position). The rule applies only if the `\begin{name}` count is greater than the
   `\end{name}` count.

When the rule applies, `Apply` returns:

- if the character at the caret is an unescaped `}` (typing over the auto-inserted brace):
  `ReplaceStart = selectionStart`, `ReplaceLength = 1`, `Replacement = "}\end{name}"`;
- otherwise: `ReplaceStart = selectionStart`, `ReplaceLength = 0`, `Replacement = "}\end{name}"`;
- in both: `SelectionStart = selectionStart + 1`, `SelectionLength = 0`.

When the rule does not apply, `Apply` behaves exactly as today for every key.

The `\end{name}` goes on the same line, right after the `}`; no line break or indentation is added. The existing
`MaxLength` check in `OnKeyPress` applies to the new edit as to the others: when the edit would exceed it, the key
behaves as the text box's default.

- Exceptions: unchanged (`ArgumentNullException` for a null `text`, `ArgumentOutOfRangeException` for a selection
  outside it).
- Null / empty: unchanged; an empty text never matches the rule.
- Thread safety: a pure static function, as today.
- Ownership / lifetime: none.
- Async: none.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`, `CorrectEqn.Core.BraceCompletion` (file `CorrectEqn.Core/BraceCompletion.cs`).
- Relationship to existing code: called only by `LatexTextBox.OnKeyPress` in `CorrectEqn/LatexEditorCommand.cs`,
  which does not change. The comment rule matches the lexer's (`LatexLexer.CommentEnd`: an unescaped `%` comments
  out the rest of the line up to `\n`).
- README changes:
  - `README.md`, the LaTeX Editor paragraph (the one starting "To write LaTeX with help for braces"): after the
    sentence ending "and Backspace between `{` and `}` deletes both.", add:
    "Typing the `}` that closes `\begin{…}` also types the matching `\end{…}` after the cursor, unless the text
    already has an `\end` for it."
  - `README.ja.md`, the LaTeX エディタ paragraph (line 27): after the sentence ending
    「`{` と `}` の間で Backspace を押すと両方を消します。」, add:
    「`\begin{…}` を閉じる `}` を入力すると、対応する `\end{…}` もカーソルの後ろに入ります（その `\end` がすでにある場合は入りません）。」

## 4. Constraints

- Compatibility: net472; Core stays BCL-only. No new references or packages.
- Do not modify: `CorrectEqn/` (the add-in), the converter and lexer, `BraceEdit`'s members, generated files,
  signing settings, `docs/WORD-BEHAVIOR.md`, `.agents/`, `tools/`.
- Conventions: `.editorconfig` and analyzers, `dotnet format` clean; English code and comments.
- Design rules (docs/DEVELOPMENT.md):
  - Text rules that can be tested without Word live in `CorrectEqn.Core`; the add-in holds the WinForms code.
  - README wording rules: user-facing, each language complete on its own, the same functionality in both, current
    behaviour only, one feature per paragraph; `ReadmeConsistencyTests` must stay green.
- Existing tests whose expectations change: none. A prototype of the rule in `BraceCompletion.Apply` ran against
  the full Core suite: 3,236 passed, 0 failed. All Core and Update tests and the Word scripts pass unchanged.

## 5. Non-goals

- Putting `\end{name}` on its own line, indenting, or any line break.
- Keeping `\begin{…}` and `\end{…}` names in step when one is edited later; removing `\end{…}` with Backspace.
- Matching `\begin {name}` with a space, `\begin` written through a macro, or names checked against the converter's
  supported environments.
- Completion of other pairs (`[`, `(`, `$`, `\left`/`\right`), a candidate list, undo changes beyond the text box's
  own, and full-width `｝` typed with the IME on.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private helpers in `BraceCompletion`; scanning by hand or with `Regex`.
- How the tests are organised in `BraceCompletionTests.cs`.

## 7. Acceptance criteria

> Define test cases **before implementation**. Codex implements these as tests.
> Each case must fail if the behavior it covers breaks.

The automated cases are in `CorrectEqn.Core.Tests/BraceCompletionTests.cs`. Each gives the text before the caret
(B), the text after the caret (F), no selection, and the key `}`. "Edit" means `Apply` returns an edit; the test
applies it (replace `ReplaceLength` characters at `ReplaceStart` with `Replacement`) and checks the whole resulting
text and the caret (`SelectionStart`, with `SelectionLength` 0), written as result-before-caret / result-after-caret.
`\` is one backslash character; write the strings verbatim (`@"…"`).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | B `\begin{matrix`, F `}` | Edit; `\begin{matrix}` / `\end{matrix}`; `ReplaceLength` 1 | R1 | Automated |
| A2 | B `\begin{matrix`, F empty | Edit; `\begin{matrix}` / `\end{matrix}`; `ReplaceLength` 0 | R1 | Automated |
| A3 | B `\begin{align*`, F `}` | Edit; `\begin{align*}` / `\end{align*}` | R1 | Automated |
| A4 | B `x=\begin{pmatrix`, F `}+y` | Edit; `x=\begin{pmatrix}` / `\end{pmatrix}+y` | R1 | Automated |
| A5 | B `\begin{matrix}\begin{matrix`, F `}\end{matrix}` (a second, nested one) | Edit; `\begin{matrix}\begin{matrix}` / `\end{matrix}\end{matrix}` | R1, R2 | Automated |
| A6 | B `\begin{FooBar`, F `}` (a name the converter does not support) | Edit; `\begin{FooBar}` / `\end{FooBar}` | R1 | Automated |
| A7 | B `\begin{matrix`, F `}a\end{matrix}` | Edit as today's `}`: `\begin{matrix}` / `a\end{matrix}`; `Replacement` empty | R2, R4 | Automated |
| A8 | B `\begin{matrix`, F `a\end{matrix}` | `null` (the text box types `}` itself) | R2 | Automated |
| A9 | B `\end{matrix}x\begin{matrix`, F `}` (an `\end` before it counts) | Edit as today's `}`: `\end{matrix}x\begin{matrix}` / empty; `Replacement` empty | R2 | Automated |
| A10 | B `\begin{matrix`, F `}\end{pmatrix}` (another name does not count) | Edit; `\begin{matrix}` / `\end{matrix}\end{pmatrix}` | R2 | Automated |
| A11 | B `\begin{matrix`, F `}%\end{matrix}` (an `\end` in a comment does not count) | Edit; `\begin{matrix}` / `\end{matrix}%\end{matrix}` | R2 | Automated |
| A12 | B `\begin{matrix`, F `}\\end{matrix}` (an escaped `\end` does not count) | Edit; `\begin{matrix}` / `\end{matrix}\\end{matrix}` | R2 | Automated |
| A13 | B `\\begin{matrix` (escaped), F `}` | Edit as today's `}`: `\\begin{matrix}` / empty; `Replacement` empty | R3, R4 | Automated |
| A14 | B `\\\begin{matrix` (`\\` then `\begin`), F `}` | Edit; `\\\begin{matrix}` / `\end{matrix}` | R1, R3 | Automated |
| A15 | B `% \begin{matrix`, F `}` | Edit as today's `}`; `Replacement` empty | R3 | Automated |
| A16 | B `\% \begin{matrix` (escaped `%`), F `}` | Edit; `\% \begin{matrix}` / `\end{matrix}` | R3 | Automated |
| A17 | B `%x` + CR LF + `\begin{matrix`, F `}` (the comment ends at the line break) | Edit; result ends `\begin{matrix}` / `\end{matrix}` | R3 | Automated |
| A18 | F `}` and each B: `\begin{`, `\begin{mat rix`, `\begin{2`, `\begin{a*b`, `\begin{a**`, `\begin {matrix`, `\xbegin{matrix`, `\end{matrix` | Edit as today's `}`; `Replacement` empty | R3 | Automated |
| A19 | B `\begin{matri`, F `x`, with the `x` selected (`selectionLength` 1) | `null` (a selection never triggers the rule) | R1 | Automated |
| A20 | The existing `BraceCompletionTests` cases | Unchanged and passing | R4 | Automated |
| A21 | `ReadmeConsistencyTests` | Passing | R5 | Automated |
| A22 | Word restarted, a new blank document. Press **Insert → LaTeX → LaTeX エディタ**. Without clicking, type the keys `\`, `b`, `e`, `g`, `i`, `n`, `{`, `m`, `a`, `t`, `r`, `i`, `x`, `}`, then `a` | The editor's text is exactly `\begin{matrix}a\end{matrix}` | R1 | Manual |
| A23 | Word restarted, a new blank document. Press **Insert → LaTeX → LaTeX エディタ**. Type the keys of A22 including the final `a`, then press Ctrl+Enter | The editor closes, no message is shown, and the document has one equation that shows `a` | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
```

The `MSBuild` command is run by Claude. The Word scripts are not needed: the add-in does not change. A22–A23 are
checked by the human with the Release build registered (restart Word after the build).

## 9. Open questions

- None.
