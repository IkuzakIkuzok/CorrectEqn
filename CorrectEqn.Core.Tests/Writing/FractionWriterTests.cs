using CorrectEqn.Core.Writing;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Writing;

public sealed class FractionWriterTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;

    private static XElement Convert(string source, MathMode mode) =>
        Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode)).Descendants(M + "oMath"));

    [Theory] // C1, C6
    [InlineData(@"\text{a \over b}", MathMode.Inline, @"\text{a \textbackslash{}over b}")]
    [InlineData(@"\genfrac{}{}{0pt}{}{a}{b}", MathMode.Inline, @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"a\atop b", MathMode.Inline, @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"a\above 0pt b", MathMode.Inline, @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"n\brack k", MathMode.Inline, @"\genfrac{[}{]}{0pt}{}{n}{k}")]
    [InlineData(@"n\brace k", MathMode.Inline, @"\genfrac{\{}{\}}{0pt}{}{n}{k}")]
    [InlineData(@"a\atopwithdelims.. b", MathMode.Inline, @"\genfrac{.}{.}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac{.}{.}{0pt}{}{a}{b}", MathMode.Inline, @"\genfrac{.}{.}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac\langle\rangle{0pt}{}{a}{b}", MathMode.Inline, @"\genfrac{\langle}{\rangle}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac{|}{|}{0pt}{}{a}{b}", MathMode.Inline, @"\genfrac{|}{|}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac{[}{.}{0pt}{}{a}{b}", MathMode.Inline, @"\genfrac{[}{.}{0pt}{}{a}{b}")]
    [InlineData(@"\left[\genfrac{}{}{0pt}{}{a}{b}c\right]", MathMode.Inline, @"\left[\genfrac{}{}{0pt}{}{a}{b}c\right]")]
    [InlineData(@"\genfrac{}{}{0pt}{1}{a}{b}", MathMode.Display, @"\genfrac{}{}{0pt}{1}{a}{b}")]
    [InlineData(@"\genfrac{[}{]}{0pt}{1}{a}{b}", MathMode.Display, @"\genfrac{[}{]}{0pt}{1}{a}{b}")]
    [InlineData(@"\genfrac{}{}{0pt}{0}{a}{b}", MathMode.Display, @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"\textcolor{red}{a\atop b}", MathMode.Inline, @"\color[HTML]{FF0000}\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}")]
    [InlineData(@"\textcolor{red}{n\brack k}", MathMode.Inline, @"\color[HTML]{FF0000}\genfrac{[}{]}{0pt}{}{\color[HTML]{FF0000}n}{\color[HTML]{FF0000}k}")]
    [InlineData(@"\genfrac{}{}{0pt}{}{\color{red}a}{b}", MathMode.Inline, @"\genfrac{}{}{0pt}{}{\color[HTML]{FF0000}a}{b}")]
    [InlineData(@"n\choose k", MathMode.Inline, @"\binom{n}{k}")]
    [InlineData(@"\genfrac(){0pt}{}{n}{k}", MathMode.Inline, @"\binom{n}{k}")]
    [InlineData(@"a\abovewithdelims() 0pt b", MathMode.Inline, @"\binom{a}{b}")]
    [InlineData(@"\genfrac{(}{)}{0pt}{1}{a}{b}", MathMode.Display, @"\tbinom{a}{b}")]
    [InlineData(@"a\over b", MathMode.Inline, @"\frac{a}{b}")]
    [InlineData(@"\genfrac{}{}{}{}{a}{b}", MathMode.Inline, @"\frac{a}{b}")]
    [InlineData(@"x{a\over b}y", MathMode.Inline, @"x\frac{a}{b}y")]
    [InlineData(@"{a+b\over c}", MathMode.Inline, @"\frac{a+b}{c}")]
    [InlineData(@"a\overwithdelims() b", MathMode.Inline, @"\left(\frac{a}{b}\right)")]
    [InlineData(@"\genfrac{(}{)}{}{}{a}{b}", MathMode.Inline, @"\left(\frac{a}{b}\right)")]
    [InlineData(@"\genfrac{.}{.}{}{}{a}{b}", MathMode.Inline, @"\left.\frac{a}{b}\right.")]
    [InlineData(@"\root 3\of x", MathMode.Inline, @"\sqrt[3]{x}")]
    [InlineData(@"\root n+1\of x^2", MathMode.Inline, @"\sqrt[n+1]{x}^{2}")]
    [InlineData(@"\root\of x", MathMode.Inline, @"\sqrt[]{x}")]
    [InlineData(@"\begin{matrix}a\over b&c\\d&e\atop f\end{matrix}", MathMode.Inline,
        @"\begin{matrix}" + "\n" + @"  \frac{a}{b} & c\\" + "\n" + @"  d & \genfrac{}{}{0pt}{}{e}{f}" + "\n" + @"\end{matrix}")]
    public void RoundTrip(string source, MathMode mode, string expected)
    {
        var equation = Convert(source, mode);
        var latex = OmmlLatexWriter.Write(equation, mode);
        Assert.Equal(expected, latex);
        Assert.True(XNode.DeepEquals(equation, Convert(latex, mode)), latex);
    }

    private static XElement Run(string text) => new(M + "r", new XElement(M + "t", text));

    private static XElement Property(string name, string value) => new(M + name, new XAttribute(M + "val", value));

    private static XElement Fraction(string? type) => new(M + "f",
        type is null ? null : new XElement(M + "fPr", Property("type", type)),
        new XElement(M + "num", Run("a")), new XElement(M + "den", Run("b")));

    [Fact] // C6
    public void BareStack() => Assert.Equal(@"\genfrac{}{}{0pt}{}{a}{b}",
        OmmlLatexWriter.Write(new XElement(M + "oMath", Fraction("noBar")), MathMode.Inline));

    [Theory] // C6
    [InlineData("[", "]", @"\genfrac{[}{]}{0pt}{}{a}{b}")]
    [InlineData("{", "}", @"\genfrac{\{}{\}}{0pt}{}{a}{b}")]
    [InlineData("\u27E8", "\u27E9", @"\genfrac{\langle}{\rangle}{0pt}{}{a}{b}")]
    [InlineData("", "", @"\genfrac{.}{.}{0pt}{}{a}{b}")]
    [InlineData("[", "", @"\genfrac{[}{.}{0pt}{}{a}{b}")]
    [InlineData("|", "|", @"\genfrac{|}{|}{0pt}{}{a}{b}")]
    [InlineData("(", ")", @"\binom{a}{b}")]
    [InlineData(null, null, @"\binom{a}{b}")]
    [InlineData("[", "]", @"\left[\genfrac{}{}{0pt}{}{a}{b}c\right]", "noBar", "c")]
    [InlineData("[", "]", @"\left[\frac{a}{b}\right]", null)]
    public void DelimitedFractions(string? left, string? right, string expected, string? type = "noBar", string? extra = null)
    {
        var properties = new XElement(M + "dPr",
            left is null ? null : Property("begChr", left), right is null ? null : Property("endChr", right));
        var entry = new XElement(M + "e", Fraction(type), extra is null ? null : Run(extra));
        var math = new XElement(M + "oMath", new XElement(M + "d", properties, entry));
        Assert.Equal(expected, OmmlLatexWriter.Write(math, MathMode.Inline));
    }

    [Fact] // C6
    public void LinearFractionIsStillRefused()
    {
        var math = new XElement(M + "oMath", Fraction("lin"));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Equal("m:fPr", error.Construct);
    }
}
