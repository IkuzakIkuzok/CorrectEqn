# Keep a section break that ends the selection (issue #56)

- Status: Approved
- Task ID: 20261229-section-break
- Branch: agents/section-break

---

## 1. Objective

A paragraph that ends in a section break has the break as its mark: its last character is U+000C, and the break
holds the settings of the section it ends (orientation, start type, headers). When the selection ends with that
break, converting, pasting or inserting from the LaTeX editor replaces the break with the equation's paragraph, whose
`w:pPr` is copied without `w:sectPr` (`FlatOpcPackage.Create`, task 20261210-paragraph-restore). No message is
shown. The two sections become one, and the first takes the second's settings. Pasting over a selection that crosses
the break removes it the same way (S17); converting such a selection was refused in the probe only by the LaTeX error
the break causes (S16), and the editor opens on it (S27).

Probes in Word (`probes/section-break.ps1`) show the break is kept whenever it is outside the replaced range: with
only the text selected, at a caret, and when an equation in such a paragraph is replaced. A prototype
(`probes/prototype.diff.txt`) leaves a final break out of the range and refuses a range that crosses a break. It keeps
both sections in every case (`probes/result-current.txt`, `result-prototype.txt`; summary in `docs/WORD-BEHAVIOR.md`,
"Paragraphs that end in a section break").

Success means no conversion, paste or editor insertion removes a section break.

No earlier spec lists this as a limitation. Task 20261210-paragraph-restore checked a paragraph *before* a section
break; this task covers the paragraph that ends in it.

## 2. Requirements

- **R1 (final break kept):** When the selection's last character is a section break that ends its paragraph, the
  break is left out of the range the add-in replaces. This applies to converting the selection, Paste LaTeX, and
  inserting from the LaTeX editor.
  - The result is that of the same selection without the break: the same text, equations, caret and revisions.
  - Both sections keep their settings and their place.
  - Example: `$$x^2$$` followed by the break, selected with the break and converted, gives a display equation followed
    by the same break.
- **R2 (break alone):** A selection of only that break becomes a caret before it, as a selection of an end-of-cell
  mark alone does.
  - Example: with `$$x^2$$` before the break, converting gives the display equation, as with the caret after the
    closing `$$` (position 7, just before the break).
- **R3 (crossing a break refused):** A selection in the main text that spans two or more sections is not plain text.
  Conversion, Paste LaTeX and opening the LaTeX editor refuse it with the existing message "Select text only."
  (「文字列のみを選択してください。」). The document is not changed.
