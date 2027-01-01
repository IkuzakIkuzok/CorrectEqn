# No control colour on the boxes the converter adds

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-color-box-control
- Branch: agents/color-box-control

---

## 1. Objective

Issue #95: an equation converted from `\textcolor{red}{a:b}` changes when the LaTeX editor reads it back and puts it
back unedited. `\textcolor` gives the `m:box` the converter adds around `:` an `m:boxPr` with a colour `m:ctrlPr`;
the read-back `\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b` gives the box none. A box draws no
characters of its own, so nothing visible changes, but the equation's OMML does. After this task the boxes the
converter adds never carry a control colour, in any spelling, so `\textcolor` and `\color` give the same OMML for them
and an unedited replacement of such an equation keeps it.

Limitations of earlier specs this task resolves (Later notes are added only after verification):

- `20261231-writer-remaining-gaps`, §5, "Also out of scope", the item "Word's own limits on an unedited replacement
  (WORD-BEHAVIOR.md): a `\textcolor` around a structure or boxed sign reads back as a `\color` group, so the replacement
  leaves out the structure's `m:ctrlPr` colour; …": the boxed-sign part.
- `20270101-amsmath-and`, §7, W1, R102's note "`\textcolor` gives the box an `m:ctrlPr` colour that the written
  `\color[HTML]` spelling does not, as for `:` on main, so a `\textcolor` source would not be unchanged".

Not resolved here: the structure part of the first item (a fraction bar, radical sign or bracket loses its colour on
an unedited replacement), filed as issue #96.

**Later note (2027-01-02)**: The structure part was resolved in task 20270102-structure-color (issue #96).

## 2. Requirements

- R1: No `m:box` in the converter's output has an `m:boxPr` because of a colour: `\color`, `\textcolor` and their
  nesting give such a box neither `m:boxPr` nor `m:ctrlPr`. The runs inside it keep their colour.
- R2: For every input, the output is main's output with exactly those `m:boxPr` elements (each holding only an
  `m:ctrlPr` colour) removed; nothing else changes (errors and positions, approximations, the read-back text).
- R3: An equation converted from a `\textcolor` around a boxed sign or a style switch reads back and converts to the
  same OMML (the cases of C2), in the converter's form and after Word stores it (W1).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change.

### 3.2 Behavioural contract

The converter writes `m:box` only in these places (all in `CorrectEqn.Core/Parsing`):

- the signs Word spaces unlike LaTeX, `!`, `:`, `\triangle` and `\And` (`AlwaysBoxed`, in a sequence and as a bare
  argument);
- relations and signs next to a corrected relation, and the arrow of `\iff`, `\implies` or `\impliedby` there
  (`SequenceItem.Box`);
- the size boxes of `SizeBox`, each with its `m:argPr` in the box's `m:e`: those of a style scope through `StyleBox`
  (a style switch such as `\scriptstyle` or `\textstyle`, and `\dfrac`, `\tfrac`, `\cfrac`, `\dbinom`, `\tbinom`,
  `\sideset`, `smallmatrix` and the style option of `\mathrlap`), and the numerator and denominator boxes of a fraction
  in a full-size display context (`Fraction`, e.g. the inner fraction of `\frac{1}{\color{red}\frac{1}{x}}`, display);
- a literal `\&` or `\#` directly in an alignment row (`BoxLiteralRowSeparators`). This pass runs once at the end of
  the parse, after every `ApplyColor`, so these boxes never had an `m:boxPr`, on main either.

None of these draws characters of its own, so a control colour on it has no visible effect (WORD-BEHAVIOR.md, the
`m:ctrlPr` row of the colour findings: it colours "the structure's own characters"). The colour code
(`LatexParser.ApplyColor`) gives `m:box` no properties element and no `m:ctrlPr`: `box` leaves the list of structures
that get one. Everything else `ApplyColor` does stays: it still colours the runs inside a box, and every other
structure of the list (`acc`, `bar`, `borderBox`, `d`, `eqArr`, `f`, `func`, `groupChr`, `limLow`, `limUpp`, `m`,
`nary`, `phant`, `rad`, `sPre`, `sSub`, `sSubSup`, `sSup`) still gets its `m:ctrlPr`.

