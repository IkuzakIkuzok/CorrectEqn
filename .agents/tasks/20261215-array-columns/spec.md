# One home for the array column specification

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261215-array-columns
- Branch: agents/array-columns

---

## 1. Objective

`LatexParser.ArrayColumns` (82 lines, three levels of local functions) reads the column specification of
`\begin{array}{…}` and mixes four jobs: scanning the raw text (`Space`, `Group`), the column grammar (`Read`, with
recursive `*{n}{…}`), the size bounds (255 columns, repetition count capped at 256, collapsing of repeated markers) and
the meaning of the result (alignment names, edge `@{}`, dropped markers). The rest of the meaning (groups of equal
alignment for `m:mcs`, EN SPACE padding at the outer edges) is in `Environment`, so the column specification is
defined in two methods. Inside, brace groups are read in two different ways: `Group()` for `@{…}` and the count of
`*{n}`, and a hand-checked `{` plus `Read(nested: true)` for the body of `*{n}{…}`.

Success: the column specification is parsed and interpreted by one type; one helper opens every brace group and one
reader reads the `@{…}` and count groups (R3); `Environment` only builds the OMML from that type; the conversion
output is unchanged for every input, and the cost does not grow worse.

The aim is separation of responsibilities, no duplicated scanning, and maintainability, not complexity metrics.

## 2. Requirements

- R1: The column specification is parsed and interpreted by a new internal type `ArraySpecification`
  (`CorrectEqn.Core/ArraySpecification.cs`); `LatexParser` keeps no scanner for it.
- R2: The meaning of the specification (alignment of each column, whether each outer edge gets padding, runs of equal
  alignment, markers dropped by approximate conversion) is computed by `ArraySpecification`; `LatexParser` turns it into
  OMML, approximation entries or errors.
- R3: Brace groups are handled in one way: the opening `{` of every group (`@{…}`, the count and the body of
  `*{n}{…}`) is checked by one helper, and the `@{…}` and count groups are read by one brace-group reader. The body
  of `*{n}{…}` is parsed in place in one pass, ending at the `}` that closes it where an item would start: it is not
  first read as a string and parsed again, because that rescans the body once per nesting level (quadratic in the
  depth).
- R4: The column-letter test, the column bound and the edge-padding flags are named once (`IsColumn`, `MaxColumns`,
  `LeftPadding` / `RightPadding`).
- R5: Every input converts to the same OMML, the same approximation list and the same error (kind, position and
  detail) as on `main` at f779efa, in strict and approximate conversion; an oversized repetition is still rejected
  without expanding it.
- R6: Cost does not grow worse than on `main` at f779efa: at every nesting depth that f779efa completes, conversion
  time is at most that of f779efa plus a small margin and there is no stack overflow (see M3).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

New file `CorrectEqn.Core/ArraySpecification.cs` (replaces the private nested class of the same name in
`LatexParser`):

```csharp
internal sealed class ArraySpecification
{
    internal const int MaxColumns = 255;

    // One entry per column: "left", "center" or "right".
    internal IReadOnlyList<string> Alignments { get; }
    // False when an @{} comes before the first column (LeftPadding) or after the last column (RightPadding).
    internal bool LeftPadding { get; }
    internal bool RightPadding { get; }
    // The markers approximate conversion drops, in order: every '|', and every '@' between two columns.
    internal IReadOnlyList<char> DroppedMarkers { get; }

    // Runs of adjacent columns with the same alignment, in order.
    internal IReadOnlyList<(int Count, string Alignment)> ColumnGroups();

    // The parsed specification, or null when it is not supported.
    internal static ArraySpecification? Parse(string specification);
}
```