- **R4 (opening the editor on an equation's paragraph):** a selection of a display equation's whole paragraph that
  ends in a section break (the equation plus the break) opens the LaTeX editor on that equation, as the selection of
  the equation alone does. This follows from R1. Today it is refused with "Select text only.".
  - A display equation's whole paragraph with an ordinary paragraph mark stays refused, as today (S34).
  - By the code, a selection that ends at an end-of-cell mark is trimmed the same way before this check.
- **R5 (no other change):** Selections that end in any other character (a manual page break, also U+000C,
  included), carets, the replacement of an existing
  equation (apart from R4), and every story other than the main text behave as today.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API. Both changes are inside `CorrectEqn.Conversion.ConversionTarget` (internal).

```csharp
// Leaves a final section break out of a non-empty main-text range (R1, R2).
internal static void TrimSectionBreak(Word.Range range)
```

### 3.2 Behavioral contract

- **`TrimSectionBreak(range)`:** it does nothing unless all of these hold:
  - the range is not empty;
  - its story is the main text (`StoryType` `wdMainTextStory`);
  - the one-character range `[End − 1, End)` (a `Duplicate` with `SetRange`) has `Text` `"\f"`;
  - that character's `Paragraphs[1].Range.End` equals the range's `End`.

  It then sets the range's `End` to `End − 1`. A manual page break, also U+000C, is never trimmed: its paragraph
  always ends with `\r`. `InsertBreak(7)` gives the page break a paragraph of its own (`\f\r`), and a U+000C in
  `Range.Text` stays inside its paragraph (S36–S39, WORD-BEHAVIOR.md). The last condition is therefore the one that
  tells a section break from a page break.
- **Where it runs:** `CheckSelectionStory` calls it right after `TrimEndOfCellMark(range)`, before it returns null.
  - Every conversion, paste and editor check goes through `CheckSelectionStory`, so the trimmed range is the one
    they check, read and replace.
  - When the editor opens on no equation, `LatexEditorCommand.ReadConditions` sets
    `EditorConditions.CoversWholeParagraphs` from `ConversionTarget.CoversWholeParagraphs` of the untrimmed selection
    (`Selection.Range.Duplicate`). The value is the same as for the trimmed range: `CoversWholeParagraphs` checks
    the text up to the paragraph's `End − 1`, the position of the break. The probe's editor insertion over such a selection gives a display equation (S8; the probe could not
    print the internal property itself), and the editor opens on it (S28).
  - The doc comments of `CheckSelectionStory` ("Then trims an end-of-cell mark off the range") and
    `CheckInsertionTarget` ("Trims an end-of-cell mark off the range, as a conversion does") name the section break
    too.
- **`IsPlainText(range)`:** right after the existing first check, which returns false for an empty range or one
  holding equations, fields or shapes, it also returns false when the range's story is the main text and
  `range.Sections.Count > 1`.
  - Each existing caller then refuses with "Select text only.", as for other non-text content:
    `SelectionRefusal`, used by conversion, paste and the editor.
  - The caret search (`FindMathAtCaret`) also uses `IsPlainText`. Its range lies within one paragraph, so it never
    spans two sections.
  - Probed: `Sections.Count` is 1 for a range that ends at the break, with or without it (S18), 2 for a range that
    crosses it (S16, S17), and 1 for a header's and a footnote's whole range (S32).
- **Messages:** no new message. The refusal uses `UiStrings.SelectionNotPlainText` and the existing debug line
  "Refused: selection is not plain text".
- **Logging:** no new debug line. The existing "Resolved: range …" line shows the trimmed range.
- **Exceptions, threading:** unchanged. `TrimSectionBreak` runs on Word's thread like the other checks. A COM error
  from Word reaches the caller as from the other reads.

Observed results that the Word check of section 7 pins (prototype, `result-prototype.txt`). x² stands for Word's text
of the display or inline `x^2`: `` `r `` + U+1D465 + `` `r2`r ``.

| Case (probe) | Text after | Equations | Caret | Sections after |
|---|---|---|---|---|
| Convert `$$x^2$$` + break, selection 0–8 (S1) | x² + `\f` + `second` + `` `r `` | 1 display | 7–7 | [0–7 landscape, H1] [7–14 portrait, H2] |
| Convert `see $x^2$` + break, selection 4–10 (S2) | `see ` + x² + `\f` + `second` + `` `r `` | 1 inline | 10–10 | [0–11 landscape, H1] [11–18 portrait, H2] |
| Paste `$x$` over `abc` + break, 0–4 (S6) | U+1D465 + `\f` + `second` + `` `r `` | 1 display | 2–2 | [0–3 landscape, H1] [3–10 portrait, H2] |
| Paste `\TeX` over `abc` + break, 0–4 (S29) | `TEX` + `\f` + `second` + `` `r `` | 0 | 3–3 | [0–4 landscape, H1] [4–11 portrait, H2] |

### 3.3 Structure

- **Add-in:** only `CorrectEqn/Conversion/ConversionTarget.cs` changes. `FlatOpcPackage`, `InsertionState` and
  `LatexSelectionConverter` do not change.
- **Word check:** a new script `tools/word-checks/Test-SectionBreaks.ps1` with cases K1–K19 (section 7). It is built
  like `Test-PrimeSpacing.ps1`:
  - the same comment-based help (synopsis "Checks that section breaks survive conversion, paste and editor
    insertion in hidden Word (K1-K19).");
  - `-Configuration` and `-Case`;
  - `ConversionHarness.ps1`, `Invoke-Conversion` and `Invoke-Paste`, and `InsertFromEditor` with a constructed
    `EditorConditions`;
  - one new document per case, `FAIL:` lines, the closing count line and exit code 1 on failure.
- **`docs/DEVELOPMENT.md`:**
  - In "Story conversion checks", add
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-SectionBreaks.ps1 -Configuration Release`
    to the command block, after the `Test-TrackedParagraphEnd.ps1` line.
  - In "Project layout", add a row after the `Test-TrackedParagraphEnd.ps1` row:
    `` | `tools/word-checks/Test-SectionBreaks.ps1` | Checks that section breaks survive conversion, paste and editor insertion (see Story conversion checks) | ``
- **`docs/WORD-BEHAVIOR.md`:** the probes are already recorded ("Paragraphs that end in a section break"). Codex does
  not change it.
- **User guide**, in "Limitations", bullet "Selections with non-text content": add one line after the line on table
  cells.
  - `docs/USAGE.md`: `A selection cannot cross a section break. A section break at the end of the selection is kept.`
  - `docs/USAGE.ja.md`, after 「表のセル内の数式は変換できますが、セルをまたぐ範囲や表を含む範囲は変換できません。」:
    `セクション区切りをまたぐ範囲は変換できません。範囲の最後にあるセクション区切りはそのまま残ります。`
- **README:** no change.

## 4. Constraints

- **Compatibility:** no API, setting or message change.
- **Dependencies:** none added.
- **Do not modify:**
  - `CorrectEqn.Core` (`FlatOpcPackage` included);
  - the existing Word checks and the harness (`tools/harness/`);
  - `docs/WORD-BEHAVIOR.md`;
  - the probes and results under `.agents/tasks/` (this task's included);
  - past task specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English.
- **Design rules** (from DEVELOPMENT.md):
  - The add-in writes nothing to the document except the converted equation, the TeX and LaTeX logos, reference
    fields, label bookmarks and CorrectEqn's own field codes and results (the full list is in DEVELOPMENT.md,
    "Design rules"). Here it writes less: it no longer removes a section break.
  - Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from the
    converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges or
    the first story of that type.
  - A LaTeX editor session reads its conversion conditions once, when the editor opens: the macros and whether the
    selection covers whole paragraphs (`EditorConditions`). This task does not change when or from what they are read.
  - To remove exactly a range, set `Range.Text = ""`, never `Range.Delete`. This task removes nothing new.
- **Existing tests whose expectations change:** none expected.
  - Core does not change, so its tests are unaffected.
  - The existing Word checks select ranges that end before a paragraph's mark or at a `\r`, or carets. The only one
    that adds section breaks, `Test-StoryConversions.ps1` (`Header2`, `HeaderLinked`, `Footer2`), converts in the
    second section's header and footer, and in main-text ranges that lie inside one paragraph and do not reach its
    mark (the first paragraph without its mark, a `Find` result); its setup conversion runs before the break is
    added.
  - The full Word suite was not run against the prototype; the validation runs it on the implementation.

## 5. Non-goals

- Manual page breaks and column breaks inside a selection: they are text there and are replaced with it, as today.
- Issue #61 (a space selected with the LaTeX is deleted) and issues #65–#68 (content controls).
- `FlatOpcPackage.Create` keeps dropping `w:sectPr`: with the break outside the range, the replaced paragraph has none.
- No new message for a selection that crosses a section break.
- No other change in `ConversionTarget`: `TrimEndOfCellMark`, `FindMathAtCaret`, `CheckInsertionTarget` and the
  other checks stay as they are, apart from the two doc comments named in 3.2 (no merging of the two trims, no
  reordering of the existing checks).

**Later note (2026-12-30)**: The item "Issue #61 (a space selected with the LaTeX is deleted) and issues #65–#68 (content controls)": the issue #61 part is resolved in task 20261230-selected-space (issue #61). A conversion of a selection whose result is an inline equation, a reference or a logo now keeps the white space selected around the LaTeX; issues #65–#68 are not affected.

## 6. Implementation freedom

- The order of the conditions in `TrimSectionBreak`, and how the one-character range is made (within 3.2).
- The structure of `Test-SectionBreaks.ps1` helpers (document setup, state reading), within 3.3.

## 7. Acceptance criteria

Expected values are copied from the prototype's runs (`probes/result-prototype.txt`; S33–S35 from
`probes/result-prototype-2.txt`, S36–S41 from `probes/result-prototype-3.txt`; probe case in parentheses). Main's
results are in `probes/result-current.txt`, `-2.txt` and `-3.txt`.

