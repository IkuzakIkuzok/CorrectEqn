# Edit an existing equation in the LaTeX editor (stage 1)

- Status: Approved
- Task ID: 20261220-edit-equation
- Branch: agents/edit-equation

---

## 1. Objective

With the caret in an equation (or the equation selected), **LaTeX Editor** refuses today ("cannot insert inside an
equation"). Instead, open the editor with that equation written back as LaTeX, and replace the equation with the
edited LaTeX on **Ctrl+Enter**. This needs a converter from OMML back to LaTeX in CorrectEqn.Core.

Stage 1 covers equations without equation numbers (inline, and display equations alone in their paragraph). Numbered
equations, labels and `\tag` (stage 2) and best-effort output for constructs CorrectEqn does not generate (stage 3)
come later.

## 2. Requirements

- R1: CorrectEqn.Core can write an OMML equation back as LaTeX that converts to the same equation (3.2, 3.3).
- R2: **LaTeX Editor** with the caret in an equation, or with a selection inside one equation or covering exactly
  one, opens the editor with that equation's LaTeX (3.4).
- R3: **Ctrl+Enter** / **Replace** replaces the equation through the existing insertion path, as one undo step (3.5).
- R4: Equations stage 1 cannot write are refused with a message, and the editor does not open (3.4).
- R5: The READMEs describe editing an equation (3.7).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Terms

- **Equation**: a Word `OMath`. **Inline**: `OMath.Type` 1. **Display**: `OMath.Type` 0 (this includes an inline
  equation alone in its paragraph, which Word shows and stores as display; WORD-BEHAVIOR.md, "Reading and replacing an
  existing equation").
- **The equation's OMML**: the first `m:oMath` in `OMath.Range.WordOpenXML` (that XML wraps even an inline equation
  in `m:oMathPara`).
- **Normalized OMML** (used by the tests, 3.3): the `m:oMath` with
  1. every `w:rPr` child other than `w:color` removed, and `xml:space` attributes removed;
  2. property values equal to the OMML default (ECMA-376 Part 1, 22.1) removed, including those Word drops:
     `degHide` 0, `subHide` / `supHide` 0, `begChr` `(`, `endChr` `)`, `nary` `chr` U+222B, `acc` `chr` U+0302;
  3. `m:ctrlPr` removed, then every property element (`m:*Pr`) left empty removed;
  4. `m:r` with empty text removed; then adjacent `m:r` with equal `m:rPr` and `w:rPr` merged, their text joined;
  5. `pmatrix`-style `m:mPr` > `m:mcs` with a single `m:mc` of `count` = column count and `mcJc` center removed
     (Word adds it; it equals no `mcs`).

### 3.2 Writing LaTeX (CorrectEqn.Core)

```csharp
public static class OmmlLatexWriter
{
    // Writes the m:oMath as LaTeX without math delimiters. mode is the mode the text will be converted in
    // (Display for a display equation). Throws OmmlNotWritableException when a construct cannot be written.
    public static string Write(XElement oMath, MathMode mode);
}

public sealed class OmmlNotWritableException : Exception
{
    // A short English name of the construct, e.g. "m:sPre with m:ctrlPr only", "field", "U+1D400 in m:t".
    public string Construct { get; }
}
```

Rules:

- **Contract**: for every OMML `Convert` produces, `Write` returns LaTeX that `Convert` (same mode, no macros)
  turns into the same normalized OMML; likewise for the normalized OMML itself (Word's form) as input.
- Output has no `$` / `\[` delimiters. A top-level `m:eqArr` in display mode is written as an environment that
  converts back to it (e.g. `\begin{align*}…\end{align*}`); otherwise no environment wraps the whole.
- Characters: a character `Convert` produces from a command is written as that command (when several commands give
  it, a fixed one: the name listed first in `LatexSymbols`); a command name followed by a letter gets one space
  (`\alpha x`); characters that `Convert` accepts as themselves (letters, digits, `+ - = ( ) [ ] / | , . ; : ! ? ' <
  >` and others it passes through) are written as themselves; LaTeX special characters are escaped (`\{ \} \# \% \&
  \_ \$`). Space characters `Convert` produces from spacing commands are written as those commands (`\,`, `\;`,
  `\quad`, …).
- Arguments are always braced: `x^{2}`, `\frac{a}{b}`, `\sqrt[3]{x}`, `\hat{x}`, `\mathrm{d}`.
- Run properties: `m:sty` / `m:scr` / `m:nor` as the style commands `Convert` reads (`\mathrm`, `\mathbf`,
  `\mathbb`, `\text`, …), one command around each maximal sequence of adjacent runs with the same style; `w:color`
  as a braced group around each maximal sequence with the same color: `{\color[HTML]{FF0000}x}+y` (checked: only `x`
  is colored).
- Readability (added 2026-12-20 after review, approved by the human):
  1. Braces that are not argument braces are written only where the text would otherwise not convert back to the
     same OMML; decide by converting the candidate without them (argument braces such as `x^{2}`, `\frac{a}{b}` stay).
  2. A `,` or `;` is written as itself, and the space `Convert` adds after it automatically is not written.
  3. A single prime is written `'` (as `''` is for a double prime).
  4. When the OMML is exactly what `pmatrix`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`, `matrix`, `cases`,
     `\underbrace{…}_{…}` or `\overbrace{…}^{…}` produces, that environment or command is written.
  5. Further exact examples:

| `Convert` input (inline) | `Write` output |
|---|---|
| `f(x,y)` | `f(x,y)` |
| `\sin^2 x + \cos^2 x = 1` | `\sin^{2}x+\cos^{2}x=1` |
| `\int_0^\infty e^{-x^2}\,dx` | `\int_{0}^{\infty}e^{-x^{2}}\,dx` |
| `\sum_{k=0}^{n} \binom{n}{k}` | `\sum_{k=0}^{n}\binom{n}{k}` |
| `\operatorname{rank} A` | `\operatorname{rank}A` |
| `\mathbb{R}^n` | `\mathbb{R}^{n}` |
| `x'' + y'` | `x''+y'` |
| `\begin{pmatrix}a&b\\c&d\end{pmatrix}` | `\begin{pmatrix}a&b\\c&d\end{pmatrix}` |
| `\begin{cases}1 & x>0\\0&\text{otherwise}\end{cases}` | `\begin{cases}1&x>0\\0&\text{otherwise}\end{cases}` |
| `\underbrace{a+b}_{2}` | `\underbrace{a+b}_{2}` |

- The zero-size breakers `Convert` adds for layout chains (WORD-BEHAVIOR.md, "Nesting depth") are not written.
- Anything else in the OMML (an element or property `Convert` never produces, a character it cannot read back, a
  `w:` element other than `w:rPr` inside the math, such as fields, bookmarks or revisions) throws
  `OmmlNotWritableException`.
- Examples (exact output):

| `Convert` input (inline) | `Write` output |
|---|---|
| `x^2` | `x^{2}` |
| `\frac ab` | `\frac{a}{b}` |
| `\alpha x+\beta` | `\alpha x+\beta` |
| `\sqrt[3]x` | `\sqrt[3]{x}` |
| `\sum_{i=1}^n i` | `\sum_{i=1}^{n}i` |
| `\mathrm d x` | `\mathrm{d}x` |
| `\hat x` | `\hat{x}` |
| `\left(a\right)` | `\left(a\right)` |

  (Each pair was checked to convert to the same OMML on 2026-12-20.)

### 3.3 Round-trip corpus (tests)

The tests check the contract of 3.2 on, at least:

1. every command name in `LatexSymbols`' tables, alone (or with the arguments it needs: `{a}`), inline;
2. every construct row of the README's "Supported" section, with an example input written in the test, inline and,
   where the README allows it, display;
3. the 18 samples of the WORD-BEHAVIOR.md probe, and nestings of two different constructs from 2 (e.g. a fraction
   in a superscript in a radical);
4. each input both as `Convert` output and as its normalized form.

Inputs whose OMML cannot be written back exactly (for instance an approximation that loses information, `\color`
names that become the same hex) are listed in the test with the reason; the review checks that list. User macros are
not involved (Write sees the expanded result).

### 3.4 Opening the editor on an equation (add-in)

When **LaTeX Editor** is pressed, the target equation is:

- with a collapsed selection: the equation for which `Range.OMaths` of the caret has one item (the caret inside it or
  at either edge: an insertion at an edge would join the equation; WORD-BEHAVIOR.md, "Inserting at a caret");
- with a non-empty selection: the one equation that contains the selection or whose range equals it.

Other selections behave as today (plain text: insert in its place; text with equations: the existing refusal).

The target equation is refused, with a message box (title `CorrectEqn`) and the editor not opened, when:

| Condition | Message (ja / en) |
|---|---|
| Its range contains a field or a bookmark (equation numbers, labels) | 「番号やラベルの付いた数式は、エディタで編集できません。」 / "Equations with numbers or labels cannot be edited in the editor." |
| Display, and its paragraph's `m:oMathPara` holds more than one `m:oMath` | 「複数の数式からなる段落は、エディタで編集できません。」 / "A paragraph of several equations cannot be edited in the editor." |
| Its range has tracked revisions | 「変更履歴のある数式は、エディタで編集できません。」 / "Equations with tracked changes cannot be edited in the editor." |
| `Write` throws | 「この数式は LaTeX に戻せません（{0}）。」 / "This equation cannot be written as LaTeX ({0})." with `{0}` = `Construct` |

The existing story checks (comment, Read Mode, forms) and the Original-view refusal apply first, unchanged.

Otherwise, the add-in selects the equation's whole range in Word and opens the editor with:

- the text `Write(oMath, Display or Inline by 3.1)`, the caret at its end;
- the title 「LaTeX エディタ - 数式の編集」 / "LaTeX Editor - Edit Equation";
- the insert button 「置き換え (Ctrl+Enter)」 / "Replace (Ctrl+Enter)";
- the close confirmation asked only when the text differs from the initial text (otherwise as today).

When the editor closes without replacing, Word's selection is set back to what it was before the editor opened.

### 3.5 Replacing

**Ctrl+Enter** / **Replace** inserts the text as the editor inserts today, with the selection being the equation's
whole range: the same checks, the same rules for inline and display (the text has no delimiters, so it is inline
when the equation had text beside it in its paragraph and display when it was alone; delimiters typed by the user
apply as usual), one undo step 「LaTeX → 数式」, and the caret after the new equation. `ConversionTarget` lets a
selection that equals one equation's range be replaced for `LatexOrigin.Editor` only; for other origins it is refused
as today. An empty text shows the existing 「LaTeX を入力してください。」 error (no deletion).

### 3.6 Unchanged

Opening the editor elsewhere, the editor's keys, the live check, Paste LaTeX and conversion of selected LaTeX.

### 3.7 README

`README.md`, after the LaTeX Editor paragraph's sentence on **Ctrl+Tab**:

> With the cursor in an equation (or the equation selected), **LaTeX Editor** opens with that equation written as
> LaTeX, and **Ctrl+Enter** (**Replace**) replaces it. Equations with numbers or labels, with tracked changes, or with
> parts that cannot be written as LaTeX cannot be edited this way.

`README.ja.md`, at the same place:

> 数式の中にカーソルを置いて（または数式を選択して）**LaTeX エディタ** を押すと、その数式を LaTeX に戻した状態で
> エディタが開き、**Ctrl+Enter**（**置き換え**）で置き換えます。番号やラベルの付いた数式、変更履歴のある数式、
> LaTeX に戻せない部分を含む数式は、この方法では編集できません。

## 4. Constraints

- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Core` must not reference Office or VSTO assemblies; all LaTeX
  knowledge lives in Core, the add-in only handles the selection, insertion, undo, field update and messages. Core
  depends only on the BCL; tests use xUnit only. No third-party LaTeX/MathML libraries, pandoc, Office's MML2OMML.XSL,
  or Word's built-in LaTeX build-up (or build-down). Code and comments in English; user-facing strings in the add-in's
  string table, Japanese and English.
- Command syntax is defined only by the parser's handlers; the writer takes command names from the existing tables
  (`LatexSymbols` and the parser's) rather than its own copies where a table exists.
- Do not modify: generated files, signing settings; the converter's output for any input (all existing tests keep
  passing unchanged).
- Conventions: keep encodings and line endings; `CorrectEqn.csproj` legacy format (one-line items, no final newline).
- Existing checks whose expectations change: `ConversionTarget.CheckInsertionTarget` for `LatexOrigin.Editor` with a
  caret in an equation (today: 「数式やフィールドの中には挿入できません。」) is no longer reached from
  `LatexEditorCommand.Show` for such a caret; the string stays for fields. No existing test covers it (grep
  `EditorInsideEquationOrField`: UiStrings and ConversionTarget only).

## 5. Non-goals

- Numbered equations, labels, `\tag` (stage 2); best-effort writing of constructs CorrectEqn does not generate
  (stage 3).
- Keeping the user's original LaTeX spelling or macros (the text is written from the equation).
- Deleting an equation with an empty editor; editing from Paste LaTeX or the conversion command.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- The writer's internal structure and the order of its rules; the test helper for normalization.
- Which spelling is written where the contract and 3.2 leave a choice (it must be deterministic and is visible in
  the tests).
- How the editor window learns its mode (constructor arguments, a small options type).

## 7. Acceptance criteria

Automated (xUnit, CorrectEqn.Core.Tests): the contract over the corpus of 3.3; the examples table of 3.2 exactly;
`OmmlNotWritableException` with `Construct` for an `m:oMath` holding a `w:fldChar`, a `w:bookmarkStart`, a `w:ins`,
and an OMML element `Convert` never produces (e.g. `m:groupChr` with `pos` top and a `vertJc` it never writes, or
whichever the implementation does not support, named in the test).

Manual cases. Every manual case starts the same way: close every Word window, start Word, open a new blank document.
"Convert" means: select the text given (exactly those characters) and press **挿入 → LaTeX → LaTeX → 数式**.
"Open the editor" means: press **挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing keys without clicking first.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Section 8 | Every command passes | all | Automated |
| A2 | Type `p $\frac{a}{b}$ q`; convert `$\frac{a}{b}$`; click on the `a` in the equation; open the editor | The editor's title is 「LaTeX エディタ - 数式の編集」, its text is `\frac{a}{b}`, and its button reads 「置き換え (Ctrl+Enter)」 | R2 | Manual |
| A3 | Type `p $\frac{a}{b}$ q`; convert `$\frac{a}{b}$`; click on the `a` in the equation; open the editor; press Ctrl+A; type `x^{2}` (the editor's brace completion leaves exactly `x^{2}`); press Ctrl+Enter; then press Ctrl+Z once | After Ctrl+Enter: the editor closes and the paragraph reads `p 𝑥² q`, one space on each side of the equation. After Ctrl+Z: the paragraph reads `p ` + the fraction a over b + ` q` again | R3 | Manual |
| A4 | Type `$\alpha+\beta$` as the only text of the paragraph; convert `$\alpha+\beta$`; click on the `α`; open the editor; press Ctrl+Enter | The editor's text is `\alpha+\beta` when it opens. After Ctrl+Enter the editor closes and the paragraph holds only the centered equation `α+β`, as before | R2, R3 | Manual |
| A5 | Type `\begin{equation} a=b \end{equation}` as the only text of the paragraph; convert `\begin{equation} a=b \end{equation}`; click on the `a` of the equation; open the editor | A message box titled 「CorrectEqn」 reads 「番号やラベルの付いた数式は、エディタで編集できません。」; after OK no editor is open | R4 | Manual |
| A6 | Type `p $abc$ q`; convert `$abc$`; click between the `b` and the `c` of the equation; open the editor; press Esc; type `z` | The editor closes without a question; the equation then reads `𝑎𝑏𝑧𝑐` (one equation, `z` between `b` and `c`) and the rest of the paragraph is unchanged | R2 | Manual |
| A7 | Type `p $abc$ q`; convert `$abc$`; click on the `a` of the equation; open the editor; type `+1`; press Esc | A message box reads 「入力した内容は失われます。エディタを閉じますか？」 | R2 | Manual |
| A8 | `README.md`, `README.ja.md` | The sentences of 3.7; `ReadmeConsistencyTests` passes | R5 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A2–A7 by the human.

## 9. Open questions

- Q1: Should **Paste LaTeX** with an equation selected also replace it (today: refused as "not plain text")? The
  insertion path supports it (WORD-BEHAVIOR.md). Recommendation: yes, in a later small task, to keep this one focused.
  Decided 2026-12-20: out of scope for this task (Paste LaTeX is unchanged).
