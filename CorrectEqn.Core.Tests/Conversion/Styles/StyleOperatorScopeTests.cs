using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Styles;

// A switch to or from display style counts only the large operators set in its target style
// (task 20261217-style-operator-scope).
public sealed class StyleOperatorScopeTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string source, MathMode mode) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static ApproximateConversion Approximate(string source, MathMode mode) => OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual), actual.ToString());

    private static XElement Exact(string source, MathMode mode)
    {
        var xml = Convert(source, mode);
        var approximate = Approximate(source, mode);
        Equal(xml, approximate.Paragraph);
        Assert.Empty(approximate.Approximations);
        return xml;
    }

    private static XElement Box(XElement element)
    {
        Assert.Equal(M + "box", element.Name);
        var content = Assert.Single(element.Elements(M + "e"));
        var size = Assert.Single(content.Elements(M + "argPr").Elements(M + "argSz"));
        Assert.Equal("-1", (string?)size.Attribute(M + "val"));
        return content;
    }

    [Theory] // A1
    [InlineData(@"\textstyle\frac{\sum_i a}{2}", @"\tfrac{\sum_i a}{2}", MathMode.Display)]
    [InlineData(@"\textstyle\binom{\sum_i a}{2}", @"\tbinom{\sum_i a}{2}", MathMode.Display)]
    [InlineData(@"\textstyle\frac{\frac{\sum_i a}{2}}{3}", @"\tfrac{\frac{\sum_i a}{2}}{3}", MathMode.Display)]
    [InlineData(@"{\textstyle\frac{\sum_i a}{2}}+1", @"{\tfrac{\sum_i a}{2}}+1", MathMode.Display)]
    [InlineData(@"\textstyle x^{\sum_i a}", @"x^{\sum_i a}", MathMode.Display)]
    [InlineData(@"\textstyle x_{\sum_i a}", @"x_{\sum_i a}", MathMode.Display)]
    [InlineData(@"\textstyle\sqrt[\sum_i a]{x}", @"\sqrt[\sum_i a]{x}", MathMode.Display)]
    [InlineData(@"\textstyle\underset{\sum_i a}{x}", @"\underset{\sum_i a}{x}", MathMode.Display)]
    [InlineData(@"\textstyle\overset{\sum_i a}{x}", @"\overset{\sum_i a}{x}", MathMode.Display)]
    [InlineData(@"\textstyle\xrightarrow{\sum_i a}", @"\xrightarrow{\sum_i a}", MathMode.Display)]
    [InlineData(@"\textstyle\boxed{\sum_i a}", @"\boxed{\sum_i a}", MathMode.Display)]
    [InlineData(@"\textstyle\begin{aligned}\sum_i a\end{aligned}", @"\begin{aligned}\sum_i a\end{aligned}", MathMode.Display)]
    [InlineData(@"\textstyle\begin{gathered}\sum_i a\end{gathered}", @"\begin{gathered}\sum_i a\end{gathered}", MathMode.Display)]
    [InlineData(@"\textstyle\begin{split}\sum_i a\end{split}", @"\begin{split}\sum_i a\end{split}", MathMode.Display)]
    [InlineData(@"\displaystyle x^{\sum_i a}", @"x^{\sum_i a}", MathMode.Inline)]
    [InlineData(@"\displaystyle\sqrt[\sum_i a]{x}", @"\sqrt[\sum_i a]{x}", MathMode.Inline)]
    [InlineData(@"\displaystyle\begin{matrix}\sum_i a\end{matrix}", @"\begin{matrix}\sum_i a\end{matrix}", MathMode.Inline)]
    [InlineData(@"\frac{\displaystyle x^{\sum_i a}}{2}", @"\frac{x^{\sum_i a}}{2}", MathMode.Display)]
    public void OperatorsWithTheirOwnStyleDoNotCount(string source, string equivalent, MathMode mode) =>
        Equal(Convert(equivalent, mode), Exact(source, mode));

    [Theory] // A2
    [InlineData(@"\textstyle\frac{\int_0^1 f}{2}")]
    [InlineData(@"\textstyle\frac{\prod_i a}{2}")]
    public void FractionPartsKeepTheirBoxes(string source)
    {
        var fraction = Assert.Single(Exact(source, MathMode.Display).Descendants(M + "f"));
        Box(Assert.Single(fraction.Element(M + "num")!.Elements()));
        Box(Assert.Single(fraction.Element(M + "den")!.Elements()));
    }

    [Fact] // A3
    public void ScriptStyleKeepsItsBox()
    {
        var math = Assert.Single(Exact(@"\scriptstyle x^{\sum_i a}", MathMode.Display).Descendants(M + "oMath"));
        var content = Box(Assert.Single(math.Elements()));
        var expected = Assert.Single(Convert(@"x^{\sum_i a}", MathMode.Display).Descendants(M + "oMath"));
        Equal(new XElement(M + "e", expected.Elements()), new XElement(M + "e", content.Elements().Where(e => e.Name != M + "argPr")));
    }

    [Fact] // Inline counterpart of the last A1 row, found by the output comparison
    public void InlineNumeratorKeepsItsBox()
    {
        var fraction = Assert.Single(Exact(@"\frac{\displaystyle x^{\sum_i a}}{2}", MathMode.Inline).Descendants(M + "f"));
        var box = Assert.Single(fraction.Element(M + "num")!.Elements());
        Assert.Equal(M + "box", box.Name);
        Assert.Equal("1", (string?)box.Descendants(M + "argSz").Single().Attribute(M + "val"));
    }

    [Theory] // A4, A5
    [InlineData(@"\textstyle\frac{\displaystyle\sum_i a}{2}", @"\displaystyle", 16, ApproximationKind.StyleSizeOnly, MathMode.Display)]
    [InlineData(@"\textstyle\sideset{}{'}\sum_i a", @"\sideset", 10, ApproximationKind.OperatorSizeNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\sum_i a", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\sqrt{\sum_i a}", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\left(\sum_i a\right)", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\cancel{\sum_i a}", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\frac{\sum_i a}{2}+\sum_j b", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\begin{matrix}\sum_i a\end{matrix}", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\dfrac{\sum_i a}{2}", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\textstyle\frac{\textstyle\sum_i a}{2}", @"\textstyle", 0, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\scriptstyle\frac{\sum_i a}{2}", @"\scriptstyle", 0, ApproximationKind.StyleSizeOnly, MathMode.Display)]
    [InlineData(@"\frac{\displaystyle\sum_i a}{2}", @"\displaystyle", 6, ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\displaystyle\sum_i a", @"\displaystyle", 0, ApproximationKind.StyleNotApplied, MathMode.Inline)]
    [InlineData(@"\displaystyle\frac{\sum_i a}{2}", @"\displaystyle", 0, ApproximationKind.StyleNotApplied, MathMode.Inline)]
    [InlineData(@"\displaystyle\boxed{\sum_i a}", @"\displaystyle", 0, ApproximationKind.StyleNotApplied, MathMode.Inline)]
    public void OperatorsInTheTargetStyleStillCount(string source, string command, int position, ApproximationKind kind, MathMode mode)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(position, error.Position);
        var entry = Assert.Single(Approximate(source, mode).Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(kind, entry.Kind);
    }
}
