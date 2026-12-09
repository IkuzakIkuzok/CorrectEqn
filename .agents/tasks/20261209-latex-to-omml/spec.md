# Convert selected LaTeX into native Word equations

- Status: Approved
- Task ID: 20261209-latex-to-omml
- Branch: agents/latex-to-omml

---

## 1. Objective

Word's equation editor is painful to use. The user wants to type correct LaTeX math into a Word document, select it,
press one ribbon button, and get a native Word equation (OMML) in its place.
The saved document must be a plain .docx that anyone can open and edit in stock Word **without this add-in**:
the add-in leaves no trace in the file (no custom XML, content controls, document variables, or stored LaTeX).
Success = the LaTeX subset in 3.4 converts to equations that look and edit like ones built by hand in Word.

## 2. Requirements

- R1: A ribbon button converts the LaTeX in the current selection into one native Word equation that replaces the selection.
- R2: The result contains only standard WordprocessingML/OMML (plus standard `SEQ` fields for equation numbers, see 3.5).
  Nothing that refers to this add-in is written to the document.
- R3: Every construct listed in 3.4 converts to the OMML structure given there.
- R4: Inline vs display is decided by the rules in 3.3.
- R5: Equation numbering follows 3.5 (`\tag`, unstarred numbered environments, `\notag`/`\nonumber`).
- R6: Invalid or unsupported input never changes the document; the user sees a Japanese message naming the problem
  and the place where it occurred.
- R7: A successful conversion is undone by a single Undo (Ctrl+Z).
- R8: `\text{...}` keeps its content verbatim as normal (non-math) text, including Japanese.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

New library `CorrectEqn.Core` (no Office dependency). All types in namespace `CorrectEqn.Core`.

```csharp
public enum MathMode { Inline, Display }

// The math body to convert and how it should be laid out.
public sealed class LatexInput(string body, MathMode mode)
{
    public string Body { get; }      // LaTeX without the outer delimiters
    public MathMode Mode { get; }
}

public static class LatexInputReader
{
    // Applies the selection rules in 3.3. selectedText uses '\n' for paragraph marks/line breaks.
    // coversWholeParagraphs: true if the selection starts at the start of its first paragraph and ends at the end of
    // its last paragraph's text (paragraph mark excluded), ignoring leading/trailing whitespace.
    public static LatexInput Read(string selectedText, bool coversWholeParagraphs);
}

public static class OmmlConverter
{
    // Converts input into one w:p element (namespaces: w = wordprocessingml/2006/main, m = officeDocument/2006/math).
    // Inline: <w:p> containing exactly one <m:oMath>. Display: <w:p> containing exactly one <m:oMathPara>.
    public static XElement Convert(LatexInput input);
}

public static class FlatOpcPackage
{
    // Wraps one w:p from OmmlConverter in a minimal Flat OPC package (pkg:package with only the
    // _rels/.rels and word/document.xml parts) suitable for Word's Range.InsertXML.
    public static string Create(XElement paragraph);
}

public enum LatexErrorKind
{
    Empty,                       // nothing left after removing delimiters and whitespace
    UnsupportedCommand,          // \foo not in 3.4 (Detail = "\foo")
    UnsupportedEnvironment,      // \begin{foo} not in 3.4 (Detail = "foo")
    UnbalancedGroup,             // missing/extra brace, \begin/\end missing or mismatched, \left/\right unpaired
    MissingArgument,             // a command lacks a required argument, e.g. "\frac{a}" (Detail = command)
    InvalidDelimiter,            // token after \left, \right, \middle, \big... is not a delimiter in 3.4
    DoubleScript,                // "x^a^b" or "x_a_b"
    MisplacedToken,              // & or \\ where not allowed, '$' inside the body, \tag/\notag where not allowed,
                                 // display-only environment in Inline mode, more than one \tag on a line
    DisplayRequiresWholeParagraph // display math (3.3) but coversWholeParagraphs is false
}

public sealed class LatexConversionException : Exception
{
    public LatexErrorKind Kind { get; }
    public int Position { get; }     // 0-based index in the string being processed (selectedText for Read, Body for Convert)
    public string? Detail { get; }   // offending command/environment name, otherwise null
}
```

