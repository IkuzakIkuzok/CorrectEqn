# Refuse a tracked replacement that keeps a label (issue #58)

- Status: Approved
- Task ID: 20261229-tracked-label-replace
- Branch: agents/tracked-label-replace

---

## 1. Objective

With Track Changes on, replacing an equation from the LaTeX editor or by Paste LaTeX makes the old equation a
tracked deletion that still holds its label bookmarks. When the new equation keeps one of those labels, `InsertXML`
silently drops the new bookmark of the same name (docs/WORD-BEHAVIOR.md, "Bookmarks and fields"). No message is
shown; references then point into the deleted equation, and after Accept All the label is gone and its references are
empty (probe T1–T6, T14, T18 on main; "Replacing a labelled equation with Track Changes on" in WORD-BEHAVIOR.md).

A bookmark name exists once in a document, so no replacement can keep the label for both Accept All and Reject All.
The human chose (2026-12-29) to refuse such a replacement with a message and leave the document unchanged, as the
Labels window already refuses a rename while changes are being tracked.

Success means no replacement with Track Changes on loses a kept label silently: it is refused, and every other
replacement behaves as today.

No earlier spec lists this as a limitation. Task 20261220-edit-numbered made replacements keep labels (probed with
Track Changes off); task 20261220-rename-label refuses renames while tracking (`RenameWhileTracking`).

## 2. Requirements

- **R1 (refusal):** With Track Changes on (`Document.TrackRevisions` true), replacing an existing equation with an
  equation is refused when the new equation has a label the old equation has.
  - This applies to the LaTeX editor's Replace and to Paste LaTeX over a selected whole equation.
  - It applies whether or not the label is referenced, and to `\tag{…}\label{…}` labels too.
  - Example: `\begin{equation}a\label{eq:a}\end{equation}` replaced with `\begin{equation}c\label{eq:a}\end{equation}`
    is refused.
- **R2 (message):** the refusal shows the error message `ReplaceKeepsLabelWhileTracking` with the first such label, in
  the old equation's document order (3.2).
  - Japanese: 「変更履歴の記録中は、ラベル eq:a を残したまま置き換えられません。」
  - English: "Cannot replace while changes are being tracked: the replacement keeps the label eq:a."
- **R3 (nothing changed):** a refused replacement changes nothing and adds no undo step. The text, equations,
  bookmarks, fields, revisions and Track Changes setting stay as they were. The editor stays open with its text, as
  after the other refusals at Replace; Paste LaTeX returns false.
- **R4 (other replacements unchanged):** these behave as today:
  - with Track Changes on, a replacement whose new equation keeps none of the old labels (new labels, no labels, an
    old equation without labels);
  - a replacement by a reference or a TeX logo;
  - every replacement with Track Changes off;
  - insertions and conversions that do not replace an equation.
- **R5 (precedence):** the existing refusals are checked first: a new label already used elsewhere (`LabelAlreadyUsed`) and a
  referenced label the replacement removes (`EditorReferencedLabel`) keep their messages, also when the replacement
  keeps another label.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public API. The change is in `CorrectEqn.Conversion.LatexSelectionConverter` and `CorrectEqn.UI.UiStrings`
(both internal).

```csharp
// UiStrings: the message of R2. {0} is the label as written in \label{…}.
internal abstract string ReplaceKeepsLabelWhileTracking { get; }

// LatexSelectionConverter: true (after showing the message) when Track Changes is on and labels contains one of
// oldLabels.
private static bool KeepsLabelWhileTracking(Word.Document document, string[] oldLabels, IReadOnlyList<string> labels)
```

### 3.2 Behavioral contract

- **Where it runs:** in `ConvertOrPaste`, on the equation path, right after
  `if (RemovesReferencedLabel(range.Document, oldLabels, labels)) return false;` and before `InsertEquation`:

  ```csharp
  if (KeepsLabelWhileTracking(range.Document, oldLabels, labels)) return false;
  ```

  - `HasLabelConflict` and `RemovesReferencedLabel` stay before it (R5).
  - The reference and logo path (`InsertReferenceOrLogo`) does not change; a reference has no labels to keep.
  - Everything before this point reads only. A refusal therefore happens before `InsertionState` opens its custom undo
    record and changes nothing (R3).
