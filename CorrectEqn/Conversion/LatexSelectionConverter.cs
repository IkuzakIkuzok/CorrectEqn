using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using CorrectEqn.Diagnostics;
using CorrectEqn.Editor;
using CorrectEqn.Numbering;
using CorrectEqn.UI;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Conversion;

internal static class LatexSelectionConverter
{
    internal static void Convert(Word.Application application) => ConvertOrPaste(application, LatexOrigin.Selection, null);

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

    internal static bool Paste(Word.Application application, string text) => ConvertOrPaste(application, LatexOrigin.Clipboard, text);

    internal static bool InsertFromEditor(Word.Application application, string text, bool replacing, EditorConditions conditions) =>
        ConvertOrPaste(application, LatexOrigin.Editor, text, replacing, conditions);

    private static bool ConvertOrPaste(Word.Application application, LatexOrigin origin, string pastedText,
        bool replacing = false, EditorConditions conditions = null)
    {
        var paste = origin != LatexOrigin.Selection;
        var context = "";
        InsertionState insertion = null;
        try
        {
            var range = application.Selection.Range.Duplicate;
            DebugLog.WriteConversionStart(() => $"{(paste ? "Paste" : "Convert")}: selection {range.Start}-{range.End}, story {range.StoryType}");
            Word.OMath equation = null;
            var resolved = paste
                ? TryResolvePasteTarget(range, origin, conditions, out var fromCaret, out var macros, out equation)
                : TryResolveConversionTarget(ref range, out fromCaret, out macros);
            if (!resolved) return false;
            if (equation is not null)
            {
                if (!TrySetReplacementRange(range, equation)) return false;
                replacing = true;
                DebugLog.Write(() => $"Paste: replacing equation {range.Start}-{range.End}");
            }

            context = paste ? pastedText : TrackedText.FinalText(range);
            DebugLog.Write(() => $"Resolved: range {range.Start}-{range.End}, source {(fromCaret ? "caret" : "selection")}, LaTeX: {DebugLog.OneLine(context)}");
            var reading = EquationSource.Read(context, () => conditions?.CoversWholeParagraphs ?? ConversionTarget.CoversWholeParagraphs(range), macros);
            var oldLabels = replacing ? ReadOldLabels(range) : [];
            var updateOld = replacing && (oldLabels.Length != 0 || range.Fields.Cast<Word.Field>().Any(EquationFields.IsEquationSequence));
            if (reading.Kind is EquationReadingKind.Reference or EquationReadingKind.Logo)
            {
                if (!paste) TrackedText.ExcludeOuterWhiteSpace(range);
                return InsertReferenceOrLogo(application, range, origin, reading, oldLabels, updateOld, out insertion);
            }

            var paragraph = GetEquationParagraph(ref reading, origin, ref context, out var correctedText);
            if (paragraph is null) return false;
            if (!paste && !IsDisplay(paragraph)) TrackedText.ExcludeOuterWhiteSpace(range);
            if (!TryPrepareEquationRange(range, paragraph, origin, paste && fromCaret, replacing, out var automatic)) return false;
            var labels = EquationLabels.Of(paragraph);
            if (HasLabelConflict(range, oldLabels, labels)) return false;
            if (RemovesReferencedLabel(range.Document, oldLabels, labels)) return false;
            if (KeepsLabelWhileTracking(range.Document, oldLabels, labels)) return false;

            InsertEquation(application, range, paragraph, out insertion);
            if (automatic || updateOld || replacing && labels.Count != 0)
                EquationFields.UpdateEquationNumbers(insertion.Document);
            insertion.PlaceCaretAfterEquation(application, IsDisplay(paragraph));
            insertion.EndRecord(application);
            if (origin == LatexOrigin.Editor) LastEditorInsertion.Remember(insertion, correctedText ?? pastedText, conditions, reading);
            return true;
        }
        catch (LatexConversionException exception)
        {
            ReportConversionError(exception, context, origin);
        }
        catch (InsertionRefusedException exception)
        {
            DebugLog.Exception(exception);
            ReportInsertionFailure(application, insertion, exception.Message);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            ReportInsertionFailure(application, insertion, Messages.Unexpected(exception));
        }
        finally
        {
            CloseRecord(application, insertion);
        }
        return false;
    }

