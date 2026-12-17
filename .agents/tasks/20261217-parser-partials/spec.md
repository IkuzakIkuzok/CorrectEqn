# Split LatexParser into partial files by feature

- Status: Approved
- Task ID: 20261217-parser-partials
- Branch: agents/parser-partials

---

## 1. Objective

`CorrectEqn.Core/LatexParser.cs` holds the whole parser (1722 lines) in one file. Splitting it into partial-class files
by feature lets a reader open the file for the construct they work on. Success: the files below exist, each member
is in the file of its feature, and the conversion output is unchanged for every known input.

## 2. Requirements

- R1: `LatexParser` becomes `internal sealed partial class LatexParser`; the primary constructor stays in
  `LatexParser.cs`.
- R2: members move unchanged (body, name, signature, leading comments) into these files in `CorrectEqn.Core/`,
  keeping their relative order:

| File | Members |
|------|---------|
| `LatexParser.cs` | All fields, `Row`, `Parse`, `Error`, token reading (`Skip` … `Take`), sequences (`Sequence`, `SequenceContent`, `SequenceItem`, `CorrectRelations`, `AppendSequence`, the token predicates), `Argument`, `Atom`, `Primary`, `PrimaryContent`, `Group`, `Character`, `Symbol`, the argument readers (`RawOptionalArgument`, `DropOption`, `OptionalArgument`, `RawGroup`), `Properties` |
| `LatexParser.Styles.cs` | `MathStyle`, `StyleScope`, `Level`, `ScriptStyle`, `FractionStyle`, `StyleCommand`, `InStyle`, `StyleArgument`, `FullSizeContext`, `StartStyle`, `FinishStyle`, `StyleBox`, `SizeBox` |
| `LatexParser.Color.cs` | `ColorDeclaration`, `ColorSpecification`, `ResolveColor`, `TextColor`, `ApplyColor`, `SetRunColor` |
| `LatexParser.Numbering.cs` | `EquationNumber`, `ReadLabel`, `EquationArray`, `Numbered`, `FinishRow` |
| `LatexParser.Constructs.cs` | `Text`, `Fraction`, `SkewedFraction`, `ShownPhantom`, `Modulo`, `Phantom`, `GroupArrow`, `Radical`, `ExtensibleArrow`, `CloneWithFontDecision`, `BorderBox`, `Negation`, `Brace`, `Overset`, `Font`, `FontDecision`, `SetFamily`, `MakeBold` |
| `LatexParser.Delimiters.cs` | `AutoBrace` … `SizedDelimiter` (auto-sized and sized delimiters, `SetLimit`), `ReadDelimiter`, `LeftRight` |
| `LatexParser.Scripts.cs` | `Prescript`, `ReadScripts`, `Scripts`, `ApplyScripts`, `OperandEnd`, `CornerScripts`, `Sideset`, `Nary`, `NaryOperand` |
| `LatexParser.Functions.cs` | `Function`, `FunctionEndingCommands`, `FunctionEndingItem`, `FunctionBracket`, `FunctionBracketKind`, `FunctionArgument`, `CurrentFunctionBracket`, `FunctionBracketEnd` |
| `LatexParser.Environments.cs` | `Environment`, `ArrayMatrix`, `ArrayRules`, `RowBreak`, `Cases`, `EnvironmentEntryEnd` |

- R3: numbering code that is part of a larger method stays in that method: `\tag` / `\notag` / `\nonumber` in
  `SequenceContent`, the duplicate-label check and bookmark ids in `Parse`, `\label` inside `\text` in `Text`.
  Environments only switch the numbering row and pass rows to `EquationArray`.
- R4: no behavior change.
- R5: `docs/DEVELOPMENT.md` "File" table: the `LatexParser.cs` row is replaced by one row per file.

## 3. Design

No API change (`LatexParser` is internal). Fields stay in `LatexParser.cs` so the parser state is read in one place.

## 4. Constraints

- `CorrectEqn.Core` is an SDK-style project; new files compile without project changes.
- No change to any method body, member name or test. Existing tests whose expectations change: none.

## 5. Non-goals

- Splitting long methods, renaming, reordering inside a file beyond what the move implies.

## 6. Implementation freedom

- Blank lines between moved members; `using` directives per file.

## 7. Acceptance criteria

Done by Claude with a script (mechanical move; no Codex run).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Non-blank lines of the old file vs. the new files, excluding `using`, `namespace` and class declaration lines | Same multiset | R2 | Automated (script) |
| A2 | `tools/Compare-ConversionOutputs.ps1` with `main` as baseline | 0 differing cases | R4 | Automated |
| A3 | Validation of docs/DEVELOPMENT.md | Format and builds pass; Core 3064 and Update 70 tests | R4 | Automated |

## 8. Validation

As docs/DEVELOPMENT.md "Validation", plus A1 and A2. The add-in is unchanged, so no Word scripts.

## 9. Open questions

- None.
