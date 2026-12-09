# Release packaging: ClickOnce zip with a fixed-location installer

- Status: Approved
- Task ID: 20261209-release-packaging
- Branch: agents/release-packaging

---

## 1. Objective

Today the add-in can only be used by building it from source. Provide a release package that anyone (including the
author on another PC) can install without Visual Studio, and that installs a newer version over an older one without
uninstalling first.

Background: a VSTO add-in installed with ClickOnce remembers the location it was installed from. Installing a newer
version from the same location upgrades in place; installing from a different location fails ("another version is
currently installed and cannot be upgraded from this location") and requires uninstalling first. Release zips extracted
to a different folder each time would hit this. The installer script therefore copies the package to a fixed folder and
always installs from there.

## 2. Requirements

- R1: One command on the development PC produces a release zip for a given version.
- R2: A user installs by extracting the zip anywhere and running `install.cmd`; no administrator rights are needed when
  the prerequisites (.NET Framework 4.7.2, VSTO runtime) are already present.
- R3: Running `install.cmd` of a newer version upgrades an installed older version in place, wherever either zip was
  extracted.
- R4: Users find install, update and uninstall steps in the READMEs; the release procedure is in `docs/DEVELOPMENT.md`.

## 3. Design

> Everything in this section is **Fixed**.

### 3.1 Release script `tools/New-Release.ps1`

```
powershell -ExecutionPolicy Bypass -File tools/New-Release.ps1 -Version <major>.<minor>.<patch>
```

1. Refuses (non-zero exit, message, nothing produced) when:
   - `-Version` is not three non-negative integers;
   - the working tree has uncommitted changes (`git status --porcelain` not empty), so a release always matches a commit;
   - a Git tag `v<major>.<minor>.<patch>` greater than or equal to `-Version` exists (ClickOnce only upgrades to a higher
     version). Tags are compared numerically, not as strings.
2. Runs `dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release`; stops on failure.
3. Publishes the add-in with the Visual Studio MSBuild (ClickOnce `Publish` target, Release, `-warnaserror`) with the
   ClickOnce application version `<major>.<minor>.<patch>.0`, into `artifacts/publish/`. The publish output keeps the
   existing settings of `CorrectEqn.csproj` (bootstrapper `setup.exe` with the .NET Framework 4.7.2 and VSTO runtime
   prerequisites, update check, manifest signing with the configured certificate).
4. Creates `artifacts/CorrectEqn-<major>.<minor>.<patch>.zip` (replacing a previous file of that name) with this layout:
   ```
   install.cmd
   app/            ← the complete ClickOnce publish output (setup.exe, CorrectEqn.vsto, Application Files/...)
   ```
5. Prints the zip path and the next steps for the human: `git tag v<version>` and
   `gh release create v<version> <zip path>`. The script itself never creates tags, pushes, or uploads.

- No tracked file is modified by the script (the working tree is still clean afterwards).
- `artifacts/` is added to `.gitignore`.

### 3.2 Installer `install.cmd` (shipped in the zip; source in `tools/install.cmd`)

1. Copies the zip's `app` folder (next to `install.cmd`) to `%LOCALAPPDATA%\CorrectEqn\app`, replacing its previous
   contents exactly (files of an older version that are not in the new one are removed).
2. Runs `%LOCALAPPDATA%\CorrectEqn\app\setup.exe` and waits for it. `setup.exe` installs missing prerequisites, then
   installs or upgrades the add-in from `%LOCALAPPDATA%\CorrectEqn\app\CorrectEqn.vsto`. The first install shows the
   ClickOnce trust prompt (publisher cannot be verified); the user accepts it.
3. Messages (plain English; `install.cmd` contains ASCII characters only):
   - start: what is being installed and where it is copied;
   - success: install finished; restart Word if it is running;
   - failure: copy failed, or `setup.exe` returned non-zero (with its exit code).
   The window waits for a key press before closing (`pause`), so the messages can be read after double-clicking.
4. Exit code: 0 on success, non-zero on failure. If the `app` folder is missing next to `install.cmd` (e.g. run from
   inside the zip without extracting), report it and stop without touching `%LOCALAPPDATA%\CorrectEqn`.

> Amendment 2026-12-09 (approved by the human, category 4): the installer messages were Japanese. A UTF-8 batch file
> run with `chcp 65001` misreads the lines after multi-byte text (a `cmd.exe` defect: wrong exit code, fragments of
> lines run as commands), so `install.cmd` is ASCII-only with plain English messages. The human judged English fine
> for an installer whose users read LaTeX.

### 3.3 Uninstall

- Through Windows Settings → Apps → "CorrectEqn" (standard ClickOnce/VSTO uninstall). No uninstall script.
- `%LOCALAPPDATA%\CorrectEqn` may be deleted afterwards by hand (documented, not automated).

### 3.4 Documentation

- `README.md` / `README.ja.md`: replace "Installing" / 「インストール」 with: download the zip from GitHub Releases,
  extract anywhere, run `install.cmd`, accept the prompt, restart Word; updating = the same steps with the newer zip;
  uninstall as in 3.3. Note that the zip from Releases is the only supported way to install; keep "build from source"
  as a pointer to `docs/DEVELOPMENT.md` for developers.
- `docs/DEVELOPMENT.md`: a "Releasing" section with the 3.1 command and the manual tag/upload steps; that releases must
  be signed with the same certificate as earlier releases (a new certificate means users must uninstall first); the
  current certificate's expiry (2027-12-09) and that it must be renewed — by extending the same key, not creating a new
  one — before then; and that on the development PC a built add-in and an installed release share one Word add-in
  registration (see 9.).

## 4. Constraints

- Compatibility: Windows 10/11, Windows PowerShell 5.1 (no PowerShell 7 features), `cmd.exe`. Word 2013+ as before.
- Dependencies: none added. Zip creation with `System.IO.Compression` (built into .NET Framework / PowerShell 5.1);
  copying with built-in tools (e.g. `robocopy`; its exit codes 0–7 are success).
- Do not modify: Core, the add-in's code, tests, the signing settings in `CorrectEqn.csproj`. Other publish settings
  in `CorrectEqn.csproj` are changed only if the publish cannot be produced otherwise (record in `decisions.md`).
- Conventions (from `docs/DEVELOPMENT.md`): code and comments in English; Japanese only in user-facing strings
  (here: `README.ja.md`; the installer messages are English, see 3.2). The certificate file (`*.pfx`) is never committed or packaged.

## 5. Non-goals

- MSI/MSIX installers, a purchased code-signing certificate, GitHub Actions / CI builds.
- Automatic updates from the internet (the ClickOnce update check of the installed copy points to the local folder).
- An uninstall script; per-machine (all users) installation.
- Changing `AssemblyVersion` or the add-in's behavior.

## 6. Implementation freedom

- Internal structure of `New-Release.ps1` and `install.cmd`; how MSBuild is located (fixed path of the Visual Studio
  2026 installation or `vswhere`), and how the application version is passed to the publish.
- Wording of the `install.cmd` messages.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `New-Release.ps1 -Version 1.0.0` on a clean tree with no tags | Zip with `install.cmd` and `app/setup.exe`, `app/CorrectEqn.vsto`, `app/Application Files/CorrectEqn_1_0_0_0/...`; manifests carry version 1.0.0.0; `git status` still clean | R1 | Automated by Claude |
| A2 | `-Version 1.0` / `-Version x.y.z` | Refused, nothing produced | R1 | Automated by Claude |
| A3 | Working tree with an uncommitted change | Refused, nothing produced | R1 | Automated by Claude |
| A4 | Tag `v1.0.0` exists; `-Version 1.0.0`, then `-Version 0.9.9`, then `-Version 1.0.10` (with tag `v1.0.9`) | first two refused; the third succeeds (numeric comparison) | R1 | Automated by Claude (temporary local tags, deleted afterwards) |
| A5 | `install.cmd` run without an `app` folder next to it | Error message, non-zero exit, `%LOCALAPPDATA%\CorrectEqn` untouched | R2 | Automated by Claude |
| M1 | On a PC without CorrectEqn: extract the 1.0.0 zip to folder X, run `install.cmd`, accept the prompt, start Word | Installs without admin rights; messages readable; the 「LaTeX → 数式」 button converts `$x^2$` | R2 | Manual (human) |
| M2 | Then extract a 1.0.1 zip to a different folder Y and run its `install.cmd` | Upgrades without uninstalling; Settings → Apps shows one CorrectEqn; Word loads 1.0.1 | R3 | Manual (human) |
| M3 | Uninstall through Settings → Apps | Button gone after restarting Word | R2 | Manual (human) |
| A6 | READMEs and `docs/DEVELOPMENT.md` | Contain the steps of 3.4 | R4 | Review |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A1–A5 run by Claude, and M1–M3 by the human (preferably on the other PC; a 1.0.1 package for M2 is produced the
same way and is not released).

## 9. Open questions

- On the development PC, building the solution registers the add-in from `bin/` under the same registry key that a
  ClickOnce install uses, so the two replace each other. The plan is to document "do not install releases on the
  development PC (or run MSBuild `Clean` first, which unregisters the built add-in)". If M1–M3 are done on this PC, the
  built add-in has to be cleaned first and rebuilt afterwards.
