# Page references to labelled equations: `\pageref`

- Status: Approved
- Task ID: 20261223-pageref
- Branch: agents/pageref

---

## 1. Objective

`\ref{L}` / `\eqref{L}` become Word REF fields that show an equation's number, but there is no way to refer to the
page an equation is on. Make `\pageref{L}` written outside math convert to a Word `PAGEREF` field to the same label
bookmark, showing the page number, and treat it everywhere as CorrectEqn treats its number references: the same
refusals, the same updates after automatic numbers, rewritten by a label rename, and protecting the label from
removal. Success: a converted `\pageref` shows the page of the labelled equation in every story, follows the
equation to another page after an update, and survives a rename of the label.

## 2. Requirements

- R1: Converting text `\pageref{L}` (selected, or with the caret inside it), outside math, wherever `\ref{L}` can be
  converted, replaces it with a `PAGEREF` field to the bookmark of label L whose result is the page number of the
  labelled equation as plain text (no math zone), formatted like the first replaced character. One undo step.
  Pasting `\pageref{L}` (Paste LaTeX) behaves the same.
- R2: `\pageref{L}` is read with exactly the syntax rules of `\ref{L}` (label characters, braces, whole selection,
  caret position, the inline-object character); a label that has no bookmark in the document or that is too long is
  refused with the messages `\ref` uses, and nothing changes.
- R3: CorrectEqn's page references are CorrectEqn reference fields everywhere the add-in recognizes its references:
  they are updated after a conversion that inserts automatic numbers, a label rename rewrites their code to the new
  bookmark (keeping the `PAGEREF` form), and replacing an equation from the editor so that a label only referred to
  by a page reference disappears is refused.
- R4: `\pageref` inside math stays an unsupported command, as today.
- R5: Fields that are not exactly CorrectEqn's forms, including `PAGEREF` fields with other switches (for example
  Word's Cross-reference ` PAGEREF CEq_eq_ca \h `), are still never updated or rewritten, and still make a rename
  refuse.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API (CorrectEqn.Core)

```csharp
namespace CorrectEqn.Core.Numbering;

// Page is new and last; the existing values keep their order.
public enum EquationReferenceStyle { Number, Parenthesized, Page }

public sealed class EquationReference
{
    // Page => @"\pageref{" + label + "}". Other styles unchanged; an undefined value still throws
    // ArgumentOutOfRangeException.
    public static string Format(string label, EquationReferenceStyle style);
    // TryRead and Find also recognize \pageref{…}, with the same rules as \ref{…} (3.2).
}
```

No other public API changes. `EquationReading` with `Kind == Reference` carries a reference of style `Page` for
`\pageref`.

### 3.2 Behavioral contract

- Reading: `\pageref{` is a third prefix next to `\ref{` and `\eqref{`, matched case-sensitively; everything after
  the prefix (the label up to the first `}`, refusal of `{` and U+FFFC in the label, an empty label, text after the
  closing brace, surrounding whitespace in `TryRead`) follows the existing `\ref` rules unchanged. `\pagerefx{a}`,
  `\Pageref{a}` and `$\pageref{a}$` are not references.
- The field (add-in): code exactly ` PAGEREF <bookmark> \h \* CHARFORMAT ` (field type `wdFieldPageRef`), inserted
  by `InsertionState.InsertReference` as the REF field is today: the text is replaced by the one-character
  placeholder `X` (no parentheses for `Page`), the field replaces the placeholder through `Fields.Add(placeholder,
  wdFieldEmpty, code without its outer spaces, false)`, then `Field.Update()`, and the caret is put right after the
  field end. Probed in `probes/pageref-fields.ps1` (WORD-BEHAVIOR.md, "Bookmarks and fields", 2026-12-23): type 37,
  the exact code, a plain-text result formatted like the placeholder, in the main text, footnotes, comments, headers
  and text boxes; with Track Changes on, an insertion revision for the field (and, when LaTeX is replaced, a deletion of it); typed text after the field stays outside it.
