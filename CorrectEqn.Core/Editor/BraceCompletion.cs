using System;

namespace CorrectEqn.Core.Editor;

public sealed class BraceEdit
{
    internal BraceEdit(int replaceStart, int replaceLength, string replacement, int selectionStart, int selectionLength)
    {
        this.ReplaceStart = replaceStart;
        this.ReplaceLength = replaceLength;
        this.Replacement = replacement;
        this.SelectionStart = selectionStart;
        this.SelectionLength = selectionLength;
    }

    public int ReplaceStart { get; }
    public int ReplaceLength { get; }
    public string Replacement { get; }
    public int SelectionStart { get; }
    public int SelectionLength { get; }
}

public static class BraceCompletion
{
    public static BraceEdit? Apply(string text, int selectionStart, int selectionLength, char key)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (selectionStart < 0 || selectionStart > text.Length)
            throw new ArgumentOutOfRangeException(nameof(selectionStart));
        if (selectionLength < 0 || selectionLength > text.Length - selectionStart)
            throw new ArgumentOutOfRangeException(nameof(selectionLength));

        var closing = key switch
        {
            '{' => "}",
            '(' when selectionLength > 0 => ")",
            '[' when selectionLength > 0 => "]",
            _ => null
        };
        if (closing != null && !IsEscaped(text, selectionStart))
        {
            var replacement = key + text.Substring(selectionStart, selectionLength) + closing;
            return new BraceEdit(selectionStart, selectionLength, replacement, selectionStart + 1, selectionLength);
        }
        if (selectionLength != 0) return null;
        var hasClosingBrace = selectionStart < text.Length && text[selectionStart] == '}';
        if (key == '}' && !IsEscaped(text, selectionStart))
        {
            var completion = CompleteEnvironment(text, selectionStart, hasClosingBrace);
            if (completion != null) return completion;
            if (hasClosingBrace) return new BraceEdit(selectionStart, 0, "", selectionStart + 1, 0);
        }
        if (!hasClosingBrace) return null;
        if (key == '\b' && selectionStart > 0 && text[selectionStart - 1] == '{' && !IsEscaped(text, selectionStart - 1))
            return new BraceEdit(selectionStart - 1, 2, "", selectionStart - 1, 0);
        return null;
    }

    private static BraceEdit? CompleteEnvironment(string text, int caret, bool hasClosingBrace)
    {
        const string prefix = @"\begin{";
        var lettersEnd = caret > 0 && text[caret - 1] == '*' ? caret - 1 : caret;
        var start = lettersEnd;
        while (start > 0 && text[start - 1] is >= 'A' and <= 'Z' or >= 'a' and <= 'z') start--;
        var opening = start - prefix.Length;
        if (start == lettersEnd || opening < 0 || string.CompareOrdinal(text, opening, prefix, 0, prefix.Length) != 0 ||
            IsEscaped(text, opening)) return null;

        var name = text.Substring(start, caret - start);
        var begin = prefix + name + "}";
        var end = @"\end{" + name + "}";
        var closed = hasClosingBrace ? text : text.Insert(caret, "}");
        if (!NeedsEnd(closed, opening, begin, end)) return null;
        return new BraceEdit(caret, hasClosingBrace ? 1 : 0, "}" + end, caret + 1, 0);
    }

    private static bool NeedsEnd(string text, int opening, string begin, string end)
    {
        var balance = 0;
        var inComment = false;
        for (var i = 0; i < text.Length; i++)
        {
            if (text[i] == '\n') inComment = false;
            if (inComment)
            {
                if (i == opening) return false;
                continue;
            }
            if (text[i] == '%') inComment = true;
            if (text[i] != '\\') continue;
            if (string.CompareOrdinal(text, i, begin, 0, begin.Length) == 0) balance++;
            if (string.CompareOrdinal(text, i, end, 0, end.Length) == 0) balance--;
            // The second character of \\ or \% cannot start a command or comment.
            if (i + 1 < text.Length && text[i + 1] is '\\' or '%') i++;
        }
        return balance > 0;
    }

    private static bool IsEscaped(string text, int position)
    {
        var escaped = false;
        while (position > 0 && text[--position] == '\\') escaped = !escaped;
        return escaped;
    }
}
