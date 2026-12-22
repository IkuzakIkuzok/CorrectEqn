# Keep the space after an inline equation that ends with a prime (issue #21)

- Status: Approved
- Task ID: 20261222-prime-trailing-space
- Branch: agents/prime-trailing-space

---

## 1. Objective

When an inline equation ends with a prime, the space after it is lost. For example, converting `$f'$` in
`see $f'$ here` gives `see 𝑓′here`. This happens both when converting a selection and when inserting from the
editor.

- **Cause** (`probes/insertxml-space.ps1`, `probes/mark-removal.ps1`; WORD-BEHAVIOR.md, rows of this task):
  - `Range.InsertXML` keeps the space, but adds a paragraph mark after the equation.
  - `InsertionState` removes that mark with `Range.Delete`. Word's smart spacing (`Options.SmartCutPaste`, on by
    default) then removes the space as well when the character before the mark is U+2032 or U+2033.
  - Removing the mark with `Range.Text = ""` keeps the space. `PrepareReplacement` already removes text this way, for
    the same reason.

Success means:
- the text after a converted or inserted equation is unchanged, whatever the equation's last character;
- every existing Word check passes unchanged.

## 2. Requirements

- **R1:** After converting or inserting an inline equation, the text that followed the LaTeX source (or the caret)
  is unchanged: no space, one space or two spaces stay as they were. This holds in the main text, a footnote and a table cell, with Track Changes off
  or on, for conversion of a selection and for insertion from the editor.
- **R2:** One Undo still restores the text from before the conversion. With Track Changes on, the number of
  revisions is unchanged (2 for each probe case).
- **R3:** Every other result of conversion and insertion is unchanged. All existing Word checks pass with no change
  to their expectations.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

- `InsertionState` removes paragraph marks by setting the range's text to `""`, never by `Range.Delete`. This covers
  two places:
  - `RemoveExtraParagraphMark`, which removes the mark `InsertXML` leaves after an inline or display equation;
  - in `Insert`, the removal of the temporary paragraph's mark for an inline equation in a note.
- Each place gets a comment giving the reason, in the words of the existing comment in `PrepareReplacement`
  ("Range.Delete applies Word's smart spacing to adjacent text.").
- The checks after each removal stay the same, including the paragraph count check that throws
  `InvalidOperationException`.
- Exceptions, Undo records and Track Changes handling are unchanged.

### 3.3 Structure

- **Code:** only `CorrectEqn/Conversion/InsertionState.cs` changes.
- **New Word check:** `tools/word-checks/Test-PrimeSpacing.ps1`, in the style of `Test-EditorReadBack.ps1`:
  - hidden Word through the harness;
  - one new document per case, closed without saving;
  - `FAIL` lines, a closing line `== <n> cases, <m> failed[: ids]`, exit code 1 on failure, and a `-Case` parameter
    that also accepts `P1,P2` as one string.
  - Conversions use the harness's `Invoke-Conversion` on the range of `$…$`.
  - Editor insertions use `InsertFromEditor` by reflection, with `EditorConditions(false, LatexMacros.Empty)`. They
    never read `macros.tex`.
  - **Precondition:** the result depends on Word's smart spacing (`Options.SmartCutPaste`), a per-user option that
    the hidden Word shares with the user's Word. The script reads it right after starting the harness and never
    changes it. If it is not True, the script prints
    `PRECONDITION: Options.SmartCutPaste is False; turn on "Use smart cut and paste" in Word's options and rerun`,
    runs no case and exits with code 1, because with it off the cases pass even without the fix. The closing count
    line is not printed then.
- **`docs/DEVELOPMENT.md`:**
  - In "Story conversion checks", add after the `Test-EditorReadBack.ps1` line:
    `powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PrimeSpacing.ps1 -Configuration Release`
  - In the file table, add after the `Test-EditorReadBack.ps1` row:
    `| \`tools/word-checks/Test-PrimeSpacing.ps1\` | Checks that the space after an inline equation ending with a prime
    survives conversion and insertion (see Story conversion checks) |`
  - In "Design rules", add after the `OmmlLatexWriter` bullet:
    > - To remove exactly a given range in Word, text or paragraph marks, without changing the text around it, set
    >   `Range.Text = ""`. `Range.Delete` applies Word's smart spacing (`Options.SmartCutPaste`) and can also remove
    >   a space next to the range, for example after an equation ending with a prime (see WORD-BEHAVIOR.md).
