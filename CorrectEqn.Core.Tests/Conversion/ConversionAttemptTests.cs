using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class ConversionAttemptTests
{
    private static ConversionAttempt Run(string text, Action<bool>? accept = null) =>
        ConversionAttempt.Run(new LatexInput(text, MathMode.Inline), LatexMacros.Empty, accept);

    [Fact] // C1
    public void NormalizationPreservesPositions()
    {
        const string text = "a\rb\vc\td\r\n";
        var normalized = LatexText.Normalize(text);
        Assert.Equal("a\nb\nc d\n\n", normalized);
        Assert.Equal(text.Length, normalized.Length);
    }

    [Fact] // C2
    public void StrictSuccessSkipsApproximation()
    {
        var attempt = Run("x^2");
        Assert.NotNull(attempt.Strict);
        Assert.Null(attempt.StrictError);
        Assert.Null(attempt.Approximate);
        Assert.Null(attempt.ApproximateError);
    }

    [Fact] // C3
    public void ApproximationKeepsStrictError()
    {
        var attempt = Run(@"\color{blah}{x}");
        Assert.Null(attempt.Strict);
        Assert.NotNull(attempt.StrictError);
        Assert.Equal(LatexErrorKind.UnsupportedColor, attempt.StrictError.Kind);
        Assert.Equal(0, attempt.StrictError.Position);
        Assert.NotNull(attempt.Approximate);
        Assert.Single(attempt.Approximate.Approximations);
        Assert.Null(attempt.ApproximateError);
    }

    [Fact] // C4
    public void UnsupportedCommandKeepsBothErrors()
    {
        var attempt = Run(@"\foo");
        Assert.Null(attempt.Strict);
        Assert.NotNull(attempt.StrictError);
        Assert.Equal(LatexErrorKind.UnsupportedCommand, attempt.StrictError.Kind);
        Assert.Equal(0, attempt.StrictError.Position);
        Assert.Null(attempt.Approximate);
        Assert.NotNull(attempt.ApproximateError);
        Assert.Equal(LatexErrorKind.UnsupportedCommand, attempt.ApproximateError.Kind);
        Assert.Equal(0, attempt.ApproximateError.Position);
    }

    [Fact] // C5
    public void NestingLimitSkipsApproximation()
    {
        var text = string.Concat(Enumerable.Repeat(@"\frac{", 124)) + "x" + string.Concat(Enumerable.Repeat("}{2}", 124));
        var attempt = Run(text);
        Assert.Null(attempt.Strict);
        Assert.NotNull(attempt.StrictError);
        Assert.Equal(LatexErrorKind.NestingLimit, attempt.StrictError.Kind);
        Assert.Equal(744, attempt.StrictError.Position);
        Assert.Null(attempt.Approximate);
        Assert.Null(attempt.ApproximateError);
    }

    [Fact] // C5a
    public void RejectedStrictConversionRetriesWithApproximation()
    {
        var calls = new List<bool>();
        var error = new LatexConversionException(LatexErrorKind.UnsupportedCommand, 0);
        var attempt = Run("x^2", approximate =>
        {
            calls.Add(approximate);
            if (!approximate) throw error;
        });
        Assert.Equal([false, true], calls);
        Assert.Null(attempt.Strict);
        Assert.Same(error, attempt.StrictError);
        Assert.NotNull(attempt.Approximate);
        Assert.Null(attempt.ApproximateError);
    }

    [Fact] // C5b
    public void AcceptedStrictConversionCallsAcceptOnlyOnce()
    {
        var calls = new List<bool>();
        var attempt = Run("x^2", approximate =>
        {
            calls.Add(approximate);
            if (approximate) throw new LatexConversionException(LatexErrorKind.UnsupportedCommand, 0);
        });
        Assert.Equal([false], calls);
        Assert.NotNull(attempt.Strict);
        Assert.Null(attempt.StrictError);
        Assert.Null(attempt.Approximate);
        Assert.Null(attempt.ApproximateError);
    }

    [Fact] // C5c
    public void RejectedApproximationKeepsBothErrors()
    {
        var calls = new List<bool>();
        var error = new LatexConversionException(LatexErrorKind.UnsupportedCommand, 0);
        var attempt = Run(@"\color{blah}{x}", approximate =>
        {
            calls.Add(approximate);
            if (approximate) throw error;
        });
        Assert.Equal([true], calls);
        Assert.Null(attempt.Strict);
        Assert.Equal(LatexErrorKind.UnsupportedColor, attempt.StrictError?.Kind);
        Assert.Null(attempt.Approximate);
        Assert.Same(error, attempt.ApproximateError);
    }

    [Theory] // C6
    [InlineData(@"  $\color{blah}{x}$", EquationReadingKind.Approximable, 3)]
    [InlineData("x^2", EquationReadingKind.Equation, 0)]
    [InlineData("  $x^2$", EquationReadingKind.Equation, 3)]
    [InlineData(@"  $\foo$", EquationReadingKind.Error, 3)]
    [InlineData(@"\ref{eq:a}", EquationReadingKind.Reference, 0)]
    public void ReadingKeepsInputOffset(string text, EquationReadingKind kind, int offset)
    {
        var reading = EquationSource.Read(text, () => false, LatexMacros.Empty);
        Assert.Equal(kind, reading.Kind);
        Assert.Equal(offset, reading.InputOffset);
        if (kind == EquationReadingKind.Reference) Assert.Null(reading.Input);
        else Assert.NotNull(reading.Input);
    }

    [Fact]
    public void RequiredArgumentsRejectNull()
    {
        Assert.Throws<ArgumentNullException>(() => LatexText.Normalize(null!));
        Assert.Throws<ArgumentNullException>(() => ConversionAttempt.Run(null!, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => ConversionAttempt.Run(new LatexInput("x", MathMode.Inline), null!));
    }

    [Theory]
    [InlineData("x^2")]
    [InlineData(@"\color{blah}{x}")]
    public void OtherExceptionsFromAcceptPropagate(string text)
    {
        var error = new InvalidOperationException();
        Assert.Same(error, Assert.Throws<InvalidOperationException>(() => Run(text, _ => throw error)));
    }
}
