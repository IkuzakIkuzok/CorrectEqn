# Refuse editing an equation that a comment would lose (issue #8)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-editor-comments
- Branch: agents/editor-comments

---

## 1. Objective

GitHub issue #8. Opening the LaTeX editor on an equation and replacing it deletes and re-inserts the equation, so a
comment whose range starts or ends in the equation is cut or lost. Today the editor refuses some of these only by
accident (the writer cannot write comment marks: "この数式は LaTeX に戻せません（w:commentRangeStart）。"), and lets
others through: a comment on exactly the equation (also the only way to comment on a display equation) is **deleted**
by the replacement, and one sharing or crossing an end loses its part in the equation. After this change the editor
refuses every equation such a comment would affect, with its own message, and still edits an equation inside a
commented sentence. A comment still being written (not posted) cannot be seen by the add-in; the user guide gives
the workaround (decided with the human, 2026-12-21).

Word behaviour this relies on (docs/WORD-BEHAVIOR.md, "Reading and replacing an existing equation", 2026-12-21;
`see $a=b$ here`, math 4–9, replaced by the editor's path with `$a=bc$`):

| ID | Finding |
|----|---------|
| W1 | Scope 5–6 (inside), 4–9 (equal), 4–4 (collapsed at the start), and a collapsed scope placed at the end (Word stores it at 14–14 inside the math 10–15): the comment is deleted with the equation |
| W2 | Scope sharing or crossing one end (0–9, 4–14, 3–5, 8–10, from the previous paragraph to inside, from inside to the next paragraph): the scope shrinks to its part outside the equation |
| W3 | Scope strictly enclosing the equation (0–14; from the previous paragraph to the next): kept, it grows with the new equation |
| W4 | Scope touching from outside (3–4, 9–10): kept |
| W5 | A display equation selected as a whole paragraph (mark included or not) gets a comment whose scope is the equation's range (6–11): W1 applies |
| W6 | `Range.Comments` of the equation's range lists comments by reference mark, not by scope (0 for 8–10 and 4–14): unusable here |
| W7 | Comments can only be added in the main text (footnotes, text boxes and headers refuse `Comments.Add`) |
| W8 | A draft comment (written in the UI, not posted) is not in `Document.Comments` and leaves no marks; posted after a replacement, its scope is empty at the equation's start. While the draft's card is selected, Word refuses `Document.TrackRevisions` (error 4605) and the editor already refuses with `ConversionUnavailable` (`ConversionTarget.TryReadTrackRevisions`, "Stories other than the main text"); once the user clicks back into the document, nothing tells the draft apart (as recorded there, 2026-12-18) |

## 2. Requirements

- R1: The editor does not open on an equation that a posted comment would lose or cut (3.2); it shows
  `EditorCommentedEquation` instead, and the document does not change.
- R2: An equation inside a comment's range that extends beyond both of its ends, or next to a comment that only
  touches it, opens and is replaced as today; the comment keeps its text before, the new equation, and its text after.
- R3: Equations outside the main text are not checked against comments (W7).
- R4: The user guide describes the refusal and the draft-comment workaround (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core.Editor;

public static class CommentScope
{
    // True when replacing the equation [equationStart, equationEnd) would lose or cut a comment whose scope is
    // [scopeStart, scopeEnd) in the same story.
    public static bool IsCutByReplacing(int scopeStart, int scopeEnd, int equationStart, int equationEnd);
}
```

New user-facing string `UiStrings.EditorCommentedEquation`:
- Japanese: 「コメントが付いた数式は、エディタで編集できません。」
- English: "Equations with comments cannot be edited in the editor."

### 3.2 Behavioral contract

`CommentScope.IsCutByReplacing(a, b, s, e)`, with `s <= e` and `a <= b`:

- `a == b` (empty scope): true when `s <= a && a <= e`.
- otherwise: true when the scope overlaps the equation (`a < e && b > s`) and does not strictly enclose it
  (not `a < s && b > e`).
- Throws `ArgumentOutOfRangeException` when `b < a` or `e < s` (any negative value too).

| Scope (`a`–`b`) for equation 4–9 | Result | W |
|---|---|---|
| 5–6, 4–9, 4–4, 9–9, 6–6, 0–9, 4–14, 3–5, 8–10, 4–5, 8–9 | true | W1, W2, W5 |
| 0–14, 3–10, 0–3, 3–4, 9–10, 10–14, 3–3, 10–10 | false | W3, W4 |

`LatexEditorCommand.ReadEquation` (add-in), after the tracked-changes check
(`if (range.Revisions.Count != 0) return strings.EditorTrackedEquation;`) and before writing LaTeX:

- If `range.StoryType` is `wdMainTextStory` and `range.Document.Comments.Count != 0`: for each comment of
  `Document.Comments`, read `Scope.Start` and `Scope.End` once; if `CommentScope.IsCutByReplacing(scopeStart,
  scopeEnd, range.Start, range.End)` for any, return `strings.EditorCommentedEquation`.
- Other stories: no comment check (W7).
- An equation with both tracked changes and such a comment gets `EditorTrackedEquation` (the earlier check).
- Not `Range.Comments` (W6). No change to the replacement itself, `InsertFromEditor`, or the editor window.
- COM exceptions propagate as today (`Show` catches them).

### 3.3 Structure

- `CorrectEqn.Core/Editor/CommentScope.cs` (new; SDK-style project, no project file change).
- `CorrectEqn/Commands/LatexEditorCommand.cs` (`ReadEquation`, a private helper for the scan is allowed).
- `CorrectEqn/UI/UiStrings.cs`: `EditorCommentedEquation` (abstract member and both languages), next to
  `EditorTrackedEquation`.
- docs/USAGE.md, "Editing an existing equation", replace the last sentence
  ("Equations with tracked changes, or with parts that cannot be written as LaTeX, cannot be edited this way.") with:
  "Equations with tracked changes, with parts that cannot be written as LaTeX, or with a comment cannot be edited
  this way. An equation has a comment when a comment's range overlaps it without also covering text on both sides of
  it; a comment on a whole sentence that contains the equation is kept by the replacement and does not count.
  If a comment on an equation is still being written (not yet posted), editing the equation in the editor can lose
  the comment's range: discard the draft comment, edit the equation, then add the comment again."
- docs/USAGE.ja.md, 「既存の数式の編集」, replace 「変更履歴のある数式、LaTeX に戻せない部分を含む数式は、この方法では編集できません。」 with:
  「変更履歴のある数式、LaTeX に戻せない部分を含む数式、コメントが付いた数式は、この方法では編集できません。コメントが付いた数式とは、コメントの範囲が数式と重なり、数式の前後の文字をどちらも含んではいないものです（数式を含む文全体に付いたコメントは置き換えても残るため、対象外です）。投稿前のコメントがある数式をエディタで編集すると、コメントの対象範囲が失われることがあります。エディタで数式を編集する場合は、書きかけのコメントを取り消し、数式の編集後にコメントを付け直してください。」
- README: no change.

## 4. Constraints

- Compatibility: .NET Framework 4.7.2. No change to conversion, paste, labels, or the replacement path.
- Dependencies: none new.
- Design rules (docs/DEVELOPMENT.md):
  - `CorrectEqn.Core` must not reference Office or VSTO; Core depends only on the BCL; tests use xUnit only.
  - Code and comments in English. User-facing strings only in `UiStrings`, Japanese and English.
  - Positions are compared only within one story (here: the main text, W7).
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`).
    `CorrectEqn.csproj` is not touched (no new add-in files).
  - Do not change Word application-wide settings.
  - Debug log: guarded `DebugLog` calls only, if any (`tools/Test-DebugLog.ps1`).
- Conventions: follow `.editorconfig`; `dotnet format` reports no changes; keep each file's encoding and line endings.
- Do not edit `tools/` or `docs/WORD-BEHAVIOR.md` (Claude maintains them; the Word check is written by Claude).
- Existing tests whose expectations change: `OmmlLatexWriterTests.UserGuideDescribesReplacementUnderItsHeading`, both
  rows: their last sentence becomes the new text of 3.3 (approved by the human, 2026-12-21, after the run of the full
  suite found it). All other tests and checks pass unchanged.

## 5. Non-goals

- Keeping or re-attaching comments through a replacement; detecting draft comments (W8).
- Checking comments in conversion or paste (they replace plain text, not equations).
- Changing `Range.Comments`-based code elsewhere, or the tracked-changes refusal.

## 6. Implementation freedom

- Name and shape of the private scan helper in `LatexEditorCommand`.
- Test layout in the new `CorrectEqn.Core.Tests/Editor/CommentScopeTests.cs`.

## 7. Acceptance criteria

Automated: xUnit tests for `CommentScope` (every row of the 3.2 table, and the argument checks), and a new Word check
`tools/Test-EditorComments.ps1` (written by Claude before implementation; it calls `ReadEquation` and
`InsertFromEditor` by reflection in a hidden Word, as the probes of W1–W5 did). "Unchanged" means every story's text,
the comments (text and scope) and the equations.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `CommentScope.IsCutByReplacing` with the 3.2 table; `b < a`, `e < s`, a negative value | As the table; `ArgumentOutOfRangeException` | 3.2 | Automated (Core) |
| A2 | `see $a=b$ here` / `end`, `$a=b$` converted; one comment, in separate documents, on: `=`; `a=b` (the equation); `see a=b`; `a=b here`; ` a` (space and `a`); `b ` (`b` and space); an empty scope at the equation's start | `ReadEquation` returns `EditorCommentedEquation` (English: "Equations with comments cannot be edited in the editor."); unchanged | R1 | Automated (script) |
| A3 | As A2 with the comment on: `see a=b here` (the sentence); `intro` to `en` across paragraphs (`intro` / `see $a=b$ here` / `end`); the space before the equation; the space after it; `see` | `ReadEquation` returns null; replacing with `$a=bc$` (`InsertFromEditor`): the comment's scope text is the old text with `𝑎=𝑏𝑐` in place of `𝑎=𝑏` (sentence, paragraphs), or unchanged (space, `see`) | R2 | Automated (script) |
| A4 | `\[ a=b \]` converted as paragraph 2 of `intro` / LaTeX / `end`; a comment on paragraph 2 (`Comments.Add` on the paragraph's range) | `EditorCommentedEquation`; unchanged | R1 | Automated (script) |
| A5 | `\[ y \tag{A} \]` in a footnote's second paragraph, converted; a comment in the main text at the same positions as the footnote equation | `ReadEquation` returns null | R3 | Automated (script) |
| A6 | As A2 (`=`) with Track Changes on while the equation was converted | `EditorTrackedEquation` | 3.2 | Automated (script) |
| A7 | Existing tests and checks (section 8) | All pass | — | Automated |
| A8 | docs/USAGE.md and docs/USAGE.ja.md | The sentences of 3.3 | R4 | Review (Claude) |

Manual cases. Every manual case starts the same way: close every Word window, start Word, open a new blank
document, and check that **校閲 → 変更履歴の記録** is off. "Convert" means: select the text given (exactly those
characters) and press **挿入 → LaTeX → LaTeX → 数式**. "Post a comment on X" means: select X, press
**校閲 → 新しいコメント**, type `note` in the comment, and post it (the post button).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `see $a=b$ here`. Convert `$a=b$`. Post a comment on the `=` of the equation. Click after the `b` of the equation and press **挿入 → LaTeX → LaTeX エディタ** | A message box reads 「コメントが付いた数式は、エディタで編集できません。」; no editor opens | R1 | Manual |
| M2 | Type `see $a=b$ here`. Convert `$a=b$`. Post a comment on the whole line `see a=b here` (select from before `see` to after `here`, the equation included). Click after the `b` of the equation and press **挿入 → LaTeX → LaTeX エディタ**; in the editor's text box, change the text to `a=bc` (any way) and press Ctrl+Enter | The editor opens with `a=b` (no `$`: 20261220-edit-equation writes no delimiters). After Ctrl+Enter the line reads `see a=bc here` with the equation; the comment `note` still highlights the whole line, from `see` to `here` | R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/Test-EditorComments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-PasteLatex.ps1 -Configuration Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
```

Codex cannot run MSBuild or Word; Claude runs those (Word closed). M1 and M2 are checked by the human in Word.

## 9. Open questions

(none)