- **User documents:** no change.

## 4. Constraints

- **Compatibility:** no API change.
- **Dependencies:** none added.
- **Do not modify:**
  - `CorrectEqn.Core`;
  - any other add-in file than `InsertionState.cs`;
  - the existing Word checks and the harness;
  - `.githooks/` and `.claude/settings.json`.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`.
- **Design rules** (from DEVELOPMENT.md): code and comments are in English.
- **Existing tests:**
  - No Core or Update test covers `InsertionState`, which needs Word.
  - With a prototype of 3.2, all 11 existing Word checks passed unchanged on 2026-12-22:
    - Story conversions (300 cases), Tracked revisions, Label addition (11), Label rename (11), Sideset dialog,
      Caret and shape anchors (21), Paste LaTeX (36), Unavailable documents (6), Editor comments (5), Editor
      conditions (11), Editor read-back (12);
    - the build was test automation, from main 74e0e27 plus the prototype.

## 5. Non-goals

- Other `Delete` calls (`EquationLabelView` deletes a bookmark, not text).
- Word's smart spacing anywhere else, and the user's `Options.SmartCutPaste`, which is never read or changed.
- Conversion in comments, which is refused before any edit.

## 6. Implementation freedom

- Whether both places share a helper; its name.
- How the Word check builds each case, within 3.3 and section 7.

## 7. Acceptance criteria

All expected values come from two probes, each run with the current code and with the prototype of 3.2:
- `probes/prime-space.ps1` (P1–P10): `result-prime-space-current.txt`, `result-prime-space-prototype.txt`;
- `probes/prime-space-gaps.ps1` (P11–P16): `result-prime-space-gaps-current.txt`,
  `result-prime-space-gaps-prototype.txt`.

All runs used a test-automation build in hidden Word with `Options.SmartCutPaste` True.

**Notation:**
- `_` is a space and `<P>` a paragraph mark.
- 𝑓 is U+1D453, 𝑏 is U+1D44F, ′ is U+2032, ″ is U+2033.
- "Math text" is what `Range.Text` returns for the equation. For `x^{-1}+f'` it is `<P>𝑥<P>−1<P>+𝑓′`, with U+1D465
  and U+2212.

**Placements:**

| Placement | Setup | Action | Story text compared |
|-----------|-------|--------|---------------------|
| main | `$doc.Content.Text = "see $<src>$<gap>here\rend"` (`<gap>` is one space unless the row says otherwise) | `Invoke-Conversion` on the range of `$<src>$` (4 to 6 + length) | `$doc.Content.Text` |
| tracked | as main, then `$doc.TrackRevisions = $true` | as main | as main, and `$doc.Revisions.Count` |
| editor | `"see <gap>here\rend"` (`<gap>` is one space unless the row says otherwise), caret at 4 | `InsertFromEditor(app, "$<src>$", false, (false, Empty))` returns true with no message | `$doc.Content.Text` |
| footnote editor | `"body\rend"`, a footnote added at 4 with text `see <gap>here`, caret at the footnote's position 4 | as editor | the footnote's `Range.Text` |
| footnote | `"body\rend"`, a footnote added at 4 with text `see $<src>$ here` | `Invoke-Conversion` on `$<src>$` in the footnote | the footnote's `Range.Text` |
| cell | a 1×2 table before `end`, cell (1,1) text `see $<src>$ here` | `Invoke-Conversion` on `$<src>$` in the cell | the cell's `Range.Text` |

For every case:
- the action reports no message;
- after it, the story text equals the expected text;
- then, with `TrackRevisions` set to false, one `$doc.Undo(1)` gives the story text from before the action.

