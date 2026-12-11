# Show the labels of the equation at the cursor

- Status: Approved
- Task ID: 20261211-equation-label-view
- Branch: agents/equation-label-view

---

## 1. Objective

After conversion, an equation's labels are only visible in Word's Bookmark dialog, under encoded names
(`CEq_eq_cenergy`). Add a ribbon button that shows, for the equation at the cursor, each labeled number with its
label in plain text (`(2)  eq:energy`), and copies `\eqref{…}` or `\ref{…}` for it to the clipboard, so a reference
can be written without remembering the label. The document is never changed.

## 2. Requirements

- R1: A ribbon button "Labels" in the LaTeX group shows the labels of the equation(s) at the cursor or in the
  selection: one row per CorrectEqn label bookmark, with the number it marks and the decoded label.
- R2: From that window the user can copy `\eqref{L}` or `\ref{L}` of the chosen row to the clipboard.
- R3: When there is no equation, or the equations have no labels, a message says so.
- R4: The command does not change the document, its undo list, its saved state, or the selection.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API (CorrectEqn.Core)

```csharp
public sealed class EquationReference
{
    /* existing members unchanged */

    // "\ref{" + label + "}" for Number, "\eqref{" + label + "}" for Parenthesized. The label is inserted as it is.
    // ArgumentNullException on null label; ArgumentOutOfRangeException on an undefined style value.
    public static string Format(string label, EquationReferenceStyle style);
}
```

No other public API changes. The add-in classes are internal.

### 3.2 Behavioral contract (add-in)

Ribbon:

- New button after `EditMacros` in group `LatexGroup`: `id="ShowLabels"`, `size="normal"`,
  `imageMso="CrossReferenceInsert"` (exists in Word: `GetLabelMso` returns 相互参照), label and screen tip from
  `UiStrings` (`LabelsLabel` = ラベル / Labels; `LabelsScreenTip` = カーソル位置の数式に付いたラベルを表示します /
  Shows the labels of the equation at the cursor). The ribbon's constructor takes a third `Action`.

Which equations:

- The equations are `Selection.Range.OMaths` (for a caret, Word returns the equation whose paragraph or math zone
  contains it — checked at the start, inside and end of a display equation). Count 0 → message
  `NoEquationAtCursor` (error icon), nothing else happens.

Which rows:

- For each equation, every bookmark in `OMath.Range.Bookmarks` whose `EquationLabels.LabelOf(name)` is not null.
  Rows are ordered by `Bookmark.Range.Start`. Each row has the number text `Bookmark.Range.Text` (the field result
  such as `2`, or the tag text such as `𝐴`) and the decoded label.
- No rows → message `NoLabelsInEquation` (information icon).

