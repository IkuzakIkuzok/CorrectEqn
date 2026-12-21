# Keep the installed version's folder after an interrupted or failed update

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261221-update-recovery
- Branch: agents/update-recovery

---

## 1. Objective

Issue #13. After an update that failed or was interrupted, `%LOCALAPPDATA%\CorrectEqn` can hold an `app` that is
missing, broken or not installed, next to an `app.old` that holds the installed version. The next update deletes
`app.old` at its start, which can delete the only copy of the installed version. Success: the next update deletes
`app.old` only when the installed version is confirmed to be in `app`; it puts `app.old` back when that is the
installed version; and in every other case it stops and keeps everything.

## 2. Requirements

- R1: The installed version is read from the Windows Apps entry of this installation.
- R2: At the start of `Install`, when `app.old` exists, the installed version is known and `app` is a complete
  folder of it, `Install` continues as today (its first step deletes `app.old`).
- R3: Otherwise, when the installed version is known and `app.old` is a complete folder of it, `app.old` becomes
  `app` before anything else happens, then `Install` continues as today.
- R4: Otherwise, when `app.old` exists, `Install` throws `UpdateException` and changes nothing.
- R5: When putting `app.old` back fails, `Install` throws `UpdateException`, keeps `app.old`, and does nothing else.
- R6: Without `app.old`, `Install` behaves exactly as today.
- R7: "Complete" means that every file the two manifests list is present with the listed size and SHA-256.
- R8: docs/DEVELOPMENT.md describes the rule.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.0 What the probes showed (docs/WORD-BEHAVIOR.md, "The installation folder and VSTO's update check")

- Windows Apps has an entry under `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\<hash>` with
  `DisplayName` `CorrectEqn`, `DisplayVersion` (for example `1.17.102.0`) and `UninstallString`
  `c:\Program Files\Common Files\Microsoft Shared\VSTO\10.0\VSTOInstaller.exe /Uninstall file:///C:/Users/<user>/AppData/Local/CorrectEqn/app/CorrectEqn.vsto`
  (the executable path is not quoted). `DisplayVersion` follows `VSTOInstaller /Silent /Install` and VSTO's own
  updates.
- VSTO's check (every 7 days for releases) installs whatever complete version `app` holds, older or newer; with no
  `app`, or an `app` without `Application Files`, it keeps the installed version without a dialog.
- So a folder that is not the installed version is harmless to Word only while it is missing or broken; this task
  does not change what VSTO does meanwhile, it only stops the next update from losing the installed version.

### 3.1 API (all internal; no public change)

```csharp
// CorrectEqn.Update/InstalledVersion.cs
internal static class InstalledVersion
{
    // Reads HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\* (Registry.CurrentUser) and calls Find.
    // Returns null when the key cannot be read; never throws.
    internal static Version? Read(string appDirectory);

    // The version of the one entry whose UninstallString names <appDirectory>\CorrectEqn.vsto; null otherwise.
    internal static Version? Find(IEnumerable<(string? UninstallString, string? DisplayVersion)> entries, string appDirectory);
}

public sealed class Deployment
{
    public Deployment(string appDirectory)
        : this(appDirectory, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true),
               () => InstalledVersion.Read(Path.GetFullPath(appDirectory))) { }

    // For the tests; installedVersion replaces the registry read.
    internal Deployment(string appDirectory, Action<int> sleep, Action<string, string> moveDirectory,
        Action<string> deleteDirectory, Func<Version?> installedVersion);

    // The version of a complete deployment folder, or null (see "Complete folder" in 3.2). Internal for the tests.
    internal static Version? CompleteVersion(string folder);
}
```

The existing internal constructor (four parameters) is replaced by this one; the existing tests pass `() => null`
unless a case says otherwise.

### 3.2 Behavioral contract

