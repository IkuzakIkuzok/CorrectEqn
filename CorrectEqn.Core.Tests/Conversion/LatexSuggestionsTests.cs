using CorrectEqn.Core.Latex;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class LatexSuggestionsTests
{
    private static EquationReading Read(string text, LatexMacros? macros = null) =>
        EquationSource.Read(text, () => false, macros ?? LatexMacros.Empty);

    [Theory] // S1–S9, S12–S14
    [InlineData(@"\alhpa", @"\alpha")]
    [InlineData(@"\fracc{a}{b}", @"\frac")]
    [InlineData(@"\sinn x", @"\sinh", @"\sin")]
    [InlineData(@"\Rightarow", @"\Rightarrow")]
    [InlineData(@"\dfarc{a}{b}", @"\dfrac")]
    [InlineData(@"\begin{array}{c}a\hlien\end{array}", @"\hline")]
    [InlineData(@"\shortmdi", @"\shortmid")]
    [InlineData(@"\begin{matrx}a\end{matrx}", "matrix")]
    [InlineData(@"\begin{algin*}a\end{algin*}", "align*")]
    [InlineData(@"\Alpha", @"\alpha")]
    [InlineData(@"\Sin", @"\sin", @"\min", @"\in")]
    [InlineData(@"$\alhpa$", @"\alpha")]
    public void SuggestsKnownNamesInEditOrder(string text, params string[] expected)
    {
        var reading = Read(text);
        Assert.Equal(EquationReadingKind.Error, reading.Kind);
        Assert.Equal(expected, reading.Suggestions);
    }

    [Fact] // S10, S11
    public void SuggestionsUseTheMacrosOfEachReading()
    {
        var macros = LatexMacros.Parse(@"\newcommand\abs[1]{\left|#1\right|}");
        var reading = Read(@"\asb{x}", macros);
        var suggestions = reading.Suggestions;
        Assert.Equal([@"\abs", @"\aab", @"\ast"], suggestions);
        Assert.Equal([@"\aab", @"\ast", @"\ab"], Read(@"\asb{x}").Suggestions);
        Assert.Same(suggestions, reading.Suggestions);
    }

    [Theory] // S15–S17
    [InlineData(@"\pu")]
    [InlineData(@"\foo")]
    [InlineData(@"\alp")]
    [InlineData(@"\xyzzyabcdefghijklmnopq")]
    [InlineData(@"\cfrac[l]{a}{b}")]
    [InlineData("x^2")]
    [InlineData(@"\color{blah}{x}")]
    [InlineData(@"\LaTeX")]
    [InlineData(@"$\alhpa")]
    [InlineData(@"\ref{eq:a}")]
    public void ReturnsNoSuggestions(string text) => Assert.Empty(Read(text).Suggestions);

    [Fact] // S18
    public void RejectsNullArguments()
    {
        var error = Read(@"\alhpa").Error!;
        Assert.Throws<ArgumentNullException>(() => LatexSuggestions.For(null!, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => LatexSuggestions.For(error, null!));
    }

    [Fact]
    public void LengthLimitAppliesToTheTypoOnly()
    {
        var macros = LatexMacros.Parse(@"\newcommand\abcdefghijklmnopqrstu{x}");
        Assert.Equal([@"\abcdefghijklmnopqrstu"], Read(@"\abcdefghijklmnopqrst", macros).Suggestions);
        Assert.Empty(Read(@"\abcdefghijklmnopqrstv", macros).Suggestions);
    }

    [Theory]
    [InlineData(LatexErrorKind.UnsupportedCommand, @"\alph[")]
    [InlineData(LatexErrorKind.UnsupportedCommand, @"\alph*")]
    [InlineData(LatexErrorKind.UnsupportedEnvironment, "matri[opt]")]
    [InlineData(LatexErrorKind.UnsupportedEnvironment, "matri{x}")]
    [InlineData(LatexErrorKind.UnsupportedEnvironment, "matri**")]
    [InlineData(LatexErrorKind.MissingArgument, @"\alhpa")]
    public void IgnoresOtherDetailsAndErrors(LatexErrorKind kind, string detail) =>
        Assert.Empty(LatexSuggestions.For(new LatexConversionException(kind, 0, detail), LatexMacros.Empty));
}
