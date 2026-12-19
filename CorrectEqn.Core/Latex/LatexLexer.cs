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
}
