using CorrectEqn.Core.Latex;
using System;

namespace CorrectEqn.Core.Editor;

public static class LatexErrorMark
{
    public static (int Start, int Length)? Find(string text, int position)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (position < 0 || position >= text.Length || text[position] is '\r' or '\n') return null;

        var index = position;
        if (text[index] == '\\')
        {
            index++;
            if (index == text.Length || text[index] is '\r' or '\n') return (position, 1);
            if (LatexLexer.IsLetter(text[index]))
                return (position, LatexLexer.ControlSequenceEnd(text, position, text.Length) - position);
        }
        var width = char.IsSurrogatePair(text, index) ? 2 : 1;
        return (position, index - position + width);
    }
}