- CorrectEqn reference fields (`EquationFields.References`): every `wdFieldRef` field with code exactly
  ` REF <name> \h \* CHARFORMAT ` and every `wdFieldPageRef` field with code exactly
  ` PAGEREF <name> \h \* CHARFORMAT `, in every story, where `EquationLabels.LabelOf(name)` is not null. Everything
  that uses this list today (updating after automatic numbers, the editor's referenced-label refusal) therefore
  includes page references.
- Rename (`EquationLabelView.RenameLabel`): the targets are the fields of both exact forms for the old bookmark;
  each target's code is rewritten to the same form with the new bookmark (a REF field stays REF, a PAGEREF field
  stays PAGEREF), without updating the field. Any other field mentioning the old bookmark
  (`EquationFieldCodes.MentionsBookmark`) still refuses the rename with `RenameOtherFields`. The tracked-change
  refusal covers the page reference targets like the REF targets.
- Messages: no new strings. Undefined label: `ReferenceUndefined`; too long: `LabelTooLong`; undo entry:
  `UndoEntry`; editor refusal: `EditorReferencedLabel`.
- The Labels window is unchanged: no `\pageref` copy button.
- The page shown is Word's page number of the bookmark, in the section's page number format (lower-case roman
  shows `iii`, as probed). Page references are updated only when CorrectEqn updates its references (after automatic
  numbers) or when the user updates fields, like number references.
- Null / exceptions: unchanged (`Format` / `TryRead` / `Find` throw `ArgumentNullException` for null as today).

### 3.3 Structure

- Core: `EquationReference` (prefix and `Format`); `EquationReferenceStyle.Page`.
- Add-in: `InsertionState.InsertReference` (code and placeholder by style), `EquationFields` (the PAGEREF code, the
  reference list), `EquationLabelView.FindRenameTargets` / `RenameLabel` (both forms, code by form).
  `LatexSelectionConverter` needs no change beyond passing the style.
- Documentation:
  - `docs/USAGE.md` "References and labels", first paragraph, becomes:

    > Put `\label{eq:energy}` in a numbered equation row, then select `\ref{eq:energy}`, `\eqref{eq:energy}` or
    > `\pageref{eq:energy}` written outside math (or place the caret inside it) and press **Convert**.
    > These become a Word REF field showing `1` or `(1)`, or a PAGEREF field showing the number of the page the
    > equation is on, such as `3`. References can be converted wherever equations can. Convert the labeled equation
    > first: undefined references and labels already used in the document are refused without changes.
    > Labels in inline or unnumbered rows are ignored; empty labels are errors. References inside math are not
    > supported. After editing, update the fields in Word as needed (select all, then F9) to refresh the page numbers.

  - `docs/USAGE.ja.md` "参照とラベル", first paragraph, becomes:

    > 番号のある数式行に `\label{eq:energy}` を付け、数式の外に書いた `\ref{eq:energy}`、`\eqref{eq:energy}` または
    > `\pageref{eq:energy}` を選択するか、その中にカーソルを置いて変換ボタンを押します。
    > それぞれ `1`、`(1)` を表示する Word の REF フィールド、数式のあるページの番号（`3` など）を表示する PAGEREF
    > フィールドになります。参照は、数式を変換できる場所ならどこでも変換できます。参照先の数式を先に変換してください。
    > 未定義のラベルへの参照や、文書内で既に使われているラベルの重複定義はエラーになり、文書は変更されません。
    > インライン数式や番号のない行のラベルは無視します。空のラベルはエラーです。数式内の参照には対応していません。
    > 編集後、必要に応じて Word のフィールド更新（すべて選択して F9）を行ってください。

  - `docs/USAGE.md` "Paste LaTeX" paragraph: `\ref{…}` / `\eqref{…}` → `\ref{…}` / `\eqref{…}` / `\pageref{…}`;
    `docs/USAGE.ja.md` the same paragraph: `（\ref{…}` / `\eqref{…}` を含む）` → `（\ref{…}` / `\eqref{…}` /
    `\pageref{…}` を含む）`.
  - `docs/LATEX-REFERENCE.md` Not supported, Commands: "`\ref` and `\eqref` are supported only outside math" →
    "`\ref`, `\eqref` and `\pageref` are supported only outside math"; `docs/LATEX-REFERENCE.ja.md`:
    "`\ref` と `\eqref` は数式の外でのみ使え" → "`\ref`、`\eqref`、`\pageref` は数式の外でのみ使え".
  - `README.md` feature bullet: "insert references with `\ref` / `\eqref`" → "insert references with `\ref` /
    `\eqref` / `\pageref`"; `README.ja.md`: "`\ref` / `\eqref` で参照を挿入できます" → "`\ref` / `\eqref` /
    `\pageref` で参照を挿入できます".
  - `docs/DEVELOPMENT.md`: the design rule "It updates only main-text … then `wdFieldRef` fields in every story …
    with code exactly ` REF <name> \h \* CHARFORMAT `" becomes "… then `wdFieldRef` fields with code exactly
    ` REF <name> \h \* CHARFORMAT ` and `wdFieldPageRef` fields with code exactly
    ` PAGEREF <name> \h \* CHARFORMAT ` in every story …"; the sentence after C1–C6 "as with `\ref` / `\eqref`" →
    "as with `\ref` / `\eqref` / `\pageref`". Add the new Word check to the Word checks list wherever
    `Test-LabelRename.ps1` is listed, in the same form.
  - `docs/WORD-BEHAVIOR.md`: the probe rows are already added (Claude); no further change.