- **`KeepsLabelWhileTracking`:**
  - It returns false without reading Word when `oldLabels` is empty. `oldLabels` is empty unless the call replaces an
    equation (`ReadOldLabels` runs only when `replacing`).
  - Otherwise it reads `document.TrackRevisions` and returns false when it is false. `CheckSelectionStory` has
    already read the same property without error 4605 for this call (through `CheckInsertionTarget`, for the editor and
    for Paste LaTeX), so no separate handling of that error is added.
  - Otherwise it takes the first entry of `oldLabels` (bookmark order, as `ReadOldLabels` returns it) that `labels`
    contains, compared with ordinal string equality as `List.Contains` / `Enumerable.Contains` does. It returns
    false when there is none.
  - Otherwise it writes the debug line `Refused: label kept while tracking: <label>`, shows
    `string.Format(UiStrings.Current.ReplaceKeepsLabelWhileTracking, label)` with `Messages.ShowError`, and returns true.
  - Examples (probe T15, T16): old rows `eq:a`, `eq:b` and new rows `eq:b`, `eq:a` name `eq:a`; old `eq:a`, `eq:b`
    (unreferenced) and new `eq:b` only name `eq:b`.
- **Messages:** one new `UiStrings` entry `ReplaceKeepsLabelWhileTracking`, declared right after
  `EditorReferencedLabel`, with each override right after that entry's override:
  - Japanese: `"変更履歴の記録中は、ラベル {0} を残したまま置き換えられません。"`
  - English: `"Cannot replace while changes are being tracked: the replacement keeps the label {0}."`

  The same message serves the editor and Paste LaTeX, as `EditorReferencedLabel` does. The caption is `CorrectEqn`
  (`Messages.ShowError`).
- **Caller results:** `ConvertOrPaste` returns false. The editor then keeps the window open and gives the text box
  focus (`EditorWindow.Insert`, unchanged); `LastEditorInsertion` is not touched. Paste LaTeX returns false.
- **Exceptions, threading:** unchanged. A COM error from Word reaches `ConvertOrPaste`'s existing handlers as for
  the other reads.

Observed results that the Word check of section 7 pins (prototype `probes/prototype.diff.txt`,
`probes/result-prototype.txt`; main in `probes/result-current.txt`). In the text, a numbered display
equation `a` with number 1 reads `` `r `` + U+1D44E + `#(1)` + `` `r `` (the math paragraph, 35 characters with the
field's code and marks) and its paragraph mark.

| Case (probe) | Main | Prototype |
|---|---|---|
| Editor or paste, keep the referenced `eq:a` (T1–T4, T22) | No message; bookmark only on the deleted equation; Accept All → no bookmark, reference empty | Refused (R2 with `eq:a`); unchanged; one undo undoes the earlier reference conversion |
| Editor or paste, keep the unreferenced `eq:a` (T5, T6) | No message; Accept All → no bookmark | Refused with `eq:a`; unchanged |
| `\tag{A}\label{eq:t}` → `\tag{C}\label{eq:t}`, referenced (T14) | Accept All → reference empty | Refused with `eq:t`; unchanged |
| New label `eq:b`, old `eq:a` unreferenced (T7, T8) | `CEq_eq_cb` on the new equation (5–33), `CEq_eq_ca` on the deleted one (41–69); Accept All keeps `CEq_eq_cb`, Reject All `CEq_eq_ca` | Same as main |
| Drop the referenced `eq:a` (T10, T17) | `Cannot replace: the label eq:a is referenced in the document.` | Same as main |
| Track Changes off, keep `eq:a` (T11, T12, T21) | Bookmark 5–33 on the new equation, reference `1`; one undo restores | Same as main |

### 3.3 Structure

- **Add-in:** `CorrectEqn/Conversion/LatexSelectionConverter.cs` (the call and the method) and
  `CorrectEqn/UI/UiStrings.cs` (the entry and its two overrides). Nothing else in `CorrectEqn/` changes.
