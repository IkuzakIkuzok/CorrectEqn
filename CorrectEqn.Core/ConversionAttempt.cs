using CorrectEqn.Core.Latex;
using System;
using System.Xml.Linq;

namespace CorrectEqn.Core;

internal readonly struct ConversionAttempt
{
    private ConversionAttempt(XElement strict)
    {
        this.Strict = strict;
    }

    private ConversionAttempt(LatexConversionException strictError, ApproximateConversion? approximate = null,
        LatexConversionException? approximateError = null)
    {
        this.StrictError = strictError;
        this.Approximate = approximate;
        this.ApproximateError = approximateError;
    }

    internal XElement? Strict { get; }
    internal LatexConversionException? StrictError { get; }
    internal ApproximateConversion? Approximate { get; }
    internal LatexConversionException? ApproximateError { get; }

    // A recording error in accept counts as a failure of the corresponding conversion.
    internal static ConversionAttempt Run(LatexInput input, LatexMacros macros, Action<bool>? accept = null)
    {
        try
        {
            var strict = OmmlConverter.Convert(input, macros);
            accept?.Invoke(false);
            return new ConversionAttempt(strict);
        }
        catch (LatexConversionException strictError)
        {
            if (strictError.Kind == LatexErrorKind.NestingLimit) return new ConversionAttempt(strictError);
            try
            {
                var approximate = OmmlConverter.ConvertApproximately(input, macros);
                accept?.Invoke(true);
                return new ConversionAttempt(strictError, approximate);
            }
            catch (LatexConversionException approximateError)
            {
                return new ConversionAttempt(strictError, approximateError: approximateError);
            }
        }
    }
}