## 4. Constraints

- Compatibility: existing documents and fields keep working; REF fields and their behaviour are unchanged.
- Dependencies: none added. Core references no Office or VSTO assemblies.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files (`ThisAddIn.Designer.*`, `Properties/*`,
  signing settings in `CorrectEqn.csproj`), `docs/WORD-BEHAVIOR.md`.
- Conventions: `.editorconfig` and analyzers with `-warnaserror`; code and comments in English; the add-in csproj is
  the legacy VSTO format (one-line items, no final newline) — add a new file there only if one is added to the
  add-in, which this task does not need.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core; the add-in handles only selection, insertion, undo, field update and messages.
  - The add-in writes nothing to the document except converted equations, reference fields, label bookmarks from the
    Labels window, rewritten codes of CorrectEqn reference fields, and updated results of CorrectEqn's own fields; it
    updates only its exact field forms (3.2). All other fields are left unchanged.
  - Conversion positions and ranges come from the converted range's own story (`Duplicate` + `SetRange`,
    `Expand(wdStory)`), never document-level ranges.
  - User-facing strings live in the add-in's string table (none are added here).
  - In PowerShell checks and C# tests, write LaTeX with backslashes in verbatim strings (`@"…"`, single-quoted
    PowerShell strings): the pre-commit hook reads a doubled backslash before a word as a UNC path.
  - Tracked files contain no absolute local paths.
- Existing tests whose expectations change: `EquationReferenceTests.FormatRejectsUndefinedStyle` (`CorrectEqn.Core.Tests/Numbering/EquationReferenceTests.cs`) uses `2` as an undefined style, which becomes `Page`; replace `[InlineData(2)]` with `[InlineData(int.MaxValue)]` (keep `[InlineData(-1)]`), so that later additions to the enum do not make the value defined. Otherwise none. `EquationFieldCodesTests` already uses
  ` PAGEREF CEq_eq_ca \h ` only for `MentionsBookmark`, which is unchanged; `Test-LabelRename.ps1` A10 variant
  `pageref` (` PAGEREF <old> \h `, not the exact form) must still be refused. All other tests pass unchanged.

## 5. Non-goals

- A `\pageref` copy button or key in the Labels window.
- Updating page references while the user edits, or on any event other than the existing updates.
- `\pageref` inside math, `\autoref`, `\cref`, `\nameref`, hyperlinks, `\pageref*`.
- Recognizing `PAGEREF` fields of other forms (other switches, `\p`) as CorrectEqn references.
- Refactoring the reference reading or the rename beyond what the third form needs.

## 6. Implementation freedom

