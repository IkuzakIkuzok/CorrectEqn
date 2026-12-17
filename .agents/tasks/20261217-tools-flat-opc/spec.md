# One Flat OPC builder for the PowerShell tools

- Status: Approved
- Task ID: 20261217-tools-flat-opc
- Branch: agents/tools-flat-opc

---

## 1. Objective

Four PowerShell scripts in `tools/` each spell out the same Flat OPC package (`pkg:package` with the `/_rels/.rels`
and `/word/document.xml` parts) that `Range.InsertXML` takes: `Invoke-ConversionRender.ps1` and
`Measure-EquationLayout.ps1` (as `$head` / `$tail` strings), `Test-TrackedRevisions.ps1` and `Measure-RevisionCost.ps1`
(inside their `Set-Body`). Success: the package is written in one place, the four scripts use it, and their results
do not change.

## 2. Requirements

- R1: A new file `tools/FlatOpc.ps1` defines `New-FlatOpcPackage`, the only place in the PowerShell tools that
  writes the package markup.
- R2: The four scripts dot-source it and build every package with it; their `$head` / `$tail` variables and their
  inline package strings are removed.
- R3: No change in what the scripts do or print (A1–A4).

## 3. Design

### 3.1 Public API

```powershell
# tools/FlatOpc.ps1 (dot-sourced; defines only this function)
# Returns the Flat OPC package whose document body is $Body (WordprocessingML, may contain several w:p).
function New-FlatOpcPackage([string]$Body)
```

### 3.2 Behavioral contract

- The returned string is exactly the package the render and layout scripts build today:
  `'<?xml version="1.0" standalone="yes"?><pkg:package ...>'` … `'<w:document xmlns:w="…/wordprocessingml/2006/main"
  xmlns:m="…/officeDocument/2006/math"><w:body>' + $Body + '</w:body></w:document></pkg:xmlData></pkg:part></pkg:package>'`,
  byte for byte the current `$head + $Body + $tail` of `Invoke-ConversionRender.ps1` (lines 40–48).
- The document element declares both `w` and `m`. For `Test-TrackedRevisions.ps1` and `Measure-RevisionCost.ps1`,
  whose packages declare only `w` today, the added `m` declaration is unused by their bodies and changes nothing Word
  inserts (A3, A4).
- `$Body` is inserted as is: no escaping, no validation. An empty `$Body` gives an empty body.

### 3.3 Structure

- `tools/FlatOpc.ps1`: new; a header comment saying what the function is for, then the function.
- `tools/Invoke-ConversionRender.ps1`: dot-sources `FlatOpc.ps1` (`. (Join-Path $PSScriptRoot 'FlatOpc.ps1')`);
  writes `New-FlatOpcPackage ($label + $paragraph...)` instead of `$head + $label + ... + $tail`.
- `tools/Measure-EquationLayout.ps1`: dot-sources it; inserts `New-FlatOpcPackage ($paragraph...)`.
- `tools/Test-TrackedRevisions.ps1`, `tools/Measure-RevisionCost.ps1`: dot-source it; `Set-Body` builds `$package`
  with `New-FlatOpcPackage $body`. The rest of each `Set-Body` (where it inserts, the removal of the trailing empty
  paragraph in `Test-TrackedRevisions.ps1`) is unchanged.
- `docs/DEVELOPMENT.md`, Project layout table: a row for `tools/FlatOpc.ps1` after the `tools/ConversionHarness.ps1` row:
  ``| `tools/FlatOpc.ps1` | Builds the Flat OPC package that `Range.InsertXML` takes, for the tools scripts |``
- README changes: none.

## 4. Constraints

- Windows PowerShell 5.1, as the other scripts. Keep the scripts' existing encoding (UTF-8 with BOM where they have
  one); `FlatOpc.ps1` is ASCII.
- Do not modify: the add-in, Core, tests, `tools/omml-probe-cases.py`, `tools/Invoke-OmmlProbe.ps1`, any other
  script, and any part of the four scripts other than the package building and the dot-source line.
- Existing tests whose expectations change: none (no C# change; Core and Update tests pass unchanged).

## 5. Non-goals

- `tools/omml-probe-cases.py` keeps its own package string (Python; it cannot dot-source a PowerShell file).
- The two `Set-Body` functions stay separate (they insert differently), as do the two `New-TextRun` functions of the
  render and layout scripts.
- No other refactoring of the scripts.

## 6. Implementation freedom

- How the function assembles the string (one literal or concatenated parts), as long as 3.2's output is byte-identical.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Invoke-ConversionRender.ps1 -Samples tools/render-samples/style-switches.tsv`, before and after | The `case*.xml` files are byte-identical; the run ends without error | R2, R3 | Automated (Claude, Word closed; baseline taken before Codex runs) |
| A2 | `Measure-EquationLayout.ps1 -Samples tools/render-samples/cfrac.tsv`, before and after | Same samples and statuses in `layout.log`; each `<id>.png` pixel-identical | R2, R3 | Automated (Claude, Word closed) |
| A3 | `Test-TrackedRevisions.ps1 -Configuration Release` | 0 failures | R2, R3 | Automated (Claude, Word closed) |
| A4 | `Measure-RevisionCost.ps1 -Count 0,100` | Every try PASS | R2, R3 | Automated (Claude, Word closed) |
| A5 | Search of `tools/*.ps1` for `pkg:package` | Only `tools/FlatOpc.ps1` | R1 | Automated (grep) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Codex checks the scripts parse (`[System.Management.Automation.Language.Parser]::ParseFile`) and runs A5. Codex cannot
run MSBuild or Word here; Claude runs MSBuild and A1–A4 with Word closed.

## 9. Open questions

- None.
