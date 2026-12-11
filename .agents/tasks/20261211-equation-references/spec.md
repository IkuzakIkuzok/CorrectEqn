# Cross-references to equation numbers: `\label`, `\ref`, `\eqref`

- Status: Approved
- Task ID: 20261211-equation-references
- Branch: agents/equation-references

---

## 1. Objective

`\label` is currently ignored, so a converted document cannot refer to its equation numbers. Make `\label{L}` in a
numbered row mark that row's number with a Word bookmark whose name encodes L reversibly and readably, and make the
Convert button turn `\ref{L}` / `\eqref{L}` written in body text into a Word `REF` field that shows the number
(`1` / `(1)`) and follows renumbering. The add-in only ever touches fields and bookmarks of the forms it writes.
Success: references show the right numbers after equations are inserted before them, survive save and reopen, and
the label of each equation can be read in Word's own Bookmark and Cross-reference dialogs.

## 2. Requirements

- R1: In a numbered row of a display equation, `\label{L}` puts a bookmark named `BookmarkName(L)` around that row's
  number (the SEQ field, or the tag text without the parentheses that `\tag` adds).
- R2: `\label` where there is no number (inline math, unnumbered display, starred environments, `\notag` rows)
  stays accepted and ignored, as today.
- R3: The bookmark name determines L exactly (`LabelOf(BookmarkName(L)) == L`), contains only ASCII, and is not
  hidden, so Word lists it in Insert → Bookmark and Insert → Cross-reference.
- R4: Converting text `\ref{L}` / `\eqref{L}` (selected, or at the caret) replaces it with a `REF` field (`\eqref`:
  `(` + field + `)`) showing the current number of label L. One undo step.
- R5: A reference to a label that no bookmark in the document defines is refused with a message; nothing changes.
- R6: Converting an equation whose label is already defined in the document is refused with a message; nothing
  changes. Two rows of one equation with the same label is a conversion error.
