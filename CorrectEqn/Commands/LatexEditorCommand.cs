#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using CorrectEqn.Diagnostics;
using CorrectEqn.Editor;
using CorrectEqn.UI;
using System;
using System.Linq;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Commands;

internal static class LatexEditorCommand
{
    internal static void Show(Word.Application application)
    {
        try
        {
            var original = application.Selection.Range.Duplicate;
            var refusal = ConversionTarget.CheckEditorTarget(original.Duplicate, out var equation);
            if (refusal is not null)
            {
                Messages.ShowError(refusal);
                return;
            }
            var replaced = false;
            try
            {
                equation?.Range.Select();
                var conditions = ReadConditions(application);
                if (conditions is null) return;
                string? initialText = null;
                var restored = false;
                if (equation is not null)
                {
                    refusal = ReadEquation(equation, conditions, out initialText, out restored);
                    if (refusal is not null)
                    {
                        Messages.ShowError(refusal);
                        return;
                    }
                }
                DebugLog.Write(() => "Editor: opened");
                var appearance = EditorAppearance.Load();
                using var window = new EditorWindow(application, appearance, conditions, initialText, restored);
                replaced = WordDialog.Show(application, window) == DialogResult.OK;
            }
            finally
            {
                if (equation is not null && !replaced) original.Select();
            }
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
        }
    }

    private static string? ReadEquation(Word.OMath equation, EditorConditions conditions, out string? initialText, out bool restored)
    {
        initialText = null;
        restored = false;
        var range = equation.Range;
        var strings = UiStrings.Current;
        var m = OpenXmlNamespaces.Math;
        var math = XElement.Parse(range.WordOpenXML, LoadOptions.PreserveWhitespace).Descendants(m + "oMath").First();
        var refusal = ConversionTarget.EquationReplacementRefusal(equation, LatexOrigin.Editor);
        if (refusal is not null) return refusal;

        try
        {
            initialText = OmmlLatexWriter.Write(math, conditions.DefaultMode, conditions.Macros);
        }
        catch (OmmlNotWritableException exception)
        {
            if (conditions.Macros == LatexMacros.Empty)
                return string.Format(strings.EditorNotWritable, exception.Construct);
            try
            {
                OmmlLatexWriter.Write(math, conditions.DefaultMode);
            }
            catch (OmmlNotWritableException withoutMacros)
            {
                return string.Format(strings.EditorNotWritable, withoutMacros.Construct);
            }
            DebugLog.Write(() => $"Refused: not writable with the macro file's definitions ({exception.Construct})");
            return strings.EditorMacroNotWritable;
        }
        restored = LastEditorInsertion.TryRestore(equation, conditions, out var text);
        if (restored) initialText = text;
        return null;
    }

    private static EditorConditions? ReadConditions(Word.Application application)
    {
        if (!MacroFile.TryLoad(out var macros)) return null;
        return new EditorConditions(ConversionTarget.CoversWholeParagraphs(application.Selection.Range.Duplicate), macros);
    }
}