### 3.2 Behavioral contract

- Exceptions: every invalid/unsupported input → `LatexConversionException` with the Kind listed above.
  `null` arguments → `ArgumentNullException`. `Convert` with a `Display`-only construct in `Inline` mode → `MisplacedToken`.
  No other exception types escape for any string input.
- Null / empty: empty or whitespace-only input → `LatexConversionException(Empty)`.
- Thread safety: all members are stateless and thread-safe.
- Ownership / lifetime: no resources held. Returned `XElement`s are new objects owned by the caller.
- Async: none.
- Add-in behavior on the "LaTeX → 数式" button:
  1. Read `Selection.Range`. If the selection is empty (collapsed), or contains anything but text
     (equations, fields, tables, inline/floating shapes), show an error and stop.
  2. Text: paragraph marks (`\r`) and manual line breaks (`\v`) become `\n`; tabs become spaces.
  3. `LatexInputReader.Read` → `OmmlConverter.Convert` → `FlatOpcPackage.Create` → `Range.InsertXML` replacing the selection.
     Before inserting, remember the style and `ParagraphFormat` (a `Duplicate`) of the selection's first paragraph and the
     document's paragraph count. `InsertXML` of a `w:p` into the middle of a paragraph splits it (verified in Word):
     if the paragraph count grew, delete the paragraph mark that ends the paragraph containing the original selection
     start (`Document.Range(start, start).Paragraphs(1).Range.End - 1`). Then re-apply the remembered style and
     paragraph format to that paragraph (the inserted `w:p` otherwise resets it to Normal; verified).
  4. All document changes of one conversion are wrapped in one `UndoRecord` custom record named "LaTeX → 数式".
  5. After a conversion that inserted at least one `SEQ Equation` field, all `SEQ Equation` fields in the main document
     story are updated so the numbers are sequential.
  6. On `LatexConversionException`: show a `MessageBox` (title "CorrectEqn", icon Error) with the Japanese message for
     the Kind (table below), `Detail` if any, and up to 20 characters before and after `Position` with a `⟨ここ⟩`
     marker. The document and selection are unchanged.
  7. Any other exception: show "変換中に予期しないエラーが発生しました。" plus the exception message; the document must be
     left unchanged (undo the custom record if anything was modified).

  | Kind | Message |
  |---|---|
  | Empty | 変換する LaTeX が選択されていません。 |
  | UnsupportedCommand | 対応していないコマンドです: {Detail} |
  | UnsupportedEnvironment | 対応していない環境です: {Detail} |
  | UnbalancedGroup | 括弧（{ } / \begin…\end / \left…\right）の対応が取れていません。 |
  | MissingArgument | 引数が不足しています: {Detail} |
  | InvalidDelimiter | 区切り記号として使えない文字です。 |
  | DoubleScript | 上付き・下付きが二重になっています。{} で囲んでください。 |
  | MisplacedToken | この位置には書けない記号・コマンドです。 |
  | DisplayRequiresWholeParagraph | 別行立て数式は段落全体を選択してから変換してください。 |
  | (selection not plain text / empty selection) | 文字列のみを選択してください。 |

### 3.3 Selection rules (`LatexInputReader.Read`)

1. Trim leading/trailing whitespace (including `\n`).
2. If the text is enclosed in one delimiter pair, remove it and set the mode:
   `$...$` and `\(...\)` → Inline; `$$...$$` and `\[...\]` → Display.
3. Without delimiters: if the trimmed text starts with `\begin{X}` where X is a display environment
   (`equation`, `equation*`, `align`, `align*`, `gather`, `gather*`) and ends with the matching `\end{X}` → Display
   (the environment stays in Body). Otherwise Display if `coversWholeParagraphs`, else Inline.
4. If the result is Display and `coversWholeParagraphs` is false → `DisplayRequiresWholeParagraph`.
   (A display equation always occupies its own paragraph; the add-in does not split paragraphs.)
