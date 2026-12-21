#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using CorrectEqn.Diagnostics;
using CorrectEqn.Editor;
using CorrectEqn.UI;
using System;
using System.Drawing;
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
            string? initialText = null;
            if (refusal is null && equation is not null)
                refusal = ReadEquation(equation, out initialText);
            if (refusal is not null)
            {
                Messages.ShowError(refusal);
                return;
            }
            var replaced = false;
            try
            {
                equation?.Range.Select();
                var checkInputs = ReadCheckInputs(application);
                DebugLog.Write(() => "Editor: opened");
                using var font = new Font("Consolas", 11, FontStyle.Regular, GraphicsUnit.Point, 0);
                using var window = new EditorWindow(application, font, checkInputs, initialText);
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

    private static string? ReadEquation(Word.OMath equation, out string? initialText)
    {
        initialText = null;
        var range = equation.Range;
        var strings = UiStrings.Current;
        var m = OpenXmlNamespaces.Math;
        var math = XElement.Parse(range.WordOpenXML, LoadOptions.PreserveWhitespace).Descendants(m + "oMath").First();
        var display = equation.Type == Word.WdOMathType.wdOMathDisplay;
        if (display && XElement.Parse(range.Paragraphs[1].Range.WordOpenXML).Descendants(m + "oMathPara")
            .Any(paragraph => paragraph.Elements(m + "oMath").Skip(1).Any()))
            return strings.EditorMultipleEquations;
        if (range.Revisions.Count != 0) return strings.EditorTrackedEquation;
        if (WouldCutComment(range)) return strings.EditorCommentedEquation;

        try
        {
            initialText = OmmlLatexWriter.Write(math, display ? MathMode.Display : MathMode.Inline);
            return null;
        }
        catch (OmmlNotWritableException exception)
        {
            return string.Format(strings.EditorNotWritable, exception.Construct);
        }
    }

    private static bool WouldCutComment(Word.Range range)
    {
        if (range.StoryType != Word.WdStoryType.wdMainTextStory) return false;

        // Range.Comments finds reference marks and can miss scopes that cross the equation's end.
        var comments = range.Document.Comments;
        if (comments.Count == 0) return false;
        var equationStart = range.Start;
        var equationEnd = range.End;
        foreach (Word.Comment comment in comments)
        {
            var scope = comment.Scope;
            if (CommentScope.IsCutByReplacing(scope.Start, scope.End, equationStart, equationEnd)) return true;
        }
        return false;
    }

    private static (bool Covers, LatexMacros Macros)? ReadCheckInputs(Word.Application application)
    {
        try
        {
            var covers = ConversionTarget.CoversWholeParagraphs(application.Selection.Range.Duplicate);
            return MacroFile.TryLoadQuietly(out var macros) ? (covers, macros) : null;
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            return null;
        }
    }
}
