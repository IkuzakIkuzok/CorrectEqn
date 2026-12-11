# Open the README from the ribbon

- Status: Approved
- Task ID: 20261211-readme-button
- Branch: agents/readme-button

---

## 1. Objective

Users have no way to reach the documentation (supported LaTeX, macros, equation numbers, references) from Word.
Add a Help button to the LaTeX group that opens the README on GitHub in the default browser, in the same language as
the add-in's UI. A release shows the README of its own version, so it never describes features the user does not have.

## 2. Requirements

- R1: The LaTeX group on the Insert tab has a Help button.
- R2: Pressing it opens the README on GitHub in the user's default browser. Word is not blocked and shows no dialog on success.
- R3: The Japanese README opens when the UI is Japanese (`UiStrings` chooses Japanese), the English README otherwise.
- R4: A release (a copy installed with `install.cmd`) opens the README at the tag of the running version
  (`v<major>.<minor>.<build>`). Any other copy (a dev build) opens the README on `main`.
- R5: If the browser cannot be started, a message box shows a localized error and the exception message. Word keeps running.
- R6: The add-in itself makes no network request for this button.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Ribbon

A new button in `LatexGroup`, placed after `ShowLabels` and before `CheckUpdates`:

```xml
<button id="OpenHelp" label="{UiStrings.Current.HelpLabel}" size="normal" imageMso="Help"
  screentip="{UiStrings.Current.HelpScreenTip}" onAction="OpenHelp" />
```

### 3.2 URL

```csharp
// CorrectEqn.Update, in the existing ReleaseFeed class
// https://github.com/IkuzakIkuzok/CorrectEqn/blob/<ref>/<fileName>
// <ref> is "v" + release.ToString(3) when release is not null, otherwise "main".
public static Uri ReadmeUri(string fileName, Version? release);
```

- `fileName` is a new `UiStrings` member `HelpReadmeFile`: `README.ja.md` (Japanese) or `README.md` (English),
  so the language choice stays in `UiStrings`.
- `release` is the running version (the existing `UpdateCommand.RunningVersion`, three components) when
  `Deployment.Default.IsInstalledFrom(<registered Manifest>)` is true, the same test the updater uses; otherwise `null`.
  A copy that is installed but whose version is somehow untagged gets GitHub's 404 page; this is accepted.
- `ReadmeUri` contract: `fileName` null or empty → `ArgumentException` (`ArgumentNullException` for null);
  a `release` with fewer than three components → `ArgumentException`.

Examples:

| fileName | release | URL |
|----------|---------|-----|
| `README.ja.md` | 1.8.0 | `https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.8.0/README.ja.md` |
| `README.md` | 1.8.0 | `https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.8.0/README.md` |
| `README.ja.md` | null | `https://github.com/IkuzakIkuzok/CorrectEqn/blob/main/README.ja.md` |
| `README.md` | null | `https://github.com/IkuzakIkuzok/CorrectEqn/blob/main/README.md` |

### 3.3 Strings (`UiStrings`, new members)

| Member | Japanese | English |
|--------|----------|---------|
| `HelpLabel` | `ヘルプ` | `Help` |
| `HelpScreenTip` | `使い方の説明 (README) をブラウザーで開きます` | `Opens the user guide (README) in your browser` |
| `HelpReadmeFile` | `README.ja.md` | `README.md` |
| `HelpCannotOpen` | `ブラウザーで README を開けませんでした。` | `Could not open the README in your browser.` |

### 3.4 Behavior

- Opening: `Process.Start(new ProcessStartInfo(uri.AbsoluteUri) { UseShellExecute = true })`, which hands the URL to
  the default browser through the shell.
- Errors: every exception from building the URL, reading the registration or starting the process is caught and shown
  with `LatexSelectionConverter.ShowError(UiStrings.Current.HelpCannotOpen + "\n" + exception.Message)`, the same
  pattern as `MacroFile.Edit`.
- Thread: runs on the ribbon callback thread; no background work.

### 3.5 Structure

- `CorrectEqn.Update/ReleaseFeed.cs`: add `ReadmeUri` (3.2).
- New `internal static class HelpCommand` in `CorrectEqn/HelpCommand.cs` with `internal static void Open()`.
- `CorrectEqn/UpdateCommand.cs`: `RunningVersion` and `Manifest()` change from `private` to `internal` so that
  `HelpCommand` uses the same version and the same installed-copy test. No other change there.
- `LatexRibbon` gains `public void OpenHelp(Office.IRibbonControl control) => HelpCommand.Open();`.
  The constructor does not change.
