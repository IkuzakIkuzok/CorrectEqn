using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class NestedFractionTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static ApproximateConversion Approximate(string source, MathMode mode = MathMode.Display) => OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual), actual.ToString());
    private static string[] Sizes(XElement xml) => [.. xml.Descendants(M + "argSz").Select(e => (string)e.Attribute(M + "val")!)];
    private static XElement Exact(string source, MathMode mode = MathMode.Display)
    {
        var xml = Convert(source, mode);
        var approximate = Approximate(source, mode);
        Equal(xml, approximate.Paragraph);
        Assert.Empty(approximate.Approximations);
        return xml;
    }
    private static XElement PartBox(XElement part)
    {
        var box = Assert.Single(part.Elements());
        Assert.Equal(M + "box", box.Name);
        var content = Assert.Single(box.Elements(M + "e"));
        Assert.Equal(M + "e", content.Name);
        var properties = content.Elements().First();
        Assert.Equal(M + "argPr", properties.Name);
        var size = Assert.Single(properties.Elements());
        Assert.Equal(M + "argSz", size.Name);
        Assert.Equal("-1", (string?)size.Attribute(M + "val"));
        return box;
    }
    private static XElement Unbox(XElement xml)
    {
        var result = new XElement(xml);
        foreach (var box in result.Descendants(M + "box").Reverse().ToArray())
            box.ReplaceWith([.. box.Element(M + "e")!.Elements().Where(e => e.Name != M + "argPr")]);
        return result;
    }

    [Theory] // A1-A3, A5-A6
    [InlineData(@"\frac{1}{1+\frac{1}{x}}", 1)]
    [InlineData(@"\frac{1}{1+\frac{1}{1+\frac{1}{x}}}", 1)]
    [InlineData(@"\begin{pmatrix}\frac{1}{x}&b\end{pmatrix}", 0)]
    [InlineData(@"\begin{cases}\frac{1}{x}\end{cases}", 0)]
    [InlineData(@"\begin{array}{c}\frac{1}{x}\end{array}", 0)]
    [InlineData(@"\frac{1}{\binom{a}{b}}", 1)]
    [InlineData(@"\frac{1}{\left(\frac{1}{x}\right)}", 1)]
    [InlineData(@"\frac{1}{\sqrt{\frac{1}{x}}}", 1)]
    [InlineData(@"\dfrac{1}{1+\frac{1}{x}}", 1)]
    [InlineData(@"\cfrac{1}{1+\frac{1}{x}}", 1)]
    [InlineData(@"\tfrac{1}{2}", 0)]
    [InlineData(@"\tbinom{a}{b}", 0)]
    [InlineData(@"\tfrac{\sum_i a}{2}", 0)]
    [InlineData(@"\textstyle\frac{1}{2}", 0)]
    [InlineData(@"\textstyle\binom ab", 0)]
    [InlineData(@"\frac{1}{\tfrac{1}{x}}", 1)]
    [InlineData(@"\frac{1}{\color{red}\frac{1}{x}}", 1)]
    public void TextStyleFractionsHaveOnlyTheirOwnPartBoxes(string source, int boxedIndex)
    {
        var xml = Exact(source);
        Assert.Equal(["-1", "-1"], Sizes(xml));
        var fractions = xml.Descendants(M + "f").ToArray();
        for (var i = 0; i < fractions.Length; i++)
        {
            foreach (var name in new[] { "num", "den" })
            {
                var part = fractions[i].Element(M + name)!;
                if (i == boxedIndex) PartBox(part);
                else Assert.Empty(part.Elements(M + "box"));
            }
        }
        var fraction = fractions[boxedIndex];
        if (source.Contains("binom"))
        {
            Assert.Equal("noBar", (string?)fraction.Element(M + "fPr")!.Element(M + "type")!.Attribute(M + "val"));
            Assert.Contains(fraction.Ancestors(), e => e.Name == M + "d");
        }
        // Display-style spellings supply the original full-size structure without part boxes.
        var baseline = source.Replace(@"\textstyle", "").Replace(@"\tfrac", @"\dfrac").Replace(@"\tbinom", @"\dbinom")
            .Replace(@"\frac", @"\dfrac").Replace(@"\binom", @"\dbinom");
        Equal(Unbox(Convert(baseline)), Unbox(xml));
    }

    [Fact] // A4
    public void EmptyPartHasNoBox()
    {
        var xml = Exact(@"\frac{\frac{}{x}}{2}");
        Assert.Equal(["-1"], Sizes(xml));
        var inner = xml.Descendants(M + "f").Last();
        Assert.Empty(inner.Element(M + "num")!.Nodes());
        PartBox(inner.Element(M + "den")!);
        Equal(Convert(@"\frac{\dfrac{}{x}}{2}"), Unbox(xml));
    }

    [Fact] // A8
    public void StyleSwitchBoxIsInsidePartBox()
    {
        var xml = Exact(@"\frac{1}{\frac{\displaystyle a}{x}}");
        Assert.Equal(["-1", "1", "-1"], Sizes(xml));
        var inner = xml.Descendants(M + "f").Last();
        var numeratorBox = PartBox(inner.Element(M + "num")!);
        PartBox(inner.Element(M + "den")!);
        var styleBox = Assert.Single(numeratorBox.Descendants(M + "box"));
        Assert.Equal("1", Assert.Single(Sizes(styleBox)));
        Equal(Convert(@"\frac{1}{\dfrac{a}{x}}"), Unbox(xml));
    }

    [Theory] // A7, A9, A11
    [InlineData(@"\textstyle\frac{\sum_i a}{2}", @"\textstyle", 0, ApproximationKind.StyleNotApplied, "-1,-1", MathMode.Display)]
    [InlineData(@"\frac{1}{\frac{\displaystyle\sum_i a}{x}}", @"\displaystyle", 15, ApproximationKind.StyleSizeOnly, "-1,1,-1", MathMode.Display)]
    [InlineData(@"\textstyle\sum_i a", @"\textstyle", 0, ApproximationKind.StyleNotApplied, "", MathMode.Display)]
    [InlineData(@"\displaystyle\frac{1}{\frac{1}{x}}", @"\displaystyle", 0, ApproximationKind.StyleNotApplied, "", MathMode.Inline)]
    public void IrreproducibleScopesKeepTheirDiagnostics(string source, string command, int position, ApproximationKind kind, string sizes, MathMode mode)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(position, error.Position);
        var result = Approximate(source, mode);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(command, entry.Original);
        Assert.Equal("", entry.Replacement);
        Assert.Equal(kind, entry.Kind);
        Assert.Equal(sizes == "" ? [] : sizes.Split(','), Sizes(result.Paragraph));
        if (sizes != "")
        {
            var fraction = result.Paragraph.Descendants(M + "f").Last();
            var numeratorBox = PartBox(fraction.Element(M + "num")!);
            PartBox(fraction.Element(M + "den")!);
            if (kind == ApproximationKind.StyleSizeOnly)
                Assert.Equal("1", Assert.Single(Sizes(Assert.Single(numeratorBox.Descendants(M + "box")))));
        }
    }

    [Theory] // A6, A10-A11
    [InlineData(@"\textstyle\dfrac{1}{2}", MathMode.Display)]
    [InlineData(@"\frac{1}{\cfrac{1}{x}}", MathMode.Display)]
    [InlineData(@"\frac{1}{\sfrac{1}{x}}", MathMode.Display)]
    [InlineData(@"x_{\frac{1}{x}}", MathMode.Display)]
    [InlineData(@"\begin{aligned}\frac{1}{x}\end{aligned}", MathMode.Display)]
    [InlineData(@"\frac{\begin{aligned}\frac{1}{x}\end{aligned}}{2}", MathMode.Display)]
    [InlineData(@"\frac{1}{1+\frac{1}{x}}", MathMode.Inline)]
    [InlineData(@"\begin{pmatrix}\frac{1}{x}\end{pmatrix}", MathMode.Inline)]
    [InlineData(@"\tfrac{1}{2}", MathMode.Inline)]
    public void OtherContextsRemainUnboxed(string source, MathMode mode) => Assert.Empty(Sizes(Exact(source, mode)));
}