Before this task (main), a box got a colour `m:ctrlPr` when a colour was applied after the box was made:
`\textcolor{…}{…}` around it (`\textcolor{red}{a:b}`, `a\textcolor{red}{:}b`, `\textcolor{red}{\scriptstyle a}`), or
a structure or font command holding it in a coloured scope (`\color{red}x^{a:b}`, `\color{red}\mathbf{a:b}`).
`\color{red}a:b` gave none. After this task none of them has one (`probes/result-pairs-*.txt`).

The writer does not change: it already ignores `m:ctrlPr` (`OmmlLatexWriter` removes it before writing and before its
check). Equations converted before keep their `m:boxPr` until they are replaced; an unedited replacement of one
leaves the box's `m:ctrlPr` out (invisible), which is the case this task makes the only form.

### 3.3 Structure

- `CorrectEqn.Core/Parsing/LatexParser.Color.cs`: `ApplyColor` (the prototype is `probes/prototype.diff.txt`, one
  line).
- Tests: `CorrectEqn.Core.Tests`, a new test class `Conversion/ColorBoxTests.cs` (C1, C2) and the expectation of
  `AmsmathAndTests` that changes (section 4).
- Word check: `tools/word-checks/Test-EditorReadBack.ps1`, rows R105–R109 (W1); the synopsis says R1-R109.
- `docs/WORD-BEHAVIOR.md` (Claude): in the row "`\textcolor{…}{…}` around a structure or a boxed sign", the
  consequence says that boxed signs no longer get the `m:ctrlPr` (this task) and that structures still lose it
  (issue #96).
- No user documentation changes: nothing the user sees changes.

Sources (probes under `probes/`):

- `color-pairs.ps1` converts `\textcolor{red}{X}` and `\color{red}X` for each `X` of `cases-pairs.txt` with a copied
  Core and reports whether the OMML is identical and which elements hold an `m:ctrlPr`
  (`result-pairs-main.txt`, `result-pairs-proto.txt`).
- `roundtrip.ps1` converts each source of `cases-roundtrip.txt`, writes it back, converts the written text and compares
  the two OMML trees exactly (`result-roundtrip-main.txt`, `result-roundtrip-proto.txt`).
- `tools/compare/Compare-ConversionOutputs.ps1 -Readers`, main against the prototype: 5864 inputs, 52776 cases, 45
  differ, all from 8 inputs; `check-compare.py` reads the tool's output and finds that each differing case differs
  only by `m:boxPr` elements holding only an `m:ctrlPr` colour (54 of them), with no other difference
  (`result-compare-prototype.txt`).
- `render.tsv` and `compare-png.ps1`: the samples of V3 and the pixel comparison of their renderings.

## 4. Constraints

- **Compatibility:** no public API, setting, message or file format change other than R1. net472, C# as now.
- **Dependencies:** none added.
- **Do not modify:** anything not named in 3.3; in `LatexParser.Color.cs`, anything but the list of structures in
  `ApplyColor`. Also untouched: the writer, the add-in, the probes and results under `.agents/tasks/`, past specs.
- **Conventions:** follow `.editorconfig` and the analyzers (the build uses `-warnaserror`); code and comments in
  English; the Core targets net472 without `System.Index` (no list patterns); keep `Test-EditorReadBack.ps1` ASCII
  (Windows PowerShell 5.1 reads it as ANSI).
- **Design rules** (from DEVELOPMENT.md, "Design rules"):
  - "`CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core". The change
    is in Core.
  - "Core depends only on the BCL; tests use xUnit only." The new test class uses xUnit and nothing else.
  - "`OmmlLatexWriter` reads equations in the form `WordOpenXML` returns … Check writer changes against equations
    read back from Word, not only against the converter's OMML." The writer does not change; W1 checks the read-back
    from Word.
  - "Check OMML output by rendering it in a working Word installation, compared with what Word itself produces for
    the same construct." The OMML output changes, so V3 renders the changed inputs with main's and the
    implementation's Core and expects identical images.
- **Existing tests whose expectations change:** from the full Core suite against the prototype (6947 of 6948 passed):
  `AmsmathAndTests.ConvertsAndWithRelationSpacing(source: "\textcolor{red}{a\And b}")`: the expected `\And` box
  loses its `m:boxPr`. On main the helper `And(red: true)` builds `m:boxPr` > `m:ctrlPr` with a red `w:rPr`; after
  this task it builds no `m:boxPr`, and `red` still colours the box's three runs. All other tests pass unchanged.

## 5. Non-goals

- Issue #96: the control colour of structures that draw characters (a fraction bar, radical sign, brackets, …) on an
  unedited replacement.
- Removing an `m:boxPr` colour from equations already in documents (they change only when replaced), and any writer
  change.
- Colouring structures differently in any other way, and any refactoring of the colour code.

**Later note (2027-01-02)**: In the item "Issue #96: …", the control colour of structures that draw characters is kept on an unedited replacement since task 20270102-structure-color (issue #96).

## 6. Implementation freedom

- How the tests are grouped (theories or facts), as long as every case of section 7 is covered with its exact
  expectation.

## 7. Acceptance criteria

Expected values come from the prototype (`probes/result-pairs-proto.txt`, `probes/result-roundtrip-proto.txt`). Tests
compare XML exactly (`XNode.DeepEquals`). Strict inline conversion unless stated.

**C1 — the two spellings give the same OMML, with no `m:boxPr` (theory, `ColorBoxTests`):** for each `X` below,
`\textcolor{red}{X}` and `\color{red}X` give identical `m:oMath` elements, and no `m:box` in it has an `m:boxPr`:
`a:b`, `x:=y`, `x:-1`, `a!b`, `n!`, `a\triangle b`, `a\And b`, `\scriptstyle a`, `a\scriptstyle b`, `x^{a:b}`,
`\frac{a:b}{c}`, `\mathbf{a:b}`; and, display, `\begin{aligned}a&:b\end{aligned}`,
`\begin{aligned}a\&b&=c\end{aligned}`, `\begin{aligned}a\#b&=c\end{aligned}`. In the same outputs every run is red
(`w:color FF0000`) and the structures keep their `m:ctrlPr` (`sSup` in `x^{a:b}`, `f` in `\frac{a:b}{c}`, `eqArr` in
the three `aligned` inputs; `result-pairs-proto.txt`).

**C2 — read-back keeps the equation (theory):** each source is converted, written with `OmmlLatexWriter.Write`, and the
written text converted again; the two `m:oMath` elements are identical (`XNode.DeepEquals`, no normalization), and the
written text is:

| Source | Written |
|---|---|
| `\textcolor{red}{a:b}` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b` |
| `a\textcolor{red}{:}b` | `a{\color[HTML]{FF0000}:}b` |
| `\textcolor{red}{x:=y}` | `\color[HTML]{FF0000}x\color[HTML]{FF0000}:=\color[HTML]{FF0000}y` |
| `\textcolor{red}{n!}` | `\color[HTML]{FF0000}n\color[HTML]{FF0000}!` |
| `\textcolor{red}{a\triangle b}` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}\triangle\color[HTML]{FF0000}b` |
| `\textcolor{red}{a\And b}` | `\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b` |
| `\textcolor{red}{1:\iff y}` | `\color[HTML]{FF0000}1\color[HTML]{FF0000}:\;\Longleftrightarrow\color[HTML]{FF0000}\;y` |
| `\textcolor{red}{1:\xrightarrow{f}b}` | `\color[HTML]{FF0000}1\color[HTML]{FF0000}:\xrightarrow{\color[HTML]{FF0000}f}\color[HTML]{FF0000}b` |
| `\textcolor{red}{\scriptstyle a}` | `\scriptstyle\color[HTML]{FF0000}a` |
| `\textcolor{red}{a\scriptstyle b}` | `\color[HTML]{FF0000}a\scriptstyle\color[HTML]{FF0000}b` |
| `\textcolor{red}{\textcolor{blue}{a}:\textcolor{blue}{b}}` | `\color[HTML]{0000FF}a\color[HTML]{FF0000}\color[HTML]{FF0000}:\color[HTML]{FF0000}\color[HTML]{0000FF}b` |
| `\textcolor{red}{a\textcolor{blue}{:}b}` | `\color[HTML]{FF0000}a{\color[HTML]{0000FF}:}\color[HTML]{FF0000}b` |
| `\textcolor{red}{\mathbf{a:b}}` | `\color[HTML]{FF0000}\mathbf{a\;}\mathbf{\color[HTML]{FF0000}:}\color[HTML]{FF0000}\mathbf{\;b}` |

On main every row but the last changes on the second conversion (`result-roundtrip-main.txt`: `CHANGED`), so each of
them fails before the change. The last row (`\mathbf{a:b}`) is `unchanged` on main too; it guards the case where a
font command holds the box.

**Other checks:**

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| C1, C2 | as above | as above | R1, R3 | Automated |
| C3 | `AmsmathAndTests`, `\textcolor{red}{a\And b}` | the `\And` box has no `m:boxPr`; its three runs and the runs outside it are red | R1 | Automated |
| C4 | The full Core suite | every other existing test passes unchanged | R2 | Automated |
| V1 | Claude: `Compare-ConversionOutputs.ps1 -Readers`, main's Core (built outside the repository) against the implementation's, each copied to a scratch folder | `probes/check-compare.py` on the tool's output reports 0 other differences: every differing case differs only by `m:boxPr` elements of an `m:box` that hold only an `m:ctrlPr` colour (the script removes such elements on both sides before comparing; that the candidate has none is C1's check) | R2 | Automated (Claude) |
| V2 | Claude: `probes/color-pairs.ps1` and `probes/roundtrip.ps1` with the implementation's Core | identical to `result-pairs-proto.txt` and `result-roundtrip-proto.txt` | R1, R3 | Automated (Claude) |
| V3 | Claude, Word closed: `tools/render/Measure-EquationLayout.ps1 -Samples probes/render.tsv -Dll <Core>` once with main's Core and once with the implementation's (each copied to a scratch folder, separate `-OutDir`), then `probes/compare-png.ps1 -Baseline <main's OutDir> -Candidate <implementation's OutDir>` | every sample of `render.tsv` (C1's `\textcolor` inputs, W1's R106 and the 8 inputs that differ in V1) converts in both runs, and `compare-png.ps1` prints `same` for each and `0 differ` | R2 | Automated (Claude, Word) |
| W1 | `Test-EditorReadBack.ps1`, new rows (inline): R105 `\textcolor{red}{a:b}` → `\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b`; R106 `a\textcolor{red}{:}b` → `a{\color[HTML]{FF0000}:}b`; R107 `\textcolor{red}{a\And b}` → `\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b`; R108 `\textcolor{red}{\scriptstyle a}` → `\scriptstyle\color[HTML]{FF0000}a`; R109 `\textcolor{red}{x:=y}` → `\color[HTML]{FF0000}x\color[HTML]{FF0000}:=\color[HTML]{FF0000}y` | each row passes (read back, replaced, equation and document unchanged) | R3 | Automated (Claude, Word) |

W1's sources give, with the change, OMML identical to their `\color` spelling (C1 for R105 and R107–R109; R106
`a\textcolor{red}{:}b` gives the OMML of `a{\color{red}:}b`, checked with the prototype, not on main), and the
`\color` spellings of a coloured boxed sign already pass this check on main (R78 `{\color{blue}:}\xleftarrow{x}`, R102
`\color{red}a\And b`). No existing row has a coloured run in a size box (R108's form); the rows
with a style switch or `smallmatrix` (R85, R86) are uncoloured.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Claude then runs V1, V2 and V3 (section 7) with main's Core built outside the repository (`git archive main
CorrectEqn.Core Compatibility`) and the implementation's Core, each copied to a scratch folder before it is loaded.

Word checks (Claude, Word closed): build with `-p:EnableTestAutomation=true`, then run
`Test-TestAutomation.ps1 -Expect Present`, `Test-MessageRecorder.ps1 -Configuration Release`, every script of
DEVELOPMENT.md "Story conversion checks" (`Test-EditorReadBack.ps1` with W1 included), then rebuild the normal Release
and run `Test-TestAutomation.ps1 -Expect Absent`.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None.