Labels window (modal, owned by Word's window, title `CorrectEqn`):

- A list with one line per row, `(<number>)  <label>` (two spaces), first line selected.
- Buttons, in this order: `CopyEqref` (\eqref をコピー / Copy \eqref) — default button (Enter);
  `CopyRef` (\ref をコピー / Copy \ref); `Close` (閉じる / Close) — cancel button (Esc).
- Double-clicking a line does the same as `CopyEqref`.
- A copy button puts `EquationReference.Format(label, style)` of the selected line on the clipboard as plain text and
  closes the window. Close / Esc / the title-bar close button copy nothing.
- If writing the clipboard fails, the error is shown as `UnexpectedError` + the exception message.

Unchanged document (R4): the command does not start an undo record, select, edit, update fields, or set any Word
setting. Any unexpected exception is shown as `UnexpectedError` + message, as in the converter.

Thread safety / ownership: runs on Word's thread like the other buttons; nothing is held between calls.

### 3.3 Structure

- Core: `EquationReference.Format` in `EquationReference.cs`.
- Add-in: `LatexRibbon.cs` (button and callback), `ThisAddIn.cs` (passes the new action), a new file for the command
  and its window (name free), `UiStrings.cs` (new strings, Japanese and English, in declaration order).
- Docs: README.md / README.ja.md (in the References section: the button, what it shows, the copy buttons);
  docs/DEVELOPMENT.md (file table: the new file).

## 4. Constraints

- Compatibility: no change to existing behavior or public members.
- Dependencies: no new packages; WinForms (already referenced by the add-in) for the window.
- Design rules (docs/DEVELOPMENT.md):
  - Core must not reference Office or VSTO; LaTeX syntax (`\ref`/`\eqref` text) comes from Core.
  - The add-in writes nothing to the document; this command writes nothing at all.
  - Code and comments in English. User-facing strings only in `UiStrings`, Japanese and English.
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`);
    `ThisAddIn.cs` is not generated and may change.
  - Do not change Word application-wide settings (view options, `Bookmarks.ShowHidden`, etc.).
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.

## 5. Non-goals

- A list of all labels in the document, or a task pane.
- Showing the label of a reference field at the cursor.
- Showing numbered rows that have no label; renaming or removing labels.
- Changing how tag text is shown (a tag `A` is shown as the math-italic `𝐴`, as Word stores it).

## 6. Implementation freedom

- Names and layout of the window class and the command class; control sizes and spacing (keep it compact and
  readable at the default UI font; the list shows at least 5 lines without scrolling).
- How the window is owned by Word's window (e.g. a `NativeWindow` wrapper of `Window.Hwnd`).

## 7. Acceptance criteria

Word checks use a document with: E1 `\begin{equation}a\label{eq:p}\end{equation}`, E2
`\begin{align}b\label{eq:q}\\c\notag\\d\label{式1}\end{align}`, E3 `\begin{equation}e\label{t}\tag{A}\end{equation}`,
E4 `\begin{equation}f\end{equation}`, E5 inline `$g$` in a text line, all converted.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Format("eq:a", Number)`, `Format("式1", Parenthesized)`, `Format("", Number)` | `\ref{eq:a}`, `\eqref{式1}`, `\ref{}` | 3.1 | Automated |
| A2 | `Format(null, Number)`; `Format("a", (EquationReferenceStyle)2)` | ArgumentNullException; ArgumentOutOfRangeException | 3.1 | Automated |
| A3 | `EquationReference.TryRead(Format(L, s))` for `eq:a`/`式1` × both styles | Label L and style s | 3.1 | Automated |
| A4 | Existing tests | all pass, unchanged | 4 | Automated |
| A5 | Ribbon | Insert → LaTeX shows a third button "ラベル" (Japanese UI) with the cross-reference icon and the screen tip | R1 | Manual |
| A6 | Caret inside E1; press Labels | window lists `(1)  eq:p`; Enter → clipboard `\eqref{eq:p}`, window closes; paste it into a text line and convert → `(1)` | R1, R2 | Manual |
| A7 | Caret at the start of E2's paragraph, and at its end (before the paragraph mark) | lists `(2)  eq:q` then `(3)  式1` | R1 | Manual |
| A8 | E2's window: select the second line, press "\ref をコピー" | clipboard `\ref{式1}` | R2 | Manual |
| A9 | Caret in E3 | lists `(𝐴)  t` | R1 | Manual |
| A10 | Selection from E1 to E3 | lists the four rows of E1–E3 in document order | R1 | Manual |
| A11 | Caret in E4; caret in E5 | message "no labels" (information) for both | R3 | Manual |
| A12 | Caret in a paragraph without any equation | message "no equation" (error) | R3 | Manual |
| A13 | Copy something, open the window on E1, press Esc; then open again and double-click the line | after Esc the clipboard is unchanged; after the double-click it is `\eqref{eq:p}` | R2 | Manual |
| A14 | Save the document; run A6–A13 | the title bar shows no unsaved change; Undo list unchanged; the selection is where it was | R4 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it. A5–A14 are checked by the human in Word.

## 9. Open questions

(none)
