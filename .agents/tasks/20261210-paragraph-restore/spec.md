# Keep run formatting when restoring the paragraph

- Status: Approved
- Task ID: 20261210-paragraph-restore
- Branch: agents/paragraph-restore

---

## 1. Objective

`InsertXML` of a package whose paragraph has no `w:pPr` turns the target paragraph into 標準 (Normal) with default
formatting. The add-in therefore re-applies the original style and format afterwards (`RestoreParagraph`). Setting
the style (`Paragraph.Style`, or `Paragraph.Format` when the style differs) makes Word drop `w:i` from the text runs of
the inserted equation (spec 20261210-exact-commands, amendment), which is why `\textit` was left out.

Checked in Claude's own Word instance (2026-12-10), replaying the add-in's steps:

- Building the package from the target paragraph's own `Range.WordOpenXML` (all its parts: styles, numbering, theme,
  …), with the body replaced by one `w:p` = the paragraph's `w:pPr` + the converted content, keeps the style,
  alignment, indent and list numbering, keeps `w:i`, and needs no style re-application. Checked for: a sentence in a
  標準 paragraph, in a 見出し 1 paragraph, in an item of a three-item numbered list (numbering stays 1. 2. 3., no new
  list or `w:num`, style count unchanged), a whole centered and indented paragraph, a whole 標準 paragraph, a whole
  list item, a selection of three whole paragraphs, and a paragraph before a section break (section count unchanged).
- With only the `w:pPr` copied into the current minimal package, alignment survives but the style does not (the
  package has no styles part). Removing the other parts from Word's package makes `InsertXML` fail.

A second, broader check (the human asked for it) applied the current steps ("old") and the new package ("new") to
the same documents and compared, before and after the conversion: every part except `document.xml` (rsids and
paraId/docId values ignored), every paragraph's `w:pPr`, the formatting of every character outside the equation,
and the counts of paragraphs, comments, footnotes, bookmarks, hyperlinks, lists, styles, revisions and sections.
Documents: neighbouring text with direct formatting (bold, colour, size, font, italic, underline, highlight on the
selection); a user-defined paragraph style (inline and whole paragraph); a user-defined and a built-in character
style next to the equation; a paragraph with direct paragraph formatting (exact line spacing, first-line indent,
spacing, keep with next, borders, shading); a modified 標準 style with Japanese text; a paragraph with a comment, a
hyperlink, a bookmark and a footnote; an outline-numbered list; track changes on; a selection of three paragraphs
with two different user-defined styles.

- "new": no difference in any of them except the font table gaining Cambria Math (also with "old"), and with track
  changes the same two revisions as "old". The equation's `w:i` is kept everywhere.
- "old": the equation's `w:i` is lost in 8 of 10 documents, and in the first document the italic of the text
  **after** the equation (" after") is removed as well. This existing defect is fixed by the change.

## 2. Requirements

- R1: After a conversion, the paragraph keeps its style, paragraph formatting and list membership, as now.
- R2: Run formatting in the converted XML (`w:i`, `w:b`) is kept, and the formatting of the text around the equation
  is not changed.
- R3: `\textit` is supported (as specified in 20261210-exact-commands before its amendment).
- R4: Everything else is unchanged: undo in one step, rollback on failure, equation numbers, merging the extra
  paragraph mark.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

```csharp
public static class FlatOpcPackage
{
    public static string Create(XElement paragraph);                              // unchanged
    public static string Create(XElement paragraph, string paragraphPackage);     // new
}
```

### 3.2 Behavioral contract

`Create(paragraph, paragraphPackage)`:

- `paragraphPackage` is a flat OPC package as returned by Word's `Range.WordOpenXML` for the paragraph to insert into.
- Returns that package with exactly one change: the children of `w:body` in the main document part (the part whose
  `pkg:name` is `/word/document.xml`) are replaced by one `w:p` whose children are
  1. a copy of the `w:pPr` of the first `w:p` in the original body, without its `w:sectPr` child (omitted when the
     first `w:p` has no `w:pPr`), then
  2. copies of the children of `paragraph` (the converted `w:p`; its own `w:pPr`, if any, is not used).
  All other parts, the package root and its attributes and namespace declarations are kept. `paragraph` is not
  modified (as for `Create(paragraph)`).
- `null` argument → `ArgumentNullException`. `paragraphPackage` that is not XML, or has no `/word/document.xml` part
  with a `w:body` → `ArgumentException`.

Add-in (`LatexSelectionConverter`):

- Before inserting, read `WordOpenXML` of the whole first paragraph of the selection
  (`range.Paragraphs[1].Range`) and insert `FlatOpcPackage.Create(paragraph, thatXml)` instead of
  `Create(paragraph)`.
