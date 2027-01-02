# Approximate multline as gather

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261217-multline-approximation
- Branch: agents/multline-approximation

---

## 1. Objective

`multline` and `multline*` are rejected in both conversion modes. Word cannot show a manual line break inside an
equation (`m:brk` is kept but not shown, docs/OMML-COVERAGE.md), so the exact layout (first line on the left, last
line on the right, the others centred) cannot be reproduced. Approximate conversion can still give the user their
equation: each line as a row of a `gather`-like equation array, all centred, with the one equation number of
`multline` on the last line (option C of the 2026-12-13 pre-check of OMML task 6).

## 2. Requirements

- R1: Strict conversion keeps rejecting `multline` and `multline*` (UnsupportedEnvironment, detail the name, position
  of `\begin`), in both modes.
- R2: In display math, approximate conversion converts `\begin{multline}L1\\…\\Ln\end{multline}` to the paragraph that
  approximate conversion gives for `\begin{gather}L1\notag\\…\\Ln-1\notag\\Ln\end{gather}`, and `multline*` to that of
  `\begin{gather*}L1\\…\\Ln\end{gather*}`, except for the number commands, which R3 moves.
- R3: The number commands and the label of every line apply to the whole environment and go to the last line: one
  automatic number for `multline` (none for `multline*`); `\notag` / `\nonumber` on any line removes it; `\tag{X}` /
  `\tag*{X}` on any line gives that number; `\label{…}` on any line labels it. A second `\tag` or `\label` in the
  environment is an error (MisplacedToken at the second), as within one line of `gather`.
- R4: The approximation list has one entry per environment name, in input order with the other entries:
  `\begin{multline}` → `\begin{gather}`, `\begin{multline*}` → `\begin{gather*}` (kind Replacement).
- R5: Inline math: approximate conversion gives MisplacedToken at `\begin` (as `gather`); strict as R1.
- R6: A selection that starts with `\begin{multline}` (or `\begin{multline*}`) and ends with the matching `\end` is a
  display equation, as for `equation`, `align` and `gather` (it then needs whole paragraphs).
