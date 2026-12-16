# Convert LaTeX that has tracked changes

- Status: Approved
- Task ID: 20261216-tracked-revisions
- Branch: agents/issue-1-tracked-revisions
- Changed after approval (2026-12-17, human's decision): R5b refuses every conversion in the Original view while
  Track Changes is on, whatever the target holds, since the converted equation would not be visible there; the
  Original-view-only handling of the implementation is removed (A20, A25, M4, the message and the README follow).

---

## 1. Objective

GitHub issue #1. The add-in reads LaTeX with `Range.Text`, which contains tracked deletions only in All Markup. So
the same LaTeX converts differently by markup view: in All Markup deleted text is converted with the rest (a replaced
`+` → `-` gives `a−+b` without an error), in the other views the caret finds nothing. A conversion also merges earlier
deletions in the LaTeX into its own deletion, so rejecting only the conversion loses another author's deletions; with
Track Changes off it drops the LaTeX's revisions silently.
Success: tracked LaTeX converts as it reads with all changes accepted, in every view; with Track Changes on, earlier
revisions survive the conversion; where that cannot be done safely, the conversion is refused and nothing changes.

## 2. Requirements

Terms. A *revision* is a tracked change (`Revision`). The *target* is the range the conversion replaces: the selection
(after the existing trimming), or the math or reference found at the caret. *Left-out text* is text inside a tracked
deletion or moved-from text (`wdRevisionDelete`, `wdRevisionMovedFrom`). The *final text* of a range is its text with
left-out text removed; inserted and moved-to text is part of it. A paragraph mark is text like any other: a deleted
mark is left out, so in the final text its paragraph and the next one are one *final paragraph*; an inserted mark
splits a final paragraph. *Formatting revisions* are `wdRevisionProperty`,
`wdRevisionParagraphProperty` and `wdRevisionStyle`. The *markup views* are All Markup, Simple Markup and No Markup;
*Original* is the view that shows the document before the revisions (`RevisionsFilter.View = wdRevisionsViewOriginal`).

- R1 (final text): the add-in reads the final text wherever it reads LaTeX: equations and references, from a selection
  and from the caret, the names in `\label`, `\ref` and `\eqref` (so a label's bookmark is made for its final name
  only, and references resolve by their final names), the whole-paragraph (display) decision (made on final paragraphs), and the text shown in error
  messages. The result does not depend on which markup view is shown.
- R2 (caret): math or a reference is found around the caret in the final text of its final paragraph. A caret inside
  left-out text counts as being where that text was removed from the final text. Left-out text never ends a piece of
  the paragraph the way an equation, field or shape anchor does.
- R3 (earlier revisions kept): with Track Changes on and revisions in the target, the conversion leaves the target's
  left-out text in place, with its revisions as they were, and records the equation as an insertion and the rest of the
  target as deletions. Then:
  - rejecting only the conversion's revisions gives the document as it was before the conversion, with every earlier
    revision and its author;
  - Accept All gives the same document as Accept All before the conversion followed by the same conversion without
    Track Changes;
  - revisions outside the target are not changed;
  - a label's bookmark made by the conversion is removed when the conversion's revisions are rejected (Word does this),
    and converting the same equation again afterwards makes it again.
  This holds for earlier revisions by other authors and by the user alike. Exception, from Word: a deletion the user
  made in the same Word session right before converting may be joined by Word with the conversion's deletion into one
  revision; rejecting that revision then restores both (docs/WORD-BEHAVIOR.md).
- R4 (Track Changes on, no revisions in the target): the conversion is recorded as now (the equation as an insertion,
  the LaTeX as a deletion), and Accept All gives the same document as the same conversion without Track Changes, in
  every markup view. (Today, in All Markup, a numbered display equation followed by a paragraph is merged with that
  paragraph after Accept All.) A revision elsewhere, such as a deleted paragraph mark right after the target, belongs
  to the final paragraphs and is handled by R1 and R3, not by this requirement.
- R5 (refusals): the conversion is refused with a message and the document, the selection and the undo list are left
  unchanged when:
  - R5a: Track Changes is off and the target has any revision (converting would accept them silently);
  - R5b: Track Changes is on and the view of the window is Original, whatever the target holds (the equation the
    conversion inserts would not be shown there). This check runs first, before the target is looked for;
  - R5c: the target has a revision of a type other than insertion, deletion, moved from, moved to and the formatting
    revisions.
  R5a and R5c run in this order after the target is found and before the LaTeX is converted (so they come before any
  LaTeX error and before the approximation question). With Track Changes off the Original view converts as before.
- R6 (unchanged elsewhere): with no revisions in the target and Track Changes off, nothing changes. One conversion
  stays one undo step; caret placement stays as now (see 3.2); results survive saving as .docx and reopening; the rules
  hold in every story where conversion works.
- R7 (README): both READMEs describe the behavior (3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None. `CorrectEqn.Core` does not change.

### 3.2 Behavioral contract

- Revisions in the target are those of `target.Revisions` (for the caret, of the found range). Revisions elsewhere in
  the paragraph or document only matter through R2 (the final text of the paragraph).
- Messages (string table, both languages; shown with `ShowError`):

  | Key | English | Japanese |
  |---|---|---|
  | `RevisionsWithTrackingOff` (R5a) | The LaTeX has tracked changes, and converting it now would accept them. Turn on Track Changes, or accept or reject the changes first. | 変換する LaTeX に変更履歴があります。このまま変換すると、それらの変更を承諾したことになります。変更履歴の記録をオンにするか、先に変更を承諾または元に戻してください。 |
  | `RevisionsInOriginalView` (R5b) | Track Changes is on and the Original view is shown, where the converted equation would not be visible. Switch to a view that shows the changes (for example Simple Markup) and convert again. | 変更履歴の記録がオンで、「初版」の表示になっています。この表示では変換した数式が見えません。「シンプルな変更履歴/コメント」など変更後の内容が見える表示に切り替えてから変換してください。 |
  | `RevisionsNotSupported` (R5c) | The LaTeX has a kind of tracked change that cannot be converted. Accept or reject it first. | 変換できない種類の変更履歴が LaTeX にあります。先に変更を承諾または元に戻してください。 |

- Error messages about the LaTeX show the final text around the error position (R1).
- Caret after conversion (kept as now, also with left-out text after the equation): after an inline equation or a
  reference, right after it, before any deleted text that follows; after a display equation, at the start of the first
  following paragraph that is not entirely left-out text, in the same container, or in a new empty paragraph added
  there when there is none (the existing rules for cells, notes and comments apply).
- Word's settings are not changed: the add-in does not turn Track Changes on or off, does not change the view, and does
  not accept or reject revisions.
- The add-in adds nothing to the document beyond what DEVELOPMENT.md "Design rules" allow; with Track Changes on, Word
  records those additions and the removal of the LaTeX as revisions.

### 3.3 Structure

- Project: `CorrectEqn` (add-in). Main changes in `LatexSelectionConverter.cs`; new private or internal helpers are
  free (§6). Three strings in `UiStrings.cs` (both languages).
- `tools/Test-TrackedRevisions.ps1` becomes a check: each case states its expected result, deviations print a `FAIL`
  line, the last line counts them, and the exit code is 1 when there is any (as `tools/Test-StoryConversions.ps1`). The
  exploratory switches (`-Replace`, `-Edit`, `-Again`) are removed; A17's second conversion is part of its check. `docs/DEVELOPMENT.md` lists the script in "Story conversion checks" and
  in the file table.
- README.md, section "Usage", two new paragraphs after the paragraph that starts "One conversion is one undo step":

  > With Track Changes on, a conversion is recorded as a change: the equation as an insertion and the LaTeX as a
  > deletion. LaTeX that already has tracked changes, including inserted or deleted paragraph marks, is converted as it
  > reads with all changes accepted, whichever markup view is shown. Rejecting the conversion later leaves the earlier
  > changes as they were; only a deletion of your own made just before converting may be joined with the
  > conversion's and restored with it.
  >
  > LaTeX with tracked changes is not converted while Track Changes is off, since the conversion would accept the
  > changes. While Track Changes is on, nothing is converted in the Original view, which would not show the result.

- README.ja.md, section 「使い方」, two new paragraphs after the paragraph that starts 「1 回の変換は、元に戻す操作 1 回分です」:

  > 変更履歴の記録がオンのときは、変換も変更履歴として記録されます（数式は挿入、LaTeX は削除）。すでに変更履歴のある
  > LaTeX は、段落記号の挿入や削除も含めて、どの表示でも、すべての変更を承諾した後の内容として変換されます。後から変換
  > だけを元に戻しても、それまでの変更履歴はそのまま残ります。ただし、変換の直前に自分で行った削除は、変換による削除と
  > まとめられ、一緒に元に戻ることがあります。
  >
  > 変更履歴の記録がオフのときは、変換すると変更を承諾したことになるため、変更履歴のある LaTeX は変換しません。
  > 変更履歴の記録がオンのときは、「初版」の表示では変換しません（変換した数式が表示されないため）。

## 4. Constraints

- Compatibility: Word 2013 or later; no change to Core or its tests.
- Dependencies: none added.
- Do not modify: generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings); `CorrectEqn.Core`.
- Conventions: `.editorconfig`; code and comments in English; user-facing strings only in `UiStrings` (Japanese and
  English).
- Design rules (from docs/DEVELOPMENT.md, for this task):
  - All positions (pieces of the target, revision bounds, inserted ranges, rollback selections, story lengths,
    paragraph counts) come from the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never
    from document-level ranges such as `Document.Range` or `Document.Revisions`.
  - The next paragraph for the caret stays in the same table cell and, for footnotes, endnotes and comments, the same
    note or comment; otherwise a paragraph is added there.
  - The add-in writes nothing to the document except the converted equation, reference fields, and updated results of
    its own fields (SEQ in main-text math zones, its REF fields).
  - `DebugLog` calls stay out of Release builds (`tools/Test-DebugLog.ps1`); log the target's revisions (type, bounds)
    and the pieces read, not their authors.
  - `Paragraphs`, their ranges and `Paragraphs.Count` depend on the markup view when a paragraph mark is a tracked
    deletion (docs/WORD-BEHAVIOR.md). Paragraph handling (finding the paragraph for the caret, the whole-paragraph
    decision, the extra paragraph mark after `InsertXML`, the next paragraph for the caret) must give the same result
    in every markup view.
  - Findings about Word go to `docs/WORD-BEHAVIOR.md` ("Tracked revisions").
- Existing tests whose expectations change: none. Core is not changed, and the add-in has no automated tests; all Core
  and Update tests pass unchanged. `tools/Test-StoryConversions.ps1` must still pass unchanged.

## 5. Non-goals

- Changing caret placement, inline/display rules, equation numbering, or anything when the target has no revisions and
  Track Changes is off.
- Revisions in comments (conversion there stays refused) and revision types beyond R5c's list (refused, not handled).
- Numbering of equations that are themselves inside tracked deletions, and references to them.
- Accepting, rejecting or otherwise editing revisions; changing Track Changes, the markup view or the user name.
- Refactoring unrelated code in `LatexSelectionConverter.cs`.

## 6. Implementation freedom

- How the final text and the pieces outside left-out text are computed, and how they map back to positions.
- How the target is replaced with Track Changes on and revisions in it, within R3 and the caret rule. The probe found one
  way that works (docs/WORD-BEHAVIOR.md, "Replacing piece by piece"): delete the parts outside left-out text from the
  last to the first, then insert over the first part, inside the custom undo record. Paragraph-mark handling for
  display equations and notes must keep the existing results.
- How the R4 paragraph fix is made, as long as R4 and R6 hold.
- Splitting and naming of private / internal members.

## 7. Acceptance criteria

The add-in has no automated test project. A1–A23 and A25 are run by `tools/Test-TrackedRevisions.ps1` against the built
add-in in a hidden Word, which checks each against the expected result. Unless stated, each case runs in All Markup,
Simple Markup and No Markup, with Track Changes on, and expects for every successful conversion:
one undo restores the document (text and revisions); saved as .docx and reopened it is unchanged; where the earlier
revisions are A's or dated earlier (A7–A18, A22), rejecting only the conversion's revisions (told by date) gives the
document from before the conversion (text, revisions, revision authors); in the other cases the earlier revisions are
the user's own, made in the same session just before (Word may join them with the conversion's, R3), and Reject All
gives the text from before every tracked edit of the case's setup (for A3, `$a$+b$` without revisions); Accept All
gives the same text, equations and paragraphs as Accept All before the conversion followed by the same conversion
without Track Changes. "A's" revisions are made by inserting XML with `w:author="Coauthor A"`; "own" revisions are
made with the object model.

