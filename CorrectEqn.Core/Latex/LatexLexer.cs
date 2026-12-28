using CorrectEqn.Core.Parsing;
using System.Collections.Generic;

namespace CorrectEqn.Core.Latex;

internal static class LatexLexer
{
    internal static bool IsLetter(char value) => value is >= 'a' and <= 'z' or >= 'A' and <= 'Z';

    internal static int ControlSequenceEnd(string source, int start, int limit)
    {
        var end = start + 1;
        if (end < limit && IsLetter(source[end]))
            while (end < limit && IsLetter(source[end])) end++;
        else if (end < limit) end++;
        return end;
    }

    internal static int CommentEnd(string source, int start, int limit)
    {
        while (start < limit && source[start] != '\n') start++;
        return start;
    }

    // Only commands written in this source can introduce text. Scan from the
    // beginning so callers can test positions even inside multiline arguments.
    internal static HashSet<int> CommentStarts(string source, LatexMacros? macros = null, bool endAtCr = false)
    {
        var comments = new HashSet<int>();
        if (source.IndexOf('%') < 0) return comments;
        if (endAtCr) source = source.Replace('\r', '\n');

        var depth = 0;
        var tagMath = new Stack<(int MathDepth, int TextDepth)>();
        var opening = -1;
        var tag = false;
        for (var i = 0; i < source.Length;)
        {
            var start = i++;
            var c = source[start];
            if (c == '%')
            {
                comments.Add(start);
                i = CommentEnd(source, start, source.Length);
                continue;
            }
            if (c == '\\')
            {
                i = ControlSequenceEnd(source, start, source.Length);
                var command = source.Substring(start, i - start);
                tag = command == LatexParser.TagCommand;
                if (!tag && !LatexParser.HasTextArgument(command)) continue;
                if (macros?.Defines(command) == true) continue;
                // Visit the intervening trivia too, to record its comments.
                opening = tag ? TagArgumentStart(source, i, source.Length, out _) : SkipTrivia(source, i, source.Length);
                continue;
            }

            int textDepth;
            if (start == opening && c == '{') textDepth = tag ? 1 : 0;
            else if (tagMath.Count > 0 && depth == tagMath.Peek().MathDepth && EndsTagMath(c))
            {
                textDepth = tagMath.Pop().TextDepth;
                if (c != '$') continue;
            }
            else
            {
                if (c == '{') depth++;
                if (c == '}') depth--;
                continue;
            }

            // A math part suspends the tag's text scan until its matching dollar.
            i = textDepth == 0 ? RawGroupEnd(source, i, source.Length) : TagTextEnd(source, i, source.Length, ref textDepth);
            if (i == source.Length) break;
            if (source[i] == '$') tagMath.Push((depth, textDepth));
            i++;
        }
        return comments;
    }

    internal static bool InComment(string source, int position)
    {
        var comments = CommentStarts(source);
        if (comments.Count == 0) return false;
        for (var i = position - 1; i >= 0 && source[i] != '\n'; i--)
            if (comments.Contains(i)) return true;
        return false;
    }

    // Without a set every % starts a comment: the parser and macro bodies skip trivia only outside text arguments.
    // With one, only the starts that CommentStarts found do.
    internal static bool StartsComment(char c, int position, HashSet<int>? comments = null) =>
        c == '%' && (comments is null || comments.Contains(position));

    internal static int SkipTrivia(string source, int start, int limit, HashSet<int>? comments = null)
    {
        while (start < limit)
        {
            if (char.IsWhiteSpace(source[start])) start++;
            else if (StartsComment(source[start], start, comments)) start = CommentEnd(source, start, limit);
            else break;
        }
        return start;
    }

    internal static int TagArgumentStart(string source, int start, int limit, out bool star)
    {
        start = SkipTrivia(source, start, limit);
        star = start < limit && source[start] == '*';
        return star ? SkipTrivia(source, start + 1, limit) : start;
    }

    internal static int RawGroupEnd(string source, int start, int limit)
    {
        var depth = 1;
        return TextEnd(source, start, limit, ref depth, false);
    }

    // Resume with the same brace depth after each math part, even inside nested braces.
    internal static int TagTextEnd(string source, int start, int limit, ref int depth) =>
        TextEnd(source, start, limit, ref depth, true);

    internal static bool EndsTagMath(string token) => token.Length == 0 || (token.Length == 1 && EndsTagMath(token[0]));

    private static bool EndsTagMath(char c) => c is '$' or '}';

    // Return the position of the delimiter, or limit if the group is unclosed.
    private static int TextEnd(string source, int start, int limit, ref int depth, bool tag)
    {
        for (var i = start; i < limit; i++)
        {
            var c = source[i];
            if (c == '\\' && i + 1 < limit)
            {
                i++;
                continue;
            }
            if (tag && c == '$') return i;
            if (c == '{') depth++;
            if (c == '}' && --depth == 0) return i;
        }
        return limit;
    }
}