- How the add-in maps a style or a field form to its code (one method with a parameter, or two methods).
- How the field form is kept with each rename target.
- Splitting and naming of private / internal members; the layout of the new Word check (follow
  `Test-LabelRename.ps1` and `Test-EditorComments.ps1`).

## 7. Acceptance criteria

Core cases are xUnit tests in `CorrectEqn.Core.Tests/Numbering/EquationReferenceTests.cs` (and the existing test file
for `EquationSource` readings). Word cases are a new check `tools/word-checks/Test-PageReferences.ps1` (same
structure as `Test-LabelRename.ps1`: hidden Word through `tools/harness/ConversionHarness.ps1`, `-Configuration`,
`-Case`, one block per case, FAIL lines, the last line counts failures, exit code 1 on failure), plus the case
added to `Test-LabelRename.ps1` and `Test-StoryConversions.ps1` and `Test-PasteLatex.ps1` named below. "Page"
means `Information(wdActiveEndPageNumber)` (3) of the range; "unchanged" compares a snapshot as in
`Test-LabelRename.ps1` (story texts, revisions, fields with type/code/result, bookmarks).
Expected values for Word come from `probes/pageref-fields.ps1` (2026-12-23) and the current build's `\ref` checks.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Format("eq:a", Page)`; `Format("", Page)` | `\pageref{eq:a}`; `\pageref{}` | 3.1 | Automated (Core) |
| A2 | `TryRead`: `\pageref{eq:a}`, ` \pageref{ a } ` | label `eq:a` / ` a `, style `Page` | R2 | Automated (Core) |
| A3 | `TryRead`: `\pageref{}`, `\pageref{a}b`, `$\pageref{a}$`, `\pageref a`, `\pagerefx{a}`, `\Pageref{a}`, `\pageref{a{b}}`, `\pageref{a` + U+FFFC + `b}` | null | R2, R4 | Automated (Core) |
| A4 | `Find("see \pageref{eq:a} here", caret)` for caret 4, 5, 18, 19 | null, (4, 18), (4, 18), null | R2 | Automated (Core) |
| A5 | `EquationSource.Read(@"\pageref{eq:a}", …)`; `EquationSource.Read(@"$\pageref{a}$", …)` | Kind `Reference`, label `eq:a`, style `Page`; Kind `Error`, `UnsupportedCommand`, detail `\pageref` (current build reads both as this error) | R1, R4 | Automated (Core) |
| A6 | `IsReferable` and `TryGetBookmarkName` are unchanged for the existing cases | existing tests pass | — | Automated (Core) |
| P1 | New document: `see \pageref{eq:a} here` / page break / `\begin{equation}x\label{eq:a}\end{equation}` / `end`; convert the equation, then convert `\pageref{eq:a}` with the caret inside it (Track Changes off) | No message; paragraph 1 reads `see 2 here`; exactly one field in it, type 37, code ` PAGEREF CEq_eq_ca \h \* CHARFORMAT `, result `2` with `OMaths.Count` 0; the caret is collapsed right before ` here`; one `Undo` restores the snapshot taken before converting the reference | R1, 3.2 | Automated (Word) |
| P2 | As P1 but select `\pageref{eq:a}` and make its first character bold before converting | Result `2`, `Result.Font.Bold` = -1 (true) | R1 | Automated (Word) |
| P3 | As P1, then insert a page break at the start of the equation's paragraph (by the script, without updating fields), then convert a new paragraph `\begin{equation}y\end{equation}` inserted before `end` | After the conversion the field result is `3` and the equation's page is 3 | R3 | Automated (Word) |
| P4 | As P1, then insert the page break as in P3 and convert a new paragraph `\[ y \]` (no automatic number) before `end` | The field result is still `2` (only automatic numbers trigger the update) | R3, 3.2 | Automated (Word) |
| P5 | New document with the converted equation of P1; convert `\pageref{eq:none}` and `\pageref{` + a label whose bookmark name exceeds 36 encoded characters + `}` | Messages `Label not found: eq:none` and the `LabelTooLong` text for that label (English); document unchanged | R2 | Automated (Word) |
| P6 | As P1 with Track Changes on while converting the reference | The field has the exact code and result `2`; the document has two revisions more than before: an insertion whose text is `2` and a deletion whose text is `\pageref{eq:a}` (run of the implementation, 2026-12-23: the replaced LaTeX is recorded as deleted); one `Undo` restores the snapshot | R1 | Automated (Word) |
| P7 | As P1, then open the equation with `LatexEditorCommand.ReadEquation` and replace it with `InsertFromEditor(…, @"\begin{equation}x\end{equation}", replacing: true, …)` as `Test-EditorComments.ps1` does | Result false; message `Cannot replace: the label eq:a is referenced in the document.`; document unchanged | R3 | Automated (Word) |
| P8 | `Test-LabelRename.ps1`, new case `PageReference`: the rename document of `New-ReferenceDocument` plus a converted `\pageref{eq:a}` in paragraph 3; rename `eq:a` to `eq:c` | Result null; the snapshot equals the one before with the REF codes rewritten as today and the PAGEREF code rewritten to ` PAGEREF CEq_eq_cc \h \* CHARFORMAT `, results unchanged, bookmark `CEq_eq_ca` gone; after updating every field the snapshot is the same | R3 | Automated (Word) |
| P9 | `Test-LabelRename.ps1` A10 `OtherFields`, unchanged variants (`ref`, `pageref` with ` PAGEREF <old> \h `, `recoded`) | Still refused with `RenameOtherFields` | R5 | Automated (Word) |
| P10 | `Test-LabelRename.ps1` A8 `Tracked`, new variant `pagebold`: as P8's document, then with Track Changes on make the PAGEREF field's range bold (as the existing variant `bold` does for the REF field); rename | Refused with the `RenameTrackedChanges` text; document unchanged | R3 | Automated (Word) |
| P11 | `Test-StoryConversions.ps1`, new spec entry `PageReference`: `Lines = @('see \pageref{eq:m} here')`, `Target = '\pageref{eq:m}'`, `MainEquation = 'First'`, in every story kind of the check | No message; the story reads `see 1 here`; one field of type 37 with the exact code in the story; caret right before ` here`; one undo restores the story | R1 | Automated (Word) |
| P12 | `Test-PasteLatex.ps1`: paste `\pageref{eq:p}` at a caret in body text of a document with the converted labelled equation (as the existing `\eqref{eq:p}` paste case); paste `\pageref{eq:none}` | First: result true, one PAGEREF field with the exact code showing `1`; second: `Label not found: eq:none`, document unchanged | R1, R2 | Automated (Word) |
| M1 | See below | | R1 | Manual |

