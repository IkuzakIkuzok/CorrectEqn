# Conversion in paragraphs that hold a floating shape's anchor

- Status: Approved
- Task ID: 20261213-caret-shape-anchor
- Branch: agents/caret-shape-anchor

---

## 1. Objective

A user reported that with only the cursor in `$E=mc^2$`, conversion says "カーソル位置に変換できる数式が見つかりません。"
in a paragraph that also holds a text box, while selecting `$E=mc^2$` converts it. The text box's anchor takes one
character position in the paragraph but has no text (docs/WORD-BEHAVIOR.md, "Shapes and their anchors"), so the
caret search of 20261210-caret-math sees a width mismatch and gives up on the whole paragraph (its rule R3).
Checking this found two more faults with anchors, in the selection path: a selection that includes an anchor passes
the plain-text check (its `WordOpenXML` has no drawing), and converting such a selection as display math deletes the
text box; and a display equation converted in a paragraph with an anchor becomes inline, because Word cannot keep
display math in such a paragraph. Success: the cursor finds math in paragraphs with anchors, no conversion removes or
moves an anchor, and display conversion is refused with a clear message where Word cannot show it.

## 2. Requirements

- R1: With an empty selection, math around the cursor is found in a paragraph that holds floating-shape anchors, as
  long as no anchor lies inside that math.
- R2: No conversion removes a floating shape or moves its anchor out of its paragraph. A range that contains an anchor
  is not converted.
- R3: Display conversion is refused, with a new message, when a paragraph it would replace holds an anchor.
- R4: Everything else keeps today's behavior (paragraphs without anchors, inline shapes, the other stories).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. Core is not changed.

### 3.2 Behavioral contract

An **anchor** is the one-position range `Shape.Anchor` of a shape in `Range.ShapeRange` (floating shapes only; inline
shapes are not in `ShapeRange` and stay as they are: one position with text `/`).

