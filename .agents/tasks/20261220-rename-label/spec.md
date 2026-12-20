# Rename a label from the Labels window

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261220-rename-label
- Branch: agents/edit-label

---

## 1. Objective

A label, once converted or added, cannot be renamed: the bookmark name is fixed, and every reference field names it.
After this change the Labels window renames the label of a row. The equation keeps its number, every CorrectEqn
reference to the label in the document points to the new name and shows the same number, and one undo restores the
old name with all its references.

Decided with the human (2026-12-20): the entry point is the Labels window only (the editor is unchanged); no
removing; a used name is refused; references are rewritten without updating fields; the rename is refused while
Track Changes is on, when the equation or a reference to the label has tracked changes, and when a field other than
a CorrectEqn reference uses the bookmark; no progress display; one undo step.

Word behaviour this relies on (docs/WORD-BEHAVIOR.md, "Renaming the references to a label" and its subsections,
2026-12-20):

| ID | Finding |
|----|---------|
| W1 | `Bookmarks.Add(new, oldBookmark.Range)`, `Field.Code.Text = " REF <new> \h \* CHARFORMAT "` on each reference, then `Bookmarks(old).Delete()` inside one `UndoRecord` custom record: each reference keeps its shown number; a later update of every field shows the same number; saved and reopened, the new codes and bookmark stay; one `Document.Undo(1)` restores the old codes and bookmark (main text, footnotes, comments, header, text box; fresh and reopened documents; references added by `Fields.Add` or converted by the add-in) |
| W2 | Without `Field.Update()` the rename takes 0.14–0.3 s for 100 references, 6–21 s for 1000, about 77 s for 3000 in one story; updating each field makes it 3–10 times slower |
| W3 | With Track Changes on, `Code.Text = …` keeps the old code as a deletion and inserts the new one: the field's code reads both, and the reference breaks |
| W4 | With Track Changes off, rewriting the code of a reference with tracked formatting turns that formatting into untracked formatting (reject all no longer removes it); insertions and deletions over a reference survive |
| W5 | A reference whose code was set again with Track Changes on reads `" REF X \h \* CHARFORMAT  REF X \h \* CHARFORMAT "`: it uses the bookmark but does not have the exact code, and breaks when the bookmark is renamed |
| W6 | Asking each of 1000 fields' ranges for `Revisions.Count` takes 21–43 s; `Revisions.Count` once per story takes 0.1–0.8 s; comparing each story's revision positions with each reference's begin and end costs about as much as the scan (1.3–1.7 s for 1000 with ten revisions) |

## 2. Requirements

- R1: For a row with a label, the Labels window offers **Rename Label...**; the user enters a new label, and a valid
  one replaces the old label (3.3).
- R2: After the rename, the row's bookmark has the new name and the same range; every CorrectEqn reference field to
  the old label, in every story, refers to the new one and shows the same text; nothing else in the document changes.
- R3: An invalid or used label, Track Changes on, tracked changes on the equation or its references, and other fields
  that use the bookmark are refused with a message; the document does not change.
- R4: The rename is one undo step that restores the old bookmark and every reference code. The selection does not
  change.
- R5: Everything else of the Labels window and of the add-in stays as it is.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 API

Core (`CorrectEqn.Core/Numbering/EquationFieldCodes.cs`, class `EquationFieldCodes`):

```csharp
// True when the field code, split into tokens at white space and double quotes, has a token equal to the bookmark
// name, ignoring case (Word bookmark names are case-insensitive). ArgumentNullException for a null argument.
public static bool MentionsBookmark(string code, string bookmarkName);
```

Examples: `" REF CEq_eq_ca \h \* CHARFORMAT "`, `" REF CEq_eq_ca \h "`, `" PAGEREF CEq_eq_ca \h "`,
`" HYPERLINK \l \"CEq_eq_ca\" "`, `"CEq_eq_ca"`, `" REF ceq_EQ_CA "` → true for `CEq_eq_ca`;
`" REF CEq_eq_cab \h "`, `" REF XCEq_eq_ca "`, `""` → false.

Add-in (`CorrectEqn/Numbering/EquationLabelView.cs`), internal so that the check script can call it by reflection:

