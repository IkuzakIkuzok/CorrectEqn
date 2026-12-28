using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;

namespace CorrectEqn.Core.Editor;

public enum HighlightKind { Command, Environment, Syntax, Comment }

public sealed class HighlightSpan
{
    internal HighlightSpan(int start, int length, HighlightKind kind)
    {
        this.Start = start;
        this.Length = length;
        this.Kind = kind;
    }

    public int Start { get; }
    public int Length { get; }
    public HighlightKind Kind { get; }
}

public static class LatexHighlight
{
    public static IReadOnlyList<HighlightSpan> Scan(string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        var comments = LatexLexer.CommentStarts(text, endAtCr: true);
        var spans = new List<HighlightSpan>();
        var i = 0;
        while (i < text.Length)
        {
            var start = i;
            switch (text[i++])
            {
                case '%' when comments.Contains(start):
                    while (i < text.Length && text[i] is not ('\r' or '\n')) i++;
                    spans.Add(new HighlightSpan(start, i - start, HighlightKind.Comment));
                    break;
                case '\\':
                    if (i < text.Length && LatexLexer.IsLetter(text[i]))
                    {
                        while (i < text.Length && LatexLexer.IsLetter(text[i])) i++;
                    }
                    else if (i < text.Length && text[i] is not ('\r' or '\n'))
                    {
                        i += char.IsSurrogatePair(text, i) ? 2 : 1;
                    }
                    spans.Add(new HighlightSpan(start, i - start, HighlightKind.Command));
                    if (IsCommand(text, start, i, @"\begin") || IsCommand(text, start, i, @"\end"))
                    {
                        while (i < text.Length && text[i] is ' ' or '\t') i++;
                        if (i == text.Length || text[i] != '{') break;
                        var name = ++i;
                        while (i < text.Length && (LatexLexer.IsLetter(text[i]) || text[i] == '*')) i++;
                        if (i > name) spans.Add(new HighlightSpan(name, i - name, HighlightKind.Environment));
                    }
                    break;
                case '&' or '^' or '_' or '$':
                    spans.Add(new HighlightSpan(start, 1, HighlightKind.Syntax));
                    break;
            }
        }
        return spans;
    }

    private static bool IsCommand(string text, int start, int end, string command) =>
        end - start == command.Length && string.CompareOrdinal(text, start, command, 0, command.Length) == 0;
}
