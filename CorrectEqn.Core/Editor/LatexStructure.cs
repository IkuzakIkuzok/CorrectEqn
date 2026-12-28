using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;

namespace CorrectEqn.Core.Editor;

// Each item owns its fixed syntax (including raw arguments) and an ordered list of editable sequences.
internal sealed class StructureItem(int start, int end, string syntax)
{
    internal int Start { get; } = start;
    internal int End { get; } = end;
    internal string Syntax { get; } = syntax;
    internal List<StructureSequence> Children { get; } = [];
    internal bool Unmatchable { get; set; }

    internal bool Matches(StructureItem other)
    {
        if (this.Unmatchable || other.Unmatchable || this.Syntax != other.Syntax || this.Children.Count != other.Children.Count)
            return false;
        for (var i = 0; i < this.Children.Count; i++)
        {
            var left = this.Children[i];
            var right = other.Children[i];
            if (left.Unbraced != right.Unbraced && !(left.SingleToken && right.SingleToken)) return false;
            if (left.Items.Count != right.Items.Count || !left.MatchesAt(0, right)) return false;
        }
        return true;
    }
}

internal sealed class StructureSequence
{
    internal List<StructureItem> Items { get; } = [];
    internal bool Unbraced { get; set; }
    internal bool SingleToken { get; set; }

    internal bool MatchesAt(int index, StructureSequence pattern)
    {
        for (var i = 0; i < pattern.Items.Count; i++)
            if (!this.Items[index + i].Matches(pattern.Items[i])) return false;
        return true;
    }

    internal IEnumerable<StructureSequence> Descendants()
    {
        yield return this;
        foreach (var item in this.Items)
            foreach (var child in item.Children)
                foreach (var nested in child.Descendants()) yield return nested;
    }
}

internal sealed class LatexStructure(StructureSequence body, MathMode mode, LatexMacros macros)
{
    private StructureSequence Body { get; } = body;
    private MathMode Mode { get; } = mode;

    internal IReadOnlyList<TextSpan> Matches(string text, StructureSequence pattern)
    {
        var comments = LatexLexer.CommentStarts(text, macros);
        var candidates = new List<TextSpan>();
        foreach (var sequence in this.Body.Descendants())
        {
            var items = sequence.Items;
            for (var i = 0; i <= items.Count - pattern.Items.Count; i++)
            {
                if (!sequence.MatchesAt(i, pattern)) continue;
                var start = items[i].Start;
                var end = items[i + pattern.Items.Count - 1].End;
                if (!HasComment(comments, start, end)) candidates.Add(new TextSpan(start, end - start));
            }
        }

        var matches = new List<TextSpan>();
        var next = 0;
        foreach (var span in candidates.OrderBy(s => s.Start).ThenByDescending(s => s.Length))
        {
            if (span.Start < next) continue;
            matches.Add(span);
            next = span.Start + span.Length;
        }
        return matches.AsReadOnly();
    }

    private static bool HasComment(HashSet<int> comments, int start, int end)
    {
        if (comments.Count == 0) return false;
        for (var i = start; i < end; i++)
            if (comments.Contains(i)) return true;
        return false;
    }

    internal LatexReplaceResult Replace(string text, IReadOnlyList<TextSpan> matches, string replacement, LatexFindOptions options)
    {
        var current = this;
        var originalLength = text.Length;
        var first = 0;
        var last = 0;
        var count = 0;
        foreach (var span in matches)
        {
            var start = span.Start + (text.Length - originalLength);
            var end = start + span.Length;
            var insert = current.Correct(text, start, end, replacement);
            var candidate = text.Remove(start, span.Length).Insert(start, insert);
            var next = StructureReader.ReadText(candidate, options, out _);
            if (next is null || next.Mode != this.Mode ||
                !new EditCheck(start, end, insert).Preserves(current.Body, next.Body)) continue;

            if (count == 0) first = span.Start;
            last = span.Start + span.Length;
            count++;
            text = candidate;
            current = next;
        }
        var edit = new TextSpan(first, last - first);
        return new LatexReplaceResult(edit, text.Substring(first, edit.Length + (text.Length - originalLength)), count, matches.Count - count);
    }

