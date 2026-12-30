using CorrectEqn.Core;
using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Conversion;

internal static class ConversionTarget
{
    internal static Word.Range FindMathAtCaret(Word.Range selection)
    {
        var paragraph = TrackedText.FinalParagraphs(selection);
        var contentStart = paragraph.Start;
        var contentEnd = paragraph.End - 1;
        var caret = selection.Start;
        if (caret < contentStart || caret > contentEnd) return null;

        var obstacles = new List<(int Start, int End)>();
        foreach (Word.OMath math in paragraph.OMaths)
            AddObstacle(math.Range.Start, math.Range.End);
        foreach (Word.Field field in paragraph.Fields)
            AddObstacle(field.Code.Start - 1, field.Result.End + 1);
        foreach (Word.Shape shape in paragraph.ShapeRange)
        {
            var anchor = shape.Anchor;
            AddObstacle(anchor.Start, anchor.End);
        }
        // Each control mark occupies one position but contributes no text.
        foreach (Word.ContentControl control in paragraph.ContentControls)
        {
            var contents = control.Range;
            AddObstacle(contents.Start - 1, contents.Start);
            AddObstacle(contents.End, contents.End + 1);
        }
        var merged = new List<(int Start, int End)>();
        foreach (var obstacle in obstacles.OrderBy(item => item.Start))
        {
            if (merged.Count == 0 || merged[merged.Count - 1].End < obstacle.Start)
                merged.Add(obstacle);
            else
            {
                var (start, end) = merged[merged.Count - 1];
                merged[merged.Count - 1] = (start, Math.Max(end, obstacle.End));
            }
        }

        var text = new StringBuilder();
        var pieces = new List<(int DocumentStart, int TextStart, int Length)>();
        var mappedCaret = -1;
        var position = contentStart;
        foreach (var (start, end) in merged)
        {
            if (start < caret && caret < end) return null;
            if (!AppendPiece(position, start)) return null;
            text.Append(LatexMathLocator.Obstacle);
            position = end;
        }
        if (!AppendPiece(position, contentEnd) || mappedCaret < 0) return null;

        var source = text.ToString();
        var found = LatexMathLocator.Find(source, mappedCaret) ?? EquationReference.Find(source, mappedCaret)
            ?? TexLogo.Find(source, mappedCaret);
        if (found is not { } located) return null;
        var (firstPosition, firstOffset, firstLength) = pieces.FirstOrDefault(p => p.TextStart <= located.Start && located.Start < p.TextStart + p.Length);
        var (lastPosition, lastOffset, lastLength) = pieces.FirstOrDefault(p => p.TextStart < located.End && located.End <= p.TextStart + p.Length);
        if (firstLength == 0 || lastLength == 0) return null;
        var result = TrackedText.Slice(selection, firstPosition + located.Start - firstOffset,
            lastPosition + located.End - lastOffset);
        return TrackedText.FinalText(result) == source.Substring(located.Start, located.End - located.Start) && IsPlainText(result)
            ? result : null;

        void AddObstacle(int start, int end)
        {
            start = Math.Max(start, contentStart);
            end = Math.Min(end, contentEnd);
            if (start < end && TrackedText.FinalPieces(TrackedText.Slice(selection, start, end)).Any()) obstacles.Add((start, end));
        }

        bool AppendPiece(int start, int end)
        {
            if (start <= caret && caret <= end) mappedCaret = text.Length;
            foreach (var piece in TrackedText.FinalPieces(TrackedText.Slice(selection, start, end)))
            {
                var value = TrackedText.PieceText(piece);
                if (value.Length != piece.End - piece.Start) return false;
                if (piece.Start <= caret && caret <= end) mappedCaret = text.Length + Math.Min(caret, piece.End) - piece.Start;
                pieces.Add((piece.Start, text.Length, value.Length));
                text.Append(value);
            }
            return true;
        }
    }

    internal static bool IsPlainText(Word.Range range)
    {
        if (range.Start == range.End || range.OMaths.Count != 0 || range.Fields.Count != 0
            || range.InlineShapes.Count != 0 || range.ShapeRange.Count != 0) return false;
        if (range.StoryType == Word.WdStoryType.wdMainTextStory && range.Sections.Count > 1) return false;
        var insideCell = IsInsideOneCell(range);
        if (!insideCell && (range.Tables.Count != 0
            || range.Text?.IndexOf('\a') >= 0
            || CellAt(range, range.Start) is not null
            || CellAt(range, range.End - 1) is not null)) return false;
        // Word's range collections can omit a field or table when only part of it is
        // selected. Inspect its enclosing paragraphs as well, using range intersection.
        var paragraphs = range.Duplicate;
        paragraphs.Expand(Word.WdUnits.wdParagraph);
        foreach (Word.Field field in paragraphs.Fields)
            if (field.Code.Start - 1 < range.End && field.Result.End + 1 > range.Start) return false;
        foreach (Word.Table table in paragraphs.Tables)
            if (!insideCell && table.Range.Start < range.End && table.Range.End > range.Start) return false;
        foreach (Word.OMath math in paragraphs.OMaths)
            if (math.Range.Start < range.End && math.Range.End > range.Start) return false;
        // Check fields first because Word cannot return XML for a range inside a hidden field code.
        var w = OpenXmlNamespaces.WordprocessingML;
        var xml = XElement.Parse(range.WordOpenXML);
        if (xml.Descendants(w + "body").Descendants().Any(element => element.Name == w + "drawing"
            || element.Name == w + "pict" || element.Name == w + "object")) return false;
        return range.Text is not null;
    }

