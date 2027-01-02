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
    InvalidMacroDefinition, MacroExpansionLimit, UnsupportedColor,
    UnclosedOptionalArgument,
    UnclosedDelimiter,
    DuplicateLabel, LabelTooLong,
    NestingLimit,
    EmptyEquation,
    DisplayEnvironmentNotAlone,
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
    // Math delimiters around the selection, tried in order ("$$" before "$").
    private static readonly (string Start, string End, MathMode Mode)[] MathDelimiters =
    [
        ("$$", "$$", MathMode.Display),
        (@"\[", @"\]", MathMode.Display),
        (@"\(", @"\)", MathMode.Inline),
        ("$", "$", MathMode.Inline),
    ];

    // Environments that make an undelimited selection a display equation.
    private static readonly (string Begin, string End)[] DisplayEnvironments =
    [
        (@"\begin{equation}", @"\end{equation}"),
        (@"\begin{equation*}", @"\end{equation*}"),
        (@"\begin{align}", @"\end{align}"),
        (@"\begin{align*}", @"\end{align*}"),
        (@"\begin{gather}", @"\end{gather}"),
        (@"\begin{gather*}", @"\end{gather*}"),
        (@"\begin{multline}", @"\end{multline}"),
        (@"\begin{multline*}", @"\end{multline*}"),
        (@"\begin{alignat}", @"\end{alignat}"),
        (@"\begin{alignat*}", @"\end{alignat*}"),
        (@"\begin{flalign}", @"\end{flalign}"),
        (@"\begin{flalign*}", @"\end{flalign*}"),
        (@"\begin{xalignat}", @"\end{xalignat}"),
        (@"\begin{xalignat*}", @"\end{xalignat*}"),
        (@"\begin{xxalignat}", @"\end{xxalignat}"),
    ];

    public static LatexInput Read(string selectedText, bool coversWholeParagraphs) =>
        Read(selectedText, coversWholeParagraphs, out _);

    internal static LatexInput Read(string selectedText, bool coversWholeParagraphs, out int offset)
    {
        if (selectedText is null) throw new ArgumentNullException(nameof(selectedText));
        var body = selectedText.Trim();
        offset = selectedText.Length - selectedText.TrimStart().Length;
        var mode = coversWholeParagraphs ? MathMode.Display : MathMode.Inline;
        var delimited = false;
        foreach (var (start, end, pairMode) in MathDelimiters)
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
            foreach (var (begin, end) in DisplayEnvironments)
                if (body.StartsWith(begin, StringComparison.Ordinal) && body.EndsWith(end, StringComparison.Ordinal)) mode = MathMode.Display;
        }
        if (string.IsNullOrWhiteSpace(body)) throw new LatexConversionException(LatexErrorKind.Empty, offset);
        if (mode == MathMode.Display && !coversWholeParagraphs)
            throw new LatexConversionException(LatexErrorKind.DisplayRequiresWholeParagraph, offset);
        return new LatexInput(body, mode);
    }
}