**Caret search (`FindMathAtCaret`, 20261210-caret-math §3.3).** Step 2 changes: the obstacles are the OMaths and
fields of P as today, plus the anchor of every shape in `P.ShapeRange` (P = the cursor's paragraph range), clipped to
the content and merged with the others exactly as today. Everything else is unchanged:
- each obstacle is one `Obstacle` character in the text given to `LatexMathLocator.Find`, so math right before or
  right after an anchor is found, and math with an anchor inside fails (R2);
- the width check of step 3 stays: a piece whose text length still differs from its width makes the paragraph
  unusable, as today;
- a cursor right before an anchor is in the piece before it; a cursor right after it is right after an obstacle
  (`$a$` + anchor + cursor is not "right after the closer").

**Plain-text check (`IsPlainText`).** A range with `range.ShapeRange.Count != 0` is not plain text, checked together
with the existing `InlineShapes` condition. A non-empty selection containing an anchor therefore gives "Select text
only." as other shapes do, and a caret result containing one (not reachable after the change above) gives the
caret message.

**Display conversion.** Right after the LaTeX is read (`ReadEquation`), before the existing checks that follow it
(automatic numbers outside the main text, labels already used), when the result is display math
(`IsDisplay(paragraph)`) and the paragraphs of the range (from `range.Paragraphs[1].Range.Start` to
`range.Paragraphs[last].Range.End`, as one range) have `ShapeRange.Count != 0`, the conversion is refused with the
new message below and the document is unchanged. Inline results are not affected (an inline equation next to an
anchor works today and keeps the shape).

New string (Japanese and English UI), shown with the existing error dialog, no error context line:

| Key (informal) | Japanese | English |
|---|---|---|
| Display math in a paragraph with an anchor | 図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから変換してください。 | A display equation cannot be placed in a paragraph that holds a shape's anchor. Anchor the shape to another paragraph first. |

Resulting behavior. `@` is a text box anchor, `|` the cursor, `[…]` a selection; one paragraph in the main text
unless noted. "Today" from the current build and "New" from a prototype of this design, both through
`tools/Test-CaretShapeAnchors.ps1` (the prototype passed all 21 cases, and the story, label and sideset checks of A6).

| Case | Input | Today | New |
|---|---|---|---|
| First | `@x $E=mc^\|2$ y` | caret message | inline `$E=mc^2$`; text box kept |
| BetweenAfter / BetweenBefore | `x $a$ @y $b\|$` / `x $a\|$ @y $b$` | caret message | inline `$b$` / `$a$` |
| Last | `$c\|$ end@` | caret message | inline `$c$` |
| AfterCloser | `$a$\|@ z` | caret message | inline `$a$` |
| AfterAnchor | `$a$@\| z` | caret message | unchanged |
| BeforeOpener | `z @$a\|$` | caret message | inline `$a$` |
| BetweenAnchorOpener | `z @\|$a$` | caret message | unchanged |
| Two | `@@x $a\|$ @` | caret message | inline `$a$`; three text boxes kept |
| InsideMath / InsideMathFirst | `$a+@b\|$` / `$a\|+@b$` | caret message | unchanged |
| Header | `@h $d\|$` in the primary header of section 1 | caret message | inline `$d$` |
| DisplayCaret | `@$$x\|$$` | caret message | new message |
| DisplayCaretText | `@y $$x\|$$` | caret message | "Select the whole paragraph…" (existing) |
| DisplaySelection | `[@$$x$$]` | converted to an equation, **text box deleted** | "Select text only." |
| DisplaySelectionText | `@[$$x$$]` | converted, text box kept, equation inline | new message |
| DisplayEnvironment | `[\begin{equation*}x\end{equation*}]@` | converted, text box kept | new message |
| SelectionOutside | `@x [$a$] y` | inline `$a$`, text box kept | unchanged |
| SelectionInside | `x [$a+@b$]` | "Select text only." | unchanged |
| NoAnchor / DisplayNoAnchor | `x $a\|$ y` / `$$x\|$$` | inline / display | unchanged |

- Exceptions, null handling, threading, undo: unchanged (one undo entry per conversion, as today).

### 3.3 Structure

- `CorrectEqn/LatexSelectionConverter.cs`: `FindMathAtCaret` (obstacles), `IsPlainText` (shape check), `Convert` (the
  display refusal right after `ReadEquation`).
- `CorrectEqn/UiStrings.cs`: one new abstract string and its Japanese and English values, next to
  `DisplayRequiresWholeParagraph`.
- `tools/Test-CaretShapeAnchors.ps1` (written by Claude, already on the branch): the Word check of section 7. Codex
  does not change it.
- `docs/WORD-BEHAVIOR.md` "Shapes and their anchors" (written by Claude, already on the branch).
- `docs/DEVELOPMENT.md`: add `tools/Test-CaretShapeAnchors.ps1` to the command list under "Story conversion checks"
  (`powershell -ExecutionPolicy Bypass -File tools/Test-CaretShapeAnchors.ps1 -Configuration Release`) and a row to the
  tools table after `tools/Test-SidesetDialog.ps1`:
  `` | `tools/Test-CaretShapeAnchors.ps1` | Checks conversions next to text box anchors (see Story conversion checks) | ``
- README, Limitations, the bullet **Selections with non-text content** (README.md) / **文字以外を含む選択**
  (README.ja.md): append one line after the existing table-cell line, indented like it:
  - EN: `A display equation cannot be converted in a paragraph that holds the anchor of a text box or other floating shape: Word cannot show display math there. Anchor the shape to another paragraph first.`
  - JA: `テキストボックスなど浮動図形のアンカーがある段落では、別行立て数式に変換できません（Word がその段落では別行立て数式を表示できないため）。図形を別の段落に固定してから変換してください。`

## 4. Constraints

- Compatibility: net472, LangVersion 14; no new references or packages. No public API change.
- Do not modify: `CorrectEqn.Core` and its tests, generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`,
  `Properties/*`), signing settings in `CorrectEqn.csproj`, `CorrectEqn.Update`, the files Claude wrote (3.3).
- Conventions: `.editorconfig` and analyzers; English code and comments; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge stays in `CorrectEqn.Core`; the add-in only reads and writes Word. This change is Word-only.
  - `ReadmeConsistencyTests` (C1–C6) must stay green; the EN and JA lines are added together.
  - Release builds have no `DebugLog` output (`tools/Test-DebugLog.ps1`); new refusals log with `DebugLog.Write` like
    the existing ones (e.g. `"Refused: display math in a paragraph with a shape anchor"`).
- Word object-model facts this design relies on (docs/WORD-BEHAVIOR.md): `Range.ShapeRange` lists floating shapes
  anchored in the range, in the main text and headers, and is empty without an error in text boxes and notes;
  `Range.WordOpenXML` of a range without the paragraph mark omits anchored shapes, so the existing drawing check in
  `IsPlainText` does not see them.

## 5. Non-goals

- Moving anchors, or converting display math next to an anchor by any workaround.
- Inline shapes, tables, fields, other stories' behavior beyond the anchors found by `ShapeRange`.
- Changing `LatexMathLocator`, `CoversWholeParagraphs`, `ReadEquation` or the insertion code.
- Refactoring `LatexSelectionConverter` beyond the three changes.

## 6. Implementation freedom

- How the anchors are collected (one loop over `ShapeRange`), names of helpers, the exact `DebugLog` text.
- The string property's name.

## 7. Acceptance criteria

Codex cannot run Word; the Word cases are run by Claude with `tools/Test-CaretShapeAnchors.ps1` (Word must be
closed) after the build. "Kept" means: the number of shapes is unchanged and every anchor is still in the paragraph;
for a conversion, one undo restores the paragraph's text with no equation and keeps the shapes.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Cases First, BetweenAfter, BetweenBefore, Last, AfterCloser, BeforeOpener, Two, Header (3.2 table) | inline equation of the named math, the text before and after it unchanged, no message, shapes kept, one undo restores | R1, R2 | Word script |
| A2 | AfterAnchor, BetweenAnchorOpener, InsideMath, InsideMathFirst | the caret message; document and shapes unchanged | R2 | Word script |
| A3 | DisplaySelection | "Select text only."; document unchanged, text box not deleted | R2 | Word script |
| A4 | DisplayCaret, DisplaySelectionText, DisplayEnvironment | the new message; document and shapes unchanged | R3 | Word script |
| A5 | DisplayCaretText, SelectionOutside, SelectionInside, NoAnchor, DisplayNoAnchor | as in the 3.2 table (unchanged from today) | R4 | Word script |
| A6 | `tools/Test-StoryConversions.ps1`, `tools/Test-LabelAddition.ps1`, `tools/Test-SidesetDialog.ps1` | no FAIL line (unchanged) | R4 | Word script |
| A7 | Build, format, Core and Update tests, `tools/Test-DebugLog.ps1` | pass; no existing test changes | R4 | Automated |
| A8 | Word UI, the reported document `R:\word-is-nice.docx` (a copy), cursor in `$E=mc^2$`, convert; then Ctrl+Z | `$E=mc^2$` becomes an inline equation, the text box stays in place; undo restores the text | R1, R2 | Manual (human) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
# Word closed (the scripts start their own hidden Word); one powershell process per script (Test-SidesetDialog
# forces the Japanese strings and fails when another script already ran in the same process):
powershell -ExecutionPolicy Bypass -File tools/Test-CaretShapeAnchors.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-SidesetDialog.ps1 -Configuration Release
```

No UI tests (`Category=UI`) are affected. A8 is checked by the human after installing the build.

## 9. Open questions

- (none; Q1 decided by the human on 2026-12-13: the new message)