    private static bool TrySetReplacementRange(Word.Range range, Word.OMath equation)
    {
        var refusal = ConversionTarget.EquationReplacementRefusal(equation, LatexOrigin.Clipboard);
        if (refusal is not null)
        {
            Messages.ShowError(refusal);
            return false;
        }
        // Leave the paragraph mark in place even when it was selected.
        var whole = equation.Range;
        range.SetRange(whole.Start, whole.End);
        return true;
    }

    // Read the equation's bookmarks in document order before insertion replaces the range.
    private static string[] ReadOldLabels(Word.Range range) =>
        range.Bookmarks.Cast<Word.Bookmark>()
            .Where(bookmark => bookmark.Range.Start >= range.Start && bookmark.Range.End <= range.End)
            .OrderBy(bookmark => bookmark.Range.Start)
            .Select(bookmark => EquationLabels.LabelOf(bookmark.Name)).Where(label => label is not null).ToArray();

    private static bool InsertReferenceOrLogo(Word.Application application, Word.Range range, LatexOrigin origin,
        EquationReading reading, string[] oldLabels, bool updateOld, out InsertionState insertion)
    {
        insertion = null;
        string name = null;
        if (reading.Kind == EquationReadingKind.Reference && !TryResolveReference(range, reading.Reference, out name)) return false;
        if (RemovesReferencedLabel(range.Document, oldLabels, Array.Empty<string>())) return false;

        NarrowToCoveredControl(range, display: false);
        insertion = new InsertionState(range);
        if (reading.Kind == EquationReadingKind.Reference)
            insertion.InsertReference(application, range, name, reading.Reference.Style);
        else
            insertion.InsertLogo(application, range, reading.Logo);
        if (updateOld) EquationFields.UpdateEquationNumbers(insertion.Document);
        insertion.EndRecord(application);
        if (origin == LatexOrigin.Editor) LastEditorInsertion.Forget();
        return true;
    }

    private static bool TryResolveReference(Word.Range range, EquationReference reference, out string name)
    {
        if (!EquationLabels.TryGetBookmarkName(reference.Label, out name))
        {
            DebugLog.Write(() => $"Refused: label too long: {reference.Label}");
            Messages.ShowError(string.Format(UiStrings.Current.LabelTooLong, reference.Label));
            return false;
        }
        if (!range.Document.Bookmarks.Exists(name))
        {
            DebugLog.Write(() => $"Refused: undefined reference: {reference.Label}");
            Messages.ShowError(string.Format(UiStrings.Current.ReferenceUndefined, reference.Label));
            return false;
        }
        return true;
    }

    private static XElement GetEquationParagraph(ref EquationReading reading, LatexOrigin origin, ref string context,
        out string correctedText)
    {
        correctedText = null;
        if (reading.Input is { } input)
        {
            context = input.Body;
            DebugLog.Write(() => $"ReadEquation: mode {input.Mode}");
        }
        var paragraph = reading.Paragraph;
        if (reading.Kind == EquationReadingKind.Approximable && ConfirmApproximation(reading))
            paragraph = reading.Approximation.Paragraph;
        if (paragraph is null && reading.Kind == EquationReadingKind.Error && reading.Correction is { } correction)
        {
            var accepted = LatexErrorText.ConfirmCorrection(correction);
            DebugLog.Write(() => $"ReadEquation: correction offered {correction.Original} -> {correction.Replacement} ({correction.Positions.Count}), accepted {accepted}");
            if (accepted)
            {
                correctedText = correction.Text;
                reading = correction.Reading;
                context = reading.Input.Body;
                paragraph = reading.Paragraph;
            }
        }
        if (paragraph is null) ReportConversionError(reading.Error, reading.ErrorSource, origin, reading.Suggestions);
        return paragraph;
    }

