# Checks A1/A2 against the actual add-in binaries without starting Word or writing a log.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration,
    [string] $AssemblyPath
)

$ErrorActionPreference = 'Stop'
if (!$AssemblyPath) { $AssemblyPath = Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration/CorrectEqn.dll" }
$dependencyDirectory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration"))
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Reflection.Emit;

public static class DebugLogCallTest
{
    public static void Run(string path, bool debug, string dependencyDirectory)
    {
        var directory = Path.GetDirectoryName(path);
        AppDomain.CurrentDomain.ReflectionOnlyAssemblyResolve += (sender, args) =>
        {
            var local = Path.Combine(directory, new AssemblyName(args.Name).Name + ".dll");
            if (!File.Exists(local)) local = Path.Combine(dependencyDirectory, new AssemblyName(args.Name).Name + ".dll");
            return File.Exists(local) ? Assembly.ReflectionOnlyLoadFrom(local) : Assembly.ReflectionOnlyLoad(args.Name);
        };
        var assembly = Assembly.ReflectionOnlyLoadFrom(path);
        var codes = typeof(OpCodes).GetFields(BindingFlags.Public | BindingFlags.Static)
            .Where(f => f.FieldType == typeof(OpCode)).Select(f => (OpCode)f.GetValue(null))
            .ToDictionary(c => unchecked((ushort)c.Value));
        var calls = new HashSet<string>();
        var flags = BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance | BindingFlags.Static | BindingFlags.DeclaredOnly;
        foreach (var type in assembly.GetTypes())
        foreach (var method in type.GetMethods(flags).Cast<MethodBase>().Concat(type.GetConstructors(flags)))
        {
            var body = method.GetMethodBody();
            if (body == null) continue;
            var il = body.GetILAsByteArray();
            for (int i = 0; i < il.Length;)
            {
                ushort value = il[i++];
                if (value == 0xfe) value = (ushort)(0xfe00 | il[i++]);
                var code = codes[value];
                if (code == OpCodes.Call || code == OpCodes.Callvirt)
                {
                    var target = method.Module.ResolveMethod(BitConverter.ToInt32(il, i));
                    // Only calls from the rest of the add-in count: [Conditional] removes call sites, not DebugLog's own bodies.
                    if (target.DeclaringType.FullName == "CorrectEqn.Diagnostics.DebugLog" && type.FullName != "CorrectEqn.Diagnostics.DebugLog" &&
                        (target.Name == "Write" || target.Name == "WriteConversionStart" || target.Name == "Exception"))
                    {
                        if (!debug) throw new Exception("Release contains a logging call in " + type.FullName + "." + method.Name);
                        calls.Add(target.Name);
                    }
                }
                switch (code.OperandType)
                {
                    case OperandType.InlineNone: break;
                    case OperandType.ShortInlineBrTarget:
                    case OperandType.ShortInlineI:
                    case OperandType.ShortInlineVar: i += 1; break;
                    case OperandType.InlineVar: i += 2; break;
                    case OperandType.InlineI8:
                    case OperandType.InlineR: i += 8; break;
                    case OperandType.InlineSwitch: i += 4 + 4 * BitConverter.ToInt32(il, i); break;
                    default: i += 4; break;
                }
            }
        }
        if (debug && (!calls.Contains("Write") || !calls.Contains("WriteConversionStart") || !calls.Contains("Exception")))
            throw new Exception("Debug must contain diagnostic, conversion-start and exception logging calls.");
    }
}
'@
[DebugLogCallTest]::Run([IO.Path]::GetFullPath($AssemblyPath), $Configuration -eq 'Debug', $dependencyDirectory)
Write-Output "$Configuration logging call-site test passed."
