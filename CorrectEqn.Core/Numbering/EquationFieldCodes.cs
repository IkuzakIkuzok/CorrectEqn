using System;

namespace CorrectEqn.Core.Numbering;

/// <summary>Field codes written by the converter.</summary>
public static class EquationFieldCodes
{
    public const string Sequence = @" SEQ Equation \* ARABIC ";

    /// <summary>Checks for the bookmark name as a whole token, including in quoted field arguments.</summary>
    public static bool MentionsBookmark(string code, string bookmarkName)
    {
        ArgumentNullException.ThrowIfNull(code);
        ArgumentNullException.ThrowIfNull(bookmarkName);
        var start = 0;
        for (var end = 0; end <= code.Length; end++)
        {
            if (end < code.Length && code[end] != '"' && !char.IsWhiteSpace(code[end])) continue;
            if (end > start && end - start == bookmarkName.Length
                && string.Compare(code, start, bookmarkName, 0, bookmarkName.Length, StringComparison.OrdinalIgnoreCase) == 0)
                return true;
            start = end + 1;
        }
        return false;
    }
}
