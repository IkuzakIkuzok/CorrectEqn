using System;

namespace CorrectEqn.Core;

public enum MathMode { Inline, Display }

public sealed class LatexInput(string body, MathMode mode)
{
    public string Body { get; } = body ?? throw new ArgumentNullException(nameof(body));
    public MathMode Mode { get; } = mode;
}

public enum LatexErrorKind
{
    Empty, UnsupportedCommand, UnsupportedEnvironment, UnbalancedGroup, MissingArgument,
    InvalidDelimiter, DoubleScript, MisplacedToken, DisplayRequiresWholeParagraph,
}

public sealed class LatexConversionException : Exception
{
    internal LatexConversionException(LatexErrorKind kind, int position, string? detail = null)
        : base($"{kind} at {position}: {detail}")
    {
        this.Kind = kind;
        this.Position = position;
        this.Detail = detail;
    }

    public LatexErrorKind Kind { get; }
    public int Position { get; }
    public string? Detail { get; }
}

public static class LatexInputReader
{
    public static LatexInput Read(string selectedText, bool coversWholeParagraphs)
    {
        if (selectedText is null) throw new ArgumentNullException(nameof(selectedText));
        var body = selectedText.Trim();
        var offset = selectedText.Length - selectedText.TrimStart().Length;
        var mode = coversWholeParagraphs ? MathMode.Display : MathMode.Inline;
        var pairs = new[] { ("$$", "$$", MathMode.Display), (@"\[", @"\]", MathMode.Display),
            (@"\(", @"\)", MathMode.Inline), ("$", "$", MathMode.Inline) };
        var delimited = false;
        foreach (var (start, end, pairMode) in pairs)
        {
            if (body.Length < start.Length + end.Length || !body.StartsWith(start, StringComparison.Ordinal)
                || !body.EndsWith(end, StringComparison.Ordinal)) continue;
            body = body.Substring(start.Length, body.Length - start.Length - end.Length);
            offset += start.Length;
            mode = pairMode;
            delimited = true;
            break;
        }
        if (!delimited)
        {
            foreach (var environment in new[] { "equation", "equation*", "align", "align*", "gather", "gather*" })
                if (body.StartsWith(@"\begin{" + environment + "}", StringComparison.Ordinal)
                    && body.EndsWith(@"\end{" + environment + "}", StringComparison.Ordinal)) mode = MathMode.Display;
        }
        if (string.IsNullOrWhiteSpace(body)) throw new LatexConversionException(LatexErrorKind.Empty, offset);
        if (mode == MathMode.Display && !coversWholeParagraphs)
            throw new LatexConversionException(LatexErrorKind.DisplayRequiresWholeParagraph, offset);
        return new LatexInput(body, mode);
    }
}
