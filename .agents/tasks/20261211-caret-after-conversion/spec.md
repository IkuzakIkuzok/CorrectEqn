# Leave the caret after the converted equation or reference

- Status: Approved
- Task ID: 20261211-caret-after-conversion
- Branch: agents/caret-after-conversion

---

## 1. Objective

After a successful conversion the caret is left before the converted equation or reference, because the add-in does
not set the selection and Word keeps it at the start of the replaced range. Writing goes forward, so the user has to
move past the result before typing on. After this change the caret is placed where the user continues writing.

Experiments in Word (2026-12-11, `OMaths.Add` + `BuildUp` in new documents, then `Selection.TypeText`):

| ID | Caret placement | Typed text went |
|----|-----------------|-----------------|
| E1 | Collapsed range at `OMath.Range.End` (inline), selected | Into the equation |
| E2 | Equation range selected, then `Selection.Collapse(end)` or `Selection.MoveRight(char, 1)` | Into the equation |
| E3 | Collapsed range at `OMath.Range.End` selected, then `Selection.MoveRight(wdCharacter, 1)` (position unchanged) | Plain text right after the equation; also when the equation ends its paragraph |
| E4 | Same as E3 for a display equation | Outside the equation, but the equation turned **inline** |
| E5 | Start of the paragraph after a display equation | Plain text in that paragraph; the equation stays display |
| E6 | Right after a field (`Field.Result.End + 1`) | Plain text after the field, not in its result |
| E7 | Inside one `UndoRecord` custom record: build a display equation, `InsertParagraphAfter` on its paragraph, select the new paragraph; end the record; type `Z` | `Undo(1)` removes `Z`; the next `Undo(1)` restores the original text and removes the added paragraph in one step |

## 2. Requirements

- R1: After converting an inline equation, the caret is right after the equation, outside it: typed text is ordinary
  text in the same paragraph, not part of the equation.
- R2: After converting a display equation, the caret is at the start of the paragraph that follows the equation
  paragraph, and the equation stays a display equation.
- R3: When a display equation is the last paragraph of the main text, or the last paragraph of its table cell, a new
  empty paragraph is added right after it and the caret is placed in it (R2 then holds).
- R4: After converting `\ref{…}` the caret is right after the field; after `\eqref{…}` it is right after the closing
  `)`. Typed text is ordinary text, not part of the field.
- R5: The caret placement does not change the conversion result. The added paragraph (R3) is part of the same undo
  step: one undo restores the original LaTeX and removes the added paragraph.
- R6: R1–R4 hold for both ways of starting a conversion: a selection, and a caret inside or right after the math
  (no selection). They hold when the conversion renumbers equations and updates references elsewhere in the document.
