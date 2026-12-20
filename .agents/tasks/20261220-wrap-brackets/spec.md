# Wrap the editor's selection in parentheses and square brackets

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261220-wrap-brackets
- Branch: agents/wrap-brackets

---

## 1. Objective

In the LaTeX editor, typing `{` with text selected wraps the selection in `{…}`. Typing `(` or `[` replaces the
selection with that one character. After this change `(` and `[` also wrap a selection, in `(…)` and `[…]`. Closing
characters are still not completed for `(` and `[` without a selection: half-open intervals such as `[0, 1)` are
common, and an automatic `)` or `]` would get in the way (decided by the human, 2026-12-20).

## 2. Requirements

- R1: With a non-empty selection, typing `(` replaces it with `(` + selection + `)`, and typing `[` replaces it with
  `[` + selection + `]`; the selection afterwards is the same text, inside the new brackets (as `{` does today).
- R2: Typing `(` or `[` with an escaped position (an odd number of backslashes right before the selection, as in
  `\(` or `\[`) does not wrap: the text box replaces the selection with the character, as for `\{` today.
- R3: Without a selection, `(`, `[`, `)` and `]` behave as today (the text box types the character; nothing is
  completed, skipped or deleted in pairs). Backspace and `}` keep today's rules; `)` and `]` with a selection replace
  it as today.
- R4: The user guide (docs/USAGE.md and docs/USAGE.ja.md) describes the new wrapping.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None new. `BraceCompletion.Apply(string text, int selectionStart, int selectionLength, char key)` keeps its
signature and argument checks; it returns a `BraceEdit` for the new cases.

### 3.2 Behavioral contract

`BraceCompletion.Apply`, new cases, checked before the existing `if (selectionLength != 0) return null;`:

| Key | Condition | Edit |
|-----|-----------|------|
| `(` | `selectionLength > 0` and not `IsEscaped(text, selectionStart)` | replace the selection with `"(" + selected + ")"`; selection `selectionStart + 1`, `selectionLength` |
| `[` | same | replace with `"[" + selected + "]"`; selection as above |
| `(` / `[` | `selectionLength == 0`, or escaped | `null` (as today) |

Examples (text, selection start, length, key → replacement, new selection):

| Input | Result |
|-------|--------|
| `ab`, 0, 2, `(` | `(ab)`, 1, 2 |
| `ab`, 0, 2, `[` | `[ab]`, 1, 2 |
| `xabc`, 1, 2, `[` | replace 1–3 with `[ab]`; selection 2, 2 |
| `\\ab`, 2, 2, `(` (two backslashes: not escaped) | replace 2–4 with `(ab)`; selection 3, 2 |
| `\ab`, 1, 2, `(` or `[` (escaped) | `null` |
| `ab`, 1, 0, `(` or `[` | `null` |
| `a⏎b` (`\n`), 0, 3, `(` | `(a⏎b)`, 1, 3 |
| `ab`, 0, 2, `)` or `]` | `null` |

- The `{` rules, `}` rules (skip, environment end), and Backspace rules are unchanged; `{` still completes `}` without
  a selection.
- Full-width `（` and `［` are not handled (as full-width `｛` today).
- Exceptions, null, thread safety: unchanged.

### 3.3 Structure

- `CorrectEqn.Core/Editor/BraceCompletion.cs`: the new cases (a private helper shared with the `{` wrap is allowed).
- `CorrectEqn/Commands/LatexEditorCommand.cs`, `LatexTextBox.OnKeyPress`: also pass `(` and `[` to
  `BraceCompletion.Apply` (the filter `e.KeyChar is not ('{' or '}' or '\b')` gains `'('` and `'['`).
- User guide, the LaTeX editor paragraph:
  - docs/USAGE.md, after "except for an escaped brace such as `\{`;": insert the sentence-part so the passage reads
    "Typing `{` also types the closing `}` (around the selected text, if any), except for an escaped brace such as
    `\{`; typing `(` or `[` with text selected puts it between `(` and `)` or `[` and `]` (without a selection, only
    the character is typed, and an escaped `\(` or `\[` does not wrap); typing `}` right before a `}` moves past it,
    and Backspace between `{` and `}` deletes both."
  - docs/USAGE.ja.md, after 「ただし `\{` のようにエスケープした `{` では、`{` だけが入ります。」: insert
    「文字列を選択して `(` または `[` を入力すると、選択した文字列を `( )` または `[ ]` で囲みます（選択していない場合や、`\(`・`\[` のようにエスケープした場合は、その文字だけが入ります）。」
- README: no change (it says "help for braces").

## 4. Constraints

- Compatibility: .NET Framework 4.7.2; Windows Forms `TextBox`.
- Dependencies: none new.
- Do not modify: `BraceEdit`; `EditorIndent`; generated files (`ThisAddIn.Designer.*`, `Properties/*`); the signing
  settings in `CorrectEqn.csproj`.
- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Core` must not reference Office or VSTO assemblies; Core depends only
  on the BCL; tests use xUnit only. Code and comments in English. No new user-facing strings.
- Conventions: keep each file's encoding and line endings; follow `.editorconfig`; `dotnet format` reports no changes.
- Existing tests whose expectations change: none. `BraceCompletionTests.LeavesKeyToTextBox("ab", 1, 0, '[')` (no
  selection) stays null; all other tests pass unchanged. `DocumentLinksTests` reads the user guides only for links.

## 5. Non-goals

- Closing-character completion, skipping or pair deletion for `(` `[` `)` `]` without a selection.
- Wrapping with other characters (`|`, `$`, `<`), with `\left( … \right)`, or as `\( … \)` / `\[ … \]`.
- Changing `{` / `}` / Backspace behaviour, or the editor's undo.

## 6. Implementation freedom

- How the wrap is shared between `{`, `(` and `[` inside `BraceCompletion`.
- Test layout inside `BraceCompletionTests` (new `InlineData` rows or a new theory).

## 7. Acceptance criteria

Automated: xUnit rows in `CorrectEqn.Core.Tests/Editor/BraceCompletionTests.cs` for every row of the 3.2 example
table (exact replace range, replacement and selection, or null).

Manual cases. Every manual case starts the same way: close every Word window, start Word, open a new blank document,
press **挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first (the
editor's text box has the keys when the editor opens). "The editor's text" is what the editor's text box shows.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | 3.2 examples | As stated | R1–R3 | Automated (Core) |
| A2 | Existing tests and checks (section 8) | All pass | R3 | Automated |
| A3 | Type `ab`; select `ab` in the editor's text box (any way); type `(`; type `c` | After `(` the editor's text is `(ab)`; after `c` it is `(c)` (the selected `ab` was replaced) | R1 | Manual |
| A4 | Type `ab`; select `ab` in the editor's text box (any way); type `[` | The editor's text is `[ab]` | R1 | Manual |
| A5 | Type `[0,1`; type `)` | The editor's text is `[0,1)` (no `]` was added after `[`) | R3 | Manual |
| A6 | Type `\ab`; select `ab` in the editor's text box (any way); type `[` | The editor's text is `\[` | R2 | Manual |
| A7 | docs/USAGE.md and docs/USAGE.ja.md | The sentences of 3.3 | R4 | Review (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
```

Codex cannot run MSBuild; Claude runs it. A3–A6 are checked by the human in Word.

## 9. Open questions

(none) Q1 decided by the human (2026-12-20): an escaped `\(` / `\[` does not wrap, as `\{` (R2).
