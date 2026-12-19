using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Symbols;

public sealed class NullDelimiterTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";

    private static XElement Convert(string source) => OmmlConverter.Convert(new LatexInput(source, MathMode.Display));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));
    private static XElement Child(XElement element, string name) => Assert.Single(element.Elements(M + name));
    private static XElement One(XElement element, string name) => Assert.Single(element.Descendants(M + name));

    private static void Delimiters(XElement delimiter, string beginning, string ending, string? separator = null)
    {
        var properties = Child(delimiter, "dPr");
        Assert.Equal(beginning, (string?)Child(properties, "begChr").Attribute(M + "val"));
        Assert.Equal(ending, (string?)Child(properties, "endChr").Attribute(M + "val"));
        if (separator is null)
            Assert.Empty(properties.Elements(M + "sepChr"));
        else
            Assert.Equal(separator, (string?)Child(properties, "sepChr").Attribute(M + "val"));
    }

    [Theory] // A1, A2
    [InlineData(@"\left. x \right.")]
    [InlineData(@"\left . x \right .")]
    public void NullEndsHaveExplicitEmptyCharacters(string source)
    {
        var equation = Convert(source);
        var delimiter = One(equation, "d");
        Delimiters(delimiter, "", "");
        Assert.Equal("x", Text(Child(delimiter, "e")));
        Assert.Equal("x", Text(equation));
    }

    [Theory] // A3, A4
    [InlineData(@"\left( a \middle. b \right)", "(", ")", "")]
    [InlineData(@"\left. a \middle\vert b \right.", "", "", "|")]
    public void MiddleDelimiterSeparatesOperands(string source, string beginning, string ending, string separator)
    {
        var equation = Convert(source);
        var delimiter = One(equation, "d");
        Delimiters(delimiter, beginning, ending, separator);
        Assert.Equal(["a", "b"], delimiter.Elements(M + "e").Select(Text));
        Assert.Equal("ab", Text(equation));
    }

    [Fact] // A5
    public void EvaluationBarOwnsFractionAndScripts()
    {
        var equation = Convert(@"\left.\frac{a}{b}\right\vert_{0}^{1}");
        var delimiter = One(equation, "d");
        Delimiters(delimiter, "", "|");
        var fraction = Child(Child(delimiter, "e"), "f");
        Assert.Equal("a", Text(Child(fraction, "num")));
        Assert.Equal("b", Text(Child(fraction, "den")));
        var script = One(equation, "sSubSup");
        Assert.Same(delimiter, Assert.Single(Child(script, "e").Elements()));
        Assert.Equal("0", Text(Child(script, "sub")));
        Assert.Equal("1", Text(Child(script, "sup")));
        Assert.Equal("ab01", Text(equation));
    }

    [Theory] // A6
    [InlineData(@"\left.5\right.", "5")]
    [InlineData(@"\left.5.5\right.", "5.5")]
    public void NullDelimiterDoesNotBecomePartOfNumber(string source, string expected)
    {
        var equation = Convert(source);
        var delimiter = One(equation, "d");
        Delimiters(delimiter, "", "");
        Assert.Equal(expected, Text(Child(delimiter, "e")));
        Assert.Equal(expected, Text(equation));
    }

    [Fact] // A7
    public void NullEndsContainNestedVisibleDelimiter()
    {
        var equation = Convert(@"\left. \left( x \right) \right.");
        Assert.Equal(2, equation.Descendants(M + "d").Count());
        var outer = Child(One(equation, "oMath"), "d");
        Delimiters(outer, "", "");
        var inner = Child(Child(outer, "e"), "d");
        Delimiters(inner, "(", ")");
        Assert.Equal("x", Text(Child(inner, "e")));
        Assert.Equal("x", Text(equation));
    }

    [Theory] // A8
    [InlineData(@"\bigl. x \bigr\vert", "x|")]
    [InlineData(@"\Bigl. x \Bigr\vert", "x|")]
    [InlineData(@"\biggl. x \biggr\vert", "x|")]
    [InlineData(@"\Biggl. x \Biggr\vert", "x|")]
    [InlineData(@"\big. x", "x")]
    [InlineData(@"\bigm. x", "x")]
    public void SizedNullDelimiterHasNoVisibleCharacter(string source, string expected)
    {
        var equation = Convert(source);
        Assert.Equal(expected, Text(equation));
        Assert.Empty(equation.Descendants(M + "d"));
    }

    [Fact] // A9
    public void MacroExpansionMatchesExplicitNullDelimiter()
    {
        var macros = LatexMacros.Parse(@"\newcommand\eval[1]{\left.#1\right\vert}");
        var actual = OmmlConverter.Convert(new LatexInput(@"\eval{x}", MathMode.Display), macros);
        Assert.True(XNode.DeepEquals(Convert(@"\left.x\right\vert"), actual));
    }

    [Theory] // A10
    [InlineData(@"\left. x \right.")]
    [InlineData(@"\left( a \middle. b \right)")]
    public void ApproximateConversionMatchesStrictConversion(string source)
    {
        var actual = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Display), LatexMacros.Parse(""));
        Assert.True(XNode.DeepEquals(Convert(source), actual.Paragraph));
    }

    [Fact] // A11
    public void UnclosedNullDelimiterReportsUnbalancedGroup()
    {
        var actual = Assert.Throws<LatexConversionException>(() => Convert(@"\left. x"));
        var expected = Assert.Throws<LatexConversionException>(() => Convert(@"\left( x"));
        Assert.Equal(LatexErrorKind.UnbalancedGroup, actual.Kind);
        Assert.Equal(expected.Position, actual.Position);
    }

    [Theory] // A12
    [InlineData(@"x \right.", @"x \right)")]
    [InlineData(@"x \middle.", @"x \middle\vert")]
    public void UnmatchedNullDelimiterReportsSameErrorAsVisibleDelimiter(string source, string visibleSource)
    {
        var actual = Assert.Throws<LatexConversionException>(() => Convert(source));
        var expected = Assert.Throws<LatexConversionException>(() => Convert(visibleSource));
        Assert.Equal(expected.Kind, actual.Kind);
        Assert.Equal(expected.Position, actual.Position);
        Assert.Equal(expected.Detail, actual.Detail);
    }

    [Fact] // A13
    public void MissingRightDelimiterReportsSameErrorAfterNullLeftDelimiter()
    {
        var actual = Assert.Throws<LatexConversionException>(() => Convert(@"\left. x \right"));
        var expected = Assert.Throws<LatexConversionException>(() => Convert(@"\left( x \right"));
        Assert.Equal(expected.Kind, actual.Kind);
        Assert.Equal(expected.Position, actual.Position);
    }
}
