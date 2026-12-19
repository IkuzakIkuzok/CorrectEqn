# Write colons and arrow relations as typed

- Status: Approved
- Task ID: 20261220-colon-spelling
- Branch: agents/colon-spelling

---

## 1. Objective

`OmmlLatexWriter.Write` writes the relations that the converter corrects (README, "Word spaces a few symbols
differently from LaTeX": `:`, relations next to `:`, `\xrightarrow`, `\xleftarrow`) with the spaces the converter
inserted spelled out and the relation braced: `a:=b` is written `a\;{:=}\;b`, `x:y` is `x\;{:}\;y`, and in `align*`
`a&:=b` is `a & \;{:=}\;b`. The converter inserts those spaces itself, so the plain spelling converts to the same
equation. Write them as typed.

## 2. Requirements

- R1: Spaces that `Convert` inserts automatically around a corrected relation are not written, and the relation is
  not braced, wherever the result converts back to the same equation (3.1).
- R2: Where it would not (the equation was edited in Word), `Write` falls back to an explicit spelling that does (3.1).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Rule

For a corrected relation (the boxed `:` / relation / sign group and the arrows `Write` writes through its relation
handling today), `Write` first tries the spelling without the U+2004 space runs on either side that `Convert` would
insert there, and without the braces around the group; the round-trip contract decides (as the optional groups of
task 20261220-edit-equation's readability rules do). When that spelling does not convert back to the same normalized
OMML (for instance a space was deleted in Word, or a sign makes the parser place the space differently), `Write`
keeps, for that relation, the explicit spelling it writes today. Each relation is decided on its own; a relation
whose plain spelling works stays plain even if another one in the same equation needs the explicit form.

The layout rules of task 20261220-edit-layout are unchanged: after `&`, relation tokens stay attached
(`a &:= b`).

### 3.2 Exact examples

| `Convert` input | Mode | `Write` output today | `Write` output |
|---|---|---|---|
| `a:=b` | Inline | `a\;{:=}\;b` | `a:=b` |
| `x:y` | Inline | `x\;{:}\;y` | `x:y` |
| `a=:b` | Inline | `a\;{=:}\;b` | `a=:b` |
| `a+:=b` | Inline | `a{+:=}\;b` | `a+:=b` |
| `\{x:x>0\}` | Inline | `\{x\;{:}\;x>0\}` | `\{x:x>0\}` |
| `a\xrightarrow{f}b` | Inline | `a\;{\xrightarrow{f}}\;b` | `a\xrightarrow{f}b` |
| `x:=-1` | Inline | (unchanged) | `x:=-1` |
| `\begin{align*}a&:=b\end{align*}` | Display | `a & \;{:=}\;b` in the row | row `  a &:= b` |
| `\begin{align*}&:=b\end{align*}` | Display | `& \;{:=}\;b` in the row | row `  &:= b` |

(Checked with the current converter: each output in the last column converts to the same OMML as the input.)

A Word-edited case: the OMML of `a:=b` with the U+2004 run after the group removed still round-trips; the output is
not `a:=b` (the test asserts the round trip and that the output differs from `a:=b`).

## 4. Constraints

- Core depends only on the BCL; tests use xUnit only; code and comments in English (docs/DEVELOPMENT.md).
- Do not modify: the converter's output for any input; the add-in; the READMEs (they describe no spelling).
- Keep `Write`'s round-trip check and the existing search for optional spellings; extend it rather than adding a
  second search.
- Existing tests whose expectations change: `OmmlLatexWriterTests` row `\begin{align*}a&:=b\end{align*}` (expected
  `a & \;{:=}\;b` today). All other tests pass unchanged.

## 5. Non-goals

- Other spacing commands the user typed (`\,`, `\;` not inserted by the converter stay written).
- `!` and `\triangle` (their boxes have no inserted spaces), and `\colon`.

## 6. Implementation freedom

- How the automatic spaces are recognised (position next to the group, the parser's rules) and how the choice is
  recorded in the existing optional-spelling search.

## 7. Acceptance criteria

Automated (xUnit, `OmmlLatexWriterTests`):

- A1: every row of 3.2, exact output, through `RoundTrip`.
- A2: the Word-edited case of 3.2.
- A3: the existing relation round-trip rows (`a\xrightarrow[b]{c}d\iff e\xleftarrow[f]{}g`,
  `\mathrm{\xrightarrow[\mathbb{R}]{x}}`, `a\triangle\xrightarrow{x}b`, `a\mathrm{:}:b`, `x:=-1`, `a!:=b`,
  `\begin{smallmatrix}1&:=b\\2&:=\end{smallmatrix}`) still pass.

Manual (common start: close every Word window, start Word, open a new blank document; "convert" means select the
text given, exactly those characters, and press **挿入 → LaTeX → LaTeX → 数式**; "open the editor" means press
**挿入 → LaTeX → LaTeX エディタ**):

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A4 | Type `p $f:=x$ q`; convert `$f:=x$`; click on the `f` of the equation; open the editor | The editor's text is `f:=x` | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A4 by the human.

## 9. Open questions

- (none)
