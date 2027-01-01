# CorrectEqn developer guide

## Prerequisites

- Windows with Word 2013 or later (desktop) for running the add-in.
- Visual Studio 2026 with the *Office/SharePoint development* workload (VSTO tooling, MSBuild).
- .NET SDK for `dotnet format` and `dotnet test`.

## Git hooks

Enable the repository's hooks once per clone:

```sh
git config core.hooksPath .githooks
```

`.githooks/commit-msg` rejects commit messages with GitHub issue-closing keywords (`Fixes #N`, `closes: owner/repo#N`,
an issue URL, …): issues are closed by the pull request's description, so refer to them in commits as `Issue #N` or
`Part of #N`. `tools/checks/Test-CommitMsgHook.ps1` checks the hook and the setting.

`.githooks/pre-commit` rejects a commit when any tracked file in the index (outside `.githooks/`) contains an absolute
local path, and `.githooks/commit-msg` rejects such a path in the commit message too; both use
`.githooks/check-local-paths.sh`. It finds drive-letter paths (a letter, a colon and a slash or backslash, also
JSON-escaped), the current user's home folder in Windows, Git Bash and Unix spellings, and UNC paths (exactly two
leading backslashes, or four when JSON-escaped, so that a LaTeX row break followed by a command such as `\\\hline` is
not one). Write paths relative to the repository, or with placeholders such as `<repository>` and `%LOCALAPPDATA%`. A
string that must stay can be listed in `.githooks/local-path-allowlist` (one fixed string per line, `#` for comments);
it must cover the whole path, and other paths on the same line are still reported. If the check itself cannot run, the
commit is rejected. Run its self-test with Git for Windows' sh: `sh .githooks/test-local-paths.sh`.

## Building

- The add-in manifest must be signed. Create a certificate in the CorrectEqn project's **Properties → Signing**
  (a test certificate is enough for local use). Certificate files (`*.pfx`) are ignored by Git and must not be committed.
- Building the solution registers the add-in for the current user (HKCU), so Word loads it at its next start.

```sh
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
```

Use the MSBuild installed with Visual Studio
(`C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe`), which has the VSTO build
targets.

## Diagnostic log

Build with `-p:Configuration=Debug` to append diagnostics to
`%LOCALAPPDATA%\CorrectEqn\debug.log`. The log is rotated to `debug.log.old` only at the start of a conversion once it is past
1 MiB, so one conversion's entries stay in one file.
A Debug build registers `bin\Debug\CorrectEqn.vsto`; build Release again to switch back.
Release builds never log. After changing logging calls, check both builds:

```sh
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/checks/Test-DebugLog.ps1 -Configuration Debug
```

The script reads the IL of `bin\<Configuration>\CorrectEqn.dll`: Release must contain no call to `DebugLog`, and Debug
must contain the calls.

The log contains the LaTeX of converted ranges, so formulas of unpublished work can end up in it.
The add-in never sends it anywhere. Check it before sharing (for example in an issue), and delete it
when no longer needed.

## Validation

Run these before committing; all must pass.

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

`Test-ConversionHarness.ps1` shows real message boxes; `Invoke-OnOwnDesktop.ps1` runs it on a desktop
of its own, where they cannot take the keyboard focus. `Test-EditorWindow.ps1` runs its window on a desktop of its own.

The tests cover `CorrectEqn.Core` and `CorrectEqn.Update`. Behavior inside Word (insertion, undo, paragraph handling,
equation numbers, rendering, the update flow) is checked by hand in Word; the manual checks of each task are listed in
its spec under `.agents/tasks/`.

`ReferenceConsistencyTests` checks command names in backticks in the Supported / Approximate / Not supported sections
of the LaTeX reference (`docs/LATEX-REFERENCE.md`, `docs/LATEX-REFERENCE.ja.md`). Adding or moving a command must keep these checks consistent; prose outside backticks is free.

- C1: Supported names work in strict math conversion or are also named in Approximate or Not supported.
- C2: Not supported names are rejected in strict math conversion or are also named in Supported.
- C3: Every name in the independent amssymb list works or is named in Not supported.
- C4: Names in the implementation tables are documented in Supported, allowing the amssymb and lowercase Greek ranges.
- C5: Approximate substitution pairs match the implementation, and standalone originals are rejected in strict mode.
- C6: English and Japanese sections name the same commands and list the same substitutions.

Name a command in Supported if it works somewhere in math; it may also be named in Not supported to describe places
where it does not work. If it works only outside math, name it in Not supported, as with `\ref` / `\eqref` / `\pageref`.

Test Explorer in Visual Studio can show fewer tests than `dotnet test` runs. A theory whose data cannot survive
discovery intact, such as strings with unpaired surrogates, uses `[MemberData(..., DisableDiscoveryEnumeration = true)]`
(`CoverageTests.ConversionErrorsHaveExactKindAndPosition`). Test Explorer lists such a theory as one test, but the run
executes every row. The difference is expected, not a missing or duplicated test. `dotnet test --list-tests` shows
the discovered count.

## User documentation

The user documents come in English and Japanese, `*.md` and `*.ja.md`. Each one has a role, and a change is
written in the document whose role it fits:

| Document | Role |
|---|---|
| `README.md` | Overview, one line per feature, requirements, installation steps, getting started, links |
| `docs/USAGE.md` (user guide) | Every operation: buttons, windows, keys, messages, where it works, limits |
| `docs/LATEX-REFERENCE.md` (LaTeX reference) | Accepted LaTeX, spacing and style rules, macro definition syntax, approximate conversion rules, unsupported LaTeX |
| `docs/DEVELOPMENT.md`, `docs/WORD-BEHAVIOR.md` | Implementation details and Word's behaviour, for developers |

