using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Symbols;

public sealed class ExtensibleArrowTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Math(string body) => Assert.Single(OmmlConverter.Convert(new LatexInput(body, MathMode.Inline)).Descendants(M + "oMath"));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));

    private static void AssertGroup(XElement group, string character, string position)
    {
        Assert.Equal(M + "groupChr", group.Name);
        Assert.Equal(["groupChrPr", "e"], group.Elements().Select(e => e.Name.LocalName));
        var properties = group.Element(M + "groupChrPr")!.Elements().ToArray();
        Assert.Equal(["chr", "pos", "vertJc"], properties.Select(e => e.Name.LocalName));
        Assert.Equal([character, position, position], properties.Select(e => (string?)e.Attribute(M + "val")));
        var content = group.Element(M + "e")!.Elements().ToArray();
        AssertPadding(content.First());
        AssertPadding(content.Last());
    }

    private static void AssertPadding(XElement element)
    {
        Assert.Equal(M + "r", element.Name);
        Assert.Equal("\u2003", Assert.Single(element.Elements(M + "t")).Value);
    }

    [Theory]
    [InlineData(@"\xrightarrow{f}", "→", "f")]
    [InlineData(@"\xleftarrow{f}", "←", "f")]
    [InlineData(@"\xrightarrow[]{f}", "→", "f")]
    [InlineData(@"\xrightarrow{x+1}", "→", "x+1")]
    [InlineData(@"\xrightarrow x", "→", "x")]
    [InlineData(@"\xrightarrow{\frac{a}{b}}", "→", @"\frac{a}{b}")]
    [InlineData(@"\xrightarrow{}", "→", "")]
    [InlineData(@"\xrightarrow[]{}", "→", "")]
    [InlineData(@"\xrightarrow[\!]{f}", "→", "f")]
    public void UpperLabelHasPaddingAndUnwrappedContent(string source, string character, string label)
    {
        var group = Assert.Single(Math(source).Elements());
        AssertGroup(group, character, "bot");
        AssertContent(group.Element(M + "e")!.Elements().Skip(1).Reverse().Skip(1).Reverse(), label);
    }

    private static void AssertContent(System.Collections.Generic.IEnumerable<XElement> actual, string label)
    {
        var expected = new XElement(M + "e", label.Length == 0 ? [] : Math(label).Elements());
        Assert.True(XNode.DeepEquals(expected, new XElement(M + "e", actual)));
    }

    [Theory]
    [InlineData(@"\xrightarrow[n]{f}", "→", "f", "n")]
    [InlineData(@"\xleftarrow[n]{f}", "←", "f", "n")]
    [InlineData(@"\xrightarrow[\frac{a}{b}]{g}", "→", "g", @"\frac{a}{b}")]
    public void BothLabelsUsePhantomOfIdenticalLowerContent(string source, string character, string upper, string lower)
    {
        var limit = Assert.Single(Math(source).Elements());
        Assert.Equal(M + "limLow", limit.Name);
        Assert.Equal(["e", "lim"], limit.Elements().Select(e => e.Name.LocalName));
        var group = Assert.Single(limit.Element(M + "e")!.Elements());
        AssertGroup(group, character, "bot");
        var content = group.Element(M + "e")!.Elements().ToArray();
        Assert.Equal(["r", "eqArr", "r"], content.Select(e => e.Name.LocalName));
        var rows = content[1].Elements().ToArray();
        Assert.Equal(["e", "e"], rows.Select(e => e.Name.LocalName));
        AssertContent(rows[0].Elements(), upper);
        var phantom = Assert.Single(rows[1].Elements());
        Assert.Equal(M + "phant", phantom.Name);
        Assert.Equal(["phantPr", "e"], phantom.Elements().Select(e => e.Name.LocalName));
        var properties = phantom.Element(M + "phantPr")!.Elements().ToArray();
        Assert.Equal(["show", "zeroAsc", "zeroDesc"], properties.Select(e => e.Name.LocalName));
        Assert.Equal(["0", "1", "1"], properties.Select(e => (string?)e.Attribute(M + "val")));
        AssertContent(phantom.Element(M + "e")!.Elements(), lower);
        AssertContent(limit.Element(M + "lim")!.Elements(), lower);
    }

    [Theory]
    [InlineData(@"\xrightarrow[n\to\infty]{}", "→", @"n\to\infty")]
    [InlineData(@"\xleftarrow[n]{}", "←", "n")]
    [InlineData(@"\xrightarrow[n]{\!}", "→", "n")]
    public void LowerLabelOnlyAppearsUnderArrow(string source, string character, string label)
    {
        var group = Assert.Single(Math(source).Elements());
        AssertGroup(group, character, "top");
        Assert.DoesNotContain(group.Descendants(), e => e.Name == M + "limLow" || e.Name == M + "eqArr" || e.Name == M + "phant");
        AssertContent(group.Element(M + "e")!.Elements().Skip(1).Reverse().Skip(1).Reverse(), label);
    }

    [Fact]
    public void SurroundingRunsRemainOutsideArrow()
    {
        var children = Math(@"A\xrightarrow{f}B").Elements().ToArray();
        Assert.Equal(["r", "r", "groupChr", "r", "r"], children.Select(e => e.Name.LocalName));
        Assert.Equal("A", Text(children[0]));
        Assert.Equal("B", Text(children[4]));
        Assert.Equal("\u2004", Text(children[1]));
        Assert.Equal("\u2004", Text(children[3]));
    }

    [Theory]
    [InlineData(@"\xrightarrow{f}", "groupChr")]
    [InlineData(@"\xleftarrow[n]{f}", "limLow")]
    public void ArrowEndsLargeOperatorOperand(string arrow, string element)
    {
        var children = Math(@"\sum_i a_i " + arrow + " b").Elements().ToArray();
        Assert.Equal(["nary", "r", element, "r", "r"], children.Select(e => e.Name.LocalName));
        AssertContent(children[0].Element(M + "e")!.Elements(), "a_i");
        Assert.True(XNode.DeepEquals(Assert.Single(Math(arrow).Elements()), children[2]));
        Assert.Equal("b", Text(children[4]));
        Assert.Equal("\u2004", Text(children[1]));
        Assert.Equal("\u2004", Text(children[3]));
    }

    [Theory]
    [InlineData(@"\xrightarrow", @"\xrightarrow")]
    [InlineData(@"{\xleftarrow}", @"\xleftarrow")]
    [InlineData(@"\xrightarrow[n]", @"\xrightarrow")]
    public void MissingArgumentReportsCommand(string source, string detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => Math(source));
        Assert.Equal(LatexErrorKind.MissingArgument, error.Kind);
        Assert.Equal(detail, error.Detail);
    }

    [Fact]
    public void UnclosedOptionalArgumentMatchesRadicalError()
    {
        var radical = Assert.Throws<LatexConversionException>(() => Math(@"\sqrt[n{x}"));
        var arrow = Assert.Throws<LatexConversionException>(() => Math(@"\xrightarrow[n{f}"));
        Assert.Equal(radical.Kind, arrow.Kind);
    }

    [Theory]
    [InlineData("xrightarrow")]
    [InlineData("xleftarrow")]
    public void ArrowNamesAreReservedForMacros(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\" + command + "}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }
}
