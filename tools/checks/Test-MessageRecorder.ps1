# Exercise the test-automation build's messages without starting Word or showing a dialog.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration
)

$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration/CorrectEqn.dll"
$assembly = [Reflection.Assembly]::LoadFrom($path)
$recorder = $assembly.GetType('CorrectEqn.Diagnostics.MessageRecorder')
if (!$recorder) {
    Write-Output 'MessageRecorder is missing. Build with -p:EnableTestAutomation=true, then run again.'
    exit 1
}

Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Globalization;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

public sealed class MessageRecorderCheck
{
    private const BindingFlags Static = BindingFlags.NonPublic | BindingFlags.Static;
    private readonly MethodInfo start, stop, take, error, information, show, ask, askOwner;
    private bool failed;
    private long previous;

    public MessageRecorderCheck(Type recorder)
    {
        start = recorder.GetMethod("Start", Static);
        stop = recorder.GetMethod("Stop", Static);
        take = recorder.GetMethod("Take", Static);
        var messages = recorder.Assembly.GetType("CorrectEqn.UI.Messages", true);
        error = messages.GetMethod("ShowError", Static);
        information = messages.GetMethod("ShowInformation", Static);
        show = messages.GetMethod("Show", Static);
        ask = messages.GetMethod("Ask", Static, null, new[] { typeof(string), typeof(MessageBoxDefaultButton) }, null);
        askOwner = messages.GetMethod("Ask", Static, null, new[] { typeof(IWin32Window), typeof(string) }, null);
    }

    private void Check(string id, Action test)
    {
        try
        {
            test();
            Console.WriteLine("PASS: " + id);
        }
        catch (Exception ex)
        {
            failed = true;
            Console.WriteLine("FAIL: {0}: {1}", id, ex.GetBaseException().Message);
        }
    }

    private void ExpectRecords(params string[] expected)
    {
        var records = (string[])take.Invoke(null, null);
        var now = Stopwatch.GetTimestamp();
        if (records.Length != expected.Length)
            throw new Exception("Expected " + expected.Length + " records, got " + records.Length);
        for (var i = 0; i < records.Length; i++)
        {
            var parts = records[i].Split(new[] { '\t' }, 3);
            long ticks;
            if (parts.Length != 3 || !long.TryParse(parts[0], NumberStyles.None, CultureInfo.InvariantCulture, out ticks)
                || ticks < previous || ticks > now)
                throw new Exception("Invalid record or timestamp: " + records[i]);
            previous = ticks;
            if (parts[1] + "\t" + parts[2] != expected[i])
                throw new Exception("Expected [" + expected[i] + "], got [" + records[i] + "]");
        }
    }

    private void ExpectAnswer(MethodInfo method, bool expected, object first, object second)
    {
        var answer = (bool)method.Invoke(null, new[] { first, second });
        if (answer != expected) throw new Exception("Unexpected answer " + answer + " for " + first + " " + second);
    }

    private void ExpectStartError(string name, Type expected)
    {
        try { start.Invoke(null, new object[] { name }); }
        catch (TargetInvocationException ex)
        {
            if (ex.InnerException.GetType() == expected) return;
            throw new Exception("Expected " + expected.Name + ", got " + ex.InnerException.GetType().Name);
        }
        throw new Exception("Start did not throw " + expected.Name);
    }

    public int Run()
    {
        var name = @"Local\CorrectEqnRecorder-" + Guid.NewGuid().ToString("N");
        using (var signal = new EventWaitHandle(false, EventResetMode.AutoReset, name))
        {
            start.Invoke(null, new object[] { name });
            previous = Stopwatch.GetTimestamp();
            Check("A9a", () =>
            {
                error.Invoke(null, new object[] { "e1\nline" });
                information.Invoke(null, new object[] { "i1" });
                show.Invoke(null, new object[] { null, "s1", "Title", MessageBoxIcon.Error });
                ExpectRecords("\tCorrectEqn: e1 / line", "\tCorrectEqn: i1", "\tTitle: s1");
            });
            Check("A9b", () =>
            {
                ExpectAnswer(ask, false, "q1", Type.Missing);
                ExpectAnswer(ask, false, "q2", MessageBoxDefaultButton.Button2);
                ExpectAnswer(askOwner, false, null, "q3");
                ExpectRecords("Yes\tCorrectEqn: q1 [answered No]", "No\tCorrectEqn: q2 [answered No]",
                    "No\tCorrectEqn: q3 [answered No]");
            });
            Check("A9c", () =>
            {
                signal.Set();
                signal.Set();
                ExpectAnswer(ask, true, "q4", Type.Missing);
                ExpectAnswer(ask, false, "q5", Type.Missing);
                ExpectRecords("Yes\tCorrectEqn: q4 [answered Yes]", "Yes\tCorrectEqn: q5 [answered No]");
            });
            Check("A9d", () => ExpectRecords());
            Check("A9e", () =>
            {
                ExpectStartError(null, typeof(ArgumentNullException));
                ExpectStartError("", typeof(ArgumentException));
                ExpectStartError(@"Local\CorrectEqnNoSuchEvent-" + Guid.NewGuid(), typeof(WaitHandleCannotBeOpenedException));
                signal.Set();
                ExpectAnswer(ask, true, "q6", Type.Missing);
                ExpectRecords("Yes\tCorrectEqn: q6 [answered Yes]");
            });
            Check("A9f", () =>
            {
                error.Invoke(null, new object[] { "x\ty" });
                stop.Invoke(null, null);
                ExpectRecords("\tCorrectEqn: x\ty");
            });
            Check("A9g", () =>
            {
                start.Invoke(null, new object[] { name });
                information.Invoke(null, new object[] { "k1" });
                var nextName = @"Local\CorrectEqnRecorder-" + Guid.NewGuid().ToString("N");
                using (var next = new EventWaitHandle(false, EventResetMode.AutoReset, nextName))
                {
                    start.Invoke(null, new object[] { nextName });
                    signal.Set();
                    ExpectAnswer(ask, false, "q7", Type.Missing);
                    next.Set();
                    ExpectAnswer(ask, true, "q8", Type.Missing);
                    ExpectRecords("\tCorrectEqn: k1", "Yes\tCorrectEqn: q7 [answered No]", "Yes\tCorrectEqn: q8 [answered Yes]");
                }
            });
            stop.Invoke(null, null);
        }
        return failed ? 1 : 0;
    }
}
'@
$check = [MessageRecorderCheck]::new($recorder)
exit $check.Run()