- The README lists a feature in one line and links to the guide. It has no key-by-key behaviour, no command lists, no
  rule details and no messages, and it stays at about 100 lines per language. A new feature gets a README line only
  when it is a new kind of operation; otherwise it goes only into the guide or the reference.
- An operation that depends on LaTeX rules (macros, approximate conversion) is described in the guide, which links to
  the rules in the reference; the reference links back to the guide for the operation.
- Links between repository documents are relative (`docs/USAGE.md` from the README, `USAGE.md`, `../README.md`
  from `docs/`), so a page opened at a release tag links to the same release. `DocumentLinksTests` checks this.
- The Help button opens `docs/USAGE.md` / `docs/USAGE.ja.md` at the running version's tag (`HelpCommand`); keep these
  paths or change the string table with them.

Wording rules for every user document:

- User documents describe the product for users, not development history or implementation details.
- Each language version must be understandable on its own, without the other version, the source code, or the development history.
- The English and Japanese versions describe the same functionality, behavior, and limitations, but need not be literal translations. Prefer natural, clear wording in each language over sentence-by-sentence correspondence.
- Describe what users can do, what they get, and what is lost or limited, not how the implementation works. Name the commands and environments users write, not internal categories (e.g. not "fixed-style structures").
- Describe the current behavior. Avoid release-note wording ("still", "now", "as before"; 「引き続き」「従来どおり」) unless history is relevant.
- Use one term per concept in each language (e.g. ディスプレイスタイル, not also 表示スタイル), and do not reuse a term with two meanings (e.g. 本文 for both the main text story and text outside math).
- Keep one feature per paragraph; start a new paragraph rather than appending to an existing one.
- When the documentation alone does not settle a behavior, check the implementation or the actual behavior before writing it.
- When changing either language version, review the other for the same meaning.

## Label bookmark names

A label is stored in a bookmark named with the reserved prefix `CEq_` and a reversible ASCII encoding of the label
(`EquationReference`): ASCII lowercase letters and digits stay as they are; `:` `-` `.` `_` become `_c` `_h` `_d`
`_u`; an uppercase letter becomes `_k` and its lowercase letter; every other UTF-16 code unit becomes `_x` and four
hexadecimal digits. The encoded part may be at most 36 characters (`MaxEncodedLength`). For example, `eq:energy`
becomes `CEq_eq_cenergy`. The user guide states the resulting length rule per UTF-16 code unit.

## Spacing corrections in the output

For the spacing corrections that the LaTeX reference describes, `:`, `!`, `\triangle`, `\And` (with its two spaces),
relations written next to `:`, `\And`, `\xrightarrow`, or `\xleftarrow` (as in `x := y`), and a sign written right
after or before them (as in `x := -1`) are placed in a box (`m:box`). The probes behind this are in
[WORD-BEHAVIOR.md](WORD-BEHAVIOR.md) (Rendering).

## Story conversion checks

Close Word and build the add-in with `EnableTestAutomation=true`. This defines `TEST_AUTOMATION` in the add-in
for either configuration. Check that the build contains the automation entry and that its message recorder works
before running the scripts.

```sh
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Present
powershell -ExecutionPolicy Bypass -File tools/checks/Test-MessageRecorder.ps1 -Configuration Release
```

Each script starts its own hidden Word through `tools/harness/ConversionHarness.ps1` and runs conversions and pastes
inside Word through the test automation entry. The harness refuses to start the checks if Word loaded a different
build. The add-in's messages are recorded instead of shown, in both Word and PowerShell, and the harness answers
them: OK, or No unless `AnswerYesNext` was called. It still reads and answers any real dialog in either process.
The harness reports messages shown outside a conversion or paste with the next call as `STRAY: …`, so a check
that does not expect them fails.

```sh
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-StoryConversions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TrackedRevisions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-LabelAddition.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-LabelRename.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-PageReferences.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-SidesetDialog.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-CaretShapeAnchors.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-PasteLatex.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-PasteReplace.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-UnavailableDocuments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-EditorComments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-EditorConditions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-EditorReadBack.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-EditorRestore.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-PrimeSpacing.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TexLogo.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-EditorReferences.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-PasteAfterMath.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TrackedParagraphEnd.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-SectionBreaks.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TrackedLabelReplace.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-TrackedDisplayReplace.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-SelectedSpace.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-FieldCodeSelection.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 600 tools/word-checks/Test-PageBreakParagraph.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-ContentControls.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 tools/word-checks/Test-ReadingLayoutDefault.ps1
```

`Invoke-OnOwnDesktop.ps1` starts each check on a desktop of its own, so neither its Word nor a message box can take
the keyboard focus; a check run without it still can. When the check ends, the runner waits up to 60 s for the check's
Word to quit, then ends a Word still left on that desktop and reports it, with any document Word will offer to recover
in its next session; the check then counts as failed. It never ends a Word that has a window on the user's desktop.
If the runner itself was stopped, the next run names the Word left behind; `Invoke-OnOwnDesktop.ps1 -CleanUp` ends it.
When the runner cannot tell for certain that a Word is the check's, it leaves it running and reports why. The recovery
line shows a document's full path, which can be one of yours: leave it out of issues and records.
The runner itself starts even while Word runs, so scripts that start no Word, such as `Test-ConversionHarness.ps1`,
run through it while Word is open. `tools/harness/Test-OwnDesktop.ps1` checks the runner (Word closed).

Word keeps the view a document was last switched to for later sessions, the human's Word included. A check that
switches a document to Read Mode closes it with `Close-HarnessDocument`, which turns Read Mode off first.
`Test-ReadingLayoutDefault.ps1` exits 1 when a new Word session opens a saved document in Read Mode.

Word on this PC loads the test build until the next normal build. After the checks, rebuild without the property
to restore the normal add-in.

```sh
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release
```

