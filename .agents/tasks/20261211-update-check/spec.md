# Check GitHub Releases for updates and stage them for the next Word start

- Status: Approved
- Task ID: 20261211-update-check
- Branch: agents/update-check

---

## 1. Objective

Updating today means downloading the next zip from GitHub Releases by hand and running `install.cmd` again. The add-in
should look up the latest release on GitHub when the user asks it to, and on its own at Word start (at most once in
24 hours, in the background, silently, opt-out). When there is a newer version and the user chooses to update, the add-in downloads it and prepares it so that Word uses it from its next start. Nothing is downloaded or
changed unless the user chooses to update.

Background (spec 20261209-release-packaging): a release is installed by `install.cmd`, which copies the ClickOnce
publish output to `%LOCALAPPDATA%\CorrectEqn\app` and runs `setup.exe` from there. The Word add-in registration
(`HKCU\Software\Microsoft\Office\Word\Addins\CorrectEqn`, value `Manifest`) then points at
`file:///<that folder>/CorrectEqn.vsto`, and ClickOnce runs the add-in from its own cache, not from that folder.
ClickOnce updates an installed VSTO add-in only from the location it was installed from.

Experiment E1 (2026-12-11, dev PC, 1.6.0 → 1.7.0 zips, Word 64-bit) showed:
- Copying the newer publish output into that folder is not enough: after two Word restarts the ClickOnce cache still
  held only 1.6 and Settings → Apps showed 1.6.0.0.
- Then running `VSTOInstaller.exe /Silent /Install "<folder>\CorrectEqn.vsto"` installed 1.7.0.0 without any dialog
  (exit code 0), also **while Word was running with 1.6 loaded**; Word kept running and loaded the add-in after the
  restart. The registration's `Manifest` stayed `file:///C:/Users/<user>/AppData/Local/CorrectEqn/app/CorrectEqn.vsto`.
- A silent install of a solution that is not yet trusted (after an uninstall removed its inclusion-list entry) fails
  with exit code -300 and installs nothing. Silent install thus works only as an update of an installed, trusted copy
  signed with the same certificate, which is exactly the case here.

The update is therefore: replace the folder's contents, then run VSTOInstaller silently on the folder's `.vsto`.

## 2. Requirements

- R1: A ribbon button checks the latest GitHub release of `IkuzakIkuzok/CorrectEqn` and tells the user whether a
  newer version than the running one exists.
- R2: When a newer version exists, the user is asked whether to update. Only after **Yes** is the package downloaded and
  the installation folder changed. **No** changes nothing.
- R3: After a successful update, the new version is used from the next Word start. The running session keeps the old
  version.
- R4: A downloaded package is used only if it matches the release (SHA-256 digest when GitHub gives one, layout, and
  version). Otherwise the installation folder is left unchanged and an error is shown.
- R5: Copies that were not installed by `install.cmd` (development builds) never download or change anything.
- R6: The add-in contacts the network only when the user presses the button or for the automatic check of R7.
- R7: At Word start, when the automatic check is enabled (default) and the last check was 24 hours ago or more (or
  never), the add-in checks in the background. Word's start and UI are not delayed or blocked by it.
- R8: The automatic check never shows a dialog: errors are ignored silently, and a newer version is only indicated on
  the ribbon button. Pressing the button always checks, regardless of the 24-hour limit.
- R9: The user can turn the automatic check off and on from the ribbon; the choice persists across Word starts.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

New SDK-style project `CorrectEqn.Update` (`net472`, LangVersion 14, nullable enabled, BCL only), referenced by the
add-in. Namespace `CorrectEqn.Update`. All members below are `public` so the tests can call them.

