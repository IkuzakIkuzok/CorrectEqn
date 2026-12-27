using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Spacing;

public sealed class LimitFunctionTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static string Text(XElement element) => string.Concat(element.Descendants(M + "t").Select(t => t.Value));
    private static XElement Child(XElement parent, string name)
    {
        var child = Assert.Single(parent.Elements());
        Assert.Equal(M + name, child.Name);
        return child;
    }

    private static XElement Exact(string source, MathMode mode)
    {
        var input = new LatexInput(source, mode);
        var strict = OmmlConverter.Convert(input);
        var approximate = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Empty(approximate.Approximations);
        Assert.True(XNode.DeepEquals(strict, approximate.Paragraph));
        return strict;
    }

    private static void Name(XElement container, string expected)
    {
        var run = Child(container, "r");
        Assert.Equal(expected, Text(run));
        Assert.Equal("p", (string?)Assert.Single(run.Descendants(M + "sty")).Attribute(M + "val"));
    }

    private static void Subscript(XElement function, bool below, string name, string sub, string operand)
    {
        var script = Child(function.Element(M + "fName")!, below ? "limLow" : "sSub");
        Name(script.Element(M + "e")!, name);
        Assert.Equal(sub, Text(script.Element(M + (below ? "lim" : "sub"))!));
        Assert.Equal(operand, Text(function.Element(M + "e")!));
    }

    [Theory] // A1, A2, A7, A8, A11, A14
    [InlineData(@"\lim_{x\to0}f(x)", MathMode.Display, true, "lim", "x→0", "f(x)")]
    [InlineData(@"\begin{aligned}\lim_{x}f\end{aligned}", MathMode.Display, true, "lim", "x", "f")]
    [InlineData(@"\displaystyle\lim_{x\to0}f", MathMode.Inline, true, "lim", "x→0", "f")]
    [InlineData(@"\frac{\displaystyle\lim_{x}f}{2}", MathMode.Display, true, "lim", "x", "f")]
    [InlineData(@"\lim_{x\to0}f(x)", MathMode.Inline, false, "lim", "x→0", "f(x)")]
    [InlineData(@"\textstyle\lim_{x\to0}f(x)", MathMode.Display, false, "lim", "x→0", "f(x)")]
    [InlineData(@"\frac{\lim_{x\to0}f}{2}", MathMode.Display, false, "lim", "x→0", "f")]
    [InlineData(@"\dfrac{\lim_{x}f}{2}", MathMode.Display, false, "lim", "x", "f")]
    [InlineData(@"x^{\lim_{n}a}", MathMode.Display, false, "lim", "n", "a")]
    [InlineData(@"\begin{pmatrix}\lim_{x}f\end{pmatrix}", MathMode.Display, false, "lim", "x", "f")]
    [InlineData(@"\lim\limits_{x\to0}f", MathMode.Inline, true, "lim", "x→0", "f")]
    [InlineData(@"\lim_{x}\limits f", MathMode.Display, true, "lim", "x", "f")]
    [InlineData(@"\lim\nolimits_{x\to0}f", MathMode.Display, false, "lim", "x→0", "f")]
    [InlineData(@"\lim\limits\nolimits_{x}f", MathMode.Display, false, "lim", "x", "f")]
    [InlineData(@"\lim\nolimits\limits_{x}f", MathMode.Inline, true, "lim", "x", "f")]
    [InlineData(@"\det_{A}B", MathMode.Inline, false, "det", "A", "B")]
    [InlineData(@"\sin_{n}x", MathMode.Display, false, "sin", "n", "x")]
    [InlineData(@"\operatorname*{argmax}_x f", MathMode.Display, true, "argmax", "x", "f")]
    [InlineData(@"\operatorname*{argmax}_x f", MathMode.Inline, false, "argmax", "x", "f")]
    public void Placement(string source, MathMode mode, bool below, string name, string sub, string operand)
    {
        var xml = Exact(source, mode);
        Subscript(Assert.Single(xml.Descendants(M + "func")), below, name, sub, operand);
        if (!below) Assert.DoesNotContain(xml.Descendants(), e => e.Name == M + "limLow" || e.Name == M + "limUpp");
    }

    [Theory] // A3
    [InlineData("lim")]
    [InlineData("liminf", "lim\u2009inf")]
    [InlineData("limsup", "lim\u2009sup")]
    [InlineData("max")]
    [InlineData("min")]
    [InlineData("sup")]
    [InlineData("inf")]
    [InlineData("Pr")]
    [InlineData("det")]
    [InlineData("gcd")]
    public void AllLimitFunctions(string name, string? expected = null)
    {
        foreach (var mode in new[] { MathMode.Display, MathMode.Inline })
            Placement("\\" + name + "_{n} x", mode, mode == MathMode.Display, expected ?? name, "n", "x");
    }

    [Fact] // A4
    public void NestedLimitUsesScriptStyle()
    {
        var xml = Exact(@"\lim_{\lim_{y}z}f", MathMode.Display);
        var outer = xml.Descendants(M + "func").First();
        var lower = Child(outer.Element(M + "fName")!, "limLow");
        Name(lower.Element(M + "e")!, "lim");
        Assert.Equal("f", Text(outer.Element(M + "e")!));
        Subscript(Child(lower.Element(M + "lim")!, "func"), false, "lim", "y", "z");
        Assert.Single(xml.Descendants(M + "limLow"));
        Assert.Empty(xml.Descendants(M + "limUpp"));
    }

    [Theory] // A5, A6, A7, A8
    [InlineData(@"\max_{i}^{n}a", MathMode.Display, true, true)]
    [InlineData(@"\max^{n}a", MathMode.Display, true, false)]
    [InlineData(@"\max_{i}^{n}a", MathMode.Inline, false, true)]
    [InlineData(@"\max\limits^{n}_{i}a", MathMode.Inline, true, true)]
    [InlineData(@"\max^{n}\nolimits_{i}a", MathMode.Display, false, true)]
    public void UpperScripts(string source, MathMode mode, bool below, bool hasSub)
    {
        var xml = Exact(source, mode);
        var function = Assert.Single(xml.Descendants(M + "func"));
        var script = Child(function.Element(M + "fName")!, below ? "limUpp" : "sSubSup");
        Assert.Equal("n", Text(script.Element(M + (below ? "lim" : "sup"))!));
        var basis = script.Element(M + "e")!;
        if (below && hasSub)
        {
            var lower = Child(basis, "limLow");
            Assert.Equal("i", Text(lower.Element(M + "lim")!));
            basis = lower.Element(M + "e")!;
        }
        if (!below)
        {
            Assert.Equal("i", Text(script.Element(M + "sub")!));
            Assert.DoesNotContain(xml.Descendants(), e => e.Name == M + "limLow" || e.Name == M + "limUpp");
        }
        Name(basis, "max");
        Assert.Equal("a", Text(function.Element(M + "e")!));
    }

    [Theory] // A11
    [InlineData(MathMode.Display)]
    [InlineData(MathMode.Inline)]
    public void UnscriptedName(MathMode mode)
    {
        var function = Assert.Single(Exact(@"\lim f", mode).Descendants(M + "func"));
        Name(function.Element(M + "fName")!, "lim");
        Assert.Equal("f", Text(function.Element(M + "e")!));
    }

    [Fact] // A14
    public void StarredRawNameMatchesOrdinaryName()
    {
        var ordinary = Exact(@"\operatorname{arg\,max}_x f", MathMode.Display);
        var starred = Exact(@"\operatorname*{arg\,max}\nolimits_x f", MathMode.Display);
        Assert.True(XNode.DeepEquals(ordinary, starred));
        var run = ordinary.Descendants(M + "fName").Single().Descendants(M + "r").First();
        Placement(@"\operatorname*{arg\,max}\nolimits_x f", MathMode.Display, false, Text(run), "x", "f");
    }

    [Theory] // A9, A10, A15
    [InlineData(@"\lim_{x}^{y}^{z}f", MathMode.Display, LatexErrorKind.DoubleScript, 12, null)]
    [InlineData(@"\lim\limits_{x}\nolimits_{y}f", MathMode.Display, LatexErrorKind.DoubleScript, 24, null)]
    [InlineData(@"\sin\limits_{x}f", MathMode.Display, LatexErrorKind.MisplacedToken, 4, null)]
    [InlineData(@"\sin\limits_{x}f", MathMode.Inline, LatexErrorKind.MisplacedToken, 4, null)]
    [InlineData(@"\operatorname{lim}\nolimits_{x}f", MathMode.Display, LatexErrorKind.MisplacedToken, 18, null)]
    [InlineData(@"\operatorname{lim}\nolimits_{x}f", MathMode.Inline, LatexErrorKind.MisplacedToken, 18, null)]
    [InlineData(@"\sideset{}{}\lim", MathMode.Display, LatexErrorKind.MisplacedToken, 12, null)]
    [InlineData(@"\operatorname*x", MathMode.Display, LatexErrorKind.MissingArgument, 14, @"\operatorname*")]
    [InlineData(@"\operatorname*", MathMode.Display, LatexErrorKind.MissingArgument, 14, @"\operatorname*")]
    [InlineData(@"\operatorname x", MathMode.Display, LatexErrorKind.MissingArgument, 14, @"\operatorname")]
    public void Errors(string source, MathMode mode, LatexErrorKind kind, int position, string? detail)
    {
        var input = new LatexInput(source, mode);
        var strict = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input));
        var approximate = Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty));
        foreach (var error in new[] { strict, approximate })
        {
            Assert.Equal(kind, error.Kind);
            Assert.Equal(position, error.Position);
            if (detail is not null) Assert.Equal(detail, error.Detail);
        }
    }
}