### Word check (Automated, `tools/word-checks/Test-SectionBreaks.ps1`, run by Claude)

**Document of each case** (unless the row says otherwise), built as `New-Sections` in `probes/section-break.ps1`:
- `Content.Text` = the case's text;
- `InsertBreak` of the given type (2 = next page unless stated) at the end of that text;
- `second` after the break;
- (orientation is not set in K17–K19: Word reports a continuous section's start as 2 when the orientation of the
  section before it differs, S40, S41);
- section 1 `PageSetup.Orientation` 1 (landscape) and primary header `H1`;
- section 2's primary header unlinked (`LinkToPrevious` false), with text `H2`.

Unless the row says otherwise, "section 2" keeps its default portrait orientation (0) and start type 2.
"Track Changes on" means `Document.TrackRevisions = $true` set after the document is built, before the selection
(as in the probe).

**Operations** use the harness functions of 3.3 (`tools/harness/ConversionHarness.ps1`). "Select a–b;
`Invoke-Conversion`" is `Invoke-Conversion` on `Document.Range(a, b)`; "Select a–b; `Invoke-Paste '<text>'`" is
`Invoke-Paste` on that range with that text, and "Paste returns" is `$script:HarnessPasteResult`. Both select the
range themselves. For `InsertFromEditor` and `CheckEditorTarget`, the range is selected first with `Range.Select()`.

