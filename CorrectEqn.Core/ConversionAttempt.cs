using CorrectEqn.Core.Latex;
using System;
using System.Xml.Linq;

namespace CorrectEqn.Core;

// Strict conversion of an input, then, unless the strict error is NestingLimit, approximate conversion.
// A readonly struct: the live check reads text on every pause in typing, so the attempt adds no heap allocation.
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

    // The strict paragraph; null when strict conversion failed.
    internal XElement? Strict { get; }

    // Null when strict conversion succeeded.
    internal LatexConversionException? StrictError { get; }

    // Null unless strict conversion failed (not with NestingLimit) and approximate conversion succeeded.
    internal ApproximateConversion? Approximate { get; }

    // Set only when approximate conversion was tried and failed.
    internal LatexConversionException? ApproximateError { get; }

    // accept, when given, runs right after each successful conversion (false: strict, true: approximate). A
    // LatexConversionException it throws counts as a failure of that conversion; other exceptions propagate.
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
