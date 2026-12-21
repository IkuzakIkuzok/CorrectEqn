# Retry the update's folder renames and deletions after a transient failure

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-update-move-retry
- Branch: agents/update-move-retry

---

## 1. Objective

Issue #12. `Deployment.Install` (`CorrectEqn.Update/Deployment.cs`) renames and deletes folders once. When another
process briefly holds a file inside (an antivirus scanner or the search indexer reading a file just written), the call
fails, the update fails for no reason the user can act on, and a failure of the rollback rename `app.old` → `app`
leaves no `app` folder. Success: such a short hold only delays the operation; a failure that does not go away still
fails as today, after a bounded wait.

## 2. Requirements

- R1: Each folder rename and deletion that `Install` relies on (preparation, replacement, rollback) is retried after a
  failure that may be transient, for at most 20 retries 100 ms apart per operation.
- R2: Other failures are not retried and behave exactly as today (same exception, same message, same folders).
- R3: When the failure does not go away, the result is today's result for that failure (exception, message, folders).
- R4: docs/DEVELOPMENT.md says that these operations are retried.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No public change: `Deployment(string appDirectory)`, `AppDirectory`, `IsInstalledFrom`, `StagedVersion`, `Install`
and `UpdateException` keep their signatures and behaviour apart from 3.2. The primary constructor becomes an ordinary
class body, so that the tests can replace the wait and the rename:

```csharp
public sealed class Deployment
{
    public Deployment(string appDirectory) : this(appDirectory, Thread.Sleep, Directory.Move) { }

    // For the tests: sleep receives the delay in milliseconds; moveDirectory replaces every Directory.Move in Install.
    internal Deployment(string appDirectory, Action<int> sleep, Action<string, string> moveDirectory);

    public string AppDirectory { get; }   // Path.GetFullPath(appDirectory), as today

    // Runs the operation; after a transient failure, calls sleep(100) and runs it again, at most 20 times.
    private void Retry(Action operation);
}
```

`CorrectEqn.Update/CorrectEqn.Update.csproj` gains `<InternalsVisibleTo Include="CorrectEqn.Update.Tests" />` in its
own `<ItemGroup>` (as `CorrectEqn.Core.csproj` does). The assembly is not strong-named, so no key is needed.

### 3.2 Behavioral contract

- **Transient failure**: an `IOException` (or subclass) whose `HResult` is `unchecked((int)0x80070005)` (access
  denied) or `unchecked((int)0x80070020)` (sharing violation). No other exception is retried, in particular not
  `UnauthorizedAccessException`, `DirectoryNotFoundException` (0x80070003) or an `IOException` for an existing
  destination (0x800700B7).
  - Probe (`move-probe.ps1` in this folder, 2026-12-21): `Directory.Move` of a folder with an open file fails with
    `IOException` 0x80070005 whatever the file's share mode; `Directory.Delete(path, true)` fails with `IOException`
    0x80070020 when the file is open without delete sharing; both succeed once the file is closed.
  - These codes are not specific to a held file: a lasting permission problem that Windows reports as 0x80070005 is
    retried too, and fails as today after the 20 retries.
- **Retry**: after a transient failure the operation calls `sleep(100)` and runs again, up to 20 retries (21 attempts).
  When the last attempt fails, its exception propagates unchanged, so the existing handling in `Install` sees the same
  exception it sees today.
