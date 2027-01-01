# Inline equations inserted into a rich text content control stay in it with the rest of its contents

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270101-inline-control-insertion
- Branch: agents/inline-control-insertion

---

## 1. Objective

Issue #86: with Track Changes on, converting LaTeX that fills a rich text content control puts the equation in the
control and the deleted LaTeX after it; Reject All then shows the control's placeholder text as a tracked insertion
and leaves the LaTeX outside the control.

Probed for this task (`docs/WORD-BEHAVIOR.md` "Inserting into a rich text content control"; `probes/tracked.ps1`,
results named in that section): `InsertXML` adds a paragraph mark, and a run-level content control (one around part
of a paragraph's text) ends at that mark. The add-in removes the extra mark again, but whatever the control held after
the insertion point stays outside it. With Track Changes on that is the tracked deletion of the replaced text (issue
#86); with or without Track Changes it is also any text after the LaTeX in the control (issue #93): `y $x+1$ z` in a control
converts to `y 𝑥+1` in the control and ` z` after it, and a paste at a caret in a control leaves the text after the
caret outside it. Controls around whole paragraphs are not affected.

Success: an inline equation inserted into a rich text control by **LaTeX → Equation**, **Paste LaTeX** or the LaTeX
Editor leaves every other character of the control in it; with Track Changes on, Reject All restores the text and the
control and Accept All leaves the equation and the rest of the contents in the control.

Earlier specs list issue #86 as a non-goal or a known limitation; this task resolves it:
- `20261231-content-controls`, §5 Non-goals, the item "Issue #86 (Reject All after a tracked conversion of a control's
  whole contents), and issues #34, #44, #62, #64.": the #86 part;
- `20261231-content-controls`, §3.2, the paragraph starting "Both refusals are raised as `InsertionRefusedException`"
  ("… converts as on main, also with Track Changes on (…; its Reject All result is issue #86)"), and §9, the item
  "Q3 A: … the pre-existing Reject All result of a tracked conversion of a control's whole contents is issue #86.":
  the #86 part;
- `20261231-display-trailing-text`, §5 Non-goals, the item "Issues #34, #44, #62, #86.": #86 only;
- `20261231-writer-remaining-gaps`, §5 Non-goals, the item "Issues #34 and #86.": #86 only;
- `20261231-writer-roundtrip-gaps`, §5 Non-goals, the item "Issues #34 and #86.": #86 only;
- `20270101-amsmath-dots`, §5 Non-goals, the item "Issue #86 and any other refactoring of the parser or the writer.":
  the #86 part.

## 2. Requirements

- R1: when an inline equation is inserted (conversion, paste, or the editor's Insert or Replace) into a rich text
  content control, the control afterwards holds everything it held before except the replaced range, and the
  equation; nothing it held leaves it. With Track Changes on or off.
- R2: with Track Changes on, the tracked deletion of the replaced range is inside the control; Reject All restores the
  document's text and the control's range with no revision left (except in a control that was empty, whose
  placeholder text Word reports as one tracked insertion after Reject All, section 5); Accept All leaves the equation
  and the rest of the contents in the control.
- R3: one Undo restores the document as it was before the insertion.
- R4: the inserted equation's OMML is the same as the same LaTeX converted outside a content control.
- R5: the caret is left right after the equation, inside the control, as now for a control the LaTeX fills.
- R6: everything else is unchanged: insertions outside rich text controls, other control types and their refusals,
  display equations, `\ref`, `\eqref`, `\pageref`, `\TeX`, `\LaTeX`; the existing tests and Word checks keep their
  expectations (section 4).
- R7: the result does not depend on the user's Normal.dotm: its content, styles, Track Changes setting or editing
  restrictions never reach the inserted equation and never make an insertion fail.
- R8: each insertion that uses a scratch document leaves no file behind when it ends; if the add-in cannot write its
  template file, the insertion stops with the unexpected-error message and the document is unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None (the add-in has no public API). No new strings. A new embedded resource in the add-in (3.3).

### 3.2 Behavioral contract

**Where.** `InsertionState.Insert` (the insertion of an equation package: conversion, Paste LaTeX, the editor's Insert
and Replace), when `display` is false and the target range passed to `Insert` (after `NarrowToCoveredControl`) has a
`Range.ParentContentControl` whose `Type` is `wdContentControlRichText`. `ParentContentControl` is the innermost
control around the range: a rich text control inside a group control or inside another rich text control counts by
its own type. In every other case `Insert` is unchanged.

**How.**

1. Before `UndoRecord.StartCustomRecord`, after the existing checks that `InsertCore` makes before it (the note
   paragraph check, `split`, `separateDisplay`):
   1. The add-in writes its scratch template (3.3, the embedded resource `CorrectEqn.Resources.ScratchTemplate.dotx`)
      to a new file `Path.Combine(Path.GetTempPath(), "CorrectEqn-" + Guid.NewGuid().ToString("N") + ".dotx")`, one
      file per insertion, created with `FileMode.CreateNew`.
   2. It creates the scratch document with `application.Documents.Add(Template: <that file>, Visible: false)` (no
      other argument).
   3. It inserts the same package into it with `scratch.Range(0, 0).InsertXML(package)`. Nothing else in the scratch
      is set (not its math font: probe X1–X4).
2. Inside the record, the existing steps of `InsertPackage` run as now (the temporary note paragraph,
   `PrepareReplacement`), except the insertion itself: in place of `range.InsertXML(package)` and of
   `InsertTrackedInlinePackage(range, package)`, the add-in sets
   `range.FormattedText = scratch.Range(0, scratch.Paragraphs[1].Range.End - 1).FormattedText`: the content of the
   scratch's first paragraph without its mark. The steps after the insertion (`RemoveExtraParagraphMark`, the removal
   of the temporary note paragraph, the inserted range read from the story lengths, `InsertedEquation`,
   `PlaceCaretAfterEquation`, the numbering update, `EndRecord`, `Rollback`) are unchanged.
3. One `finally` covers steps 1 and 2. In it, in this order:
   1. The scratch document, if it was created, is closed with `wdDoNotSaveChanges`. It is never activated, shown,
      saved or kept. An exception from `Close` is written to the debug log (`DebugLog.Exception`) and not rethrown.
   2. The template file, if the add-in created it (its `FileMode.CreateNew` open succeeded), is deleted with
      `File.Delete`. An exception from the deletion
      is written to the debug log (`DebugLog.Exception`) and not rethrown: a file that cannot be deleted never changes
      the outcome of the insertion, which has already succeeded or failed.
   Both happen before `Insert` returns or throws.
4. Failures:
   - Reading the resource or writing the file (a missing resource, an I/O or access error) stops the insertion before
     the undo record opens: the exception takes the existing unexpected-error path (`UnexpectedError` and the
     exception's message, as for any other unexpected exception); the document is unchanged. The add-in does **not**
     fall back to `InsertXML` into the control, which has the defect this task fixes. A missing resource raises an
     `InvalidOperationException` with an English message that names the resource.
   - Exceptions from `Documents.Add`, the scratch's `InsertXML` and `FormattedText` take the existing failure path:
     `HandleWordRefusals` maps 0x800A1801, 0x800A17EC and 0x800A11FD to `InsertionRefusedException` with
     `InsertionRefused` (a rich text control with `LockContents` still gives it, C11 and C15), and any other exception
     gives the unexpected-error message; the conversion is rolled back as now (`Rollback` undoes only when the
     document changed).

**Why a template of the add-in's own.** A scratch made from Normal.dotm (`Documents.Add` with no template) takes its
settings: with Track Changes on in the template, the untracked conversion leaves the equation as a tracked insertion in
the user's document; with editing restricted (read only, or filling in forms), every such insertion is refused with
`InsertionRefused` (`result-prototype-4.txt`, T-tracked, T-readonly, T-forms). The add-in's template has no settings
part, so the scratch has Track Changes off and no protection. Content in the template (text, a table, a content
control, a numbered paragraph), its styles and its math settings did not change any result (T cases): the equation
goes into a first paragraph of its own. Writing the template to a temporary file at each insertion, from the add-in's
own assembly, keeps the deployment as it is: no file is added to the ClickOnce publish or the installation.

**Why only rich text controls.** `FormattedText` puts an equation into plain text, date and combo box controls, where
Word refuses `InsertXML` (0x800A1801; the existing checks C10, C14, C16–C18, C39 and C45 failed on a prototype that
copied into every control type). Other control types keep `InsertXML` and Word's refusal.

**Not changed.** Display equations (they replace whole paragraphs; a display equation is never placed in a run-level
control, `DisplayInContentControl`); `\ref`, `\eqref`, `\pageref`, `\TeX` and `\LaTeX` (`InsertReference`,
`InsertLogo`, `InsertText`: `Range.Text`, and the plain-run package of `InsertText`, keep the control: W17, W21, N21).
`NarrowToCoveredControl` and its refusals (`CoveredControlTracked`, `DisplayInContentControl`) are unchanged.

**Observable results** (prototype 3, `probes/prototype-3.diff.txt`, `result-prototype-3.txt` to
`result-prototype-3e.txt`, made the scratch from Normal.dotm; prototype 5, `probes/prototype-5.diff.txt`, which makes it
from a temporary copy of the minimal template of 3.3 as 3.2 says, gave the same results in all 65 of those cases
(`result-prototype-5.txt`, `result-prototype-5b.txt`); positions are document positions in the main story, a
control's positions those of its `Range`, its contents):

- With Track Changes on, the replaced text is a tracked deletion right after the equation, inside the control
  (`see $x+1$ here`, control around `$x+1$` at 5–10: equation 5–9, deletion 9–14, control 5–14).
- With Track Changes off, the text after the LaTeX stays in the control (`y $x+1$ z`: control 5–13 holding
  `y 𝑥+1 z`).
- The equation takes its formatting from the user's document as with `InsertXML`: with the document's Normal style,
  a paragraph style of its own, or direct formatting on the replaced text, the `m:oMath` and `OMath.Range.Font` are
  the same inside and outside a control, on main and on the prototype; the scratch's Normal style does not reach the
  copy (X5–X10, `result-prototype-3d.txt`, `result-main-8.txt`).
- A tracked replacement of an inline equation that fills a control (editor Replace, paste over it) gives one `OMath`
  holding the inserted and the deleted equation, as the same replacement does with no control (W11, W12, W35).
- A rich text control inside a group control now takes the equation (N30, N31, W30); main refuses it with
  `InsertionRefused` (one of the Word errors `HandleWordRefusals` maps; a direct `InsertXML` of a Word-made package there is accepted, R13 in `result-main-9.txt`; Word's own typing there is accepted, N32).
- The same holds in a header and in a text box (C71). After the copy, Backspace and the arrow keys move through and
  delete the equation as with no control, and the caret stays in the control (C72; `result-prototype-5c.txt`).
- Word creates and closes one hidden document per such insertion, and the add-in writes and deletes one file
  `CorrectEqn-<32 hexadecimal digits>.dotx` in the temporary folder; none is left after the insertion
  (`result-prototype-5.txt`); `RecentFiles.Count` is unchanged. No window appears and the active document, the
  foreground window and `Windows.Count` are unchanged (`probes/visible.ps1`, `result-visible-prototype.txt`, run on the
  first prototype, which creates and closes the scratch the same way); the add-in's insertion also works while
  a modal window owned by Word is open, as the LaTeX Editor's is (`probes/modal.ps1`). Word's default name for the
  next new document skips one number; other add-ins see Word's `NewDocument` and `DocumentBeforeClose` events for the
  scratch. The add-in's own `DocumentBeforeClose` handler (`LastEditorInsertion.DocumentClosing`) ignores it, since
  the scratch is not the remembered insertion's document.

**Known limits** (not guarded against):

- Other add-ins, and macros that handle Word's application events, see `NewDocument` and `DocumentBeforeClose` for
  each scratch. What they do to it (change it, show a dialog) is outside the add-in's control; a dialog on a hidden
  document can stop the insertion until it is answered, and no one sees it.
- Whether an AutoNew or Document_New macro in Normal.dotm runs for a document made from another template was not
  probed (making a macro-enabled template needs access to the VBA project object model, a Trust Center setting the
  probes do not change). The add-in's template is a `.dotx`, which holds no macros.
- A file is left in the temporary folder when Word or the add-in ends between writing and deleting it (a crash), or
  when the deletion fails (logged in the Debug build only).

### 3.3 Structure

- Project / namespace: the add-in only (`CorrectEqn/Conversion/InsertionState.cs`). Core is unchanged. If a new code
  file is added, add it to `CorrectEqn.csproj` as a one-line `<Compile Include="…" />` item in the file's legacy
  layout, keeping its missing final newline.
- Template: `CorrectEqn/Resources/ScratchTemplate.dotx`, committed, embedded with a one-line
  `<EmbeddedResource Include="Resources\ScratchTemplate.dotx" />` next to the one of `CorrectEqn.ico` (resource name
  `CorrectEqn.Resources.ScratchTemplate.dotx`), and read with `GetManifestResourceStream`, as `AppIcon` reads the
  icon. It is not a `Content` item and is not copied to the output folder.
- Generator: `tools/release/New-ScratchTemplate.ps1` (Windows PowerShell 5.1, ASCII, parameter `-OutputPath` defaulting
  to `CorrectEqn/Resources/ScratchTemplate.dotx`, as `New-Icon.ps1`). It writes a zip with exactly these three
  entries, in this order, each UTF-8 without BOM, `CompressionLevel.Optimal`, `LastWriteTime` 1980-01-01 00:00 UTC, so
  that every run gives the same bytes (`probes/New-ProbeTemplate.ps1` is the probe's version of it):
  - `[Content_Types].xml`: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.template.main+xml"/></Types>`
  - `_rels/.rels`: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>`
  - `word/document.xml`: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p/></w:body></w:document>`
- Check: `tools/checks/Test-ScratchTemplate.ps1` (Windows PowerShell 5.1, ASCII), modelled on `Test-WindowIcon.ps1`
  and `Test-TestAutomation.ps1`; section 7, T1–T5. Parameters `-Case File, Manifest` (default both), `-Configuration`
  (Debug or Release, default Release) and `-AssemblyPath` (default `CorrectEqn/bin/<Configuration>/CorrectEqn.dll`;
  a published `CorrectEqn.dll.deploy` is accepted). The Manifest case loads the assembly reflection-only, as
  `Test-TestAutomation.ps1` does, and reads the resource without running the add-in's code. Prints one `PASS` line per
  check; on a failure prints what differs and exits 1.
- `tools/release/New-Release.ps1`: after its test automation check of the published `CorrectEqn.dll.deploy`, runs
  `Test-ScratchTemplate.ps1 -Case Manifest -AssemblyPath <that file>` in the same way (`Invoke-Native`), so that no
  release is packed without the template in the published assembly.
- `docs/DEVELOPMENT.md`: the Validation block gets
  `powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1` after the `Test-TestAutomation.ps1`
  line; the file table gets a row for `CorrectEqn/Resources/ScratchTemplate.dotx` ("Minimal template of the hidden
  document an inline equation for a rich text content control is built in; generated by
  `tools/release/New-ScratchTemplate.ps1`") after the `CorrectEqn.ico` row, and the tools table rows for
  `tools/release/New-ScratchTemplate.ps1` ("Writes the scratch template") after `New-Icon.ps1` and
  `tools/checks/Test-ScratchTemplate.ps1` ("Checks the scratch template file and, after the build, that the add-in
  embeds it") after `Test-WindowIcon.ps1`; the Releasing paragraph's sentence on the published `CorrectEqn.dll.deploy`
  also names the template check.
- Word check: new cases in `tools/word-checks/Test-ContentControls.ps1` (section 7). Its row in
  `docs/DEVELOPMENT.md` ("Checks conversion, paste, editor insertion and the Labels window with content controls")
  stays as it is.
- `docs/WORD-BEHAVIOR.md` "Inserting into a rich text content control": written by Claude for this spec; not changed
  by the implementation.
- User guide, README: no change (the guide's paragraph on content controls says nothing that changes).

## 4. Constraints

- **Compatibility:** no setting, file format, string or public API change. The ClickOnce publish and the
  installation hold the same files as before (the template is inside `CorrectEqn.dll`).
- **Dependencies:** none added to the add-in (`File`, `Path`, `Guid` are in mscorlib). The generator and the check use
  `System.IO.Compression` from PowerShell only.
- **Do not modify:** Core (`CorrectEqn.Core/`) and its tests, `tools/harness/`, other Word checks than
  `Test-ContentControls.ps1`, `docs/` other than the `docs/DEVELOPMENT.md` lines of 3.3, README files, `UiStrings`,
  `LatexSelectionConverter.cs` (`NarrowToCoveredControl` stays), `tools/release/install.cmd`, the update code
  (`CorrectEqn.Update/`), past specs, and the probes and results under `.agents/tasks/`. In `New-Release.ps1`, only
  the step of 3.3.
- **Generated file:** `ScratchTemplate.dotx` is written only by `New-ScratchTemplate.ps1`; never edit its bytes by hand.
  Codex runs the generator to create it.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English. The add-in project has no nullable context. `Test-ContentControls.ps1` is read by Windows PowerShell 5.1 as
  ANSI without a BOM: keep it ASCII and build non-ASCII expectations in code, as it does (`$italicX`, `$italicY`, built
  with `[char]::ConvertFromUtf32`).
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "The add-in writes nothing to the document except the converted equation, …". The scratch is a separate document
    that is never saved; the copy writes only the equation into the user's document, at the place `InsertXML` wrote
    it before.
    Outside the user's document the add-in writes only the scratch's template file, in the temporary folder, and
    deletes it in the same insertion (3.2).
  - "Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
    the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
    or the first story of that type." Unchanged for the user's document; `scratch.Range(0, …)` and
    `scratch.Paragraphs[1]` read only the scratch's main story, which is the one it was given.
  - "Code and comments are in English."
- **Diagnostic log** (from DEVELOPMENT.md, "Diagnostic log"): "Release builds never log. After changing logging calls,
  check both builds" (3.2 adds a `DebugLog.Exception` call; section 8 runs `Test-DebugLog.ps1` for both).
- **Existing tests whose expectations change:** none. Prototype 5 (the design of 3.2 with the template's bytes read
  from a file instead of the resource) gave the same results as prototype 3 in all 65 probe cases run through the
  add-in (`result-prototype-5.txt`).
  - The Core suite (6819 tests) passed against prototype 3.
  - Every Word check of DEVELOPMENT.md "Story conversion checks" ran on a test automation build of the first prototype
    (which copied into every control type): all passed apart from `Test-ContentControls.ps1` (C10, C14, C16–C18, C39,
    C45: the equation went into plain text, date and combo box controls), which 3.2's rich-text-only rule answers. On
    prototype 3 `Test-ContentControls.ps1` and `Test-SelectedSpace.ps1` pass; they are the only Word checks
    that use content controls (`grep` of `tools/word-checks` for `ContentControls`), and without a content control the
    changed code is not reached. Section 8 runs every check on the implementation.

## 5. Non-goals

- `CoveredControlTracked` (Paste LaTeX and the editor refuse a selection that covers a whole content control while
  Track Changes is on, task 20261231-content-controls) stays (Q1).
- Display equations in content controls, and the tracked editor replacement of a display equation in a control, which
  that refusal covers.
- Other control types than rich text (plain text, combo box, drop-down list, date, picture, building block gallery,
  check box, repeating section): `InsertXML` and Word's refusal as now.
- After Reject All in a control that was empty, the placeholder text is reported as one tracked insertion (W10): Word
  does the same for its own typing (N10).
- The single `OMath` that a tracked replacement of an inline equation leaves (W11, W35): as without a control.
- Making the scratch document or its template file reusable, or building other insertions (references, logos,
  display equations) through it.
- Guarding against other add-ins or macros that react to the scratch (3.2, Known limits), and cleaning up files that a
  crash leaves in the temporary folder.
- Any change to the ClickOnce publish, `install.cmd` or the updater.
- Issue reporting or user guide changes (Q2).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the scratch content reaches `InsertPackage` (a field, a parameter, a small helper type) and how its creation
  and closing are factored, within the order of 3.2.
- Naming and placement of private helpers; how the resource is copied to the file (a stream copy or a byte array).
- The internal structure of `New-ScratchTemplate.ps1` and `Test-ScratchTemplate.ps1`, within 3.3 and section 7.
- The structure of the new cases in `Test-ContentControls.ps1` (helpers for Accept All / Reject All / Undo variants,
  how a revision is checked), within section 7.

## 7. Acceptance criteria

> Expected values are copied from `probes/result-prototype-3.txt` and, for W33 (C65), `result-prototype-3c.txt`, and
> for W6U (C51's Undo), X5, X6 (C63) and W38 (C65), `result-prototype-3d.txt`, and for C66
> `result-modal-prototype-3.txt`, and for W20I, N22S, E1, E2, `result-prototype-3e.txt` (prototype 3; prototype 5, the design of 3.2, gave the same values, `result-prototype-5.txt`), for C71 and C72 `result-prototype-5c.txt` (prototype 5) and, for "main:", from `probes/result-main.txt`, `result-main-2.txt`
> (W22, N22), `result-main-5.txt`, `result-main-6.txt`, `result-modal-main.txt` (C66), `result-main-10.txt` (C71) and `result-raw.txt` (N4, N6,
> run through the add-in on main); the probe case is named in each row. Positions are document positions; a control's
> positions are those of its `Range` (its contents).

### Word check `tools/word-checks/Test-ContentControls.ps1` (Automated, Codex)

New cases C49–C72, in the script's existing form (each case, and each variant of a case, in a new document closed by
the runner; `Test-Equal`, `Find-Range`, `Get-Caret`, `Add-Control`, `Get-CoveredRange`, `Invoke-Editor`, `Test-Saved`
as defined there). Words used in the rows:

- *Tracked*: `$doc.TrackRevisions = $true`, set after the setup's controls are added.
- *Convert R* / *paste T on R*: `Invoke-Conversion R` / `Invoke-Paste R T`; no message is expected unless stated
  (`Test-NoMessages`).
- *State*: `$doc.Content.Text`, `$doc.OMaths.Count` and each `OMath`'s `Range.Start`, `Range.End`, `Type`;
  `$doc.ContentControls.Count` and each control's `Type`, `Range.Start`, `Range.End`; `$doc.Revisions.Count`. Each row
  checks every value it lists; "in the control" means `OMath.Range.ParentContentControl.ID` equals that control's
  `ID`.
- *Revisions I, D*: exactly two revisions, an insertion (`Type` 1) at I and a deletion (`Type` 2) at D, in document
  order; the deletion's `Range.Text` is the replaced LaTeX as given.
- *Caret P in the control*: `Selection.Start` and `Selection.End` are P and `Selection.Range.ParentContentControl.ID`
  is that control's `ID`.
- Variants *Reject* (`$doc.Revisions.RejectAll()`), *Accept* (`$doc.Revisions.AcceptAll()`) and *Undo*
  (`$doc.Undo(1)`) each repeat the case's setup and operation in a new document, then check the state they list.
  *Restored*: the text, the control's type and range and `ID` are those of the setup, no `OMath`, revisions 0.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C49 | `see $x+1$ here`, rich text control around `$x+1$` (5–10); tracked; convert the control's `Range` (W1) | text `see ` + 𝑥 + `+1$x+1$ here` + CR; one `OMath` 5–9, `Type` 1, in the control; control 5–14; revisions 5–9, 9–14 `$x+1$`; caret 9 in the control. Reject: restored (`see $x+1$ here` + CR, control 5–10). Accept: text `see ` + 𝑥 + `+1 here` + CR, `OMath` 5–9 in the control, control 5–9, revisions 0. Undo: restored (main: after the conversion the control is 5–9 and the deletion 10–15 outside it; Reject leaves the placeholder text in the control and one revision) | R1, R2, R3, R5 | Automated |
| C50 | The setup of C49; convert at `Get-Caret` (W2); separately convert `Get-CoveredRange` of the control (W3) | in each: the state of C49 after the conversion; Reject: restored | R1, R2 | Automated |
| C51 | `see y $x+1$ z here`, rich text control around `y $x+1$ z` (5–14); tracked; convert `Find-Range '$x+1$'` (W6) | text `see y ` + 𝑥 + `+1$x+1$ z here` + CR; `OMath` 7–11 in the control; control 5–18; revisions 7–11, 11–16 `$x+1$`; caret 11 in the control. Reject: restored (control 5–14). Accept: text `see y ` + 𝑥 + `+1 z here` + CR, `OMath` 7–11 in the control, control 5–13. Undo: restored (main: control 5–11, ` z` and the deletion outside it; after Reject the control is 5–7 holding `y `) | R1, R2, R3 | Automated |
| C52 | `see $x+1$ y here`, rich text control around `$x+1$ y` (5–12); tracked; convert `Find-Range '$x+1$'` (W4); separately `see y $x+1$ here`, control around `y $x+1$` (5–12) (W5) | first: `OMath` 5–9 in the control, control 5–16, revisions 5–9, 9–14 `$x+1$`; second: `OMath` 7–11 in the control, control 5–16, revisions 7–11, 11–16 `$x+1$`. Reject in each: restored (control 5–12) | R1, R2 | Automated |
| C53 | Track Changes off. `see $x+1$ y here`, control around `$x+1$ y`; convert `Find-Range '$x+1$'` (N4); separately `see y $x+1$ z here`, control around `y $x+1$ z`; convert `Find-Range '$x+1$'`, then `Selection.TypeText('Q')` (N6, N24) | first: text `see ` + 𝑥 + `+1 y here` + CR, `OMath` 5–9 in the control, control 5–11 (main: 5–9). Second: text `see y ` + 𝑥 + `+1 z here` + CR, `OMath` 7–11 in the control, control 5–13 (main: 5–11), caret 11 in the control; after typing: text `see y ` + 𝑥 + `+1Q z here` + CR, `OMath` 7–11, control 5–14 | R1, R5 | Automated |
| C54 | `see x+1 here`, rich text control around `x+1` (5–8); tracked; paste `$y$` on the control's `Range` (W8). Separately `see y z here`, control around `y z` (5–8); paste `$y$` at a caret before `z` (position `(Find-Range 'z').Start`), Track Changes off (N22) and tracked (W22) | first: text `see ` + 𝑦 + `x+1 here` + CR, `OMath` 5–7 in the control, control 5–10, revisions 5–7, 7–10 `x+1`, caret 7 in the control; Reject: restored (control 5–8). Second, in both: text `see y ` + 𝑦 + `z here` + CR, `OMath` 7–9 in the control, control 5–10, caret 9 in the control (main: control 5–9; the untracked caret from N22S, `result-prototype-3e.txt`). Tracked only (W22): one revision, an insertion 7–9; Reject: restored (control 5–8); Undo: restored | R1, R2, R3, R5 | Automated |
| C55 | `see $x+1$ here`, rich text control around `$x+1$`; Track Changes off, convert the control's `Range` (setup); then tracked; `Invoke-Editor $doc.OMaths.Item(1).Range '$y$' -Replacing` (W11); separately paste `$y$` on `OMaths.Item(1).Range` (W12) | in each: no message (W11: the editor returns true); text `see ` + 𝑦 + 𝑥 + `+1 here` + CR; one `OMath` 5–11 in the control; control 5–11; revisions 5–7, 7–11 (deleted text 𝑥 + `+1`); caret 11 in the control. Reject: text `see ` + 𝑥 + `+1 here` + CR, `OMath` 5–9 in the control, control 5–9, revisions 0. Accept: text `see ` + 𝑦 + ` here` + CR, `OMath` 5–7 in the control, control 5–7 (main: the deleted old equation is outside the control, 8–12; after Reject the control shows its placeholder text and the old equation is outside it) | R1, R2 | Automated |
| C56 | `see y $x+1$ z here`, rich text control around `y $x+1$ z`; tracked; `(Find-Range '+').Text = ''` (a tracked deletion of `+`); convert `Find-Range '$x+1$'` (W24) | text `see y ` + 𝑥 + `1$x+1$ z here` + CR; `OMath` 7–10 in the control; control 5–17; revisions 7–10, 10–15 `$x+1$`. Reject: text `see y $x+1$ z here` + CR, control 5–14, no `OMath`, revisions 0. Undo: the same text and control, one revision: a deletion 9–10 (`+`) | R1, R2, R3 | Automated |
| C57 | A 1×2 table; cell (1,1) text `see $x+1$ here`, rich text control around `$x+1$`; tracked; convert the control's `Range` (W18) | control 5–14 with text 𝑥 + `+1$x+1$`; `OMath` 5–9 in the control; revisions 5–9, 9–14 `$x+1$`. Reject: control 5–10 with text `$x+1$`, no `OMath`, revisions 0 | R1, R2 | Automated |
| C58 | `see $x+1$ here`, rich text control around `$x+1$` (outer), then a rich text control around the outer control's `Range` (inner, `$doc.ContentControls.Add(0, outer.Range)`); tracked; convert the inner control's `Range` (W20; the parent control's `ID`: W20I, `result-prototype-3e.txt`) | outer 5–16, inner 6–15 with text 𝑥 + `+1$x+1$`; `OMath` 6–10 in the inner control; revisions 6–10, 10–15 `$x+1$`. Reject: outer 5–12, inner 6–11, text `see $x+1$ here` + CR, revisions 0 | R1, R2 | Automated |
| C59 | `body` with a footnote at 4 whose text is `see $x+1$` (the LaTeX ends the note); rich text control around the footnote's `$x+1$` (`$doc.ContentControls.Add(0, r)`, `r` found in a `Duplicate` of the footnote's range); tracked; convert the control's `Range` (W28) | the footnote's `Range.Text` is `see ` + 𝑥 + `+1$x+1$`, one paragraph, one `OMath`; the control's text 𝑥 + `+1$x+1$`; the footnote range's `Revisions.Count` 2. Reject (`Revisions.RejectAll()` of the footnote range): text `see $x+1$`, the control's text `$x+1$`, no `OMath`, revisions 0. Accept (of the footnote range): text `see ` + 𝑥 + `+1`, the control's text 𝑥 + `+1` (main: the control holds only the equation; after Reject it shows its placeholder text) | R1, R2 | Automated |
| C60 | The conversion of C51, then saved and reopened with `Test-Saved` (W29) | after reopening: the state of C51 after the conversion (not the caret, which W29 does not print after reopening); then Reject: text `see y $x+1$ z here` + CR, control 5–14, revisions 0 (main: control 5–7 after Reject) | R2 | Automated |
| C61 | `see $x+1$ here`, rich text control around `$x+1$`, then a group control around the paragraph (`Add-Control 7 $doc.Paragraphs.Item(1).Range`); the rich text control is `ContentControls.Item(2)`. Track Changes off: convert its `Range` (N30); separately convert at `Get-Caret` (N31); separately tracked, convert its `Range` (W30) | off, in each: no message; text `see ` + 𝑥 + `+1 here` + CR; `OMath` 6–10 in the rich text control; group (7) 1–16, rich text (0) 6–10 (main: refused with `InsertionRefused`). Tracked: group 1–21, rich text 6–15, revisions 6–10, 10–15 `$x+1$`; Reject: text `see $x+1$ here` + CR, group 1–17, rich text 6–11, revisions 0 | R1, R2 | Automated |
| C62 | The setup of C49 with the control's `LockContentControl` set (W31); tracked; convert the control's `Range` | the state of C49 after the conversion, `LockContentControl` still true. Reject: restored, `LockContentControl` true | R1, R2 | Automated |
| C63 | Track Changes off. `see L here` with `L` = `$\text{if } \mathrm{d}x \mathbf{v} \textcolor{red}{z} \sqrt{a_{n}}$`, no control; convert `Find-Range L` (X1). Separately the same text with a rich text control around `L`; convert the control's `Range` (X2) | no message in each; the `OuterXml` of the `m:oMath` element of `OMaths.Item(1).Range.WordOpenXML`, with namespace declarations (`xmlns:…`) and attributes whose name starts with `w:rsid` removed, is the same string in both (`probes/tracked.ps1` `MathXml` does the same, and also removes `w:author`, `w:date` and `w16du:dateUtc`, which do not occur with Track Changes off). Then both again with the document's Normal style (`$doc.Styles.Item(-1)`) set to 14 pt `Arial` before the conversion (X5, X6): the two strings are equal, and `OMaths.Item(1).Range.Font.Size` is 14 in both | R4 | Automated |
| C64 | `see $x+1$ here`, plain text control around `$x+1$`; tracked; convert the control's `Range` (W32) | Refused with `InsertionRefused` (the script's `Test-Refusal`); revisions 0 | R6 | Automated |
| C65 | `before`, `see here`, `after` as three paragraphs, one rich text control over all three texts (`Range(0, Paragraphs(3).Range.End - 1)`, 1–22); tracked; paste `$y$` at a caret at the end of the second paragraph's text (`Paragraphs(2).Range.End - 1`) (W33) | text `before` + CR + `see here` + 𝑦 + CR + `after` + CR; `OMath` 16–18 in the control; control 1–24; one revision, an insertion 16–18 (no deleted paragraph mark); caret 18 in the control. Reject: restored (control 1–22). Undo: restored. Separately `see y z` (the control's text ends the paragraph), control around `y z` (5–8); tracked; paste `$y$` at `Range(control.Range.End, control.Range.End)` (W38): text `see y z` + 𝑦 + CR, `OMath` 8–10 in the control, control 5–10, one revision, an insertion 8–10, caret 10 in the control; Reject: restored; Undo: restored | R2, R3 | Automated |
| C66 | `see y z here`, rich text control around `y z` (5–8); `Invoke-Editor` of `$q$` (not replacing) at a caret before `z` (`control.Range.Start + 2`), Track Changes off; then `Selection.TypeText('w')`. Separately the same tracked, then `TypeText('w')`, then Reject All (the editor's insertion; `probes/modal.ps1`, which calls `InsertFromEditor` from a modal form owned by Word; without a form: E1, E2 in `result-prototype-3e.txt`, the same values) | off: no message, `InsertFromEditor` returns true; text `see y ` + 𝑞 (U+1D45E) + `z here` + CR; one `OMath`, in the control; control 5–10 with text `y ` + 𝑞 + `z`; revisions 0; caret 9 in the control; `$script:HarnessWord.Documents.Count` the same as before the call; after typing: text `see y ` + 𝑞 + `wz here` + CR, the control's text `y ` + 𝑞 + `wz`. Tracked: the same after the insertion except revisions 1; after typing the same text and control text; after Reject All: text `see y z here` + CR, the control's text `y z`, revisions 0 (main: control 5–9 holding `y ` + 𝑞, `w` typed after it stays in the control and `z` outside it; after Reject All the control holds `y `) | R1, R2, R5 | Automated |
| C67 | `see y z here`, rich text control around `y z`; Track Changes off; before the call, the names of the files matching `CorrectEqn-*.dotx` in `[IO.Path]::GetTempPath()` of the script's process (where `Invoke-Editor` runs the add-in's code) and `$script:HarnessWord.Documents.Count`; `Invoke-Editor` of `$q$` (not replacing) at `control.Range.Start + 2` (`result-prototype-5.txt`, E1) | no message, `InsertFromEditor` returns true, the equation in the control as in C66; afterwards the same file names (none added) and the same `Documents.Count` | R8 | Automated |
| C68 | The setup of C67; `$env:TMP` and `$env:TEMP` of the script's process set, for the `Invoke-Editor` call only (restored in `finally`), to a folder that does not exist (`Join-Path <the original GetTempPath()> ('CorrectEqn-missing-' + [guid]::NewGuid().ToString('N'))`); `Invoke-Editor` of `$q$` at `control.Range.Start + 2` with `-Refused` (the write of 3.2 step 1.1 fails; `[IO.Path]::GetTempPath()` returns the missing folder and `File` raises `DirectoryNotFoundException`, checked in Windows PowerShell 5.1, `probes/result-temp-missing.txt`; the probe's F2 made the template unreadable instead, `result-prototype-5.txt`) | `InsertFromEditor` returns false; exactly one message, which starts with `CorrectEqn: An unexpected error occurred during conversion. / `; text `see y z here` + CR, the control 5–8 with text `y z`, no `OMath`, revisions 0; `Documents.Count` as before the call; the missing folder still does not exist | R8 | Automated |
| C69 | Rich text controls over whole paragraphs, which now take the copy too (`ParentContentControl` is rich text). `before`, `see $x+1$ here`, `after` as three paragraphs, one rich text control over all three texts (`Range(0, Paragraphs(3).Range.End - 1)`, 1–28); tracked; convert `Find-Range '$x+1$'` (W26). Separately `see $x+1$ here`, a rich text control added on `Paragraphs(1).Range` (control 1–15); tracked; convert `Find-Range '$x+1$'` (W27) | first: text `before` + CR + `see ` + 𝑥 + `+1$x+1$ here` + CR + `after` + CR; `OMath` 12–16 in the control; control 1–32; revisions 12–16, 16–21 `$x+1$`; caret 16 in the control. Reject: restored (control 1–28). Accept: `OMath` 12–16 in the control, control 1–27, revisions 0. Undo: restored. Second: text `see ` + 𝑥 + `+1$x+1$ here` + CR; `OMath` 5–9 in the control; control 1–19; revisions 5–9, 9–14 `$x+1$`; caret 9 in the control. Reject: restored (control 1–15). Accept: text `see ` + 𝑥 + `+1 here` + CR, `OMath` 5–9 in the control, control 1–14, revisions 0 (main: the same in both, `result-main-5.txt`) | R1, R2, R3 | Automated |
| C70 | `see  here` (two spaces), an empty rich text control at 4 (`Add-Control 0 $doc.Range(4, 4)`); tracked; paste `$y$` at `Range(control.Range.Start, control.Range.Start)` (W10) | text `see ` + 𝑦 + ` here` + CR; `OMath` 5–7 in the control; control 5–7; one revision, an insertion 5–7; caret 7 in the control. Accept: the same text, `OMath` 5–7 in the control, control 5–7, revisions 0. Reject: no `OMath`; the control (same `ID`) shows its placeholder text (not checked by its wording, which depends on Word's language); one revision, an insertion (`Type` 1) whose `Range.Start` and `Range.End` are the control's (section 5) (main: the same) | R1, R2 | Automated |
| C71 | The setup and conversion of C49 and of C53's second variant, with the paragraph in the first section's primary header (`$doc.Sections.Item(1).Headers.Item(1).Range.Text`) and, separately, in a text box (`$doc.Shapes.AddTextbox(1, 100, 100, 300, 60)`, its `TextFrame.TextRange.Text`), the main text `body`; the control added with `$doc.ContentControls.Add(0, r)` for `r` found in a `Duplicate` of that story's range; tracked: convert the control's `Range`, then Reject All, Accept All or one Undo of the story (`<story range>.Revisions.RejectAll()` / `AcceptAll()`, `$doc.Undo(1)`); untracked: convert `$x+1$` found in the story (H-header-T, H-header-N, H-textbox-T, H-textbox-N) | positions in the story; no message in each. Tracked: the story's text `see ` + 𝑥 + `+1$x+1$ here` + CR, one `OMath`, the control 5–14, the story range's `Revisions.Count` 2, caret 9 in the control; Reject: text `see $x+1$ here` + CR, control 5–10, revisions 0, no `OMath`; Accept: control 5–9 with text 𝑥 + `+1`, revisions 0; Undo: as Reject. Untracked: text `see y ` + 𝑥 + `+1 z here` + CR, control 5–13, caret 11 in the control (main: control 5–9 tracked and 5–11 untracked, the placeholder text after Reject) | R1, R2, R3, R5 | Automated |
| C72 | The setup and conversion of C53's second variant (Track Changes off), then `Selection.TypeBackspace()` twice; separately the same and then `Selection.MoveLeft(1, 1)` six times and `Selection.MoveRight(1, 1)` six times; separately the last with Track Changes on (C51's setup) (K1, K5, K7) | Backspace: after the first, text `see y ` + 𝑥 + `+ z here` + CR, control 5–12, caret 10 in the control; after the second, text `see y ` + 𝑥 + ` z here` + CR, control 5–11, caret 9 in the control; one `OMath` throughout. Arrows, in both: the caret after each step at 11, 10, 9, 7, 7, 6, then 7, 7, 9, 10, 11, 11, in the control at every step; the control 5–13 (untracked) or 5–18 (tracked) throughout | R1, R5 | Automated |

### Check `tools/checks/Test-ScratchTemplate.ps1` (Automated, Codex writes it; Claude runs the Manifest cases)

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| T1 | `-Case File`: `New-ScratchTemplate.ps1 -OutputPath <a temporary file>`, compared with `CorrectEqn/Resources/ScratchTemplate.dotx`; the temporary file deleted afterwards | `PASS` for identical bytes; a differing byte makes the check fail with exit 1 | R7 | Automated |
| T2 | `-Case File`: `CorrectEqn/Resources/ScratchTemplate.dotx` opened as a zip | `PASS` when the entries are exactly `[Content_Types].xml`, `_rels/.rels`, `word/document.xml`, in that order, and each entry's text (UTF-8) equals the text of 3.3; anything else (another entry, a `word/settings.xml` or `word/styles.xml`, other text) fails with exit 1 | R7 | Automated |
| T3 | `-Case Manifest` after the Release build (default `-AssemblyPath`) | `PASS` when `CorrectEqn.dll` holds the resource `CorrectEqn.Resources.ScratchTemplate.dotx` with the same bytes as the file; exit 0 | R8 | Automated |
| T4 | `-Case Manifest -AssemblyPath <publish>/Application Files/CorrectEqn_1_21_99_0/CorrectEqn.dll.deploy`, after Claude's ClickOnce publish of section 8 | the same `PASS` for the published assembly; exit 0 | R8 | Automated (Claude) |
| T5 | `-Case Manifest -AssemblyPath CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll` (an assembly without the resource) | exit 1 with a message naming the missing resource | R8 | Automated (Claude) |

### Manual check (Claude prepares the document; the human runs it)

"Type" means pressing the keys without clicking first.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Claude saves `M1.docx` (one paragraph `see y z here`, a rich text content control around `y z`, Track Changes off) in a folder outside the repository and gives its path. Steps: close Word. Open `M1.docx` in Word (normal build, not a test automation build). Make sure the document is in Print Layout view (表示 › 印刷レイアウト, any way) and Track Changes is off (校閲 › 変更履歴の記録 not highlighted). Put the caret between `y ` and `z` inside the control (any way, e.g. click right before `z`). Set the input mode to 「A」 (half-width alphanumeric, any way). Click **挿入** › **LaTeX** › **LaTeX エディタ**. In the editor's text box type `$q$`, then press Ctrl+Enter. Then, in the document, type `w`. Check the result, then close the document without saving | The editor closes; the paragraph reads `see y 𝑞wz here`, `𝑞` an equation; with the caret right after `w` (where typing left it), Word shows the control's frame around `y 𝑞wz` (not around `y 𝑞` alone); no Word window or document other than `M1.docx` appears in the taskbar after the editor closes | R1, R5 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
MSBuild CorrectEqn.slnx -restore -p:Configuration=Debug -warnaserror
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Debug
```

Publish check (Claude, after the block; T4, T5): publish into a new folder outside the repository, as `New-Release.ps1`
does, then run the Manifest case on the published assembly and on an assembly without the resource, then check
`git status` shows no change made by the publish:

```sh
MSBuild CorrectEqn/CorrectEqn.csproj -restore -t:Publish -p:Configuration=Release -p:EnableTestAutomation=false -p:ApplicationVersion=1.21.99.0 -p:PublishDir=<folder>/ -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1 -Case Manifest -AssemblyPath "<folder>/Application Files/CorrectEqn_1_21_99_0/CorrectEqn.dll.deploy"
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent -AssemblyPath "<folder>/Application Files/CorrectEqn_1_21_99_0/CorrectEqn.dll.deploy"
powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1 -Case Manifest -AssemblyPath CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
```

The publish output is not installed: the template travels inside `CorrectEqn.dll`, whose installation and update the
existing releases already exercise, so no install or update check is needed (3.2, "Why a template of the add-in's
own").

Word checks (Claude, Word closed, after the human's go-ahead): build with `-p:EnableTestAutomation=true`, run
`Test-TestAutomation.ps1 -Expect Present` and `Test-MessageRecorder.ps1`, then every script of DEVELOPMENT.md "Story
conversion checks" (27), then rebuild the normal Release and run `Test-TestAutomation.ps1 -Expect Absent`. M1 after
that, on the normal Release build.

- Codex runs format, `dotnet test`, `New-ScratchTemplate.ps1` and `Test-ScratchTemplate.ps1 -Case File`. It runs
  nothing that needs MSBuild or Word (the other scripts read the MSBuild output, which Codex cannot build).
- The block holds every command of DEVELOPMENT.md "Validation" plus both `Test-DebugLog.ps1` runs. Claude runs the
  rest with `TEMP` and `TMP` pointed at a folder that no Explorer window shows. Before `Test-EditorTextBox.ps1`,
  `Test-EditorWindow.ps1`, `Test-ConversionHarness.ps1` and the Word checks, Claude asks the human for a standing
  task: do not type and do not start Word until Claude reports the end.
- The Debug build registers the Debug add-in (DEVELOPMENT.md, "Diagnostic log"); the test automation build of the
  Word checks registers Release again before they run.

## 9. Open questions

None. Decided by the human on 2027-01-01 (all as recommended):

- Q1 A: `CoveredControlTracked` stays as it is (section 5).
- Q2 A: the untracked case is issue #93, closed by the same PR as #86.
- Q3 A: an exception from the scratch's `Close` is logged and not rethrown, as 3.2 says; the scratch then stays open,
  hidden, until Word quits, and its template file stays in the temporary folder (3.2, Known limits).
