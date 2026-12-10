using CorrectEqn.Core;
using System;
using System.Linq;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    internal static void Convert(Word.Application application)
    {
        var context = "";
        InsertionState insertion = null;
        try
        {
            if (!MacroFile.TryLoad(out var macros)) return;
            var range = application.Selection.Range.Duplicate;
            if (!IsPlainText(range))
            {
                ShowError(UiStrings.Current.SelectionNotPlainText);
                return;
            }
            var paragraph = ReadEquation(range, macros, ref context);
            var package = FlatOpcPackage.Create(paragraph, range.Paragraphs[1].Range.WordOpenXML);
            insertion = new InsertionState(range);
            insertion.Insert(application, range, package);
            UpdateEquationNumbers(insertion.Document, paragraph);
            insertion.EndRecord(application);
        }
        catch (LatexConversionException exception)
        {
            ShowError(Describe(exception, context));
        }
        catch (Exception exception)
        {
            ReportInsertionFailure(application, insertion, exception);
        }
        finally
        {
            CloseRecord(application, insertion);
        }
    }

    private static XElement ReadEquation(Word.Range range, LatexMacros macros, ref string context)
    {
        context = range.Text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
        var input = LatexInputReader.Read(context, CoversWholeParagraphs(range));
        context = input.Body;
        try
        {
            return OmmlConverter.Convert(input, macros);
        }
        catch (LatexConversionException)
        {
            var approximate = OmmlConverter.ConvertApproximately(input, macros);
            if (approximate.Approximations.Count == 0 || !ConfirmApproximation(approximate)) throw;
            return approximate.Paragraph;
        }
    }

    private static bool ConfirmApproximation(ApproximateConversion conversion)
    {
        var lines = conversion.Approximations.Select(entry =>
            entry.Original + UiStrings.Current.ReplacementSeparator + (entry.Replacement.Length == 0 ? UiStrings.Current.ApproximationRemoved : entry.Replacement));
        var message = UiStrings.Current.ApproximationIntro + "\n\n"
            + string.Join("\n", lines);
        if (conversion.Approximations.Any(entry => entry.Command is @"\color" or @"\textcolor"))
            message += "\n\n" + UiStrings.Current.ApproximationColor;
        message += "\n" + UiStrings.Current.ApproximationQuestion;
        return MessageBox.Show(message, UiStrings.Current.Caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;
    }

    private static void UpdateEquationNumbers(Word.Document document, XElement paragraph)
    {
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        if (!paragraph.Descendants(w + "instrText").Any()) return;
        foreach (Word.Field field in document.StoryRanges[Word.WdStoryType.wdMainTextStory].Fields)
        {
            if (field.Type == Word.WdFieldType.wdFieldSequence
                && Regex.IsMatch(field.Code.Text, @"^\s*SEQ\s+Equation(?=\s|$)", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
            {
                field.Update();
            }
        }
    }

    private static void ReportInsertionFailure(Word.Application application, InsertionState insertion, Exception exception)
    {
        var message = UiStrings.Current.UnexpectedError + "\n" + exception.Message;
        try
        {
            insertion?.Rollback(application);
        }
        catch (Exception rollbackException)
        {
            message += "\n" + rollbackException.Message;
        }
        ShowError(message);
    }

    private static void CloseRecord(Word.Application application, InsertionState insertion)
    {
        try
        {
            insertion?.EndRecord(application);
        }
        catch (Exception exception)
        {
            ShowError(UiStrings.Current.UnexpectedError + "\n" + exception.Message);
        }
    }

    private sealed class InsertionState
    {
        private readonly int start;
        private readonly int end;
        private readonly string selectedText;
        private readonly Word.Range story;
        private readonly int storyEnd;
        private readonly int paragraphCount;
        private bool recordOpen;
        private bool insertionAttempted;

        internal Word.Document Document { get; }

        internal InsertionState(Word.Range range)
        {
            this.Document = range.Document;
            this.start = range.Start;
            this.end = range.End;
            this.selectedText = range.Text;
            this.story = this.Document.StoryRanges[Word.WdStoryType.wdMainTextStory];
            this.storyEnd = this.story.End;
            this.paragraphCount = this.Document.Paragraphs.Count;
        }

        internal void Insert(Word.Application application, Word.Range range, string package)
        {
            application.UndoRecord.StartCustomRecord(UiStrings.Current.UndoEntry);
            this.recordOpen = true;
            this.insertionAttempted = true;
            range.InsertXML(package);
            RemoveExtraParagraphMark();
        }

        private void RemoveExtraParagraphMark()
        {
            if (this.Document.Paragraphs.Count > this.paragraphCount)
            {
                var mark = this.Document.Range(this.start, this.start).Paragraphs[1].Range.End - 1;
                this.Document.Range(mark, mark + 1).Delete();
            }
        }

        internal void EndRecord(Word.Application application)
        {
            if (!this.recordOpen) return;
            application.UndoRecord.EndCustomRecord();
            this.recordOpen = false;
        }

        internal void Rollback(Word.Application application)
        {
            EndRecord(application);
            // InsertXML can throw either before or after changing Word. Do not undo
            // a previous user action if this custom record made no changes.
            if (!this.insertionAttempted || !HasChanges()) return;
            object count = 1;
            this.Document.Undo(ref count);
            this.Document.Range(this.start, this.end).Select();
        }

        private bool HasChanges() => this.story.End != this.storyEnd
            || this.Document.Range(this.start, this.end).Text != this.selectedText;
    }

    private static bool IsPlainText(Word.Range range)
    {
        if (range.Start == range.End || range.OMaths.Count != 0 || range.Fields.Count != 0
            || range.Tables.Count != 0 || range.InlineShapes.Count != 0) return false;
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        var xml = XElement.Parse(range.WordOpenXML);
        if (xml.Descendants(w + "body").Descendants().Any(element => element.Name == w + "drawing"
            || element.Name == w + "pict" || element.Name == w + "object")) return false;
        // Word's range collections can omit a field or table when only part of it is
        // selected. Inspect its enclosing paragraphs as well, using range intersection.
        var paragraphs = range.Duplicate;
        paragraphs.Expand(Word.WdUnits.wdParagraph);
        foreach (Word.Field field in paragraphs.Fields)
            if (field.Code.Start - 1 < range.End && field.Result.End + 1 > range.Start) return false;
        foreach (Word.Table table in paragraphs.Tables)
            if (table.Range.Start < range.End && table.Range.End > range.Start) return false;
        foreach (Word.OMath math in paragraphs.OMaths)
            if (math.Range.Start < range.End && math.Range.End > range.Start) return false;
        return range.Text is not null;
    }

    private static bool CoversWholeParagraphs(Word.Range range)
    {
        var first = range.Paragraphs[1].Range;
        var last = range.Paragraphs[range.Paragraphs.Count].Range;
        var before = range.Duplicate;
        before.SetRange(first.Start, range.Start);
        var after = range.Duplicate;
        after.SetRange(Math.Min(range.End, last.End - 1), last.End - 1);
        return string.IsNullOrWhiteSpace(before.Text) && string.IsNullOrWhiteSpace(after.Text);
    }

    private static string Describe(LatexConversionException exception, string source)
    {
        var message = exception.Kind switch
        {
            LatexErrorKind.Empty => UiStrings.Current.Empty,
            LatexErrorKind.UnsupportedColor => string.Format(UiStrings.Current.UnsupportedColor, exception.Detail),
            LatexErrorKind.UnsupportedCommand => string.Format(UiStrings.Current.UnsupportedCommand, exception.Detail),
            LatexErrorKind.UnsupportedEnvironment => string.Format(UiStrings.Current.UnsupportedEnvironment, exception.Detail),
            LatexErrorKind.UnbalancedGroup => UiStrings.Current.UnbalancedGroup,
            LatexErrorKind.MissingArgument => string.Format(UiStrings.Current.MissingArgument, exception.Detail),
            LatexErrorKind.InvalidDelimiter => UiStrings.Current.InvalidDelimiter,
            LatexErrorKind.DoubleScript => UiStrings.Current.DoubleScript,
            LatexErrorKind.MisplacedToken => UiStrings.Current.MisplacedToken,
            LatexErrorKind.DisplayRequiresWholeParagraph => UiStrings.Current.DisplayRequiresWholeParagraph,
            LatexErrorKind.MacroExpansionLimit => UiStrings.Current.MacroExpansionLimit,
            _ => exception.Message,
        };
        return message + "\n" + ErrorContext(source, exception.Position);
    }

    internal static string ErrorContext(string source, int errorPosition)
    {
        var position = Math.Max(0, Math.Min(errorPosition, source.Length));
        var start = Math.Max(0, position - 20);
        return source.Substring(start, position - start) + UiStrings.Current.ErrorPositionMarker
            + source.Substring(position, Math.Min(20, source.Length - position));
    }

    internal static void ShowError(string message) => MessageBox.Show(message, UiStrings.Current.Caption, MessageBoxButtons.OK, MessageBoxIcon.Error);
}
