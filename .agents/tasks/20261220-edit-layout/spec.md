# Lay out the LaTeX written back from an equation

- Status: Approved
- Task ID: 20261220-edit-layout
- Branch: agents/edit-layout

---

## 1. Objective

`OmmlLatexWriter.Write` (tasks 20261220-edit-equation and 20261220-edit-numbered) returns one line, e.g.
`\begin{align}a&=b\label{eq:a}\\c&=d\notag\end{align}`. The editor shows this text when it opens on an equation.
Lay environments out one row per line, indented as the editor's own indentation keys do (task
20261220-editor-indent: two spaces, `\end{…}` on its own line), and put spaces around `&`:

```
\begin{align}
  a &= b\label{eq:a}\\
  c &= d\notag
\end{align}
```

## 2. Requirements

- R1: `Write` lays out environments over several lines with indentation (3.1).
- R2: `Write` puts spaces around `&` (3.2).
- R3: Nothing else in the written text changes, and the round-trip contract holds for the laid-out text (3.3).
- R4: The READMEs mention the layout (3.4).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Lines and indentation

- An environment is **multi-line** when it is the top-level environment of a display equation (`equation`, `align`,
  `gather`, `align*`, `gather*`, as 20261220-edit-numbered 3.2 chooses them), or when it has two or more rows
  (any environment `Write` produces: `aligned`, `matrix` / `pmatrix` / `bmatrix` / `Bmatrix` / `vmatrix` /
  `Vmatrix`, `smallmatrix`, `cases`, `array`). Other environments stay on one line as today, with 3.2 applied
  (`\begin{pmatrix}a & b\end{pmatrix}`).
- A multi-line environment is written as:
  - `\begin{name}` and its options (`[t]`, `{@{}lr@{}}`) at the end of the line where it starts;
  - each row on its own line, indented two spaces more than that line's indentation (the line's leading spaces,
    not the column of `\begin`); every row but the last ends with `\\`;
  - `\end{name}` on its own line, at that line's indentation, followed on the same line by whatever follows the
    environment (`\end{pmatrix}+y`, `\end{aligned}\label{eq:s}`).
- A row that holds a multi-line environment continues over several lines by the same rule, so nested environments
  are indented one more level (example 3 in 3.5).
- Line breaks are `\r\n`, as `EditorIndent` uses. No line ends with spaces. The text neither starts nor ends with a
  line break.
- The protections `Write` already applies at row starts (`{}` before a row starting with `[` or `*`, `{}` for a final
  empty row, the `{}` before an initial `[` of `aligned`) stay, after the indentation (`  {}[x]`).

### 3.2 Spaces around `&`

For every `&` that `Write` writes as a column separator or alignment point (not `\&`):

- one space before it, unless it is the first character of its row (after the indentation);
- after it: when the tokens that directly follow it are relation tokens (a run of tokens whose
  `LatexSymbols.ClassOf` is `MathClass.Rel`, written as characters or commands: `=`, `:=`, `\leq`), they stay
  attached to the `&` and one space follows the run (`a &= b`, `a &:= b`, `&\leq d`); otherwise one space follows the
  `&` (`1 & x>0`, `b & c`). No space is added when nothing follows in the row (an empty last cell).

### 3.3 Unchanged

Everything else in the text is as today: no spaces are added around other operators or commands, inline text with no
environment is unchanged (`\sin^{2}x+\cos^{2}x=1`, `x\tag{A}\label{eq:x}`). The round-trip contract (`Write`'s text
converts to the same normalized OMML) applies to the laid-out text, and `Write` still checks it before returning.
The editor shows the text as is (caret at its end); the close confirmation compares with it as today.

(Checked with the current converter: the laid-out forms of these inputs convert to the same OMML as the one-line
forms: `align` with `&=`, `&\leq`, `\label`, `\notag`; `x=` + `pmatrix` + `+y` inline; `aligned` in `equation` with a
label; `cases` with `\text`; `align*` with `&:=`; `gather*` with a `{}[x]` row; `matrix` of numbers; `align*` with
`a\, & -b` and two column pairs; `pmatrix` inside an `align` row; one-row `equation`; `align*` with a row starting
with `&=`; `array` with `{@{}lr@{}}`; `smallmatrix` in a subscript.)

### 3.4 README

`README.md`, in the LaTeX Editor paragraph, after "…opens with that equation written as LaTeX, and **Ctrl+Enter**
(**Replace**) replaces it." insert:

> Environments are written one row per line, indented by two spaces.

`README.ja.md`, after 「…**Ctrl+Enter**（**置き換え**）で置き換えます。」 insert:

> 環境は 1 行に 1 行ずつ、空白 2 つで字下げして書き出します。

### 3.5 Exact examples

