using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class FractionDiagnosticTests
{
    private const string Definitions = @"\newcommand{\half}{1\over 2}\newcommand{\ov}{\over}";

    private static void Error(Action convert, LatexErrorKind kind, int position, string? detail)
    {
        var error = Assert.Throws<LatexConversionException>(convert);
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    [Theory] // C4
    [InlineData(@"a\over b\over c", LatexErrorKind.MisplacedToken, 8)]
    [InlineData(@"{a\over b\over c}", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"x\over y\over z", LatexErrorKind.MisplacedToken, 8)]
    [InlineData(@"\color{red}a\over b", LatexErrorKind.MisplacedToken, 0)]
    [InlineData(@"{a\color{red}b\over c}", LatexErrorKind.MisplacedToken, 2)]
    [InlineData(@"\sin\color{red}a\over b", LatexErrorKind.MisplacedToken, 4)]
    [InlineData(@"x^\over", LatexErrorKind.MisplacedToken, 2)]
    [InlineData(@"\frac\over b", LatexErrorKind.MisplacedToken, 5)]
    [InlineData(@"\operatorname{a\over b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\tag{$a\over b$}", LatexErrorKind.MisplacedToken, 7, null, MathMode.Display)]
    [InlineData(@"a\over b\\c", LatexErrorKind.MisplacedToken, 8)]
    [InlineData(@"a\above b", LatexErrorKind.MissingArgument, 8, @"\above")]
    [InlineData(@"a\overwithdelims", LatexErrorKind.InvalidDelimiter, 16)]
    [InlineData(@"a\overwithdelims(", LatexErrorKind.InvalidDelimiter, 17)]
    [InlineData(@"a\overwithdelims x) b", LatexErrorKind.InvalidDelimiter, 17)]
    [InlineData(@"\genfrac{}{)}{}{}{a}{b}", LatexErrorKind.InvalidDelimiter, 8)]
    [InlineData(@"\genfrac{(}{}{}{}{a}{b}", LatexErrorKind.InvalidDelimiter, 8)]
    [InlineData(@"\genfrac{((}{)}{}{}{a}{b}", LatexErrorKind.InvalidDelimiter, 8)]
    [InlineData(@"\genfrac{x}{y}{}{}{a}{b}", LatexErrorKind.InvalidDelimiter, 9)]
    [InlineData(@"\genfrac{}{}{abc}{}{a}{b}", LatexErrorKind.MisplacedToken, 13)]
    [InlineData(@"\genfrac{}{}{1mu}{}{a}{b}", LatexErrorKind.MisplacedToken, 13)]
    [InlineData(@"\genfrac{}{}{.}{}{a}{b}", LatexErrorKind.MisplacedToken, 13)]
    [InlineData(@"\genfrac{}{}{}{4}{a}{b}", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\genfrac{}{}0{}{a}{b}", LatexErrorKind.MisplacedToken, 12)]
    [InlineData(@"\genfrac{}{}x{}{a}{b}", LatexErrorKind.MisplacedToken, 12)]
    [InlineData(@"\genfrac{}{}\relax{}{a}{b}", LatexErrorKind.MisplacedToken, 12)]
    [InlineData(@"\genfrac{}{}{}4{a}{b}", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\genfrac{}{}{}\alpha{a}{b}", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\genfrac", LatexErrorKind.MissingArgument, 8, @"\genfrac")]
    [InlineData(@"\genfrac{}{}{}", LatexErrorKind.MissingArgument, 14, @"\genfrac")]
    [InlineData(@"\genfrac{}{}{}1", LatexErrorKind.MissingArgument, 15, @"\genfrac")]
    [InlineData(@"\genfrac{}{}{}{}{a}", LatexErrorKind.MissingArgument, 19, @"\genfrac")]
    [InlineData(@"\root 3 x", LatexErrorKind.MissingArgument, 0, @"\root")]
    [InlineData(@"{\root 3} \of x", LatexErrorKind.MissingArgument, 1, @"\root")]
    [InlineData(@"\root 3\of", LatexErrorKind.MissingArgument, 10, @"\root")]
    [InlineData(@"a\above 0pt\relax b", LatexErrorKind.UnsupportedCommand, 11, @"\relax")]
    [InlineData(@"a\of b", LatexErrorKind.UnsupportedCommand, 1, @"\of")]
    [InlineData(@"\half\over 3", LatexErrorKind.MisplacedToken, 5, null, MathMode.Inline, Definitions)]
    [InlineData(@"\genfrac{}{}{}{0}{a}{b}\over c\over d", LatexErrorKind.MisplacedToken, 30)]
    public void BothModesRejectInvalidInput(string source, LatexErrorKind kind, int position, string? detail = null,
        MathMode mode = MathMode.Inline, string definitions = "")
    {
        var input = new LatexInput(source, mode);
        var macros = LatexMacros.Parse(definitions);
        Error(() => OmmlConverter.Convert(input, macros), kind, position, detail);
        Error(() => OmmlConverter.ConvertApproximately(input, macros), kind, position, detail);
    }

    [Theory] // C4
    [InlineData(@"\genfrac{}{}{2pt}{}{a}{b}\over c\over d", 0, @"\genfrac", 32)]
    [InlineData(@"a\above 1pt b\over c", 1, @"\above", 13)]
    public void ThicknessPrecedesLaterErrors(string source, int position, string command, int second)
    {
        var input = new LatexInput(source, MathMode.Inline);
        Error(() => OmmlConverter.Convert(input), LatexErrorKind.UnsupportedCommand, position, command);
        Error(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty), LatexErrorKind.MisplacedToken, second, null);
    }

    private static readonly (string, string, ApproximationKind) Above =
        (@"\above" + "\u2026", @"\over", ApproximationKind.Replacement);
    private static readonly (string, string, ApproximationKind) WithDelimiters =
        (@"\abovewithdelims" + "\u2026", @"\overwithdelims" + "\u2026", ApproximationKind.Replacement);
    private static readonly (string, string, ApproximationKind) Thickness =
        (@"\genfrac" + "{\u2026}{\u2026}{\u2026}{\u2026}{a}{b}", @"\genfrac" + "{\u2026}{\u2026}{}{\u2026}{a}{b}", ApproximationKind.Replacement);
    private static readonly (string, string, ApproximationKind) Display = (@"\genfrac", "", ApproximationKind.StyleNotApplied);

    private static void CheckApproximation(string source, string equivalent, MathMode mode, int position, string command,
        params (string Original, string Replacement, ApproximationKind Kind)[] entries)
    {
        var input = new LatexInput(source, mode);
        Error(() => OmmlConverter.Convert(input), LatexErrorKind.UnsupportedCommand, position, command);
        var actual = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Equal(entries, actual.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)));
        var expected = OmmlConverter.ConvertApproximately(new LatexInput(equivalent, mode), LatexMacros.Empty);
        var math = OpenXmlNamespaces.Math + "oMath";
        Assert.True(XNode.DeepEquals(Assert.Single(expected.Paragraph.Descendants(math)), Assert.Single(actual.Paragraph.Descendants(math))),
            $"Expected {expected.Paragraph}\nActual {actual.Paragraph}");
    }

    [Theory] // C5
    [InlineData(@"a\above 1pt b")]
    [InlineData(@"a\above1.5pt b")]
    [InlineData(@"a\above.5em b")]
    [InlineData(@"a\above 1,5pt b")]
    [InlineData(@"a\above 1 pt b")]
    [InlineData(@"a\above 1ptb")]
    public void NonzeroRule(string source) => CheckApproximation(source, @"\frac{a}{b}", MathMode.Inline, 1, @"\above", Above);

    [Fact] // C5
    public void NonzeroRuleBetweenDelimiters() => CheckApproximation(@"a\abovewithdelims() 1pt b",
        @"\left(\frac{a}{b}\right)", MathMode.Inline, 1, @"\abovewithdelims", WithDelimiters);

    [Fact] // C5
    public void NonzeroGeneralizedRule() => CheckApproximation(@"\genfrac{}{}{2pt}{}{a}{b}",
        @"\frac{a}{b}", MathMode.Inline, 0, @"\genfrac", Thickness);

    [Theory] // C2, C5
    [InlineData(@"\genfrac{}{}{}{0}{a}{b}", @"\dfrac{a}{b}")]
    [InlineData(@"\genfrac{(}{)}{0pt}{0}{a}{b}", @"\dbinom{a}{b}")]
    [InlineData(@"\genfrac{[}{]}{0pt}{0}{a}{b}", @"\left[\genfrac{}{}{0pt}{}{a}{b}\right]")]
    public void DisplayStyleInline(string source, string equivalent) =>
        CheckApproximation(source, equivalent, MathMode.Inline, 0, @"\genfrac", Display);

    [Theory] // C2, C5
    [InlineData(@"\genfrac{}{}{}{2}{a}{b}", @"{\scriptstyle\frac{a}{b}}")]
    [InlineData(@"\genfrac{}{}{}{2}{a}{b}", @"{\scriptstyle\frac{a}{b}}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{}{3}{a}{b}", @"{\scriptscriptstyle\frac{a}{b}}")]
    [InlineData(@"\genfrac{}{}{}{3}{a}{b}", @"{\scriptscriptstyle\frac{a}{b}}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{} 2{a}{b}", @"\genfrac{}{}{}{2}{a}{b}")]
    [InlineData(@"x^{\genfrac{}{}{}{0}{a}{b}}", @"x^{\dfrac{a}{b}}", MathMode.Inline, 3)]
    [InlineData(@"x^{\genfrac{}{}{}{1}{a}{b}}", @"x^{\textstyle\frac{a}{b}}", MathMode.Inline, 3)]
    public void SizeOnly(string source, string equivalent, MathMode mode = MathMode.Inline, int position = 0) =>
        CheckApproximation(source, equivalent, mode, position, @"\genfrac", (@"\genfrac", "", ApproximationKind.StyleSizeOnly));

    [Fact] // C5
    public void ThicknessBeforeStyle() => CheckApproximation(@"\genfrac{}{}{2pt}{0}{a}{b}", @"\dfrac{a}{b}",
        MathMode.Inline, 0, @"\genfrac", Thickness, Display);

    [Fact] // C5
    public void NumeratorBeforeInfix() => CheckApproximation(@"\genfrac{}{}{2pt}{}{a}{b}\above 1pt c",
        @"\frac{\frac{a}{b}}{c}", MathMode.Inline, 0, @"\genfrac", Thickness, Above);

    [Fact] // C5
    public void InfixBeforeDenominator() => CheckApproximation(@"a\above 1pt b+\genfrac{}{}{3pt}{}{c}{d}",
        @"\frac{a}{b+\frac{c}{d}}", MathMode.Inline, 1, @"\above", Above, Thickness);

    [Fact] // C5
    public void EachCommandAppearsOnce() => CheckApproximation(@"\sqrt{a\above 1pt b}+{c\above 2pt d}",
        @"\sqrt{\frac{a}{b}}+{\frac{c}{d}}", MathMode.Inline, 7, @"\above", Above);

    [Fact] // C3, C5
    public void RootPositionIsDropped()
    {
        const string source = @"\root \leftroot{2}3\of x";
        const string equivalent = @"\sqrt[\leftroot{2}3]{x}";
        CheckApproximation(source, equivalent, MathMode.Inline, 6, @"\leftroot",
            (@"\leftroot" + "{\u2026}", "", ApproximationKind.Replacement));
        var expected = OmmlConverter.ConvertApproximately(new LatexInput(equivalent, MathMode.Inline), LatexMacros.Empty);
        var actual = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Inline), LatexMacros.Empty);
        Assert.Equal(expected.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)),
            actual.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)));
    }
}