5. Inline mode with a display environment inside → `MisplacedToken` (raised by `Convert`).
6. Only one equation per selection: e.g. `$a$ and $b$` is not split; the inner `$` makes `Convert` raise `MisplacedToken`.

### 3.4 Supported LaTeX and OMML mapping

General: `%` starts a comment up to `\n`. Whitespace between tokens is ignored in math mode. Any command or environment
not listed here → `UnsupportedCommand` / `UnsupportedEnvironment`. Characters map to the Unicode characters that
`unicode-math` assigns to the same commands. Plain non-ASCII characters (e.g. `α`, `→`, Japanese) are passed through as-is.

| LaTeX | OMML |
|---|---|
| letters, digits, `+ = < > ( ) [ ] , . ; : ! /`, the vertical bar (U+007C), `'` | `m:r` runs (`-` → U+2212, `*` → U+2217, `'` → U+2032, `''` → U+2033). Consecutive digits (with `.`) form one run. |
| Greek `\alpha`…`\omega`, `\varepsilon \vartheta \varpi \varrho \varsigma \varphi`, `\Gamma \Delta \Theta \Lambda \Xi \Pi \Sigma \Upsilon \Phi \Psi \Omega` | `m:r` with the Greek letter (upper-case upright via `m:sty p`) |
| Operators/relations/arrows/misc: `\pm \mp \times \div \cdot \ast \circ \bullet \oplus \ominus \otimes \cap \cup \wedge \land \vee \lor \neg \lnot \setminus \leq \le \geq \ge \neq \ne \approx \equiv \sim \simeq \cong \propto \ll \gg \subset \subseteq \supset \supseteq \in \notin \ni \perp \parallel \mid \to \rightarrow \leftarrow \gets \Rightarrow \Leftarrow \Leftrightarrow \leftrightarrow \longrightarrow \longleftarrow \Longrightarrow \Longleftrightarrow \mapsto \implies \iff \uparrow \downarrow \infty \partial \nabla \forall \exists \emptyset \varnothing \hbar \ell \Re \Im \aleph \angle \prime \dots \ldots \cdots \vdots \ddots \langle \rangle \lfloor \rfloor \lceil \rceil \lvert \rvert \lVert \rVert \vert \Vert \{ \} \# \% \& \_ \$`, and backslash + vertical bar (= `\Vert`) | `m:r` with the character |
| Spacing `\, \: \; \! \quad \qquad \ ~` | `m:r` with U+2009, U+205F, U+2004, (nothing), U+2003, U+2003 U+2003, U+0020, U+00A0 |
| `\frac{a}{b}`, `\dfrac`, `\tfrac` | `m:f` (m:num, m:den) |
| `\binom{n}{k}` | `m:d` (parentheses) containing `m:f` with `m:fPr/m:type m:val="noBar"` |
| `\sqrt{x}`, `\sqrt[n]{x}` | `m:rad` (`m:degHide` when no degree) |
| `x^a`, `x_a`, `x_a^b` / `x^b_a` | `m:sSup`, `m:sSub`, `m:sSubSup`; a missing base (`^2` at start, `{}^2`) gives an empty `m:e` |
| `\sum \prod \coprod \int \iint \iiint \oint \bigcup \bigcap \bigoplus \bigotimes`, with optional `_`/`^`, `\limits`, `\nolimits` | `m:nary` with `m:chr`; limits in `m:sub`/`m:sup` (`m:subHide`/`m:supHide` when absent); the operand is the next atom/group up to the next binary relation or `+`/`−` at the same level, empty if none; `\limits` → `m:limLoc undOvr`, `\nolimits` → `subSup`; default: `\int`-family `subSup`, others `undOvr` |
| `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \log \ln \lg \exp \det \dim \ker \deg \gcd \arg \hom`, `\operatorname{name}` | `m:func` (m:fName upright, m:e = next atom/group); scripts on the name go on the name |
| `\lim \max \min \sup \inf \liminf \limsup \Pr` | `m:func` whose m:fName is `m:limLow` when there is a `_` subscript, else the plain upright name |
| `\left X … \middle Y … \right Z` | `m:d` with `m:begChr`/`m:endChr` (`.` → empty char); `\middle` → `m:sepChr` and splits `m:e` |
| `\big \Big \bigg \Bigg` and their `l`/`r`/`m` variants + delimiter | the delimiter as a plain `m:r` (size ignored) |
| Delimiters allowed after `\left` etc. | `( ) [ ] \{ \} \langle \rangle \lfloor \rfloor \lceil \rceil \lvert \rvert \lVert \rVert \vert \Vert / .`, the vertical bar, and backslash + vertical bar |
| `\hat \widehat \bar \tilde \widetilde \vec \dot \ddot \acute \grave \breve \check` | `m:acc` with the combining character (U+0302, U+0302, U+0305, U+0303, U+0303, U+20D7, U+0307, U+0308, U+0301, U+0300, U+0306, U+030C) |
| `\overline{x}`, `\underline{x}` | `m:bar` (`m:pos top` / `bot`) |
| `\overbrace{x}^{t}`, `\underbrace{x}_{t}` | `m:groupChr` (U+23DE top / U+23DF bottom) wrapped in `m:limUpp` / `m:limLow` when a label is given |
| `\overset{a}{b}`, `\stackrel{a}{b}`, `\underset{a}{b}` | `m:limUpp` / `m:limLow` |
| `\mathrm \mathit \mathbf \mathsf \mathtt \mathbb \mathcal \mathfrak \boldsymbol` | runs inside get `m:rPr` with `m:sty` (p / i / b / bi) and/or `m:scr` (sans-serif, monospace, double-struck, script, fraktur) |
| `\text{…} \textrm{…} \mbox{…}` | one `m:r` with `m:rPr/m:nor` containing the verbatim text (spaces kept; `xml:space="preserve"`) |
| `\displaystyle \textstyle \label{…}` | accepted and ignored |
| `matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix` | `m:m` (one `m:mr` per row, one `m:e` per cell), wrapped in `m:d` with ( ) / [ ] / { } / U+007C U+007C / U+2016 U+2016 for the p/b/B/v/V variants |
| `cases` | `m:d` with begChr `{`, empty endChr, containing one `m:m`: one `m:mr` per row, one `m:e` per `&`-separated cell (rows with fewer cells are padded with empty `m:e` so every row has the same count); `m:mPr` contains `m:mcs/m:mc/m:mcPr` with `m:count` = that cell count and `m:mcJc m:val="left"`. No `m:eqArr`, no literal `&` runs (amended 2026-12-09, second amendment) |
| `aligned`, `gathered`, `split` (usable in any mode) | `m:eqArr`, one `m:e` per `\\` row |
| `equation`, `equation*` (Display only) | the body as one equation |
| `align`, `align*`, `gather`, `gather*` (Display only) | `m:eqArr`, one `m:e` per row |
| `&` in rows of `align`, `align*`, `aligned`, `split` | a run whose text is the literal `&` (`<m:r><m:t>&amp;</m:t></m:r>`), kept in place; `m:aln` is never emitted. Word itself stores eqArr alignment this way and hides the `&`; successive `&`s alternate between alignment points and column gaps as in LaTeX `align` (amended 2026-12-09, see below) |
| `\\` | row separator inside environments above; elsewhere → `MisplacedToken`. A trailing `\\` before `\end` adds no empty row. |
| `\tag{…} \tag*{…} \notag \nonumber` | see 3.5 |