```csharp
// A release as published on GitHub: tag v<major>.<minor>.<patch> with the asset CorrectEqn-<major>.<minor>.<patch>.zip.
public sealed class ReleaseInfo
{
    public Version Version { get; }          // three parts, e.g. 1.8.0 (Build set, Revision -1)
    public Uri PackageUri { get; }           // browser_download_url of the asset
    public string? Sha256 { get; }           // lower-case hex from the asset's "digest" ("sha256:<hex>"), else null
}

public static class ReleaseFeed
{
    public static readonly Uri LatestReleaseUri;   // https://api.github.com/repos/IkuzakIkuzok/CorrectEqn/releases/latest

    // Parses the JSON of GitHub's "get the latest release" response.
    // Throws UpdateException when the JSON is malformed, the tag is not v<major>.<minor>.<patch>,
    // or no asset is named exactly CorrectEqn-<major>.<minor>.<patch>.zip for that version.
    public static ReleaseInfo Parse(string json);

    // "1.2.3" → 1.2.3; each part 0–65535; anything else (including "v1.2.3", "1.2", "1.2.3.4") → null.
    public static Version? ParseVersion(string text);
}

// The folder install.cmd installs from: %LOCALAPPDATA%\CorrectEqn\app.
public sealed class Deployment
{
    public Deployment(string appDirectory);          // tests pass a temporary folder
    public static Deployment Default { get; }        // %LOCALAPPDATA%\CorrectEqn\app
    public string AppDirectory { get; }

    // True when the add-in registration's Manifest value names <AppDirectory>\CorrectEqn.vsto as a file URI,
    // compared as full local paths, case-insensitively, without a "|vstolocal" suffix. Null/empty/other → false.
    public bool IsInstalledFrom(string? manifestValue);

    // Version of the assemblyIdentity of <AppDirectory>\CorrectEqn.vsto as three parts (1.8.0.0 → 1.8.0);
    // null when the file is missing or unreadable.
    public Version? StagedVersion();

    // Verifies and extracts the package, replaces the contents of AppDirectory with its app/ folder, then calls
    // runInstaller(<AppDirectory>\CorrectEqn.vsto) and expects exit code 0 (production: VstoInstaller.InstallSilently).
    // Throws UpdateException (AppDirectory unchanged) when:
    //   - sha256 is not null and differs from the SHA-256 of the package bytes;
    //   - the package is not a zip, has no app/CorrectEqn.vsto, has an entry whose path leaves its folder
    //     (absolute path, "..", drive letter), or app/CorrectEqn.vsto's version is not expectedVersion;
    //   - runInstaller returns a non-zero exit code or throws (the folder is then restored, see 3.2).
    // Entries outside app/ (install.cmd) are not extracted.
    public void Install(byte[] package, string? sha256, Version expectedVersion, Func<string, int> runInstaller);
}

// Per-user update settings and the result of the last check, in a JSON file
// (production: %LOCALAPPDATA%\CorrectEqn\update.json, next to the app folder that install.cmd uses).
public sealed class UpdateSettings
{
    public UpdateSettings(string filePath);         // tests pass a file in a temporary folder
    public static UpdateSettings Default { get; }   // %LOCALAPPDATA%\CorrectEqn\update.json
    public string FilePath { get; }

    // Every getter reads the file; every setter reads it, changes one member and writes the whole file back,
    // keeping the other members. A missing file, an unreadable or malformed file, or a member that is missing or of the
    // wrong type gives that member's default. Writes create the folder if needed, write a temporary file with a name
    // unique to that write (update.json.<new GUID>.tmp) in the same folder, then move it over update.json in one
    // replace (overwriting). A failed write deletes its own temporary file (best effort). Reads open the file with
    // sharing that does not block another process's replace (FileShare.ReadWrite | FileShare.Delete).

    // "checkAtStartup": true/false. Default true. The setter throws UpdateException when the write fails.
    public bool CheckAtStartup { get; set; }

    // "lastCheckUtc": DateTime round-trip string ("o"), UTC. Default null. Write failures are ignored.
    public DateTime? LastCheckUtc { get; set; }

    // "latestVersion": "<major>.<minor>.<patch>" of the latest release found by the last successful check (manual or
    // automatic). Default null; a string ParseVersion rejects gives null. Write failures are ignored.
    public Version? LatestVersion { get; set; }
}

public static class UpdateSchedule
{
    public static readonly TimeSpan Interval;      // 24 hours

    // True when lastCheckUtc is null, nowUtc - lastCheckUtc >= Interval, or lastCheckUtc is later than nowUtc
    // (clock moved back).
    public static bool IsDue(DateTime? lastCheckUtc, DateTime nowUtc);
}

public static class VstoInstaller
{
    // Runs VSTOInstaller.exe /Silent /Install "<vstoPath>" with no window, waits up to 120 s, returns its exit code.
    // VSTOInstaller.exe is the first that exists of
    // <CommonProgramFiles>\Microsoft Shared\VSTO\10.0\VSTOInstaller.exe and the same under CommonProgramFilesX86.
    // Throws UpdateException when neither exists, the process cannot start, or it does not exit in time.
    public static int InstallSilently(string vstoPath);
}

public sealed class UpdateException : Exception
{
    public UpdateException(string message);
    public UpdateException(string message, Exception innerException);
}

// Network access; not unit-tested (manual checks M1–M4).
public static class ReleaseClient
{
    public static ReleaseInfo GetLatest(Version currentVersion);              // GET LatestReleaseUri
    public static byte[] Download(ReleaseInfo release, Version currentVersion);
}
```

