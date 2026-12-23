# The TeX and LaTeX logos outside math: `\TeX`, `\LaTeX`

- Status: Approved
- Task ID: 20261223-tex-logo
- Branch: agents/tex-logo

---

## 1. Objective

An easter egg: `\TeX` and `\LaTeX` written outside math convert to the TeX and LaTeX logos, typeset as LaTeX
typesets them (the small raised A, the lowered E, the kerns), as plain text with character formatting. It is not
documented for users (README, USAGE, LATEX-REFERENCE stay unchanged); only the developer documents mention it.
Success: converting `\LaTeX` in any story gives `LATEX` with LaTeX's arrangement in the paragraph's own font, in one
undo step, and writing after it continues in the paragraph's plain formatting.

## 2. Requirements

- R1: Converting text `\TeX` or `\LaTeX` (optionally followed directly by `{}`), selected or with the caret inside it,
  outside math, wherever `\ref{L}` can be converted, replaces it with the letters `TEX` / `LATEX` formatted like the
  first replaced character, plus the logo's per-letter size, raise and spacing (3.2). One undo step. Pasting it (Paste
  LaTeX) and inserting it from the LaTeX editor behave the same.
- R2: The logo's size, raise and spacing scale with the font size of the first replaced character and are computed
  in Core, exactly, in Word's units.
- R3: Anything else is read as today: `\TeX` / `\LaTeX` inside math (`$\LaTeX$`), longer command names (`\LaTeXe`,
  `\TeXbook`), other spellings (`\latex`), and `\LaTeX` with other text in the selection keep their current results.
- R4: No user document changes; the feature is named only in `docs/DEVELOPMENT.md` and `docs/WORD-BEHAVIOR.md`.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API (CorrectEqn.Core)

```csharp
namespace CorrectEqn.Core;

// Logo is new and last; the existing values keep their order.
public enum EquationReadingKind { Reference, Equation, Approximable, Error, Logo }

public sealed class EquationReading
{
    // Set (and Kind == Logo) when the text is a logo command (3.2); null otherwise. All other members are null / 0
    // for a logo reading, as for a reference reading.
    public TexLogo? Logo { get; }
}
```

```csharp
namespace CorrectEqn.Core.Latex;

public enum TexLogoKind { TeX, LaTeX }

public sealed class TexLogo
{
    public TexLogoKind Kind { get; }

    // The logo when the trimmed text is exactly \TeX, \LaTeX, \TeX{} or \LaTeX{}; otherwise null.
    public static TexLogo? TryRead(string selectedText);

    // The logo command around the caret (3.2), as EquationReference.Find does for references.
    public static (int Start, int End)? Find(string text, int caret);

    // The letters and their formatting for a first character of fontHalfPoints half points (Word's w:sz).
    public IReadOnlyList<TexLogoLetter> Letters(int fontHalfPoints);
}

public sealed class TexLogoLetter
{
    public char Character { get; }    // 'L', 'A', 'T', 'E', 'X'
    public int HalfPoints { get; }    // font size in half points (w:sz)
    public int Position { get; }      // raise in whole points, negative lowers (Font.Position)
    public int Spacing { get; }       // spacing after the letter in twentieths of a point (w:spacing)
}
```

`EquationSource.Read` returns a `Logo` reading when `TexLogo.TryRead(text)` is not null, checked right after the
reference check and before any math reading. No other public API changes.

### 3.2 Behavioral contract

- Reading (`TryRead`): after `Trim()`, the text is exactly `\TeX`, `\LaTeX`, `\TeX{}` or `\LaTeX{}`, case-sensitive.
  Everything else is null, including `\LaTeXe`, `\TeXbook`, `\latex`, `\LATEX`, `\LaTeX{x}`, `\LaTeX{ }`,
  `\LaTeX x`, `\TeX\TeX`, `\\LaTeX`, `$\LaTeX$` and the empty string.
