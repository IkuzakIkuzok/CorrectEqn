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

    internal static int SkipTrivia(string source, int start, int limit)
    {
        while (start < limit)
        {
            if (char.IsWhiteSpace(source[start])) start++;
            else if (source[start] == '%') start = CommentEnd(source, start, limit);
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

    internal static bool EndsTagMath(string token) => token is "$" or "}" or "";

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
