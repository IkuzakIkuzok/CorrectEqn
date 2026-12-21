# Decide an installer failure by the installed version, and never touch the folders while VSTOInstaller runs

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-update-installer-result
- Branch: agents/update-installer-result

---

## 1. Objective

Issue #15. When VSTOInstaller reports a failure, `Deployment.Install` rolls back: it deletes the new `app` and puts
`app.old` back. If the installer had in fact installed the new version, `app` is then older than the installation,
and VSTO's next check downgrades the add-in silently. After the 120-second timeout the installer may still be running
and may still install from `app`, so a rollback then, or any folder change by a later update while it runs, can
leave `app` and the installation apart. Success: a non-zero exit code is judged by the installed version; a timeout,
or any other failure to confirm that a started installer exited, changes no folder; an installed version that cannot
be read keeps the new folder and any backup (the rule of #13: what cannot be confirmed is not deleted); and no update
changes a folder while a VSTOInstaller process runs.

## 2. Requirements

- R1: At the start of `Install`, when a VSTOInstaller process is running (or that cannot be determined), `Install`
  throws `UpdateException` and changes nothing; this comes before the recovery of #13.
- R2: When the installer returns a non-zero exit code and the installed version (Windows Apps entry) then equals the
  expected version, `Install` returns normally: `app` keeps the new version and `app.old` is deleted, as after exit
  code 0.
- R3: When the installer returns a non-zero exit code and the installed version is known and differs from the
  expected version, `Install` rolls back and throws exactly as today.
- R7: When the installer returns a non-zero exit code and the installed version is unknown (`installedVersion`
  returns null or throws), `Install` throws `UpdateException` and does not roll back: `app` (new version) and
  `app.old` (previous folder) are both kept.
- R4: When VSTOInstaller was started but its exit cannot be confirmed (it did not exit within 120 seconds, or waiting
  for it or reading its exit code threw), `Install` throws `UpdateException` and does not roll back: `app` (new
  version) and `app.old` (previous folder, when there was one) are both kept.
- R5: Every installer failure before VSTOInstaller started (not found, could not start), and any other exception
  thrown by `runInstaller`, rolls back and is reported exactly as today.
- R6: docs/DEVELOPMENT.md describes the rules.

(R7 was added after R6 when the human reviewed the draft; the numbers are kept.)

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.0 Facts this relies on

- The Windows Apps entry's `DisplayVersion` follows `VSTOInstaller /Silent /Install` (docs/WORD-BEHAVIOR.md, "The
  installation folder and VSTO's update check"); `InstalledVersion.Read` reads it (#13).
- Whether VSTOInstaller can return a non-zero exit code after installing was not checked; R2 covers it if it can.
- `Process.GetProcessesByName("VSTOInstaller")` finds a running `VSTOInstaller.exe` of the same user without
  elevation: probe of 2026-12-21 with a copy of `PING.EXE` named `VSTOInstaller.exe` (`-n 6 127.0.0.1`): the
  prototype's `IsRunning` gave `False` before, `True` during, `False` after.
- After a timeout (or another unconfirmed exit), `app` holds the new version (complete, it was just extracted and
  checked) and `app.old` the previous folder (none when there was no `app` before; the next update then proceeds as
  today). The next `Install` after VSTOInstaller has ended passes R1 and meets the recovery of #13, which
  then decides by the installed version: the new version installed → case 2 (`app.old` deleted); the old one still
  installed → case 3 (`app.old` restored); unknown → case 4 (stop, keep both). Until then VSTO's own check can only
  install the new version from `app` (an upgrade the user accepted), never an older one.
- `UpdateCommand.Check` does not call `Install` when `StagedVersion() >= release.Version` (it reports
  `UpdateAlreadyStaged`), so pressing the update button again after a timeout reaches `Install` only for a newer
  release. R1 protects that case and the automatic check of another Word instance.
- After R7 (non-zero exit code, installed version unknown) the folders are those after a timeout. The next `Install`
  meets the recovery of #13: when the entry can be read by then, it decides as above; when it still cannot, case 4
  stops with its reinstall message and keeps both folders.
- R3 rolls back whenever the installed version is known and is not the new one, also when it is neither the new nor
  the previous folder's version: the new `app` is then confirmed not to be installed, and the rollback restores the
  folders as they were before this update (today's behaviour).

### 3.1 Public API

```csharp
// CorrectEqn.Update/InstallerUnconfirmedException.cs (new): VSTOInstaller started, but its exit is not confirmed.
public sealed class InstallerUnconfirmedException : Exception
{
    // Message: "VSTOInstaller did not exit within 120 seconds."
    public InstallerUnconfirmedException();

    // Message: "Could not confirm that VSTOInstaller exited."; innerException as given.
    public InstallerUnconfirmedException(Exception innerException);
}

public static class VstoInstaller
{
    // True when a process named VSTOInstaller runs (Process.GetProcessesByName("VSTOInstaller").Length > 0);
    // disposes the Process objects. Exceptions propagate (Deployment counts them as "running").
    public static bool IsRunning();

    // Unchanged until Process.Start has returned a process (not found / could not start / an exception from
    // Process.Start: as today). From then on: WaitForInstaller decides, and its InstallerUnconfirmedException is not
    // wrapped in "Could not run VSTOInstaller.". Disposing the process stays as today (a `using`); an exception from
    // Dispose after WaitForInstaller returned is out of scope.
    public static int InstallSilently(string vstoPath);

    // For InstallSilently and the tests: waitForExit(120000) false → InstallerUnconfirmedException();
    // otherwise exitCode(). An exception from waitForExit or exitCode → InstallerUnconfirmedException(that exception).
    internal static int WaitForInstaller(Func<int, bool> waitForExit, Func<int> exitCode);
}

public sealed class Deployment
{
    public Deployment(string appDirectory)
        : this(appDirectory, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true),
               () => InstalledVersion.Read(Path.GetFullPath(appDirectory)), VstoInstaller.IsRunning) { }

    // For the tests; installerRunning replaces the process check.
    internal Deployment(string appDirectory, Action<int> sleep, Action<string, string> moveDirectory,
        Action<string> deleteDirectory, Func<Version?> installedVersion, Func<bool> installerRunning);

    // Signature unchanged.
    public void Install(byte[] package, string? sha256, Version expectedVersion, Func<string, int> runInstaller);
}
```

The existing internal constructor (five parameters) is replaced by this one; existing tests pass `() => false`.

### 3.2 Behavioral contract

**Start of `Install`**, after the argument checks and before `if (Directory.Exists(backup)) Recover(backup);`:

- `running` = `installerRunning()`; an exception from it counts as `true`.
- When `running`: throw `UpdateException` with the message
  `VSTOInstaller is running, so the update was stopped and nothing was changed. Update again after it has finished; if it does not finish, restart Windows first.`
  No folder is created, deleted or moved; `installedVersion` and the installer are not called; with or without
  `app.old`.

**After `runInstaller`** (today: `if (code != 0) throw new UpdateException($"VSTOInstaller exited with code {code}.");`):

| `runInstaller` | Then | Result |
|---|---|---|
| returns 0 | — | as today: success, `app.old` deleted (best effort) |
| returns non-zero | `installedVersion()` == `expectedVersion` | success exactly as for 0: no exception, `app` kept, `app.old` deleted (best effort), `app.new` deleted |
| returns non-zero | `installedVersion()` returns a version other than `expectedVersion` | as today: rollback, `UpdateException("VSTOInstaller exited with code <code>.")` |
| returns non-zero | `installedVersion()` returns null or throws | no rollback; throw `UpdateException` with the unknown-version message below and no inner exception; `app` and `app.old` kept as they are; `app.new` deleted (best effort, as today) |
| throws `InstallerUnconfirmedException` | — | no rollback; throw `UpdateException` with the unconfirmed-exit message below and the `InstallerUnconfirmedException` as inner exception; `app` and `app.old` (if any) kept as they are; `app.new` deleted (best effort, as today; it no longer exists after the replacement) |
| throws anything else | — | as today: rollback; an `UpdateException` is rethrown, any other exception wrapped in `Could not install the update package.` |

- `installedVersion` is called only after a non-zero exit code (once), never after 0 or an exception.
- Comparison: `Version` equality of the three-part versions (`InstalledVersion` and `expectedVersion` are both
  three-part).
- Unknown-version message (`<code>` as in the existing message):
  `VSTOInstaller exited with code <code>, and the installed version could not be confirmed, so the new installation folder and any backup were kept. If the next update stops too, reinstall CorrectEqn with install.cmd from the release zip.`
- Unconfirmed-exit message: the `InstallerUnconfirmedException`'s message, a space, then
  `The new installation folder and any backup were kept; the next update after VSTOInstaller has finished keeps the folder of the installed version.`
  For example
  `VSTOInstaller did not exit within 120 seconds. The new installation folder and any backup were kept; the next update after VSTOInstaller has finished keeps the folder of the installed version.`
- `UpdateCommand.Check` shows the new messages after `UpdateFailed` as for any `UpdateException`; the add-in does not
  change. All other messages and exceptions are unchanged.
- Thread safety: unchanged. The process check and the following folder steps are not atomic (see 5).

### 3.3 Structure

- `CorrectEqn.Update/InstallerUnconfirmedException.cs` (new), `CorrectEqn.Update/VstoInstaller.cs`,
  `CorrectEqn.Update/Deployment.cs`, `CorrectEqn.Update.Tests/DeploymentTests.cs`.
- New check script `tools/checks/Test-InstallerRunning.ps1` (Windows PowerShell 5.1, style of
  `Test-WindowIcon.ps1`): loads `CorrectEqn.Update\bin\<Configuration>\net472\CorrectEqn.Update.dll`
  (`-Configuration`, default `Release`), copies `%SystemRoot%\System32\PING.EXE` to a new temporary folder as
  `VSTOInstaller.exe`, and prints `PASS A11: ...` when `VstoInstaller.IsRunning()` is `False` before starting it,
  `True` while it runs (`-n 6 127.0.0.1`, hidden, checked after 1 second) and `False` after it exits; otherwise
  throws `A11: ...`. It stops only the process it started and deletes its folder. When `IsRunning()` is already `True`
  before the start, it throws `A11: a VSTOInstaller process is already running` without starting anything.
- docs/DEVELOPMENT.md, updater section: replace the sentence `An installer failure restores the old folder.` with
  `An installer failure restores the old folder only when the Windows Apps entry then names another known version; when it names the new version, the update counts as installed; when it cannot be read, or the installer's exit cannot be confirmed (it may still install from `app`), the new folder and any backup are kept.`
  and add after the sentence about the leftover `app.old` (#13):
  `While any VSTOInstaller process runs, an update stops before changing any folder.`
- docs/DEVELOPMENT.md file table: the `CorrectEqn.Update/Deployment.cs` row gains `InstallerUnconfirmedException.cs`;
  the tools table gains, after the `Test-DebugLog.ps1` row:
  `| `tools/checks/Test-InstallerRunning.ps1` | Checks that the updater detects a running process named VSTOInstaller |`
- README, USAGE: no change.

## 4. Constraints

- Compatibility: `CorrectEqn.Update` is SDK-style `net472`, nullable enabled, BCL only, no Office reference.
- Dependencies: none new.
- Do not modify: `CorrectEqn/` (the add-in), `InstalledVersion.cs`, `UpdateException.cs`, `Recover` and the other
  steps of `Install` not named in 3.2, the update settings and release files.
- Conventions: `.editorconfig`; `dotnet format` reports no changes; keep each file's encoding and line endings; new
  files as `Deployment.cs`; code and comments in English. Tracked files must not contain absolute local paths
  (the pre-commit hook rejects them): test paths stay under `Path.GetTempPath()`.
- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Update` stays BCL only; when the state cannot be confirmed, refuse
  and keep the folders rather than delete them (#13); the retry rules of #12 are unchanged.
- Existing tests whose expectations change (from a run of all 127 Update tests against a prototype of 3.1–3.2
  including R7, 2026-12-21, reverted): with `() => false` added as the last argument of the eight calls of the
  internal constructor (including `RecoveryDeployment`), four failed, because they test the rollback after exit code
  -300 with no installed version, which R7 now keeps: `InstallerFailureRestoresOriginalBytes(throws: False)`, the two
  cases of `HeldFileDelaysRollbackUntilReleased` and `PersistentHoldOnBackupLeavesOriginalFilesInBackupAfterTwentyRetries`.
  All 127 pass after these changes, which are the only ones allowed:
  - `() => false` added to the eight internal-constructor calls;
  - `HeldFileDelaysRollbackUntilReleased` and `PersistentHoldOnBackup…` pass `() => new Version(1, 7, 0)` instead of
    `() => null` as `installedVersion`;
  - `InstallerFailureRestoresOriginalBytes` (both cases) switches from the public constructor to the internal one with
    `Thread.Sleep`, real `Directory.Move`, `Directory.Delete(path, true)`, `() => new Version(1, 7, 0)` and
    `() => false`.
  Tests that use the public constructor otherwise keep it (it reads the real processes; a VSTOInstaller running
  during the test run would make them fail with the R1 message, which is accepted).

## 5. Non-goals

- Waiting longer for the installer, killing it, or changing the 120-second limit.
- A lock between the process check and the folder steps, or between Word instances (VSTO could start its own
  installer in between; an existing race, narrowed but not closed).
- Telling VSTOInstaller processes of CorrectEqn from those of other add-ins: any of them stops the update.
- Deleting a leftover `app.old` when no later update runs (after a timeout whose installation succeeded, `app.old`
  stays until the next update; harmless).
- Changing `Recover`, the add-in, its messages, or the release packaging.

## 6. Implementation freedom

- Private helpers inside `Deployment` and `VstoInstaller`, as long as 3.2 holds.
- Test helpers, within section 7.

## 7. Acceptance criteria

Words used below:

- **the package**: `CompletePackage` of the existing tests (a complete 1.8.0 folder under `app/`, `marker.txt`
  `package`); expected version 1.8.0.
- **the old folder**: `CreateOld()` of the existing tests (a complete 1.7.0 folder plus `old.txt`).
- `Deployment` is built with the internal constructor, real `Directory.Move` / `Directory.Delete(path, true)`, a
  sleep that waits with `Thread.Sleep` (as `RecoveryDeployment`), and `installedVersion` / `installerRunning` as given,
  each recording how often it is called.
- "kept" for a folder: after `Install`, it exists with exactly the files and bytes it had before.

Expected values of A1–A5, A7, A9, A15 and A16 come from two prototype runs of 2026-12-21 (`ProtoTests`, reverted)
with the same conditions on a minimal package; the messages are those of 3.2. A6's files are those of the existing
exit-0 tests; its call count, A8, A10 and A17 follow 3.1–3.2 directly (the prototype had only the timeout).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `app` = the old folder; no `app.old`; `installerRunning` returns true | `UpdateException` with the R1 message; `installedVersion` and the installer not called; `app` kept; no `app.old`, no `app.new` | R1 | Automated |
| A2 | As A1, but `installerRunning` throws `InvalidOperationException` | As A1 | R1 | Automated |
| A3 | `app` = the old folder; `app.old` holds only `marker.txt` `junk`; `installedVersion` returns 1.7.0; `installerRunning` returns true | As A1; `app.old` kept too (the recovery of #13 did not run: `installedVersion` not called) | R1 | Automated |
| A4 | `app` = the old folder; no `app.old`; installer returns -300; `installedVersion` returns 1.8.0 | No exception; `app` holds exactly the package's files; no `app.old`, no `app.new`; `installedVersion` called once | R2 | Automated |
| A5 | As A4, but `installedVersion` returns 1.7.0 | `UpdateException` `VSTOInstaller exited with code -300.` with no inner exception; `app` = the old folder kept; no `app.old`, no `app.new`; `installedVersion` called once | R3 | Automated |
| A6 | As A4, but the installer returns 0; `installedVersion` returns 1.7.0 | No exception; `app` holds the package; `installedVersion` not called | R2, R3 | Automated |
| A7 | `app` = the old folder; no `app.old`; the installer throws `new InstallerUnconfirmedException()`; also `new InstallerUnconfirmedException(new InvalidOperationException())` | `UpdateException` with the unconfirmed-exit message of 3.2 for that exception's message and that exception as inner exception (`Assert.Same`); `app` holds exactly the package's files; `app.old` holds exactly the old folder's files; no `app.new`; `installedVersion` not called | R4 | Automated |
| A8 | No `app` before; otherwise as A7 | As A7, except that there is no `app.old` | R4 | Automated |
| A9 | `app` = the old folder; the installer throws `new UpdateException("installer failure")`; `installedVersion` returns 1.8.0 | That `UpdateException` rethrown (`Assert.Same`); `app` = the old folder kept; no `app.old`, no `app.new`; `installedVersion` not called | R5 | Automated |
| A10 | `new InstallerUnconfirmedException().Message`; `new InstallerUnconfirmedException(e)` for `e = new InvalidOperationException()` | `VSTOInstaller did not exit within 120 seconds.`; `Could not confirm that VSTOInstaller exited.` with `InnerException` same as `e` | 3.1 | Automated |
| A17 | `VstoInstaller.WaitForInstaller`: (a) `waitForExit` returns true, `exitCode` returns -300; (b) `waitForExit` returns false; (c) `waitForExit` throws `e = new InvalidOperationException()`; (d) `waitForExit` returns true, `exitCode` throws `e = new InvalidOperationException()` | (a) returns -300, `waitForExit` called once with 120000; (b) `InstallerUnconfirmedException` with the 120-second message, `exitCode` not called; (c), (d) `InstallerUnconfirmedException` with `InnerException` same as `e` | R4 | Automated |
| A11 | `tools/checks/Test-InstallerRunning.ps1 -Configuration Release` after the Release build | Prints `PASS A11: ...`; exit code 0 | 3.1 | Automated (script, run by Claude) |
| A12 | Existing Update tests | Pass with only the change listed in section 4 | R3, R5 | Automated |
| A13 | `VstoInstaller.cs`, `Deployment.cs` | 3.1–3.2 as written: after `Process.Start` returned a process, only `WaitForInstaller` decides and its exception is not wrapped in `Could not run VSTOInstaller.`; the process check precedes `Recover`; the steps before `runInstaller` unchanged | R1–R5, R7 | Review (Claude) |
| A14 | docs/DEVELOPMENT.md | The sentences and rows of 3.3 | R6 | Review (Claude) |
| A15 | As A4, but `installedVersion` returns null; also throws `InvalidOperationException` | `UpdateException` with the unknown-version message for code -300 and no inner exception; `app` holds exactly the package's files; `app.old` holds exactly the old folder's files; no `app.new`; `installedVersion` called once | R7 | Automated |
| A16 | No `app` before; installer returns -300; `installedVersion` returns null | As A15, except that there is no `app.old` | R7 | Automated |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-InstallerRunning.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No UI tests and no Word checks: the add-in does not change.

## 9. Open questions

None. Decided on 2026-12-21: option B' (a timeout keeps both folders; no folder change while any VSTOInstaller
process runs; a non-zero exit code is judged by the installed version), and, from the human's review of the draft,
an unknown installed version after a non-zero exit code keeps both folders (R7) instead of rolling back, and any
failure to confirm the exit of a started VSTOInstaller counts as a timeout (R4).
