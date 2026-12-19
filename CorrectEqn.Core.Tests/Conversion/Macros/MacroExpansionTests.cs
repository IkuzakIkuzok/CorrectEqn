using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Macros;

public sealed class MacroExpansionTests
{
    private static readonly XNamespace MathNamespace = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    [Theory]
    [InlineData(@"\newcommand\x{a}", @"\text{\x y}", "ay")]
    [InlineData(@"\newcommand\x{a}", @"\text{\x  y}", "ay")]
    [InlineData(@"\newcommand\x{\alpha}", @"\text{\x y}", @"\alpha y")]
    [InlineData(@"\newcommand\x{\alpha}", @"\x x", "αx")]
    [InlineData(@"\newcommand\x[1]{#1}", @"\x  {a}", "a")]
    [InlineData(@"\newcommand\x[1]{#1}", "\\x %c\n{a}", "a")]
    [InlineData(@"\newcommand\x[1]{(#1)}", @"\x{a{b}c}", "(abc)")]
    [InlineData(@"\newcommand\x{\y}\newcommand\y[1]{#1}", @"\x b", "b")]
    [InlineData(@"\newcommand\x{}", @"a\x b", "ab")]
    public void ExpansionProducesExpectedText(string definitions, string source, string expected)
    {
        var result = OmmlConverter.Convert(new LatexInput(source, MathMode.Display), LatexMacros.Parse(definitions));
        Assert.Equal(expected, string.Concat(result.Descendants(MathNamespace + "t").Select(element => element.Value)));
    }

    [Theory]
    [InlineData(@"\newcommand\x{\frac{a}}", @"a+\x", LatexErrorKind.MissingArgument, 2, @"\frac")]
    [InlineData(@"\newcommand\x{a}", @"\x+\frac{b}", LatexErrorKind.MissingArgument, 11, @"\frac")]
    [InlineData(@"\newcommand\x{a}", @"\x\foo", LatexErrorKind.UnsupportedCommand, 2, @"\foo")]
    [InlineData(@"\newcommand\x{\alpha}", @"\x b\foo", LatexErrorKind.UnsupportedCommand, 4, @"\foo")]
    [InlineData(@"\newcommand\x[1]{#1}", @"\x{\foo}", LatexErrorKind.UnsupportedCommand, 0, @"\foo")]
    [InlineData(@"\newcommand\x[1]{#1}", @"ab\x{cd}\foo", LatexErrorKind.UnsupportedCommand, 8, @"\foo")]
    [InlineData(@"\newcommand\x[2]{#2#1}", @"\x a\foo", LatexErrorKind.UnsupportedCommand, 0, @"\foo")]
    [InlineData(@"\newcommand\x{a}", @"\x}", LatexErrorKind.UnbalancedGroup, 2, null)]
    [InlineData(@"\newcommand\x{x}", @"\xx", LatexErrorKind.UnsupportedCommand, 0, @"\xx")]
    [InlineData(@"\newcommand\x{}", @"\x", LatexErrorKind.Empty, 2, null)]
    public void ExpansionErrorsPreservePositionAndDetail(string definitions, string source, LatexErrorKind kind, int position, string? detail)
    {
        var error = Assert.Throws<LatexConversionException>(() =>
            OmmlConverter.Convert(new LatexInput(source, MathMode.Display), LatexMacros.Parse(definitions)));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    [Fact]
    public void ExpandedCommandReadsFollowingSourceArguments()
    {
        var result = OmmlConverter.Convert(new LatexInput(@"\x 12", MathMode.Display), LatexMacros.Parse(@"\newcommand\x{\frac}"));
        Assert.Equal("12", string.Concat(result.Descendants(MathNamespace + "t").Select(element => element.Value)));
        Assert.Single(result.Descendants(MathNamespace + "f"));
    }
}
