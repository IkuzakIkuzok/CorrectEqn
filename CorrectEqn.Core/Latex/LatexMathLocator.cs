using System;

namespace CorrectEqn.Core.Latex;

public static class LatexMathLocator
{
    public const char Obstacle = '\uFFFC';

    public static (int Start, int End)? Find(string text, int caret)
    {
        if (text is null) throw new ArgumentNullException(nameof(text));
        if (caret < 0 || caret > text.Length) throw new ArgumentOutOfRangeException(nameof(caret));

        string? closer = null;
        var start = 0;
        var depth = 0;
        var innerMath = false;
        for (var position = 0; position < text.Length;)
        {
            string? token = null;
            var length = 1;
            if (text[position] == '\\' && position + 1 < text.Length)
            {
                length = 2;
                if (text[position + 1] is '(' or '[' or ')' or ']')
                    token = text.Substring(position, length);
            }
            else if (text[position] == '$')
            {
                var pair = position + 1 < text.Length && text[position + 1] == '$';
                // A lone dollar in a display group opens math (as in \tag). The next dollar closes it,
                // even if followed by another dollar starting a new math part.
                if (closer is "$$" or @"\]" && (innerMath || depth > 0 && !pair)) innerMath = !innerMath;
                else
                {
                    // A single-dollar math closes at the first dollar, even before another dollar.
                    length = closer != "$" && pair ? 2 : 1;
                    token = length == 2 ? "$$" : "$";
                }
            }
            else if (text[position] == Obstacle && closer is not null)
            {
                return null;
            }
            else if (closer is "$$" or @"\]")
            {
                if (text[position] == '{') depth++;
                if (text[position] == '}') depth--;
            }

            if (token is not null)
            {
                if (closer is null)
                {
                    if (token is @"\)" or @"\]") return null;
                    start = position;
                    depth = 0;
                    innerMath = false;
                    closer = token switch { @"\(" => @"\)", @"\[" => @"\]", _ => token };
                }
                else
                {
                    if (token != closer) return null;
                    var end = position + length;
                    if (start < caret && caret <= end) return (start, end);
                    closer = null;
                }
            }
            position += length;
        }
        return null;
    }
}