Grammar and bounds of `Parse` (the rules of today's `ArrayColumns`, unchanged):

- Whitespace (`char.IsWhiteSpace`) between items is skipped. Items:
  - `l`, `c`, `r`: a column;
  - `|`: a vertical rule;
  - `@` followed by a brace group whose content is empty or whitespace only: an `@{}` marker; whitespace is allowed
    between `@` and `{`; any other content → null;
  - `*` followed by two brace groups (whitespace allowed before each `{`): the first holds one or more ASCII digits
    only (no whitespace; leading zeros allowed) with a value of at least 1; the second holds a specification read by
    the same grammar, repeated that many times;
  - anything else (including `{` and `}` outside a group) → null.
- A brace group runs from `{` to its matching `}`, counting nested braces; there is no escape handling (as today's
  `Group`). A missing `{` or an unmatched group → null.
- The item sequence is built by appending items one at a time: a marker (`|` or `@`) equal to the item just before it
  is not appended (repeated markers collapse, also across repetition boundaries and nested parts); columns are always
  appended.
- A repeated part without columns is appended once. Before a repeated part with columns is appended, the column count
  after all repetitions is checked against `MaxColumns`, so no oversized repetition is expanded; the count is read with
  a cap of 256 so large numbers do not overflow. More than `MaxColumns` columns → null.
- No column at all → null.
- Interpretation of the item sequence: each column adds its alignment; an `@` before the first column clears
  `LeftPadding`; an `@` after the last column clears `RightPadding`; every other marker goes to `DroppedMarkers`.

`LatexParser`:

- `Environment` reads the specification with `RawGroup(@"\begin")` (unchanged; its errors, such as MissingArgument
  and UnbalancedGroup, are unchanged) and calls `ArraySpecification.Parse`.
  - null → `UnsupportedEnvironment` at the `\begin` position with detail `array{<raw text>}`, as today;
  - `DroppedMarkers` not empty and strict conversion → the same error;
  - otherwise one parser approximation entry per dropped marker, in order, at the `\begin` position:
    `\begin{array}{c|c}` for `|`, `\begin{array}{c@{}c}` for `@` (as today).
- The extra-cell check uses `Alignments.Count`, as today.
- The array output (matrix padded to `Alignments.Count` columns, `m:mPr` with the optional `m:baseJc` and one `m:mc`
  per `ColumnGroups()` entry, EN SPACE runs where `LeftPadding` / `RightPadding` are true) moves out of `Environment`
  into one private method of `LatexParser`. The OMML is unchanged.
- `ArrayColumns` and the nested `ArraySpecification` class are removed.

Exceptions / null / threading / ownership / async: unchanged. `Parse` never throws for any string input.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core`, new file `ArraySpecification.cs`; `LatexParser.cs` (caller).
- Relationship to existing code: `LatexColor.Parse` (null when unsupported, the parser raises the error) is the
  precedent for a small parser outside `LatexParser`. `ArraySpecification` uses no `LatexParser` state and builds no
  OMML.
- README: no change.

## 4. Constraints

- Compatibility: no public API change; net472.
- Dependencies: none added. Core depends only on the BCL; tests use xUnit only.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), signing settings,
  the add-in project, `CorrectEqn.Update`, READMEs, `docs/`, `tools/`.
- Conventions: `.editorconfig` and analyzers; code and comments in English; `dotnet format` clean.
- Design rules (docs/DEVELOPMENT.md): all LaTeX knowledge stays in `CorrectEqn.Core`; no third-party LaTeX libraries;
  `ReadmeConsistencyTests` stay green.
- Existing tests whose expectations change: none. This task changes no behavior; every existing test must pass
  unchanged (on `main` at f779efa all 2935 Core and 70 Update tests pass).

## 5. Non-goals

- Comments inside the column specification or the `[t]`/`[b]`/`[c]` option (`{c % x` + newline + `c}` is rejected
  today, while LaTeX accepts it): a behavior change for a separate task.
- Escapes in groups, new column types, `\multicolumn`, `\hline` / `\cline` handling (`ArrayRules`).
- Changes to `RawGroup`, `RawOptionalArgument` or other raw scanners.
- Refactoring the rest of `Environment` or other parser code.

## 6. Implementation freedom

- How the scanner keeps its position (a private nested reader type, a `ref int`, …), within R3: one helper checks
  every opening `{`, one reader reads the `@{…}` and count groups, and the body of `*{n}{…}` is parsed in place.
- How the in-place parse of that body is structured (a recursive call with the reader, …), within R3 and R6.
- Names of private members; name and signature of the private array-output method in `LatexParser`.
- Whether `ColumnGroups()` computes its result on each call or once.
- Record each decision as one line in decisions.md.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | All existing Core and Update tests (`ArrayEnvironmentTests` included) | Pass unchanged | R5 | Automated |
| A2 | New `ArraySpecificationTests`, `Parse` of valid specifications (Alignments / LeftPadding / RightPadding / DroppedMarkers / ColumnGroups): `lcr` → left, center, right / true / true / none / (1 left)(1 center)(1 right); `@{}cc@{}` → center, center / false / false / none / (2 center); `\|@{}c` → center / false / true / `\|` / (1 center); `c@{}\|` → center / true / false / `\|`; `c\|\|c` → center ×2 / true / true / `\|` (collapsed); `*{2}{\|c\|}` → center ×2 / `\|`, `\|`, `\|`; `*{3}{@{}}c` → center / false / true / none; `c@{}@{}c` → center ×2 / `@` (collapsed); `*{2}{c}*{2}{l}` → (2 center)(2 left); `c\|c@{}c` → `\|`, `@`; `c@{}c\|c` → `@`, `\|`; ` c @{ } c ` → `@`; `*{02}{c}`, `* {2}{c}` → center ×2; `@ {}c` → LeftPadding false; `*{255}{c}`, `*{15}{*{17}{c}}` → 255 columns, (255 center) | As stated | R1, R2, R4 | Automated |
| A3 | `Parse` returns null for: ``(empty), `@{}`, `\|`, `q`, `*{0}{c}`, `*{2}`, `*{ 2}{c}`, `*{x}{c}`, `c@{x}c`, `{c}`, `c}`, `*{2}{c`, `@{`, `p{2cm}`, `*{256}{c}`, `c*{255}{c}`, `*{16}{*{16}{c}}`, `*{99999999999999999999999}{c}`, and `*{1000000}{*{1000000}{*{1000000}{c}}}` (the last within 1 second) | null | R1, R5 | Automated |
| A4 | Review: `LatexParser` has no `ArrayColumns`, no nested `ArraySpecification` and no character scanning of the column specification; `ArraySpecification` checks an opening `{` in one helper, reads `@{…}` and count groups with one brace-group reader, and does not rescan the body of `*{n}{…}`; `is 'l' or 'c' or 'r'` appears only in `IsColumn` | As stated | R1, R3, R4 | Manual: review |
| A5 | Growth with nesting depth (new tests in `ArraySpecificationTests`): `Parse` of `*{1}{` ×d + `c` + `}` ×d, of `*{1}{\|@{}` ×d + `c` + `}` ×d, and of `*{1}{` ×d + `c` + `\|@{}}` ×d, for d = 1000 and 4000 | One center column; padding as for d = 1 (prefix marker shape: LeftPadding false; tail marker shape: RightPadding false); DroppedMarkers is empty for the plain shape and holds d entries, all `\|`, for the marker shapes (every `@` there is before the first column or after the last; checked on f779efa for d = 3); each `Parse` takes under 2 seconds | R6 | Automated |
| M1 | `tools/Compare-ConversionOutputs.ps1` with the f779efa build as baseline and the new build as candidate | 0 cases differ | R5 | Manual: Claude runs it |
| M2 | A scratch variant of the comparison over about 6000 specifications, each in `\begin{array}{…}a\end{array}` and `\begin{array}{…}a&b\end{array}`, strict and approximate: (1) about 2000 valid ones from a generator of the grammar (items `l c r \| @{} @{ }`, `*{n}{…}` nested up to 4 deep with n mostly 1–20, spaces around items; about one in ten over 255 columns; one and several columns both common); (2) about 2000 near-valid ones, each a valid one with one character inserted, deleted or replaced (from `l c r \| @ * { } 0 1 9 x q` and space); (3) about 2000 random strings over the same characters | 0 cases differ | R5 | Manual: Claude runs it |
| M3 | Time and stack per nesting depth, f779efa build vs new build, each run in its own process, for the three A5 shapes and for `@{` + `{` ×d + `}` ×d + `}c`, at d = 1000, 3000, 10000, 30000, and the repeat shape also at 40000, 50000, 70000 (f779efa today: repeat shape 0.1 s up to 50000 and a stack overflow at 70000; marker shapes 0.1 s / 0.2 s / 1.9 s / 22 s, quadratic) | At each point where f779efa completes: no stack overflow, and new time at most 1.5 × f779efa + 0.2 s. At points where f779efa overflows the stack, the time condition does not apply and the new build may complete or overflow | R6 | Manual: Claude runs it |

The A2 / A3 expectations for alignment, padding, groups and the null cases were checked on f779efa through the
conversion output (strict and approximate); `DroppedMarkers` is new (today the same sequence feeds the approximation
list, which keeps one entry per kind in order of first occurrence).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests are affected. M1 and M2 need no Word.

## 9. Open questions

None.