- **Word check:** a new script `tools/word-checks/Test-TrackedLabelReplace.ps1` with cases L1–L14 (section 7). It is
  built like `tools/word-checks/Test-EditorReferences.ps1`:
  - comment-based help, synopsis "Checks replacements of labelled equations with Track Changes on in hidden Word
    (issue #58, L1-L14).", and an example line with `-Case L1,L2`;
  - `-Configuration` and `-Case`;
  - `ConversionHarness.ps1`; setup conversions with `Invoke-Conversion`; Paste LaTeX with `Invoke-Paste` on the
    equation's `OMath.Range`; the editor through reflection as `Invoke-EditorReplacement` there (`ReadEquation`, then
    `InsertFromEditor` with replacing true and an `EditorConditions` of `CoversWholeParagraphs` and
    `LatexMacros.Empty`), returning the call's result and the messages instead of asserting them;
  - one new document per case, `FAIL:` lines, the closing count line and exit code 1 on failure.
- **`docs/DEVELOPMENT.md`:**
  - In "Story conversion checks", add
    `powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TrackedLabelReplace.ps1 -Configuration Release`
    to the command block, after the `Test-SectionBreaks.ps1` line.
  - In "Project layout", add a row after the `Test-SectionBreaks.ps1` row:
    `` | `tools/word-checks/Test-TrackedLabelReplace.ps1` | Checks replacements of labelled equations with Track Changes on (see Story conversion checks) | ``
