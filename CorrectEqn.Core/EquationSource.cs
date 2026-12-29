using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using System;
using System.Collections.Generic;
using System.Xml.Linq;

namespace CorrectEqn.Core;

public enum EquationReadingKind { Reference, Equation, Approximable, Error, Logo }

public sealed class EquationReading
{
    private readonly Lazy<IReadOnlyList<string>>? suggestions;
    private readonly Lazy<EquationCorrection?>? correction;

    internal EquationReading(EquationReference reference)
    {
        this.Kind = EquationReadingKind.Reference;
        this.Reference = reference;
    }

    internal EquationReading(TexLogo logo)
    {
        this.Kind = EquationReadingKind.Logo;
        this.Logo = logo;
    }

    internal EquationReading(LatexInput input, int offset, XElement paragraph)
    {
        this.Kind = EquationReadingKind.Equation;
        this.Input = input;
        this.InputOffset = offset;
        this.Paragraph = paragraph;
    }

    internal EquationReading(LatexConversionException error, string text, LatexMacros macros, bool covers, LatexInput? input = null,
        int offset = 0, ApproximateConversion? approximation = null)
    {
        this.Kind = approximation is null ? EquationReadingKind.Error : EquationReadingKind.Approximable;
        this.Input = input;
        this.InputOffset = offset;
        this.Approximation = approximation;
        this.Error = error;
        this.ErrorSource = input?.Body ?? text;
        this.ErrorPosition = Math.Max(0, Math.Min(text.Length, offset + error.Position));
        if (approximation is null)
        {
            this.suggestions = new Lazy<IReadOnlyList<string>>(() => LatexSuggestions.For(error, macros));
            this.correction = new Lazy<EquationCorrection?>(() => EquationCorrection.TryCreate(this, text, covers, macros));
        }
    }

    public EquationReadingKind Kind { get; }
    public EquationReference? Reference { get; }
    public TexLogo? Logo { get; }
    public LatexInput? Input { get; }
    internal int InputOffset { get; }
    public XElement? Paragraph { get; }
    public ApproximateConversion? Approximation { get; }
    public LatexConversionException? Error { get; }
    // Error.Position indexes the source quoted during insertion. ErrorPosition indexes the original text.
    public string? ErrorSource { get; }
    public int ErrorPosition { get; }
    // Up to three known names one edit away, best first. Commands keep their backslash.
    public IReadOnlyList<string> Suggestions => this.suggestions?.Value ?? [];
    public EquationCorrection? Correction => this.correction?.Value;
}

public static class EquationSource
{
    public static EquationReading Read(string text, Func<bool> coversWholeParagraphs, LatexMacros macros) =>
        ReadCore(text, coversWholeParagraphs, macros, allowEmpty: false);

    internal static EquationReading ReadAllowingEmpty(string text, Func<bool> coversWholeParagraphs, LatexMacros macros) =>
        ReadCore(text, coversWholeParagraphs, macros, allowEmpty: true);

    private static EquationReading ReadCore(string text, Func<bool> coversWholeParagraphs, LatexMacros macros, bool allowEmpty)
    {
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(coversWholeParagraphs);
        ArgumentNullException.ThrowIfNull(macros);

        var reference = EquationReference.TryRead(text);
        if (reference is not null) return new EquationReading(reference);
        var logo = TexLogo.TryRead(text);
        if (logo is not null) return new EquationReading(logo);

        var normalised = LatexText.Normalize(text);
        var covers = coversWholeParagraphs();
        LatexInput input;
        int offset;
        try
        {
            input = LatexInputReader.Read(normalised, covers, out offset);
        }
        catch (LatexConversionException error)
        {
            return new EquationReading(error, normalised, macros, covers);
        }

        var attempt = ConversionAttempt.Run(input, macros);
        var approximation = attempt.Approximate is { Approximations.Count: > 0 } ? attempt.Approximate : null;
        var paragraph = attempt.Strict ?? approximation?.Paragraph;
        if (!allowEmpty && paragraph is not null && IsEmptyEquation(paragraph))
            return new EquationReading(new LatexConversionException(LatexErrorKind.EmptyEquation, 0), text, macros, covers, input, offset);
        if (attempt.Strict is not null) return new EquationReading(input, offset, attempt.Strict);
        return new EquationReading(attempt.ApproximateError ?? attempt.StrictError!, text, macros, covers, input, offset, approximation);
    }

    // Word keeps spaces and empty structures, but drops equations containing only textless runs.
    private static bool IsEmptyEquation(XElement paragraph)
    {
        foreach (var child in paragraph.Descendants(Omml.M + "oMath").Elements())
            if (child.Name != Omml.M + "r" || child.Value.Length != 0) return false;
        return true;
    }

    public static (int Line, int Column) LineAndColumn(string text, int position)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (position < 0 || position > text.Length) throw new ArgumentOutOfRangeException(nameof(position));
        var line = 1;
        var start = 0;
        for (var i = 0; i < position; i++)
        {
            if (text[i] != '\n') continue;
            line++;
            start = i + 1;
        }
        return (line, position - start + 1);
    }
}
