using CorrectEqn.Core;
using System;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexSelectionConverter
{
    internal static void Convert(Word.Application application) => ConvertOrPaste(application, null);

    internal static void PasteClipboard(Word.Application application)
    {
        string text;
        try
        {
            text = ReadClipboard();
        }
        catch (ExternalException exception)
        {
            DebugLog.Exception(exception);
            DebugLog.Write(() => "Refused: clipboard unreadable");
            Messages.ShowError(UiStrings.Current.ClipboardUnreadable);
            return;
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
            return;
        }
        if (string.IsNullOrWhiteSpace(text))
        {
            DebugLog.Write(() => "Refused: no clipboard text");
            Messages.ShowError(UiStrings.Current.NoClipboardText);
            return;
        }
        Paste(application, text);
    }

    private static string ReadClipboard()
    {
        for (var attempt = 0; ; attempt++)
        {
            try
            {
                return Clipboard.ContainsText(TextDataFormat.UnicodeText) ? Clipboard.GetText(TextDataFormat.UnicodeText) : "";
            }
            catch (ExternalException) when (attempt < 4)
            {
                Thread.Sleep(75);
            }
        }
    }

    internal static void Paste(Word.Application application, string text) => ConvertOrPaste(application, text);

    private static void ConvertOrPaste(Word.Application application, string clipboardText)
    {
        var paste = clipboardText is not null;
        var context = "";
        var bodyOffset = 0;
        InsertionState insertion = null;
        try
        {
            var range = application.Selection.Range.Duplicate;
            if (paste)
                DebugLog.WriteConversionStart(() => "Paste: clipboard text");
            else
                DebugLog.WriteConversionStart(() => $"Convert: selection {range.Start}-{range.End}, story {range.StoryType}");
            if (range.StoryType == Word.WdStoryType.wdCommentsStory)
            {
                DebugLog.Write(() => "Refused: comment");
                Messages.ShowError(UiStrings.Current.ConversionInComment);
                return;
            }
            // Other Word reads can close an unposted comment card.
            bool tracking;
            try
            {
                tracking = range.Document.TrackRevisions;
            }
            catch (COMException exception) when (exception.ErrorCode == unchecked((int)0x800A11FD))
            {
                DebugLog.Write(() => "Refused: Word refuses TrackRevisions (error 4605)");
                Messages.ShowError(UiStrings.Current.ConversionUnavailable);
                return;
            }
            ConversionTarget.TrimEndOfCellMark(range);
            if (!MacroFile.TryLoad(out var macros))
            {
                DebugLog.Write(() => "Refused: macro file not usable");
                return;
            }
            if (tracking && TrackedText.IsOriginalView(range))
            {
                DebugLog.Write(() => "Refused: Original view with Track Changes on");
                Messages.ShowError(UiStrings.Current.RevisionsInOriginalView);
                return;
            }
            var fromCaret = range.Start == range.End;
            if (fromCaret && paste)
            {
                if (IsBlockedCaret(range))
                {
                    DebugLog.Write(() => "Refused: caret inside equation, field or end-of-row mark");
                    Messages.ShowError(UiStrings.Current.PasteInsideEquationOrField);
                    return;
                }
            }
            else if (fromCaret)
            {
                range = ConversionTarget.FindMathAtCaret(range);
                if (range is null)
                {
                    DebugLog.Write(() => "Refused: no math at the caret");
                    Messages.ShowError(UiStrings.Current.NoMathAtCursor);
                    return;
                }
            }
            else if (!ConversionTarget.IsPlainText(range))
            {
                DebugLog.Write(() => "Refused: selection is not plain text");
                Messages.ShowError(UiStrings.Current.SelectionNotPlainText);
                return;
            }
            var refusal = paste && fromCaret ? null : RevisionRefusal(range);
            if (refusal is not null)
            {
                DebugLog.Write(() => $"Refused: {refusal}");
                Messages.ShowError(refusal);
                return;
            }
            context = paste ? Normalize(clipboardText) : TrackedText.FinalText(range);
            DebugLog.Write(() => $"Resolved: range {range.Start}-{range.End}, source {(fromCaret ? "caret" : "selection")}, LaTeX: {DebugLog.OneLine(context)}");
            var reference = EquationReference.TryRead(context);
            if (reference is not null)
            {
                if (!EquationLabels.TryGetBookmarkName(reference.Label, out var name))
                {
                    DebugLog.Write(() => $"Refused: label too long: {reference.Label}");
                    Messages.ShowError(string.Format(UiStrings.Current.LabelTooLong, reference.Label));
                    return;
                }
                if (!range.Document.Bookmarks.Exists(name))
                {
                    DebugLog.Write(() => $"Refused: undefined reference: {reference.Label}");
                    Messages.ShowError(string.Format(UiStrings.Current.ReferenceUndefined, reference.Label));
                    return;
                }
                insertion = new InsertionState(range);
                insertion.InsertReference(application, range, name, reference.Style);
                insertion.EndRecord(application);
                return;
            }
            var paragraph = ReadEquation(range, macros, paste, ref context, ref bodyOffset);
            if (IsDisplay(paragraph))
            {
                var paragraphs = TrackedText.FinalParagraphs(range);
                if (paste && fromCaret)
                    range.SetRange(paragraphs.Start, paragraphs.End - 1);
                if (paragraphs.ShapeRange.Count != 0)
                {
                    DebugLog.Write(() => "Refused: display math in a paragraph with a shape anchor");
                    Messages.ShowError(UiStrings.Current.DisplayWithShapeAnchor);
                    return;
                }
            }
            if (range.StoryType != Word.WdStoryType.wdMainTextStory && EquationFields.HasAutomaticNumber(paragraph))
            {
                DebugLog.Write(() => "Refused: automatic number outside the main text");
                Messages.ShowError(UiStrings.Current.AutomaticNumberOutsideMainText);
                return;
            }
            foreach (var label in EquationLabels.Of(paragraph))
            {
                // EquationLabels.Of returns only labels whose bookmark name LabelOf has checked.
                if (!EquationLabels.TryGetBookmarkName(label, out var name))
                    throw new InvalidOperationException($"EquationLabels.Of returned a label without a bookmark name: {label}");
                if (!range.Document.Bookmarks.Exists(name)) continue;
                DebugLog.Write(() => $"Refused: label already used: {label}");
                Messages.ShowError(string.Format(UiStrings.Current.LabelAlreadyUsed, label));
                return;
            }
            var package = FlatOpcPackage.Create(paragraph, range.Paragraphs[1].Range.WordOpenXML);
            insertion = new InsertionState(range);
            insertion.Insert(application, range, package, IsDisplay(paragraph));
            EquationFields.UpdateEquationNumbers(insertion.Document, paragraph);
            insertion.PlaceCaretAfterEquation(application, IsDisplay(paragraph));
            insertion.EndRecord(application);
        }
        catch (LatexConversionException exception)
        {
            DebugLog.Exception(exception);
            DebugLog.Write(() => $"Refused: {exception.Kind}");
            Messages.ShowError(LatexErrorText.Describe(exception, context, paste, bodyOffset));
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            ReportInsertionFailure(application, insertion, exception);
        }
        finally
        {
            CloseRecord(application, insertion);
        }
    }

    private static bool IsBlockedCaret(Word.Range range)
    {
        var caret = range.Start;
        if ((bool)range.Information[Word.WdInformation.wdWithInTable] && ConversionTarget.CellAt(range, caret) is null)
            return true;
        var paragraph = range.Paragraphs[1].Range;
        foreach (Word.OMath math in paragraph.OMaths)
            if (math.Range.Start < caret && caret < math.Range.End) return true;
        foreach (Word.Field field in paragraph.Fields)
            if (field.Code.Start - 1 < caret && caret < field.Result.End + 1) return true;
        return false;
    }

    private static string RevisionRefusal(Word.Range range)
    {
        var any = false;
        var unsupported = false;
        foreach (Word.Revision revision in range.Revisions)
        {
            DebugLog.Write(() => $"Revision: {revision.Type} {revision.Range.Start}-{revision.Range.End}");
            any = true;
            if (revision.Type is Word.WdRevisionType.wdRevisionProperty or Word.WdRevisionType.wdRevisionParagraphProperty
                or Word.WdRevisionType.wdRevisionStyle) continue;
            if (!TrackedText.LeftOut(revision) && revision.Type is not Word.WdRevisionType.wdRevisionInsert
                and not Word.WdRevisionType.wdRevisionMovedTo) unsupported = true;
        }
        if (any && !range.Document.TrackRevisions) return UiStrings.Current.RevisionsWithTrackingOff;
        return unsupported ? UiStrings.Current.RevisionsNotSupported : null;
    }

    private static string Normalize(string text) => text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');

    private static XElement ReadEquation(Word.Range range, LatexMacros macros, bool paste, ref string context, ref int bodyOffset)
    {
        if (!paste) context = Normalize(context);
        var input = LatexInputReader.Read(context, ConversionTarget.CoversWholeParagraphs(range));
        // Converter positions are relative to Body. Keep the clipboard's surrounding text in paste errors.
        if (paste)
        {
            // The reader trims whitespace and removes equal lengths from each end of the trimmed input.
            var trimmed = context.TrimStart();
            bodyOffset = context.Length - trimmed.Length + (trimmed.TrimEnd().Length - input.Body.Length) / 2;
        }
        else
            context = input.Body;
        DebugLog.Write(() => $"ReadEquation: mode {input.Mode}");
        try
        {
            return OmmlConverter.Convert(input, macros);
        }
        catch (LatexConversionException exception) when (exception.Kind != LatexErrorKind.NestingLimit)
        {
            DebugLog.Exception(exception);
            var approximate = OmmlConverter.ConvertApproximately(input, macros);
            if (approximate.Approximations.Count == 0) throw;
            var accepted = LatexErrorText.ConfirmApproximation(approximate);
            DebugLog.Write(() => $"ReadEquation: mode {input.Mode}, approximation offered true, accepted {accepted}");
            if (!accepted) throw;
            return approximate.Paragraph;
        }
    }

    private static bool IsDisplay(XElement paragraph)
    {
        var m = OpenXmlNamespaces.Math;
        return paragraph.Element(m + "oMathPara") is not null;
    }

    private static void ReportInsertionFailure(Word.Application application, InsertionState insertion, Exception exception)
    {
        var message = Messages.Unexpected(exception);
        try
        {
            insertion?.Rollback(application);
        }
        catch (Exception rollbackException)
        {
            DebugLog.Exception(rollbackException);
            message += "\n" + rollbackException.Message;
        }
        Messages.ShowError(message);
    }

    private static void CloseRecord(Word.Application application, InsertionState insertion)
    {
        try
        {
            insertion?.EndRecord(application);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
        }
    }
}