    internal static Word.Range CellAt(Word.Range range, int position)
    {
        var point = range.Duplicate;
        point.SetRange(position, position);
        // At an end-of-row mark Word reports a table but no cell (Cells[1] throws).
        return (bool)point.Information[Word.WdInformation.wdWithInTable] && point.Cells.Count != 0
            ? point.Cells[1].Range : null;
    }

    // Word error 4605, "this method or property is not available because ...".
    private const int MethodNotAvailable = unchecked((int)0x800A11FD);

    // The first checks of every conversion and insertion: the selection's story, and whether Word lets the add-in work
    // on the document (TryReadTrackRevisions). Then trims an end-of-cell mark or section break off the range.
    // Returns the message to refuse with, or null. Reads only and never changes the document.
    internal static string CheckSelectionStory(Word.Range range, out bool tracking)
    {
        tracking = false;
        if (range.StoryType == Word.WdStoryType.wdCommentsStory)
        {
            DebugLog.Write(() => "Refused: comment");
            return UiStrings.Current.ConversionInComment;
        }
        if (!TryReadTrackRevisions(range, out tracking))
        {
            DebugLog.Write(() => "Refused: Word refuses TrackRevisions (error 4605)");
            return UiStrings.Current.ConversionUnavailable;
        }
        if (HasUnstablePageBreak(range.Document))
        {
            DebugLog.Write(() => "Refused: a page break that ends its paragraph");
            return UiStrings.Current.UnstablePageBreak;
        }
        TrimEndOfCellMark(range);
        TrimSectionBreak(range);
        return null;
    }

    // Issue #80: a page break ending a paragraph in the main text can hang Word on a Revisions read in any story.
    internal static bool HasUnstablePageBreak(Word.Document document)
    {
        var story = document.StoryRanges[Word.WdStoryType.wdMainTextStory];
        story.TextRetrievalMode.IncludeHiddenText = true;
        story.TextRetrievalMode.IncludeFieldCodes = false;
        var text = story.Text ?? "";
        if (text.IndexOf('\f') < 0) return false;

        // Tables and field codes can shift text indexes away from Word positions even when the lengths match.
        var start = story.Start;
        var end = story.End;
        var walker = document.Range(start, start);
        object pageBreak = "\f";
        while (true)
        {
            walker.MoveUntil(ref pageBreak);
            var position = walker.Start;
            if (position >= end) return false;
            var character = document.Range(position, position + 1);
            if (character.Text != "\f") return false;
            if (EndsParagraphOnly(document, character, position)) return true;
            walker.SetRange(position + 1, position + 1);
        }
    }

    private static bool EndsParagraphOnly(Word.Document document, Word.Range paragraph, int position)
    {
        paragraph.Expand(Word.WdUnits.wdParagraph);
        if (paragraph.End != position + 1) return false;
        var section = document.Range(position, position + 1);
        section.Expand(Word.WdUnits.wdSection);
        return section.End != position + 1;
    }

    // Reads range.Document.TrackRevisions; false when Word refuses it with error 4605.
    //
    // Word refuses this property with error 4605 while a comment card is selected, including a new comment that is
    // not posted yet. In that state Selection stays in the main text (right after the commented text) and
    // Document.Comments does not list the comment; in what we tried, nothing else told this state apart from a caret
    // in the main text. Word gives the same error in Read Mode and in documents whose editing is restricted to filling
    // in forms. Its message is localized, so the three are not told apart and share one refusal. In what we tried, some
    // other reads closed the card of an unposted comment, so nothing but the selection's range, story and document is
    // read before this. Probes: docs/WORD-BEHAVIOR.md, "Stories other than the main text".
    internal static bool TryReadTrackRevisions(Word.Range range, out bool tracking)
    {
        try
        {
            tracking = range.Document.TrackRevisions;
            return true;
        }
        catch (COMException exception) when (exception.ErrorCode == MethodNotAvailable)
        {
            tracking = false;
            return false;
        }
    }