### 3.2 Behavioral contract

- Exceptions: `ReleaseFeed.Parse` and `Deployment.Install` throw only `UpdateException` for bad input
  (`ArgumentNullException` for null arguments). `ReleaseClient` wraps network and HTTP errors
  (`WebException`, non-2xx status, timeout, a response over the size limit) in `UpdateException` with the original as
  inner exception. Messages of `UpdateException` are English, technical, and shown to the user after a localized lead
  sentence.
- Network: `HttpWebRequest`, HTTPS only, system proxy (`WebRequest.DefaultWebProxy`), timeout 15 s per request,
  headers `User-Agent: CorrectEqn/<major>.<minor>.<patch>` and, for the API, `Accept: application/vnd.github+json`.
  No authentication, no cookies. The download follows GitHub's redirect to its storage host. Response size limit:
  1 MiB for the API, 50 MiB for the package.
- Thread safety: the manual flow (3.3) runs synchronously on Word's UI thread with the wait cursor; Word does not
  respond until the request completes or times out. The automatic check (3.4) runs its network and file reads on a
  thread-pool thread. `ReleaseFeed`, `ReleaseClient`, `Deployment.StagedVersion` and `UpdateSchedule` are safe to call
  from any thread. `UpdateSettings` serializes its own read-modify-write with a lock per instance;
  the add-in uses the single `Default` instance from both threads. Separate instances (and so separate processes) do
  not share that lock. Across processes (Word can run as several processes) there is deliberately no
  locking: unique temporary files and the single replace keep `update.json` always complete and valid, and when two
  processes write at nearly the same time the last replace wins and the other change is lost. A read that fails
  because another process is replacing the file at that moment gives the defaults, like any unreadable file. A replace
  that fails because of such a conflict is a write failure (thrown by the CheckAtStartup setter, ignored by the
  others). This is acceptable for an auxiliary feature; `Deployment.Install` is called only from the UI thread. Office object model calls
  (including `IRibbonUI.Invalidate*`) happen only on Word's UI thread.
- Files: `Install`
  1. deletes leftover `<AppDirectory>.new` and `<AppDirectory>.old` folders;
  2. extracts into `<AppDirectory>.new` and verifies there;
  3. renames `AppDirectory` to `<AppDirectory>.old` (skipped when `AppDirectory` does not exist), then
     `<AppDirectory>.new` to `AppDirectory`;
  4. calls `runInstaller` with `<AppDirectory>\CorrectEqn.vsto`;
  5. on success deletes `<AppDirectory>.old` (a failure of this delete is ignored).
  If step 3's second rename or step 4 fails, the new `AppDirectory` is deleted and `<AppDirectory>.old` renamed back,
  so the folder again holds the version that ClickOnce has installed. On every failure `<AppDirectory>.new` is deleted
  (best effort).
- Files are written without the mark of the web. The add-in does not run `setup.exe`.

### 3.3 Add-in behavior

Ribbon: two new controls in the LaTeX group, after `ShowLabels`:

```xml
<button id="CheckUpdates" getLabel="GetUpdateLabel" size="normal" getScreentip="GetUpdateScreenTip"
  onAction="CheckUpdates" />
<checkBox id="CheckUpdatesAtStartup" label="{UpdateAtStartupLabel}" screentip="{UpdateAtStartupScreenTip}"
  getPressed="GetCheckAtStartup" onAction="SetCheckAtStartup" />
```

