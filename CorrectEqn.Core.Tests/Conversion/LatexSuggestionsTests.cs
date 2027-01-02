using CorrectEqn.Core.Latex;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class LatexSuggestionsTests
{
    private static EquationReading Read(string text, LatexMacros? macros = null) =>
        EquationSource.Read(text, () => false, macros ?? LatexMacros.Empty);

    // K6: asking for a correction must preserve the original diagnostic, including both coordinate systems.
    private static void AssertDiagnostic(EquationReading reading, string text, string detail, int position)
    {
        _ = reading.Correction;
        Assert.Equal(EquationReadingKind.Error, reading.Kind);
        Assert.NotNull(reading.Error);
        Assert.Equal(detail[0] == '\\' ? LatexErrorKind.UnsupportedCommand : LatexErrorKind.UnsupportedEnvironment,
            reading.Error.Kind);
        Assert.Equal(detail, reading.Error.Detail);
        Assert.Equal(position, reading.Error.Position);
        Assert.Equal(text.Trim('$'), reading.ErrorSource);
        Assert.Equal(position + (text[0] == '$' ? 1 : 0), reading.ErrorPosition);
    }

    [Theory] // C10
    [InlineData(@"\hdotfor", @"\hdotsfor")]
    [InlineData(@"\Hdotsfor", @"\hdotsfor")]
    [InlineData(@"\hdotsfr", @"\hdotsfor")]
    [InlineData(@"\displaybrak", @"\displaybreak")]
    [InlineData(@"\raisetg", @"\raisetag")]
    [InlineData(@"\shovelft", @"\shoveleft")]
    [InlineData(@"\shoverigt", @"\shoveright")]
    public void SuggestsApproximateAlignmentCommandsWithoutCorrecting(string command, string suggestion)
    {
        var text = "$" + command + "$";
        var reading = Read(text);
        AssertDiagnostic(reading, text, command, 0);
        Assert.Equal([suggestion], reading.Suggestions);
        Assert.Null(reading.Correction);
    }

    [Theory] // C9
    [InlineData(@"\substak", @"\substack")]
    [InlineData(@"\Substack", @"\substack")]
    [InlineData(@"\subtsack", @"\substack")]
    [InlineData(@"\substacks", @"\substack")]
    [InlineData(@"\mspce", @"\mspace")]
    [InlineData(@"\mspaces", @"\mspace")]
    [InlineData(@"\msapce", @"\mspace")]
    [InlineData(@"\mpace", @"\mspace")]
    [InlineData(@"\hspace", @"\mspace", @"\vspace")]
    [InlineData(@"\space", @"\mspace", @"\vspace")]
    [InlineData(@"\Mspace", @"\mspace", @"\vspace")]
    [InlineData(@"\emspace", @"\enspace", @"\mspace")]
    [InlineData(@"\mnspace", @"\enspace", @"\mspace")]
    [InlineData(@"\mdspace", @"\medspace", @"\mspace")]
    [InlineData(@"\mespace", @"\medspace", @"\mspace")]
    public void StackAndSpaceSuggestions(string command, params string[] expected)
    {
        var text = "$" + command + "$";
        var reading = Read(text);
        AssertDiagnostic(reading, text, command, 0);
        Assert.Equal(expected, reading.Suggestions);
        Assert.Null(reading.Correction);
    }

    [Theory] // S1–S9, S12–S14
    [InlineData(@"\alhpa", @"\alhpa", 0, @"\alpha")]
    [InlineData(@"\fracc{a}{b}", @"\fracc", 0, @"\frac")]
    [InlineData(@"\sinn x", @"\sinn", 0, @"\sinh", @"\sin")]
    [InlineData(@"\Rightarow", @"\Rightarow", 0, @"\Rightarrow")]
    [InlineData(@"\dfarc{a}{b}", @"\dfarc", 0, @"\dfrac")]
    [InlineData(@"\begin{array}{c}a\hlien\end{array}", @"\hlien", 17, @"\hline")]
    [InlineData(@"\shortmdi", @"\shortmdi", 0, @"\shortmid")]
    [InlineData(@"\begin{matrx}a\end{matrx}", "matrx", 0, "matrix")]
    [InlineData(@"\begin{algin*}a\end{algin*}", "algin*", 0, "align*")]
    [InlineData(@"\Alpha", @"\Alpha", 0, @"\alpha")]
    [InlineData(@"\Sin", @"\Sin", 0, @"\sin", @"\min", @"\in")]
    [InlineData(@"$\alhpa$", @"\alhpa", 0, @"\alpha")]
    public void SuggestsKnownNamesInEditOrder(string text, string detail, int position, params string[] expected)
    {
        var reading = Read(text);
        AssertDiagnostic(reading, text, detail, position);
        Assert.Equal(expected, reading.Suggestions);
    }

    [Theory] // C9
    [InlineData(@"$\ovver$", @"\over")]
    [InlineData(@"$\Over$", @"\over")]
    [InlineData(@"$\atpo$", @"\atop")]
    [InlineData(@"$\chose$", @"\choose")]
    [InlineData(@"$\Aabove$", @"\above")]
    [InlineData(@"$\genfarc$", @"\genfrac")]
    [InlineData(@"$\rooot$", @"\root")]
    [InlineData(@"$\overwithdelim$", @"\overwithdelims")]
    [InlineData(@"$\brac$", @"\frac", @"\brace", @"\brack")]
    [InlineData(@"$\frace$", @"\brace", @"\frac")]
    [InlineData(@"$\Abrace$", @"\lbrace", @"\rbrace", @"\brace")]
    [InlineData(@"$\brave$", @"\Grave", @"\brace", @"\breve")]
    [InlineData(@"$\overt$", @"\lvert", @"\rvert", @"\over")]
    [InlineData(@"$\top$", @"\atop", @"\to")]
    [InlineData(@"$\lbrack$", @"\lbrace", @"\brack")]
    [InlineData(@"$\rhot$", @"\root", @"\rho")]
    [InlineData(@"$\ovee$", @"\over", @"\vee")]
    [InlineData(@"$\Of$")]
    [InlineData(@"$\ofx$")]
    public void FractionAndRootSuggestions(string text, params string[] expected)
    {
        var reading = Read(text);
        AssertDiagnostic(reading, text, text.Trim('$'), 0);
        Assert.Equal(expected, reading.Suggestions);
    }

    [Theory] // C10
    [InlineData(@"$\and$", null, @"\And", @"\end", @"\land")]
    [InlineData(@"$\Aand$", null, @"\land", @"\And")]
    [InlineData(@"$\Anf$", null, @"\And", @"\inf")]
    [InlineData(@"$\Andd$", @"$\And$", @"\And")]
    [InlineData(@"$\DOTS$", null, @"\DOTSB", @"\DOTSI", @"\DOTSX")]
    [InlineData(@"$\DOTSb$", null, @"\DOTSB", @"\DOTSI", @"\DOTSX")]
    [InlineData(@"$\DOTXB$", null, @"\DOTSB")]
    [InlineData(@"$\DOTSBB$", null, @"\DOTSB")]
    public void SuggestsAndCorrectsAmsmathNames(string text, string? correction, params string[] expected)
    {
        var reading = Read(text);
        AssertDiagnostic(reading, text, text.Trim('$'), 0);
        Assert.Equal(expected, reading.Suggestions);
        Assert.Equal(correction, reading.Correction?.Text);
    }

    [Fact] // S10, S11
    public void SuggestionsUseTheMacrosOfEachReading()
    {
        var macros = LatexMacros.Parse(@"\newcommand\abs[1]{\left|#1\right|}");
        var reading = Read(@"\asb{x}", macros);
        var suggestions = reading.Suggestions;
        AssertDiagnostic(reading, @"\asb{x}", @"\asb", 0);
        Assert.Equal([@"\abs", @"\aab", @"\ast"], suggestions);
        var withoutMacros = Read(@"\asb{x}");
        AssertDiagnostic(withoutMacros, @"\asb{x}", @"\asb", 0);
        Assert.Equal([@"\aab", @"\ast", @"\ab"], withoutMacros.Suggestions);
        Assert.Same(suggestions, reading.Suggestions);
    }

    [Theory] // S15–S17
    [InlineData(@"\pu")]
    [InlineData(@"\foo")]
    [InlineData(@"\alp")]
    [InlineData(@"\xyzzyabcdefghijklmnopq")]
    [InlineData(@"\cfrac[x]{a}{b}", @"\cfrac", 6)]
    public void ReturnsNoSuggestions(string text, string? detail = null, int position = 0)
    {
        var reading = Read(text);
        AssertDiagnostic(reading, text, detail ?? text, position);
        Assert.Empty(reading.Suggestions);
    }

    [Theory] // K5, K6
    [InlineData("x^2", EquationReadingKind.Equation)]
    [InlineData(@"\color{blah}{x}", EquationReadingKind.Approximable, LatexErrorKind.UnsupportedColor, "{blah}")]
    [InlineData(@"\LaTeX", EquationReadingKind.Logo)]
    [InlineData(@"$\alhpa", EquationReadingKind.Error, LatexErrorKind.MisplacedToken)]
    [InlineData(@"\ref{eq:a}", EquationReadingKind.Reference)]
    public void OtherReadingsHaveNoSuggestions(string text, EquationReadingKind kind, LatexErrorKind? error = null,
        string? detail = null)
    {
        var reading = Read(text);
        Assert.Null(reading.Correction);
        Assert.Equal(kind, reading.Kind);
        Assert.Equal(error, reading.Error?.Kind);
        Assert.Equal(detail, reading.Error?.Detail);
        Assert.Equal(error.HasValue ? 0 : (int?)null, reading.Error?.Position);
        Assert.Equal(error.HasValue ? text : null, reading.ErrorSource);
        Assert.Equal(0, reading.ErrorPosition);
        Assert.Empty(reading.Suggestions);
    }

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