    private static bool TryPrepareEquationRange(Word.Range range, XElement paragraph, LatexOrigin origin,
        bool pasteAtCaret, bool replacing, out bool automatic)
    {
        if (IsDisplay(paragraph))
        {
            var paragraphs = TrackedText.FinalParagraphs(range);
            if (paragraphs.ShapeRange.Count != 0)
            {
                DebugLog.Write(() => "Refused: display math in a paragraph with a shape anchor");
                Messages.ShowError(ShapeAnchorRefusal(origin));
                automatic = false;
                return false;
            }
            // Replace the remaining plain white space so the equation is alone in its paragraph.
            // Refuse if extending the selection would discard anything else.
            if (pasteAtCaret || !replacing)
            {
                var end = Math.Max(range.End, paragraphs.End - 1);
                if (!ConversionTarget.OnlyWhiteSpaceOutside(range, paragraphs.Start, end))
                {
                    DebugLog.Write(() => "Refused: more than white space outside the selection in the display paragraphs");
                    Messages.ShowError(WholeParagraphRefusal(origin));
                    automatic = false;
                    return false;
                }
                range.SetRange(paragraphs.Start, end);
            }
        }
        automatic = EquationFields.HasAutomaticNumber(paragraph);
        if (range.StoryType != Word.WdStoryType.wdMainTextStory && automatic)
        {
            DebugLog.Write(() => "Refused: automatic number outside the main text");
            Messages.ShowError(UiStrings.Current.AutomaticNumberOutsideMainText);
            return false;
        }
        return true;
    }

    private static bool HasLabelConflict(Word.Range range, string[] oldLabels, IReadOnlyList<string> labels)
    {
        foreach (var label in labels)
        {
            if (oldLabels.Contains(label)) continue;
            // EquationLabels.Of returns only labels whose bookmark name LabelOf has checked.
            if (!EquationLabels.TryGetBookmarkName(label, out var name))
                throw new InvalidOperationException($"EquationLabels.Of returned a label without a bookmark name: {label}");
            if (!range.Document.Bookmarks.Exists(name)) continue;
            DebugLog.Write(() => $"Refused: label already used: {label}");
            Messages.ShowError(string.Format(UiStrings.Current.LabelAlreadyUsed, label));
            return true;
        }
        return false;
    }

    private static void InsertEquation(Word.Application application, Word.Range range, XElement paragraph,
        out InsertionState insertion)
    {
        var package = FlatOpcPackage.Create(paragraph, range.Paragraphs[1].Range.WordOpenXML);
        var display = IsDisplay(paragraph);
        NarrowToCoveredControl(range, display);
        insertion = new InsertionState(range);
        insertion.Insert(application, range, package, display);
    }

    // Preserve the outermost control when the range covers both marks and at most a final paragraph mark.
    private static void NarrowToCoveredControl(Word.Range range, bool display)
    {
        foreach (Word.ContentControl control in range.ContentControls)
        {
            var contents = control.Range;
            if (contents.Start - 1 != range.Start || contents.End + 1 > range.End) continue;
            var after = range.Duplicate;
            after.SetRange(contents.End + 1, range.End);
            if (after.Text is not (null or "" or "\r")) continue;

            // Word reopens a new display equation alone in this control as an inline equation.
            if (display)
            {
                var equations = contents.OMaths;
                if (equations.Count == 0 || equations[1].Type != Word.WdOMathType.wdOMathDisplay)
                    throw new InsertionRefusedException(UiStrings.Current.DisplayInContentControl);
            }
            // Reject All cannot reliably restore a tracked replacement of the whole control.
            if (range.Document.TrackRevisions)
                throw new InsertionRefusedException(UiStrings.Current.CoveredControlTracked);

            range.SetRange(contents.Start, contents.End);
            return;
        }
    }

    private static bool RemovesReferencedLabel(Word.Document document, string[] oldLabels, IReadOnlyList<string> labels)
    {
        if (oldLabels.All(labels.Contains)) return false;
        var referenced = new HashSet<string>(EquationFields.References(document).Select(reference => reference.Label));
        foreach (var label in oldLabels)
        {
            if (labels.Contains(label) || !referenced.Contains(label)) continue;
            DebugLog.Write(() => $"Refused: referenced label would be removed: {label}");
            Messages.ShowError(string.Format(UiStrings.Current.EditorReferencedLabel, label));
            return true;
        }
        return false;
    }