- Locating (`Find`): scans left to right like `EquationReference.Find`: at a `\`, if `\TeX` or `\LaTeX` starts there
  and the next character is not an ASCII letter (or the text ends), the command ends there, extended by a directly
  following `{}`; it is returned when `start < caret <= end`, otherwise the scan continues after it. At any other `\`
  the next character is skipped (so `\\LaTeX` is not a logo). `LatexMathLocator.Find` and `EquationReference.Find`
  are tried first (`ConversionTarget.FindMathAtCaret`), so a caret in `$\LaTeX$` still finds the math.
- Letters (`Letters(h)`, `h` = the first character's size in half points): coefficients in thousandths of an em,
  from `latex.ltx` (`\TeX`: `T\kern-.1667em\lower.5ex\hbox{E}\kern-.125emX`; `\LaTeX`: `L\kern-.36em`, `A` at
  `\sf@size` raised to the height of `T`, `\kern-.15em\TeX`; ex taken as 0.43 em):

  | Letter | Size (‰ of the font size) | Raise (‰ em) | Spacing after (‰ em) | Only in |
  |---|---|---|---|---|
  | L | 1000 | 0 | -360 | LaTeX |
  | A | 700 | 200 | -150 | LaTeX |
  | T | 1000 | 0 | -167 | |
  | E | 1000 | -215 | -125 | |
  | X | 1000 | 0 | 0 | |

  `HalfPoints = round(size‰ × h / 1000)`, at least 2; `Position = round(raise‰ × h / 2000)` points;
  `Spacing = round(spacing‰ × h / 100)` twentieths. Computed in integers; a half rounds away from zero. Examples
  (from these formulas): `h` = 21 (10.5 pt): L (21, 0, -76), A (15, 2, -32), T (21, 0, -35), E (21, -2, -26),
  X (21, 0, 0); `h` = 24: L (24, 0, -86), A (17, 2, -36), T (24, 0, -40), E (24, -3, -30), X (24, 0, 0); `h` = 48:
  L (48, 0, -173), A (34, 5, -72), T (48, 0, -80), E (48, -5, -60), X (48, 0, 0); `h` = 2: L (2, 0, -7),
  A (2, 0, -3), T (2, 0, -3), E (2, 0, -3), X (2, 0, 0). `\TeX` gives the T, E, X rows only.
- Exceptions (Core): `TryRead(null)` and `Find(null, …)` throw `ArgumentNullException`; `Find` with a caret outside
  `0..text.Length` throws `ArgumentOutOfRangeException`; `Letters(h)` with `h < 2` throws
  `ArgumentOutOfRangeException`.
- Conversion (add-in, `LatexSelectionConverter`): a `Logo` reading goes the way of a `Reference` reading: the same
  target checks before it, the refusal `RemovesReferencedLabel(document, oldLabels, none)` and, when `updateOld`,
  `EquationFields.UpdateEquationNumbers` after it (both matter only for the editor replacing an equation). No new
  messages and no new refusals.
- Insertion (add-in, `InsertionState`): within one `UndoRecord` custom record named `UndoEntry`, the range is
  prepared as for a reference (`PrepareReplacement`); when the prepared range holds math (`Range.OMaths.Count` > 0,
  which happens when the editor replaces an equation), its text is first set to `""` and the range collapsed at its
  start, since `Range.Text` on a math zone's range writes the text into the zone (WORD-BEHAVIOR.md, "Text formatted
  as the TeX logos"); the letters then take the formatting Word gives text at that point (the preceding character's),
  not the math's. Its text is set to the letters (`TEX` / `LATEX`), the first letter's `Font.Size` gives `h` (`h = round(2 × size)`), and each letter whose value differs from the letter's
  current one gets `Font.Size`, `Font.Position` and `Font.Spacing`, so that the stored `w:sz`, `w:position` (2 ×
  Position) and `w:spacing` equal `Letters(h)` (Word cuts a set value toward zero to its unit, WORD-BEHAVIOR.md, "Text
  formatted as the TeX logos": a spacing is set a quarter unit further from zero). X gets no formatting of its own.
  The caret is left collapsed right after the last letter. Nothing else in the document changes.
- Track Changes: the replacement is recorded as Word records it (probed): an insertion of the letters, a deletion of
  the command text, and one formatting revision for each formatted letter (L, A, T, E; T, E for `\TeX`).
- The text reads `TEX` / `LATEX` in capitals (as in LaTeX's own PDF output); the font is the replaced text's.
- Editor: the live check shows no error for `\TeX` / `\LaTeX`, since the reading has no error. Syntax colours are
  unchanged.

### 3.3 Structure

- Core: new `CorrectEqn.Core/Latex/TexLogo.cs` (`TexLogoKind`, `TexLogo`, `TexLogoLetter`); `EquationSource.cs`
  (the kind, the property, the reading).
- Add-in: `ConversionTarget.FindMathAtCaret` (`?? TexLogo.Find(...)` after the reference); `LatexSelectionConverter`
  (the `Logo` branch); `InsertionState` (a method inserting the logo, next to `InsertReference`).
- Documentation (developer only; no README, USAGE or LATEX-REFERENCE change):
  - `docs/DEVELOPMENT.md` "Design rules": "The add-in writes nothing to the document except the converted equation,
    reference fields, …" → "The add-in writes nothing to the document except the converted equation, the TeX and LaTeX
    logos converted from `\TeX` / `\LaTeX` outside math (an undocumented easter egg: plain letters with character
    formatting), reference fields, …".
  - `docs/DEVELOPMENT.md`: add `tools/word-checks/Test-TexLogo.ps1` to the list of Word checks (after
    `Test-PrimeSpacing.ps1`, same form) and a row to the tools table after `Test-PrimeSpacing.ps1`:
    "| `tools/word-checks/Test-TexLogo.ps1` | Checks the TeX and LaTeX logos converted outside math (see Story
    conversion checks) |".
  - `docs/WORD-BEHAVIOR.md`: the section "Text formatted as the TeX logos" is already added (Claude); no change.

## 4. Constraints

- Compatibility: every other input reads and converts as today; the enum keeps its existing values.
- Dependencies: none added. Core references no Office or VSTO assemblies.
- Do not modify: `.githooks/`, `.claude/settings.json`, generated files (`ThisAddIn.Designer.*`, `Properties/*`,
  signing settings in `CorrectEqn.csproj`), `docs/WORD-BEHAVIOR.md`, `README*.md`, `docs/USAGE*.md`,
  `docs/LATEX-REFERENCE*.md`.
- Conventions: `.editorconfig` and analyzers with `-warnaserror`; code and comments in English. A new Core file needs
  no csproj entry (SDK-style); the add-in gets no new file.
- Design rules (docs/DEVELOPMENT.md):
  - All LaTeX knowledge lives in Core (the command names, the `{}` rule, the coefficients and their rounding); the add-in
    handles only selection, insertion, undo and messages.
  - Conversion positions and ranges come from the converted range's own story (`Duplicate` + `SetRange`,
    `Expand(wdStory)`), never document-level ranges.
  - To remove exactly a range, set `Range.Text = ""`, never `Range.Delete` (smart spacing).
  - User-facing strings live in the add-in's string table (none are added here).
  - In PowerShell checks and C# tests, write LaTeX with backslashes in verbatim strings (`@"…"`, single-quoted
    PowerShell strings): the pre-commit hook reads a doubled backslash before a word as a UNC path. For the `\\LaTeX`
    case build the string from parts (e.g. `@"\" + @"\LaTeX"`).
  - Tracked files contain no absolute local paths.
- Existing tests whose expectations change: none. A prototype making `EquationSource.Read` throw for the four logo
  spellings passed all 4382 Core tests (2026-12-23); no Word check or test uses `\TeX` or `\LaTeX` (grep). All tests
  pass unchanged.

## 5. Non-goals

- Any user documentation, ribbon entry, message or setting for the logos.
- `\LaTeXe` (LaTeX2ε), `\XeTeX`, `\BibTeX`, `\AmS` and other logos; logos inside math.
- A special font for the logo; lower-case letters with All Caps.
- Syntax colours or completion for the commands in the editor.
- Avoiding the formatting revisions under Track Changes (for example by switching tracking off).
- Refactoring the reference path or `InsertionState` beyond what the logo needs.

## 6. Implementation freedom

- Whether the add-in shares code between the reference and logo branches.
- How the letters are represented internally (table, array); the splitting and naming of private members.
- The layout of `Test-TexLogo.ps1` (follow `Test-PageReferences.ps1`).

## 7. Acceptance criteria

Core cases are xUnit tests in a new `CorrectEqn.Core.Tests/Latex/TexLogoTests.cs` (and the existing test file for
`EquationSource` readings). Word cases are a new check `tools/word-checks/Test-TexLogo.ps1` (same structure as
`Test-PageReferences.ps1`: hidden Word through `tools/harness/ConversionHarness.ps1`, `-Configuration`, `-Case`, one
block per case, FAIL lines, the last line counts failures, exit code 1 on failure). In Word cases the document's
text is set by the script, then the whole paragraph is given 10.5 pt (`Font.Size`) unless the case says otherwise.
"Letters" means, per letter of the logo, `Font.Size`, `Font.Position`, `Font.Spacing` read back, and `w:position`
and `w:spacing` of its run in `WordOpenXML` (absent = 0), written (size, position, spacing; w:position, w:spacing). "Snapshot" is as in
`Test-PageReferences.ps1` (story texts, revisions, fields, bookmarks) plus the letters' formatting of the changed
paragraph. Expected Word values come from `probes/tex-logo.ps1` and `probes/word-rounding.ps1` (2026-12-23) and the
formulas of 3.2.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1 | `TryRead`: `\TeX`, `\LaTeX`, ` \LaTeX{} `, `\TeX{}` | Kinds TeX, LaTeX, LaTeX, TeX | R1 | Automated (Core) |
| C2 | `TryRead`: `\latex`, `\LATEX`, `\Latex`, `\tex`, `\LaTeXe`, `\TeXbook`, `\LaTeX{x}`, `\LaTeX{ }`, `\LaTeX{`, `\LaTeX x`, `\LaTeX*`, `\TeX\TeX`, `\` + `\LaTeX`, `$\LaTeX$`, `LaTeX`, `` (empty) | null | R3 | Automated (Core) |
| C3 | `Find("see \LaTeX{} and \TeX here", caret)` for caret 4, 5, 12, 13, 17, 18, 21, 22 | null, (4, 12), (4, 12), null, null, (17, 21), (17, 21), null | R1 | Automated (Core) |
| C4 | `Find` on `\` + `\LaTeX` caret 3; `\LaTeXe` caret 2; `\TeX2e` caret 2; `\TeX\TeX` caret 6; `a\TeX{}b` caret 7 | null; null; (0, 4); (4, 8); (1, 7) | R1, R3 | Automated (Core) |
| C5 | `Letters(21)`, `Letters(24)`, `Letters(48)`, `Letters(2)` of LaTeX; `Letters(21)` of TeX | The rows of 3.2 (character, HalfPoints, Position, Spacing), in order | R2 | Automated (Core) |
| C6 | `TryRead(null)`, `Find(null, 0)`, `Find("a", -1)`, `Find("a", 2)`, `Letters(1)`, `Letters(0)` | `ArgumentNullException` ×2, `ArgumentOutOfRangeException` ×4 | 3.2 | Automated (Core) |
| C7 | `EquationSource.Read(@"\LaTeX", …)`, `Read(@" \TeX{} ", …)` | Kind `Logo`, `Logo.Kind` LaTeX / TeX; `Error`, `Input`, `Paragraph`, `Reference` null | R1 | Automated (Core) |
| C8 | `EquationSource.Read` of `$\LaTeX$`, `\LaTeXe`, `\LaTeX{x}` (both coverage values) | Kind `Error`, `UnsupportedCommand`, detail `\LaTeX` / `\LaTeXe` / `\LaTeX`, `ErrorPosition` 1 / 0 / 0 (current build, run 2026-12-23) | R3 | Automated (Core) |
| W1 | Main text `see \LaTeX here`; caret between `L` and `a`; convert (Track Changes off) | No message; paragraph text `see LATEX here`; letters L (10.5, 0, -3.8; 0, -76), A (7.5, 2, -1.6; 4, -32), T (10.5, 0, -1.75; 0, -35), E (10.5, -2, -1.3; -4, -26), X (10.5, 0, 0; 0, 0); `OMaths.Count` 0, no fields; the selection is collapsed right before ` here`; one `Undo` restores the snapshot taken before converting | R1, R2 | Automated (Word) |
| W1T | As W1, then `Selection.TypeText('Z')` right after the conversion | Paragraph text `see LATEXZ here`; `Z` has (10.5, 0, 0; 0, 0) | R1 | Automated (Word) |
| W2 | Main text `a \TeX{} b` at 12 pt, `\TeX{}` selected, its first character made bold; convert | Paragraph text `a TEX b`; letters T (12, 0, -2; 0, -40), E (12, -3, -1.5; -6, -30), X (12, 0, 0; 0, 0); all three `Font.Bold` = -1 | R1, R2 | Automated (Word) |
| W3 | As W1 but `\LaTeX` selected and Track Changes on | Letters as W1; the paragraph's revisions are exactly: insertion `LATEX`, deletion `\LaTeX`, and formatting revisions (type 3) on `L`, `A`, `T`, `E`; one `Undo` restores the snapshot | R1 | Automated (Word) |
| W4 | `x \LaTeX x` in a footnote, the primary header and a text box (one document per story, made as in `probes/tex-logo.ps1`: `Footnotes.Add`, `Headers(1).Range`, `Shapes.AddTextbox`); caret inside `\LaTeX`; convert | In each: no message; the story's text holds `x LATEX x`; letters as W1; one `Undo` restores the story's snapshot | R1 | Automated (Word) |
| W4C | `x \LaTeX x` in a comment (`Comments.Add`); caret inside `\LaTeX`; convert | Message `Conversion is not available in comments.` (the existing refusal of every conversion in comments, `ConversionTarget.CheckSelectionStory`); the snapshot is unchanged | R1, 3.2 | Automated (Word) |
| W5 | Main text `a b`, caret right after `a `; Paste LaTeX with `\TeX` | Result true; no message; paragraph text `a TEXb`; letters T, E, X as W1's T, E, X | R1 | Automated (Word) |
| W6 | Main text `see $\LaTeX$ here`; caret between `L` and `a` | A message is shown (the current unsupported-command error); the snapshot is unchanged | R3 | Automated (Word) |
| W7 | Main text `see \LaTeXe here`; caret between `L` and `a` | Message `No equation to convert was found at the cursor.`; the snapshot is unchanged | R3 | Automated (Word) |
| W8 | Main text `see $a$ here`, converted; then `InsertFromEditor(…, @"\TeX", replacing: true, …)` on the equation as `Test-EditorComments.ps1` replaces one | Result true; no message; paragraph text `see TEX here`; `OMaths.Count` 0; letters T, E, X as W1's; each of T, E, X has `Font.Italic` 0 and the `Font.Name` of the `s` of `see` (run of `probes/math-replace.ps1`, 2026-12-23: clearing the math first gives plain text in the paragraph's font) | R1 | Automated (Word) |
| M1 | See below | | R1, R2 | Manual |

M1 (manual, the installed Release build of this branch, Word visible). Start: close Word; open Word; create a blank
document; set Track Changes off. In the document, type `With \LaTeX and \TeX, as letters LaTeX TeX` (do not press
Enter). Select the whole line and set the font to Times New Roman, 24 pt (any way). Click between `L` and `a` of
`\LaTeX` and press **LaTeX → Equation** on the Insert tab (挿入タブの **LaTeX → 数式** in a Japanese UI). Click between
`T` and `e` of `\TeX` and press the same button.
Expected: the line reads `With LATEX and TEX, as letters LaTeX TeX`. In both logos, the E's baseline is lower than
the baseline of the T and the X next to it, and the E's left edge is under the T's right arm (no gap between T and E).
In the first logo, the A is smaller than the L and the T, the A's bottom is above the L's baseline, and the A stands
over the L's foot (the A's left edge is left of the L's right edge). Then press Ctrl+Z once: the second logo
is `\TeX` again, the first is unchanged. Close the document without saving.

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
-Expect Present`; afterwards a normal Release build and `-Expect Absent`): the new `Test-TexLogo.ps1` and all
existing checks in `tools/word-checks/` (StoryConversions, TrackedRevisions, LabelAddition, LabelRename,
SidesetDialog, CaretShapeAnchors, PasteLatex, UnavailableDocuments, EditorComments, EditorConditions, EditorReadBack,
PrimeSpacing, PageReferences).

## 9. Open questions

- (none)
