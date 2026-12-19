using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Spacing;

public sealed class PunctuationSpacingTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string source, MathMode mode = MathMode.Display) =>
        OmmlConverter.Convert(new LatexInput(source, mode));
    private static string[] Runs(XElement xml) => [.. xml.Descendants(M + "t").Select(t => t.Value)];

    [Theory] // A1–A4, A8, A17
    [InlineData("a,b", "a|,|\u2009|b")]
    [InlineData("a;b", "a|;|\u2009|b")]
    [InlineData("1,5", "1|,|\u2009|5")]
    [InlineData("1{,}5", "1|,|5")]
    [InlineData("1{.}5", "1.5")]
    [InlineData("f(x,y)", "f|(|x|,|\u2009|y|)", MathMode.Inline)]
    [InlineData(@"\{1,2,\ldots,n\}", "{|1|,|\u2009|2|,|\u2009|…|,|\u2009|n|}")]
    [InlineData(@"\frac{a,b}{c}", "a|,|\u2009|b|c")]
    [InlineData(@"a,\,b", "a|,|\u2009|\u2009|b")]
    [InlineData(@"a,\quad b", "a|,|\u2009|\u2003|b")]
    [InlineData("a,~b", "a|,|\u2009|\u00a0|b")]
    [InlineData(@"a,\!b", "a|,|\u2009|b")]
    [InlineData(@"x\cdotp y", "x|·|y")]
    public void ExpectedRuns(string source, string expected, MathMode mode = MathMode.Display) =>
        Assert.Equal(expected.Split('|'), Runs(Convert(source, mode)));

    [Theory] // A4–A7, A10, A11
    [InlineData("x_{a,b}")]
    [InlineData(@"\scriptstyle a,b")]
    [InlineData(@"\scriptscriptstyle a,b")]
    [InlineData(@"\frac{a,b}{c}", MathMode.Inline)]
    [InlineData("a,")]
    [InlineData("{a,}b")]
    [InlineData(@"\sqrt[a,]{x}")]
    [InlineData("x^{a,}b")]
    [InlineData(@"\begin{pmatrix}a,&b\end{pmatrix}")]
    [InlineData(@"\begin{aligned}a,&b\end{aligned}")]
    [InlineData(@"\left(a,\right)")]
    [InlineData(@"\left(a,\middle|b\right)")]
    [InlineData(@"\sum_i a_i,=b")]
    [InlineData(@"\sin,x")]
    [InlineData(@"\ab(a,)")]
    [InlineData(@"\scriptstyle a,\textstyle b")]
    [InlineData("a{,}b")]
    [InlineData(@"\textcolor{red}{,}b")]
    [InlineData(@"\mathrm{,}b")]
    [InlineData(@"\text{a,b}")]
    public void NoAutomaticSpace(string source, MathMode mode = MathMode.Display) =>
        Assert.DoesNotContain("\u2009", Runs(Convert(source, mode)));

    [Theory] // A1, A12; formatting across color and style changes
    [InlineData("a,b", @"a{,}\,b")]
    [InlineData("a;b", @"a{;}\,b")]
    [InlineData(@"\color{red}a,b", @"\color{red}a{,}\,b")]
    [InlineData(@"\mathbf{a,b}", @"\mathbf{a{,}\,b}")]
    [InlineData(@"\textcolor{blue}{a,b}", @"\textcolor{blue}{a{,}\,b}")]
    [InlineData(@"a,\color{red}b", @"a{,}\,\color{red}b")]
    [InlineData(@"\color{red}a,\color{blue}b", @"\color{red}a{,}\,\color{blue}b")]
    [InlineData(@"\scriptstyle\textstyle a,b", @"\scriptstyle\textstyle a{,}\,b")]
    public void EquivalentToExplicitSpace(string source, string expected) =>
        Assert.True(XNode.DeepEquals(Convert(expected), Convert(source)));

    [Theory] // A9, plus all non-atom items, with and without a following atom
    [InlineData(@"\label{x}")]
    [InlineData(@"\color{red}")]
    [InlineData(@"\color[rgb]{1,0,0}")]
    [InlineData(@"\tag{1}")]
    [InlineData(@"\notag")]
    [InlineData(@"\nonumber")]
    [InlineData(@"\displaystyle")]
    [InlineData(@"\textstyle")]
    [InlineData(@"\scriptstyle")]
    [InlineData(@"\scriptscriptstyle")]
    [InlineData(@"\,")]
    [InlineData(@"\:")]
    [InlineData(@"\;")]
    [InlineData(@"\!")]
    [InlineData(@"\quad")]
    [InlineData(@"\qquad")]
    [InlineData(@"\thinspace")]
    [InlineData(@"\medspace")]
    [InlineData(@"\thickspace")]
    [InlineData(@"\negthinspace")]
    [InlineData(@"\negmedspace")]
    [InlineData(@"\negthickspace")]
    [InlineData(@"\nobreakspace")]
    [InlineData(@"\enspace")]
    [InlineData(@"\ ")]
    [InlineData("~")]
    public void NonAtomsDoNotResolvePendingPunctuation(string item)
    {
        Assert.True(XNode.DeepEquals(Convert(@"a{,}\," + item + " b"), Convert("a," + item + " b")));
        Assert.True(XNode.DeepEquals(Convert("a{,}" + item), Convert("a," + item)));
    }

    [Fact] // A10
    public void SpacePrecedesFollowingStyleBox()
    {
        var xml = Convert(@"a,\scriptstyle b");
        var box = Assert.Single(xml.Descendants(M + "box"));
        Assert.Equal(["a", ",", "\u2009"], box.ElementsBeforeSelf().SelectMany(Runs));
        Assert.Equal(["b"], Runs(box));
    }

    [Fact] // A13
    public void SpaceFollowsScriptedPunctuation()
    {
        var xml = Convert("a,^2b");
        var script = Assert.Single(xml.Descendants(M + "sSup"));
        Assert.Equal([",", "2"], Runs(script));
        Assert.Equal(["\u2009", "b"], script.ElementsAfterSelf().SelectMany(Runs));
    }

    [Theory] // A14
    [InlineData(@"\sin x,y", "oMath")]
    [InlineData(@"\sum_i a_i,b_i", "nary")]
    [InlineData(@"\ab(a,b)", "d")]
    [InlineData(@"\pab{a,b}", "d")]
    public void SpaceIsInOperandList(string source, string container)
    {
        var xml = Convert(source);
        var parent = Assert.Single(xml.Descendants(M + container));
        if (container != "oMath") parent = parent.Element(M + "e")!;
        var comma = Assert.Single(parent.Elements(M + "r"), r => r.Element(M + "t")?.Value == ",");
        Assert.Equal("\u2009", comma.ElementsAfterSelf().First().Element(M + "t")?.Value);
        Assert.Single(xml.Descendants(M + "t"), t => t.Value == "\u2009");
    }

    [Theory] // A15
    [InlineData(@"a\sep b", "a|,|\u2009|b")]
    [InlineData(@"a\dec b", "a|,|b")]
    public void ExpandedNucleusDeterminesPunctuation(string source, string expected)
    {
        var macros = LatexMacros.Parse(@"\newcommand\sep{,}\newcommand\dec{{,}}");
        Assert.Equal(expected.Split('|'), Runs(OmmlConverter.Convert(new LatexInput(source, MathMode.Display), macros)));
    }

    [Fact] // A11, A16
    public void ApproximateConversionPreservesSpacingContract()
    {
        var ordinary = OmmlConverter.ConvertApproximately(new LatexInput(@"a\mathord{,}b", MathMode.Display), LatexMacros.Empty);
        Assert.Equal(["a", ",", "b"], Runs(ordinary.Paragraph));
        var result = OmmlConverter.ConvertApproximately(new LatexInput("f(x,y)", MathMode.Display), LatexMacros.Empty);
        Assert.True(XNode.DeepEquals(Convert("f(x,y)"), result.Paragraph));
        Assert.Equal(["f", "(", "x", ",", "\u2009", "y", ")"], Runs(result.Paragraph));
        Assert.Empty(result.Approximations);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData(@"\phantom{x}")]
    [InlineData(@"\text{}")]
    [InlineData(")")]
    public void EmptyAndInvisibleAtomsStillTriggerSpace(string atom) =>
        Assert.True(XNode.DeepEquals(Convert(@"a{,}\," + atom), Convert("a," + atom)));
}