    // A tracked deletion retains its bookmarks, so Word would drop the same names from the replacement.
    private static bool KeepsLabelWhileTracking(Word.Document document, string[] oldLabels, IReadOnlyList<string> labels)
    {
        if (oldLabels.Length == 0 || !document.TrackRevisions) return false;
        foreach (var label in oldLabels)
        {
            if (!labels.Contains(label)) continue;
            DebugLog.Write(() => $"Refused: label kept while tracking: {label}");
            Messages.ShowError(string.Format(UiStrings.Current.ReplaceKeepsLabelWhileTracking, label));
            return true;
        }
        return false;
    }

    // Check the insertion target before loading the editor session's macros or the macro file.
    private static bool TryResolvePasteTarget(Word.Range range, LatexOrigin origin, EditorConditions conditions,
        out bool fromCaret, out LatexMacros macros, out Word.OMath equation)
    {
        macros = null;
        equation = null;
        var refusal = origin == LatexOrigin.Clipboard
            ? ConversionTarget.CheckPasteTarget(range, out equation)
            : ConversionTarget.CheckInsertionTarget(range, origin);
        fromCaret = range.Start == range.End;
        if (refusal is not null)
        {
            Messages.ShowError(refusal);
            return false;
        }
        if (conditions is not null)
        {
            macros = conditions.Macros;
            return true;
        }
        if (MacroFile.TryLoad(out macros)) return true;
        DebugLog.Write(() => "Refused: macro file not usable");
        return false;
    }

    // A conversion needs LaTeX: the selection, or the math around the caret.
    private static bool TryResolveConversionTarget(ref Word.Range range, out bool fromCaret, out LatexMacros macros)
    {
        macros = null;
        var refusal = ConversionTarget.CheckSelectionStory(range, out var tracking);
        fromCaret = range.Start == range.End;
        if (refusal is not null)
        {
            Messages.ShowError(refusal);
            return false;
        }
        if (!MacroFile.TryLoad(out macros))
        {
            DebugLog.Write(() => "Refused: macro file not usable");
            return false;
        }
        refusal = ConversionTarget.OriginalViewRefusal(range, tracking);
        if (refusal is null && fromCaret)
        {
            range = ConversionTarget.FindMathAtCaret(range);
            if (range is null)
            {
                DebugLog.Write(() => "Refused: no math at the caret");
                refusal = UiStrings.Current.NoMathAtCursor;
            }
            else refusal = ConversionTarget.RevisionRefusal(range);
        }
        else
            refusal ??= ConversionTarget.SelectionRefusal(range);
        if (refusal is null) return true;
        Messages.ShowError(refusal);
        return false;
    }

    private static bool ConfirmApproximation(EquationReading reading)
    {
        DebugLog.Exception(reading.Error);
        var accepted = LatexErrorText.ConfirmApproximation(reading.Approximation);
        DebugLog.Write(() => $"ReadEquation: mode {reading.Input.Mode}, approximation offered true, accepted {accepted}");
        return accepted;
    }

    private static string WholeParagraphRefusal(LatexOrigin origin) => origin switch
    {
        LatexOrigin.Clipboard => UiStrings.Current.PasteDisplayRequiresWholeParagraph,
        LatexOrigin.Editor => UiStrings.Current.EditorDisplayRequiresWholeParagraph,
        _ => UiStrings.Current.DisplayRequiresWholeParagraph,
    };

    private static string ShapeAnchorRefusal(LatexOrigin origin) => origin switch
    {
        LatexOrigin.Clipboard => UiStrings.Current.PasteDisplayWithShapeAnchor,
        LatexOrigin.Editor => UiStrings.Current.EditorDisplayWithShapeAnchor,
        _ => UiStrings.Current.DisplayWithShapeAnchor,
    };

    private static void ReportConversionError(LatexConversionException exception, string context, LatexOrigin origin,
        IReadOnlyList<string> suggestions = null)
    {
        DebugLog.Exception(exception);
        DebugLog.Write(() => $"Refused: {exception.Kind}");
        Messages.ShowError(LatexErrorText.Describe(exception, context, origin, suggestions));
    }

    private static bool IsDisplay(XElement paragraph)
    {
        var m = OpenXmlNamespaces.Math;
        return paragraph.Element(m + "oMathPara") is not null;
    }

    private static void ReportInsertionFailure(Word.Application application, InsertionState insertion, string message)
    {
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
