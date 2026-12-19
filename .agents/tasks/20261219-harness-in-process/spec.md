# Run the Word checks' conversions inside Word through a test-only automation entry

- Status: Approved
- Task ID: 20261219-harness-in-process
- Branch: agents/harness-in-process

---

## 1. Objective

The Word check scripts (`tools/Test-*.ps1` through `tools/ConversionHarness.ps1`) take about 24.5 minutes. They load
the add-in into PowerShell and call its conversion there, so every Word object-model call the add-in makes crosses
processes (measured 1.8 ms a call; a conversion takes 0.6–0.9 s, 46 % of the whole run). The add-in is already loaded
in the harness's Word (`COMAddIns.Item('CorrectEqn').Connect` is true) but exposes no object.

This task adds a test-only automation object, compiled only when the build property `EnableTestAutomation` is true,
and makes the harness run conversions and pastes through it inside Word. A prototype passed all seven scripts with
0 failures in 976 s instead of 1469 s. Release packages must never contain the entry, and that is checked
automatically.

## 2. Requirements

- R1: `MSBuild … -p:EnableTestAutomation=true` defines the compilation constant `TEST_AUTOMATION` in the add-in
  project, in any configuration. Without the property (or with any other value) nothing about the add-in changes.
- R2: With `TEST_AUTOMATION`, `ThisAddIn` returns a test automation object from `RequestComAddInAutomationService`,
  so `Word.COMAddIns.Item('CorrectEqn').Object` gives it (3.1).
- R3: `tools/ConversionHarness.ps1` runs `Invoke-Conversion` and `Invoke-Paste` through that object, after checking
  that Word loaded the same build that the harness reads from `CorrectEqn\bin\<Configuration>` (3.2).
- R4: `tools/Test-TestAutomation.ps1` checks a built `CorrectEqn.dll` for the presence or absence of the entry.
  `tools/New-Release.ps1` builds with `-p:EnableTestAutomation=false` and refuses to make the zip when the add-in DLL
  it packs contains the entry.
- R5: Every existing check script passes as before with a `-p:EnableTestAutomation=true` build; what each script
  checks does not change.
- R6: `docs/DEVELOPMENT.md` describes the property, the build needed before the Word checks, the new check script,
  and that the add-in Word loads afterwards is the test build until a normal build.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Add-in (compiled only with `TEST_AUTOMATION`)

`CorrectEqn/CorrectEqn.csproj` (legacy VSTO format: one line per item, no newline at the end of the file):

```xml
  <PropertyGroup Condition="'$(EnableTestAutomation)' == 'true'">
    <DefineConstants>$(DefineConstants);TEST_AUTOMATION</DefineConstants>
  </PropertyGroup>
```

placed after the `Release|AnyCPU` property group, and `<Compile Include="TestAutomation.cs" />` with the other
`Compile` items.

New file `CorrectEqn/TestAutomation.cs`, whose whole content is inside `#if TEST_AUTOMATION … #endif`:

```csharp
// Test-only entry for tools/ConversionHarness.ps1. Compiled only with -p:EnableTestAutomation=true; never in a release.
[ComVisible(true)]
[InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface ITestAutomation
{
    string AssemblyPath { get; }       // local path of Assembly.CodeBase (VSTO loads a shadow copy, so not Location)
    string ModuleVersionId { get; }    // ManifestModule.ModuleVersionId, "D" format (lower-case, with hyphens)
    void UseLanguage(string language); // "en" or "ja": UiStrings.Current from now on; other values: ArgumentException
    void Convert();                    // LatexSelectionConverter.Convert(Application)
    bool Paste(string text);           // LatexSelectionConverter.Paste(Application, text)
}

[ComVisible(true)]
[ClassInterface(ClassInterfaceType.None)]
public sealed class TestAutomation : StandardOleMarshalObject, ITestAutomation   // calls run on Word's UI thread
{
    internal TestAutomation(Word.Application application);
}
```

`CorrectEqn/ThisAddIn.cs`, outside the "VSTO generated code" region:

```csharp
#if TEST_AUTOMATION
    protected override object RequestComAddInAutomationService() => new TestAutomation(this.Application);
#endif
```

`CorrectEqn/UiStrings.cs`: under `#if TEST_AUTOMATION` only, a static field holding the strings chosen by
`UseLanguage` and an `internal static void UseForTests(bool japanese)`; `Current` returns that field when it is set,
otherwise `current.Value`. Without `TEST_AUTOMATION`, `UiStrings` compiles exactly as today (`Current => current.Value`).
No other add-in file changes.

### 3.2 Harness

`tools/ConversionHarness.ps1`, `Start-ConversionHarness`:

1. As today: refuse when Word runs, load `CorrectEqn.Core.dll` and `CorrectEqn.dll` from `CorrectEqn\bin\<Configuration>`
   into PowerShell (scripts keep using that copy by reflection, e.g. `Test-LabelAddition.ps1`,
   `Test-SidesetDialog.ps1`), keep `$script:HarnessConvert` as today, start Word.
