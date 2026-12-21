# Update recovery probes (issue #13)

Goal: learn (1) where the installed version can be read, and (2) what Word does at start when
`%LOCALAPPDATA%\CorrectEqn\app` is missing, older than the installation, newer and not installed, or broken, with
the VSTO update check running at every load.

Test versions 1.17.101-103 are built by `New-TestVersions.ps1` with `UpdateInterval=0`. The released 1.17.0 is
lower, so the add-in's own update check reports "up to date". All scripts log to `results.md` (one line per step).

Development PC rule (docs/DEVELOPMENT.md): a built add-in and an installed release share the Word registration.

| Step | Who | Action |
|---|---|---|
| 0 | Claude | `New-TestVersions.ps1` |
| 1 | Human, Claude | Close Word. `MSBuild CorrectEqn.slnx -t:Clean` (removes the development registration); `Get-InstallState.ps1 -Label before` |
| 2 | Human | `Install-First.ps1 -Version 1.17.101`; choose Install in the setup dialog |
| 3 | Claude | `Get-InstallState.ps1 -Label installed-101` (question 1: is 1.17.101 in Windows Apps?) |
| 4 | Human | Start Word; press the update check button; note the version in the message; close Word |
| 5 | Claude | `Set-AppFolder.ps1 -Version 1.17.102`; `Install-Silently.ps1`; `Get-InstallState.ps1 -Label silent-102` (question 1: does the entry change to 1.17.102?) |
| 6a-6d | Human, Claude | For each state below, Claude sets the folder, the human starts Word, reports every dialog and the version the update check button shows, closes Word; Claude logs `Get-InstallState.ps1` |
| 7 | Claude, Human | `Uninstall-Test.ps1`; rebuild Release (restores the development registration) |

States of step 6 (installed version 1.17.102 at the start of each; Claude reinstalls 1.17.102 silently between states
if a state changed it):

- 6a `Set-AppFolder.ps1 -Missing`
- 6b `Set-AppFolder.ps1 -Version 1.17.101` (older)
- 6c `Set-AppFolder.ps1 -Version 1.17.103` (newer, not installed)
- 6d `Set-AppFolder.ps1 -Version 1.17.102 -Broken` (no `Application Files`)
