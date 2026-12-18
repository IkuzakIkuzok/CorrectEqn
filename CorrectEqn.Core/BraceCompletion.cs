using System;

namespace CorrectEqn.Core;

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

        if (key == '{' && !IsEscaped(text, selectionStart))
        {
            var replacement = "{" + text.Substring(selectionStart, selectionLength) + "}";
            return new BraceEdit(selectionStart, selectionLength, replacement, selectionStart + 1, selectionLength);
        }
        if (selectionLength != 0 || selectionStart == text.Length || text[selectionStart] != '}') return null;
        if (key == '}' && !IsEscaped(text, selectionStart))
            return new BraceEdit(selectionStart, 0, "", selectionStart + 1, 0);
        if (key == '\b' && selectionStart > 0 && text[selectionStart - 1] == '{' && !IsEscaped(text, selectionStart - 1))
            return new BraceEdit(selectionStart - 1, 2, "", selectionStart - 1, 0);
        return null;
    }

    private static bool IsEscaped(string text, int position)
    {
        var escaped = false;
        while (position > 0 && text[--position] == '\\') escaped = !escaped;
        return escaped;
    }
}