2. Exactly one WINWORD process must exist now; its id is the Word process of this run.
3. Get `$script:HarnessAutomation = $script:HarnessWord.COMAddIns.Item('CorrectEqn').Object`, then check, in order,
   throwing the first that fails:
   - `$null` → `The registered add-in has no test automation. Build with -p:EnableTestAutomation=true, then run again.`
   - `AssemblyPath` differs (case-insensitively, as full paths) from the loaded `CorrectEqn.dll` path →
     `Word loaded <AssemblyPath>, not <bin path>. Build the <Configuration> configuration with -p:EnableTestAutomation=true, then run again.`
   - `ModuleVersionId` differs from the PowerShell copy's `ManifestModule.ModuleVersionId` →
     `Word loaded a different build of <bin path> (MVID <word> instead of <file>). Close Word and run again.`
4. `UseLanguage('en')` (the check scripts expect the English strings they got outside the VSTO host).
5. Start the dialog watcher for the Word process **and** this PowerShell process (dialogs of both are read and
   answered as today: OK, or No for a question).
6. If any step from 2 on throws, the harness quits its Word (as `Stop-ConversionHarness` does) before rethrowing, so
   no WINWORD process is left.

`Invoke-Conversion` calls `$script:HarnessAutomation.Convert()`; `Invoke-Paste` sets `$script:HarnessPasteResult` to
`$script:HarnessAutomation.Paste($Text)`. Everything else in both functions stays as it is, including the
`Start-Sleep -Milliseconds 300` (measured: removing it slows `Test-StoryConversions.ps1` by about 9 %, because Word
uses that idle time) and the `THROWN: ` result for an exception (the message of the exception's inner exception, as
today).

`tools/Test-SidesetDialog.ps1`: replace the replacement of the `Lazy` value factory by
`$script:HarnessAutomation.UseLanguage('ja')`; the expected strings are still read from the PowerShell copy's
`UiStrings.Japanese` as today.

### 3.3 Check script and release

New `tools/Test-TestAutomation.ps1`:

```text
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration <Debug|Release> -Expect <Present|Absent> [-AssemblyPath <path>]
```

- Reads the assembly without running it, as `tools/Test-DebugLog.ps1` does (reflection-only load with the same
  dependency resolution; `-AssemblyPath` defaults to `CorrectEqn/bin/<Configuration>/CorrectEqn.dll`; any file name,
  including `*.dll.deploy`, is accepted).
- The entry consists of: the types `CorrectEqn.TestAutomation` and `CorrectEqn.ITestAutomation`, a method
  `RequestComAddInAutomationService` declared by `CorrectEqn.ThisAddIn`, and a method `UseForTests` declared by
  `CorrectEqn.UiStrings`.
- `-Expect Absent`: exit 1 naming every part found; otherwise prints `Test automation absent: <path>` and exits 0.
- `-Expect Present`: exit 1 naming every part missing; otherwise prints `Test automation present: <path>` and exits 0.

`tools/New-Release.ps1`:

- The publish call passes `-p:EnableTestAutomation=false` (a global property, so an environment variable
  `EnableTestAutomation=true` cannot switch it on).
- After publishing and before creating the zip, it runs `Test-TestAutomation.ps1 -Expect Absent` on the published
  `Application Files\CorrectEqn_<major>_<minor>_<patch>_0\CorrectEqn.dll.deploy`; a failure stops the script with
  `Exit-Release` and no zip is written.

### 3.4 Documentation

`docs/DEVELOPMENT.md`:

- "Validation": after the MSBuild line, add the check
  `powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent`.
- "Story conversion checks": before the list of scripts, the build they need:
  `MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -p:EnableTestAutomation=true` (and
  `Test-TestAutomation.ps1 -Configuration Release -Expect Present`); say that the scripts run conversions inside their
  Word through the test automation entry and refuse to start when Word loaded another build; and that Word on this PC
  loads that test build until the next normal build, so build again without the property after the checks.
- "Releasing": one sentence that `New-Release.ps1` builds without the test automation entry and checks the packed DLL.
- File table: rows for `CorrectEqn/TestAutomation.cs` (test-only automation entry, `TEST_AUTOMATION` builds only)
  and `tools/Test-TestAutomation.ps1` (checks a built add-in for the test automation entry).

README: no change (nothing user-visible).

## 4. Constraints

- Compatibility: a build without the property produces the same add-in as today (no new public type, no new member).
  Target .NET Framework 4.7.2, C# 14 as set in the project; nullable annotations are not enabled in the add-in, so do
  not use `?` on reference types there.
- Dependencies: BCL and the Office/VSTO references already in the project only. `CorrectEqn.Core` and
  `CorrectEqn.Update` do not change.