- `docs/DEVELOPMENT.md` file table: add `CorrectEqn/HelpCommand.cs`.
- `README.md` / `README.ja.md`: one sentence in Usage saying that **Help** in the LaTeX group opens this page for the
  installed version.

## 4. Constraints

- Compatibility: no change to existing behavior; public API changes are limited to `ReleaseFeed.ReadmeUri` and the
  new ribbon callback.
- Dependencies: no new packages or project references (`CorrectEqn` already references `CorrectEqn.Update`;
  `CorrectEqn.Update` stays BCL-only).
- Design rules (docs/DEVELOPMENT.md):
  - Code and comments in English. User-facing strings only in `UiStrings`, Japanese and English.
  - Do not edit generated files (`ThisAddIn.Designer.*`, `Properties/*`, signing settings in `CorrectEqn.csproj`).
  - Do not change Word application-wide settings.
  - The add-in writes nothing to the document; this command writes nothing at all.
- Conventions: follow `.editorconfig`; `dotnet format` must report no changes. No BOM in edited files that have none.

## 5. Non-goals

- No in-Word help window, offline copy of the README, or bundling the README into the release zip.
- No check that the tag exists, and no fallback to `main` when it does not.
- No link to the releases page or issues.
- No change to the update flow or its strings; `UpdateCommand` changes only in the two access modifiers (3.5).
- No refactoring of `LatexRibbon`, `UiStrings` or `ReleaseFeed` beyond adding the members above.

## 6. Implementation freedom

- Comment wording; the order of the new members inside `UiStrings` (keep them grouped).
- Test method names and grouping in `ReleaseFeedTests`.

## 7. Acceptance criteria

`ReadmeUri` is tested in `CorrectEqn.Update.Tests/ReleaseFeedTests.cs`; the ribbon is checked by hand in Word.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `ReadmeUri("README.ja.md", new Version(1, 8, 0))` | `https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.8.0/README.ja.md` | R3, R4 | Automated |
| A2 | `ReadmeUri("README.md", new Version(1, 8, 0))` | `…/blob/v1.8.0/README.md` | R3, R4 | Automated |
| A3 | `ReadmeUri("README.ja.md", null)` | `…/blob/main/README.ja.md` | R4 | Automated |
| A4 | `ReadmeUri("README.md", null)` | `…/blob/main/README.md` | R4 | Automated |
| A5 | `ReadmeUri("README.md", new Version(1, 10, 12))` | `…/blob/v1.10.12/README.md` (multi-digit parts kept) | R4 | Automated |
| A6 | `ReadmeUri("README.md", new Version(1, 8, 0, 0))` | `…/blob/v1.8.0/README.md` (revision dropped) | R4 | Automated |
| A7 | `ReadmeUri("README.md", new Version(1, 8))` | `ArgumentException` | 3.2 | Automated |
| A8 | `ReadmeUri(null, null)` / `ReadmeUri("", null)` | `ArgumentNullException` / `ArgumentException` | 3.2 | Automated |
| M1 | Dev build, Word with Japanese UI, Insert tab | **ヘルプ** (Help icon) appears between **ラベル** and **更新の確認**; hovering shows the Japanese screentip | R1, 3.3 | Manual |
| M2 | Dev build, press **ヘルプ** | The default browser opens `…/blob/main/README.ja.md`; no dialog in Word; Word stays responsive | R2, R3, R4 | Manual |
| M3 | Dev build, Word with English UI (File → Options → Language, display English), restart Word, press **Help** | Label `Help`, English screentip, and the browser opens `…/blob/main/README.md` | R3 | Manual |
| M4 | Release: Claude runs the same ClickOnce publish as `tools/New-Release.ps1` step 3 (`-p:ApplicationVersion=1.8.0.0`) into a folder in Claude's scratch directory, with `install.cmd` next to the output in `app\` as in the zip; nothing under `artifacts/` is touched and nothing is uploaded. After `MSBuild CorrectEqn.slnx -t:Clean`, the human runs that `install.cmd` and presses **ヘルプ** | The browser opens `…/blob/v1.8.0/README.ja.md`. Afterwards Claude uninstalls it and restores the dev build | R4 | Manual |
| M5 | Start failure (cannot be forced reliably: the default browser choice is protected by Windows) | Code review: every exception in `HelpCommand.Open` is caught and shown as in 3.4; nothing is rethrown | R5 | Review (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Codex cannot run MSBuild here (certificate store); Claude runs it. M1–M4 are checked by the human in Word;
Claude checks M5 in review.

## 9. Open questions

(none)