## Render checks

To look at how converted equations render (the "render check" criteria of task specs), list samples in a
tab-separated file (id, `Inline` or `Display`, LaTeX) and run, with Word closed:

```sh
powershell -ExecutionPolicy Bypass -File tools/render/Invoke-ConversionRender.ps1 -Samples tools/render/samples/style-switches.tsv
```

It converts each sample with the built `CorrectEqn.Core.dll` and writes contact sheets (`sheet<n>.png`) to
`%TEMP%\CorrectEqn-conversion-render`. Inline samples are set between text so that Word renders them as inline math.
Sample files used by earlier tasks are kept in `tools/render/samples/`.

To time how long Word takes to insert, lay out and render converted equations (for example deeply nested
ones), run, with Word closed:

```sh
powershell -ExecutionPolicy Bypass -File tools/render/Measure-EquationLayout.ps1 -Samples tools/render/samples/layout-chains.tsv
```

It reads the same sample files, takes the `CorrectEqn.Core.dll` to use with `-Dll` (the built Release by default), and
writes one line per sample to the console and to `layout.log`, and a PNG of each rendering, in
`%TEMP%\CorrectEqn-layout`. Running it with two builds and comparing the PNGs shows whether a change alters the
rendering.

## Releasing

Users install from a zip on GitHub Releases (see the README). To make one:

```sh
powershell -ExecutionPolicy Bypass -File tools/release/New-Release.ps1 -Version 1.2.0
```

The script refuses to run when the working tree has uncommitted changes or when a tag `v<version>` at or above the
requested version exists (ClickOnce upgrades only to a higher version). It runs the tests, publishes the add-in with
ClickOnce into `artifacts/publish/`, and writes `artifacts/CorrectEqn-<version>.zip` containing `install.cmd` and the
publish output in `app/`. `New-Release.ps1` disables test automation for the build and checks the published
`CorrectEqn.dll.deploy` for its absence and for the embedded scratch template before creating the zip. It does not
tag, push or upload; it prints those commands:

```sh
git tag v1.2.0
git push origin v1.2.0
gh release create v1.2.0 artifacts/CorrectEqn-1.2.0.zip
```

How the installer works: ClickOnce upgrades an add-in only from the location it was first installed from.
`install.cmd` (source: `tools/release/install.cmd`) therefore copies `app/` to `%LOCALAPPDATA%\CorrectEqn\app` and runs
`setup.exe` from there, so every release is installed from the same place wherever the zip was extracted.
It also removes the mark of the web (`Zone.Identifier`) from that copy: Office treats a marked add-in as coming
from the internet zone and refuses a self-signed one without even asking (`robocopy` copies the mark along).
Keep `install.cmd` ASCII-only: `cmd.exe` misreads batch files with multi-byte text when the code page is UTF-8.

How the updater works: the ribbon checks the latest GitHub release, and an optional background check at Word start
runs at most once in 24 hours. Only accepting the update downloads a package. It verifies the digest (when supplied),
zip paths, layout and manifest version, replaces `%LOCALAPPDATA%\CorrectEqn\app`, then runs
`VSTOInstaller.exe /Silent /Install "<folder>\CorrectEqn.vsto"`. An installer failure restores the old folder only
when the Windows Apps entry then names another known version; when it names the new version, the update counts as
installed; when it cannot be read, or the installer's exit cannot be confirmed (it may still install from `app`),
the new folder and any backup are kept.
Folder renames and deletions in the replacement and the rollback are retried up to 20 times, 100 ms apart,
after an access-denied or sharing-violation error, as antivirus scanners cause by reading files just written.
A leftover `app.old` is deleted only when the Windows Apps entry of this installation names a version that
`app` holds completely (every file both manifests list, at its size and SHA-256); when `app.old` is that
version instead, it is moved back to `app` first; otherwise the update stops and keeps both folders.
While any VSTOInstaller process runs, an update stops before changing any folder.
The running session keeps its version; the next Word start uses the update. Settings and the last check result live
in `%LOCALAPPDATA%\CorrectEqn\update.json`.

Experiment E1 (2026-12-11, task 20261211-update-check, Word 64-bit, 1.6.0 to 1.7.0) showed that replacing the folder
alone left the ClickOnce cache and Windows Settings at 1.6 even after two Word restarts. The silent installer returned 0
and installed 1.7, even while Word still ran 1.6; Word loaded the update after restarting. The registered Manifest
stayed at the same file URI. After uninstalling removed trust, silent installation returned -300 and installed nothing.
This update path therefore requires an installed, trusted copy signed with the same certificate.

Field check (2026-12-12, release 1.9.0): on a user's PC that had never been used for development (no repository,
no build, add-in installed only with `install.cmd` from the 1.8.0 zip on GitHub Releases), **Check for Updates**
offered 1.9.0, installed it from GitHub, and Word used 1.9.0 from its next start. This is the first check of the
update path with real releases rather than test versions.

The updater relies on the tag `v<version>`, asset `CorrectEqn-<version>.zip`, and the existing zip layout with
`app/CorrectEqn.vsto`. Releases must not be drafts or pre-releases, and must use the same signing certificate.

Signing certificate:

- Every release must be signed with the same certificate (key pair) as the earlier ones. A release signed with a
  different key is a different publisher to ClickOnce, and users have to uninstall the old version first.
- The current certificate expires on 2027-12-09. Renew it before then while keeping the same key pair.
  Installed copies are expected to keep working after expiry, but releases signed with an expired certificate may
  fail to build or install (not tried yet), so do not let it lapse.
- Keep a backup of the certificate (with its private key) outside the repository.

