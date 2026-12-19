using CorrectEqn.Core.Latex;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Macros;

public sealed class MacroDefinitionErrorTests
{
    [Theory]
    [InlineData("x", 0)]
    [InlineData(@"\def\x{y}", 0)]
    [InlineData(@"\newcommand", 11)]
    [InlineData(@"\newcommand*", 12)]
    [InlineData(@"\newcommand{\x}", 15)]
    [InlineData(@"\DeclareMathOperator*\x{y}", 21)]
    [InlineData(@"\DeclareMathOperator*", 21)]
    [InlineData(@"\DeclareMathOperator**{\x}{y}", 21)]
    [InlineData(@"\DeclareMathOperator*{x}{y}", 22)]
    [InlineData(@"\DeclareMathOperator*{\x}[1]{y}", 25)]
    [InlineData(@"\DeclareMathOperator*{\x}y", 25)]
    [InlineData(@"\DeclareMathOperator*{\x}", 25)]
    [InlineData(@"\DeclareMathOperator*{\sum}{y}", 0)]
    [InlineData(@"\newcommand\x{a}\DeclareMathOperator*{\x}{b}", 16)]
    [InlineData(@"\DeclareMathOperator\x{y}", 20)]
    [InlineData(@"\newcommand{x}{y}", 12)]
    [InlineData(@"\newcommand{\x y}{z}", 15)]
    [InlineData(@"\newcommand\x{a}\newcommand\x{b}", 16)]
    [InlineData(@"\newcommand\x{a}\DeclareMathOperator{\x}{b}", 16)]
    [InlineData(@"\renewcommand*{\x}[1]{y}\newcommand{\x}{z}", 24)]
    [InlineData(@"\newcommand{\alpha}{x}", 0)]
    [InlineData(@"\newcommand{\x}[0]{y}", 16)]
    [InlineData(@"\newcommand{\x}[10]{y}", 17)]
    [InlineData(@"\newcommand{\x}[a]{y}", 16)]
    [InlineData(@"\newcommand{\x}[1}{y}", 17)]
    [InlineData(@"\newcommand{\x}[1]", 18)]
    [InlineData(@"\newcommand{\x}y", 15)]
    [InlineData(@"\newcommand{\x}*{y}", 15)]
    [InlineData(@"\newcommand{\x}{{y}", 19)]
    [InlineData(@"\newcommand{\x}{#", 16)]
    [InlineData(@"\newcommand{\x}{#}", 16)]
    [InlineData(@"\newcommand{\x}{#1}", 16)]
    [InlineData(@"\newcommand{\x}[1]{#2}", 19)]
    [InlineData(@"\newcommand{\x}[1]{#0}", 19)]
    [InlineData(@"\newcommand{\x}[1]{#a}", 19)]
    [InlineData(@"\newcommand\x[1]{##1}", 17)]
    [InlineData(@"\newcommand{\x}{a}\foo", 18)]
    [InlineData(@"\newcommand\x[1]{#1}junk", 20)]
    [InlineData(@"\newcommand{\x}{y}}", 18)]
    [InlineData(@"\newcommand{\x}[1][d", 20)]
    public void InvalidDefinitionsReportExactPosition(string definitions, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(definitions));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        Assert.Equal(position, error.Position);
    }

    [Theory]
    [InlineData(@"\renewcommand{\alpha}{x}", @"\alpha", "x")]
    [InlineData(@"\newcommand{\x}[1] [d]{#1}", @"\x", "d")]
    [InlineData(@"\newcommand*\x[2]{#2#1}", @"\x ab", "ba")]
    [InlineData(@"\DeclareMathOperator{\x}{op}\renewcommand{\x}{y}", @"\x", "y")]
    public void AcceptedDefinitionsMatchExplicitBody(string definitions, string source, string expected)
    {
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(new LatexInput(expected, MathMode.Display)),
            OmmlConverter.Convert(new LatexInput(source, MathMode.Display), LatexMacros.Parse(definitions))));
    }
}
