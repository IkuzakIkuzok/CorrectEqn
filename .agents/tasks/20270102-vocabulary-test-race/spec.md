# Run the vocabulary cache tests apart from other test classes (issue #99)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20270102-vocabulary-test-race
- Branch: agents/vocabulary-test-race

---

## 1. Objective

`LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions` (K2 of task 20261225-vocabulary-cache) fails now
and then in a full run of `CorrectEqn.Core.Tests` and passes alone (issue #99). `LatexVocabulary.Build` keeps one
process-wide entry, and K2 asserts that two calls with equivalent macros return the same instance. xUnit runs test
classes in parallel, and since 2026-12-27 three other classes call `Build(LatexMacros.Empty)`
(`AmsmathNameTests`, `MathCompTests`, `StrutAndRootPositionTests`); a call of theirs between K2's two calls replaces
the entry, and K2's second call returns a new instance. After this task the tests that assert which instance `Build`
returns run when no other test class runs, so the full suite passes whatever the other classes call.

Held-off items and notes of earlier specs this task resolves (Later notes are added only after verification):

- `20261225-vocabulary-cache`, §7, the paragraph after the table, "The cache is process-wide. xUnit runs the tests of
  one class one after another but different classes in parallel, so every test that calls `Build` stays in
  `LatexCompletionTests` (today the only class that calls it), …": the rule no longer holds (three classes call
  `Build`), and after this task it is no longer needed.
- `20270101-amsmath-dots`, §4, "Existing tests whose expectations change": "one earlier run failed
  `LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions` with `Assert.Same` and passed on rerun,
  unrelated to this change".
- `20270102-amsmath-stacks`, §4, "Existing tests whose expectations change": "(`LatexCompletionTests.ReusesVocabularyForEquivalentMacroDefinitions`
  failed once in one full run … not part of this task.)".

## 2. Requirements

- R1: The tests of `LatexCompletionTests` do not run while a test of another class runs, so a `Build` call of another
  class cannot fall between two calls of one of its tests (3.2).
- R2: The product code, the assertions of every test, and the other test classes do not change.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No change. The change is in `CorrectEqn.Core.Tests` only.

### 3.2 Behavioral contract

- A new xUnit collection definition in `CorrectEqn.Core.Tests/Editor/VocabularyCacheCollection.cs`: a public sealed
  class `VocabularyCacheCollection` with `[CollectionDefinition(Name, DisableParallelization = true)]` and
  `public const string Name = "LatexVocabulary cache";`, with a short comment that says why (`Build` keeps one
  process-wide entry; tests that assert which instance it returns run in this collection, which xUnit runs alone,
  after the parallel collections).
- `LatexCompletionTests` gets `[Collection(VocabularyCacheCollection.Name)]`. Its tests, their order within the class
  and their assertions are unchanged.
- xUnit 2.9.3 (the version the test project uses) runs a collection with `DisableParallelization = true` after all
  parallel collections have finished, with no other collection at the same time (`probes/results.txt`, probe 5: two
  ordinary classes overlap, and a class in the new collection starts after both have ended, in two runs). So the 43
  tests of `LatexCompletionTests` (0.85 s alone) run after the rest of the suite; the other classes keep their own
  collections and run in parallel as today.
