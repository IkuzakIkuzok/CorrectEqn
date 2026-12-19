using System;
using System.Text;
using System.Text.RegularExpressions;

namespace CorrectEqn.Core.Editor;

public static class EditorIndent
{
    internal const string Unit = "  ";
    internal const string NewLine = "\r\n";
    private static readonly Regex BeginWithArguments = new(
        @"\\begin\{([A-Za-z]+\*?)\}(?:\{[^{}]*\}|\[[^\[\]]*\])*\z");

    public static BraceEdit? Tab(string text, int selectionStart, int selectionLength)
    {
        ValidateSelection(text, selectionStart, selectionLength);
        return selectionLength == 0
            ? new BraceEdit(selectionStart, 0, Unit, selectionStart + Unit.Length, 0)
            : IndentLines(text, selectionStart, selectionLength, unindent: false);
    }

    public static BraceEdit? ShiftTab(string text, int selectionStart, int selectionLength)
    {
        ValidateSelection(text, selectionStart, selectionLength);
        if (selectionLength != 0) return IndentLines(text, selectionStart, selectionLength, unindent: true);

        var start = LineStart(text, selectionStart);
        var removed = UnindentLength(text, start);
        return removed == 0 ? null : new BraceEdit(start, removed, "", Math.Max(start, selectionStart - removed), 0);
    }

    public static BraceEdit? Enter(string text, int selectionStart, int selectionLength)
    {
        ValidateSelection(text, selectionStart, selectionLength);
        var start = LineStart(text, selectionStart);
        var end = start;
        while (end < selectionStart && text[end] is ' ' or '\t') end++;
        var lineBreak = NewLine + text.Substring(start, end - start);
        if (BetweenEnvironmentTags(text, start, selectionStart, selectionStart + selectionLength))
        {
            return new BraceEdit(selectionStart, selectionLength, lineBreak + Unit + lineBreak,
                selectionStart + lineBreak.Length + Unit.Length, 0);
        }
        return new BraceEdit(selectionStart, selectionLength, lineBreak, selectionStart + lineBreak.Length, 0);
    }

    private static void ValidateSelection(string text, int selectionStart, int selectionLength)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (selectionStart < 0 || selectionStart > text.Length)
            throw new ArgumentOutOfRangeException(nameof(selectionStart));
        if (selectionLength < 0 || selectionLength > text.Length - selectionStart)
            throw new ArgumentOutOfRangeException(nameof(selectionLength));
    }

    private static int LineStart(string text, int position) =>
        position == 0 ? 0 : text.LastIndexOf('\n', position - 1) + 1;

    private static int UnindentLength(string text, int start)
    {
        if (start < text.Length && text[start] == '\t') return 1;
        var count = 0;
        while (count < Unit.Length && start + count < text.Length && text[start + count] == ' ') count++;
        return count;
    }

    private static BraceEdit? IndentLines(string text, int selectionStart, int selectionLength, bool unindent)
    {
        var first = LineStart(text, selectionStart);
        var replacement = new StringBuilder();
        var start = first;
        while (true)
        {
            var newline = text.IndexOf('\n', start);
            var end = newline < 0 ? text.Length : newline;
            if (newline > start && text[newline - 1] == '\r') end--;

            if (!unindent && start < end) replacement.Append(Unit);
            var removed = unindent ? UnindentLength(text, start) : 0;
            replacement.Append(text, start + removed, end - start - removed);

            // A selection ending at the next line's start excludes that line and the break before it.
            if (newline < 0 || newline + 1 >= selectionStart + selectionLength)
            {
                if (replacement.Length == end - first) return null;
                return new BraceEdit(first, end - first, replacement.ToString(), first, replacement.Length);
            }
            start = newline + 1;
            replacement.Append(text, end, start - end);
        }
    }

    private static bool BetweenEnvironmentTags(string text, int lineStart, int selectionStart, int selectionEnd)
    {
        const string endPrefix = @"\end{";
        if (string.CompareOrdinal(text, selectionEnd, endPrefix, 0, endPrefix.Length) != 0) return false;
        var before = text.Substring(lineStart, selectionStart - lineStart);
        var begin = BeginWithArguments.Match(before);
        if (!begin.Success || IsEscaped(before, begin.Index)) return false;
        for (var i = 0; i < begin.Index; i++)
        {
            if (before[i] == '%' && !IsEscaped(before, i)) return false;
        }
        var name = begin.Groups[1].Value + "}";
        return string.CompareOrdinal(text, selectionEnd + endPrefix.Length, name, 0, name.Length) == 0;
    }

    private static bool IsEscaped(string text, int position)
    {
        var escaped = false;
        while (position > 0 && text[--position] == '\\') escaped = !escaped;
        return escaped;
    }
}