On the development PC, a built add-in and an installed release use the same Word add-in registration
(`HKCU\Software\Microsoft\Office\Word\Addins\CorrectEqn`), so whichever was registered last is loaded. Do not install
releases on the development PC; to try one there, run `MSBuild CorrectEqn.slnx -t:Clean` first (which removes the
built add-in's registration), and uninstall the release before building again.

## Project layout

| Project | Contents |
|---|---|
| `CorrectEqn.Core` | LaTeX parser and OMML generator. SDK-style, `net472`, nullable enabled. |
| `CorrectEqn.Core.Tests` | xUnit tests for the converter. SDK-style, `net472`, nullable enabled. |
| `CorrectEqn.Update` | Release lookup, package verification and installation, update settings and schedule. BCL only, no Office. SDK-style, `net472`, nullable enabled. |
| `CorrectEqn.Update.Tests` | xUnit tests for `CorrectEqn.Update` (temporary folders, fake installer). SDK-style, `net472`, nullable enabled. |
| `CorrectEqn` | VSTO Word add-in (.NET Framework 4.7.2): ribbon button, selection handling, insertion, undo, equation-number update. |

Source files are grouped by area into folders, and a file's namespace is its project's root namespace plus its folder
path (`.editorconfig`: `dotnet_style_namespace_match_folder`). Put a new file into the folder of its area; start a
new folder only for an area with at least two files. The entry points and types that every stage uses stay at the
project root.

| Folder | Area |
|---|---|
| `CorrectEqn.Core/` (root) | Entry points and shared types: `LatexInput` (with `MathMode`, `LatexConversionException`), `EquationSource`, `OmmlConverter`, `ApproximateConversion`, `OpenXmlNamespaces` |
| `CorrectEqn.Core/Latex/` | LaTeX knowledge: lexer, command tables, macros, colors, approximation table, `array` column specifications, locating math in text |
| `CorrectEqn.Core/Parsing/` | The parser that produces OMML (`LatexParser` and its parts) and its nesting limits |
| `CorrectEqn.Core/Writing/` | Writing an equation back as LaTeX (`OmmlLatexWriter` and its parts) |
| `CorrectEqn.Core/Numbering/` | Equation number field codes, labels and references |
| `CorrectEqn.Core/Editor/` | Editing rules of the LaTeX editor |
| `CorrectEqn/Conversion/` | Converting and inserting into the document, and reading the macro file |
| `CorrectEqn/Editor/` | The LaTeX editor's window and text box |
| `CorrectEqn/Commands/` | Ribbon commands other than conversion and labels: editor, help, update, macro file |
| `CorrectEqn/Numbering/` | Equation fields and the Labels window |
| `CorrectEqn/UI/` | Ribbon, message boxes, strings, windows over Word, the icon |
| `CorrectEqn/Diagnostics/` | Debug log and the test automation entry |
| `CorrectEqn/` (root) | `ThisAddIn` and generated files (`Properties/`, designer files), `Resources/` |
| `CorrectEqn.Core.Tests/` | Mirrors the Core folders for tests of one component; tests through `OmmlConverter` are under `Conversion/` by topic (`Symbols`, `Spacing`, `Styles`, `Environments`, `Macros`); tests that read the documents are under `Documentation/` |

| File | Role |
|---|---|
| `CorrectEqn.Core/LatexInput.cs` | Public types and `LatexInputReader` (delimiters, inline/display decision) |
| `CorrectEqn.Core/EquationSource.cs` | Reads a text as an insertion does (reference, delimiters, conversion, approximation offer); shared by insertion and the editor's check |
| `CorrectEqn.Core/Latex/LatexSuggestions.cs` | Suggests known names one edit away from an unsupported command or environment, asking the converter |
| `CorrectEqn.Core/Editor/LatexVocabulary.cs` | Names the editor completes, gathered from the symbol tables and Core's string literals and kept when the converter accepts them strictly |
| `CorrectEqn.Core/Editor/LatexCompletion.cs` | When the editor shows the completion list and what accepting a name does |
| `CorrectEqn.Core/EquationCorrection.cs` | Offers a correction of one misspelled name when it is certain (places the converter reads, paired environments, strict conversion) |
| `CorrectEqn.Core/Latex/LatexMathLocator.cs` | Locates delimited math around a caret, respecting escapes and non-text obstacles |
| `CorrectEqn.Core/Editor/BraceCompletion.cs` | Brace completion rules of the LaTeX editor (escaped braces by backslash parity) |
| `CorrectEqn.Core/Editor/BracketMatch.cs` | Which brackets and `\left`/`\right` spans belong together in the editor |
| `CorrectEqn.Core/Editor/LatexHighlight.cs` | Which ranges of the editor's text are commands, environment names, syntax symbols and comments, for the editor's colours |
| `CorrectEqn.Core/Editor/LatexErrorMark.cs` | Which token to underline at the live check's error position |
| `CorrectEqn.Core/Editor/LatexFind.cs` | Find and replace API, text search and literal edits |
| `CorrectEqn.Core/Editor/StructureReader.cs` | Reads equations and fragments into sequences of items at their original source positions |
| `CorrectEqn.Core/Editor/LatexStructure.cs` | Matches sequences, corrects braces and command boundaries, and checks each replacement |
| `CorrectEqn.Core/Parsing/StructureRecorder.cs` | Records the parser's item, argument and body ranges for structure search |
| `CorrectEqn.Core/Editor/EditorAppearanceSettings.cs` | Reads the items of the editor's editor.json |
| `CorrectEqn.Core/Parsing/LatexParser.cs` | Recursive-descent parser that produces OMML elements: state, tokens, sequences, primaries and argument readers |
| `CorrectEqn.Core/Parsing/LatexParser.Styles.cs` | Parser: style scopes (`\displaystyle` and the others) and their size boxes |
| `CorrectEqn.Core/Parsing/LatexParser.Color.cs` | Parser: `\color`, `\textcolor` and color specifications |
| `CorrectEqn.Core/Parsing/LatexParser.Numbering.cs` | Parser: equation numbers, `\label` and equation arrays |
| `CorrectEqn.Core/Parsing/LatexParser.Constructs.cs` | Parser: text, fractions, phantoms, radicals, arrows, boxes, braces, negation and fonts |
| `CorrectEqn.Core/Parsing/LatexParser.Delimiters.cs` | Parser: auto-sized and sized delimiters, `\left` … `\right` |
| `CorrectEqn.Core/Parsing/LatexParser.Scripts.cs` | Parser: subscripts and superscripts, `\prescript`, `\sideset` and large operators |
| `CorrectEqn.Core/Parsing/LatexParser.Functions.cs` | Parser: function names and the extent of their arguments |
| `CorrectEqn.Core/Parsing/LatexParser.Environments.cs` | Parser: `\begin` … `\end` environments, matrices and `cases` |
| `CorrectEqn.Core/Latex/LatexMacros.cs` | Immutable macro definitions, token expansion, and original-position mapping |
| `CorrectEqn.Core/Latex/LatexSymbols.cs` | Lookup tables of supported commands, symbols and environments |
| `CorrectEqn.Core/OmmlConverter.cs` | `OmmlConverter`, OMML helpers, `FlatOpcPackage` for `Range.InsertXML` |
| `CorrectEqn/Diagnostics/DebugLog.cs` | Local Debug-only diagnostic log with guarded messages and rotation |
| `CorrectEqn/Commands/UpdateCommand.cs` | Manual update flow, silent startup check, and ribbon update state |
| `CorrectEqn.Update/ReleaseFeed.cs`, `ReleaseInfo.cs`, `ReleaseClient.cs` | Release metadata and bounded HTTPS requests |
| `CorrectEqn.Update/Deployment.cs`, `InstalledVersion.cs`, `VstoInstaller.cs`, `UpdateException.cs`, `InstallerUnconfirmedException.cs` | Package verification, folder rollback, silent VSTO installation and errors |
| `CorrectEqn.Update/UpdateSettings.cs`, `UpdateSchedule.cs` | Persistent settings and 24-hour scheduling |
| `CorrectEqn/UI/LatexRibbon.cs` | Ribbon XML and control callbacks |
| `CorrectEqn/Numbering/EquationLabelView.cs` | Read-only equation label command and modal reference-copy window |
| `CorrectEqn/UI/WordDialog.cs` | Shows windows over Word and returns the focus to the document when they close |
| `CorrectEqn/UI/AppIcon.cs` | The add-in's window icon, read from `Resources/CorrectEqn.ico` |
| `CorrectEqn/Resources/CorrectEqn.ico` | Window icon; generated by `tools/release/New-Icon.ps1` |
| `CorrectEqn/Resources/ScratchTemplate.dotx` | Minimal template of the hidden document an inline equation for a rich text content control is built in; generated by `tools/release/New-ScratchTemplate.ps1` |
| `CorrectEqn/Commands/HelpCommand.cs` | Opens the user guide (`docs/USAGE.md`) on GitHub: at the running version's tag for an installed copy, on `main` otherwise |
| `CorrectEqn/Conversion/LatexSelectionConverter.cs` | Coordinates conversion and pasting, refusal checks and undo records |
| `CorrectEqn/Commands/LatexEditorCommand.cs` | LaTeX editor command: checks the target, reads an edited equation and opens the editor window |
| `CorrectEqn/Editor/EditorWindow.cs` | LaTeX editor window: buttons, live error check and the move to the error, closing and insertion, the find panel's keys |
| `CorrectEqn/Editor/LastEditorInsertion.cs` | The text of the last equation inserted from the LaTeX editor and the checks that restore it |
| `CorrectEqn/Editor/EditorFindPanel.cs` | Find and replace controls, search settings, selection, edits and messages for one editor session |
| `CorrectEqn/Editor/LatexTextBox.cs` | The editor's RichEdit 4.1 text box: keys, brace and indent edits, plain paste |
| `CorrectEqn/Editor/ImeCompositionState.cs` | Whether an IME composition is open in the text box, inside Word (TSF) and outside |
| `CorrectEqn/Editor/EditorShortcuts.cs` | Ctrl shortcuts the text box blocks |
| `CorrectEqn/Editor/EditorContextMenu.cs` | The text box's context menu |
| `CorrectEqn/Editor/EditorHighlighter.cs` | The editor's text colours by kind and the background highlight of the matching brackets, through TOM |
| `CorrectEqn/Editor/EditorAppearance.cs` | The editor's font and colours: loads editor.json and resolves the font and its charset |
| `CorrectEqn/Conversion/TrackedText.cs` | Reads text and paragraphs without left-out revisions |
| `CorrectEqn/Conversion/ConversionTarget.cs` | Finds and checks the conversion target, and checks a target for inserted content |
| `CorrectEqn/Conversion/InsertionState.cs` | Inserts content, places the caret and rolls back failed insertions |
| `CorrectEqn/Numbering/EquationFields.cs` | Identifies and updates equation fields and builds reference codes |
| `CorrectEqn/Conversion/LatexErrorText.cs` | Formats conversion errors and asks about approximations |
| `CorrectEqn/Conversion/EditorConditions.cs` | The conversion conditions of one LaTeX editor session (macros and paragraph coverage) |
| `CorrectEqn/Conversion/LatexOrigin.cs` | Where the LaTeX of an insertion comes from: selection, clipboard or editor; chooses the wording of some messages |
| `CorrectEqn/UI/Messages.cs` | Shows message boxes and formats unexpected errors |
| `CorrectEqn/ThisAddIn.cs` | Add-in entry point; returns the ribbon |
| `CorrectEqn/Diagnostics/TestAutomation.cs` | Automation entry for the Word checks (`TEST_AUTOMATION` builds only). Can run a helper assembly's static method in Word |

Scripts used outside the build are under `tools/`, one folder per purpose. Put a new script into the folder of its
purpose. Scripts find the repository and each other relative to their own folder (`$PSScriptRoot`), so moving one
means updating those paths and the scripts that call it.

| Folder | Purpose |
|---|---|
| `tools/release/` | Building the release zip and the files it ships |
| `tools/checks/` | Checks of the repository and of built assemblies that need no Word |
| `tools/harness/` | Shared code for scripts that drive a hidden Word; the other Word scripts dot-source it |
| `tools/word-checks/` | The Word checks run after an `EnableTestAutomation` build (see Story conversion checks) |
| `tools/render/` | Rendering converted samples and hand-written OMML in a hidden Word, and their sample files |
| `tools/probes/` | One-off measurements and probes of Word behaviour, kept for rerunning |
| `tools/compare/` | Comparing outputs of two builds, or the content of documents before and after a split |
| `tools/demo/` | Recording the README demo GIF (see `tools/demo/README.md`) |

| File | Role |
|---|---|
| `tools/release/New-Release.ps1` | Builds the release zip (see Releasing) |
| `tools/release/New-Icon.ps1` | Draws the window icon |
| `tools/release/New-ScratchTemplate.ps1` | Writes the scratch template |
| `tools/release/install.cmd` | Installer shipped in the release zip |
| `tools/checks/Test-WindowIcon.ps1` | Checks the window icon file and, after the Release build, that the add-in embeds it |
| `tools/checks/Test-ScratchTemplate.ps1` | Checks the scratch template file and, after the build, that the add-in embeds it |
| `tools/checks/Test-CommitMsgHook.ps1` | Checks that `.githooks/commit-msg` rejects issue-closing keywords and local paths, and that `core.hooksPath` is set (see Git hooks) |
| `tools/checks/Test-DebugLog.ps1` | Checks that Release has no `DebugLog` calls and Debug has them (see Diagnostic log) |
| `tools/checks/Test-InstallerRunning.ps1` | Checks that the updater detects a running process named VSTOInstaller |
| `tools/checks/Test-TestAutomation.ps1` | Checks a built add-in for the presence or absence of the test automation entry |
| `tools/checks/Test-MessageRecorder.ps1` | Checks the test automation build's message recorder without Word (see Story conversion checks) |
| `tools/checks/Test-EditorTextBox.ps1` | Checks the LaTeX editor's text box (edits, undo and redo, blocked shortcuts, bracket highlight, syntax colours, plain copy, fonts and colours) in a hidden control of the built add-in |
| `tools/checks/Test-EditorWindow.ps1` | Checks the LaTeX editor window's move to the error (status line click and F8) and the find panel's keys and actions in a hidden window of the built add-in, on a desktop of its own |
| `tools/harness/ConversionHarness.ps1` | Runs the built converter in a hidden Word, records the add-in's messages and answers message boxes |
| `tools/harness/HarnessSnapshots.cs` | State readers the Word checks run inside Word through the test automation entry |
| `tools/harness/Test-ConversionHarness.ps1` | Checks the harness's dialog handling without Word |
| `tools/harness/Invoke-OnOwnDesktop.ps1` | Runs a check on a desktop of its own and ends a Word it leaves behind (see Story conversion checks) |
| `tools/harness/Test-OwnDesktop.ps1` | Checks `Invoke-OnOwnDesktop.ps1` with Word (Word closed) |
| `tools/harness/FlatOpc.ps1` | Builds the Flat OPC package that `Range.InsertXML` takes, for the tools scripts |
| `tools/word-checks/Test-StoryConversions.ps1` | Checks conversions across stories, sections and text boxes (see Story conversion checks) |
| `tools/word-checks/Test-TrackedRevisions.ps1` | Checks conversions with tracked changes across markup views (see Story conversion checks) |
| `tools/word-checks/Test-LabelAddition.ps1` | Checks adding labels from the Labels window (see Story conversion checks) |
| `tools/word-checks/Test-LabelRename.ps1` | Checks renaming labels from the Labels window (see Story conversion checks) |
| `tools/word-checks/Test-PageReferences.ps1` | Checks page references to labeled equations (see Story conversion checks) |
| `tools/word-checks/Test-SidesetDialog.ps1` | Checks the sideset approximation dialog (see Story conversion checks) |
| `tools/word-checks/Test-PasteLatex.ps1` | Checks pasting LaTeX at the cursor or over a selection (see Story conversion checks) |
| `tools/word-checks/Test-PasteReplace.ps1` | Checks replacing a selected equation with Paste LaTeX (see Story conversion checks) |
| `tools/word-checks/Test-CaretShapeAnchors.ps1` | Checks conversions next to text box anchors (see Story conversion checks) |
| `tools/word-checks/Test-UnavailableDocuments.ps1` | Checks that conversion is refused in Read Mode and in documents restricted to filling in forms (see Story conversion checks) |
| `tools/word-checks/Test-EditorComments.ps1` | Checks that the LaTeX editor refuses an equation a posted comment would lose, and keeps comments that enclose or touch it (see Story conversion checks) |
| `tools/word-checks/Test-EditorConditions.ps1` | Checks that a LaTeX editor session opens, checks and inserts with the conditions read when it opened (see Story conversion checks) |
| `tools/word-checks/Test-EditorReadBack.ps1` | Checks that the LaTeX editor opens equations as `WordOpenXML` returns them and that an unedited replacement keeps them (see Story conversion checks) |
| `tools/word-checks/Test-EditorRestore.ps1` | Checks when the LaTeX editor restores the last insertion's source and when it writes the equation back as LaTeX (see Story conversion checks) |
| `tools/word-checks/Test-PrimeSpacing.ps1` | Checks that the space after an inline equation ending with a prime survives conversion and insertion (see Story conversion checks) |
| `tools/word-checks/Test-TexLogo.ps1` | Checks the TeX and LaTeX logos converted outside math (see Story conversion checks) |
| `tools/word-checks/Test-EditorReferences.ps1` | Checks that replacing an equation with a reference from the LaTeX editor leaves the reference outside math (see Story conversion checks) |
| `tools/word-checks/Test-PasteAfterMath.ps1` | Checks that a reference or a TeX logo pasted right after an inline equation stays outside it (see Story conversion checks) |
| `tools/word-checks/Test-TrackedParagraphEnd.ps1` | Checks insertions at a paragraph's end with Track Changes on (see Story conversion checks) |
| `tools/word-checks/Test-SectionBreaks.ps1` | Checks that section breaks survive conversion, paste and editor insertion (see Story conversion checks) |
| `tools/word-checks/Test-TrackedLabelReplace.ps1` | Checks replacements of labelled equations with Track Changes on (see Story conversion checks) |
| `tools/word-checks/Test-TrackedDisplayReplace.ps1` | Checks replacements of display equations with Track Changes on (see Story conversion checks) |
| `tools/word-checks/Test-SelectedSpace.ps1` | Checks that white space selected around the LaTeX stays after conversion, and that a display equation takes the plain white space left in its paragraph and refuses anything else there (see Story conversion checks) |
| `tools/word-checks/Test-FieldCodeSelection.ps1` | Checks that a selection inside a field's code is refused as not plain text (see Story conversion checks) |
| `tools/word-checks/Test-PageBreakParagraph.ps1` | Checks that a page break ending its paragraph is refused before Word hangs (see Story conversion checks) |
| `tools/word-checks/Test-ContentControls.ps1` | Checks conversion, paste, editor insertion and the Labels window with content controls (see Story conversion checks) |
| `tools/word-checks/Test-ReadingLayoutDefault.ps1` | Reports whether a new Word session opens a saved document in Read Mode (Word closed) |
| `tools/render/Invoke-OmmlProbe.ps1`, `tools/render/omml-probe-cases.py` | Renders hand-written OMML in a hidden Word and checks what survives a save (see docs/OMML-COVERAGE.md) |
| `tools/render/Invoke-ConversionRender.ps1`, `tools/render/samples/` | Converts LaTeX samples and renders them in a hidden Word (see Render checks) |
| `tools/render/Measure-EquationLayout.ps1` | Times insertion, layout and rendering of converted samples in a hidden Word (see Render checks) |
| `tools/probes/Measure-RevisionCost.ps1` | Times one conversion in documents with many tracked deletions in a hidden Word (`-Count 0,1000`; Word closed) |
| `tools/probes/Measure-BookmarkNames.ps1` | Times and counts allocations of bookmark-name encoding and decoding for a Core DLL (`-Dll`; run in a fresh process per DLL) |
| `tools/probes/Measure-ReferenceUpdate.ps1`, `tools/probes/ReferenceCostProbe.cs` | Times scanning, rewriting and updating the references to a label and renaming its bookmark, inside a hidden Word (`EnableTestAutomation` build; Word closed) |
| `tools/probes/Test-FootnoteReferenceUndo.ps1` | Checks that one undo restores a label rename in footnotes, for references added three ways, fresh and reopened (`EnableTestAutomation` build; Word closed) |
| `tools/probes/Probe-ReferenceRevisions.ps1` | Shows what renaming a label does to references and equations with tracked changes, and times finding them (`EnableTestAutomation` build; Word closed) |
| `tools/probes/Watch-WordFocus.ps1` | Logs where Word's keyboard focus is while a CorrectEqn window opens and closes, in the running Word (`-Seconds`, `-Candidate`) |
| `tools/probes/Watch-Foreground.ps1` | Runs a script and logs foreground changes and dialog windows, to find a check that takes the focus |
| `tools/compare/Compare-ConversionOutputs.ps1` | Converts every test input with two Core DLLs and lists the differences (`-Baseline`, `-Candidate`, `-InputList`). `-Readers` also compares equation readings and structure searches |
| `tools/compare/New-BracketInputs.ps1` | Writes random and deep bracket inputs for `Compare-ConversionOutputs.ps1 -InputList` |
| `tools/compare/compare-doc-content.py` | Lists content of an old Markdown document that is missing from the documents it was split into |

## Design rules

- Command syntax (argument counts, options, stars, special scanning) is defined only by the parser's handlers. Code
  that needs to know where an item ends asks the parser (a throwaway `LatexParser` on the same source) instead of
  keeping its own table; token rules live in `LatexLexer`.
- The find panel's structure mode reads items through a recorder the parser calls from its argument readers; the
  recorder is null during conversion and is never passed to the parser's probes.
- `CorrectEqn.Core` must not reference Office or VSTO assemblies. All LaTeX knowledge lives in Core; the add-in only
  handles the selection, insertion, undo, field update, and messages.
- The add-in writes nothing to the document except the converted equation, the TeX and LaTeX logos converted from
  `\TeX` / `\LaTeX` outside math (an undocumented easter egg: plain letters with character formatting), reference fields, label bookmarks
  added or renamed from the Labels window, the codes of CorrectEqn reference fields rewritten by a rename,
  and updated results of CorrectEqn's own fields. It updates only main-text
  `wdFieldSequence` fields with code exactly ` SEQ Equation \* ARABIC ` inside math zones, then `wdFieldRef` fields with code exactly
  ` REF <name> \h \* CHARFORMAT ` and `wdFieldPageRef` fields with code exactly
  ` PAGEREF <name> \h \* CHARFORMAT ` in every story (each `StoryRanges` entry and its `NextStoryRange` chain) whose name
  `EquationLabels.LabelOf` recognizes. Caption fields outside math and all other fields are left unchanged.
- Conversion positions, inserted ranges, rollback selections, story lengths and paragraph counts must come from
  the converted range's own story (`Duplicate` + `SetRange`, `Expand(wdStory)`), never from document-level ranges
  or the first story of that type. The next paragraph for the caret must stay in the same table cell and, for
  footnotes, endnotes and comments, the same note or comment; otherwise add a paragraph there.
- No third-party LaTeX/MathML libraries, pandoc, Office's MML2OMML.XSL, or Word's built-in LaTeX build-up.
  Core depends only on the BCL; tests use xUnit only.
- Code and comments are in English. User-facing strings live in the add-in's string table, in Japanese and English,
  not in Core.
- The LaTeX editor's text box is a `RichTextBox` holding a RichEdit 4.1 control. Its font and colours come from
  `EditorAppearance` (`editor.json`): the font is set before the handle exists and the colours after, the text colour
  through `EM_SETCHARFORMAT`, never the `ForeColor` property (which loses the font); a font of an East Asian charset is
  created with that charset and `IMF_AUTOFONT` cleared, any other font with `ANSI_CHARSET` and the default language
  options, so that ASCII stays in the chosen font next to Japanese (see WORD-BEHAVIOR.md).
  `HideSelection` is false, set before the handle exists; no property that makes WinForms recreate the handle
  (such as `HideSelection`) is set after it exists, since a new handle loses the undo history and the TOM state.
  The text box clears `ECO_AUTOWORDSELECTION` with `EM_SETOPTIONS` and `ECOOP_AND` after every handle creation and never
  uses `RichTextBox.AutoWordSelection`: WinForms changes the option with `ECOOP_XOR`, which toggles it, and turns it on
  when it creates the handle. While an IME composition is open
  (`WM_IME_STARTCOMPOSITION` outside Word, `EM_GETIMECOMPMODE` other than `ICM_NOTOPEN` inside Word, where the IME uses
  TSF), nothing reads its text, selection or formatting: outside Word such a read commits the composition, inside Word
  it raises `TextChanged`. Work done while the user types (the live check, and any later highlighting) waits until the
  composition ends and never reruns itself from `TextChanged` sooner than its delay. Check IME behaviour inside Word,
  not in a test window: the IME path differs.
  Formatting in the text box (the bracket highlight, syntax colours and error underline) changes only TOM ranges,
  never the selection, between `ITextDocument.Undo(tomSuspend)` and `Undo(tomResume)` and with `ENM_CHANGE` masked.
  Each refresh after a text change clears old formats throughout the text, since undo and redo can bring them back,
  and resets the format of the next typed character.
  The default text colour is the configured foreground, or `tomAutoColor` only when none is set. Every TOM object is
  released right after use: RichEdit keeps every live range up to date, and unreleased ranges make each refresh slower
  than the last.
  Copy and cut put Unicode text only on the clipboard.
- A LaTeX editor session reads its conversion conditions once, when the editor opens: the macros and whether the
  selection covers whole paragraphs (`EditorConditions`). Opening an existing equation (`ReadEquation`), the live
  check and the insertion all use them; nothing in a session reads `macros.tex` or the coverage again. Explicit
  delimiters still decide the mode.
- The text of the last equation inserted from the LaTeX editor is held only in memory, with the equation's `Range`;
  it is offered only when `Range.IsEqual`, the equation's `m:oMath`, the macros and the mode all match, and remembering
  it never fails an insertion.
- `OmmlLatexWriter` reads equations in the form `WordOpenXML` returns, not only as the converter writes them.
  Immediately after insertion, `WordOpenXML` returns U+002D, U+002A and U+0027 in math runs where the converter
  wrote U+2212, U+2217 and U+2032, the scripts and limits of a function name included, and leaves out default
  properties: `m:pos` / `m:vertJc`, `m:chr` U+23DF (with it the whole `m:groupChrPr` of `\underbrace`), and
  `m:begChr` / `m:sepChr` / `m:endChr` (see WORD-BEHAVIOR.md).
  Word also merges characters next to a math run with `m:scr` and no `m:sty` into that run; the writer's
  normalization keeps `m:scr` only on the letters and digits of such runs and on a decimal point between digits,
  except in a function's name, which Word keeps as one run.
  Word drops `m:sty` `i` from every math run, function names, digits and signs included; the writer's check
  ignores `m:sty` `i`, and a function name with neither `m:scr` nor `m:sty` is written in `\mathit{…}`.
  The writer's normalization maps these forms back before checking and writing. Check writer changes against
  equations read back from Word, not only against the converter's OMML.
- To remove exactly a given range in Word, text or paragraph marks, without changing the text around it, set
  `Range.Text = ""`. `Range.Delete` applies Word's smart spacing (`Options.SmartCutPaste`) and can also remove
  a space next to the range, for example after an equation ending with a prime (see WORD-BEHAVIOR.md).
- In lookup tables, write characters that cannot be told apart by eye (combining marks, look-alikes of other entries
  or of ASCII) as `\uXXXX` escapes with the Unicode name in a trailing comment.
- Do not edit generated files: `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`, and the signing
  settings in `CorrectEqn.csproj`.
- Check OMML output by rendering it in a working Word installation, compared with what Word itself produces for the
  same construct. Valid OMML is not always laid out as expected. Known results are collected in
  [WORD-BEHAVIOR.md](WORD-BEHAVIOR.md); add new findings there, also about stored data and the object model.

## Workflow

Development follows `CLAUDE.md` (design and review) and `AGENTS.md` (implementation). Specs and task records are in
`.agents/tasks/`.