**Checked after each operation:**
- the messages (none unless stated);
- `Content.Text`;
- the count and `OMath.Type` of `Document.OMaths`;
- `Selection.Start` / `End`;
- for each section: `Range.Start`, `Range.End`, `PageSetup.Orientation`, `PageSetup.SectionStart` and the primary
  header's text without `\r`.

"Sections as before" means the values read before the operation. **K1 result** means:
- text x² + `\f` + `second` + `` `r `` (x² as in 3.2);
- 1 display equation (`Type` 0), selection 7–7;
- sections [0–7, landscape, start 2, `H1`] and [7–14, portrait, start 2, `H2`].

"Undo restores" means `Document.Undo(1)` brings back the text and the sections read before the operation.

| ID | Case (probe) | Operation | Expected | Req. |
|----|--------------|-----------|----------|------|
| K1 | `$$x^2$$` (S1) | Select 0–8 (text and break); `Invoke-Conversion` | K1 result; undo restores | R1 |
| K2 | `see $x^2$` (S2) | Select 4–10; `Invoke-Conversion` | Text `see ` + x² + `\f` + `second` + `` `r ``; 1 inline equation (`Type` 1); selection 10–10; sections [0–11 landscape `H1`] [11–18 portrait `H2`]; undo restores | R1 |
| K3 | `abc` (S5) | Select 0–4; `Invoke-Paste '$$x^2$$'` | Paste returns True; K1 result; undo restores | R1 |
| K4 | `abc` (S6) | Select 0–4; `Invoke-Paste '$x$'` | Paste returns True; text U+1D465 + `\f` + `second` + `` `r ``; 1 equation, `Type` 0; selection 2–2; sections [0–3 landscape `H1`] [3–10 portrait `H2`] | R1 |
| K5 | `abc` (S8) | Select 0–4; `InsertFromEditor` with `x^2`, replacing false, conditions (covers whole paragraphs true, `LatexMacros.Empty`) | Returns True; K1 result | R1 |
| K6 | `abc` (S29) | Select 0–4; `Invoke-Paste '\TeX'` | Paste returns True; text `TEX` + `\f` + `second` + `` `r ``; no equation; selection 3–3; sections [0–4 landscape `H1`] [4–11 portrait `H2`] | R1 |
| K7 | `$$x^2$$`, even-page break (type 4) (S14) | Select 0–8; `Invoke-Conversion` | K1 result, except section 2 has start 3 | R1 |
| K8 | `$$x^2$$`, Track Changes on (S23) | Select 0–8; `Invoke-Conversion`; then `Revisions.AcceptAll()` | After conversion: text x² + `$$x^2$$` + `\f` + `second` + `` `r ``; 1 equation, `Type` 1; selection 14–14; 2 revisions; sections [0–14 landscape `H1`] [14–21 portrait `H2`]. After accepting: text and sections as in the K1 result, 1 equation, `Type` 0, selection 7–7 | R1 |
| K9 | `abc`, Track Changes on (S24) | Select 0–4; `Invoke-Paste '$x$'`; then `Revisions.AcceptAll()` | Paste returns True. After paste: text U+1D465 + `abc` + `\f` + `second` + `` `r ``; 1 equation, `Type` 1; selection 2–2; sections [0–6 landscape `H1`] [6–13 portrait `H2`]. After accepting: text U+1D465 + `\f` + `second` + `` `r ``; 1 equation, `Type` 0; selection 2–2; sections [0–3 landscape `H1`] [3–10 portrait `H2`] | R1 |
| K10 | `$$x^2$$` (S15) | Select 7–8 (the break alone); `Invoke-Conversion` | K1 result | R2 |
| K11 | `x` (S16) | Select 0 to `Content.End`; `Invoke-Conversion` | Message `Select text only.`; text, selection (0–9) and sections as before; no equation | R3 |
| K12 | `abc` (S17) | Select 0–7; `Invoke-Paste 'x'` | Paste returns False; message `Select text only.`; text, selection (0–7) and sections as before | R3 |
| K13 | `abc` (S27, S28) | Select 0–7, then `CheckEditorTarget` on a `Duplicate` of the selection; then select 0–4 and the same | First: returns `Select text only.`; second: returns null | R3, R1 |
| K14 | `$$x^2$$` (S25) | Select 0–8; `Invoke-Conversion`; save as .docx (format 16) in a temporary folder, close, reopen; select the collapsed range at the equation's `Range.End`; `Selection.TypeText('t')`; `Selection.TypeBackspace()` | After reopening: text and sections as in the K1 result, 1 equation, `Type` 0, selection 0–0. After typing: selection 8–8; section 1 ends at 9 and `Range(End − 1, End)` of section 1 is `\f`; 2 sections; the text is not compared (the probe did not read the two UTF-16 units Word stored for the typed `t`). After Backspace: text and sections as in the K1 result, selection 6–6. The temporary file is deleted | R1 |
| K15 | `$$x^2$$` (S33) | Select 0–7 (`$$x^2$$` alone); `Invoke-Conversion`; select 0–7 again (the equation and the break); `CheckEditorTarget` on a `Duplicate` of the selection, reading its `equation` out argument | Returns null; the equation's `Range` is 0–6 and its `Type` 0 | R4 |
| K16 | `$$x^2$$` followed by `` `r `` and `second`, no section break (S34) | Select 0–7; `Invoke-Conversion`; select the first paragraph's whole range (0–7); `CheckEditorTarget` as in K15 | Returns `Select text only.`; the `equation` argument is null | R4, R5 |
| K17 | Not `New-Sections`: `Content.Text` `$$x^2$$`, `InsertBreak(7)` (manual page break) at 7, `second` at the end; this gives paragraphs 0–8 `$$x^2$$` + `` `r ``, 8–10 `\f` + `` `r `` and 10–17 `second` + `` `r ``, and one section (S38) | Select 0–9 (ending with the page break character, without its mark); `Invoke-Conversion` | Not trimmed, as on main: text x² + `` `r `` + `second` + `` `r `` (the page break is replaced with the selection); 1 display equation; selection 7–7; one section [0–14] | R5 |
| K18 | Not `New-Sections`: `Content.Text` `abc` + U+000C + `second` (a page break inside the paragraph); one paragraph, one section (S37) | Select 0–4 (`abc` and the page break); `Invoke-Paste '$y$'` | Not trimmed, as on main: paste returns True; text U+1D466 + `second` + `` `r ``; 1 inline equation; selection 2–2; one section [0–9] | R5 |
| K19 | `$$x^2$$`, continuous break (type 3); section 2 `PageSetup.SectionStart` set to 0 (continuous); section 1 `PageSetup.LeftMargin` 144 instead of landscape, headers `H1` / `H2` as usual (S41) | Select 0–8; `Invoke-Conversion`; then save as .docx (format 16) in a temporary folder, close and reopen | After conversion and after reopening: text x² + `\f` + `second` + `` `r ``; 1 display equation; sections [0–7, start 2, left margin 144, `H1`] and [7–14, start 0, left margin as read before the conversion, `H2`]; undo restores (checked before saving, followed by `Redo(1)`). The temporary file is deleted | R1 |

- Messages are compared as `Test-PasteLatex.ps1` does: the line the harness records, caption included
  (`CorrectEqn: Select text only.` for "Message `Select text only.`"). K13 and K16 compare the string
  `CheckEditorTarget` returns, which has no caption. `CheckEditorTarget` and `InsertFromEditor` run by reflection in
  the check's own process, where `UiStrings` falls back to English (the note in `Test-PasteLatex.ps1`);
  `Test-PasteReplace.ps1` also calls `UiStrings.UseForTests($false)` there, which the new check may do too.
- On main (`result-current.txt`): K1–K7, K12 and K14 fail (the sections become one); K8 and K9 fail after accepting
  all revisions (one section remains; K8 also has 3 revisions and an extra paragraph right after the conversion);
  K10 fails with the message "No LaTeX is selected." and the break still selected; K11 fails with the LaTeX error
  "This symbol or command is not allowed here."; K13's first part returns null; K15 returns `Select text only.` (`result-current-2.txt`). K16, K17 and K18 pass on main; K19 fails (one section
  remains, with start 0 and the default left margin; `result-current-3.txt`).

### Review case (Claude)

| ID | Check | Req. |
|----|-------|------|
| A1 | `TrimSectionBreak` checks exactly the conditions of 3.2 and runs after `TrimEndOfCellMark`. `IsPlainText` adds only the main-text `Sections.Count > 1` check. The two doc comments name the section break. The DEVELOPMENT.md and USAGE texts match 3.3 | R1–R5 |
| A2 | Every existing Word check of DEVELOPMENT.md "Story conversion checks" and the Core and Update tests pass unchanged in section 8 (selections that end in other characters, carets, equation replacement, other stories) | R5 |

### Manual case

**Common start:** close Word. With the Office display language Japanese, start Word with a blank document. Set the
input mode to half-width alphanumeric (any way). Show the formatting marks (any way, e.g. 「ホーム」 tab, 「編集記号の
表示/非表示」).

**Common end:** close Word without saving.

Step 6 is the selection a user makes with the keyboard. Its COM equivalent (`Selection.HomeKey(6)`, then
`Selection.MoveDown(4, 1, 1)`, a paragraph extended) selects 0–8, the text and the break; converting it on main leaves
one section, and on the prototype both (S35, `result-current-2.txt`, `result-prototype-2.txt`). The break's label
text was not read in the probe.

| ID | Steps (after the common start) | Expected result | Req. | Verification |
|----|--------------------------------|-----------------|------|--------------|
| M1 | 1. Type `$$x^2$$` in the document. 2. In the ribbon, 「レイアウト」 tab, click 「区切り」, then 「次のページから」. 3. Type `second` (the caret is on page 2). 4. Press Ctrl+Home. 5. In the ribbon, 「レイアウト」 tab, click 「印刷の向き」, then 「横」. 6. Press Ctrl+Home, then Ctrl+Shift+↓. 7. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX → 数式」. | Before step 7: the selection highlight covers `$$x^2$$` and the line 「セクション区切り (次のページから)」. After step 7: no message box; page 1 holds the display equation x² followed by the line 「セクション区切り (次のページから)」; page 1 is wider than it is tall; `second` is on page 2, which is taller than it is wide. | R1 | Manual |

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
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release
# every command of DEVELOPMENT.md "Story conversion checks", Test-SectionBreaks.ps1 included
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`, and nothing that needs MSBuild or Word.
- Claude runs the rest. Word must be closed for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1` and the Word checks, Claude
  asks the human for a standing task not to type and not to start Word until Claude reports the end.
- The last two commands restore the normal add-in build.
- M1 is run by the human on the normal build, after the automated validation.

## 9. Open questions

-