    // With Track Changes on, the Original view hides what the add-in would insert.
    internal static string OriginalViewRefusal(Word.Range range, bool tracking)
    {
        if (!tracking || !TrackedText.IsOriginalView(range)) return null;
        DebugLog.Write(() => "Refused: Original view with Track Changes on");
        return UiStrings.Current.RevisionsInOriginalView;
    }

    // Checks that new content can be inserted at the selection, in place of the selected text or at the caret: a
    // paste, or any other way of inserting. Trims an end-of-cell mark or section break off the range, as a conversion
    // does. Returns the message to refuse with, or null. Reads only and never changes the document.
    internal static string CheckInsertionTarget(Word.Range range, LatexOrigin origin) =>
        CheckInsertionTarget(range, origin, false, out _);

    internal static string CheckPasteTarget(Word.Range range, out Word.OMath equation) =>
        CheckInsertionTarget(range, LatexOrigin.Clipboard, false, out equation);

    internal static string CheckEditorTarget(Word.Range range, out Word.OMath equation) =>
        CheckInsertionTarget(range, LatexOrigin.Editor, true, out equation);

    private static string CheckInsertionTarget(Word.Range range, LatexOrigin origin, bool opening, out Word.OMath equation)
    {
        equation = null;
        var refusal = CheckSelectionStory(range, out var tracking) ?? OriginalViewRefusal(range, tracking);
        if (refusal is not null) return refusal;
        if (range.Start != range.End)
        {
            if (origin is LatexOrigin.Editor or LatexOrigin.Clipboard)
            {
                var paragraph = range.Paragraphs[1].Range;
                var pastingOverParagraph = origin == LatexOrigin.Clipboard
                    && range.Start == paragraph.Start && range.End == paragraph.End;
                // A partial selection can omit its containing equation from Range.OMaths.
                foreach (Word.OMath candidate in paragraph.OMaths)
                {
                    var whole = candidate.Range;
                    if (opening ? whole.Start <= range.Start && range.End <= whole.End
                        : whole.Start == range.Start && (whole.End == range.End
                            || pastingOverParagraph && whole.End == paragraph.End - 1))
                    {
                        equation = candidate;
                        return null;
                    }
                }
            }
            return SelectionRefusal(range);
        }
        if (opening && range.OMaths.Count == 1)
        {
            equation = range.OMaths[1];
            return null;
        }
        if (!IsBlockedCaret(range)) return null;
        DebugLog.Write(() => "Refused: caret inside equation, field or end-of-row mark");
        return origin == LatexOrigin.Editor ? UiStrings.Current.EditorInsideEquationOrField : UiStrings.Current.PasteInsideEquationOrField;
    }

    internal static string EquationReplacementRefusal(Word.OMath equation, LatexOrigin origin)
    {
        var range = equation.Range;
        var strings = UiStrings.Current;
        var paste = origin == LatexOrigin.Clipboard;
        var m = OpenXmlNamespaces.Math;
        string refusal = null;
        if (equation.Type == Word.WdOMathType.wdOMathDisplay
            && XElement.Parse(range.Paragraphs[1].Range.WordOpenXML).Descendants(m + "oMathPara")
                .Any(paragraph => paragraph.Elements(m + "oMath").Skip(1).Any()))
            refusal = paste ? strings.PasteMultipleEquations : strings.EditorMultipleEquations;
        else if (range.Revisions.Count != 0)
            refusal = paste ? strings.PasteTrackedEquation : strings.EditorTrackedEquation;
        else if (WouldCutComment(range))
            refusal = paste ? strings.PasteCommentedEquation : strings.EditorCommentedEquation;
        if (refusal is not null) DebugLog.Write(() => $"Refused: {refusal}");
        return refusal;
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

    // A non-empty selection to convert or replace: plain text, with no tracked revisions the add-in cannot keep.
    internal static string SelectionRefusal(Word.Range range)
    {
        if (!IsPlainText(range))
        {
            DebugLog.Write(() => "Refused: selection is not plain text");
            return UiStrings.Current.SelectionNotPlainText;
        }
        return RevisionRefusal(range);
    }

    // A caret inside an equation or a field, or at a table's end-of-row mark, cannot take new content. A collapsed
    // Range.Fields is empty inside a field result, so the fields are taken from the paragraph.
    private static bool IsBlockedCaret(Word.Range range)
    {
        var caret = range.Start;
        if ((bool)range.Information[Word.WdInformation.wdWithInTable] && CellAt(range, caret) is null)
            return true;
        var paragraph = range.Paragraphs[1].Range;
        foreach (Word.OMath math in paragraph.OMaths)
            if (math.Range.Start < caret && caret < math.Range.End) return true;
        foreach (Word.Field field in paragraph.Fields)
            if (field.Code.Start - 1 < caret && caret < field.Result.End + 1) return true;
        return false;
    }

    // Tracked revisions in the LaTeX: kept only while Track Changes is on, and only insertions and deletions.
    internal static string RevisionRefusal(Word.Range range)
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
        var refusal = any && !range.Document.TrackRevisions ? UiStrings.Current.RevisionsWithTrackingOff
            : unsupported ? UiStrings.Current.RevisionsNotSupported : null;
        if (refusal is not null) DebugLog.Write(() => $"Refused: {refusal}");
        return refusal;
    }