- R7: The READMEs and docs/OMML-COVERAGE.md describe it (§3.3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change. (`LatexInput.Read` recognizes two more environments, R6.)

### 3.2 Behavioral contract

Checked with a prototype (patch kept by Claude); "=" means the same paragraph from approximate conversion, display
math:

| Input | Result |
|---|---|
| `\begin{multline}a\\b\\c\end{multline}` | = `\begin{gather}a\notag\\b\notag\\c\end{gather}`; entry `\begin{multline}` → `\begin{gather}` |
| `\begin{multline*}a\\b\end{multline*}` | = `\begin{gather*}a\\b\end{gather*}`; entry `\begin{multline*}` → `\begin{gather*}` |
| `\begin{multline}a\tag{1}\\b\end{multline}` | = `\begin{gather}a\notag\\b\tag{1}\end{gather}` |
| `\begin{multline}a\label{eq:x}\\b\end{multline}` | = `\begin{gather}a\notag\\b\label{eq:x}\end{gather}` |
| `\begin{multline}a\notag\\b\end{multline}` | = `\begin{gather}a\notag\\b\notag\end{gather}` |
| `\begin{multline*}a\tag{1}\\b\end{multline*}` | = `\begin{gather*}a\\b\tag{1}\end{gather*}` |
| `\begin{multline}a\end{multline}`, `\begin{multline*}a\end{multline*}` | = `\begin{gather}a\end{gather}`, = `\begin{gather*}a\end{gather*}` |
| `\begin{multline}a\\[2pt]b\end{multline}` | = `\begin{gather}a\notag\\[2pt]b\end{gather}`; entries `\begin{multline}` → `\begin{gather}`, then `\\[…]` → `\\` |
| `\begin{multline}a\tag{1}\\b\tag{2}\end{multline}` | MisplacedToken at 27 (the second `\tag`) |
| `\begin{multline}a\label{x}\\b\label{y}\end{multline}` | MisplacedToken at 29 (the second `\label`) |
| `\begin{multline}a&b\end{multline}` | MisplacedToken at the `&` (17), as `gather` |
| `x\begin{multline}a\end{multline}`, `\begin{multline}a\end{multline}x`, `\frac{\begin{multline}a\end{multline}}{2}` | = the same with `gather` (whatever `gather` gives there) |
| Inline `\begin{multline}a\\b\end{multline}` | MisplacedToken at 0 |
| Strict, display or inline | UnsupportedEnvironment `multline` / `multline*` at 0 |

The OMML is exactly what `gather` produces today, so Word meets no new structure: no Word probe. The equation-number
fields, labels and the Labels window treat it as any `gather`.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.Environments.cs`: `multline` / `multline*` are recognized in `Environment` before the
  environment table (they stay out of `LatexSymbols.Environments`, which lists what strict conversion supports); in
  strict mode they throw as today; otherwise an approximation is recorded and they are read as `gather` rows, with one
  shared numbering row that becomes the last line.
- `CorrectEqn.Core/LatexParser.cs`: the entry's suffix (none) and replacement (`\begin{gather}` / `\begin{gather*}`).
- `CorrectEqn.Core/LatexInput.cs`: the two environments in the display-environment list.
- README, section "Approximate conversion" / 「近似変換」, a new paragraph after the `array` paragraph:
  - EN: `` `multline` and `multline*` are rejected in strict conversion. Approximate conversion sets their lines as the rows of `gather`, all centred (LaTeX sets the first line on the left and the last line on the right), and lists `\begin{multline}` → `\begin{gather}` (or `\begin{multline*}` → `\begin{gather*}`) once. `multline` keeps its one number, on the last line. `\tag`, `\label` and `\notag` may be on any line; `\tag` and `\label` at most once. ``
  - JA: `` `multline` と `multline*` は通常の変換ではエラーになります。近似変換では各行を `gather` の行として、すべて中央にそろえます（LaTeX では最初の行が左寄せ、最後の行が右寄せになります）。一覧には `\begin{multline}` → `\begin{gather}`（星付きは `\begin{multline*}` → `\begin{gather*}`）を一度だけ表示します。`multline` の式番号は 1 つで、最後の行に付きます。`\tag`・`\label`・`\notag` はどの行に書いてもかまいません。`\tag` と `\label` はそれぞれ 1 回までです。 ``
  - The paragraph is prose, not a list item, so the substitution check (C5) does not read its pairs, as for `\\[…]` → `\\`.
- README, section "Not supported" / 「対応していないもの」, Environments: `` `multline` (offered through approximate conversion), `eqnarray`, … `` / `` `multline`（近似変換で変換できます）、`eqnarray`、… ``.
- docs/OMML-COVERAGE.md, "Left out" (line 209): "`multline` stays rejected." → "`multline` is offered through approximate conversion as `gather` (task 20261217-multline-approximation)."

## 4. Constraints

- Compatibility: net472, C# 14, nullable enabled; no public API change.
- Dependencies: none.
- Do not modify: other environments; the numbering machinery (`Row`, `FinishRow`, `FinishLabels`) beyond using it.
- Conventions: `.editorconfig` and analyzers; CRLF, file encodings kept.
- Design rules (docs/DEVELOPMENT.md):
  - README wording: user-facing, both languages the same behaviour, current behaviour only; 通常の変換 / 近似変換 as
    used in the Japanese README.
  - ReadmeConsistencyTests C1–C6 keep passing (C2: `multline` in Not supported is still rejected in strict mode).
  - The add-in writes nothing new to the document.
- Existing tests whose expectations change (full suite against the prototype): none. All 3187 tests pass; the
  existing `ConversionTests` row (`\begin{multline}a\end{multline}`, UnsupportedEnvironment, strict only) stays.

## 5. Non-goals

- `\shoveleft`, `\shoveright` and `\multlinegap` (still rejected as unknown commands).
- `multlined` (mathtools) and `eqnarray`.
- Left and right alignment of the first and last lines.

**Later note (2027-01-02)**: In the item "`\shoveleft`, `\shoveright` and `\multlinegap` (still rejected as unknown commands).", `\shoveleft` and `\shoveright` were resolved in task 20270102-amsmath-alignments (approximate conversion); `\multlinegap` remains.

## 6. Implementation freedom

- How the shared numbering row is kept; test placement and helper names.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Each "=" row of §3.2 | approximate paragraph equal (XNode.DeepEquals) to the approximate paragraph of the `gather` spelling; the approximation list is the `gather` spelling's list with the multline entry first | R2, R3, R4 | Automated |
| A2 | The two error rows with a second `\tag` / `\label`, and the `&` row | MisplacedToken at 27, 29, 17 (approximate) | R3 | Automated |
| A3 | `\begin{multline}a\\b\end{multline}`, `\begin{multline*}a\end{multline*}`: strict display and inline; approximate inline | UnsupportedEnvironment with the name at 0; MisplacedToken at 0 | R1, R5 | Automated |
| A4 | `LatexInput.Read(@"\begin{multline}a\\b\end{multline}", true)` and the starred form; the same with `false` | mode Display; DisplayRequiresWholeParagraph | R6 | Automated |
| A5 | `\frac{\begin{multline}a\end{multline}}{\begin{multline}b\end{multline}}` (approximate, display) | one entry `\begin{multline}` → `\begin{gather}` | R4 | Automated |
| A6 | Full suite and `tools/Compare-ConversionOutputs.ps1` against `main` | all tests pass; the comparison lists only inputs with `multline` (approximate results) | R1, R7 | Automated / Manual (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Compare-ConversionOutputs.ps1 -Baseline <main Core DLL> -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
```

No UI tests and no Word checks (the OMML is that of `gather`).

## 9. Open questions

-
