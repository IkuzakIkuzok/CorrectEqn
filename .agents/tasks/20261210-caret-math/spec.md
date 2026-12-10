# Convert the delimited math around the cursor

- Status: Approved
- Task ID: 20261210-caret-math
- Branch: agents/caret-math

---

## 1. Objective

Converting needs the LaTeX to be selected first. When nothing is selected (the selection is only a cursor), find the
delimited math (`$…$`, `$$…$$`, `\(…\)`, `\[…\]`) around the cursor in its paragraph and convert it as if it had been
selected. Whenever the math cannot be determined with certainty, convert nothing and say so.

## 2. Requirements

- R1: With a non-empty selection, everything is exactly as now.
- R2: With an empty selection inside or right after a delimited math in the cursor's paragraph, the result (document,
  undo entry, messages, approximation dialog, equation numbers) is the same as selecting that math including its
  delimiters and converting.
- R3: When the math around the cursor cannot be determined by the rules of 3.2–3.3, nothing in the document changes and
  the message of 3.4 is shown.
- R4: A paragraph that already contains converted equations or fields (equation numbers, hyperlinks, …) still works:
  they are skipped as described in 3.3.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API (Core)

```csharp
namespace CorrectEqn.Core;

public static class LatexMathLocator
{
    // Stands for one object that is not text (a converted equation, a field) in the text given to Find.
    public const char Obstacle = '\uFFFC';

    // The delimited math around the caret, delimiters included, as [Start, End) indices into text; null if none can be
    // determined. caret is an index between characters, 0..text.Length.
    public static (int Start, int End)? Find(string text, int caret);
}
```

- `text` null → `ArgumentNullException`. `caret < 0` or `caret > text.Length` → `ArgumentOutOfRangeException`.
- Pure function; thread-safe.

### 3.2 Finding the math (`Find`)

Scan `text` once from the start, left to right, outside math at first.

Tokens, tried in this order at each position:

