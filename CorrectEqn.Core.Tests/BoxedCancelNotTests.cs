using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class BoxedCancelNotTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string body) => OmmlConverter.Convert(new LatexInput(body, MathMode.Inline));
    private static XElement Math(string body) => Assert.Single(Convert(body).Descendants(M + "oMath"));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));

    [Theory]
    [InlineData(@"\boxed{x+y}", "x+y")]
    [InlineData(@"\boxed x", "x")]
    public void BoxContainsArgumentWithoutHiddenBordersOrStrikes(string source, string expected)
    {
        var box = Assert.Single(Math(source).Elements());
        Assert.Equal(M + "borderBox", box.Name);
        Assert.Empty(box.Element(M + "borderBoxPr")!.Elements());
        Assert.Equal(expected, Text(box.Element(M + "e")!));
    }

    [Theory]
    [InlineData(@"\cancel{x}", "strikeBLTR")]
    [InlineData(@"\bcancel{x}", "strikeTLBR")]
    [InlineData(@"\xcancel{x}", "strikeBLTR", "strikeTLBR")]
    [InlineData(@"\cancel x", "strikeBLTR")]
    [InlineData(@"\bcancel x", "strikeTLBR")]
    [InlineData(@"\xcancel x", "strikeBLTR", "strikeTLBR")]
    public void CancellationHasExactlyRequestedStrokes(string source, params string[] strikes)
    {
        var box = Assert.Single(Math(source).Elements());
        Assert.Equal(M + "borderBox", box.Name);
        var properties = box.Element(M + "borderBoxPr")!.Elements().ToArray();
        Assert.Equal(new[] { "hideTop", "hideBot", "hideLeft", "hideRight" }.Concat(strikes).OrderBy(n => n),
            properties.Select(p => p.Name.LocalName).OrderBy(n => n));
        Assert.All(properties, p => Assert.Equal("1", (string?)p.Attribute(M + "val")));
        Assert.Equal("x", Text(box.Element(M + "e")!));
    }

    [Fact]
    public void CancellationContainsFraction()
    {
        var box = Assert.Single(Math(@"\cancel{\frac{a}{b}}").Elements());
        Assert.Equal(M + "borderBox", box.Name);
        Assert.Equal("1", (string?)box.Element(M + "borderBoxPr")!.Element(M + "strikeBLTR")!.Attribute(M + "val"));
        var fraction = Assert.Single(box.Element(M + "e")!.Elements());
        Assert.Equal(M + "f", fraction.Name);
        Assert.Equal("a", Text(fraction.Element(M + "num")!));
        Assert.Equal("b", Text(fraction.Element(M + "den")!));
    }

    [Fact]
    public void BoxContainsRadicalAndLeavesSurroundingRunsOutside()
    {
        var children = Math(@"a+\boxed{\sqrt{x}}+b").Elements().ToArray();
        Assert.Equal(["r", "r", "borderBox", "r", "r"], children.Select(e => e.Name.LocalName));
        Assert.Equal(["a", "+", "x", "+", "b"], children.Select(Text));
        var radical = Assert.Single(children[2].Element(M + "e")!.Elements());
        Assert.Equal(M + "rad", radical.Name);
        Assert.Equal("x", Text(radical.Element(M + "e")!));
    }

    [Theory]
    [InlineData(@"\boxed", @"\boxed")]
    [InlineData(@"{\xcancel}", @"\xcancel")]
    [InlineData(@"\cancel&", @"\cancel")]
    [InlineData(@"\bcancel", @"\bcancel")]
    [InlineData(@"\not", @"\not")]
    [InlineData(@"{\not}", @"\not")]
    public void MissingArgumentReportsCommand(string source, string detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(LatexErrorKind.MissingArgument, error.Kind);
        Assert.Equal(detail, error.Detail);
    }

    [Theory]
    [InlineData(@"\not=", 0x2260)]
    [InlineData(@"\not<", 0x226E)]
    [InlineData(@"\not>", 0x226F)]
    [InlineData(@"\not\in", 0x2209)]
    [InlineData(@"\not\ni", 0x220C)]
    [InlineData(@"\not\subset", 0x2284)]
    [InlineData(@"\not\supset", 0x2285)]
    [InlineData(@"\not\subseteq", 0x2288)]
    [InlineData(@"\not\supseteq", 0x2289)]
    [InlineData(@"\not\equiv", 0x2262)]
    [InlineData(@"\not\sim", 0x2241)]
    [InlineData(@"\not\simeq", 0x2244)]
    [InlineData(@"\not\approx", 0x2249)]
    [InlineData(@"\not\cong", 0x2247)]
    [InlineData(@"\not\mid", 0x2224)]
    [InlineData(@"\not\parallel", 0x2226)]
    [InlineData(@"\not\leq", 0x2270)]
    [InlineData(@"\not\geq", 0x2271)]
    [InlineData(@"\not\exists", 0x2204)]
    [InlineData(@"\not\prec", 0x2280)]
    [InlineData(@"\not\succ", 0x2281)]
    [InlineData(@"\not\rightarrow", 0x219B)]
    [InlineData(@"\not\leftarrow", 0x219A)]
    [InlineData(@"\not\Rightarrow", 0x21CF)]
    [InlineData(@"\not\Leftarrow", 0x21CD)]
    [InlineData(@"\not\Leftrightarrow", 0x21CE)]
    [InlineData(@"\not\leftrightarrow", 0x21AE)]
    [InlineData(@"\not ∈", 0x2209)]
    [InlineData(@"\not \in", 0x2209)]
    public void NegationProducesOnePrecomposedRun(string source, int codePoint)
    {
        var run = Assert.Single(Math(source).Elements());
        Assert.Equal(M + "r", run.Name);
        Assert.Equal(char.ConvertFromUtf32(codePoint), Assert.Single(run.Elements(M + "t")).Value);
    }

    [Fact]
    public void NegationMatchesNotEqualCommand()
    {
        var math = Math(@"a\not=b");
        Assert.Equal(["a", "≠", "b"], math.Elements().Select(Text));
        Assert.All(math.Elements(), e => Assert.Equal(M + "r", e.Name));
        Assert.True(XNode.DeepEquals(Convert(@"a\neq b"), Convert(@"a\not=b")));
    }

    [Fact]
    public void NegationEndsLargeOperatorOperand()
    {
        var children = Math(@"\sum_i a_i \not= b").Elements().ToArray();
        Assert.Equal(["nary", "r", "r"], children.Select(e => e.Name.LocalName));
        var operand = children[0].Element(M + "e")!;
        Assert.True(XNode.DeepEquals(Assert.Single(Math("a_i").Elements()), Assert.Single(operand.Elements())));
        Assert.Equal("≠", Text(children[1]));
        Assert.Equal("b", Text(children[2]));
    }

    [Theory]
    [InlineData(@"x\not\leqslant y", 1, @"\not\leqslant")]
    [InlineData(@"\not a", 0, @"\not a")]
    [InlineData(@"\not{=}", 0, @"\not{")]
    [InlineData(@"\not\frac12", 0, @"\not\frac")]
    [InlineData(@"\not^2", 0, @"\not^")]
    [InlineData(@"\not_i", 0, @"\not_")]
    [InlineData(@"\not\Bbbk", 0, @"\not\Bbbk")]
    [InlineData(@"\not 𝕜", 0, @"\not 𝕜")]
    public void UnsupportedNegationReportsSource(string source, int position, string detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    [Theory]
    [InlineData("boxed")]
    [InlineData("cancel")]
    [InlineData("bcancel")]
    [InlineData("xcancel")]
    [InlineData("not")]
    public void NewCommandsAreReservedMacroNames(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\" + command + "}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }
}