- R7: After a conversion that inserts automatic numbers, CorrectEqn's REF fields in the main text show the new numbers.
- R8: The add-in updates, inserts and checks only fields and bookmarks of the exact forms defined in 3.2
  ("CorrectEqn forms"); any other field (Word captions, other add-ins, the user's own) is never updated or changed.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API (CorrectEqn.Core)

```csharp
public enum LatexErrorKind
{
    /* existing members unchanged */
    DuplicateLabel, // the same label on two rows of one input; Position = second \label's backslash, Detail = label
    LabelTooLong,   // encoded label longer than 36 characters; Position = the \label's backslash, Detail = label
}

public enum EquationReferenceStyle { Number, Parenthesized } // \ref, \eqref

public sealed class EquationReference
{
    public string Label { get; }                  // exact text between the braces
    public EquationReferenceStyle Style { get; }

    // Whole trimmed text is exactly one "\ref{L}" or "\eqref{L}" with non-empty L containing no "{", "}" or
    // LatexMathLocator.Obstacle; otherwise null. ArgumentNullException on null.
    public static EquationReference? TryRead(string selectedText);

    // Span of a "\ref{L}" / "\eqref{L}" (same L rules) with Start < caret <= End, scanning like LatexMathLocator
    // (a backslash pair "\x" is one token, so "\\ref{a}" is not a reference). Null if none.
    // ArgumentNullException / ArgumentOutOfRangeException as LatexMathLocator.Find.
    public static (int Start, int End)? Find(string text, int caret);
}

public static class EquationLabels
{
    public const string Prefix = "CEq_";

    // Prefix + Encode(label) (3.2) when the encoding has at most 36 characters, so the name fits Word's 40.
    // False (name null) when the label is empty or too long. ArgumentNullException on null.
    public static bool TryGetBookmarkName(string label, out string? name);

    // The label encoded in a bookmark name; null when the name is not a CorrectEqn form (prefix compared
    // ignoring case, then a complete valid encoding, compared ignoring case). ArgumentNullException on null.
    public static string? LabelOf(string bookmarkName);

    // Labels of the CorrectEqn bookmarks (w:bookmarkStart whose w:name has a non-null LabelOf) in the element,
    // in document order. ArgumentNullException on null.
    public static IReadOnlyList<string> Of(XElement paragraph);
}
```

### 3.2 Behavioral contract

Label encoding (`Encode`, reversed by `LabelOf`), one UTF-16 code unit at a time; output is lowercase ASCII:

| Label character | Encoded as |
|---|---|
| `a`–`z`, `0`–`9` | itself |
| `:` | `_c` |
| `-` | `_h` |
| `.` | `_d` |
| `_` | `_u` |
| `A`–`Z` | `_k` + the lowercase letter |
| anything else (other ASCII, non-ASCII, each surrogate) | `_x` + 4 lowercase hex digits of the code unit |

Examples: `eq:energy` → `CEq_eq_cenergy`; `eq:E_field` → `CEq_eq_c_ke_ufield`; `式1` → `CEq__x5f0f1`.
`LabelOf` reads the name case-insensitively (Word does not keep bookmark-name case); an empty encoding, an unknown code after `_`,
a truncated `_x`/`_k` sequence, `_k` followed by a non-letter, or any character outside `[a-z0-9_]` (ignoring case)
gives null. `_x` sequences decoding to an ASCII letter, digit or one of `: - . _` are not produced by `Encode` and
are rejected too, so each label has exactly one name.

Labels (parser):

- `\label{L}` belongs to the innermost **numbering row** enclosing it: a row of `equation` / `align` / `gather`
  (starred or not), or the single row of any other display input. Labels inside nested `aligned`, `cases`, matrices,
  groups or `\text` belong to that outer row. In inline mode there is no row and the label is ignored.
- L is the raw argument text exactly (no trimming; as `RawGroup` reads it today, after macro expansion of the input).
  `\label{}` is `MissingArgument` with Detail `\label` in every mode.
- A row with a label but no number (R2) ignores it (no length check either). A second `\label` in one row is
  `MisplacedToken` at its backslash (as a second `\tag`). The same L on two rows of one input is `DuplicateLabel`.
  A label in a numbered row whose encoding is too long is `LabelTooLong`.
- Bookmark XML, as direct children of the row's `m:e`, ids `0, 1, …` in document order within the paragraph
  (Word renumbers ids on insertion — checked), name = the bookmark name of L:
  - automatic number: `w:bookmarkStart` immediately before the `fldChar begin` run, `w:bookmarkEnd` immediately
    after the `fldChar end` run. Other runs unchanged (A31 still holds).
  - `\tag{X}` with a label: runs `#`, `(`, `X`, `)` (instead of `#`, `(X)`), bookmark around the `X` run.
    `\tag*{X}` with a label: bookmark around the `X` run. Tagged rows **without** a label are unchanged.
- The bookmark elements carry no color and do not change `Text` of the row.

CorrectEqn forms (R8). The add-in recognizes only these; matching is ordinal on `Field.Code.Text`:

- Equation number field: type `wdFieldSequence`, code exactly ` SEQ Equation \* ARABIC `, and inside a math zone
  (`Field.Code.OMaths.Count > 0`). Numbers written by earlier CorrectEqn versions match this too.
- Reference field: type `wdFieldRef`, code exactly ` REF ` + name + ` \h \* CHARFORMAT ` where `LabelOf(name)` is not
  null. (Amended 2026-12-11 with the human's approval: without `\* CHARFORMAT` Word copies the bookmark's math
  formatting, so the result becomes a math zone inside the text, shown as `()` after renumbering; with it the result
  is plain text formatted like the field code — checked, see docs/WORD-BEHAVIOR.md.)
- Bookmark: a bookmark whose name has a non-null `LabelOf`.
- Consequence (behavior change): `SEQ Equation` fields outside math (Word's Insert Caption) are no longer updated by
  the add-in; they still count in the numbering as before, since that is how SEQ works.

References (add-in, Convert button):

- Selection: if `EquationReference.TryRead(selected text)` succeeds, the selection is a reference; otherwise it is
  an equation as today. The existing plain-text check applies to both.
- Caret: the math locator runs first; only if it finds nothing, `EquationReference.Find` runs on the same text
  (same obstacle handling). If neither finds anything, the existing "no math at cursor" message is shown.
- Label too long for a name: message `LabelTooLong` with L. No bookmark `name` in the document
  (`Document.Bookmarks.Exists`): message `ReferenceUndefined` with L. In both cases nothing changes.
- Insertion: the reference text is replaced by a field with code ` REF <name> \h \* CHARFORMAT ` (result: the
  bookmark text as plain text, e.g. `1`), for `\eqref` surrounded by plain text `(` and `)`. The field code, its
  result and the parentheses take the formatting of the replaced text's first character; the add-in does not set
  fonts itself, so the reference text may be any length (`\ref` replaces it with no remaining text). One undo
  entry with the existing undo name. The new field is updated; no other field is.

Equation conversion (add-in):

- Before insertion, for each label in `EquationLabels.Of(paragraph)` whose bookmark already exists in the document,
  show `LabelAlreadyUsed` with L; nothing changes.
- Field update after the insertion (only when the inserted equation has automatic numbers, as today): first every
  CorrectEqn equation number field in the main text story, **then** every CorrectEqn reference field in the main
  text story. (Updating REF before SEQ leaves old numbers — checked.) No other field is updated.
- `DuplicateLabel` and `LabelTooLong` errors are shown with their messages (L in them) and the usual error context.

Thread safety / ownership: unchanged (static, stateless Core API; the add-in runs on Word's thread).

### 3.3 Structure

- Core: label handling in `LatexParser` (row tracking, `FinishRow`); new file `EquationReference.cs` holding
  `EquationReferenceStyle`, `EquationReference`, `EquationLabels`. `LatexErrorKind` gains two members.
- Add-in: `LatexSelectionConverter` (dispatch selection/caret to reference, duplicate check, field recognition and
  update order, `Describe`), `UiStrings` (messages `ReferenceUndefined`, `LabelAlreadyUsed`, `DuplicateLabel`,
  `LabelTooLong`, Japanese and English).
- Docs: README.md / README.ja.md (a "References" section: syntax, label characters and the 36-character limit,
  names visible in Word's dialogs, the `CEq_` prefix is reserved, the forward-reference rule, only CorrectEqn's fields
  are updated; remove "`\label` ignored" / "no cross-references"); docs/DEVELOPMENT.md design rule "writes nothing
  … except" extended to reference fields, and "updates only CorrectEqn forms".

## 4. Constraints

- Compatibility: no breaking change to existing public members; output for inputs without `\label` is unchanged
  except that `\label{}` now errors. `ConversionTests.cs:198` (`\displaystyle a\textstyle\label{test}`, inline) and
  A30–A33b in `ConversionTests.cs` must stay as they are.
- Dependencies: BCL only in Core; no new packages; tests xUnit only.
- Design rules (docs/DEVELOPMENT.md):
  - Core must not reference Office or VSTO. All LaTeX knowledge (label/ref syntax, label encoding) lives in Core;
    the add-in only handles selection, insertion, undo, field recognition/update and messages.
  - The add-in writes nothing to the document except the converted equation, reference fields, and updated results
    of CorrectEqn forms (3.2).
  - Code and comments in English. User-facing strings only in `UiStrings`, Japanese and English.
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`).
  - Do not change Word application-wide settings (view options, `Bookmarks.ShowHidden`, etc.).
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes.

## 5. Non-goals

- `\ref` / `\eqref` inside math (they stay `UnsupportedCommand`), and `\pageref`, `\autoref`, `\cref`, `\hyperref`.
- Converting all references in the document at once; inserting references to labels not yet defined.
- A command that lists or shows labels (Word's dialogs are used; `LabelOf` makes such a command possible later).
- Labels for figures, tables, sections; labels in unnumbered rows referring to anything.
- Updating fields outside the main text story (footnotes, headers, text boxes).
- Changing how `\tag` text is styled (it stays math text; a REF to `\tag{A}` shows the math-italic `𝐴`).
- Refactoring the parser or the locator beyond what the label row tracking needs.

## 6. Implementation freedom

- Private/internal naming and splitting; how the current numbering row is tracked in the parser.
- How the add-in inserts the field and parentheses (Word API vs InsertXML), within 3.2.

## 7. Acceptance criteria

`Bm(L)` = the name from `TryGetBookmarkName(L)`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `TryGetBookmarkName` for `eq:energy`, `eq:navier-stokes`, `eq:E_field`, `a.b`, `式1`, `a b`, `𝑥` | `CEq_eq_cenergy`, `CEq_eq_cnavier_hstokes`, `CEq_eq_c_ke_ufield`, `CEq_a_db`, `CEq__x5f0f1`, `CEq_a_x0020b`, `CEq__xd835_xdc65` | R3 | Automated |
| A2 | `TryGetBookmarkName` for 36 lowercase letters; 37 letters; `aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa:` (34 + `:` = 36); 35 + `:`; empty | true (40-char name); false; true; false; false | 3.1 | Automated |
| A3 | `LabelOf(Bm(L))` for every label in A1 and A2, and `LabelOf(Bm(L).ToUpperInvariant())` | L | R3 | Automated |
| A4 | `LabelOf` of `eq_cenergy` (no prefix), `CEq_`, `CEq_a_z`, `CEq_a_x12`, `CEq_a_k1`, `CEq_a_k`, `CEq_a_x0061`, `CEq_a-b`, `CEq_a_`, null | null ×9; ArgumentNullException | R3, R8 | Automated |
| A5 | Display `\begin{equation}a\label{eq:a}\end{equation}` | row's `m:e`: `bookmarkStart(id 0, name Bm(eq:a))` directly before the `fldChar begin` run, `bookmarkEnd(id 0)` directly after `fldChar end`; `Of` = [`eq:a`] | R1 | Automated |
| A6 | `\begin{align}a\label{x}\\b\notag\label{y}\\c\label{z}\end{align}` | rows 1 and 3 have bookmarks Bm(x) id 0, Bm(z) id 1; row 2 none; `Of` = [`x`,`z`] | R1, R2 | Automated |
| A7 | Display `a\tag{1.2}\label{t}` | last runs `#`,`(`,`1.2`,`)`; bookmark Bm(t) around the `1.2` run only | R1 | Automated |
| A8 | Display `a\tag*{★}\label{s}` | runs `#`,`★`; bookmark around `★` | R1 | Automated |
| A9 | `E=mc^2 \tag{1.2}` (no label) | unchanged: A30 (`#`,`(1.2)`) still passes | R1 | Automated |
| A10 | `\begin{equation}\begin{aligned}a&=b\label{n}\\&=c\end{aligned}\end{equation}` | one bookmark Bm(n) around the equation's single SEQ field | 3.2 | Automated |
| A11 | `\begin{equation*}a\label{x}\end{equation*}`, `\[a\label{x}\]`, inline `a\label{x}`, `\begin{equation*}a\label{` + 40 letters + `}\end{equation*}` | no `bookmarkStart`; `Of` empty; no error | R2 | Automated |
| A12 | `\begin{equation}a\label{}\end{equation}` and inline `a\label{}` | `MissingArgument`, Detail `\label` | 3.2 | Automated |
| A13 | `\begin{equation}a\label{x}\label{y}\end{equation}` | `MisplacedToken` at the second `\label` | 3.2 | Automated |
| A14 | `\begin{align}a\label{x}\\b\label{x}\end{align}` | `DuplicateLabel`, Position = second `\label`, Detail `x` | R6 | Automated |
| A15 | `\begin{equation}a\label{` + 37 letters + `}\end{equation}` | `LabelTooLong`, Position = `\label`, Detail = the label | 3.2 | Automated |
| A16 | macros `\newcommand\lbl[1]{\label{eq:#1}}`, display `\begin{equation}a\lbl{b}\end{equation}` | bookmark Bm(`eq:b`) | 3.2 | Automated |
| A17 | `\color{red}\begin{equation}a\label{x}\end{equation}` | bookmark elements present, with no `w:color` / `rPr` | 3.2 | Automated |
| A18 | `ConvertApproximately` on display `\begin{equation}a\lhd b\label{x}\end{equation}` | bookmark present; `Of` = [`x`] | 3.1 | Automated |
| A19 | `Of` on an element with `w:bookmarkStart` names `CEq_eq_ca`, `UserMark`, `CEq_a_z`; `Of(null)` | [`eq:a`]; ArgumentNullException | 3.1, R8 | Automated |
| A20 | `TryRead`: `\ref{eq:a}`, ` \eqref{式1} ` | Label `eq:a` Style Number; Label `式1` Style Parenthesized | R4 | Automated |
| A21 | `TryRead`: `\ref{}`, `\ref{a}b`, `$\ref{a}$`, `\ref a`, `\refx{a}`, `\ref{a{b}}`, `\eqref{a`; `TryRead(null)` | null ×7; ArgumentNullException | R4 | Automated |
| A22 | `Find("式\eqref{a}より", caret)` for every caret 0..12 | span (1,10) for carets 2..10; null for 0, 1, 11, 12 | R4 | Automated |
| A23 | `Find(@"\\ref{a}", 5)`; `Find("\\ref{a\uFFFCb}", 3)`; null text; caret -1 / length+1 | null; null; ArgumentNullException; ArgumentOutOfRangeException | R4 | Automated |
| A24 | Word: equations `\begin{equation}a\label{eq:p}\end{equation}`, `\begin{equation}b\label{eq:q}\end{equation}`; text `式\eqref{eq:q}と\ref{eq:p}` (caret in each, convert) | text `式(2)と1`; field codes ` REF CEq_eq_cq \h \* CHARFORMAT ` / ` REF CEq_eq_cp \h \* CHARFORMAT `; both conversions succeed; Ctrl+click jumps to the equation; Ctrl+Z once restores each reference text | R4 | Manual: build, open Word, type, convert each with the button |
| A25 | A24 doc; Insert → Bookmark, then Insert → Cross-reference (type Bookmark) | both list `CEq_eq_cp`, `CEq_eq_cq`; Go To selects the equation's number | R3 | Manual |
| A26 | A24 doc; insert a new numbered equation above the first and convert it | references show `(3)` and `2` without pressing F9, as ordinary text (not an equation) in the surrounding text's font; then convert another `\eqref{eq:q}` typed after them: it succeeds | R7 | Manual |
| A26b | Text `\ref{eq:p}` made bold, red, Arial before converting | the number keeps bold, red, Arial after conversion and after A26's renumbering | R4 | Manual |
| A27 | A24 doc plus: a caption via References → Insert Caption (label Equation) at the end, a user bookmark `Mine` on a word with a `REF Mine` field elsewhere; change the bookmarked word; then do A26 | the caption field result and the `REF Mine` result are not changed by the conversion (their field codes and results stay as before); CorrectEqn's numbers and references are updated | R8 | Manual |
| A28 | Selection `\ref{eq:nothere}`; then convert another `\begin{equation}c\label{eq:p}\end{equation}`; then `\ref{` + 37 letters + `}` | message "label not found" with `eq:nothere`; "label already used" with `eq:p`; "label too long"; document unchanged each time | R5, R6 | Manual |
| A29 | `\begin{equation}a\label{t}\tag{A}\end{equation}`, then `\eqref{t}` | shows `(𝐴)` | R1, R4 | Manual |
| A30 | Save the A26 document as .docx, close, reopen, select all, F9 | references and numbers unchanged | R4 | Manual |
| A31 | Existing tests | all pass, unchanged | 4 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it. A24–A30 are checked by the human in Word.

## 9. Open questions

(none — decided with the human: reversible ASCII encoding with visible bookmarks; the existing Convert button;
references to undefined labels are refused; Word's own dialogs are the way to see labels.)
