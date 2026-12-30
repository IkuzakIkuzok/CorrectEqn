# Refuse a selection inside a hidden field code instead of failing (issue #81)

- Status: Approved
- Task ID: 20261230-field-code-selection
- Branch: agents/field-code-selection

---

## 1. Objective

A selection inside a field's code, while the code is hidden, makes the conversion fail with "An unexpected error
occurred during conversion." (issue #81). Word cannot give the XML of such a range (`Range.WordOpenXML` throws
COMException 0x800A172A), and `ConversionTarget.IsPlainText` reads that XML before its check for fields that touch the
selection. Paste LaTeX and the editor's insertion fail the same way, and so does opening the editor, whose target check
calls the same method. A user reaches this state with Alt+F9 alone: show field codes, select part of a code, hide
field codes again; the selection stays inside the hidden code.

Probes in Word 16.0.20729 (`probes/field-code.ps1`; results `probes/result-current.txt` on a test automation build of
main at d408a18, whose `IsPlainText` is the same as at 13f9d6e, and `probes/result-prototype.txt` on the prototype
`probes/prototype.diff.txt`; `docs/WORD-BEHAVIOR.md`, "A selection inside a field's code"). The prototype was built
on 13f9d6e; the two results differ in the control case F14 (a display equation in the prototype, an inline one on
main) because d408a18 predates #82 (13f9d6e), not because of the prototype.

Success means: every selection that touches a field is refused with the existing "Select text only." message, with
the code hidden as with it shown, and no operation shows the unexpected-error message for it.

No earlier spec lists this as a limitation.

## 2. Requirements

- R1: A conversion of a non-empty selection inside a field's hidden code (part of it or all of it) shows exactly the
  message `CorrectEqn: Select text only.` and leaves the document, the equations and the selection unchanged.
- R2: Paste LaTeX and the editor's insertion with such a selection return false and show exactly that message; the
  document is unchanged.
- R3: The editor's target check (`ConversionTarget.CheckEditorTarget`, run when the editor opens) and the paste target
  check (`CheckPasteTarget`) return `Select text only.` for such a selection, without throwing and without showing a
  message.
- R4: Everything else is unchanged: `IsPlainText` returns the same value as today for every range for which it does
  not throw today. In particular the same selections with field codes shown (Alt+F9) or with the field's own code
  shown (Shift+F9) are refused with the same message, a caret inside a code gives the messages it gives today, and a
  selection that touches no field converts as today.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None. No signature changes.

### 3.2 Behavioral contract

`ConversionTarget.IsPlainText(Word.Range range)` reads the range's XML (`range.WordOpenXML`, to find drawings, VML
pictures and embedded objects) only after its checks of the enclosing paragraphs' fields, tables and equations. The
order of its checks becomes:

1. the existing first checks, unchanged: empty range, `OMaths`, `Fields`, `InlineShapes`, `ShapeRange`, more than one
   section in the main text, and the table and end-of-cell checks;
2. the enclosing paragraphs (`range.Duplicate` expanded with `Expand(wdParagraph)`): a field whose span from
   `Code.Start - 1` to `Result.End + 1` intersects the range, a table that intersects it (unless the range is inside
   one cell), an equation that intersects it; any of them returns false, as today;
3. the XML check: `drawing`, `pict` or `object` in the body returns false, as today;
4. `range.Text is not null`, as today.

A one-line code comment above the XML read says why it comes after the paragraph checks (Word cannot give the XML of
a range inside a hidden field code).

Every check returns false and nothing else, so the order changes no result; it only keeps the XML read away from a
range that touches a field. No exception is caught: a range that touches no field reads its XML as today.

- Exceptions: none new. The COMException of a hidden field code no longer occurs, because the field check returns
  first.
