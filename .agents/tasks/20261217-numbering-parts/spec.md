# Gather the numbering steps of LatexParser into LatexParser.Numbering.cs

- Status: Approved
- Task ID: 20261217-numbering-parts
- Branch: agents/numbering-parts

---

## 1. Objective

After task 20261217-parser-partials, two numbering steps are still written inside larger methods of
`LatexParser.cs`: reading `\tag` / `\notag` / `\nonumber` in `SequenceContent`, and checking duplicate labels and
numbering bookmarks in `Parse`. Both belong with `ReadLabel` and `FinishRow`. Success: both are methods in
`LatexParser.Numbering.cs`, called from where the code was, with no behavior change.

## 2. Requirements

- R1: `private void ReadNumberCommand(string token, Row? row)` in `LatexParser.Numbering.cs` holds the body of the
  `\tag` / `\notag` / `\nonumber` branch of `SequenceContent` (from the position read through setting `Tag` or
  `Suppress`). `SequenceContent` calls it and continues.
- R2: `private void FinishLabels(List<XElement> result)` in `LatexParser.Numbering.cs` holds the duplicate-label check
  and the bookmark id assignment of `Parse`, in that order. `Parse` calls it before returning `result`.
- R3: no behavior change: same output, same errors (kind, position, detail) and the same order of checks.

## 3. Design

No API change (`LatexParser` is internal).

Not moved, because each is part of the mechanism it sits in rather than a numbering step:
- the scan for `\label` inside `\text` (`Text`, `LatexParser.Constructs.cs`), which already calls `ReadLabel`;
- the switch of the numbering row per environment row (`Environment`), decided by the environment kind;
- the numbering row set at the start of `Parse` and the wrapping of a numbered top-level equation in `EquationArray`,
  which decide the shape of the output;
- the skip of equation numbers in `ApplyColor` (a color-scope rule);
- the fields of `Row`, shared by sequences and environments.

## 4. Constraints

- No change to other members; existing tests whose expectations change: none.

## 5. Non-goals

- Moving the items listed in §3 as not moved; renaming existing members.

## 6. Implementation freedom

- Position of the new methods within `LatexParser.Numbering.cs`; `using` directives.

## 7. Acceptance criteria

Done by Claude directly (no Codex run).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Diff review | The moved lines are unchanged apart from indentation; the call sites are one line each | R1, R2 | Review |
| A2 | `tools/Compare-ConversionOutputs.ps1` with `main` as baseline | 0 differing cases | R3 | Automated |
| A3 | Validation of docs/DEVELOPMENT.md | Format and builds pass; Core 3064 and Update 70 tests | R3 | Automated |

## 8. Validation

As docs/DEVELOPMENT.md "Validation", plus A2. The add-in is unchanged, so no Word scripts.

## 9. Open questions

- None.