The `customUI` element gets `onLoad="OnRibbonLoad"` so the add-in keeps the `IRibbonUI` to invalidate `CheckUpdates`.
The button has no image (like `EditMacros`). Its label and screentip depend on the "update available" state, which is
held in memory for the session and starts empty:

| State | Label | Screentip |
|---|---|---|
| empty | `UpdateLabel` | `UpdateScreenTip` |
| version V available | `UpdateAvailableLabel` | `UpdateAvailableScreenTip` with V |

The automatic check sets the state (3.4). The manual flow below clears it at steps 3, 4 and 7 and leaves it unchanged
otherwise; every change invalidates the button.

The checkbox shows `UpdateSettings.Default.CheckAtStartup`. Toggling it sets that property; if the write throws, the
error `UpdateSettingFailed` + newline + message is shown and the checkbox is invalidated so it shows the stored value.
The checkbox is shown and works for development builds too (it affects only installed releases).

The running version is the ClickOnce application version the add-in was built with, as three parts. The build embeds
it: `CorrectEqn.csproj` writes `[assembly: AssemblyMetadata("ApplicationVersion", "$(ApplicationVersion)")]` into a
generated file under `obj/` before compiling (development builds: `1.0.0.0`; `New-Release.ps1` already passes
`-p:ApplicationVersion=<version>.0`). The add-in reads it from its own assembly.

Pressing the button (all dialogs are `MessageBox` titled `CorrectEqn`):

1. Read `Manifest` under `HKCU\Software\Microsoft\Office\Word\Addins\CorrectEqn`. If
   `Deployment.Default.IsInstalledFrom(value)` is false → information `UpdateNotInstalled`; stop.
2. Set `UpdateSettings.Default.LastCheckUtc` to now. `ReleaseClient.GetLatest`; on success set
   `UpdateSettings.Default.LatestVersion` to the latest version. On `UpdateException` → error `UpdateCheckFailed` + newline + message; stop.
3. If latest ≤ running → information `UpdateUpToDate` (with the running version); stop.
4. If `StagedVersion()` ≥ latest → information `UpdateAlreadyStaged` (with that version); stop.
5. Question (Yes/No) `UpdateAvailable` (with latest and running versions, and that it takes effect at the next Word
   start). No → stop with no further dialog.
6. `ReleaseClient.Download`, then
   `Deployment.Default.Install(bytes, release.Sha256, release.Version, VstoInstaller.InstallSilently)`.
   On `UpdateException` or an I/O / access exception → error `UpdateFailed` + newline + message; stop.
7. Information `UpdateStaged` (with the new version): restart Word to use it.

Any other exception → the existing `UnexpectedError` message, as the other buttons do.

### 3.4 Automatic check at Word start

In `ThisAddIn_Startup` the add-in only captures what it needs to get back to the UI thread and queues the check on the
thread pool; it does no network or file access itself. On the thread-pool thread, with `settings` =
`UpdateSettings.Default`:

1. If `settings.CheckAtStartup` is false → stop (no indication, even if a newer version was stored).
2. Read the registration's `Manifest`; if `Deployment.Default.IsInstalledFrom(value)` is false → stop.
3. **Stored result, no network:** if `settings.LatestVersion` is "available" (below), show it (5).
4. If `UpdateSchedule.IsDue(settings.LastCheckUtc, DateTime.UtcNow)`:
   set `LastCheckUtc` to now (also when the check then fails, so an offline PC tries again only after 24 hours);
   `ReleaseClient.GetLatest`; on success set `settings.LatestVersion` to the latest version and, if it is
   "available", show it (5). A failed check leaves the indication of step 3 as it is.
5. Show version V: post to the UI thread: set the state to "version V available" and invalidate `CheckUpdates`
   (if the ribbon has not loaded yet, only the state is set; `GetUpdateLabel` reads it when the ribbon loads).

A version V is "available" when V > the running version and (`Deployment.Default.StagedVersion()` is null or < V).
So the indication disappears by itself once the update is installed (staged) or running.

