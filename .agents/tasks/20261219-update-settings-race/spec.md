# Keep every member of update.json when several instances write it

- Status: Approved
- Task ID: 20261219-update-settings-race
- Branch: agents/update-settings-race
- Issue: #5

---

## 1. Objective

`UpdateSettings` loses members of `update.json` when separate instances (in production: separate Word processes)
read and write it at the same time, or when another program holds the file open. `checkAtStartup` can then silently
return to its default. `UpdateSettingsTests.IndependentWritersAndReaderKeepCompleteJsonAndCleanTemporaryFiles` fails
intermittently because of it (issue #5). Success: no write ever drops a member that another write did not change, the
file never disappears, and the race test passes on every run.

## 2. Requirements

- R1: Reads and writes of the same settings file are serialized across `UpdateSettings` instances and across processes
  of the same user session. A getter never observes a state that exists only in the middle of another instance's write.
- R2: A setter writes only after it has read the current file completely, or found that the file does not exist.
  When the file exists but cannot be read, the setter does not write (a write failure, see 3.2).
- R3: When the replace fails after Windows has already renamed `update.json` to the backup name, the backup is moved
  back to `update.json` before the write fails.
- R4: Everything else in the current contract is unchanged: defaults, invalid content, member types, unique temporary
  files, no leftover files, which setter throws.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change to the public surface of `CorrectEqn.Update`:

```csharp
public sealed class UpdateSettings
{
    public UpdateSettings(string filePath);
    public static UpdateSettings Default { get; }
    public string FilePath { get; }
    public bool CheckAtStartup { get; set; }      // setter throws UpdateException when the write fails (unchanged)
    public DateTime? LastCheckUtc { get; set; }   // write failures ignored (unchanged)
    public Version? LatestVersion { get; set; }   // write failures ignored (unchanged)
}
```

### 3.2 Behavioral contract

This replaces the cross-process paragraph of task 20261211-update-check, spec 3.2 ("Across processes … there is
deliberately no locking …"). Everything else in that spec stays in force.

- Cross-process lock: every getter and every setter holds a named mutex for the whole operation (for a setter: read,
  write of the temporary file, replace, clean-up).
  - Name: `Local\CorrectEqn.UpdateSettings.` followed by the SHA-256 of
    `Path.GetFullPath(FilePath).ToUpperInvariant()` encoded as UTF-8, written as 64 upper-case hexadecimal digits
    without separators. All instances on the same path in the same Windows session use the same mutex, whatever
    spelling of the path they were given. The name is a contract between add-in versions: do not change it.
  - Wait: at most 5 seconds. A wait that times out is a failure of that operation: a getter returns its default, a
    setter fails (3.2 Exceptions).
  - `AbandonedMutexException` (the owner exited while holding it) counts as acquiring the mutex; the operation
    proceeds.
  - The per-instance lock stays as well (the mutex is not the only guard within one process).
- Reading:
  - File not found (`FileNotFoundException`, `DirectoryNotFoundException`): the members have their defaults; a setter
    starts from an empty set of members.
  - File read completely, but its content is not a JSON object (not JSON, `[]`, empty, …): as today, defaults; a setter
    starts from an empty set of members and so rewrites the file (A19 of task 20261211-update-check).
  - Any other failure while opening or reading the file (sharing violation, access denied, I/O error, path is a
    directory): a getter returns its default; a setter fails without writing.
  - Reads keep `FileShare.ReadWrite | FileShare.Delete`.
- Replace: unchanged (temporary file `update.json.<new GUID>.tmp`, backup `<temporary>.bak`, `File.Replace` when
  `update.json` exists, `File.Move` otherwise). When `File.Replace` throws and afterwards `update.json` does not exist
  but the backup does, the backup is moved to `update.json` (best effort; a failure of that move is ignored), and the
  write fails. The temporary file and the backup are then deleted as today (best effort).
- Exceptions: a failed write (any of the cases above, including the mutex timeout) throws
  `UpdateException("Could not write the update settings.", inner)` from the `CheckAtStartup` setter, and nothing from
  the other setters. Getters never throw.
- Thread safety: any instance may be used from any thread. A mutex is released on the thread that acquired it.
  The add-in's use (single `Default` instance, UI thread and a thread-pool thread) is unchanged. A setter or getter on
  Word's UI thread can wait up to 5 seconds while another process holds the mutex; this happens only when another
  process is in the middle of a settings operation (milliseconds) or stuck.
- Ownership / lifetime: the class stays non-`IDisposable`. No mutex handle stays owned between calls.
- Null / empty: unchanged.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Update`, file `CorrectEqn.Update/UpdateSettings.cs` only.
- Relationship to existing code: `CorrectEqn/UpdateCommand.cs` uses `UpdateSettings.Default` and is not changed.
- README changes: none (no user-visible behaviour changes besides settings no longer being lost).

## 4. Constraints

- Compatibility: no public API change; `update.json` format unchanged (members `checkAtStartup`, `lastCheckUtc`,
  `latestVersion`, same serializer settings). Target `net472`, C# 14, nullable enabled.
- Dependencies: BCL only (`System.Threading.Mutex`, `System.Security.Cryptography.SHA256`). `CorrectEqn.Update`
  must not reference Office or VSTO assemblies. Tests use xUnit only.
- Do not modify: `CorrectEqn/` (the add-in), `README.md`, `README.ja.md`, the other files of `CorrectEqn.Update`,
  generated files (`ThisAddIn.Designer.*`, `Properties/*`), the signing settings in `CorrectEqn.csproj`.
- Conventions: follow `.editorconfig`; `dotnet format --verify-no-changes --severity info` must pass. Code and comments
  in English.
- Existing tests whose expectations change: a prototype of this design (scratch, not committed) passed all 71 tests of
  `CorrectEqn.Update.Tests` unchanged. This task changes only
  `UpdateSettingsTests.IndependentWritersAndReaderKeepCompleteJsonAndCleanTemporaryFiles` (made stricter, A1) and adds
  tests; all other tests pass unchanged.

## 5. Non-goals

- No change to `UpdateCommand`, the ribbon, the schedule, or the release and installation code.
- No retry loops for reads or writes beyond the mutex wait.
- No migration of `update.json`, no new members, no change to the file location.
- No refactoring of `UpdateSettings` beyond what the lock and the read rules need (keep the getters' parsing as it is).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Whether the mutex is created per operation or kept per instance (as long as no ownership is held between calls),
  and how the name is computed and cached.
- How reading is split into "read the bytes" and "parse", as long as the cases of 3.2 Reading are distinguished.
- Private helper names and structure.
- How the tests hold the file or the mutex (a helper thread is needed for the mutex, since a mutex is owned per
  thread).

## 7. Acceptance criteria

All cases are in `CorrectEqn.Update.Tests/UpdateSettingsTests.cs`. "Path" means `<fresh temporary folder>\settings\update.json`
as in the existing tests.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Change the existing `IndependentWritersAndReaderKeepCompleteJsonAndCleanTemporaryFiles`: keep its setup (first writes LastCheckUtc `Now` and LatestVersion 1.8.0, then two writer instances write (`Now`, 1.8.0) and (`Now`+1 h, 1.9.0) 200 times each in parallel with a reader instance reading 400 times), and make the reader assert on **every** read: CheckAtStartup is true, LastCheckUtc is `Now` or `Now`+1 h, LatestVersion is 1.8.0 or 1.9.0 | Every reader assertion holds; afterwards the file parses as JSON, a new instance reads one of the written values for each member, and the folder holds only `update.json`. (This stricter test failed 10 of 10 runs on the current code and passed 10 of 10 on the prototype.) | R1, R4 | Automated |
| A2 | Set CheckAtStartup false, LastCheckUtc `Now`, LatestVersion 1.8.0 on the path; save the file's bytes. Open the file from the test with `FileAccess.Read, FileShare.Delete` and, while it is open: read the three getters; set LastCheckUtc `Now`+1 h; set LatestVersion 1.9.0; set CheckAtStartup true. Close the file | While open: the getters return the defaults (true, null, null); the LastCheckUtc and LatestVersion setters do not throw; the CheckAtStartup setter throws `UpdateException`. After closing: the file's bytes equal the saved bytes; the folder holds only `update.json`. (The current code overwrites the file from defaults here.) | R2, 3.2 | Automated |
| A3 | Set CheckAtStartup false, LastCheckUtc `Now` on the path; save the file's bytes. On a helper thread, create and acquire the mutex with the name defined in 3.2 for the path, computed in the test from `Path.GetFullPath(path).ToUpperInvariant()`, and keep it until signalled. Meanwhile, on the test thread, through a **new** instance whose path is the same path spelled in lower case: read CheckAtStartup, then set CheckAtStartup true, measuring the time of each. Then signal the helper thread to release the mutex and join it | The getter returns true (default) and the setter throws `UpdateException`; each call takes at least 4.5 s and at most 15 s; after the release, the file's bytes equal the saved bytes and a new instance reads CheckAtStartup false | 3.2 (name, wait, case-insensitive path) | Automated |
| A4 | On a helper thread, acquire the mutex of A3's name for the path and let the thread end without releasing it. Then set CheckAtStartup false on the path and read it through a new instance | The setter does not throw (abandoned mutex counts as acquired); the new instance reads false | 3.2 (abandoned) | Automated |
| A5 | Existing tests `SettingsPersistAcrossInstancesWithoutLosingOtherMembers`, `InvalidSettingsDefaultAndCanBeRewritten` (all rows), `WrongMemberTypeDoesNotDiscardValidMembers`, `FailedWritesHaveSpecifiedErrorsAndCleanTemporaryFiles` | Pass unchanged | R4 | Automated |
| A6 | Restore after a partly failed replace (R3) | Reviewed in the diff: when `File.Replace` throws, the code moves `<temporary>.bak` to `update.json` if `update.json` does not exist and the backup does, before the write fails, and the clean-up still deletes both. Not automated: no outside handle on `update.json` or on the temporary file makes `File.Replace` fail after the rename (probed 2026-12-19: holders with ReadWrite, Read, ReadWrite+Delete sharing, and a read-only attribute all fail before the rename or not at all); it occurred only between two concurrent replaces, which R1 now excludes | R3 | Review |

A2–A4 passed against the prototype (A3 and A4 together take about 10 s); A2 fails on the current code.

No manual checks: the add-in code does not change, and the add-in calls the same public members.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then run `UpdateSettingsTests` alone 30 times in a row
(`dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release --no-build --filter "FullyQualifiedName~UpdateSettingsTests"`);
every run must pass.

## 9. Open questions

-
