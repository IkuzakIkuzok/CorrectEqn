using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class LeafCommandTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string body, MathMode mode = MathMode.Inline) =>
        OmmlConverter.Convert(new LatexInput(body, mode));
    private static ApproximateConversion Approximate(string body) =>
        OmmlConverter.ConvertApproximately(new LatexInput(body, MathMode.Inline), LatexMacros.Empty);
    private static string Text(XElement node) => string.Concat(node.Descendants(M + "t").Select(t => t.Value));
    private static void Matches(string body, XElement actual) => Assert.True(XNode.DeepEquals(Convert(body), actual));

    [Theory]
    [InlineData(@"\sfrac{1}{2}", "1", "2", MathMode.Inline)]
    [InlineData(@"\sfrac{1}{2}", "1", "2", MathMode.Display)]
    [InlineData(@"\nicefrac{a+b}{c}", "a+b", "c", MathMode.Inline)]
    [InlineData(@"\sfrac12", "1", "2", MathMode.Inline)]
    [InlineData(@"\sfrac{}{}", "", "", MathMode.Inline)]
    public void SkewedFractions(string body, string numerator, string denominator, MathMode mode)
    {
        var fraction = Assert.Single(Convert(body, mode).Descendants(M + "f"));
        Assert.Equal(["fPr", "num", "den"], fraction.Elements().Select(e => e.Name.LocalName));
        Assert.Equal("skw", (string?)fraction.Element(M + "fPr")!.Element(M + "type")!.Attribute(M + "val"));
        Assert.Equal(numerator, Text(fraction.Element(M + "num")!));
        Assert.Equal(denominator, Text(fraction.Element(M + "den")!));
    }

    [Theory]
    [InlineData(@"\smash{x}", "zeroAsc,zeroDesc", "x")]
    [InlineData(@"\smash[t]{x}", "zeroAsc", "x")]
    [InlineData(@"\smash[ t ]{x}", "zeroAsc", "x")]
    [InlineData(@"\smash[b]{x}", "zeroDesc", "x")]
    [InlineData(@"\mathrlap{abc}d", "zeroWid", "abc")]
    public void ShownPhantoms(string body, string properties, string content)
    {
        var xml = Convert(body);
        var phantom = Assert.Single(xml.Descendants(M + "phant"));
        Assert.Equal(["phantPr", "e"], phantom.Elements().Select(e => e.Name.LocalName));
        var values = phantom.Element(M + "phantPr")!.Elements().ToArray();
        Assert.Equal(properties.Split(','), values.Select(e => e.Name.LocalName));
        Assert.All(values, e => Assert.Equal("1", (string?)e.Attribute(M + "val")));
        Assert.Equal(content, Text(phantom.Element(M + "e")!));
        if (body.EndsWith("d"))
            Assert.Equal("d", Text(Assert.Single(phantom.ElementsAfterSelf())));
    }

    [Fact]
    public void DefaultSmashAndExactOverlap()
    {
        Matches(@"\smash{x}", Convert(@"\smash[tb]{x}"));
        var result = Approximate(@"\mathrlap{x}");
        Matches(@"\mathrlap{x}", result.Paragraph);
        Assert.Empty(result.Approximations);
    }

    [Theory]
    [InlineData(@"\smash[x]{y}", @"\smash[x]")]
    [InlineData(@"\smash[]{y}", @"\smash[]")]
    [InlineData(@"\smash[ bt ]{y}", @"\smash[bt]")]
    public void InvalidSmashOptions(string body, string detail)
    {
        var strict = Assert.Throws<LatexConversionException>(() => Convert(body));
        var approximate = Assert.Throws<LatexConversionException>(() => Approximate(body));
        foreach (var error in new[] { strict, approximate })
        {
            Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
            Assert.Equal(detail, error.Detail);
        }
    }

    [Theory]
    [InlineData(@"\overbracket", "\u23B4", "top", "bot")] // TOP SQUARE BRACKET
    [InlineData(@"\underbracket", "\u23B5", "bot", "top")] // BOTTOM SQUARE BRACKET
    [InlineData(@"\overparen", "\u23DC", "top", "bot")] // TOP PARENTHESIS
    [InlineData(@"\underparen", "\u23DD", "bot", "top")] // BOTTOM PARENTHESIS
    public void GroupCharactersAndLabels(string command, string character, string position, string justification)
    {
        var group = Assert.Single(Convert(command + "{a}").Descendants(M + "groupChr"));
        var properties = group.Element(M + "groupChrPr")!.Elements().ToArray();
        Assert.Equal(["chr", "pos", "vertJc"], properties.Select(e => e.Name.LocalName));
        Assert.Equal([character, position, justification], properties.Select(e => (string?)e.Attribute(M + "val")));
        Assert.Equal("a", Text(group.Element(M + "e")!));
        var upper = position == "top";
        var labeled = Convert(command + "{a}" + (upper ? "^{n}" : "_{n}"));
        var limit = Assert.Single(labeled.Descendants(M + (upper ? "limUpp" : "limLow")));
        Assert.True(XNode.DeepEquals(group, Assert.Single(limit.Element(M + "e")!.Elements())));
        Assert.Equal("n", Text(limit.Element(M + "lim")!));
    }

    [Fact]
    public void OppositeScriptIsOrdinary()
    {
        var xml = Convert(@"\overbracket{a}_{n}");
        var script = Assert.Single(xml.Descendants(M + "sSub"));
        Assert.Equal(M + "groupChr", Assert.Single(script.Element(M + "e")!.Elements()).Name);
        Assert.Equal("n", Text(script.Element(M + "sub")!));
        Assert.Empty(xml.Descendants(M + "limLow"));
    }

    [Theory]
    [InlineData("14", "6")]
    [InlineData("", "6")]
    [InlineData("14", "")]
    public void Prescripts(string superscript, string subscript)
    {
        var xml = Convert(@"\prescript{" + superscript + "}{" + subscript + "}{C}");
        var script = Assert.Single(xml.Descendants(M + "sPre"));
        Assert.Equal(["sub", "sup", "e"], script.Elements().Select(e => e.Name.LocalName));
        Assert.Equal(subscript, Text(script.Element(M + "sub")!));
        Assert.Equal(superscript, Text(script.Element(M + "sup")!));
        Assert.Equal("C", Text(script.Element(M + "e")!));
        if (superscript == "") Assert.Empty(script.Element(M + "sup")!.Nodes());
        if (subscript == "") Assert.Empty(script.Element(M + "sub")!.Nodes());
    }

    [Fact]
    public void PostscriptWrapsPrescript()
    {
        var script = Assert.Single(Convert(@"\prescript{14}{6}{C}^{2+}").Descendants(M + "sSup"));
        Assert.Equal(M + "sPre", Assert.Single(script.Element(M + "e")!.Elements()).Name);
        Assert.Equal("2+", Text(script.Element(M + "sup")!));
    }

    [Theory]
    [InlineData(@"\sfrac{1}")]
    [InlineData(@"\prescript{14}{6}")]
    [InlineData(@"\overparen")]
    public void MissingArguments(string body) =>
        Assert.Equal(LatexErrorKind.MissingArgument, Assert.Throws<LatexConversionException>(() => Convert(body)).Kind);

    [Theory]
    [InlineData(@"\sfrac[x]{1}{2}", @"\sfrac{1}{2}", @"\sfrac", @"\sfrac[…]{a}[…]{b}", @"\sfrac{a}{b}")]
    [InlineData(@"\sfrac{1}[/]{2}", @"\sfrac{1}{2}", @"\sfrac", @"\sfrac[…]{a}[…]{b}", @"\sfrac{a}{b}")]
    [InlineData(@"\sfrac[x]{1}[/]{2}", @"\sfrac{1}{2}", @"\sfrac", @"\sfrac[…]{a}[…]{b}", @"\sfrac{a}{b}")]
    [InlineData(@"\nicefrac[\mathrm]{1}{2}", @"\nicefrac{1}{2}", @"\nicefrac", @"\nicefrac[…]{a}{b}", @"\nicefrac{a}{b}")]
    [InlineData(@"\overbracket[1pt]{a}", @"\overbracket{a}", @"\overbracket", @"\overbracket[…][…]{x}", @"\overbracket{x}")]
    [InlineData(@"\underbracket[1pt][2pt]{a}", @"\underbracket{a}", @"\underbracket", @"\underbracket[…][…]{x}", @"\underbracket{x}")]
    [InlineData(@"\overbracket[{]}]{a}", @"\overbracket{a}", @"\overbracket", @"\overbracket[…][…]{x}", @"\overbracket{x}")]
    [InlineData("\\sfrac % comment\n[x]{1} % comment\n[/]{2}", @"\sfrac{1}{2}", @"\sfrac", @"\sfrac[…]{a}[…]{b}", @"\sfrac{a}{b}")]
    [InlineData(@"\mathrlap[\scriptstyle]{x}", @"\mathrlap{x}", @"\mathrlap", @"\mathrlap[…]{x}", @"\mathrlap{x}")]
    [InlineData(@"\mathrlap[\textstyle]{x}", @"\mathrlap{x}", @"\mathrlap", @"\mathrlap[…]{x}", @"\mathrlap{x}")]
    [InlineData(@"\mathrlap[\displaystyle]{x}", @"\mathrlap{x}", @"\mathrlap", @"\mathrlap[…]{x}", @"\mathrlap{x}")]
    [InlineData(@"\mathllap[\scriptstyle]{x}", "{x}", @"\mathllap", @"\mathllap{x}", "x")]
    [InlineData(@"\mathclap[\displaystyle]{x}", "{x}", @"\mathclap", @"\mathclap{x}", "x")]
    public void OptionApproximations(string body, string expected, string command, string original, string replacement)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert("a" + body));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(1, error.Position);
        var result = Approximate(body);
        Matches(expected, result.Paragraph);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(original, entry.Original);
        Assert.Equal(replacement, entry.Replacement);
        if (command is @"\mathllap" or @"\mathclap")
        {
            var plain = Approximate(command + "{x}");
            Assert.True(XNode.DeepEquals(plain.Paragraph, result.Paragraph));
            Assert.Equal(Assert.Single(plain.Approximations), entry);
        }
    }

    [Theory]
    [InlineData(@"\smash[t")]
    [InlineData(@"\overbracket[1pt{a}")]
    [InlineData(@"\sfrac[x")]
    [InlineData(@"\sfrac{1}[/")]
    [InlineData(@"\nicefrac[x")]
    [InlineData(@"\underbracket[x][y")]
    [InlineData(@"\mathrlap[\scriptstyle{x}")]
    public void UnclosedOptions(string body)
    {
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, Assert.Throws<LatexConversionException>(() => Convert(body)).Kind);
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, Assert.Throws<LatexConversionException>(() => Approximate(body)).Kind);
    }

    [Fact]
    public void UnclosedMacroOption() =>
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument,
            Assert.Throws<LatexConversionException>(() => Approximate(@"\mathclap[\scriptstyle{x}")).Kind);

    [Fact]
    public void OptionsAreRecordedOnce() =>
        Assert.Equal(@"\overbracket", Assert.Single(Approximate(@"\overbracket[1pt]{a}\overbracket[2pt]{b}").Approximations).Command);

    [Theory]
    [InlineData(@"\color{red!50}x\sfrac[x]{1}{2}", @"\color", @"\sfrac")]
    [InlineData(@"\sfrac[x]{1}{2}\color{red!50}x", @"\sfrac", @"\color")]
    public void OptionAndColorOrder(string body, string first, string second) =>
        Assert.Equal([first, second], Approximate(body).Approximations.Select(e => e.Command));

    [Theory]
    [InlineData(@"\sfrac")]
    [InlineData(@"\nicefrac")]
    [InlineData(@"\smash")]
    [InlineData(@"\mathrlap")]
    [InlineData(@"\overbracket")]
    [InlineData(@"\underbracket")]
    [InlineData(@"\overparen")]
    [InlineData(@"\underparen")]
    [InlineData(@"\prescript")]
    public void BuiltInNamesAndOverrides(string command)
    {
        var expected = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\frac}{x}"));
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{" + command + "}{x}"));
        Assert.Equal(expected.Kind, error.Kind);
        var macros = LatexMacros.Parse(@"\renewcommand{" + command + "}{x}");
        Matches("x", OmmlConverter.Convert(new LatexInput(command, MathMode.Inline), macros));
    }
}