**`InstalledVersion.Find`**: an entry matches when its `UninstallString` contains `/Uninstall` (ordinal, ignoring
case) followed by white space and a URI, the text after that white space up to the end (trimmed) parses as an
absolute file URI, and `Path.GetFullPath(uri.LocalPath)` equals `Path.Combine(appDirectory, "CorrectEqn.vsto")`
ignoring case (the comparison `IsInstalledFrom` uses). Its version: `DisplayVersion` parsed with `Version.TryParse`;
when that succeeds and `version.Build >= 0` (at least three parts; `Version.TryParse` also accepts `1.17`, whose
`ToString(3)` throws), reduced to three parts with `ReleaseFeed.ParseVersion(version.ToString(3))`, as `ReadVersion`
does for `StagedVersion`; otherwise the version does not parse. `Find` returns that version when exactly one entry
matches and its version parses; null when none or several match, or when the matching entry's version does not
parse. Null entries' fields are skipped. `DisplayName` is not used.

**`InstalledVersion.Read`**: enumerates the subkeys of the Uninstall key, reads `UninstallString` and
`DisplayVersion` as strings (other value kinds count as null), and returns `Find`'s result; any exception → null.

**Complete folder** (`CompleteVersion(folder)` returns the version that `StagedVersion` would read from
`<folder>\CorrectEqn.vsto`, with the same reader, when all of the following hold; otherwise, or on any error, null):

- Manifest formats, from the published 1.17.102 (probe of 2026-12-21, `artifacts/update-recovery/1.17.102`): both
  manifests list files as `dependency/dependentAssembly` elements (namespace `urn:schemas-microsoft-com:asm.v2`) with
  a `codebase` and a `size` attribute and a child `hash` holding `dsig:Transforms/dsig:Transform` with `Algorithm`
  `urn:schemas-microsoft-com:HashTransforms.Identity`, `dsig:DigestMethod` with `Algorithm`
  `http://www.w3.org/2000/09/xmldsig#sha256` and `dsig:DigestValue` (namespace `http://www.w3.org/2000/09/xmldsig#`).
  The digest is the Base64 SHA-256 of the file's bytes: all five listed files matched. The application manifest has
  21 `dependentAssembly` elements with `dependencyType="preRequisite"` and no `codebase` (the .NET Framework and
  Office assemblies), and no `file` element. The deployment manifest's `deployment` element has
  `mapFileExtensions="true"`, and the DLLs are on disk as `<codebase>.deploy`; the application manifest itself is
  stored under its own name.
- The deployment manifest `<folder>\CorrectEqn.vsto` has exactly one `dependentAssembly` with
  `dependencyType="install"` and a `codebase` (the application manifest), and it **checks** (below) relative to
  `<folder>`, without `.deploy`.
- Every `dependentAssembly` with a `codebase` and every `file` element (asm.v2, attribute `name`) in the application
  manifest **checks** relative to the application manifest's folder, with `.deploy` appended when the deployment
  manifest's `deployment` element has `mapFileExtensions="true"`.
- An entry **checks** when: its path, combined with the base folder and passed through `Path.GetFullPath`, lies inside
  `<folder>`; the file exists; its length equals the `size` attribute (an integer); its `hash` has only the identity
  transform (or no `dsig:Transforms`), the SHA-256 `DigestMethod`, and a `DigestValue` equal to the Base64 SHA-256 of
  the file's bytes. Any other transform or digest method, or a missing `size` or `hash`, fails the check.
- Signatures are not verified: the check tells a whole folder from a damaged or partly deleted one, not a genuine one
  from a forged one.