> Amendment 2026-12-09 (approved by the human, category 5): the original spec mapped `&` to `m:rPr/m:aln`.
> Word ignores `m:aln` for eqArr alignment (verified by rendering both forms in Word: `m:aln` rows stay centered,
> literal `&` runs align). The `&` row above and A27 were changed accordingly.
>
> Second amendment 2026-12-09 (approved by the human, category 5): `cases` was `m:d` + `m:eqArr`; it now uses
> `m:d` + `m:m` like the matrix environments (the `cases` row above and A26 were changed accordingly).
> Reason (corrected after checking on a healthy Word): Word's own cases template is `m:d` + `m:eqArr` with `&`, and it
> renders, but the gap between the value and the condition column is cramped; the `m:m` form gives a natural column
> gap and the brace grows to the full height. The layout breakage first reported was caused by a malfunctioning Word
> on the development machine, which also rewrites every inserted delimiter to `m:grow m:val="0"` (non-stretching).
> Omitting `m:grow` is correct: a healthy Word stretches the delimiter (verified for omitted, "1", "on", and empty).

### 3.5 Equation numbering

- Only in Display mode; in Inline mode `\tag`, `\notag`, `\nonumber` → `MisplacedToken`.
- Numbered lines: every row of unstarred `equation`/`align`/`gather` unless it has `\notag`/`\nonumber`;
  any row (of any display equation) that has `\tag{…}`.
