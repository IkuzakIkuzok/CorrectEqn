#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using CorrectEqn.Diagnostics;
using System;
using System.Linq;
using System.Runtime.InteropServices;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Editor;

// The text of the last equation inserted from the LaTeX editor, held in memory for the Word session.
internal static class LastEditorInsertion
{
    private static (Word.Range Range, string Text, string Math, LatexMacros Macros, MathMode Mode)? last;

#if TEST_AUTOMATION
    internal static bool FailNextRemember { get; set; }
    internal static bool IsHolding => last.HasValue;
#endif

    internal static void Remember(InsertionState insertion, string text, EditorConditions conditions, EquationReading reading)
    {
        try
        {
            Forget();
#if TEST_AUTOMATION
            if (FailNextRemember)
            {
                FailNextRemember = false;
                throw new InvalidOperationException("Simulated failure while remembering an editor insertion.");
            }
#endif
            var equation = insertion.InsertedEquation() ?? throw new InvalidOperationException("No inserted equation.");
            var range = equation.Range;
            var math = ReadMath(range);
            var macros = conditions.Macros;
            var mode = reading.Input!.Mode;
            // Acquire our own range only once all other reads have succeeded.
            last = (range.Duplicate, text, math, macros, mode);
        }
        catch (Exception exception)
        {
            Forget();
            DebugLog.Exception(exception);
        }
    }

    internal static void Forget()
    {
        try
        {
            if (last is not { } saved) return;
            last = null;
            Marshal.ReleaseComObject(saved.Range);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
        }
    }

    internal static bool TryRestore(Word.OMath equation, EditorConditions conditions, out string text)
    {
        text = "";
        try
        {
            if (last is not { } saved) return Skip("no remembered insertion");
            var current = equation.Range;
            try
            {
                if (!saved.Range.IsEqual(current)) return Skip("different equation");
            }
            catch (Exception exception)
            {
                // Only a failure using the held range invalidates it.
                Forget();
                DebugLog.Exception(exception);
                return false;
            }
            if (!string.Equals(ReadMath(current), saved.Math, StringComparison.Ordinal)) return Skip("equation changed");
            if (!conditions.Macros.DefinesSameAs(saved.Macros)) return Skip("macros changed");
            var reading = EquationSource.Read(saved.Text, () => conditions.CoversWholeParagraphs, conditions.Macros);
            if (reading.Kind is not (EquationReadingKind.Equation or EquationReadingKind.Approximable))
                return Skip("source no longer reads as an equation");
            if (reading.Input?.Mode != saved.Mode) return Skip("mode changed");
            text = saved.Text;
            return true;
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            return false;
        }
    }

    private static bool Skip(string reason)
    {
        DebugLog.Write(() => $"LastEditorInsertion: not restored: {reason}");
        return false;
    }

    private static string ReadMath(Word.Range range) =>
        XElement.Parse(range.WordOpenXML, LoadOptions.PreserveWhitespace).Descendants(OpenXmlNamespaces.Math + "oMath")
            .First().ToString(SaveOptions.DisableFormatting);

    internal static void DocumentClosing(Word.Document document)
    {
        try
        {
            if (last is { } saved && saved.Range.Document == document) Forget();
        }
        catch (Exception exception)
        {
            Forget();
            DebugLog.Exception(exception);
        }
    }
}
