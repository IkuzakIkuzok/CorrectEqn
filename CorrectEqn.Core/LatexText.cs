using System;

namespace CorrectEqn.Core;

internal static class LatexText
{
    // Replace one character at a time so positions still index the original text.
    internal static string Normalize(string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        return text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
    }
}