```csharp
// Renames the row's label. Returns null on success or when label equals the row's label (nothing changed),
// otherwise the message to show (nothing changed).
internal static string? RenameLabel(Word.Application application, NumberedRow row, string label);
```

`EquationFields.ReferenceCode` and the exact-code recognition used by `EquationFields.References` are reused for
"CorrectEqn reference" (code exactly ` REF <name> \h \* CHARFORMAT `, type `wdFieldRef`).

### 3.2 Renaming (`RenameLabel`)

`row.Label` is not null (the window offers the button only then). Let `old` be the bookmark name of `row.Label`
(`EquationLabels.TryGetBookmarkName`) and `name` the one of `label`. Checks in this order; the first failure returns
its message and changes nothing:

1. `label` is exactly `row.Label` (ordinal): return null, change nothing (no undo record).
2. Empty: `EmptyLabel`. 3. Not referable: `LabelNotReferable` with the label. 4. Too long: `LabelTooLong` with the
   label. 5. `Document.Bookmarks.Exists(name)`: `LabelAlreadyUsed` with the label. (2–5 are the existing checks and
   strings of `AddLabel`, in the same order.)
6. `Document.TrackRevisions` is true: `RenameWhileTracking` (W3).
7. One pass over every field of every story (each `StoryRanges` entry and its `NextStoryRange` chain):
   - a CorrectEqn reference to `old` is a *target*;
   - any other field whose code `MentionsBookmark(code, old)` is an *other field*.
   Then:
   - if the equation (the `OMath` that holds the row) or a target overlaps a tracked change: `RenameTrackedChanges`
     with the old label. A target's extent is from `Field.Code.Start - 1` to `Field.Result.End + 1`; it overlaps a
     revision of its own story when the ranges share a position. Revisions are read only from stories whose
     `Revisions.Count` is not zero, and are compared by positions (W6): never ask a field's range for its revisions;
   - otherwise, if there is an other field: `RenameOtherFields` with the old label and `old` (W5).

Then, in one custom undo record (`UndoRecord.StartCustomRecord(RenameUndoEntry)`, `EndCustomRecord` in `finally`):
`Document.Bookmarks.Add(name, <old bookmark>.Range)`; for each target `Field.Code.Text = EquationFields.ReferenceCode(name)`;
`Document.Bookmarks.Item(old).Delete()`. No field is updated (W1, W2), no other field or text is touched, the selection
is not changed. An unexpected exception: the record is closed, and the dialog shows `UnexpectedError` + the exception
message (as `AddLabel` does).

The fields found in step 7 are the ones rewritten (the document is not scanned twice).

### 3.3 Window and dialog

- Buttons, in this order: Copy \eqref, Copy \ref, Add Label..., `RenameLabelButton`, Close. `RenameLabelButton` is
  enabled only for a row with a label. Enter / double-click are unchanged (copy `\eqref` for a row with a label, open
  the add dialog for a row without one).
- **Rename Label...** with `Document.TrackRevisions` true does not open the dialog: it shows `RenameWhileTracking`
  (`MessageBox`, error icon, title `RenameLabelTitle`, owned by the window), and the window stays open. `RenameLabel`
  keeps its own check (3.2 step 6). Changed with the human's approval (2026-12-20, after M1-M6 passed).