- **`docs/WORD-BEHAVIOR.md`:** the probes are already recorded ("Replacing a labelled equation with Track Changes
  on"). Codex does not change it.
- **User guide:**
  - `docs/USAGE.md`, "Editing an existing equation": a new paragraph right after the paragraph that ends
    `then add the comment again.` (before the paragraph `Within the same Word session, …`), as one line:
    `While Track Changes is on, a replacement cannot keep any of the equation's labels; turn Track Changes off for such a replacement.`
  - `docs/USAGE.ja.md`, 「既存の数式の編集」: a new paragraph right after the paragraph that ends
    「数式の編集後にコメントを付け直してください。」 (before the next paragraph of that section), as one line:
    `変更履歴の記録中は、元の数式のラベルを残す置き換えはできません。このような置き換えは、変更履歴の記録をオフにしてから行ってください。`
  - Both go in a paragraph of their own (DEVELOPMENT.md, "User documentation": one feature per paragraph). The
    existing paragraph stays as it is, so `UserGuideDescribesReplacementUnderItsHeading` (Core tests), which matches
    the heading followed by that paragraph, is unaffected.
  - `docs/USAGE.md`, "Track Changes": a new last paragraph
    `While Track Changes is on, an equation cannot be replaced from the LaTeX editor or by pasting if the replacement keeps any of its labels ([Editing an existing equation](#editing-an-existing-equation)).`
  - `docs/USAGE.ja.md`, 「変更履歴」: a new last paragraph
    `変更履歴の記録がオンのときは、元の数式のラベルを残したまま、LaTeX エディタや貼り付けで数式を置き換えることはできません（[既存の数式の編集](#既存の数式の編集)）。`
- **README:** no change.

## 4. Constraints

- **Compatibility:** no API or setting change; one new message.
- **Dependencies:** none added.
- **Do not modify:**
  - `CorrectEqn.Core`;
  - `InsertionState`, `ConversionTarget`, `EquationFields`, `EquationLabelView` and the editor classes;
  - the existing Word checks and the harness (`tools/harness/`);
  - `docs/WORD-BEHAVIOR.md`;
  - the probes and results under `.agents/tasks/` (this task's included);
  - past task specs.
- **Conventions:** follow `.editorconfig` and the analyzers; the build uses `-warnaserror`. Code and comments in
  English.
- **Design rules** (from DEVELOPMENT.md):
  - "The add-in writes nothing to the document except the converted equation, the TeX and LaTeX logos converted from
    `\TeX` / `\LaTeX` outside math (…), reference fields, label bookmarks added or renamed from the Labels window, the
    codes of CorrectEqn reference fields rewritten by a rename, and updated results of CorrectEqn's own fields"
    (DEVELOPMENT.md, "Design rules"; the field-update details there do not apply to this task). A refusal writes
    nothing at all.
  - User-facing strings live in the add-in's string table (`UiStrings`), in Japanese and English.
  - A LaTeX editor session reads its conversion conditions once, when the editor opens (`EditorConditions`). Track
    Changes is not such a condition: it is read when Replace is pressed, as `CheckSelectionStory` already does.
- **User documents** (DEVELOPMENT.md, "User documentation"): describe what users can do and what is limited, not
  the implementation; the English and Japanese texts say the same; current behaviour, no release-note wording. The
  texts in 3.3 follow these rules; use them as given.
- **Existing tests whose expectations change:** none expected.
  - Core does not change. The only Core test that reads the user guide's replacement text,
    `CorrectEqn.Core.Tests/Writing/OmmlLatexWriterTests.cs` `UserGuideDescribesReplacementUnderItsHeading`, matches
    the heading "Editing an existing equation" / 「既存の数式の編集」 followed by its first paragraph; 3.3 adds new
    paragraphs after that one and leaves it unchanged. Found by reading the test; not run with the new texts.
  - Every existing replacement in the Word checks runs with Track Changes off (`Test-PasteReplace.ps1` E6, E7, E17
    and the others; `Test-EditorReferences.ps1`, `Test-EditorReadBack.ps1`, `Test-EditorRestore.ps1`), keeps no
    label (`Test-PasteReplace.ps1` E13, E14: inline `$a+b$`), or replaces with a reference
    (`Test-EditorReferences.ps1` E6). Found by reading the checks' `TrackRevisions` settings; the full Word suite was
    not run against the prototype, and the validation runs it on the implementation.

## 5. Non-goals

- Keeping the label through a tracked replacement (moving the bookmark to the new equation): rejected by the human,
  since Reject All would then lose the label.
- Replacing a display equation with Track Changes on adds an empty paragraph at the end of the document and puts the
  caret there (probe T13, T20; WORD-BEHAVIOR.md). Separate problem; not changed here.
- Pasting a reference over a labelled numbered equation with Track Changes on leaves a character after the field
  (probe T19). Separate problem; not changed here.
- No change to the Labels window, to conversion of a selection (it never replaces an equation), or to the refusals
  for equations that already have tracked changes.
- No check of the editor's text when it opens: the refusal comes at Replace, since the user may still remove the label.
- No other change in `LatexSelectionConverter`: `HasLabelConflict`, `RemovesReferencedLabel`, `ReadOldLabels`,
  `InsertReferenceOrLogo` and `ConvertOrPaste` (apart from the one added line) stay as they are; no shared helper is
  drawn out of them for the new method. No other `UiStrings` entry changes.

**Later note (2026-12-30)**: the Non-goals items on the empty paragraph after a tracked display replacement (T13, T20) and on the character left after a reference pasted over a numbered equation (T19) were resolved in task 20261229-tracked-display-replace (issues #71, #72).

## 6. Implementation freedom

- The internal shape of `KeepsLabelWhileTracking` within 3.2 (the method name and signature are given).
- The helpers of `Test-TrackedLabelReplace.ps1` (document setup, snapshot), within 3.3.

## 7. Acceptance criteria

Expected values are copied from the prototype's run (`probes/result-prototype.txt`; probe case in parentheses).
Main's results are in `probes/result-current.txt`.

### Word check (Automated, `tools/word-checks/Test-TrackedLabelReplace.ps1`, run by Claude)

**Documents.** Each case starts a new document with `Content.Text` set to its paragraphs joined by `` `r ``, Track
Changes off, and print layout. Each "converted" item is found with `Content.Duplicate.Find.Execute` and converted
with `Invoke-Conversion`, in the order given; any message there fails the case. Then, unless the row says "off",
`Document.TrackRevisions = $true`.

- `A` = `\begin{equation}a\label{eq:a}\end{equation}`, `C` = `\begin{equation}c\label{eq:a}\end{equation}`,
  `R` = `see \ref{eq:a}.`
- "Doc AR": paragraphs `A`, `R`; converted `A`, then `\ref{eq:a}`.
- "Doc AE": paragraphs `A`, `end`; converted `A`.
- "Doc LL": paragraphs `\begin{align}a\label{eq:a}\\b\label{eq:b}\end{align}`, `end`; converted the first.
- "Doc LR": as Doc LL, with `R` instead of `end`; converted the first, then `\ref{eq:a}`.

**Operations.** "Editor `X`" replaces `Document.OMaths.Item(1)` (`Item(2)` where the row says so) from the editor
with the LaTeX `X` (3.3). "Paste `X`" selects that equation's `Range` and calls `Invoke-Paste` with `X`.

**Snapshot** (compared before and after): `Document.TrackRevisions`; `Content.Text`; `OMaths.Count`;
`Paragraphs.Count`; each bookmark's name, start and end; each field's `Type`, `Code.Text` and `Result.Text`; each
revision's `Type`, start, end and text. The selection is not part of it: both operations select the equation first.

**Refused** with label `X` means:
- the call returns False (`InsertFromEditor`) or `$script:HarnessPasteResult` is False (paste);
- the only message is `CorrectEqn: Cannot replace while changes are being tracked: the replacement keeps the label X.`;
- the snapshot equals the one taken right before the operation;
- `Document.TrackRevisions` is still True.

**Undo after a refusal** means: one `Document.Undo(1)` undoes the setup's conversion of `\ref{eq:a}`, since the
refusal added no undo step: `Content.Text` then ends with `see \ref{eq:a}.` + `` `r ``, the document has one field
(`SEQ`) and the bookmark `CEq_eq_ca` 5–33, and `Document.TrackRevisions` is still True (T3, T22).

**Allowed** means: the call returns True (or paste result True) and there is no message.

| ID | Document | Operation | Expected | Req. |
|----|----------|-----------|----------|------|
| L1 | Doc AR (T1–T3) | Editor `C`; then undo | Refused with `eq:a`; undo after a refusal as above | R1–R3 |
| L2 | Doc AR (T4, T22) | Paste `C`; then undo | Refused with `eq:a`; undo after a refusal as above | R1–R3 |
| L3 | Doc AE (T5) | Editor `C` | Refused with `eq:a` | R1 |
| L4 | Doc AE (T6) | Paste `C` | Refused with `eq:a` | R1 |
| L5 | Paragraphs `\begin{equation}a\tag{A}\label{eq:t}\end{equation}`, `see \ref{eq:t}.`; converted the first, then `\ref{eq:t}` (T14) | Editor `\begin{equation}c\tag{C}\label{eq:t}\end{equation}` | Refused with `eq:t` | R1 |
| L6 | Doc LL (T15) | Editor `\begin{align}c\label{eq:b}\\d\label{eq:a}\end{align}` | Refused with `eq:a` | R2 |
| L7 | Doc LL (T16) | Editor `\begin{align}c\\d\label{eq:b}\end{align}` | Refused with `eq:b` | R2 |
| L8 | Doc LR (T17) | Editor `\begin{align}c\\d\label{eq:b}\end{align}` | Returns False; the only message is `CorrectEqn: Cannot replace: the label eq:a is referenced in the document.`; snapshot unchanged | R5 |
| L9 | Paragraphs `\begin{equation}x\end{equation}`, `A`, `R`; converted `\begin{equation}x\end{equation}`, `A`, `\ref{eq:a}` (T18) | Editor `C` on `OMaths.Item(2)` | Refused with `eq:a` | R1 |
| L10 | Doc AE (T7, T8) | Editor `\begin{equation}c\label{eq:b}\end{equation}`; then `TrackRevisions = $false`, `Revisions.RejectAll()`, `Fields.Update()` (as the probe did) | Allowed; bookmarks `CEq_eq_ca` 41–69 and `CEq_eq_cb` 5–33; `OMaths.Count` 2. After rejecting: bookmarks `CEq_eq_ca` 5–33 only, `OMaths.Count` 1, no revisions | R4 |
| L11 | Doc AE (T7) | Editor `\begin{equation}c\label{eq:b}\end{equation}`; then `TrackRevisions = $false`, `Revisions.AcceptAll()`, `Fields.Update()` (as the probe did) | Allowed; after accepting: bookmarks `CEq_eq_cb` 5–33 only, `OMaths.Count` 1, no revisions | R4 |
| L12 | Doc AE (T9) | Editor `\begin{equation}c\end{equation}`; then `TrackRevisions = $false`, `Revisions.AcceptAll()`, `Fields.Update()` (as the probe did) | Allowed; before accepting the bookmark `CEq_eq_ca` 41–69 only and `OMaths.Count` 2; after: no bookmarks, `OMaths.Count` 1 | R4 |
| L13 | Doc AR, off (T11, T21) | Editor `C`; then undo | Allowed; `Content.Text` as before the operation except that the equation's U+1D44E (italic a) is U+1D450 (italic c); fields as before (SEQ result `1`, REF result `1`, paragraph 2 `see 1.`); bookmark `CEq_eq_ca` 5–33; no revisions; one `Undo(1)` restores the snapshot taken before the operation | R4 |
| L14 | Doc AR, off (T12) | Paste `C` | Allowed; as L13 without the undo | R4 |

- The probe prints characters above U+007E as `?` and compared its snapshots in that form, so for L13 and L14 it
  showed the text `<P>??#(1)<P><P>see 1.<P>` both before and after the replacement and could not tell the old letter
  from the new one. The new letter U+1D450 is Word's math italic for `c`, as `Test-EditorReferences.ps1` E6 reads `b`
  as U+1D44F; the whole-text restore by one undo in L13 was likewise seen only in that form.
- L10–L12 do not compare the whole text: replacing a display equation with Track Changes on also adds an empty last
  paragraph (Non-goals), which a later fix may remove.
- On main (`result-current.txt`): L1–L7 and L9 fail (no message, the call returns True); L8 and L10–L14 pass.
- `InsertFromEditor` runs by reflection in the check's own process, where `UiStrings` falls back to English;
  `Test-PasteReplace.ps1` calls `UiStrings.UseForTests($false)` there, which the new check may do too.

**Later note (2026-12-30)**: the item on L10–L12 ("replacing a display equation with Track Changes on also adds an empty last paragraph"): the paragraph is no longer added since task 20261229-tracked-display-replace (issue #71); L10–L12 passed unchanged there.

### Review case (Claude)

| ID | Check | Req. |
|----|-------|------|
| A1 | `KeepsLabelWhileTracking` follows 3.2 (empty check first, then `TrackRevisions`, the first old label in order, the debug line, the message) and is called only at the place given, after `RemovesReferencedLabel`. `UiStrings` has the entry and both texts exactly as 3.2. The DEVELOPMENT.md and USAGE texts match 3.3 | R1–R5 |
| A2 | Every existing Word check of DEVELOPMENT.md "Story conversion checks" and the Core and Update tests pass unchanged in section 8 | R4 |

### Manual case

**Common start:** close Word. With the Office display language Japanese, start Word with a blank document. In the
ribbon, 「校閲」 tab, turn 「変更履歴の記録」 off if it is on. Set the input mode to half-width alphanumeric (any way).

**Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Req. | Verification |
|----|--------------------------------|-----------------|------|--------------|
| M1 | 1. In the document, type `\begin{equation}a\label{eq:a}\end{equation}`, press Enter, and type `see \ref{eq:a}.` 2. Triple-click the first paragraph. 3. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX → 数式」. 4. In the second paragraph, click between the letters r and e of `\ref{eq:a}`. 5. Click 「LaTeX → 数式」 again. 6. In the ribbon, 「校閲」 tab, click 「変更履歴の記録」 so that it is on. 7. Click the letter a of the equation in the first paragraph. 8. In the ribbon, 「挿入」 tab, 「LaTeX」 group, click 「LaTeX エディタ」. 9. In the editor's window, press Ctrl+Enter. 10. Click 「OK」 in the message box. 11. Close the editor's window with its × button. | After step 5 the second paragraph ends with `1.`. After step 9 a message box titled 「CorrectEqn」 reads 「変更履歴の記録中は、ラベル eq:a を残したまま置き換えられません。」. After step 10 the editor's window is still open, titled 「LaTeX エディタ - 数式の編集」, and its text contains `\label{eq:a}`; the document still shows the equation a with (1) and the second paragraph ending with `1.`; no text in the document is underlined or struck through. After step 11 the window closes without a question. | R1–R3 | Manual |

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
# every command of DEVELOPMENT.md "Story conversion checks", Test-TrackedLabelReplace.ps1 included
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