- After inserting, keep only the existing removal of the extra paragraph mark; do **not** set the style or the
  paragraph format again. Remove the captured style / format that are then unused.
- Everything else (undo record, rollback, `UpdateEquationNumbers`, approximate conversion) is unchanged.

`\textit{…}`: as `\textbf`, but `w:i` instead of `w:b` (the 20261210-exact-commands contract: same run as `\text{…}`
plus a `w:rPr` with only `w:i`; order `m:rPr`, `w:rPr`, `m:t`).

### 3.3 Structure

- Core: `FlatOpcPackage` in `OmmlConverter.cs`; `LatexParser.cs` for `\textit`.
- Add-in: `LatexSelectionConverter.cs` (`Convert`, `InsertionState`).

## 4. Constraints

- Compatibility: net472, LangVersion 14. Public API additions only as in 3.1.
- Dependencies: none added.
- Do not modify: `LatexMacros.cs`, `LatexApproximations.cs`, `MacroFile.cs`, existing tests except the `\textit`
  cases of `ExactCommandTests.cs` (move `\textit` from "unsupported" back to the styled-text, missing-argument and
  reserved-name tests).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
- Design rules (docs/DEVELOPMENT.md): Core references no Office assemblies (the package is plain XML); the add-in
  writes nothing to the document except the converted equation (the copied package comes from the same paragraph).
- Docs: `README.md` / `README.ja.md`: add `\textit{…}` back to the Text row and remove the sentence that it is not
  supported yet.

## 5. Non-goals

- `\textsf`, `\texttt`, `\color`.
- Changing how the extra paragraph mark is merged, how the selection is checked, or the undo / rollback logic.

## 6. Implementation freedom

- How the package is parsed and serialized (LINQ to XML is expected); helper names; test structure.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | A package (test data modelled on Word's output: `.rels`, document with `w:body` = `w:p`(`w:pPr`(`w:pStyle`, `w:jc`, `w:numPr`), runs) + `w:sectPr`, plus styles and numbering parts) and a converted paragraph | the body has exactly one `w:p`: the original `w:pPr` (deep-equal), then the converted paragraph's children (deep-equal); all other parts deep-equal to the input | 3.2 | Automated |
| A2 | Same with a `w:sectPr` inside the first `w:pPr` | that `w:sectPr` is absent from the copied `w:pPr`; the rest of the `w:pPr` is kept | 3.2 | Automated |
| A3 | First `w:p` without `w:pPr`; body with several `w:p` | one `w:p` with only the converted children | 3.2 | Automated |
| A4 | `null` paragraph / package; package `"x"`; package without the document part; document part without `w:body` | `ArgumentNullException` / `ArgumentException` | 3.2 | Automated |
| A5 | The converted `w:p` passed in | unchanged after the call (`Parent` null, deep-equal to a copy taken before) | 3.2 | Automated |
| A6 | `\textit{x y}` | one `m:r`: `m:rPr` with `m:nor`, `w:rPr` with only `w:i`, `m:t` `x y` | R3 | Automated |
| A7 | `\textit`, `\newcommand{\textit}{x}` | `MissingArgument` (Detail `\textit`); `InvalidMacroDefinition` | R3 | Automated |
| A8 | All other existing tests | pass unchanged | R4 | Automated |
| A9 | In Word, in a 標準 paragraph: `before $\textbf{bold}\ \textit{it}\ x$ after` | "it" italic, "bold" bold; text before and after unchanged; style 標準 | R1, R2 | Manual |
| A10 | In a 見出し 1 paragraph: `Title $\textit{it}$`; in item 2 of a numbered list 1–3: `two $a^2$` | heading style kept, italic shown; list still numbered 1. 2. 3. | R1, R2 | Manual |
| A11 | A centered paragraph with only `\[ \textit{it} = x \]`; then a three-line `\begin{align} a&=b\\c&=d \end{align}` over three paragraphs | display equation, centering kept, italic shown; align converted into one paragraph with equation numbers | R1, R2, R4 | Manual |
| A12 | After A9, Ctrl+Z once | the original LaTeX text returns, style unchanged | R4 | Manual |
| A13 | In a paragraph with a user-defined style: `「強調」 $\textit{it}$ *後ろの斜体*`, where 「強調」 is bold red and the last words are italic (direct formatting) | style kept; equation italic; 「強調」 still bold red and the last words still italic | R1, R2 | Manual |
| A14 | The comparison of section 1, rerun by Claude with the built `FlatOpcPackage.Create(paragraph, paragraphPackage)` producing the package | "new" result as in section 1 for all ten documents | R1, R2 | Claude |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A9–A13 by hand and A14 by Claude.

## 9. Open questions

- (none)
