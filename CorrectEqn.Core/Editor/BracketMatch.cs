using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;

namespace CorrectEqn.Core.Editor;

public sealed class BracketPair
{
    internal BracketPair(int openStart, int openLength, int closeStart, int closeLength)
    {
        this.OpenStart = openStart;
        this.OpenLength = openLength;
        this.CloseStart = closeStart;
        this.CloseLength = closeLength;
    }

    public int OpenStart { get; }
    public int OpenLength { get; }
    public int CloseStart { get; }
    public int CloseLength { get; }
}

public static class BracketMatch
{
    private enum Kind { Brace, Parenthesis, Square, LeftRight }

    private readonly struct Element(int start, int end, Kind kind, bool opening)
    {
        internal int Start { get; } = start;
        internal int End { get; } = end;
        internal Kind Kind { get; } = kind;
        internal bool Opening { get; } = opening;
    }

    public static BracketPair? Find(string text, int caret)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (caret < 0 || caret > text.Length) throw new ArgumentOutOfRangeException(nameof(caret));

        var elements = Scan(text);
        // The elements are disjoint and in text order, so the one ending at a shared boundary wins.
        var index = elements.FindIndex(element => element.Start <= caret && caret <= element.End);
        if (index < 0) return null;
        var partner = FindPartner(elements, index);
        if (partner < 0) return null;

        var open = elements[Math.Min(index, partner)];
        var close = elements[Math.Max(index, partner)];
        return new BracketPair(open.Start, open.End - open.Start, close.Start, close.End - close.Start);
    }

    private static List<Element> Scan(string text)
    {
        var elements = new List<Element>();
        var comments = LatexLexer.CommentStarts(text);
        var i = 0;
        while (i < text.Length)
        {
            if (comments.Contains(i))
            {
                i = LatexLexer.CommentEnd(text, i, text.Length);
                continue;
            }
            if (text[i] == '\\')
            {
                var start = i;
                i = LatexLexer.ControlSequenceEnd(text, start, text.Length);
                var name = text.Substring(start + 1, i - start - 1);
                if (name is "left" or "right" or "middle")
                {
                    var end = DelimiterEnd(text, i, comments);
                    if (end < 0) continue;
                    if (name != "middle") elements.Add(new Element(start, end, Kind.LeftRight, name == "left"));
                    i = end;
                }
                continue;
            }
            switch (text[i])
            {
                case '{': elements.Add(new Element(i, i + 1, Kind.Brace, true)); break;
                case '}': elements.Add(new Element(i, i + 1, Kind.Brace, false)); break;
                case '(': elements.Add(new Element(i, i + 1, Kind.Parenthesis, true)); break;
                case ')': elements.Add(new Element(i, i + 1, Kind.Parenthesis, false)); break;
                case '[': elements.Add(new Element(i, i + 1, Kind.Square, true)); break;
                case ']': elements.Add(new Element(i, i + 1, Kind.Square, false)); break;
            }
            i++;
        }
        return elements;
    }

    // As in LatexParser.ReadDelimiter, but leave an invalid delimiter for the scanner.
    private static int DelimiterEnd(string text, int start, HashSet<int> comments)
    {
        var at = LatexLexer.SkipTrivia(text, start, text.Length, comments);
        if (at == text.Length) return -1;
        if (text[at] == '.' || LatexSymbols.SimpleDelimiters.Contains(text[at])) return at + 1;
        if (text[at] != '\\') return -1;
        var end = LatexLexer.ControlSequenceEnd(text, at, text.Length);
        return LatexSymbols.Delimiters.Contains(text.Substring(at + 1, end - at - 1)) ? end : -1;
    }

    private static int FindPartner(List<Element> elements, int index)
    {
        var target = elements[index];
        var step = target.Opening ? 1 : -1;
        var depth = 1;
        var groupDepth = 0;
        for (var i = index + step; i >= 0 && i < elements.Count; i += step)
        {
            var other = elements[i];
            var change = other.Opening == target.Opening ? 1 : -1;
            // Non-braces skip nested groups and stop at the edge of the current group.
            if (target.Kind != Kind.Brace && other.Kind == Kind.Brace)
            {
                groupDepth += change;
                if (groupDepth < 0) return -1;
            }
            else if (groupDepth == 0 && other.Kind == target.Kind)
            {
                depth += change;
                if (depth == 0) return i;
            }
        }
        return -1;
    }
}