Every exception in steps 1–5 (including on the UI-thread part) is caught and ignored: no dialog, no message, no log.
The automatic check never downloads or installs anything. Word's shutdown does not wait for it.

New strings in `UiStrings` (Japanese / English; `{0}`, `{1}` are versions `major.minor.patch`):

| Key | Japanese | English |
|---|---|---|
| `UpdateLabel` | 更新の確認 | Check for Updates |
| `UpdateScreenTip` | GitHub で新しいバージョンを確認します | Checks GitHub for a newer version |
| `UpdateNotInstalled` | この CorrectEqn は install.cmd でインストールされていないため、自動更新できません。 | This copy of CorrectEqn was not installed with install.cmd, so it cannot update itself. |
| `UpdateCheckFailed` | 更新を確認できませんでした。 | Could not check for updates. |
| `UpdateUpToDate` | 最新のバージョン ({0}) を使用しています。 | You are using the latest version ({0}). |
| `UpdateAlreadyStaged` | バージョン {0} はダウンロード済みです。Word を再起動すると使えます。 | Version {0} has already been downloaded. Restart Word to use it. |
| `UpdateAvailable` | 新しいバージョン {0} があります (現在 {1})。\n更新しますか? Word の次回起動時から使えます。 | A new version {0} is available (current: {1}).\nUpdate now? It takes effect the next time Word starts. |
| `UpdateFailed` | 更新できませんでした。インストール済みのファイルは変更していません。 | The update failed. The installed files were not changed. |
| `UpdateAvailableLabel` | 更新があります | Update Available |
| `UpdateAvailableScreenTip` | バージョン {0} があります。クリックして更新します | Version {0} is available. Click to update |
| `UpdateAtStartupLabel` | 起動時に確認 | Check at Startup |
| `UpdateAtStartupScreenTip` | Word の起動時に新しいバージョンを確認します (24 時間に 1 回まで) | Checks for a newer version when Word starts (at most once every 24 hours) |
| `UpdateSettingFailed` | 設定を保存できませんでした。 | Could not save the setting. |
| `UpdateStaged` | バージョン {0} をダウンロードしました。Word を再起動すると使えます。 | Version {0} has been downloaded. Restart Word to use it. |

### 3.5 Structure

- `CorrectEqn.Update/` (new): `ReleaseInfo`, `ReleaseFeed`, `Deployment`, `UpdateException`, `ReleaseClient`,
  `VstoInstaller`, `UpdateSettings`, `UpdateSchedule`.
  JSON via `System.Runtime.Serialization.Json.DataContractJsonSerializer`; zip via `System.IO.Compression`
  (+ `.FileSystem`); version from the `.vsto` via `System.Xml.Linq`.
- `CorrectEqn.Update.Tests/` (new): xUnit, same package versions as `CorrectEqn.Core.Tests`.
- `CorrectEqn/UpdateCommand.cs` (new): the manual flow of 3.3, the automatic check of 3.4, and the "update available"
  state; `ThisAddIn` starts the automatic check in `ThisAddIn_Startup` and passes the callbacks to `LatexRibbon` like
  the other actions.
- `CorrectEqn/LatexRibbon.cs`, `UiStrings.cs`, `ThisAddIn.cs`, `CorrectEqn.csproj` (project reference, new compile
  item, version-embedding target): extended.
- `CorrectEqn.slnx`: both new projects.
- `tools/New-Release.ps1`: also runs `dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release`.
- Docs: `docs/DEVELOPMENT.md` (validation command, project/file tables, a Releasing note that the updater relies on the
  tag `v<version>`, the asset name `CorrectEqn-<version>.zip`, the zip layout, the release not being a pre-release or
  draft, and the same signing certificate; and the E1 findings in section 1 as "How the updater works", in the style of
  "How the installer works"); `README.md` / `README.ja.md` (the button in the update paragraph:
  the zip route still works; the button, the automatic check at Word start at most once a day, the "Update Available"
  label, and turning it off with the checkbox; the settings file `%LOCALAPPDATA%\CorrectEqn\update.json`, which the
  existing uninstall note already covers by deleting that folder).

## 4. Constraints

- Compatibility: release zip layout and `install.cmd` unchanged; existing installations keep working.
- Dependencies: BCL only (no NuGet packages besides the test packages already used by `CorrectEqn.Core.Tests`).
  No JSON libraries.