- Number text: `\tag{X}` → `(X)`; `\tag*{X}` → `X`; automatic → `(` + a `SEQ Equation \* ARABIC` field + `)`.
- Field form: a complex field written as math runs, in this order:
  `<m:r><w:fldChar w:fldCharType="begin"/></m:r>`, `<m:r><w:instrText xml:space="preserve"> SEQ Equation \* ARABIC </w:instrText></m:r>`,
  `<m:r><w:fldChar w:fldCharType="separate"/></m:r>`, `<m:r><m:t>1</m:t></m:r>` (placeholder result), `<m:r><w:fldChar w:fldCharType="end"/></m:r>`.
- Placement: Word's own equation-number layout: inside `m:eqArr`, each numbered row's `m:e` ends with a run `#`
  followed by the number runs, so Word right-aligns the number like an equation numbered by hand in Word.
  Display equations always use `m:eqArr` when any row is numbered (a single-row equation becomes a one-row `m:eqArr`).
- An `m:eqArr` that contains at least one numbered row starts with `<m:eqArrPr><m:maxDist m:val="1"/></m:eqArrPr>`
  (as Word writes for its own numbered equations); without it a healthy Word places the number right after the content
  instead of at the right margin. An `m:eqArr` without numbered rows (`align*`, `aligned`, `gather*`, `split`, ...) gets
  no `m:eqArrPr` (third amendment 2026-12-09, approved by the human, category 5).
- Verified on 2026-12-09 in a reinstalled (healthy) Word (invisible COM automation): with `m:maxDist` the numbers render
  at the right margin for `\tag`, `equation`, `gather` and `align` with `&` alignment, the fields survive save/reopen,
  and updating fields renumbers them in document order. (The first verification ran on a malfunctioning Word and wrongly
  showed right-aligned numbers without `m:maxDist`.)

### 3.6 Structure

- Projects (all in `CorrectEqn.slnx`):
  - `CorrectEqn.Core/CorrectEqn.Core.csproj` — new, SDK-style, `net472`, `<Nullable>enable</Nullable>`. Parser, OMML generator, Flat OPC.
  - `CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj` — new, SDK-style, `net472`, xUnit.
  - `CorrectEqn/CorrectEqn.csproj` — existing VSTO add-in; gains a ProjectReference to Core, the ribbon, and the button handler.
- Ribbon: Ribbon XML (`IRibbonExtensibility` returned from `ThisAddIn.CreateRibbonExtensibilityObject`).
  Group "LaTeX" on the Insert tab (`idMso="TabInsert"`), placed after the Symbols group, one large button
  labelled "LaTeX → 数式" with a built-in `imageMso` icon and screentip "選択した LaTeX を Word の数式に変換します".
- Dependencies: Core depends on nothing beyond the BCL (`System.Xml.Linq`). Add-in → Core. Tests → Core.

## 4. Constraints

- Compatibility: add-in stays .NET Framework 4.7.2 / VSTO 4.0 / Word 2013+ (desktop, 32- and 64-bit).
- Dependencies: Core: none. Tests: `xunit` 2.9.x, `xunit.runner.visualstudio`, `Microsoft.NET.Test.Sdk` only.
  No LaTeX/MathML libraries, no pandoc, no use of Office's MML2OMML.XSL, no Word built-in LaTeX build-up.