| ID | Case | Expected result | Requirement | Verification |
|----|------|-----------------|-------------|--------------|
| A1 | `x $a+b$ y`, no revisions; select `$a+b$` | Equation `a+b` recorded as one insertion, LaTeX as one deletion; caret right after the equation | R4, R6 | Automated (script) |
| A2 | `x $a+b$ y z`, own deletion of `z`; Track Changes on and (separately) off | `a+b` (tracked or not as Track Changes says); the deletion of `z` unchanged | R3, R6 | Automated (script) |
| A3 | `$a$+b$`, own deletion of the middle `$`; caret after `a`, and the whole line selected | `a+b` in every view | R1, R2 | Automated (script) |
| A4 | `$a+b$`, own replacement of `+` by `-`; caret after `a`, and the whole line selected | `a−b` in every view | R1, R2 | Automated (script) |
| A5 | `$a$`, own insertion of `+b` before the closing `$`; caret after `a` | `a+b` | R1 | Automated (script) |
| A6 | `$a+b$` with `a` made bold (formatting revision); selected | `a+b` | R1 | Automated (script) |
| A7 | A's revisions: `$a+b$` with `+` replaced by `-`; `$a$+b$` with the middle `$` deleted; `$a$` with `+b` inserted. Selection and caret | `a−b`, `a+b`, `a+b`; A's revisions stay A's (reject-own check) | R3 | Automated (script) |
| A8 | A's move: `+b` moved into `$a…$` from later in the paragraph; and moved out of `$a+b$` to later. Selection and caret | `a+b` and `a`; A's move revisions stay | R1, R3 | Automated (script) |
| A9 | `$$a+c+b$$`, A's deletion of `+c`; the whole paragraph selected; also followed by a paragraph `next` | Display equation `a+b`; caret at the start of `next`, or in a new empty paragraph when it is the last paragraph | R1, R3 | Automated (script) |
| A10 | `\begin{equation}\label{eq:x} a+b \end{equation}` / `see \ref{eq:x}.`, no revisions; convert the equation, then the reference | `(1)` and `1`; Accept All gives two paragraphs (equation, `see 1.`) in every view | R4 | Automated (script) |
| A11 | A10 converted, then `see \eqref{eq:xy}.` with A's deletion of `y`; caret inside it | REF field showing `(1)`; A's deletion stays | R1, R3 | Automated (script) |
| A12 | Own earlier revisions (Word's user name, dated 2026-01-01, written as XML): A7's three cases | As A7; the earlier revisions stay the user's own, with their dates (reject-the-conversion check) | R3 | Automated (script) |
| A13 | `$a+` / `b$ end` with A's deletion of the first paragraph mark; caret after `a`, and `$a+`…`b$` selected | `a+b` inline in the one final paragraph `a+b end`; A's deletion of the mark stays | R1, R2, R3 | Automated (script) |
| A14 | `$a+` / `b$ end` with A's insertion of the first paragraph mark; `$a+`…`b$` selected | As converting `$a+` / `b$ end` as two plain paragraphs without Track Changes: Accept All gives `a+b` / ` end` (two paragraphs) | R1, R3 | Automated (script) |
| A15 | `\[` / `a+b` / `\]` / `next` with A's deletion of the first two paragraph marks; `\[`…`\]` with its mark selected | Display equation `a+b`; Accept All gives two paragraphs (equation, `next`); caret at the start of `next` | R1, R3 | Automated (script) |
| A16 | `$$a+b$$` / `next` with A's deletion of the first paragraph mark; `$$a+b$$` and its mark selected (positions 0–8) | Refused with the "Select the whole paragraph…" message (the final paragraph is `$$a+b$$next`); nothing changes | R1 | Automated (script) |
| A17 | `\begin{equation}\label{eq:old} a+b \end{equation}` with A's replacement of `old` by `new`, then `see \eqref{eq:new} and \eqref{eq:old}.`; convert the equation, then each reference | Bookmark for `eq:new` only (none for `eq:old` or `eq:oldnew`); `\eqref{eq:new}` gives `(1)`; `\eqref{eq:old}` is refused with "Label not found: eq:old". After rejecting the conversions' revisions: no bookmark, A's replacement as before, and converting the equation again succeeds with the bookmark for `eq:new` | R1, R3 | Automated (script) |
| A18 | `\begin{equation}\label{eq:new} a+b \end{equation}` / `see \eqref{eq:old}.` with A's replacement of `old` by `new` in the reference; convert both | `\eqref` gives `(1)`; after rejecting the conversions' revisions, A's replacement in the reference is as before | R1, R3 | Automated (script) |
| A19 | `$a$+b$` with A's deletion of the middle `$`, Track Changes off; selection and caret | `RevisionsWithTrackingOff` message; nothing changes | R5a | Automated (script) |
| A20 | Every case of the script in the Original view with Track Changes on (set on the document after saving and reopening it, read back as Original), including `x $a+b$ y` without revisions; `x $a+b$ y z` with a revision elsewhere and Track Changes off | `RevisionsInOriginalView` message and nothing changes, before any other check; with Track Changes off it converts as in A2 | R5b | Automated (script) |
| A21 | `$a+c+b$`, own deletion of `+c`; caret inside the deleted `+c` (All Markup only); and `$a$+\foo$` with the middle `$` deleted, selected | `a+b`; the error for `\foo` shows `a+\foo` (the final text) around the position | R1, R2 | Automated (script) |
| A22 | A footnote holding `$a+b$` with A's replacement of `+` by `-`, selected; and the footnote's last paragraph `$$a+c+b$$` with A's deletion of `+c` | As A7 and A9, inside the footnote; the main text unchanged | R3, R6 | Automated (script) |
| A25 | `$$a+b$$` / `next` without revisions, Track Changes on: selected up to the closing `$$`, as the whole paragraph, and from the caret | Display equation `a+b` in every markup view; caret at the start of `next`; Accept All gives the equation and `next` with no empty paragraph; in the Original view, A20 | R4, R5b, R6 | Automated (script) |
| A23 | Every case without revisions in `tools/Test-StoryConversions.ps1` | Passes unchanged | R6 | Automated (script) |
| A24 | R5c: a revision type outside the list (cannot be made reliably from a probe) | Code review: the check rejects every type outside insertion, deletion, moved from, moved to, property, paragraph property and style | R5c | Review (Claude) |
| M1 | Word UI, Debug build: a document with A's replacement of `+` by `-` in `$a+b$` (written by the script with `-Write <path>`); Track Changes on; convert in All Markup | `a−b`; Review → Reject on the conversion's revisions (the equation and the deleted LaTeX): back to `$a+b$` with A's `+`/`-` change shown as A's | R3 | Manual |
| M2 | Word UI: M1's document; type `Z` right after converting in All Markup; then Backspace twice | `Z` goes right after the equation, as part of the conversion's insertion, before the struck LaTeX; the first Backspace removes `Z`, the second deletes the equation's last character `b`, as without Track Changes | 3.2 | Manual |
| M3 | Word UI: M1's document with Track Changes off; convert | `RevisionsWithTrackingOff`; nothing changes | R5a | Manual |
| M4 | Word UI: M1's document in the Original view; convert. Then a new document `$$a+b$$` / `next` without revisions, saved and reopened, Track Changes on, Original view; convert from the caret | `RevisionsInOriginalView` both times; nothing changes | R5b | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
```

Codex cannot run MSBuild or Word here. Claude runs MSBuild (Release and Debug), `tools/Test-DebugLog.ps1` for both
builds, `tools/Test-TrackedRevisions.ps1 -Configuration Release` and `tools/Test-StoryConversions.ps1 -Configuration
Release` (Word must be closed; the human is asked first). M1–M4 are checked by the human in Word with the Debug build.

## 9. Open questions

- None. (Q1: Word's Japanese UI names Reject 「元に戻す」, as the messages use. Q2: R5b refuses only when the target
  has a revision other than a formatting revision; confirmed by the human on 2026-12-16.)