    internal static void TrimEndOfCellMark(Word.Range range)
    {
        if (range.Start == range.End) return;
        var cell = CellAt(range, range.End - 1);
        if (cell is not null && range.End == cell.End && range.Start >= cell.Start)
            range.End = cell.End - 1;
    }

    internal static void TrimSectionBreak(Word.Range range)
    {
        var end = range.End;
        if (range.Start == end || range.StoryType != Word.WdStoryType.wdMainTextStory) return;
        var last = TrackedText.Slice(range, end - 1, end);
        // A manual page break is also U+000C, but its paragraph ends in a separate mark.
        if (last.Text == "\f" && last.Paragraphs[1].Range.End == end)
            range.End = end - 1;
    }

    private static bool IsInsideOneCell(Word.Range range)
    {
        var first = CellAt(range, range.Start);
        if (first is null || range.Start < first.Start || range.End > first.End - 1
            || range.Text?.IndexOf('\a') >= 0) return false;
        // Probe the last included position, not the next cell at an exclusive end.
        // Matching endpoints plus no cell marks also excludes nested table structure.
        var last = CellAt(range, range.End - 1);
        return last is not null && first.Start == last.Start && first.End == last.End;
    }

    internal static bool OnlyWhiteSpaceOutside(Word.Range selection, int start, int end)
    {
        var selectedStart = selection.Start;
        var selectedEnd = selection.End;
        if (start == selectedStart && end == selectedEnd) return true;
        if (start < selectedStart && !IsPlain(start, selectedStart)) return false;
        if (selectedEnd < end && !IsPlain(selectedEnd, end)) return false;

        var storyType = selection.StoryType;
        var document = selection.Document;
        foreach (var name in StoryBookmarkNames(selection))
        {
            if (name == "_GoBack") continue;
            object index = name;
            var bookmark = document.Bookmarks.get_Item(ref index).Range;
            if (bookmark.StoryType == storyType && BlocksExtension(bookmark)) return false;
        }
        // Range.Comments throws in footnotes. Check the story of each comment's scope instead.
        foreach (Word.Comment comment in document.Comments)
        {
            var scope = comment.Scope;
            if (scope.StoryType == storyType && BlocksExtension(scope)) return false;
        }
        foreach (Word.ContentControl control in TrackedText.FinalParagraphs(selection).ContentControls)
            if (BlocksExtension(control.Range)) return false;
        return true;

        bool IsPlain(int from, int to)
        {
            // Reading the whole part at once would skip hidden characters.
            for (var p = from; p < to; p++)
            {
                var text = TrackedText.Slice(selection, p, p + 1).Text;
                if (string.IsNullOrEmpty(text) || !string.IsNullOrWhiteSpace(text)) return false;
            }
            foreach (Word.Revision revision in TrackedText.Slice(selection, from, to).Revisions)
            {
                var range = revision.Range;
                if (range.Start < to && range.End > from) return false;
            }
            return true;
        }

        bool BlocksExtension(Word.Range item)
        {
            var from = item.Start;
            var to = item.End;
            if (!InExtendedRange(from) && !InExtendedRange(to)) return false;
            // A point at either edge can survive replacing just the selection.
            if (from == to && (from == selectedStart || from == selectedEnd)) return true;
            return from < selectedStart || to > selectedEnd;
        }

        bool InExtendedRange(int position) => start <= position && position <= end;
    }

    // The whole story's XML includes hidden bookmarks and those crossing a paragraph boundary.
    private static IEnumerable<string> StoryBookmarkNames(Word.Range selection)
    {
        var story = selection.Duplicate;
        story.WholeStory();
        var w = OpenXmlNamespaces.WordprocessingML;
        return XElement.Parse(story.WordOpenXML).Descendants(w + "bookmarkStart")
            .Attributes(w + "name").Select(attribute => attribute.Value).Distinct();
    }

    internal static bool CoversWholeParagraphs(Word.Range range)
    {
        var paragraphs = TrackedText.FinalParagraphs(range);
        var end = paragraphs.End - 1;
        return string.IsNullOrWhiteSpace(TrackedText.FinalText(TrackedText.Slice(range, paragraphs.Start, range.Start)))
            && string.IsNullOrWhiteSpace(TrackedText.FinalText(TrackedText.Slice(range, Math.Min(range.End, end), end)));
    }
}