- Do not modify: `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*` (generated), signing settings in the csproj.
- Conventions: follow `.editorconfig`; code and comments in English; Japanese only in user-facing strings
  (messages, ribbon labels), kept in the add-in (not in Core).
- Design rules: Core must not reference Office/VSTO assemblies; all LaTeX knowledge lives in Core and the add-in only
  does selection handling, insertion, undo, field update, and messages. The add-in writes nothing to the document
  except the inserted paragraph content (R2).

## 5. Non-goals

- Converting a whole document (`$…$` scanning), a LaTeX input pane, previews, keyboard shortcuts.
- Word equation → LaTeX (reverse conversion). Storing the original LaTeX anywhere.
- `\newcommand`/`\def` macros, `array`, `multline`, `eqnarray`, `\eqref`/`\ref`, `\color`, `\boxed`, `\cancel`, `\xrightarrow`,
  `smallmatrix`, siunitx, chemistry packages, size distinctions (`\dfrac` vs `\tfrac`, `\big` sizes).
- Changing fonts, paragraph styles, or any content outside the selection (except updating `SEQ Equation` field results).
- Installer/ClickOnce publishing, signing setup, refactoring the VSTO template beyond what is needed.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of internal types and methods; parser design (tokenizer/recursive descent etc.).
- Choice of algorithms and data structures.
- The `imageMso` icon for the button.
- How the "contains anything but text" check (3.2 step 1) is implemented, as long as it detects each listed case.

## 7. Acceptance criteria