- R7: When a conversion fails or is cancelled (error, approximation declined), the selection behaves as today.
- R8: Placing the caret never undoes a successful conversion. If finding the position or moving the caret fails,
  the conversion stays, no message is shown, and the caret is left where Word put it (the behavior before this
  change). Only a failure to add the paragraph of R3, which changes the document, rolls the whole conversion back
  and shows the usual unexpected-error message. (Amended with the human's approval on 2026-12-11, after review.)

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Caret placement (externally observable)

| Converted | Caret after success |
|-----------|---------------------|
| Inline equation | Right after the equation, outside it (E3) |
| Display equation with a following paragraph in the same container | Start of that paragraph (E5) |
| Display equation that is the last paragraph of the main text or of its table cell | Start of a new empty paragraph inserted right after the equation paragraph |
| `\ref{…}` | Right after the REF field (E6) |
| `\eqref{…}` | Right after the `)` that follows the REF field |

- The selection is collapsed (no text selected).
- Failures (R8): every step that only reads the document or moves the selection is guarded, and its failure is
  ignored silently. `InsertParagraphAfter` is not guarded: its failure goes to the existing insertion-failure path.
- The new paragraph of R3 is made with `InsertParagraphAfter` on the equation paragraph, so it takes the equation
  paragraph's formatting as Word does when the user presses Enter there. It is inserted inside the conversion's
  custom undo record.
- "Same container": outside a table, the next paragraph of the main text, provided it is not inside a table;
  inside a table cell, the next paragraph within the same cell. A display equation directly followed by a table is
  treated as the last paragraph (a new paragraph is added between them).

### 3.2 Mechanism (required by E1–E3)

- Inline: select a collapsed range at the end of the inserted `OMath`, then call `Selection.MoveRight(wdCharacter, 1)`
  once. This leaves the position unchanged and moves the caret out of the equation. Setting the range alone is not
  enough (E1, E2).
- The position must be the one after `UpdateEquationNumbers`: field updates before the equation can change lengths.
  Either keep a Word `Range` (Word moves it with edits before it) or find the inserted equation again after the
  updates.
- The caret is set before the custom undo record is ended. Selection changes are not undo steps.

### 3.3 Structure

- Project: `CorrectEqn` (add-in) only. `LatexSelectionConverter` and its nested `InsertionState`.
- No change to Core, the converter output, OMML, or field codes.
- `README.md` / `README.ja.md`: one sentence in Usage saying where the caret is after a conversion.

## 4. Constraints

- Compatibility: conversion results (OMML, fields, bookmarks, numbering) are unchanged; only the selection after
  success changes, plus the paragraph of R3.
- Dependencies: none added.
- Design rules (docs/DEVELOPMENT.md):
  - One conversion is one undo step (`UndoRecord` custom record); everything this change does to the document is
    inside it.
  - On failure, the document is left unchanged (existing rollback); this change adds no new failure path that leaves
    a partial result.
  - Do not change Word application-wide settings.
  - Code and comments in English; no new user-facing strings.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes. Keep CRLF and the files' current encoding.

## 5. Non-goals

- No option to keep the old behavior.
- No change to the selection when the Labels window, macro file or update commands are used.
- No added paragraph for inline equations, and no added space after an inline equation or a reference.
- No change to how equations, numbers or references are inserted.

## 6. Implementation freedom

- How the inserted equation and the following paragraph are found (within 3.2), helper names.

## 7. Acceptance criteria

The add-in has no automated test project and Core does not change. All cases are manual in Word with the dev build.
"Type `Z`" means: right after the conversion, without clicking, type `Z` and check where it went.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Paragraph `see $x^2$ here`; select `$x^2$`; convert; type `Z` | `see x²Z here` with `Z` as ordinary text (not italic math, not inside the equation box) | R1 | Manual |
| M2 | Same paragraph, caret inside `$x^2$` with no selection; convert; type `Z` | Same as M1 | R1, R6 | Manual |
| M3 | Paragraph ending with `$x^2$`; convert; type `Z` | `Z` is ordinary text at the end of the paragraph | R1 | Manual |
| M4 | Paragraph `\[a+b\]` followed by a paragraph `next`; convert; type `Z` | `Z` at the start of `next` (`Znext`); the equation stays display (centered on its own line) | R2 | Manual |
| M5 | `\[a+b\]` as the last paragraph of the document; convert; type `Z`. Then, in a fresh try, convert and press Ctrl+Z once | A new paragraph after the equation contains `Z`; the equation stays display. One Ctrl+Z right after the conversion restores the original `\[a+b\]` paragraph and leaves no extra paragraph | R3, R5 | Manual |
| M6 | `\[a+b\]` as the only paragraph of a table cell; convert; type `Z` | `Z` in a new paragraph inside the same cell, below the equation | R3 | Manual |
| M7 | Document with numbered equations (1)–(9) and a paragraph `\eqref{eq:last}` referring to (9) placed before them; insert above them a paragraph `\begin{equation}\label{eq:new} y \end{equation}` followed by a paragraph `next`; convert it; type `Z` | Numbers become (2)–(10), the reference shows (10), and `Z` is at the start of `next` | R2, R6 | Manual |
| M8 | `see \eqref{eq:new} here` (caret inside, no selection); convert; type `Z` | `see (1)Z here`; `Z` is not in the field (after F9 on the paragraph, `(1)Z` stays) | R4, R6 | Manual |
| M9 | `see \ref{eq:new} here` selected; convert; type `Z` | `see 1Z here`; `Z` is not in the field | R4 | Manual |
| M10 | An unsupported command (error), and a conversion whose approximation is declined | Error / question as today; the document and selection are as before the conversion | R7 | Manual |
| M11 | Caret placement failure (cannot be forced from Word's UI) | Code review: only `InsertParagraphAfter` can throw out of the caret placement; selection steps are guarded | R8 | Review (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it. M1–M10 are checked by the human in Word.

## 9. Open questions

(none; Q1 resolved: add the paragraph, inside the conversion's undo record, see E7)
