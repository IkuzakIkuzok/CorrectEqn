# Move the automatic-number check into EquationFields

- Status: Approved
- Task ID: 20261217-automatic-number-check
- Branch: agents/automatic-number-check

---

## 1. Objective

After task 20261217-addin-structure, `EquationFields.UpdateEquationNumbers` calls back into
`LatexSelectionConverter.HasAutomaticNumber`, the only dependency from the split-out files back to the converter.
The check is about equation number fields, so it belongs in `EquationFields`.
Success: `EquationFields` no longer refers to `LatexSelectionConverter`, and nothing else changes.

## 2. Requirements

- R1: `HasAutomaticNumber(XElement)` moves from `LatexSelectionConverter` to `EquationFields`, as `internal static`,
  with its body unchanged.
- R2: `LatexSelectionConverter.Convert` calls `EquationFields.HasAutomaticNumber`; `EquationFields` calls it directly.
- R3: no behavior change: conversions, refusals (`AutomaticNumberOutsideMainText`), messages and debug-log calls are as
  before.

## 3. Design

No public API change; both types are internal to the add-in. `docs/DEVELOPMENT.md` already describes
`EquationFields.cs` as identifying and updating equation fields; no documentation change.

## 4. Constraints

- Design rules of docs/DEVELOPMENT.md are unaffected. No change to Core, to `UiStrings`, or to generated files.
- Existing tests whose expectations change: none.

## 5. Non-goals

- Any other move or rename.

## 6. Implementation freedom

- Position of the method within `EquationFields`; removing `using` directives that become unused.

## 7. Acceptance criteria

Implemented by Claude directly (two lines move; no Codex run).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `rg -n "LatexSelectionConverter" CorrectEqn --glob "*.cs"` | No hit in `EquationFields.cs` | R1, R2 | Automated (Claude) |
| A2 | Validation of docs/DEVELOPMENT.md and `tools/Test-DebugLog.ps1` both configurations | All pass; Core 3064 and Update 70 tests | R3 | Automated |
| A3 | `tools/Test-StoryConversions.ps1 -Configuration Release` (includes automatic numbers outside the main text) | 300 cases, 0 failed | R3 | Automated (script) |

## 8. Validation

As docs/DEVELOPMENT.md "Validation", plus MSBuild Debug, `tools/Test-DebugLog.ps1` for both configurations and
`tools/Test-StoryConversions.ps1 -Configuration Release` with Word closed.

## 9. Open questions

- None.