- Rename dialog (modal, owned by the window): title `RenameLabelTitle`; the prompt `RenameLabelPrompt` with the row's
  `Number` and label, on two lines; a text box holding the current label, all of it selected and focused; OK and
  Cancel (Enter / Esc). OK calls `RenameLabel` with the wait cursor shown over the dialog. On a message: show it
  (`MessageBox`, error icon, the dialog's title), keep the dialog open with the text selected. On success: close the
  dialog; the list shows the row with the new label, still selected; the window stays open.

### 3.4 Strings (UiStrings, both languages)

| Key | Japanese | English |
|-----|----------|---------|
| `LabelsScreenTip` (changed) | カーソル位置の数式のラベルを表示し、ラベルを付けたり変更したりします | Shows the labels of the equation at the cursor, and adds or renames labels |
| `RenameLabelButton` | ラベルを変更... | Rename Label... |
| `RenameLabelTitle` | CorrectEqn - ラベルの変更 | CorrectEqn - Rename Label |
| `RenameLabelPrompt` ({0}: `Number`, {1}: label) | 式({0})のラベル {1} を変更します。⏎新しいラベル: | Rename the label {1} of equation ({0}).⏎New label: |
| `RenameUndoEntry` | ラベルを変更 | Rename Label |
| `RenameWhileTracking` | 変更履歴の記録中は、ラベルを変更できません。 | Labels cannot be renamed while changes are being tracked. |
| `RenameTrackedChanges` ({0}: label) | 数式またはその参照に変更履歴があるため、ラベル {0} を変更できません。 | Cannot rename the label {0}: the equation or a reference to it has tracked changes. |
| `RenameOtherFields` ({0}: label, {1}: bookmark) | CorrectEqn の参照ではないフィールドがブックマーク {1} を使っているため、ラベル {0} を変更できません。 | Cannot rename the label {0}: a field that is not a CorrectEqn reference uses the bookmark {1}. |

⏎ is a line break, as in `AddLabelPrompt`.

### 3.5 Documentation

- docs/USAGE.ja.md, "参照とラベル", after the sentence ending 「追加したラベルは、元に戻す操作 1 回で取り消せます。」, add:

  > ラベルの付いた行を選んで **ラベルを変更...** を押すと、ラベルの名前を変更できます。新しい名前には `\label` と
  > 同じ規則が適用されます。文書内のすべての参照(本文・脚注・文末脚注・コメント・テキストボックス・ヘッダー・
  > フッター)が新しい名前を指すように書き換えられ、表示される番号は変わりません。変更は、元に戻す操作 1 回で
  > 取り消せます。変更履歴の記録中、数式やその参照に変更履歴があるとき、CorrectEqn の参照ではないフィールド
  > (Word の「相互参照」で挿入したものなど)がそのブックマークを使っているときは変更できません。参照の多い文書では、
  > 変更に数十秒かかることがあります。

  and change 「文書を変更するのは **ラベルを付ける...** だけです。」 to 「文書を変更するのは **ラベルを付ける...** と
  **ラベルを変更...** だけです。」
- docs/USAGE.md, the same places:

  > Select a row with a label and press **Rename Label...** to rename the label. The new name follows the same rules
  > as `\label`. Every reference in the document (main text, footnotes, endnotes, comments, text boxes, headers and
  > footers) is rewritten to the new name, and the numbers shown do not change. One undo reverts the rename. A label
  > cannot be renamed while changes are being tracked, when the equation or a reference to it has tracked changes,
  > or when a field that is not a CorrectEqn reference (such as one inserted with Word's Cross-reference) uses its
  > bookmark. In documents with many references, renaming can take tens of seconds.

  and change "Only **Add Label...** changes the document" to "Only **Add Label...** and **Rename Label...** change
  the document" (keeping the rest of that sentence).
- docs/DEVELOPMENT.md, design rule "The add-in writes nothing to the document except …": "label bookmarks added from
  the Labels window" becomes "label bookmarks added or renamed from the Labels window, the codes of CorrectEqn
  reference fields rewritten by a rename". (Claude adds the tools table row for the new check script.)

## 4. Constraints

- Compatibility: existing behavior unchanged except as stated (3.3, 3.4). No change to conversion, the editor, or
  `AddLabel`.
- Dependencies: none new.
- Design rules (docs/DEVELOPMENT.md):
  - Core must not reference Office or VSTO. `MentionsBookmark` is in Core; label rules stay in `EquationLabels`.
  - Ranges come from the row's own story (`Duplicate` + `SetRange`), never from `Document.Range` or the first story of
    a type: equations and references may be in footnotes, endnotes, comments, text boxes, headers, footers.
  - Every story is visited as `EquationFields.References` does (`StoryRanges` and each `NextStoryRange`).
  - Code and comments in English. User-facing strings only in `UiStrings`, Japanese and English.
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`).
  - Do not change Word application-wide settings (view options, `Bookmarks.ShowHidden`, `ShowFieldCodes`, etc.).
  - Debug log: guarded `DebugLog` calls only (Release must contain none; `tools/Test-DebugLog.ps1`).
- Performance (W2, W6): no `Field.Update()` and no `Fields.Update()` in the rename; no `Revisions` of a field's range;
  one scan of the document's fields.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.
- Do not edit `tools/` or `docs/WORD-BEHAVIOR.md` (Claude maintains them).
- Existing tests: the change adds a Core method and add-in code only; all existing tests pass unchanged.

## 5. Non-goals

- Renaming in the LaTeX editor (a changed `\label` in a replacement keeps today's rule: a referenced label that
  disappears is refused).
- Removing labels; renaming several labels at once; renaming fields other than CorrectEqn references.
- Progress display, cancellation, or a confirmation before renaming.
- Changing `AddLabel`, the bookmark name encoding, or how references are converted.

## 6. Implementation freedom

- Whether the add and rename dialogs share one dialog class; control sizes (compact, readable at the default UI font).
- How the scan of step 7 is split into methods; data structures for revision positions.
- Debug log lines for the rename path.

## 7. Acceptance criteria

Automated checks: Core tests (A1), and `tools/Test-LabelRename.ps1` (written by Claude before implementation; it
calls `ReadRows` and `RenameLabel` by reflection in a hidden Word, as `tools/Test-LabelAddition.ps1` does).
"Unchanged" means: every story's text, the bookmark names and ranges, every field's code and result, and the
document's revisions (count, type and text).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `MentionsBookmark` with the 3.1 examples; null code or name | as stated; ArgumentNullException | 3.1 | Automated (Core) |
| A2 | `\begin{equation}x\label{eq:a}\end{equation}` and `\begin{equation}y\label{eq:ab}\end{equation}` converted; `\eqref{eq:a}` converted in the main text, a footnote, an endnote, a comment, a text box, the primary header and footer; `\ref{eq:ab}` in the main text; `RenameLabel(row of eq:a, "eq:c")` | null; bookmark `CEq_eq_ca` gone, `CEq_eq_cc` with `CEq_eq_ca`'s old range; every `\eqref{eq:a}` field has code ` REF CEq_eq_cc \h \* CHARFORMAT ` and result `(1)`; the `\ref{eq:ab}` field unchanged; every story's text unchanged; `ReadRows` gives `eq:c`; after `Fields.Update()` on every story the results are the same | R1, R2 | Automated (script) |
| A3 | A2's rename, then one undo | Unchanged against before the rename | R4 | Automated (script) |
| A4 | A2's rename, then save as .docx and reopen | Bookmark `CEq_eq_cc` and the codes of A2 are kept | R2 | Automated (script) |
| A5 | On A2's document before renaming: `""`, `a{b`, a 37-character lowercase label, `eq:ab` | `EmptyLabel`, `LabelNotReferable`, `LabelTooLong`, `LabelAlreadyUsed`; unchanged | R3 | Automated (script) |
| A6 | `RenameLabel(row of eq:a, "eq:a")` | null; unchanged | 3.2 | Automated (script) |
| A7 | Track Changes on (`TrackRevisions = true`), then rename to `eq:c` | `RenameWhileTracking`; unchanged; Track Changes still on | R3 | Automated (script) |
| A8 | Separate documents, Track Changes off at the rename, each with eq:a and one `\eqref{eq:a}` in the main text: (a) the reference converted with Track Changes on; (b) the reference deleted with Track Changes on; (c) the reference made bold with Track Changes on; (d) the equation converted with Track Changes on; (e) the reference in a footnote, converted with Track Changes on | `RenameTrackedChanges` with `eq:a`; unchanged | R3 | Automated (script) |
| A9 | As A8 but the only tracked change is a word typed with Track Changes on in another paragraph of the main text | null; renamed as in A2; the typed revision unchanged | R2 | Automated (script) |
| A10 | Separate documents with eq:a, one `\eqref{eq:a}`, and one more field: (a) ` REF CEq_eq_ca \h ` added by `Fields.Add`; (b) ` PAGEREF CEq_eq_ca \h `; (c) the `\eqref` field's code set again with Track Changes on, then Track Changes off (W5) | `RenameOtherFields` with `eq:a` and `CEq_eq_ca`; unchanged | R3 | Automated (script) |
| A11 | `x\tag{A}\label{eq:t}` converted; `\begin{align}a\label{eq:p}\\b\label{eq:q}\end{align}` converted; `\[ y \tag{B}\label{eq:f} \]` converted in a footnote; each with one `\eqref` to its label in the main text; rename `eq:t`→`eq:t2`, `eq:q`→`eq:q2`, `eq:f`→`eq:f2` | Each new bookmark has its old range; the references show `(𝐴)`, `(2)`, `(𝐵)`; the bookmark of `eq:p` unchanged | R2 | Automated (script) |
| A12 | Existing tests and checks | All pass | R5 | Automated |

Manual cases. Every manual case starts the same way: close every Word window, start Word, open a new blank document,
and check that **校閲 → 変更履歴の記録** is off. "Convert" means: select the text given (exactly those characters)
and press **挿入 → LaTeX → LaTeX → 数式**. "Open the Labels window" means: click on the `a` of the equation, then
press **挿入 → LaTeX → ラベル**. "Type" means pressing keys without clicking first. "Paragraph 1" and "paragraph 2"
are typed as the first and second paragraphs (Enter between them).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see \eqref{eq:a}.` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; convert `\eqref{eq:a}`; open the Labels window; click **ラベルを変更...**; type `eq:new`; press Enter; click **閉じる**; press Ctrl+A in the document, then F9 | When the dialog opens, its title is 「CorrectEqn - ラベルの変更」, it reads 「式(1)のラベル eq:a を変更します。」 and 「新しいラベル:」, and its text box shows `eq:a` selected. After Enter the dialog is closed and the window's list shows `(1)  eq:new`, selected. After F9 paragraph 2 reads `see (1).` (no 「エラー!」 text) | R1, R2 | Manual |
| M2 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see \eqref{eq:a}.` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; convert `\eqref{eq:a}`; open the Labels window; click **ラベルを変更...**; type `eq:new`; press Enter; click **閉じる**; press Ctrl+Z once in the document; open the Labels window | The list shows `(1)  eq:a`; paragraph 2 reads `see (1).` | R4 | Manual |
| M3 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `\begin{equation}c=d\label{eq:b}\end{equation}` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; convert `\begin{equation}c=d\label{eq:b}\end{equation}`; open the Labels window; click **ラベルを変更...**; type `eq:b`; press Enter; click **OK** in the message box; click **キャンセル** in the dialog | After Enter a message box titled 「CorrectEqn - ラベルの変更」 reads 「ラベルは既に使われています: eq:b」. After OK the dialog is still open with `eq:b` selected. After キャンセル the list shows `(1)  eq:a` | R3 | Manual |
| M4 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see \eqref{eq:a}.` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; turn **校閲 → 変更履歴の記録** on; convert `\eqref{eq:a}`; turn **校閲 → 変更履歴の記録** off; open the Labels window; click **ラベルを変更...**; type `eq:new`; press Enter | A message box titled 「CorrectEqn - ラベルの変更」 reads 「数式またはその参照に変更履歴があるため、ラベル eq:a を変更できません。」 | R3 | Manual |
| M5 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1 and `see ` as paragraph 2; convert `\begin{equation}a=b\label{eq:a}\end{equation}`; at the end of paragraph 2, insert a cross-reference to the bookmark `CEq_eq_ca` as its bookmark text with Word's **参考資料 → 相互参照** dialog (any way), and close that dialog; open the Labels window; click **ラベルを変更...**; type `eq:new`; press Enter | A message box titled 「CorrectEqn - ラベルの変更」 reads 「CorrectEqn の参照ではないフィールドがブックマーク CEq_eq_ca を使っているため、ラベル eq:a を変更できません。」 | R3 | Manual |
| M6 | Type `\begin{equation}a=b\label{eq:a}\end{equation}` as paragraph 1; convert it; turn **校閲 → 変更履歴の記録** on; open the Labels window; click **ラベルを変更...** | No rename dialog opens; a message box titled 「CorrectEqn - ラベルの変更」 reads 「変更履歴の記録中は、ラベルを変更できません。」. After its **OK**, the Labels window is still open | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/Test-LabelRename.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-LabelAddition.ps1 -Configuration Release
```

plus the other hidden-Word checks listed in docs/DEVELOPMENT.md "Story conversion checks". Codex cannot run MSBuild
or Word here; Claude runs those. M1–M6 are checked by the human in Word.

## 9. Open questions

(none)
