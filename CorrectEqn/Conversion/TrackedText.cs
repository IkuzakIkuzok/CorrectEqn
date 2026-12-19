using CorrectEqn.Diagnostics;
using System;
using System.Collections.Generic;
using System.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Conversion;

internal static class TrackedText
{
    internal static bool IsOriginalView(Word.Range range) =>
        range.Application.ActiveWindow.View.RevisionsFilter.View == Word.WdRevisionsView.wdRevisionsViewOriginal;

    internal static bool LeftOut(Word.Revision revision) =>
        revision.Type is Word.WdRevisionType.wdRevisionDelete or Word.WdRevisionType.wdRevisionMovedFrom;

    internal static Word.Range Slice(Word.Range story, int start, int end)
    {
        var part = story.Duplicate;
        part.SetRange(start, end);
        return part;
    }

    internal static IEnumerable<Word.Range> FinalPieces(Word.Range range)
    {
        var position = range.Start;
        var end = range.End;
        var omitted = new List<(int Start, int End)>();
        foreach (Word.Revision revision in range.Revisions)
        {
            if (!LeftOut(revision)) continue;
            var part = revision.Range;
            omitted.Add((Math.Max(position, part.Start), Math.Min(end, part.End)));
        }
        foreach (var (start, stop) in omitted.OrderBy(item => item.Start))
        {
            if (position < start) yield return Slice(range, position, start);
            position = Math.Max(position, stop);
        }
        if (position < end) yield return Slice(range, position, end);
    }

    internal static string PieceText(Word.Range piece)
    {
        var value = piece.Text ?? "";
        DebugLog.Write(() => $"Piece: {piece.Start}-{piece.End} {DebugLog.OneLine(value)}");
        return value;
    }

    internal static string FinalText(Word.Range range) => string.Concat(FinalPieces(range).Select(PieceText));

    // In All Markup Word still breaks paragraphs at deleted marks. In other views it may already
    // have joined them. Only cross a boundary when its mark belongs to an omitted revision.
    internal static Word.Range FinalParagraphs(Word.Range range)
    {
        var first = range.Paragraphs[1];
        var last = range.Paragraphs[range.Paragraphs.Count];
        while (first.Range.Start > 0 && OmittedMark(first.Range.Start))
        {
            var previous = first.Previous();
            if (previous is null || previous.Range.Start >= first.Range.Start) break;
            first = previous;
        }
        while (OmittedMark(last.Range.End))
        {
            var next = last.Next();
            if (next is null || next.Range.End <= last.Range.End) break;
            last = next;
        }
        return Slice(range, first.Range.Start, last.Range.End);

        bool OmittedMark(int end) => !FinalPieces(Slice(range, end - 1, end)).Any();
    }
}