M1 (manual, the installed Release build of this branch, Word visible). Start: close Word; open Word; create a blank
document; set Track Changes off. In the document, type `Intro` and press Enter; press Ctrl+Enter (page break); type
`\begin{equation}E=mc^2\label{eq:e}\end{equation}` and press Enter; type `see \pageref{eq:e} here`. Select the
equation text from `\begin` to `\end{equation}` and press **LaTeX → Equation** on the Insert tab (挿入タブの
**LaTeX → 数式** in a Japanese UI). Click inside `\pageref{eq:e}` (between `p` and `a`) and press the same button again, then type `Z` without clicking. Then click at the start of the line `Intro` and
press Ctrl+Enter. Press Ctrl+A, then F9.
Expected: after typing `Z` the last line reads `see 2Z here`; after F9 it reads `see 3Z here`, and the equation is
on page 3 (Word's status bar shows page 3 when the caret is in it). Close the document without saving.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Word checks (Claude, Word closed, after a build with `-p:EnableTestAutomation=true` and `Test-TestAutomation.ps1
-Expect Present`; afterwards a normal Release build and `-Expect Absent`): the new `Test-PageReferences.ps1` and all
existing checks in `tools/word-checks/` (StoryConversions, TrackedRevisions, LabelAddition, LabelRename,
SidesetDialog, CaretShapeAnchors, PasteLatex, UnavailableDocuments, EditorComments, EditorConditions, EditorReadBack,
PrimeSpacing).

## 9. Open questions

- (none)