**At the start of `Install`** (after the argument checks, before today's first step), only when `app.old` exists:

1. `installed` = `installedVersion()`; an exception from it counts as null.
2. When `installed` is not null and `CompleteVersion(app) == installed`: nothing here; today's first step deletes
   `app.old`.
3. Otherwise, when `installed` is not null and `CompleteVersion(app.old) == installed`:
   `Retry(() => DeleteDirectory(app))`, then `Retry(() => moveDirectory(app.old, app))`. If either throws, `Install`
   throws `UpdateException("The previous installation folder could not be restored.")` with that exception as inner
   exception: `app.old` is kept, nothing is extracted, the installer is not called.
4. Otherwise `Install` throws `UpdateException` with the message
   `An earlier update did not finish, and the installed version could not be confirmed, so the update was stopped and the folder <full path of app.old> was kept. Reinstall CorrectEqn with install.cmd from the release zip, then update again.`
   and changes nothing (no folder is deleted, moved or created; the installer is not called).

After a reinstallation with `install.cmd`, `app` is a complete folder of the installed version, so the next update
meets case 2 and deletes `app.old`.

Cases (`installed` / `app` / `app.old` → result at the start of `Install`):

| How the folders came about | installed | `app` | `app.old` | Result |
|---|---|---|---|---|
| Normal state | V | complete V | none | nothing (no `app.old`) |
| Success; cleanup could not delete `app.old` | new | complete new | complete old | case 2: continue; `app.old` deleted |
| Word ended after VSTOInstaller succeeded, before cleanup | new | complete new | complete old | case 2 |
| Rollback: deleting the new `app` failed part-way | old | damaged new | complete old | case 3: `app.old` → `app` |
| Rollback: `app.old` → `app` failed | old | none | complete old | case 3 |
| Word ended before or during VSTOInstaller, after the replacement | old | complete new | complete old | case 3 |
| Word ended between the two moves | old | none | complete old | case 3 |
| Installed version unknown (no or several entries) | null | any | exists | case 4: stop, keep all |
| Neither folder is the installed version | V | not complete V | not complete V | case 4 |
| Installed version unknown, no `app.old` | null | any | none | nothing (as today) |

- Messages: the two new messages are those of cases 3 and 4; `UpdateCommand.Check` shows them after `UpdateFailed`
  as for any `UpdateException`. All other messages and exceptions are unchanged.
- Thread safety: unchanged (no lock between Word instances; see 5).

### 3.3 Structure

- `CorrectEqn.Update/InstalledVersion.cs` (new), `CorrectEqn.Update/Deployment.cs` (constructor, `CompleteVersion`,
  recovery), `CorrectEqn.Update.Tests/DeploymentTests.cs` and a new `CorrectEqn.Update.Tests/InstalledVersionTests.cs`.
- `docs/DEVELOPMENT.md`, updater section, after the retry sentence added by #12: "A leftover `app.old` is deleted
  only when the Windows Apps entry of this installation names a version that `app` holds completely (every file both
  manifests list, at its size and SHA-256); when `app.old` is that version instead, it is moved back to `app` first;
  otherwise the update stops and keeps both folders."
- docs/DEVELOPMENT.md file table: the `CorrectEqn.Update/Deployment.cs` row gains `InstalledVersion.cs`.
- README, USAGE: no change.

## 4. Constraints

- Compatibility: `CorrectEqn.Update` is SDK-style `net472`, nullable enabled, BCL only (`Microsoft.Win32.Registry` is
  part of the .NET Framework), no Office reference.
- Dependencies: none new.
- Do not modify: `CorrectEqn/` (the add-in), `VstoInstaller.cs`, `UpdateException.cs`, the update settings and
  release files, the public API of `Deployment`, today's steps of `Install` after the recovery.
- Conventions: `.editorconfig`; `dotnet format` reports no changes; keep each file's encoding and line endings; new
  files as `Deployment.cs`; code and comments in English.
- Design rules (docs/DEVELOPMENT.md): `CorrectEqn.Update` stays BCL only; the retry rules of #12 apply to the
  recovery's two operations.
- Existing tests whose expectations change (from a run of all 88 Update tests against the prototype of 3.1–3.2,
  2026-12-21, reverted): with `() => null` added to the six calls of the internal constructor, five failed, because
  they leave a leftover `app.old` next to an `app` that is not complete, which case 4 now refuses:
  `HeldLeftoverBackupIsDeletedBeforeDigestValidation` and the four cases of
  `ValidPackageReplacesOnlyAppAndCallsInstallerAfterReplacement`. They pass, unchanged otherwise, after these
  changes, which are the only ones allowed:
  - `CreateOld()` writes a complete folder of 1.7.0 (as in section 7) in addition to `old.txt`;
  - those five tests pass `() => new Version(1, 7, 0)` as `installedVersion` (`ValidPackage…` switches from the
    public constructor to the internal one with `Thread.Sleep`, real `Directory.Move` and
    `Directory.Delete(path, true)`, so that a chance antivirus hold is still waited for as in #12);
  - in `ValidPackage…(missing: True)`, where there is no `app`, the leftover is written to `app.new` only.
  All other Update tests pass unchanged.

## 5. Non-goals

- Running the check anywhere but at the start of `Install` (for example at Word start): Q1, decided not to.
- Changing the rollback (for example when the installer actually installed the new version but reported a failure):
  issue #15 (Q2).
- A lock between Word instances that update at the same time (an existing race, unchanged).
- Repairing a broken `app` of the installed version, or reinstalling anything.
- Any change to the add-in, its messages other than the two new `UpdateException` texts, or the release packaging.

## 6. Implementation freedom

- Private helpers inside `Deployment` and `InstalledVersion`, as long as 3.2 holds.
- Test helpers, within section 7.

## 7. Acceptance criteria

Words used below:

- **complete folder of V**: written by a test helper: `CorrectEqn.vsto` with `assemblyIdentity` version `V.0`,
  `deployment mapFileExtensions="true"`, and one install `dependentAssembly` whose `codebase` is
  `Application Files\CorrectEqn_<V with _>_0\CorrectEqn.dll.manifest`; that application manifest lists one
  `dependentAssembly` with `codebase` `CorrectEqn.dll` and one `preRequisite` `dependentAssembly` without `codebase`;
  the folder holds `CorrectEqn.dll.deploy` with the bytes `dll V`; every `size` and `hash` (identity transform,
  SHA-256, Base64 digest) is that of the file as written; plus `marker.txt` with the text `V` (not listed).
- The package is a complete 1.8.0 package (a complete folder of 1.8.0 under `app/`, `marker.txt` `package`).
- `Deployment` is built with the internal constructor, real `Directory.Move` / `Directory.Delete(path, true)`, a
  sleep that records its argument and then waits with `Thread.Sleep` (so that a chance antivirus hold is retried with
  real 100 ms waits, as in #12; the failures the tests inject are not retried and cause no wait), and
  `installedVersion` as given.
- "kept" for a folder: after `Install`, it exists with exactly the files and bytes it had before.

Expected values of A1–A15 come from the same prototype, run with these inputs: every row gave the result in the
table. A4 (second prototype run, 2026-12-21): 1.7.0 for the base and for the consistent folders of (a), (b), (c), (d),
(f) and (h); null for every broken folder (a)–(j).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Find` with one entry: the `UninstallString` of 3.0 for `C:\Users\A B\AppData\Local\CorrectEqn\app` (URI with `%20`) and `DisplayVersion` `1.17.102.0`; also with `DisplayVersion` `1.17.102` | 1.17.102 for both | R1 | Automated |
| A2 | As A1 with: the URI in another case; `/uninstall` in lower case | 1.17.102 | R1 | Automated |
| A3 | As A1 with: another folder in the URI; `\|vstolocal` after the URI; no `/Uninstall`; two matching entries; `DisplayVersion` `abc`, `1.17` (two parts), empty or null; `UninstallString` null | null | R1 | Automated |
| A4 | `Deployment.CompleteVersion` of a complete folder of 1.7.0 (**base**) and of pairs of folders made from it. Each pair applies one change; its **broken** folder keeps the manifests as written, its **consistent** folder also rewrites what the change makes inconsistent. Every change keeps both manifests well-formed XML. Changes: (a) `CorrectEqn.dll.deploy` deleted — consistent: the application manifest's entry removed and the deployment manifest's size and digest of it recomputed; (b) the DLL's last byte changed (same size) — consistent: its digest recomputed; (c) one byte appended to the DLL — consistent: its size and digest recomputed; (d) one character inside an attribute value of the application manifest replaced by another ASCII letter (same size; the `preRequisite` entry's `dependencyType` value `preRequisite` → `preRequisitf`) — consistent: the deployment manifest's digest of it recomputed; (e) the application manifest deleted — consistent: none (broken only); (f) `mapFileExtensions` removed from the deployment manifest — consistent: the DLL renamed to `CorrectEqn.dll`; (g) both digest methods changed to `http://www.w3.org/2001/04/xmlenc#sha512` with SHA-512 digests — consistent: none (the method is not accepted); (h) the deployment manifest's `codebase` changed to `..\outside.dll`, a copy of the application manifest written next to the folder — consistent: the same copy as `Application Files\CorrectEqn_1_7_0_0\inside.manifest` (beside the DLL it lists) and the `codebase` naming it; (i) the identity transform replaced by `urn:schemas-microsoft-com:HashTransforms.ManifestInvariant` — consistent: none; (j) `CorrectEqn.vsto` deleted — consistent: none | 1.7.0 for the base and for every consistent folder; null for every broken folder. So each broken folder is rejected by the check its change targets (existence, size, digest, `.deploy` name, method, path, transform, manifest), not by a parse error | R7 | Automated |
| A5 | `app` missing; `app.old` complete 1.7.0; installed 1.7.0; the installer records the folders and returns -300 | When the installer is called: `app` holds the package and `app.old` holds `marker.txt` `1.7.0`. Afterwards: `UpdateException` `VSTOInstaller exited with code -300.`; `app` is the complete 1.7.0 folder with its `marker.txt`; no `app.old`, no `app.new` | R3 | Automated |
| A6 | `app` holds a complete 1.8.0 folder without its `CorrectEqn.dll.deploy` (damaged); `app.old` complete 1.7.0; installed 1.7.0; installer returns -300 | As A5 | R3, R7 | Automated |
| A7 | `app` complete 1.8.0 (not installed); `app.old` complete 1.7.0; installed 1.7.0; installer returns -300 | As A5 | R3 | Automated |
| A8 | `app` complete 1.8.0; `app.old` complete 1.7.0; installed 1.8.0; installer returns 0 | When the installer is called, no `app.old` holds `marker.txt` `1.7.0` (today's first step deleted it; `app.old` then holds the earlier 1.8.0 `app`). Afterwards: no exception; `app` holds the package; no `app.old`, no `app.new` | R2 | Automated |
| A9 | `app` missing; `app.old` complete 1.7.0; installed null | `UpdateException` with the case-4 message naming the full path of `app.old`; installer not called; `app.old` kept; no `app`, no `app.new` | R4 | Automated |
| A10 | As A9, but `installedVersion` throws `InvalidOperationException` | As A9 | R4 | Automated |
| A11 | `app` complete 1.6.0; `app.old` complete 1.6.0; installed 1.7.0 | As A9; `app` kept too | R4 | Automated |
| A12 | `app` complete 1.7.0; `app.old` holds only `marker.txt` `junk`; installed null | As A9; `app` kept too | R4 | Automated |
| A13 | As A5, but `moveDirectory` throws `new IOException("exists", unchecked((int)0x800700B7))` for source `app.old` and destination `app` | `UpdateException` `The previous installation folder could not be restored.` with that exception as inner exception; installer not called; `app.old` kept; no `app`, no `app.new` | R5 | Automated |
| A14 | As A6, but `deleteDirectory` throws `new UnauthorizedAccessException()` for `app` | As A13 with that exception; `app` kept too | R5 | Automated |
| A15 | No `app.old`; `app` missing; installed null; installer returns 0 | No exception; `app` holds the package (as today) | R6 | Automated |
| A16 | Existing Update tests | Pass, with the changes listed in section 4 | R6 | Automated |
| A17 | `Deployment.cs`, `InstalledVersion.cs` | 3.2 as written; today's steps unchanged after the check | R2–R7 | Review (Claude) |
| A18 | docs/DEVELOPMENT.md | The sentence and the row of 3.3 | R8 | Review (Claude) |
| A19 | On the development PC, with the probes of this task: install a test version, then call `InstalledVersion.Read` for `%LOCALAPPDATA%\CorrectEqn\app` and `CompleteVersion` for that folder through a PowerShell script loading the built `CorrectEqn.Update.dll` | The installed test version for both; after uninstalling, `Read` gives null | R1, R7 | Manual (Claude runs the script; the human confirms the setup dialogs) |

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

Then A19.

## 9. Open questions

None. Decided on 2026-12-21:

- Q1: the check does not run at Word start (a second Word starting during another one's update would undo it
  without a lock between Word instances).
- Q2: an installer that reports a failure after installing is issue #15.
