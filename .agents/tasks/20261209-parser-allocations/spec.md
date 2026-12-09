# Remove needless intermediate strings in the parser

- Status: Approved
- Task ID: 20261209-parser-allocations
- Branch: agents/parser-allocations

---

## 1. Objective

Follow-up to 20261209-latex-symbols-tables. `LatexParser` and `LatexInputReader` create throwaway strings and arrays
that the result does not need: the tokenizer re-creates the same token string on every `Peek()` (several times per
token), command names are re-derived with `token.Substring(1)` at four places, sized delimiters are recognized by
cutting off the last character, two character sets live as inline string literals outside `LatexSymbols`, and
`LatexInputReader` rebuilds `\begin{...}`/`\end{...}` strings and its delimiter table on every call. Remove these where
the change is simple, without changing behavior.

## 2. Requirements

- R1: The tokenizer creates each token string at most once per token position (no new string on repeated `Peek()` of
  the same position).
- R2: The command name (token without the leading backslash) is created at most once per token, and `Substring(1)` /
  `Substring(0, Length - 1)` are no longer used to derive command names.
- R3: The relation characters used by `OperandEnd`, the single-character delimiters used by `ReadDelimiter`, and the
  sized-delimiter commands (`\big`, `\Bigl`, ...) are explicit tables in `LatexSymbols`, written like the tables of
  20261209-latex-symbols-tables.
- R4: `LatexInputReader.Read` no longer concatenates `\begin{X}`/`\end{X}` strings or allocates its delimiter and
  environment arrays per call; they are static explicit tables.
- R5: Behavior is unchanged.

## 3. Design

> Everything in this section is **Fixed**.

### 3.1 Public API

None changed.

### 3.2 Behavioral contract

- Unchanged: every conversion result, every exception (`Kind`, `Position`, `Detail`) of `LatexInputReader`,
  `OmmlConverter`, `FlatOpcPackage`.
- Strings that are part of the result stay as they are: the `\tag` text `"(" + tag + ")"`, `RawGroup` results,
  the delimited body in `LatexInputReader`, run texts.
- Thread safety: `LatexParser` instances stay single-use and not shared; any token cache is per instance.
  New static tables are read-only after initialization.

### 3.3 Structure

- Files: `CorrectEqn.Core/LatexParser.cs`, `CorrectEqn.Core/LatexInput.cs`, `CorrectEqn.Core/LatexSymbols.cs`.
- New `LatexSymbols` members (names may be adjusted, contents fixed):
  - `RelationCharacters`: set of the relation/arrow characters currently in the `OperandEnd` literal
    (`≤≥≠≈≡∼≃≅∝≪≫⊂⊆⊃⊇∈∉∋⟂∥∣→←⇒⇐⇔↔⟶⟵⟹⟺↦↑↓`), as `char`s or one-character strings.
  - `SimpleDelimiters`: `( ) [ ] / |` (the `ReadDelimiter` literal).
  - `SizedDelimiterCommands`: `big Big bigg Bigg` and each with suffix `l`, `r`, `m` (16 names).

## 4. Constraints

- Compatibility: net472, LangVersion 14. No public API change.
- Dependencies: none added (no `Span`-based polyfill packages such as System.Memory).
- Do not modify: tests, the add-in project, `OmmlConverter.cs`.
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
  Follow the table style of 20261209-latex-symbols-tables (explicit initializers, `StringComparer.Ordinal`,
  look-alike characters such as `∣` U+2223 and `|` U+007C escaped).

## 5. Non-goals

- Allocation-free parsing in general (spans, pooled builders, `XElement` construction costs).
- Number-run merging (`Value +=` of adjacent digit runs) and single-character token strings themselves
  (one string per token is acceptable).
- Any change to the supported LaTeX, error kinds, or positions.
- Refactoring beyond the listed sites.

## 6. Implementation freedom

- How the per-position token cache is implemented (e.g. remembered index + token + command name, invalidated when
  the index moves), and how callers obtain the command name.
- Whether `RelationCharacters` / `SimpleDelimiters` hold `char` or `string`.
- Shape of the `LatexInputReader` tables (e.g. arrays of `(Begin, End, Mode)` and `(Begin, End)` tuples).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Existing test suite (133 tests) | All pass, unchanged | R5 | Automated |
| A2 | Conversion of a fixed corpus covering every construct of spec 20261209-latex-to-omml 3.4 plus every error case of its 7. (the inputs of the existing tests, run through `LatexInputReader`/`OmmlConverter`/`FlatOpcPackage`), before and after the change | Identical output XML strings and identical exception `Kind`/`Position`/`Detail` | R5 | Automated by Claude during validation (script outside the repository; not committed) |
| A3 | `LatexParser.cs`, `LatexInput.cs` after the change | No `Substring(1)`, no `Substring(0, ... - 1)` for command names, no inline relation/delimiter character literals, no `\begin{` + ... concatenation, no per-call `new[] { ... }` tables | R2–R4 | Review |
| A4 | `Peek()` implementation | Repeated `Peek()` without moving the index returns the cached token without creating a string | R1 | Review |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A2 (before/after corpus comparison) run by Claude.

## 9. Open questions

- None.
