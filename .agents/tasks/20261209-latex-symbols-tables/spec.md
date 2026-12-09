# Write the LatexSymbols tables as explicit initializers

- Status: Approved
- Task ID: 20261209-latex-symbols-tables
- Branch: agents/latex-symbols-tables

---

## 1. Objective

`CorrectEqn.Core/LatexSymbols.cs` builds its lookup tables by concatenating long `"name=char name=char ..."` strings
and splitting them at type initialization (`Build` with `Split(' ')` / `Split('=')`, and `"...".Split(' ')` for every
set). This allocates throwaway strings and arrays, hides typos until run time (a stray space or `=` silently produces a
wrong entry or a crash in the type initializer), and makes invisible characters (combining accents) and look-alike
characters (ε/ϵ, `|`/`∣`, `⋅`/`·`) impossible to review. Rewrite the tables as explicit collection initializers with
exactly the same contents.

## 2. Requirements

- R1: Every table in `LatexSymbols` has exactly the same entries (keys and values, code point for code point) as before.
- R2: No table is built by splitting or concatenating strings at run time; each entry is written as its own key/value
  (dictionaries) or element (sets) in a collection initializer.
- R3: Characters that cannot be reviewed visually are written as `\uXXXX` escapes: combining marks (all `Accents`
  values), and characters that look like another character in the same table or like ASCII (see 6. for the rule).
- R4: The parser's behavior is unchanged.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

None. `LatexSymbols` is `internal`; no public type or member changes.

### 3.2 Behavioral contract

- Unchanged: every conversion result and every exception of `LatexInputReader`, `OmmlConverter`, `FlatOpcPackage`.
- Member names and types of `LatexSymbols` stay as they are (`IReadOnlyDictionary<string, string>` for `Characters`,
  `Nary`, `Accents`; `HashSet<string>` for the sets), so `LatexParser` is not touched.
- Comparers: dictionaries and sets use `StringComparer.Ordinal` explicitly (same behavior as the current default
  comparer for `string`, now stated).
- Thread safety / lifetime: static readonly tables initialized once, read-only after initialization (unchanged).

### 3.3 Structure

- Only `CorrectEqn.Core/LatexSymbols.cs` changes. The `Build` helper is removed.

## 4. Constraints

- Compatibility: net472, LangVersion 14 (collection expressions and target-typed `new` are available).
- Dependencies: none added.
- Do not modify: `LatexParser.cs` and every other file except `LatexSymbols.cs`.
- Conventions: `.editorconfig`; English comments. `dotnet format --verify-no-changes --severity info` must pass.
- Design rules: `docs/DEVELOPMENT.md` has no rules yet.

## 5. Non-goals

- Changing any mapping (even ones that look questionable, e.g. `\epsilon` → U+03F5, `\vert` → U+007C).
- Removing the duplication between `Relations` and the arrow/relation keys of `Characters`.
- `LatexParser`'s own string allocations (e.g. `token.Substring(1)`, the inline delimiter/relation literals).
- Adding new commands or tests that duplicate the tables.

## 6. Implementation freedom

- Grouping and ordering of entries, and section comments (e.g. "Greek", "Relations").
- Initializer syntax (`new Dictionary<string, string>(StringComparer.Ordinal) { ["alpha"] = "α", ... }` or
  `{ { "alpha", "α" } }`; `new HashSet<string>(StringComparer.Ordinal) { ... }`).
- Escape rule for R3, at minimum: all combining marks; `\epsilon`/`\varepsilon`, `\phi`/`\varphi`, `\theta`/`\vartheta`
  pairs; `\mid` (U+2223), `\vert`-family U+007C and `\Vert`-family U+2016; `\cdot` (U+22C5); `\ast` (U+2217);
  `\emptyset`/`\varnothing`; `\setminus` (U+2216); `\perp` (U+27C2). A trailing comment may show the glyph or the
  Unicode name.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Dump every `LatexSymbols` table (via reflection, sorted by key, values as code points) from the build before and after the change | The two dumps are identical | R1 | Automated by Claude during validation (script outside the repository; not committed) |
| A2 | `LatexSymbols.cs` after the change | Contains no `Split`, no `Build`, no string concatenation in table definitions; each entry is its own initializer element | R2 | Review |
| A3 | `LatexSymbols.cs` after the change | Every `Accents` value and every character listed in 6. is written as a `\uXXXX` escape | R3 | Review |
| A4 | Existing test suite (133 tests) | All pass, unchanged | R4 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A1 (table dump comparison) run by Claude.

## 9. Open questions

- None.