- Null / empty: unchanged.
- Thread safety, ownership, async: unchanged (Word's thread, as today).

### 3.3 Structure

- `CorrectEqn/Conversion/ConversionTarget.cs`: `IsPlainText` only, as 3.2.
- New check `tools/word-checks/Test-FieldCodeSelection.ps1`, built like `tools/word-checks/Test-SelectedSpace.ps1`:
  the same `param` block (`-Configuration`, `-Case`), `ConversionHarness.ps1`, one hidden Word, one new document per
  case, `FAIL:` lines, the summary line `== N cases, M failed` and exit code 1 on a failure. Its synopsis:
  `Checks that a selection inside a field's code, hidden or shown, is refused as not plain text, in hidden Word (C1-C11).`
  It holds the cases of section 7. The editor insertion and the target checks (`CheckEditorTarget`,
  `CheckPasteTarget`) are called through reflection on the add-in assembly, as `Test-EditorConditions.ps1`
  (`InsertFromEditor`, `EditorConditions`) and `Test-SectionBreaks.ps1` (`CheckEditorTarget`, with the `out` argument
  read back from the argument array) do.
- `docs/DEVELOPMENT.md`:
  - "Story conversion checks": after the line of `Test-SelectedSpace.ps1`, add
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-FieldCodeSelection.ps1 -Configuration Release`.
  - The file table: after the row of `Test-SelectedSpace.ps1`, add
    ``| `tools/word-checks/Test-FieldCodeSelection.ps1` | Checks that a selection inside a field's code is refused as not plain text (see Story conversion checks) |``.
- No user guide change: the guide does not describe this message per case, and the behaviour it describes (a selection
  must be plain text) does not change.

## 4. Constraints

- **Compatibility:** no public API, setting or message text change.
- **Dependencies:** none added.
- **Do not modify:** Core (`CorrectEqn.Core`, its tests); add-in files other than `ConversionTarget.cs`, and in it
  anything but `IsPlainText`; existing checks, the harness and their helpers (`tools/`), apart from the new file;
  in `docs/DEVELOPMENT.md` anything but the two lines of 3.3; `docs/USAGE*.md`; the probes and results under
  `.agents/tasks/`, `docs/WORD-BEHAVIOR.md` and past specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. A check script is read by Windows PowerShell 5.1 as ANSI without a BOM: keep it ASCII. Pass a negative
  number to a PowerShell function in parentheses (`(-1)`).
- **Word settings:** `View.ShowFieldCodes` is a view setting that Word keeps for later sessions. A case that sets it
  saves its value first and restores it in `finally`, failed or not; the same for `Field.ShowCodes` (the document is
  closed without saving, but restore it anyway).
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in
    only handles the selection, insertion, undo, field update, and messages." The change is selection handling in the
    add-in.
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
    or the first story of that type." `IsPlainText` keeps reading `range.Duplicate` expanded to its paragraphs.
- **Existing tests whose expectations change:** none. Every Word check of DEVELOPMENT.md "Story conversion checks",
  `Test-EditorTextBox.ps1` and `Test-TestAutomation.ps1 -Expect Present` ran on a test automation build of the
  prototype (`probes/suite-prototype.log`, Word 16.0.20729): all passed. `Test-EditorWindow.ps1`,
  `Test-ConversionHarness.ps1` and `Test-MessageRecorder.ps1` are not in that log; none of them calls `IsPlainText` in
  Word. Core is not changed.

## 5. Non-goals

- Catching COMExceptions from `WordOpenXML` in general, or other reads that might fail in other unusual ranges: only
  the order is changed.
- The caret inside a code (F8, F9, F11): its messages ("No equation to convert was found at the cursor.", "Cannot paste
  inside an equation or a field.") stay as they are.
- A more specific message for a selection in a field: the existing "Select text only." is kept.
- Issue #80 and the content-control issues (#65–#68).

**Later note (2026-12-31)**: the Non-goals item on issue #80: a main text with a page break that ends its paragraph is now refused with a message before any `Revisions` read in task 20261230-page-break-revisions (issue #80); the content-control issues are not affected.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- The wording of the code comment of 3.2 (one line).
- Helper functions inside the new check script, and their names.

## 7. Acceptance criteria

Expected values are copied from `probes/result-prototype.txt` (the prototype) and checked against
`probes/result-current.txt` (main). Probe cases: C1 F3, C2 F5, C3 F16, C4 F1, C5 F10, C6 F12, C7 F17, C8 F4, C9 F15,
C10 F8, C11 F11. The probe read C6's conditions from the selection (`ReadConditions`); `InsertFromEditor` refuses the
target before it reads the conditions, so the explicit conditions of C6 give the same result. C7's null `equation` is
not in the probe's output: `CheckInsertionTarget` sets it to null first and assigns an equation only when one in the
paragraph encloses or matches the selection, or for a caret.

"The PAGE document" means: `Content.Text` set to `see  here`, then `Fields.Add(Range(4, 4), 33)` (a `PAGE` field).
Its code is 5–27 (` PAGE  \* MERGEFORMAT `), its result 28–29 (`1`), and `Content.Text` with field codes hidden is
`see 1 here¶` (`¶` is U+000D). Read the code's positions from `Fields.Item(1).Code` and assert them (5–27) before
selecting, so that a change in Word's field layout fails the setup, not the expectation.

"Field codes hidden" means: the case sets `ActiveWindow.View.ShowFieldCodes` to false (saving its value first and
restoring it as section 4 requires), so that the result does not depend on the value Word kept from an earlier
session; `Fields.Item(1).ShowCodes` is false unless the case sets it.

"Convert" means the harness's `Invoke-Conversion` on the selection's range. The cases that call the add-in in the
PowerShell process (C6, C7) first set its strings to English with `UiStrings.UseForTests($false)`, as
`Test-SectionBreaks.ps1` does.

"Refused" means: the operation's messages are exactly the one message given; `Content.Text`, read with
`ShowFieldCodes` and `Fields.Item(1).ShowCodes` both false (C8 and C9 set the one they changed back to false first),
equals `see 1 here¶` (C4: as before the operation); `OMaths.Count` is 0; `Fields.Count` is 1; the selection is
unchanged (C8 and C9 read it right after the operation, before they hide the code again: the probe saw the selection
stay after `ShowFieldCodes` was set back to false (F16), but not after `ShowCodes` was).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | The PAGE document; field codes hidden; 6–9 selected (`PAG`, inside the code); convert | Refused with `CorrectEqn: Select text only.` (Main: "An unexpected error occurred during conversion.") | R1 | Automated (Word) |
| C2 | The PAGE document; field codes hidden; the whole code 5–27 selected; convert | Refused with `CorrectEqn: Select text only.` (Main: the unexpected error) | R1 | Automated (Word) |
| C3 | The PAGE document; `ActiveWindow.View.ShowFieldCodes` set true, 6–9 selected, `ShowFieldCodes` set false again (the selection stays 6–9: assert it); convert | Refused with `CorrectEqn: Select text only.` (Main: the unexpected error) | R1 | Automated (Word) |
| C4 | `Content.Text` `Intro¶text¶  \[x\]  ¶b`; paragraph 1 style -2 (Heading 1); the caret at the end of paragraph 2's text; `Selection.InsertCrossReference(1, -1, 1)` (a `REF` field to the heading; code 11–30: assert it); field codes hidden; 13–18 selected; convert | Refused with `CorrectEqn: Select text only.`; `Content.Text` as before the conversion (Main: the unexpected error) | R1 | Automated (Word) |
| C5 | The PAGE document; field codes hidden; 6–9 selected; Paste LaTeX of `$y$` (harness `Invoke-Paste`) | Paste result false; refused with `CorrectEqn: Select text only.` (Main: false, the unexpected error) | R2 | Automated (Word) |
| C6 | The PAGE document; field codes hidden; 6–9 selected; `InsertFromEditor(Word, '$y$', false, EditorConditions(false, LatexMacros.Empty))` | Result false; refused with `CorrectEqn: Select text only.` (Main: false, the unexpected error) | R2 | Automated (Word) |
| C7 | The PAGE document; field codes hidden; 6–9 selected; `CheckEditorTarget(Selection.Range.Duplicate, out equation)`, then `CheckPasteTarget(Selection.Range.Duplicate, out equation)` | Each returns `Select text only.`; the `equation` argument is null after each; no message is shown (Main: each throws COMException 0x800A172A) | R3 | Automated (Word) |
| C8 | The PAGE document; `ShowFieldCodes` set true (restored at the end); 6–9 selected; convert | Refused with `CorrectEqn: Select text only.` (Main: the same) | R4 | Automated (Word) |
| C9 | The PAGE document; field codes hidden; `Fields.Item(1).ShowCodes` set true; 6–9 selected; convert | Refused with `CorrectEqn: Select text only.` (Main: the same) | R4 | Automated (Word) |
| C10 | The PAGE document; field codes hidden; the caret at 7 (inside the code); convert | Exactly the message `CorrectEqn: No equation to convert was found at the cursor.`; `Content.Text` `see 1 here¶`; no equation; the caret at 7–7 (Main: the same) | R4 | Automated (Word) |
| C11 | The PAGE document; field codes hidden; the caret at 7 (inside the code); Paste LaTeX of `$y$` (harness `Invoke-Paste`) | Paste result false; exactly the message `CorrectEqn: Cannot paste inside an equation or a field.`; `Content.Text` `see 1 here¶`; no equation; the caret at 7–7 (Main: the same) | R4 | Automated (Word) |

A selection that touches no field (R4) is covered by the existing checks (`Test-SelectedSpace.ps1`,
`Test-StoryConversions.ps1` and the others), which must pass unchanged.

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
# every command of DEVELOPMENT.md "Story conversion checks" (Test-FieldCodeSelection.ps1 included)
# M1: powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 600 .agents/tasks/20261230-field-code-selection/probes/field-code.ps1 -Bin CorrectEqn/bin/Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
```

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- Claude runs the rest, with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Word must be closed
  for the Word checks.
- Before `Test-EditorTextBox.ps1`, `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1`, the Word checks and M1,
  Claude asks the human for a standing task: do not type and do not start Word until Claude reports the end.
- M1 (Claude, hidden Word): the probe's output equals `probes/result-prototype.txt`, apart from the `(N ms)` lines, the
  first line (Word's version) and the `_Ref` numbers in the `REF` field codes.
- The last two commands restore the normal add-in build.

## 9. Open questions

- None.
