# Convert math inside a table cell

- Status: Approved
- Task ID: 20261210-table-cells
- Branch: agents/table-cells

---

## 1. Objective

Math typed inside a table cell cannot be converted: the plain-text check rejects any range that touches a table, for
selections and (since 20261210-caret-math) for the cursor. Allow a range that lies inside the text of one cell, at any
nesting level, and convert it exactly as in an ordinary paragraph. Ranges that cross cell boundaries or contain table
structure stay rejected.

Checked in Claude's own Word instance (2026-12-10), replaying the add-in's steps (`LatexInputReader.Read` with the
add-in's whole-paragraph test, `OmmlConverter.Convert`, `FlatOpcPackage.Create(paragraph, Paragraphs[1].Range.WordOpenXML)`,
`InsertXML`, removal of the extra paragraph mark, `SEQ` update) with the built Core on: `a $x^2$ b` (inline mid-cell),
`$$E=mc^2$$` (whole cell → display), `$\textit{it}+y$ end` in the second paragraph of a cell, a numbered
`\begin{equation}…\end{equation}` (whole cell), a centered `\[\frac{1}{2}\]`, `tail $z$` (math at the cell end),
a cell in 見出し 1, the middle item of a numbered list inside a cell, and inline and display math in a nested table.

- Every insertion succeeded; Word added one paragraph each time, which the existing removal merged back. Paragraph,
  row, cell and table counts were unchanged; `tblPr`, `tblGrid`, `tcPr` and `tblPrEx` were byte-identical before and
  after; the equation number was `(1)` with its `SEQ` field updated.
- `Range.WordOpenXML` of a paragraph in a cell has the body `w:tbl` (one row, one cell, holding that paragraph),
  an empty `w:p`, `w:sectPr` — except for a paragraph that is not the last in its cell, which comes as a bare `w:p`.
  The current `FlatOpcPackage.Create` copies the `w:pPr` of the first `w:p` **child** of the body, i.e. the empty
  trailing paragraph, so the cell paragraph lost its formatting (the centered cell became justified).
  Taking the `w:pPr` of the first `w:p` in document order at any depth instead kept centering, 見出し 1, and the list
  style and numbering (1. 2. 3.). The body is still replaced by one bare `w:p`; inserting it into the cell range
  works and does not touch the table.
- For the last paragraph of a cell, `[P.Start, P.End − 1)` excludes the end-of-cell mark and its text length equals its
  length in positions, so the cursor path (20261210-caret-math 3.3) needs no change beyond the plain-text check.
- A range that ends at a cell's `Range.End` includes the end-of-cell mark: one position whose text is `"\r\a"`.

## 2. Requirements

- R1: A selection that lies inside the text of one table cell converts exactly as the same selection in an ordinary
  paragraph (inline/display decision against the cell paragraph, equation numbers, approximation dialog, undo entry,
  rollback, error messages); the table (rows, cells, widths, borders, properties) is unchanged.
- R2: With nothing selected, the cursor path of 20261210-caret-math works in table cells as in ordinary paragraphs.
- R3: The cell paragraph keeps its style, paragraph formatting and list membership (as R1 of 20261210-paragraph-restore).
- R4: A selection that crosses a cell boundary, contains (part of) a table, starts outside a table and ends inside one
  (or the reverse) is rejected with "Select text only." as now, and the document is unchanged.
- R5: Outside tables, everything is exactly as now.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No signature changes. `FlatOpcPackage.Create(XElement paragraph, string paragraphPackage)` changes its contract (3.2).

### 3.2 Behavioral contract

`FlatOpcPackage.Create(paragraph, paragraphPackage)` — one change to the 20261210-paragraph-restore contract:

- The copied `w:pPr` is that of the **first `w:p` element in document order among all descendants of `w:body`**
  (e.g. inside `w:tbl/w:tr/w:tc`, at any nesting depth), instead of the first `w:p` child of `w:body`. Its `w:sectPr`
  child is still removed; no `w:pPr` is copied when that `w:p` has none (even if a later one has).
- Everything else is unchanged: the children of `w:body` are replaced by one `w:p` (so no `w:tbl` remains), all other
  parts and the package root are kept, `paragraph` is not modified, same exceptions.

Add-in (`LatexSelectionConverter`), table part of the plain-text check:

- "Cell content" of a cell C = `[C.Range.Start, C.Range.End − 1)` (the cell's text without its end-of-cell mark).
- A range passes the table part of the check iff either
  1. no table intersects it (the current behavior: today any table rejects), or
  2. it lies within the cell content of one cell C (its start and end both in that cell content; for a nested table
     C is the innermost cell), so that it contains no end-of-cell or end-of-row mark and no part of another table.
- The other parts of the check (equations, fields, shapes, `drawing`/`pict`/`object`, null text) are unchanged and
  apply inside cells too.
- Failing the table part gives the existing outcome: "Select text only." for a non-empty selection; for the cursor
  path, the "No equation to convert was found at the cursor." message (20261210-caret-math 3.3 step 6).

End-of-cell mark in a non-empty selection:

- Before anything else in `Convert`: if the selection's range is non-empty, its end is the `Range.End` of a cell C
  (i.e. it includes C's end-of-cell mark), and its start is within C's cell content or equal to its end − 1, the range
  is shortened by one position to end at `C.Range.End − 1`. (This is what selecting a whole cell, or the cell's last
  paragraph by triple-click, gives.) If the range becomes empty, the cursor path is used, as for any empty selection.
- No other trimming. A selection that includes the end-of-cell mark and more than one cell is rejected by R4.
- The Word selection itself is not changed by this (only the range used for conversion).

Thread safety, ownership: unchanged (single-threaded, Word COM objects only on the add-in's thread).

### 3.3 Structure

- Core: `FlatOpcPackage.Create(paragraph, paragraphPackage)` in `OmmlConverter.cs`.
- Add-in: `LatexSelectionConverter.cs` — `IsPlainText` (table part), `Convert` (end-of-cell trimming).
  `FindMathAtCaret`, `ReadEquation`, `CoversWholeParagraphs`, `InsertionState` unchanged.

## 4. Constraints

- Compatibility: net472, LangVersion 14; no new references or packages; no public API additions.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), the signing
  settings in `CorrectEqn.csproj`; existing tests (add new ones only; the existing `ParagraphPackageTests` must still
  pass unchanged).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
- Design rules (docs/DEVELOPMENT.md):
  - Core references no Office assemblies (the package is plain XML); the add-in only handles the selection,
    insertion, undo, field update and messages.
  - The add-in writes nothing to the document except the converted equation (and `SEQ Equation` field results).
  - User-facing strings live in `UiStrings`, in Japanese and English; no new strings are needed.
- Docs:
  - `README.md`, "Selections with non-text content": equations, fields and shapes cannot be part of the selection;
    math inside one table cell can be converted, but a selection cannot cross cell boundaries or contain a table.
  - `README.ja.md`, 「文字以外を含む選択」: same content (e.g. 「数式、フィールド、図形を含む範囲は変換できません。
    表のセル内の数式は変換できますが、セルをまたぐ範囲や表を含む範囲は変換できません。」).

## 5. Non-goals

- Converting several cells at once, or a selection spanning cells.
- Other stories (headers, footers, footnotes, text boxes) beyond what the existing flow already does.
- Changing the cursor search (`LatexMathLocator`, `FindMathAtCaret`), insertion, undo or rollback logic.
- Trimming anything other than one end-of-cell mark (e.g. a trailing paragraph mark in ordinary paragraphs).
- Refactoring the existing plain-text check beyond its table part.

## 6. Implementation freedom

- How "inside one cell" is determined (e.g. `Range.Information(wdWithInTable)`, `Range.Cells`, comparing with
  `Cell.Range`, U+0007 in the text), provided the result matches 3.2 for every case in section 7.
- Private names and splitting; test names and organization.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Package whose body is `w:tbl`(`w:tblPr`, `w:tblGrid`, `w:tr`(`w:tc`(`w:tcPr`, `w:p`(`w:pPr`(`w:pStyle`, `w:jc` center), runs)))), an empty `w:p`, `w:sectPr` | body has exactly one `w:p`: the cell paragraph's `w:pPr` (deep-equal), then the converted children; no `w:tbl`; other parts deep-equal | 3.2 | Automated |
| A2 | Same with a nested table: outer `w:tc` = `w:tbl`(… `w:tc`(`w:p` with `w:pPr` A)) followed by `w:p` with `w:pPr` B | `w:pPr` A is copied | 3.2 | Automated |
| A3 | Cell paragraph without `w:pPr`, the trailing body `w:p` with a `w:pPr` | no `w:pPr` in the result (only the converted children) | 3.2 | Automated |
| A4 | Cell paragraph's `w:pPr` containing a `w:sectPr` | copied without the `w:sectPr` | 3.2 | Automated |
| A5 | Existing tests (incl. `ParagraphPackageTests`), build | pass unchanged; compile with `-warnaserror` | R5 | Automated |
| A6 | Re-run of the section 1 replay with the built Core (Claude's probe: all listed cell cases) | same results as section 1 with the new package (formatting kept, counts and table properties unchanged) | R1, R3 | Claude |
| A7 | Word: table cell `a $x^2$ b`, select `$x^2$`, convert; then Ctrl+Z | inline equation in the cell; table unchanged; one undo restores the text | R1 | Manual |
| A8 | Word: cell containing only `$$E=mc^2$$` (select it); cell containing only `\begin{equation}a=b\end{equation}`; a centered cell with only `\[\frac12\]`; cell `text $$x$$ text` | display equation; display with number (1); display, still centered; "display requires whole paragraph" error | R1, R3 | Manual |
| A9 | Word: cursor inside `$y$` in a cell `p $y$ q`; cursor right after `$z$` at the end of a cell; cursor in plain text of a cell | converted; converted; "No equation to convert was found at the cursor." | R2 | Manual |
| A10 | Word: click in the left edge of a cell containing only `$$w$$` to select the whole cell (or triple-click it), convert | display equation in the cell (end-of-cell mark trimmed); table unchanged | 3.2 | Manual |
| A11 | Word: a cell in 見出し 1 `h $a$`; item 2 of a numbered list 1–3 inside a cell `two $b$`; a nested table cell `n $c_1$ m` | converted; heading style kept; list still 1. 2. 3.; nested table unchanged | R1, R3 | Manual |
| A12 | Word: select from inside cell (1,1) into cell (1,2); select a whole row; select from the paragraph before a table into its first cell; select text before a table together with the whole table | "Select text only." each; document unchanged | R4 | Manual |
| A13 | Word: a cell with an existing converted equation and `$d$` after it, cursor in `$d$`; a selection in a cell containing a converted equation | converted; "Select text only." | R1, R2 | Manual |
| A14 | Word: `$x$` in an ordinary paragraph, by selection and by cursor; a whole-paragraph `$$y$$` selected by triple-click outside tables | same as before | R5 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A6 by Claude and A7–A14 by hand in Word.

## 9. Open questions

- (none)
