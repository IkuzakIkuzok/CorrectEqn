using CorrectEqn.Core.Latex;
using System.Collections.Generic;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AmsmathAndTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;
    private static readonly LatexMacros macros = LatexMacros.Parse(
        @"\newcommand{\myop}{\DOTSB\bigoplus}\newcommand{\myimp}{\DOTSB\;\Longrightarrow\;}" +
        @"\newcommand{\myint}{\DOTSI\int}\newcommand{\myx}{\DOTSX x}\newcommand{\mybin}{\DOTSB x}");

    private static XElement Convert(string source, MathMode mode = MathMode.Inline, LatexMacros? definitions = null) =>
        Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode), definitions ?? LatexMacros.Empty).Descendants(M + "oMath"));

    private static void AssertXml(XElement expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(expected, actual), $"Expected {expected}\nActual {actual}");

    private static XElement Element(string name, params XElement[] children) => new(M + name, children);
    private static XElement Value(string name, string value) => new(M + name, new XAttribute(M + "val", value));
    private static XElement Math(params XElement[] children) => Element("oMath", children);
    private static XElement Base(params XElement[] children) => Element("e", children);
    private static XElement Box(params XElement[] children) => Element("box", Base(children));
    private static XElement Red() => new(W + "rPr", new XElement(W + "color", new XAttribute(W + "val", "FF0000")));
    private static XElement Run(string text, string? style = null, bool red = false) => new(M + "r",
        style is null ? null : Element("rPr", Value("sty", style)),
        red ? Red() : null, new XElement(M + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), text));

    private static XElement Text(string text)
    {
        var run = Run(text);
        run.AddFirst(Element("rPr", Element("nor")));
        return run;
    }

    private static XElement Space(string? style = null, bool red = false) => Run("\u2004", style, red);

    private static XElement And(string? style = null, bool red = false) => new(M + "box",
        red ? Element("boxPr", Element("ctrlPr", Red())) : null,
        Base(Space(style, red), Run("&", style, red), Space(style, red)));

    private static XElement Nary(string sign, string location, params XElement[] operand) =>
        Element("nary", Element("naryPr", Value("chr", sign), Value("limLoc", location),
            Value("subHide", "1"), Value("supHide", "1")), Element("sub"), Element("sup"), Base(operand));

    private static XElement Function(XElement name, params XElement[] operand) =>
        Element("func", Element("fName", name), Base(operand));

    private static readonly Dictionary<string, (MathMode Mode, XElement Expected)> andCases = AndCases();
    public static TheoryData<string> AndInputs => [.. andCases.Keys];

    private static Dictionary<string, (MathMode, XElement)> AndCases()
    {
        var data = new Dictionary<string, (MathMode, XElement)>();
        void Inline(string source, params XElement[] children) => data.Add(source, (MathMode.Inline, Math(children)));
        void Display(string source, XElement array) => data.Add(source, (MathMode.Display, Math(array)));

        Inline(@"a\And b", Run("a"), Space(), And(), Space(), Run("b"));
        Inline(@"x^{a\And b}", Element("sSup", Base(Run("x")), Element("sup", Run("a"), And(), Run("b"))));
        Inline(@"\And b", And(), Space(), Run("b"));
        Inline(@"a\And", Run("a"), Space(), And());
        Inline(@"a=\And b", Run("a"), Space(), Box(Run("=")), And(), Space(), Run("b"));
        Inline(@"a\And=b", Run("a"), Space(), And(), Box(Run("=")), Space(), Run("b"));
        Inline(@"a+\And b", Run("a"), Box(Run("+")), Space(), And(), Space(), Run("b"));
        Inline(@"a\And+b", Run("a"), Space(), And(), Space(), Box(Run("+")), Run("b"));
        Inline(@"(\And b)", Run("("), And(), Space(), Run("b"), Run(")"));
        Inline(@"a,\And b", Run("a"), Run(","), Run("\u2009"), And(), Space(), Run("b"));
        Inline(@"a\And,b", Run("a"), Space(), And(), Run(","), Run("\u2009"), Run("b"));
        Inline(@"a\And;b", Run("a"), Space(), And(), Run(";"), Run("\u2009"), Run("b"));
        Inline(@"a\And\And b", Run("a"), Space(), And(), And(), Space(), Run("b"));
        Inline(@"\sum\And b", Nary("∑", "undOvr"), Space(), And(), Space(), Run("b"));
        Inline(@"\sum x\And y", Nary("∑", "undOvr", Run("x")), Space(), And(), Space(), Run("y"));
        Inline(@"\sin x\And y", Function(Run("sin", "p"), Run("x")), Space(), And(), Space(), Run("y"));
        Inline(@"\sin\And y", Function(Run("sin", "p")), Space(), And(), Space(), Run("y"));
        Inline(@"\log x\And y", Function(Run("log", "p"), Run("x")), Space(), And(), Space(), Run("y"));
        Inline(@"\lim_{x}\And y", Function(Element("sSub", Base(Run("lim", "p")), Element("sub", Run("x")))),
            Space(), And(), Space(), Run("y"));
        Inline(@"1:\And b", Run("1"), Space(), Box(Run(":")), And(), Space(), Run("b"));
        Inline(@"a\And\implies b", Run("a"), Space(), And(), Space(), Box(Run("⟹")), Space(), Space(), Run("b"));
        Inline(@"{\And}", And());
        Inline(@"a{\And}b", Run("a"), And(), Run("b"));
        Inline(@"a\mathrm{\And}b", Run("a"), And("p"), Run("b"));
        Inline(@"{a\And}b", Run("a"), Space(), And(), Run("b"));
        Inline(@"{\And b}", And(), Space(), Run("b"));
        Inline(@"a\And)", Run("a"), Space(), And(), Run(")"));
        Inline(@"a\And^2 b", Run("a"), Space(),
            Box(Element("sSup", Base(Space(), Run("&"), Space()), Element("sup", Run("2")))), Space(), Run("b"));
        Inline(@"\mathbf{a\And b}", Run("a", "b"), Space("b"), And("b"), Space("b"), Run("b", "b"));
        Inline(@"\textcolor{red}{a\And b}", Run("a", red: true), Space(red: true), And(red: true),
            Space(red: true), Run("b", red: true));
        Inline(@"\scriptstyle a\And b", Box(Element("argPr", Value("argSz", "-1")), Run("a"), And(), Run("b")));
        Inline(@"\frac{a\And b}{c}", Element("f", Element("num", Run("a"), And(), Run("b")), Element("den", Run("c"))));
        Display(@"\begin{aligned}a\And b&=c\end{aligned}",
            Element("eqArr", Base(Run("a"), Space(), And(), Space(), Run("b"), Run("&"), Run("="), Run("c"))));
        Display(@"\begin{aligned}a&\And b\end{aligned}",
            Element("eqArr", Base(Run("a"), Run("&"), Space(), And(), Space(), Run("b"))));
        Display(@"a\And b\tag{1}", Element("eqArr", Element("eqArrPr", Value("maxDist", "1")),
            Base(Run("a"), Space(), And(), Space(), Run("b"), Run("#"), Run("("), Text("1"), Run(")"))));
        Inline(@"x^\And b", Element("sSup", Base(Run("x")), Element("sup", And())), Run("b"));
        Inline(@"\hat\And b", Element("acc", Element("accPr", Value("chr", "\u0302")), Base(And())), Run("b"));
        Inline(@"\sqrt\And", Element("rad", Element("radPr", Value("degHide", "1")), Element("deg"), Base(And())));
        Inline(@"\text{\And}", Text(@"\And"));
        return data;
    }

    [Theory] // C1
    [MemberData(nameof(AndInputs))]
    public void ConvertsAndWithRelationSpacing(string source)
    {
        var (mode, expected) = andCases[source];
        AssertXml(expected, Convert(source, mode));
    }

    [Fact] // C1
    public void ApproximateConversionKeepsAndExactly()
    {
        var input = new LatexInput(@"a\And b", MathMode.Inline);
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Empty(result.Approximations);
        AssertXml(OmmlConverter.Convert(input), result.Paragraph);
    }

    private static readonly Dictionary<string, XElement> dotsCases = DotsCases();
    public static TheoryData<string> DotsInputs => [.. dotsCases.Keys];

    private static Dictionary<string, XElement> DotsCases()
    {
        var data = new Dictionary<string, XElement>();
        void Centred(string source, params XElement[] rest) =>
            data.Add(source, new XElement(M + "oMath", Run("a"), Run("\u22ef"), rest));

        Centred(@"a\dots\And b", Space(), And(), Space(), Run("b"));
        Centred(@"a\dots\DOTSB b", Run("b"));
        Centred(@"a\dots\DOTSI b", Run("b"));
        data.Add(@"a\dots\DOTSX b", Math(Run("a"), Run("\u2026"), Run("b")));
        Centred(@"a\dots\DOTSB\;\Longrightarrow\;b", Space(), Run("⟹"), Space(), Run("b"));
        Centred(@"a\dots\myop b", Nary("⨁", "undOvr", Run("b")));
        Centred(@"a\dots\myimp b", Space(), Run("⟹"), Space(), Run("b"));
        Centred(@"a\dots\myint b", Nary("∫", "subSup", Run("b")));
        Centred(@"a\dots\mybin b", Run("x"), Run("b"));
        data.Add(@"a\dots\myx b", Math(Run("a"), Run("\u2026"), Run("x"), Run("b")));
        return data;
    }

    [Theory] // C2
    [MemberData(nameof(DotsInputs))]
    public void ChoosesDotsAfterMacroExpansion(string source) =>
        AssertXml(dotsCases[source], Convert(source, definitions: macros));

    [Theory] // C3
    [InlineData(@"a\DOTSB b", "ab")]
    [InlineData(@"a\DOTSI b", "ab")]
    [InlineData(@"a\DOTSX b", "ab")]
    [InlineData(@"a\DOTSB=b", "a=b")]
    [InlineData(@"1:\DOTSB b", "1:b")]
    [InlineData(@"x^{\DOTSB}b", "x^{}b")]
    [InlineData(@"x^{\DOTSB b}", "x^{b}")]
    [InlineData(@"\sqrt{\DOTSB b}", @"\sqrt{b}")]
    [InlineData(@"\DOTSB", @"\!")]
    [InlineData(@"{\DOTSB}", @"{\!}")]
    [InlineData(@"a,\DOTSB b", "a,b")]
    [InlineData(@"x^{\myop}b", @"x^{\bigoplus}b")]
    [InlineData(@"\hat{\myop}b", @"\hat{\bigoplus}b")]
    [InlineData(@"\operatorname{a\DOTSB b}x", @"\operatorname{a\!b}x")]
    public void HintsProduceNoMathItem(string source, string expected) =>
        AssertXml(Convert(expected), Convert(source, definitions: macros));

    [Theory] // C4
    [InlineData(@"\operatorname{a\And b}x", 15)]
    [InlineData(@"\tag{$a\And b$}", 5, MathMode.Display)]
    [InlineData(@"a\And b\tag{$a\And b$}", 12, MathMode.Display)]
    [InlineData(@"a\And\foo", 5, MathMode.Inline, LatexErrorKind.UnsupportedCommand, @"\foo")]
    [InlineData(@"x^\DOTSB b", 2)]
    [InlineData(@"x_\DOTSI b", 2)]
    [InlineData(@"\sqrt\DOTSB b", 5)]
    [InlineData(@"\sqrt[3]\DOTSX b", 8)]
    [InlineData(@"\hat\DOTSB b", 4)]
    [InlineData(@"\frac\DOTSB bc", 5)]
    [InlineData(@"\mathrm\DOTSB b", 7)]
    [InlineData(@"\overline\DOTSB b", 9)]
    [InlineData(@"x^\myop b", 2)]
    [InlineData(@"\hat\myop b", 4)]
    [InlineData(@"x^\myx b", 2)]
    public void ReportsErrorsAtOriginalPosition(string source, int position, MathMode mode = MathMode.Inline,
        LatexErrorKind kind = LatexErrorKind.MisplacedToken, string? detail = null)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode, macros));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }
}