    private string Correct(string text, int start, int end, string insert)
    {
        if (this.Body.Descendants().Any(s => s.Unbraced && s.SingleToken && s.Items.Count == 1
            && s.Items[0].Start == start && s.Items[0].End == end))
        {
            var trimmed = insert.Trim();
            if (!IsToken(trimmed) && !IsGroup(trimmed)) insert = "{" + insert + "}";
        }
        var right = end < text.Length && LatexLexer.IsLetter(text[end]);
        if ((insert.Length == 0 ? right : LatexLexer.IsLetter(insert[0])) && EndsInControlWord(text, start)) insert = " " + insert;
        if (right && EndsInControlWord(insert, insert.Length)) insert += " ";
        return insert;
    }

    internal static bool IsToken(string value)
    {
        if (value.Length == 0) return false;
        if (value[0] == '\\') return value.Length > 1 && LatexLexer.ControlSequenceEnd(value, 0, value.Length) == value.Length;
        return char.IsSurrogatePair(value, 0) ? value.Length == 2
            : value.Length == 1 && value[0] is not ('{' or '}') && !LatexLexer.StartsComment(value[0], 0) && !char.IsWhiteSpace(value[0]);
    }

    private bool IsGroup(string value)
    {
        if (value.Length < 2 || value[0] != '{') return false;
        var comments = LatexLexer.CommentStarts(value, macros);
        var depth = 1;
        for (var i = 1; i < value.Length; i++)
        {
            switch (value[i])
            {
                case '\\': i = LatexLexer.ControlSequenceEnd(value, i, value.Length) - 1; break;
                case '%' when comments.Contains(i): i = LatexLexer.CommentEnd(value, i, value.Length); break;
                case '{': depth++; break;
                case '}': if (--depth == 0) return i == value.Length - 1; break;
            }
        }
        return false;
    }

    private static bool EndsInControlWord(string text, int end)
    {
        var i = end;
        while (i > 0 && LatexLexer.IsLetter(text[i - 1])) i--;
        if (i == end) return false;
        var letters = i;
        while (i > 0 && text[i - 1] == '\\') i--;
        return (letters - i) % 2 == 1;
    }

    // Walk corresponding sequences together. Only the sequence containing the match may
    // gain or lose items. Check the shifted extents even for otherwise identical siblings.
    private sealed class EditCheck(int start, int end, string insert)
    {
        private readonly int newEnd = start + insert.Length;
        private readonly int contentEnd = start + insert.TrimEnd().Length;

        internal bool Preserves(StructureSequence before, StructureSequence after)
        {
            var left = before.Items;
            var right = after.Items;
            var j = 0;
            for (var i = 0; i < left.Count; i++)
            {
                var item = left[i];
                if (item.Start >= start && item.End <= end)
                {
                    while (j < right.Count && right[j].Start >= start && right[j].End <= this.newEnd) j++;
                    continue;
                }
                if (j == right.Count) return false;
                var other = right[j++];
                if (item.Syntax != other.Syntax || item.Unmatchable != other.Unmatchable ||
                    item.Children.Count != other.Children.Count) return false;
                if (item.Start < start && item.End > start && item.End < end) return false;
                if (item.Start < end && item.Start >= start) return false;
                if (Shift(item.Start) != other.Start) return false;
                // A space following the last unbraced argument separates a control word
                // from the next item and is outside the command's new extent.
                if (Shift(item.End) != other.End && !(item.End == end && other.End == this.contentEnd)) return false;
                for (var k = 0; k < item.Children.Count; k++)
                    if (!Preserves(item.Children[k], other.Children[k])) return false;
            }
            return j == right.Count;
        }

        private int Shift(int position) => position <= start ? position : position + (this.newEnd - end);
    }
}
