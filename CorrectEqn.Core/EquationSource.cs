using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using System;
using System.Xml.Linq;

namespace CorrectEqn.Core;

public enum EquationReadingKind { Reference, Equation, Approximable, Error, Logo }

public sealed class EquationReading
{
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

    internal EquationReading(LatexInput input, XElement paragraph)
    {
        this.Kind = EquationReadingKind.Equation;
        this.Input = input;
        this.Paragraph = paragraph;
    }

    internal EquationReading(LatexConversionException error, string text, LatexInput? input = null,
        int offset = 0, ApproximateConversion? approximation = null)
    {
        this.Kind = approximation is null ? EquationReadingKind.Error : EquationReadingKind.Approximable;
        this.Input = input;
        this.Approximation = approximation;
        this.Error = error;
        this.ErrorSource = input?.Body ?? text;
        this.ErrorPosition = Math.Max(0, Math.Min(text.Length, offset + error.Position));
    }

    public EquationReadingKind Kind { get; }
    public EquationReference? Reference { get; }
    public TexLogo? Logo { get; }
    public LatexInput? Input { get; }
    public XElement? Paragraph { get; }
    public ApproximateConversion? Approximation { get; }
    public LatexConversionException? Error { get; }
    // Error.Position indexes the source quoted during insertion. ErrorPosition indexes the original text.
    public string? ErrorSource { get; }
    public int ErrorPosition { get; }
}

public static class EquationSource
{
    public static EquationReading Read(string text, Func<bool> coversWholeParagraphs, LatexMacros macros)
    {
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(coversWholeParagraphs);
        ArgumentNullException.ThrowIfNull(macros);

        var reference = EquationReference.TryRead(text);
        if (reference is not null) return new EquationReading(reference);
        var logo = TexLogo.TryRead(text);
        if (logo is not null) return new EquationReading(logo);

        var normalised = text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
        var covers = coversWholeParagraphs();
        LatexInput input;
        int offset;
        try
        {
            input = LatexInputReader.Read(normalised, covers, out offset);
        }
        catch (LatexConversionException error)
        {
            return new EquationReading(error, normalised);
        }

        try
        {
            return new EquationReading(input, OmmlConverter.Convert(input, macros));
        }
        catch (LatexConversionException error)
        {
            if (error.Kind == LatexErrorKind.NestingLimit) return new EquationReading(error, text, input, offset);
            try
            {
                var approximate = OmmlConverter.ConvertApproximately(input, macros);
                return new EquationReading(error, text, input, offset, approximate.Approximations.Count == 0 ? null : approximate);
            }
            catch (LatexConversionException approximationError)
            {
                return new EquationReading(approximationError, text, input, offset);
            }
        }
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
