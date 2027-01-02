# Cache the editor's completion vocabulary

- Status: Approved
- Task ID: 20261225-vocabulary-cache
- Branch: agents/vocabulary-cache

---

## 1. Objective

`LatexVocabulary.Build` (20261225-editor-completion) runs every time a LaTeX editor window opens. It gathers the
candidates (the symbol tables and Core's string literals) and probes each one with the converter. The candidates
depend only on the Core assembly; the probe results depend on the macros, and the macro file is usually the same from
one editor window to the next. Both can be kept instead of recomputed.

Measured, 2026-12-25 (main 0125d2e, Release Core, one PowerShell process): gathering the candidates 41 ms the first
time and 2 ms afterwards; `Build(LatexMacros.Empty)` 138 ms the first time and 88 ms the second; with one macro
101 ms. The macro file is parsed anew for every window (`MacroFile.TryLoad` → `LatexMacros.Parse`), so two windows get
different `LatexMacros` instances with the same definitions (`DefinesSameAs` true). Macros can redefine a built-in
name (`\renewcommand\alpha{x}` parses), so the vocabulary must be keyed by the macros.

## 2. Requirements

- R1: The candidates from the symbol tables and Core's string literals are gathered at most once per process.
- R2: `Build` returns the vocabulary it built last when the macros define the same as the macros it was built with;
  otherwise it builds a new one and keeps that instead.
- R3: The vocabulary's content is unchanged for every input (same names, same order).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change. `LatexVocabulary.Build(LatexMacros macros)` keeps its signature; its documentation comment says that it
may return the same instance for macros that define the same (`DefinesSameAs`).

### 3.2 Behavioral contract

- **Candidates.** The filtered, de-duplicated, ordinal-sorted candidates of (a) and (b) of 20261225-editor-completion
  3.2 (without the macro names) are computed on first use and kept for the life of the process (a thread-safe lazy
  value). The macro names (c) are added per `Build` call, as today, then filtered the same way.
- **Last vocabulary.** `Build` keeps one entry: the macros it last built with and the result. Under a lock:
  - when there is an entry and (`ReferenceEquals(macros, entry.Macros)` or `macros.DefinesSameAs(entry.Macros)`), it
    returns `entry.Vocabulary` (the same instance);
  - otherwise it builds, stores `(macros, result)` as the entry and returns the result.
  The build itself runs inside the lock, so two concurrent calls with the same definitions build once.
- **Failures.** An exception from gathering or building propagates as today and is not stored: neither the lazy
  candidates nor the entry keep a failure (the next call tries again). For the lazy value this means a
  `Lazy<T>` mode that does not cache exceptions (`LazyThreadSafetyMode.PublicationOnly`), or an equivalent.
- **Content.** The vocabulary is exactly what `Build` returns today for the same macros (R3).
- Thread safety: `Build` may be called from any thread; `LatexVocabulary` stays immutable.

### 3.3 Structure

- `CorrectEqn.Core/Editor/LatexVocabulary.cs` only.
- `CorrectEqn.Core.Tests/Editor/LatexCompletionTests.cs`: the new cases of section 7.
- Documentation: none (`docs/DEVELOPMENT.md`'s row for `LatexVocabulary.cs` already says what it does).

## 4. Constraints

- Compatibility: Core net472 BCL only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments.
- Existing tests whose expectations change: none (V1–V5, C1–C7, A1–A3 keep their values; R3).

## 5. Non-goals

- Keeping more than one vocabulary; building it before the first editor window opens; caching in the add-in.
- The suggestions' cache (`LatexSuggestions`), which keys by reference and is not changed.

## 6. Implementation freedom

- Names and shapes of the private fields; how the test reaches the candidates (internal access is allowed through the
  existing `InternalsVisibleTo`).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| K1 | `Build(LatexMacros.Empty)` twice | the same instance | R2 | Automated |
| K2 | `Build(Parse(@"\newcommand\myop{x}"))`, then `Build` of a second `Parse` of the same text (a different instance, `DefinesSameAs` true) | the same instance; `myop` in its commands | R2 | Automated |
| K3 | `Build(Empty)`, `Build(Parse(@"\newcommand\myop{x}"))`, `Build(Empty)` | the first and third results are different instances with equal `Commands` and `Environments`; the second has `myop`, the third does not | R2, R3 | Automated |
| K4 | the candidates read twice through the internal member that holds them | the same instance | R1 | Automated |
| K5 | existing V1–V5, C1–C7, A1–A3 | unchanged and passing | R3 | Automated |

The cache is process-wide. xUnit runs the tests of one class one after another but different classes in parallel, so
every test that calls `Build` stays in `LatexCompletionTests` (today the only class that calls it), and K1–K3 assert
only what holds whichever of that class's tests ran before (each sequence starts with its own first `Build` call).

**Later note (2027-01-02)**: Other test classes now call `Build`; `LatexCompletionTests` runs in a non-parallel xUnit collection instead, in task 20270102-vocabulary-test-race (issue #99).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No Word check and no manual case: nothing observable in Word or in the editor changes except the time before the list
is available.

## 9. Open questions

- (none)
