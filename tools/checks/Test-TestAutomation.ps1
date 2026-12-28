# Check a built or published add-in without running its code or starting Word.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration,
    [Parameter(Mandatory = $true)]
    [ValidateSet('Present', 'Absent')]
    [string] $Expect,
    [string] $AssemblyPath
)

$ErrorActionPreference = 'Stop'
$dependencyDirectory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration"))
if (!$AssemblyPath) { $AssemblyPath = Join-Path $dependencyDirectory 'CorrectEqn.dll' }
$AssemblyPath = [IO.Path]::GetFullPath($AssemblyPath)
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;

public static class TestAutomationCheck
{
    private static bool Declares(Assembly assembly, string typeName, string methodName)
    {
        var type = assembly.GetType(typeName);
        var flags = BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance | BindingFlags.Static | BindingFlags.DeclaredOnly;
        return type != null && type.GetMethods(flags).Any(m => m.Name == methodName);
    }

    public static string[] Mismatches(string path, bool expectPresent, string dependencyDirectory)
    {
        // Resolve dependencies as in Test-DebugLog.ps1, including for ClickOnce .dll.deploy files.
        var directory = Path.GetDirectoryName(path);
        AppDomain.CurrentDomain.ReflectionOnlyAssemblyResolve += (sender, args) =>
        {
            var local = Path.Combine(directory, new AssemblyName(args.Name).Name + ".dll");
            if (!File.Exists(local)) local = Path.Combine(dependencyDirectory, new AssemblyName(args.Name).Name + ".dll");
            return File.Exists(local) ? Assembly.ReflectionOnlyLoadFrom(local) : Assembly.ReflectionOnlyLoad(args.Name);
        };
        var assembly = Assembly.ReflectionOnlyLoadFrom(path);
        var parts = new Dictionary<string, bool>
        {
            { "CorrectEqn.Diagnostics.TestAutomation", assembly.GetType("CorrectEqn.Diagnostics.TestAutomation") != null },
            { "CorrectEqn.Diagnostics.ITestAutomation", assembly.GetType("CorrectEqn.Diagnostics.ITestAutomation") != null },
            { "CorrectEqn.Diagnostics.MessageRecorder", assembly.GetType("CorrectEqn.Diagnostics.MessageRecorder") != null },
            { "CorrectEqn.ThisAddIn.RequestComAddInAutomationService", Declares(assembly, "CorrectEqn.ThisAddIn", "RequestComAddInAutomationService") },
            { "CorrectEqn.UI.UiStrings.UseForTests", Declares(assembly, "CorrectEqn.UI.UiStrings", "UseForTests") }
        };
        return parts.Where(p => p.Value != expectPresent).Select(p => p.Key).ToArray();
    }
}
'@
$mismatches = [TestAutomationCheck]::Mismatches($AssemblyPath, $Expect -eq 'Present', $dependencyDirectory)
if ($mismatches.Length) {
    $problem = if ($Expect -eq 'Present') { 'missing' } else { 'found' }
    Write-Output "Test automation $problem in $AssemblyPath`: $($mismatches -join ', ')"
    exit 1
}
Write-Output "Test automation $($Expect.ToLowerInvariant()): $AssemblyPath"
exit 0