1. `\(` and `\[` (openers), `\)` and `\]` (closers).
2. `\` followed by any other character: an escape; both characters are skipped (so `\$` and `\\` are never delimiters,
   and in `\\$` the `$` is one).
   A `\` as the last character is plain text.
3. `$$`, then `$`.
4. `Obstacle`.
5. Any other character: plain text.

Outside math:

- `$$`, `$`, `\(`, `\[` open a math whose closer is the same as its opener for `$$` and `$`, `\)` for `\(`, `\]` for
  `\[`. The math starts at the opener's first character.
- `\)`, `\]`: failure.
- `Obstacle` and plain text: skipped.

Inside math:

- Its own closer closes it; the math ends after the closer's last character. Inside `$…$` the first `$` closes it
  (so `$a$$b$` is `$a$` then `$b$`).
- Any other delimiter token (`$$`, `$`, `\(`, `\[`, `\)`, `\]` that is not its closer) or `Obstacle`: failure.
- Escapes and plain text: skipped.

Result:

- A math [Start, End) contains the caret when `Start < caret <= End` (the cursor is after its first character and
  not past its last one; right before the opener does not count, right after the closer does).
- The first closed math that contains the caret is the result (so in `$a$|$b$` the cursor belongs to `$a$`).
- `null` when a failure happens before that math is closed, when the text ends inside a math whose start is before the
  caret, or when no math contains the caret. A failure after the result's closer does not matter.
- Environments (`\begin{equation}` …) are not delimiters here; nested `$` inside `\text{…}` is not recognized.

### 3.3 Reading the paragraph (add-in)

Used only when the selection is empty (`Start == End`); otherwise the current code path runs unchanged.

1. Paragraph P = the cursor's paragraph. Its content is [P.Start, P.End − 1) (without the paragraph mark or
   end-of-cell mark).
2. Obstacles = the ranges of the OMaths in P and of the fields in P (`[Code.Start − 1, Result.End + 1)`), clipped to
   the content and merged where they overlap or touch.
3. The text between obstacles is read in pieces, each as one Word range. If any piece's text length differs from the
   piece's length in positions, the paragraph is not used (R3).
4. The text given to `Find` = the pieces in order with one `Obstacle` for each obstacle. The caret = the cursor's index
   in it; a cursor strictly inside an obstacle → R3 (also covers a cursor inside a converted equation).
5. The result [Start, End) is mapped back to document positions; it must lie within one piece. The range is built on a
   duplicate of the selection's range (`SetRange`), so it stays in the cursor's story.
6. Check: that range's text equals `text[Start..End)`, and it passes the existing plain-text check. Otherwise R3.
7. The range then goes through the existing conversion exactly as a selection would (the cursor's paragraph decides
   inline/display as now: `$$…$$` or `\[…\]` not covering the whole paragraph gives the existing
   "display requires whole paragraph" error).

### 3.4 Message

New string-table entry (Japanese and English), shown with the existing error dialog (caption, icon) and no error
context line:

| Key (informal) | Japanese | English |
|---|---|---|
| No math at the cursor | カーソル位置に変換できる数式が見つかりません。 | No equation to convert was found at the cursor. |

It replaces "Select text only." for an empty selection. A non-empty selection that is not plain text keeps
"Select text only.".

### 3.5 Structure

- Core: new file `CorrectEqn.Core/LatexMathLocator.cs`. No change to `LatexInputReader` or the converter.
- Add-in: `LatexSelectionConverter.Convert` decides the range (selection, or 3.3 for an empty one) before the existing
  steps; the rest of the flow is unchanged.

## 4. Constraints

- Compatibility: net472, LangVersion 14; no new references or packages. Existing public Core API unchanged.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), the signing
  settings in `CorrectEqn.csproj`; existing tests (add new ones only).
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
- Design rules (docs/DEVELOPMENT.md):
  - Core references no Office assemblies; all LaTeX knowledge (delimiters, escapes) lives in Core. The add-in only
    builds the text and maps positions.
  - User-facing strings live in the add-in's string table (`UiStrings`), in Japanese and English, not in Core.
  - The add-in writes nothing to the document except the converted equation.
  - Add `LatexMathLocator.cs` to the file table in `docs/DEVELOPMENT.md`.
- Docs: `README.md` and `README.ja.md`: one sentence each, where the usage is described, that with nothing selected the
  math around the cursor (`$…$`, `$$…$$`, `\(…\)`, `\[…\]`, cursor inside or right after it) is converted.

## 5. Non-goals

- Math spanning paragraphs; environments as delimiters; nested math inside `\text{…}`.
- Tables: math in a table cell is not converted (the existing plain-text check rejects tables for selections too); table support is a separate task.
- Changing anything for non-empty selections, or how other stories (footnotes, headers, text boxes) behave beyond what
  the existing flow already does.
- Choosing math across failures (no "best guess" recovery).
- Refactoring the existing conversion or insertion code.

## 6. Implementation freedom

- Private/internal names and splitting; how pieces and obstacles are collected and mapped.
- Test file name and organization.

## 7. Acceptance criteria

`|` marks the caret; the expected result is the substring returned (by its indices), or null.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `x $a+\|b$ y` | `$a+b$` | R2 | Automated |
| A2 | `x $a$\| y` (right after closer); `x $\|a$ y` (right after opener) | `$a$`; `$a$` | R2 | Automated |
| A3 | `x \|$a$ y` (right before opener); `x $a$ \|y` | null; null | R3 | Automated |
| A4 | `$a$\|$b$`; `$a$$\|b$` | `$a$`; `$b$` | R2 | Automated |
| A5 | `$a$ and $b\|$`; `$a$ te\|xt $b$` | `$b$`; null | R2, R3 | Automated |
| A6 | `\$5 and $x\|$`; `$\$\|$`; `a\\$x\|$` | `$x$`; `$\$$`; `$x$` | R2 | Automated |
| A7 | `$$x\|$$`; `\[x\|\]`; `\(x\|\)`; `a \(x\) and \(y\|\)` | each whole delimited text; `\(y\)` | R2 | Automated |
| A8 | `$a+\|b`; `$a$ $b\|`; `\(a\|` | null each | R3 | Automated |
| A9 | `\(a\|$ b$`; `$$a\|$ b$$`; `$a\(b\|$` | null each (other delimiter inside) | R3 | Automated |
| A10 | `a\)b $x\|$`; `$x\|$ \) $` | null; `$x$` (failure after the result does not matter) | R3 | Automated |
| A11 | `\uFFFC $a\|$`; `$a \uFFFC b\|$`; `\uFFFC\|` | `$a$` (indices after the obstacle); null; null | R4, R3 | Automated |
| A12 | `\begin{equation}x\|\end{equation}`; empty text with caret 0; `\` alone with caret 1 | null each | R3 | Automated |
| A13 | null text; caret −1; caret `text.Length + 1`; caret `text.Length` on `$a$` | `ArgumentNullException`; `ArgumentOutOfRangeException` ×2; `$a$` | 3.1 | Automated |
| A14 | Build and existing tests | compile with `-warnaserror`; all existing tests pass unchanged | R1 | Automated |
| A15 | Word: paragraph `a $x^2\|$ b`, cursor only, convert; then Ctrl+Z | same equation and undo entry as selecting `$x^2$`; undo restores the text | R2 | Manual |
| A16 | Word: cursor right after the closing `$` of `$\frac{1}{2}$` | converted | R2 | Manual |
| A17 | Word: `$a$ and $b$ and $c$`: convert `$b$` by cursor, then `$c$` by cursor, then `$a$` by cursor | all three converted, each in its place | R4 | Manual |
| A18 | Word: `$$E=mc^2$$` as a whole paragraph, cursor inside; and `text $$x$$ text`, cursor inside | display equation; the existing "display requires whole paragraph" error | R2 | Manual |
| A19 | Word: a paragraph with a `SEQ` field before `$y$`, cursor in `$y$`; a paragraph with a hyperlink before `$z$`, cursor in `$z$`; a converted numbered equation (`\begin{equation}…\end{equation}`) with ` $w$` typed at the end of its paragraph, cursor in `$w$` | converted; converted; if Word puts the typed text inside the equation (it does when typed at the end of a display equation's paragraph), the 3.4 message and the document unchanged, otherwise converted | R4, R3 | Manual |
| A20 | Word: cursor in plain text outside any math; cursor inside a converted equation; cursor in `$a+b` (unclosed) | the 3.4 message; document unchanged | R3 | Manual |
| A21 | Word: `$x\|$` inside a table cell | the 3.4 message; document unchanged (tables stay unsupported, as for selections) | R3 | Manual |
| A22 | Word: a non-empty selection of `$x$`, and of an image | same as before ("Select text only." for the image) | R1 | Manual |
| A23 | Word in English display language: A20 first case | "No equation to convert was found at the cursor." | 3.4 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A15–A23 by hand in Word (Claude checks what it can in its own Word instance first).

## 9. Open questions

- (none)
