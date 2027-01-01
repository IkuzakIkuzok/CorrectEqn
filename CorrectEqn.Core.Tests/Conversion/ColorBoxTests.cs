using CorrectEqn.Core.Writing;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class ColorBoxTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;

    private static XElement Convert(string source, MathMode mode = MathMode.Inline) =>
        Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode)).Descendants(M + "oMath"));

    private static void AssertXml(XElement expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(expected, actual), $"Expected {expected}\nActual {actual}");

    private static void AssertRed(XElement element) =>
        Assert.Equal("FF0000", (string?)element.Element(W + "rPr")?.Element(W + "color")?.Attribute(W + "val"));

    [Theory] // C1
    [InlineData("a:b")]
    [InlineData("x:=y")]
    [InlineData("x:-1")]
    [InlineData("a!b")]
    [InlineData("n!")]
    [InlineData(@"a\triangle b")]
    [InlineData(@"a\And b")]
    [InlineData(@"\scriptstyle a")]
    [InlineData(@"a\scriptstyle b")]
    [InlineData("x^{a:b}", "sSup")]
    [InlineData(@"\frac{a:b}{c}", "f")]
    [InlineData(@"\mathbf{a:b}")]
    [InlineData(@"\begin{aligned}a&:b\end{aligned}", "eqArr", MathMode.Display)]
    [InlineData(@"\begin{aligned}a\&b&=c\end{aligned}", "eqArr", MathMode.Display)]
    [InlineData(@"\begin{aligned}a\#b&=c\end{aligned}", "eqArr", MathMode.Display)]
    public void BothSpellingsColorRunsAndStructuresButLeaveBoxesUncolored(string body, string? structure = null,
        MathMode mode = MathMode.Inline)
    {
        var math = Convert(@"\textcolor{red}{" + body + "}", mode);
        AssertXml(Convert(@"\color{red}" + body, mode), math);
        Assert.NotEmpty(math.Descendants(M + "box"));
        Assert.Empty(math.Descendants(M + "boxPr"));
        Assert.NotEmpty(math.Descendants(M + "r"));
        Assert.All(math.Descendants(M + "r"), AssertRed);

        var controls = math.Descendants(M + "ctrlPr");
        if (structure is null) Assert.Empty(controls);
        else
        {
            var control = Assert.Single(controls);
            Assert.Equal(M + (structure + "Pr"), control.Parent?.Name);
            Assert.Equal(M + structure, control.Parent?.Parent?.Name);
            AssertRed(control);
        }
    }

    [Theory] // C2
    [InlineData(@"\textcolor{red}{a:b}", @"\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b")]
    [InlineData(@"a\textcolor{red}{:}b", @"a{\color[HTML]{FF0000}:}b")]
    [InlineData(@"\textcolor{red}{x:=y}", @"\color[HTML]{FF0000}x\color[HTML]{FF0000}:=\color[HTML]{FF0000}y")]
    [InlineData(@"\textcolor{red}{n!}", @"\color[HTML]{FF0000}n\color[HTML]{FF0000}!")]
    [InlineData(@"\textcolor{red}{a\triangle b}", @"\color[HTML]{FF0000}a\color[HTML]{FF0000}\triangle\color[HTML]{FF0000}b")]
    [InlineData(@"\textcolor{red}{a\And b}", @"\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b")]
    [InlineData(@"\textcolor{red}{1:\iff y}",
        @"\color[HTML]{FF0000}1\color[HTML]{FF0000}:\;\Longleftrightarrow\color[HTML]{FF0000}\;y")]
    [InlineData(@"\textcolor{red}{1:\xrightarrow{f}b}",
        @"\color[HTML]{FF0000}1\color[HTML]{FF0000}:\xrightarrow{\color[HTML]{FF0000}f}\color[HTML]{FF0000}b")]
    [InlineData(@"\textcolor{red}{\scriptstyle a}", @"\scriptstyle\color[HTML]{FF0000}a")]
    [InlineData(@"\textcolor{red}{a\scriptstyle b}", @"\color[HTML]{FF0000}a\scriptstyle\color[HTML]{FF0000}b")]
    [InlineData(@"\textcolor{red}{\textcolor{blue}{a}:\textcolor{blue}{b}}",
        @"\color[HTML]{0000FF}a\color[HTML]{FF0000}\color[HTML]{FF0000}:\color[HTML]{FF0000}\color[HTML]{0000FF}b")]
    [InlineData(@"\textcolor{red}{a\textcolor{blue}{:}b}",
        @"\color[HTML]{FF0000}a{\color[HTML]{0000FF}:}\color[HTML]{FF0000}b")]
    [InlineData(@"\textcolor{red}{\mathbf{a:b}}",
        @"\color[HTML]{FF0000}\mathbf{a\;}\mathbf{\color[HTML]{FF0000}:}\color[HTML]{FF0000}\mathbf{\;b}")]
    public void ReadBackPreservesExactOmml(string source, string expected)
    {
        var math = Convert(source);
        var written = OmmlLatexWriter.Write(math, MathMode.Inline);
        Assert.Equal(expected, written);
        AssertXml(math, Convert(written));
    }
}