| ID | Source | Placement | Expected story text after the action | Today | Req. |
|----|--------|-----------|--------------------------------------|-------|------|
| P1 | `f'` | main | `see_𝑓′_here<P>end<P>` | `see_𝑓′here<P>end<P>` | R1, R2 |
| P2 | `f''` | main | `see_𝑓″_here<P>end<P>` | space lost | R1, R2 |
| P3 | `x^{-1}+f'` | main | `see_` + math text + `_here<P>end<P>` | space lost | R1, R2 |
| P4 | `f'` | tracked | `see_𝑓′$f'$_here<P>end<P>`, 2 revisions | same | R2, R3 |
| P5 | `f'` | editor | `see_𝑓′_here<P>end<P>` | space lost | R1, R2 |
| P6 | `f''` | editor | `see_𝑓″_here<P>end<P>` | space lost | R1, R2 |
| P7 | `f'` | footnote | `see_𝑓′_here` | `see_𝑓′here` | R1, R2 |
| P8 | `f'` | cell | `see_𝑓′_here<P>` | `see_𝑓′here<P>` | R1, R2 |
| P9 | `f` | main | `see_𝑓_here<P>end<P>` | same | R3 |
| P10 | `f'b` | footnote | `see_𝑓′𝑏_here` | same | R3 |
| P11 | `f'` | main, no gap | `see_𝑓′here<P>end<P>` | same | R1 |
| P12 | `f'` | main, gap of two spaces | `see_𝑓′__here<P>end<P>` | same | R1 |
| P13 | `f'` | editor, no gap (`see here`) | `see_𝑓′here<P>end<P>` | same | R1 |
| P14 | `f'` | editor, gap of two spaces (`see   here`) | `see_𝑓′__here<P>end<P>` | same | R1 |
| P15 | `f'` | footnote editor | `see_𝑓′_here` | `see_𝑓′here` | R1, R2 |
| P16 | `f` | footnote editor | `see_𝑓_here` | same | R3 |

Smart spacing removes a single space only, so P11–P14 hold today too. They guard against a fix that adds or
removes spaces itself.

In the footnote cases, the footnote has a single paragraph, so the conversion adds and removes a temporary paragraph
(the second place in 3.2).

### Manual case (Word)

**Common start:** close every Word window, start Word and open a new blank document.

**Common end:**
1. If the editor is open, press **Esc** in it and, when asked, **はい**.
2. If the case turned on 編集記号 and they were off at the start, press **ホーム → 段落 → 編集記号の表示/非表示**
   (¶) once more to turn them off.
3. Close Word and choose **保存しない**.

| ID | Steps | Expected result | Req. | Verification |
|----|-------|-----------------|------|--------------|
| M1 | If 編集記号 are not shown (no ¶ at the end of the empty paragraph), press **ホーム → 段落 → 編集記号の表示/非表示** (¶) in the ribbon once. In the document type `see  here` (two spaces between the words) and click between the two spaces. Press **挿入 → LaTeX → LaTeX エディタ** in the ribbon, type `$f'$` in the editor's text box (no clicking first) and press **Ctrl+Enter** | The editor closes. The line shows `see`, one space mark `·`, the equation 𝑓′, one space mark `·`, `here`, then `¶`. There is exactly one `·` between the equation and `here`, not none | R1 | Manual |

Review case (Claude):

| ID | Check | Req. |
|----|-------|------|
| A1 | Both mark removals in `InsertionState` set `Text = ""` with the reason in a comment; no other behaviour changes; DEVELOPMENT.md text and rows match 3.3 | R1–R3 |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
```

Then run every Word check listed in DEVELOPMENT.md "Story conversion checks", including the new
`Test-PrimeSpacing.ps1`. Each must end with exit code 0. Then:

```sh
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

Before the change, `Test-PrimeSpacing.ps1` must fail on exactly P1–P3, P5–P8 and P15. Claude runs it once against the current
code, with only the script added.

- Codex cannot run MSBuild or Word; Claude runs those with Word closed.
- The human checks M1 in Word on the final normal Release build.

## 9. Open questions

-