> Tests use XPath/LINQ structural assertions on the returned XML (element names, nesting, `m:val`, text),
> not whole-string comparison. "Text of X" = concatenated `m:t` under X.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Read("$x+1$", false)` | Body `x+1`, Inline | R4 | Automated |
| A2 | `Read("\\[ E=mc^2 \\]", true)`; `Read("$$a$$", true)`; `Read("\\(a\\)", false)` | Display / Display / Inline, delimiters stripped | R4 | Automated |
| A3 | `Read("a+b", true)` / `Read("a+b", false)` | Display / Inline | R4 | Automated |
| A4 | `Read("\\begin{align}a&=b\\end{align}", true)` | Display, Body keeps the environment | R4 | Automated |
| A5 | `Read("$$a$$", false)`; `Read("\\begin{align}a\\end{align}", false)` | `DisplayRequiresWholeParagraph` | R4 | Automated |
| A6 | `Read("  ", true)`, `Read("$ $", true)` | `Empty` | 3.2 | Automated |
| A7 | Inline `x` | `w:p/m:oMath` exists, no `m:oMathPara`; Display `x` → `w:p/m:oMathPara/m:oMath` | R1 | Automated |
| A8 | `\frac{a}{b+c}` | one `m:f`; text of `m:num` = `a`, of `m:den` = `b+c` | R3 | Automated |
| A9 | `\frac12` | `m:num` `1`, `m:den` `2` (single-token arguments) | R3 | Automated |
| A10 | `\sqrt{x}`; `\sqrt[3]{x}` | `m:rad` with `m:degHide val=1`; `m:rad` with `m:deg` text `3` | R3 | Automated |
| A11 | `x^2`, `x_i`, `x_i^2`, `x^2_i`, `{}^{14}C` | sSup / sSub / sSubSup / sSubSup (sub `i`, sup `2`) / sSup with empty `m:e` followed by `C` | R3 | Automated |
| A12 | `x^{a^b}` | sSup whose `m:sup` contains an sSup | R3 | Automated |
| A13 | `\sum_{i=1}^{n} a_i` | `m:nary` chr ∑, limLoc undOvr, sub `i=1`, sup `n`, `m:e` contains the sSub `a_i` | R3 | Automated |
| A14 | `\int_0^1 f(x)\,dx`; `\int f` | nary chr ∫ limLoc subSup; second has subHide and supHide | R3 | Automated |
| A15 | `\sum\nolimits_i x`; `\int\limits_0^1 x` | limLoc subSup; limLoc undOvr | R3 | Automated |
| A16 | `\sin x`, `\operatorname{tr} A` | `m:func`, fName text `sin` / `tr` (upright: `m:sty p` or Word default for func names), `m:e` text `x` / `A` | R3 | Automated |
| A17 | `\lim_{x\to 0} f(x)` | `m:func` whose fName is `m:limLow` with `m:e` `lim`, `m:lim` `x→0` | R3 | Automated |
| A18 | `\left( \frac{a}{b} \right)`; `\left. x \right\vert`; `\left\langle a \middle\vert b \right\rangle` | `m:d` begChr `(` endChr `)`; begChr empty, endChr U+007C; begChr ⟨, sepChr U+007C, endChr ⟩, with two `m:e` | R3 | Automated |
| A19 | `\alpha+\Omega`, `a\leq b`, `x\to\infty`, `a\neq b`, `3-2` | texts `α+Ω`, `a≤b`, `x→∞`, `a≠b`, `3−2` (U+2212) | R3 | Automated |
| A20 | `\hat{x}`, `\vec{v}`, `\bar{x}`, `\dot{x}` | `m:acc` with chr U+0302 / U+20D7 / U+0305 / U+0307 | R3 | Automated |
| A21 | `\overline{AB}`; `\underbrace{a+b}_{n}`; `\overset{!}{=}` | `m:bar` pos top; `m:limLow` containing `m:groupChr` (U+23DF) with lim text `n`; `m:limUpp` | R3 | Automated |
| A22 | `\mathbb{R}`, `\mathcal{L}`, `\mathbf{v}`, `\mathrm{d}x` | scr double-struck; scr script; sty b; `d` has sty p and `x` has no sty p | R3 | Automated |
| A23 | `\text{速度 } v` | an `m:r` with `m:rPr/m:nor` and text `速度 ` (trailing space kept, `xml:space="preserve"`) followed by `v` | R8 | Automated |
| A24 | `\begin{pmatrix}1&2\\3&4\end{pmatrix}` | `m:d` ( ) containing `m:m` with 2 `m:mr` × 2 `m:e`, texts 1,2,3,4 in order | R3 | Automated |
| A25 | `bmatrix`, `vmatrix`, `Vmatrix`, `matrix` | delimiters `[ ]`, U+007C U+007C, U+2016 U+2016; `matrix` has no `m:d` | R3 | Automated |
| A26 | `f(x)=\begin{cases}1 & x>0\\0 & \text{otherwise}\end{cases}` | `m:d` begChr `{` empty endChr, containing one `m:m` with 2 `m:mr`; cell texts `[1, x>0]` and `[0, otherwise]`; `m:mcPr` has `m:count` 2 and `m:mcJc` left; no `m:eqArr`, no `m:t` equal to `&`, no `m:aln`. Also `\begin{cases}a\\b&c\end{cases}` → both rows have 2 `m:e` (first row padded with an empty one) | R3 | Automated |
| A27 | Display `\begin{align*}a&=b+c\\&=d\end{align*}` | one `m:eqArr` with 2 `m:e`; row texts are `a&=b+c` and `&=d` (each row has exactly one `m:t` equal to `&`); no `m:aln` anywhere in the output | R3 | Automated |
| A28 | Display `\begin{gather*}a\\b\\\end{gather*}` | `m:eqArr` with 2 `m:e` (trailing `\\` ignored) | R3 | Automated |
| A29 | Inline `\begin{aligned}a&=b\end{aligned}` | allowed: `w:p/m:oMath` containing `m:eqArr` | R3 | Automated |
| A30 | Display `E=mc^2 \tag{1.2}` | row ends with `#` and text `(1.2)`; no `w:fldSimple`/`w:instrText` | R5 | Automated |
| A31 | Display `\begin{equation}a\end{equation}` | one-row `m:eqArr`; after `#`: `(`, then the five field runs of 3.5 in order (fldChar begin, instrText containing `SEQ Equation`, separate, result, end), then `)` | R5 | Automated |
| A32 | Display `\begin{align}a\\b\notag\\c\tag*{★}\end{align}` | row 1: SEQ field; row 2: no `#`; row 3: `#` + text `★` without parentheses or field | R5 | Automated |
| A33 | Display `\begin{equation*}a\end{equation*}` and `\[a\]` | no `#`, no field | R5 | Automated |
| A33b | Display `E=mc^2 \tag{1}`, `\begin{equation}a\end{equation}`, `\begin{align}a&=b\\&=c\notag\end{align}`; and `\begin{align*}a&=b\end{align*}`, inline `\begin{aligned}a&=b\end{aligned}`, `\begin{gather*}a\\b\end{gather*}` | the first three: the `m:eqArr` has `m:eqArrPr/m:maxDist` with `m:val="1"` as its first child; the last three: no `m:eqArrPr` | R5 | Automated |
| A34 | Inline `a \tag{1}`; Inline `\begin{align}a\end{align}` | `MisplacedToken` | 3.5 / 3.3 | Automated |
| A35 | `\foo{x}` | `UnsupportedCommand`, Detail `\foo`, Position 0 | R6 | Automated |
| A36 | `\begin{array}{cc}a\end{array}` | `UnsupportedEnvironment`, Detail `array` | R6 | Automated |
| A37 | `\frac{a`, `a}`, `\begin{pmatrix}a\end{bmatrix}`, `\left( a` | `UnbalancedGroup` | R6 | Automated |
| A38 | `\frac{a}` (end of input), `\sqrt` | `MissingArgument`, Detail `\frac` / `\sqrt` | R6 | Automated |
| A39 | `\left x a \right)` | `InvalidDelimiter` | R6 | Automated |
| A40 | `x^a^b`, `x_a_b` | `DoubleScript`, Position of the second `^`/`_` | R6 | Automated |
| A41 | `a & b`, `a \\ b` (outside environments), `a$b` | `MisplacedToken` | R6 | Automated |
| A42 | `a % comment\n + b` | text `a+b` | 3.4 | Automated |
| A43 | Purity: for A8, A24, A27, A31, the `FlatOpcPackage.Create` output | parses as XML; contains exactly the parts `/_rels/.rels` and `/word/document.xml`; contains no `customXml`, `w:sdt`, `w:docVar`, `w:bookmarkStart`, or the string `CorrectEqn` | R2 | Automated |
| A44 | `null` to each public method | `ArgumentNullException` | 3.2 | Automated |
| A45 | Word: in a Heading 1 paragraph, type `$\frac{a}{b}$` inside a sentence, select it, press "LaTeX → 数式" | inline equation a/b in the same paragraph (not split), paragraph still Heading 1; Ctrl+Z once restores the LaTeX text | R1 R7 | Manual: steps as described |
| A46 | Word: a paragraph containing `\begin{align}…\end{align}` with 3 rows (one `\notag`), select the paragraph, convert; insert another numbered equation above it | rows aligned at `&`, numbers right-aligned; after the second conversion numbers are (1),(2),(3) in document order | R5 | Manual |
| A47 | Word: select `\frac{a}{` and convert | error dialog with the UnbalancedGroup message and context; document unchanged | R6 | Manual |
| A48 | Save the document from A45/A46, disable the add-in (File > Options > Add-ins > COM Add-ins, uncheck CorrectEqn), reopen | equations display and are editable with Word's equation tools; no warnings; Developer > XML Mapping / Document Inspector show no custom data | R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Prerequisite (once, by the human): the VSTO project needs a ClickOnce signing certificate to build
(Visual Studio: project Properties > Signing > Create Test Certificate). The `.pfx` is not committed.

UI tests: none in this task (Word behavior is covered by the Manual criteria A45–A48).

## 9. Open questions

- None. (Q1 "SEQ fields inside Word's `#` equation-number layout" was resolved by the human choosing option A and
  verified in Word on 2026-12-09; see 3.5.)