`Write` output (line breaks shown as new lines; each is a C# string with `\r\n` in the tests):

1. `\begin{align}a&=b\label{eq:a}\\c&=d\nonumber\end{align}` (Display) →
   ```
   \begin{align}
     a &= b\label{eq:a}\\
     c &= d\notag
   \end{align}
   ```
2. `x=\begin{pmatrix}a&b\\c&d\end{pmatrix}+y` (Inline) →
   ```
   x=\begin{pmatrix}
     a & b\\
     c & d
   \end{pmatrix}+y
   ```
3. `\begin{equation}\begin{split}a&=b\\c&=d\end{split}\label{eq:s}\end{equation}` (Display) →
   ```
   \begin{equation}
     \begin{aligned}
       a &= b\\
       c &= d
     \end{aligned}\label{eq:s}
   \end{equation}
   ```
4. `\begin{cases}1 & x>0\\0&\text{otherwise}\end{cases}` (Inline) →
   ```
   \begin{cases}
     1 & x>0\\
     0 & \text{otherwise}
   \end{cases}
   ```
5. `\begin{equation}a=b\end{equation}` (Display) →
   ```
   \begin{equation}
     a=b
   \end{equation}
   ```
6. `\begin{align*}a&=b&c&=d\\&\le e\end{align*}` (Display) →
   ```
   \begin{align*}
     a &= b & c &= d\\
     &\leq e
   \end{align*}
   ```
7. `\begin{pmatrix}a&b\end{pmatrix}` (Inline) → `\begin{pmatrix}a & b\end{pmatrix}`
8. `\begin{gather*}a\\{}[x]\end{gather*}` (Display) →
   ```
   \begin{gather*}
     a\\
     {}[x]
   \end{gather*}
   ```

## 4. Constraints

- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Core` must not reference Office or VSTO assemblies; Core depends
  only on the BCL; tests use xUnit only. Code and comments in English.
- Reuse `LatexSymbols.ClassOf` for relation tokens, and `EditorIndent`'s line break and indent unit (no new copies
  of `"\r\n"` or the two spaces if `EditorIndent` exposes them; if it does not, add one shared internal constant).
- Do not modify: the converter's output for any input; the add-in (the editor already shows the text as given).
- Conventions: keep encodings and line endings.
- Existing tests whose expectations change: in `OmmlLatexWriterTests`, the exact expectations with environments or
  `&` — `CanonicalSpelling` rows for `pmatrix`, `cases`, `bmatrix`, `Bmatrix`, `vmatrix`, `Vmatrix`, `matrix`,
  `matrix` with `[x]`, `aligned` with `{}[x]`, `array` in `\left\{…\right.`, `matrix` in `\left(…\right)`;
  `TopLevelDisplayArrayUsesAnUnnumberedEnvironment`; every `DisplayNumbering` row with an environment;
  `WordSequenceWithLabelIgnoresTheDisplayedResult`; and `ReadmeDescribesReplacementAfterKeyboardNavigation` (3.4).
  Their new expectations follow 3.1–3.2. Round-trip-only tests and all other tests pass unchanged.

## 5. Non-goals

- Spaces around operators or relations outside `&` (`a = b`), line breaks inside long rows, breaking at `\\` of
  `\substack` or similar.
- A setting to turn the layout off; preserving the user's original layout.
- Any change to the converter, the editor or the add-in.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Whether the layout is produced while rendering or as a pass over the rendered text (it must not change the
  token-separator and grouping decisions the round-trip search makes, other than through the contract check).
- How relation tokens after `&` are recognised in the rendered text or the OMML.

## 7. Acceptance criteria

Automated (xUnit, `OmmlLatexWriterTests`):

- A1: every example of 3.5, exact output, through `RoundTrip` (converter output and its normalized form).
- A2: the changed expectations listed in section 4, updated to the 3.1–3.2 form.
- A3: for every input of the existing round-trip theories (`EveryCommand`, `WordProbe`, `SupportedAndNested`,
  `DisplayConstructs`, `DisplayNumbering`, …), the written text has no line ending with a space, does not start or end
  with a line break, and has only `\r\n` line breaks.
- A4: README sentences of 3.4 in both files (the existing README test, updated).

Manual (common start: close every Word window, start Word, open a new blank document; "convert" means select the
text given, exactly those characters, and press **挿入 → LaTeX → LaTeX → 数式**; "open the editor" means press
**挿入 → LaTeX → LaTeX エディタ**):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A5 | Type `\begin{align}a&=b\label{eq:a}\\c&=d\notag\end{align}` as the only text of the paragraph; convert `\begin{align}a&=b\label{eq:a}\\c&=d\notag\end{align}`; click on the `a` of the equation; open the editor | The editor's text has four lines: `\begin{align}`, `  a &= b\label{eq:a}\\`, `  c &= d\notag`, `\end{align}` (two spaces before `a` and `c`) | R1, R2 | Manual |
| A6 | Type `\begin{align}a&=b\label{eq:a}\\c&=d\notag\end{align}` as the only text of the paragraph; convert `\begin{align}a&=b\label{eq:a}\\c&=d\notag\end{align}`; click on the `a` of the equation; open the editor; press Ctrl+Enter | The editor closes; the paragraph holds the two-row equation `𝑎=𝑏 (1)` / `𝑐=𝑑` as before (the first row numbered `(1)`, the second without a number) | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A5–A6 by the human.

## 9. Open questions

- (none)