- **Operations retried** (each wrapped on its own, in today's order):
  1. `DeleteDirectory(staging)` and `DeleteDirectory(backup)` at the start;
  2. the move `this.AppDirectory` → `backup`;
  3. the move `staging` → `this.AppDirectory`;
  4. in the rollback, `DeleteDirectory(this.AppDirectory)` and the move `backup` → `this.AppDirectory`.
  All three moves go through `moveDirectory`. `backedUp` and `replaced` are set only after the wrapped move returns.
- **Not retried**: the final best-effort `TryDeleteDirectory(staging)` / `TryDeleteDirectory(backup)`, extraction,
  digest, manifest and installer calls.
- Messages and exception types are unchanged: a lasting failure of step 2 gives
  `UpdateException("Could not install the update package.")` with the `IOException` as inner exception; a lasting
  failure of the rollback move gives `UpdateException("The update failed and the installation folder could not be
  restored.")` with an `AggregateException` as inner exception.
- **Time**: the manual update runs `Install` on Word's UI thread (`UpdateCommand.Check`, wait cursor shown). A failure
  that does not go away adds about 2 seconds per retried operation that meets it. Nothing else is shown.
- Thread safety, null handling: unchanged.

### 3.3 Structure

- `CorrectEqn.Update/Deployment.cs`: the constructors and fields of 3.1, `Retry` next to `DeleteDirectory`, the calls of
  3.2 wrapped in it. `using System.Threading;` added.
- `CorrectEqn.Update/CorrectEqn.Update.csproj`: the `InternalsVisibleTo` item.
- `CorrectEqn.Update.Tests/DeploymentTests.cs`: the tests of section 7.
- `docs/DEVELOPMENT.md`, section on how the updater works: after the sentence "An installer failure restores the old
  folder.", add: "Folder renames and deletions in the replacement and the rollback are retried up to 20 times, 100 ms apart,
  after an access-denied or sharing-violation error, as antivirus scanners cause by reading files just written."
- README, USAGE: no change.

## 4. Constraints

- Compatibility: `CorrectEqn.Update` is SDK-style `net472`, nullable enabled, BCL only, no Office reference.
- Dependencies: none new.
- Do not modify: `CorrectEqn/` (the add-in, including `UpdateCommand.cs`), `VstoInstaller.cs`, `UpdateException.cs`,
  the other update files, the public API of `Deployment`.
- Conventions: follow `.editorconfig`; `dotnet format` reports no changes; keep each file's encoding and line endings;
  code and comments in English.
- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Update` stays BCL only; an installer failure restores the old
  folder (this task makes the restore more robust, it does not change when it happens).
- Existing tests whose expectations change: none. A prototype of 3.1–3.2 (Claude, 2026-12-21, reverted) passed all
  77 Update tests unchanged.

## 5. Non-goals

- Recovering after an interrupted or failed update (which version a leftover `app` / `app.old` holds, restoring it at
  the next update): issue #13.
- Retrying the final cleanup, extraction, downloads or the installer.
- Changing messages or showing progress during the wait.
- Any change to the add-in, the update check or the settings file.
- Refactoring `Install` beyond the listed calls.

## 6. Implementation freedom

- The helper's exact shape (loop, exception filter), as long as 3.2 holds.
- Test helper names and layout, within the rules of section 7.

## 7. Acceptance criteria

Words used below (all tests construct `new Deployment(this.App, sleep, move)`):

- **hold** a file: open it with `new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read)`; the test
  closes every held stream before it ends, in `finally`.
- **releasing sleep**: a `sleep` delegate that counts its calls and closes the held stream (if any) on each call.
  **Counting sleep**: counts its calls and closes nothing.
- **real move**: `move` is `Directory.Move`, except where a row says otherwise.
- "original files": `Snapshot()` of `app` after `CreateOld()`; "package files": the `app/` entries of `Contents()`.
  `AssertFiles` (existing) also checks that `app.new` and `app.old` are absent.

Rows A1–A5 hold a real file, so each failure is the error Windows itself returns. Expected values are from the
prototype run of 2026-12-21 (Claude, reverted). The same rows run against today's `Install` (retry count 0) all
failed: A1–A3 gave `Could not install the update package.` without calling the installer; A4–A5 gave
`The update failed and the installation folder could not be restored.`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `CreateOld()`; create `app.new/leftover` and hold it; releasing sleep; installer returns 0 | No exception; sleep called once; installer called once; `AssertFiles(package files)` | R1 (step 1) | Automated |
| A2 | `CreateOld()`; hold `app/old.txt`; releasing sleep; installer returns 0 | As A1 | R1 (step 2) | Automated |
| A3 | `CreateOld()`; `move` holds `app.new/setup.exe` the first time it is called with source `app.new`, then calls `Directory.Move`; releasing sleep; installer returns 0 | As A1 | R1 (step 3, the rename that failed in #12) | Automated |
| A4 | `CreateOld()`; releasing sleep; installer holds `app/setup.exe` (a package file) and returns -300 | `UpdateException` with message `VSTOInstaller exited with code -300.`; sleep called once; installer called once; `AssertFiles(original files)` | R1 (step 4, delete) | Automated |
| A5 | `CreateOld()`; releasing sleep; installer holds `app.old/old.txt` and returns -300 | As A4 | R1 (step 4, move) | Automated |
| A6 | `CreateOld()`; hold `app/old.txt`; counting sleep; installer counts calls and returns 0 | `UpdateException` with message `Could not install the update package.` and an `IOException` as `InnerException`; sleep called 20 times, each with 100; installer not called; after the stream is closed, `AssertFiles(original files)` | R1, R3 | Automated |
| A7 | `CreateOld()`; counting sleep; installer holds `app.old/old.txt` and returns -300 | `UpdateException` with message `The update failed and the installation folder could not be restored.` and an `AggregateException` as `InnerException`; sleep called 20 times; `app` and `app.new` do not exist; after the stream is closed, `app.old` holds exactly the original files | R3 | Automated |
| A8 | `CreateOld()`; counting sleep; `move` throws, for source `app` and destination `app.old`, each of: `new IOException("exists", unchecked((int)0x800700B7))`, `new DirectoryNotFoundException()`, `new UnauthorizedAccessException()` (one test case each) | `UpdateException` with message `Could not install the update package.` and that exception as `InnerException`; sleep never called; installer not called; `AssertFiles(original files)` | R2 | Automated |
| A9 | All existing Update tests | Pass unchanged (77 before this task) | R2 | Automated |
| A10 | Four `dotnet test CorrectEqn.Update.Tests` processes at once, eight times (the reproduction in issue #12), judged by each process's exit code | 0 of 32 processes fail (main 9398d0e: 2 of 32 failed; prototype: 0 of 32) | R1 | Automated (Claude, script below) |
| A11 | `Deployment.cs` | Exactly the calls of 3.2 are wrapped; the filter is the one of 3.2; the final cleanup is unchanged; the public constructor passes `Thread.Sleep` and `Directory.Move` | R1, R2 | Review (Claude) |
| A12 | docs/DEVELOPMENT.md, csproj | The sentence and the item of 3.1 and 3.3 | R4 | Review (Claude) |

A10 script (Git Bash, from the repository root, after the Release build):

```sh
failed=0
for i in $(seq 1 8); do
  pids=()
  for j in 1 2 3 4; do
    dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release --no-build > p$i-$j.txt 2>&1 &
    pids+=($!)
  done
  for p in "${pids[@]}"; do wait "$p" || failed=$((failed+1)); done
done
echo "failed runs: $failed of 32"
test "$failed" -eq 0
```

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then the A10 script. No manual check in Word: a held file cannot be produced on demand there, and A1–A7 run
`Install` itself on real folders with real held files.

## 9. Open questions

-