- Do not modify: generated files (`ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`), the
  "VSTO generated code" region of `ThisAddIn.cs`, the signing settings in `CorrectEqn.csproj`, README files, any
  `tools/Test-*.ps1` other than `Test-SidesetDialog.ps1`, the add-in's behaviour and strings.
- Conventions: `.editorconfig`; code and comments in English; keep each file's existing line endings and encoding
  (several are CRLF, some PowerShell files have a BOM).
- Design rules (docs/DEVELOPMENT.md): the add-in writes nothing to documents beyond today's writes; user-facing strings
  stay in `UiStrings`; Core must not reference Office.
- Existing tests whose expectations change: none. The prototype (same design, all seven Word scripts) passed with
  0 failures; `CorrectEqn.Core.Tests` and `CorrectEqn.Update.Tests` do not involve the add-in.

## 5. Non-goals

- No change to the 300 ms wait or the dialog watcher's interval.
- No in-process path for `EquationLabelView.ReadRows` / `AddLabel` (`Test-LabelAddition.ps1` keeps calling them in
  PowerShell), and no other new automation members.
- No reduction of the scripts' own Word calls, no parallel runs, no change to any case.
- No change to the ribbon, `Convert`, `Paste`, or message wording.

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How the dialog watcher holds the two process ids.
- Whether `ITestAutomation` / `TestAutomation` get explicit GUIDs.
- How `Test-TestAutomation.ps1` shares or copies the reflection-only loading of `Test-DebugLog.ps1`.
- How `New-Release.ps1` finds the published `.dll.deploy`.

## 7. Acceptance criteria

All steps run in the repository root with Word closed. "Normal build" means
`MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m`; "test build" the same with
`-p:EnableTestAutomation=true`.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Normal build, then `Test-TestAutomation.ps1 -Configuration Release -Expect Absent`, then `-Expect Present` | Absent: exit 0, `Test automation absent: …`. Present: exit 1 naming all four parts as missing | R1, R4 | Automated (script) |
| A2 | Test build (no clean in between), then `-Expect Present`, then `-Expect Absent` | Present: exit 0. Absent: exit 1 naming all four parts | R1, R4 | Automated (script) |
| A3 | Normal build again (no clean), then `-Expect Absent` | exit 0 (switching the property recompiles; the prototype showed this) | R1 | Automated (script) |
| A4 | After A3 (normal build registered), run `Test-SidesetDialog.ps1 -Configuration Release` | exit 1 with `The registered add-in has no test automation. Build with -p:EnableTestAutomation=true, then run again.`; afterwards no WINWORD process | 3.2 | Automated (script) |
| A5 | Test build of Debug (`-p:Configuration=Debug -p:EnableTestAutomation=true`, which registers Debug), then `Test-SidesetDialog.ps1 -Configuration Release` | exit 1 with `Word loaded …\bin\Debug\CorrectEqn.dll, not …\bin\Release\CorrectEqn.dll. …`; afterwards no WINWORD process | 3.2 | Automated (script) |
| A6 | Test build of Release; run each of the seven scripts (`Test-PasteLatex`, `Test-StoryConversions`, `Test-TrackedRevisions`, `Test-LabelAddition`, `Test-SidesetDialog`, `Test-CaretShapeAnchors`, `Test-UnavailableDocuments`), one PowerShell process each | Every script reports 0 failures (exit 0); the total time is recorded in the report (prototype: 976 s; before: 1469 s) | R3, R5 | Automated (scripts) |
| A7 | Review of the diff: every `#if TEST_AUTOMATION` region, `UiStrings` without the constant, the csproj lines | Without the constant the add-in sources compile to today's code; the csproj has no other change | R1, 4 | Review |
| A8 | On the work branch with a clean tree: set the environment variable `EnableTestAutomation=true` and run `tools/New-Release.ps1 -Version 1.15.2`; then delete `artifacts/CorrectEqn-1.15.2.zip` (not to be released) | The script ends with `Created …CorrectEqn-1.15.2.zip`; its output shows the absent check of the packed `CorrectEqn.dll.deploy` | R4 | Automated (script) |
| A9 | Run `Test-TestAutomation.ps1 -Expect Absent -AssemblyPath` on the `CorrectEqn.dll.deploy` of a publish made from a test build (`-t:Publish -p:Configuration=Release -p:EnableTestAutomation=true -p:PublishDir=<scratch folder>/`) | exit 1 naming all four parts (the release check would stop) | R4 | Automated (script) |

After the checks: normal build, so that Word on this PC loads the normal add-in again.

No manual checks: the add-in's behaviour for users does not change, and A6 exercises the add-in inside Word.

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/Test-DebugLog.ps1 -Configuration Release
```

Then A1–A9 in order (Word closed; one PowerShell process per script), and the normal build at the end.
Also the Debug build check (`-p:Configuration=Debug`, then `tools/Test-DebugLog.ps1 -Configuration Debug`), then the
normal Release build again.

## 9. Open questions

-
