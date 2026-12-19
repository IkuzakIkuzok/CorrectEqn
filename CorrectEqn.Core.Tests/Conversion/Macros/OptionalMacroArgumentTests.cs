using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Macros;

public sealed class OptionalMacroArgumentTests
{
    private const string TextDefinitions = @"\newcommand{\foo}[2][D]{\text{(#1|#2)}}\newcommand{\q}[1][D]{\text{<#1>}}";

    private static void AssertExpansion(string definitions, string source, string expected) =>
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(new LatexInput(expected, MathMode.Display)),
            OmmlConverter.Convert(new LatexInput(source, MathMode.Display), LatexMacros.Parse(definitions))));

    [Theory]
    [InlineData(@"\foo{a}", @"\text{(D|a)}")]
    [InlineData(@"\foo[x]{a}", @"\text{(x|a)}")]
    [InlineData(@"\foo [x] {a}", @"\text{(x|a)}")]
    [InlineData("\\foo\n[x]{a}", @"\text{(x|a)}")]
    [InlineData("\\foo%c\n[x]{a}", @"\text{(x|a)}")]
    [InlineData(@"\foo[x] a", @"\text{(x|a)}")]
    [InlineData(@"\foo[{a]b}]{c}", @"\text{(a]b|c)}")]
    [InlineData(@"\foo[[a]]{c}", @"\text{([a|])}{c}")]
    [InlineData(@"\foo[]{a}", @"\text{(|a)}")]
    [InlineData(@"\foo[ {x}]{a}", @"\text{( {x}|a)}")]
    [InlineData(@"\foo[{x}{y}]{a}", @"\text{({x}{y}|a)}")]
    [InlineData(@"\foo[{x}]{a}", @"\text{(x|a)}")]
    [InlineData(@"\foo b", @"\text{(D|b)}")]
    [InlineData(@"\q[x]", @"\text{<x>}")]
    [InlineData(@"\q x", @"\text{<D>}x")]
    [InlineData(@"\q[{x} ]", @"\text{<{x} >}")]
    [InlineData(@"\q", @"\text{<D>}")]
    [InlineData(@"\q[{{x}}]", @"\text{<{x}>}")]
    public void CallsMatchLatex(string source, string expected) => AssertExpansion(TextDefinitions, source, expected);

    [Theory]
    [InlineData(@"\newcommand{\x}[1][{a]b}]{\text{<#1>}}", @"\x", @"\text{<a]b>}")]
    [InlineData(@"\newcommand{\x}[1][]{\text{<#1>}}", @"\x", @"\text{<>}")]
    [InlineData(@"\newcommand{\x}[1][{x}]{\text{<#1>}}", @"\x", @"\text{<x>}")]
    [InlineData(@"\newcommand{\x}[1][ {x}]{\text{<#1>}}", @"\x", @"\text{< {x}>}")]
    [InlineData(@"\newcommand{\x}[2] [ D ]{\text{(#1|#2)}}", @"\x{a}", @"\text{( D |a)}")]
    [InlineData(@"\newcommand{\x}[1][{x}{y}]{\text{<#1>}}", @"\x", @"\text{<{x}{y}>}")]
    [InlineData(@"\newcommand{\x}[1][{x} ]{\text{<#1>}}", @"\x", @"\text{<{x} >}")]
    [InlineData(@"\newcommand{\foo}{z}\renewcommand*\foo[2][D]{(#1|#2)}", @"\foo{a}", "(D|a)")]
    [InlineData(@"\newcommand*{\y}[1][d]{<#1>}", @"\y", "<d>")]
    [InlineData(@"\newcommand\w[1][d]{<#1>}", @"\w[e]", "<e>")]
    [InlineData(@"\newcommand{\x}[2][a]{#1#2}", @"\x{b}", "ab")]
    [InlineData(@"\newcommand{\x}[9][a]{#1#2#3#4#5#6#7#8#9}", @"\x bcdefghi", "abcdefghi")]
    [InlineData(@"\newcommand{\f}[1]{\text{<#1>}}", @"\f[x]", @"\text{<[>}x]")]
    [InlineData(@"\newcommand{\vb}[2][\mathbf]{#1{#2}}", @"\vb{x}", @"\mathbf{x}")]
    [InlineData(@"\newcommand{\vb}[2][\mathbf]{#1{#2}}", @"\vb[\mathit]{x}", @"\mathit{x}")]
    [InlineData(@"\newcommand{\sn}[1][n]{S_{#1}}", @"\sn{[}0,1)", @"S_n{[}0,1)")]
    public void DefinitionsAndCompatibilityMatchLatex(string definitions, string source, string expected) =>
        AssertExpansion(definitions, source, expected);

    [Theory]
    [InlineData(@"\fa[\qa]{\qa[y]}", "(<D>|<y>)")]
    [InlineData(@"\pa", "<D>")]
    public void ArgumentsAndDefaultsExpandNestedMacros(string source, string expected) =>
        AssertExpansion(@"\newcommand{\fa}[2][D]{(#1|#2)}\newcommand{\qa}[1][D]{<#1>}\newcommand{\pa}[1][\qa]{#1}", source, expected);

    [Theory]
    [InlineData(@"\newcommand{\x}[1][a{]{}", null)]
    [InlineData(@"\newcommand{\x}[1][#1]{}", "#")]
    [InlineData(@"\newcommand{\x}[1][a", null)]
    [InlineData(@"\newcommand{\x}[1][a}]{}", "}]")]
    [InlineData(@"\newcommand{\x}[1][{#1}]{}", "#")]
    [InlineData(@"\newcommand{\x}[D]{}", "D")]
    [InlineData(@"\DeclareMathOperator{\x}[1][D]{x}", "[1]")]
    public void InvalidDefinitionsReportOffendingPosition(string definitions, string? offending)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(definitions));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        Assert.Equal(offending is null ? definitions.Length : definitions.LastIndexOf(offending, System.StringComparison.Ordinal), error.Position);
    }

    [Theory]
    [InlineData(@"\foo[x", 4)]
    [InlineData(@"{\foo[a}]{b}", 5)]
    [InlineData(@"a+\foo[x", 6)]
    [InlineData(@"\foo[{x]", 4)]
    public void UnclosedArgumentsReportOpeningBracket(string source, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() =>
            OmmlConverter.Convert(new LatexInput(source, MathMode.Display), LatexMacros.Parse(TextDefinitions)));
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, error.Kind);
        Assert.Equal(@"\foo", error.Detail);
        Assert.Equal(position, error.Position);
    }

    [Fact]
    public void ExpandedOpeningBracketReportsOriginalCallPosition()
    {
        var macros = LatexMacros.Parse(TextDefinitions + @"\newcommand{\bad}{\foo[x}");
        var error = Assert.Throws<LatexConversionException>(() =>
            OmmlConverter.Convert(new LatexInput(@"a+\bad", MathMode.Display), macros));
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, error.Kind);
        Assert.Equal(@"\foo", error.Detail);
        Assert.Equal(2, error.Position);
    }

    [Fact]
    public void ApproximateConversionReportsUnclosedOptionalArgument()
    {
        var error = Assert.Throws<LatexConversionException>(() =>
            OmmlConverter.ConvertApproximately(new LatexInput(@"\q[x", MathMode.Display), LatexMacros.Parse(TextDefinitions)));
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, error.Kind);
        Assert.Equal(@"\q", error.Detail);
        Assert.Equal(2, error.Position);
    }

    [Theory]
    [InlineData(@"\foo", 0)]
    [InlineData(@"\foo[x]", 0)]
    [InlineData(@"{\foo[x]}", 1)]
    public void MissingMandatoryArgumentsAreUnchanged(string source, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() =>
            OmmlConverter.Convert(new LatexInput(source, MathMode.Display), LatexMacros.Parse(TextDefinitions)));
        Assert.Equal(LatexErrorKind.MissingArgument, error.Kind);
        Assert.Equal(@"\foo", error.Detail);
        Assert.Equal(position, error.Position);
    }

    [Fact]
    public void RecursiveDefaultHitsExpansionLimit()
    {
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(@"\r", MathMode.Display),
            LatexMacros.Parse(@"\newcommand{\r}[1][\r]{#1}")));
        Assert.Equal(LatexErrorKind.MacroExpansionLimit, error.Kind);
    }

    [Theory]
    [InlineData(@"\x")]
    [InlineData(@"\x[a]")]
    public void OptionalCallsCountOnceTowardExpansionLimit(string call)
    {
        const string definitions = @"\newcommand{\x}[1][a]{#1}";
        var source = string.Concat(Enumerable.Repeat(call, 1000));
        AssertExpansion(definitions, source, new string('a', 1000));
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(source + call, MathMode.Display),
            LatexMacros.Parse(definitions)));
        Assert.Equal(LatexErrorKind.MacroExpansionLimit, error.Kind);
        Assert.Equal(source.Length, error.Position);
    }
}