- Thread safety of `LatexVocabulary` is not in question: `Build` holds its lock; only the instance-identity assertions
  of K1–K3 depend on what ran between two calls.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core.Tests`, namespace `CorrectEqn.Core.Tests.Editor`.
- Files: the new `VocabularyCacheCollection.cs` and one attribute line in `LatexCompletionTests.cs`
  (`probes/prototype.diff.txt` shows the whole change).
- README and docs: no change.

## 4. Constraints

- **Compatibility:** test project only; net472; no package added (the attribute is xUnit's).
- **Do not modify:** `CorrectEqn.Core` (in particular `LatexVocabulary` and its single-entry cache, which task
  20261225-vocabulary-cache defined: R2 there, and K3 asserts it), the other test classes (`AmsmathNameTests`,
  `MathCompTests`, `StrutAndRootPositionTests` keep their `Build` calls), the xUnit runner settings (the test project
  has no `xunit.runner.json` and no assembly-level `CollectionBehavior`; none is added) and the test project file,
  past specs, `docs/`.
- **Conventions:** `.editorconfig` and the analyzers (`dotnet format --verify-no-changes --severity info` passes);
  code and comments in English; new file with CRLF line endings like the other test files.
- **Design rules** (from DEVELOPMENT.md): "tests use xUnit only".
- **Existing tests whose expectations change:** none. The full Core suite with the prototype: 7607 of 7607 passed,
  twice (36 s; main 35 s). All tests pass unchanged.

## 5. Non-goals

- Changing the vocabulary cache (keeping the empty vocabulary apart, more than one entry, per-instance caches).
- Moving the `Build` calls of the other classes, or putting those classes into the new collection.
- Disabling parallel test execution for the whole assembly.
- A permanent stress test (see 9, Q1).
- The duplicate test IDs xUnit reports for `BookmarkNameReferenceTests.DecodesFixedNamesAsBefore`.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- The wording of the comment in the new file.

## 7. Acceptance criteria

Expected values come from `probes/results.txt` (runs on main 204974c and on main with `probes/prototype.diff.txt`,
2027-01-02).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| T1 | `probes/stress.cs.txt` copied to `CorrectEqn.Core.Tests/Editor/TempVocabularyStress.cs` (a test of its own class that calls `LatexVocabulary.Build(LatexMacros.Empty)` for 3 s), then the T1 commands below; the file deleted afterwards | every run: 44 passed, 0 failed (main: 3 of 3 runs fail `ReusesVocabularyForEquivalentMacroDefinitions`) | R1 | Automated (Claude; the stress file is never committed) |
| T2 | The full Core suite | all tests pass, the same count as main (7607) | R2 | Automated |
| T3 | After the implementation is committed on the branch: `git diff --name-only main -- . ":(exclude).agents"`, then `git diff main -- CorrectEqn.Core.Tests/Editor/LatexCompletionTests.cs`, then `git show HEAD:CorrectEqn.Core.Tests/Editor/VocabularyCacheCollection.cs` | the first lists exactly `CorrectEqn.Core.Tests/Editor/LatexCompletionTests.cs` and `CorrectEqn.Core.Tests/Editor/VocabularyCacheCollection.cs`; the second adds only the `[Collection(VocabularyCacheCollection.Name)]` line, on `LatexCompletionTests`; the third declares, in namespace `CorrectEqn.Core.Tests.Editor`, the public sealed class `VocabularyCacheCollection` with `[CollectionDefinition(Name, DisableParallelization = true)]`, `public const string Name = "LatexVocabulary cache";` and the comment of 3.2 | R1, R2 | Automated (Claude) |

T1 commands (the Release build of the test project once, then the test run five times):

```sh
dotnet build CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release --no-build --filter "FullyQualifiedName~LatexCompletionTests|FullyQualifiedName~TempVocabularyStress"
```

No case adds a test to the repository: T1's stress file is temporary, and T2 and T3 check the existing suite and
the diff. Codex writes no new test (see 5 and 9, Q1).

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-ScratchTemplate.ps1
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Claude then runs T1 and T3. No Word checks: nothing the add-in or Word reads changes.

- Codex runs format and `dotnet test`. It runs nothing that needs MSBuild or Word.
- The block holds every command of DEVELOPMENT.md "Validation". Claude runs the rest with `TEMP` and `TMP` pointed at
  a folder that no Explorer window shows.

## 9. Open questions

None open. The question below was decided by the human (2027-01-02, as recommended):

- Q1, a permanent regression test: A, as the spec is written. A (recommended) keeps T1's stress class out of the repository: committed, it would
  spend 3 s of every run, and without the collection it fails only when the scheduler happens to overlap the classes
  (3 of 3 runs on this machine, not guaranteed elsewhere). B commits it, shorter, as a guard against someone removing
  the attribute. The spec is written for A: B also changes R2 (a new test class), 3.3 (a third file), 4 ("Existing
  tests": the count 7607 grows by one), 5 (the stress-test Non-goal), and T2, T3 and the note below the table in 7.
