#if TEST_AUTOMATION
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using System.Windows.Forms;

namespace CorrectEqn.Diagnostics;

internal static class MessageRecorder
{
    private static readonly List<string> Records = [];
    private static EventWaitHandle answerEvent;

    internal static void Start(string answerEventName)
    {
        if (answerEventName is null) throw new ArgumentNullException(nameof(answerEventName));
        if (answerEventName.Length == 0) throw new ArgumentException("Expected an event name.", nameof(answerEventName));

        lock (Records)
        {
            var next = EventWaitHandle.OpenExisting(answerEventName);
            answerEvent?.Dispose();
            answerEvent = next;
        }
    }

    internal static void Stop()
    {
        lock (Records)
        {
            answerEvent?.Dispose();
            answerEvent = null;
        }
    }

    internal static string[] Take()
    {
        lock (Records)
        {
            var result = Records.ToArray();
            Records.Clear();
            return result;
        }
    }

    internal static bool TryRecord(string caption, string message) => TryRecord(caption, message, null, out _);

    internal static bool TryRecord(string caption, string message, MessageBoxDefaultButton? defaultButton, out bool yes)
    {
        lock (Records)
        {
            yes = false;
            if (answerEvent is null) return false;

            var ticks = Stopwatch.GetTimestamp();
            var button = defaultButton switch
            {
                null => "",
                MessageBoxDefaultButton.Button1 => "Yes",
                MessageBoxDefaultButton.Button2 => "No",
                _ => "Unknown",
            };
            var line = caption + ": " + message?.Replace("\r", "").Replace("\n", " / ");
            if (defaultButton.HasValue)
            {
                yes = answerEvent.WaitOne(0);
                line += yes ? " [answered Yes]" : " [answered No]";
            }
            Records.Add(FormattableString.Invariant($"{ticks}\t{button}\t{line}"));
            return true;
        }
    }
}
#endif