- Do not modify: `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`, the signing settings and the
  ClickOnce update settings (`UpdateEnabled`, `UpdateInterval*`) in `CorrectEqn.csproj`, `CorrectEqn.Core`.
- Conventions: `.editorconfig`; file-scoped namespaces; code and comments in English; user-facing strings only in
  `UiStrings` (Japanese and English).
- Design rules (docs/DEVELOPMENT.md):
  - `CorrectEqn.Core` stays LaTeX-only; the update logic does not go there. `CorrectEqn.Update` references neither
    Office/VSTO assemblies nor `CorrectEqn.Core`.
  - The update does not touch the open documents (the add-in writes nothing to documents besides its existing outputs).
  - Do not edit generated files (listed above).

## 5. Non-goals

- Checks other than the manual one and the one at Word start (no timers while Word runs); notifications other than
  the ribbon label (no dialogs, toasts, tray icons or status-bar text).
- Pre-releases, drafts, choosing a version, downgrades.
- Showing release notes in the dialogs (no links).
- Running `setup.exe`, installing prerequisites, first installs (the update needs an installed, trusted copy),
  changing the add-in registration, changing the ClickOnce update interval.
- Updating development builds; changing `install.cmd`.
- Asynchronous / cancellable downloads in the manual flow, progress UI.
- Changing `install.cmd` or the uninstall steps (the settings file is in the folder they already tell users to delete).
- Locking between Word processes (named mutexes, lock files) for `update.json` or for `Deployment.Install`.
- Writing anything to the registry (reading the add-in registration's `Manifest` stays).
- Refactoring the existing ribbon actions or message helpers.

## 6. Implementation freedom

- Splitting and naming of private / internal types and methods; DataContract shapes for the JSON.
- How the MSBuild target generates the version attribute (WriteCodeFragment or equivalent), as long as development
  builds and `New-Release.ps1` both work and no tracked file changes during a build.
- Exact wording of `UpdateException` messages.
- How the UI thread is reached from the thread pool (e.g. a `Control` created in `ThisAddIn_Startup` with its handle
  forced, then `BeginInvoke`), and how the "update available" state is synchronized.
- Test helpers for building zips and `.vsto` files in temporary folders; fake `runInstaller` delegates.

## 7. Acceptance criteria

`CorrectEqn.Update.Tests`. Temporary folders are created per test and deleted afterwards. Test `.vsto` files need only
`<asmv1:assembly xmlns:asmv1="urn:schemas-microsoft-com:asm.v1"><assemblyIdentity name="CorrectEqn.vsto"
version="…" xmlns="urn:schemas-microsoft-com:asm.v1"/></asmv1:assembly>` (the real files use that namespace).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Parse` of a response shaped like the real v1.7.0 one (tag `v1.7.0`, one asset `CorrectEqn-1.7.0.zip` with `browser_download_url` and `digest` `sha256:<64 hex digits in upper case>`) plus unrelated fields | Version 1.7.0, PackageUri = that URL, Sha256 = lower-case hex | R1 | Automated |
| A2 | Two assets, `notes.txt` first and `CorrectEqn-1.7.0.zip` second | PackageUri of the zip | R1 | Automated |
| A3 | Asset without `digest`, or with `digest` `md5:…` | Sha256 null | R4 | Automated |
| A4 | Tag `1.7.0`, `v1.7`, `v1.7.0-beta`, `v70000.0.0`; missing tag | `UpdateException` | 3.1 | Automated |
| A5 | Tag `v1.7.0` with only `CorrectEqn-1.6.0.zip`; no assets; asset `correcteqn-1.7.0.zip` | `UpdateException` | 3.1 | Automated |
| A6 | Not JSON; JSON array; empty string | `UpdateException` | 3.2 | Automated |
| A7 | `ParseVersion`: `1.10.0` > `1.9.0`; `0.0.0` valid; `65535.0.0` valid; `65536.0.0`, `v1.0.0`, `1.0`, `1.0.0.0`, ` 1.0.0`, `` → null | as stated | R1 | Automated |
| A8 | `IsInstalledFrom` with AppDirectory `C:\Users\A B\AppData\Local\CorrectEqn\app`: `file:///C:/Users/A%20B/AppData/Local/CorrectEqn/app/CorrectEqn.vsto` → true; same in lower case → true; with `\|vstolocal` suffix → false; `file:///C:/repo/CorrectEqn/bin/Release/CorrectEqn.vsto\|vstolocal` → false; `file:///C:/Users/A B/AppData/Local/CorrectEqn/app/other.vsto` → false; null, empty, `not a uri` → false | as stated | R5 | Automated |
| A9 | `StagedVersion`: `.vsto` with version `1.8.0.0` → 1.8.0; no file → null; malformed XML → null; folder missing → null | as stated | 3.3 | Automated |
| A10 | `Install` (fake `runInstaller` returning 0) of a zip with `install.cmd`, `app/setup.exe`, `app/CorrectEqn.vsto` (1.8.0.0), `app/Application Files/CorrectEqn_1_8_0_0/x.dll` into an AppDirectory holding `old.txt` and a `.vsto` 1.7.0.0, with matching sha256 | AppDirectory holds exactly `setup.exe`, `CorrectEqn.vsto`, `Application Files/CorrectEqn_1_8_0_0/x.dll` with the zip's bytes; no `old.txt`, no `install.cmd`; no `.new` / `.old` folders remain; StagedVersion 1.8.0 | R3 | Automated |
| A11 | Same as A10 with sha256 null | Installed | R4 | Automated |
| A12 | Same as A10 with sha256 of other bytes (also in upper case: the matching hash in upper case is accepted) | Mismatch → `UpdateException`, AppDirectory unchanged (same files and bytes), no `.new` folder | R4 | Automated |
| A13 | Zip whose `.vsto` is 1.7.0.0 while expectedVersion is 1.8.0; zip without `app/CorrectEqn.vsto`; bytes that are not a zip; zip with entry `app/../evil.txt`; zip with entry `../evil.txt` | `UpdateException`, AppDirectory unchanged, nothing written outside the temp folder, no `.new` folder | R4 | Automated |
| A14 | AppDirectory does not exist; valid package | AppDirectory created with the package's app/ contents | R3 | Automated |
| A15a | `runInstaller` in A10 | Called exactly once, with `<AppDirectory>\CorrectEqn.vsto`; at that moment AppDirectory already holds the new files | 3.2 | Automated |
| A15b | `runInstaller` returns -300; or throws `UpdateException` | `UpdateException`; AppDirectory holds the old files with the same bytes; no `.new` / `.old` folders | R4, 3.2 | Automated |
| A15c | A12–A13 failures | `runInstaller` not called | R4 | Automated |
| A15 | Leftover `<AppDirectory>.new` and `<AppDirectory>.old` folders with files; valid package | Installed; both leftovers gone | 3.2 | Automated |
| A17 | `IsDue` with now = 2026-12-11T12:00Z: last null → true; 2026-12-10T12:00:01Z → false; 2026-12-10T12:00Z → true; 2026-12-01 → true; 2026-12-11T13:00Z (future) → true | as stated | R7 | Automated |
| A18 | `UpdateSettings` on a file path in a fresh temporary folder (no file, folder missing): CheckAtStartup true, LastCheckUtc null, LatestVersion null. Set CheckAtStartup false → a new instance on the same path reads false; then set LastCheckUtc (UTC) and LatestVersion 1.8.0 → a new instance reads all three (CheckAtStartup still false, same instant with Kind Utc, 1.8.0); the file parses as JSON with members `checkAtStartup`, `lastCheckUtc`, `latestVersion` | as stated | R9, 3.1 | Automated |
| A19 | File contents: not JSON; `[]`; `{"checkAtStartup":"no","lastCheckUtc":"yesterday","latestVersion":"v1.8.0"}`; `{"lastCheckUtc":5}`; empty file | All getters return defaults; no exception. Then setting LatestVersion 1.8.0 writes a valid file that a new instance reads back | 3.1 | Automated |
| A20 | CheckAtStartup setter when the path is a directory (write impossible) | `UpdateException`; LastCheckUtc / LatestVersion setters on the same path do not throw | 3.1 | Automated |
| A21 | No `.tmp` or other files besides `update.json` remain in the folder after several writes; after A20's failed write no `.tmp` remains either | as stated | 3.1 | Automated |
| A22 | Two `UpdateSettings` instances on the same path (standing in for two processes) write different LastCheckUtc / LatestVersion values 200 times each from two threads in parallel, while a third instance reads repeatedly | No unexpected exception from the LastCheckUtc / LatestVersion setters or the getters; afterwards `update.json` parses as JSON, a new instance reads one of the written values for each member, and no `.tmp` file remains | 3.2 | Automated |
| A16 | `CorrectEqn.Update` and the add-in build; `CorrectEqn.Update` has no reference to Office/VSTO or `CorrectEqn.Core` | Build passes; reviewed in the diff | 4 | Automated (build) / review |
| M1 | End-to-end on a PC with no development registration (`MSBuild CorrectEqn.slnx -t:Clean` first on the dev PC): publish this branch with `-p:ApplicationVersion=1.6.9.0`, install it with `install.cmd` from a zip of that output, start Word, press 更新の確認 | Asks about 1.7.0 (current 1.6.9). Yes → "downloaded" message without other dialogs; `%LOCALAPPDATA%\CorrectEqn\app\CorrectEqn.vsto` is 1.7.0.0 and Settings → Apps shows CorrectEqn 1.7.0.0; pressing again → "already downloaded". Restart Word → the 更新の確認 button is gone (1.7.0 does not have it), Labels button present | R2, R3 | Manual |
| M2 | As M1 but answer No | No further dialog; app folder unchanged (same `.vsto` version and timestamps) | R2 | Manual |
| M3 | Development build registered (Manifest ends in `\|vstolocal`), press the button | `UpdateNotInstalled`; no network access (check with the network disconnected: same message) | R5, R6 | Manual |
| M4 | Installed copy as in M1, network disconnected, press the button | `UpdateCheckFailed` + reason within about 15 s; nothing changed | R1 | Manual |
| M6 | Installed 1.6.9 as in M1, `%LOCALAPPDATA%\CorrectEqn\update.json` deleted, start Word | Word opens as fast as usual; a few seconds later the button reads 更新があります with the 1.7.0 screentip; no dialog. `update.json` has `lastCheckUtc` and `latestVersion` 1.7.0. Pressing the button runs the M1 flow | R7, R8 | Manual |
| M7 | Continue from M6 without updating: disconnect the network, restart Word within 24 h | Button reads 更新があります at once (from the stored result); `lastCheckUtc` unchanged. Reconnect and press it → checks despite the 24 h (lastCheckUtc updated, dialog about 1.7.0) | R7, R8 | Manual |
| M8 | Set `lastCheckUtc` to two days ago and delete `latestVersion`, disconnect the network, start Word | No dialog or message; Word usable at once; `lastCheckUtc` updated; button reads 更新の確認 | R8 | Manual |
| M9 | Uncheck 起動時に確認, set `lastCheckUtc` to two days ago, restart Word | Checkbox still unchecked; `checkAtStartup` false; `lastCheckUtc` unchanged; button reads 更新の確認 even though `latestVersion` is 1.7.0. Check it again → `checkAtStartup` true | R9 | Manual |
| M10 | In M6's session (button reads 更新があります), press it and answer Yes | After the "downloaded" message the button reads 更新の確認 (state cleared at step 7) | 3.3 | Manual |
| M11 | Development build, `update.json` deleted, start Word | No `update.json` is created (no check) | R5 | Manual |
| M5 | Version shown in `UpdateUpToDate` for a release built by `New-Release.ps1` | Shows that release's version (needs the next real release; check after releasing) | 3.3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

`MSBuild` is the Visual Studio one (`C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe`).
There are no UI tests in this repository; Word behavior is checked by hand (M1–M5).

## 9. Open questions

- E1: resolved 2026-12-11 (section 1). Folder replacement alone does not update; the silent VSTOInstaller run does.
- Check timing: resolved 2026-12-11 by the human: automatic check at Word start, on by default, opt-out, at most once in
  24 hours (the button always checks), asynchronous, silent on errors, no modal dialog for a new version (R6–R9).
