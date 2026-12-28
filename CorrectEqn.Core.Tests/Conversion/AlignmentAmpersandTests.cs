using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AlignmentAmpersandTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;
    private const string TwoRows = @"\begin{aligned}a\&b&=c\\dd&=e\end{aligned}";
    private const string DisplayRows = "\\begin{align*}\n  a\\&b &= c\\\\\n  dd &= e\n\\end{align*}";

    private static XElement Convert(string source, MathMode mode) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static XElement Math(XElement paragraph) => Assert.Single(paragraph.Descendants(M + "oMath"));
    private static XElement Row(params XElement[] children) => new(M + "e", children);
    private static XElement Box(string? style = null, bool red = false) => new(M + "box", Row(Run("&", style, red)));
    private static XElement Run(string text, string? style = null, bool red = false) => new(M + "r",
        style is null ? null : new XElement(M + "rPr", new XElement(M + "sty", new XAttribute(M + "val", style))),
        red ? new XElement(W + "rPr", new XElement(W + "color", new XAttribute(W + "val", "FF0000"))) : null,
        new XElement(M + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), text));

    private static void AssertXml(XElement expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(expected, actual), $"Expected {expected}\nActual {actual}");

    private static XElement AlignedRow() => Row(Run("a"), Box(), Run("b"), Run("&"), Run("="), Run("c"));

    [Theory] // C1
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void OnlyLiteralAmpersandsAreBoxedInEachRow(MathMode mode)
    {
        void AssertArray(string source, params XElement[] rows) =>
            AssertXml(new XElement(M + "eqArr", rows), Assert.Single(Math(Convert(source, mode)).Elements()));

        AssertArray(TwoRows, AlignedRow(), Row(Run("d"), Run("d"), Run("&"), Run("="), Run("e")));
        AssertArray(@"\begin{aligned}\mathrm{a\&b}&=c\end{aligned}",
            Row(Run("a", "p"), Box("p"), Run("b", "p"), Run("&"), Run("="), Run("c")));
        AssertArray(@"\begin{aligned}\textcolor{red}{a\&b}&=c\end{aligned}",
            Row(Run("a", red: true), Box(red: true), Run("b", red: true), Run("&"), Run("="), Run("c")));
        AssertArray(@"\begin{aligned}a\;\&\;b&=c\end{aligned}",
            Row(Run("a"), Run("\u2004"), Box(), Run("\u2004"), Run("b"), Run("&"), Run("="), Run("c")));
        AssertArray(@"\begin{aligned}\&\&&=c\end{aligned}", Row(Box(), Box(), Run("&"), Run("="), Run("c")));
        AssertArray(@"\begin{aligned}\begin{aligned}a\&b&=c\end{aligned}&=d\end{aligned}",
            Row(new XElement(M + "eqArr", AlignedRow()), Run("&"), Run("="), Run("d")));
    }

    [Fact] // C1
    public void TagCreatesAnEquationArrayOnlyInDisplayMath()
    {
        const string source = @"a\&b\tag{1}";
        var number = Run("1");
        number.AddFirst(new XElement(M + "rPr", new XElement(M + "nor")));
        var expected = new XElement(M + "eqArr",
            new XElement(M + "eqArrPr", new XElement(M + "maxDist", new XAttribute(M + "val", "1"))),
            Row(Run("a"), Box(), Run("b"), Run("#"), Run("("), number, Run(")")));
        AssertXml(expected, Assert.Single(Math(Convert(source, MathMode.Display)).Elements()));
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, MathMode.Inline));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
    }

    [Theory] // C1
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void ArrowBoxesOnlyTheUpperLabelAndPreservesNestedRowsInBothLowerLabelCopies(MathMode mode)
    {
        var arrow = Convert(@"\xrightarrow[x]{a\&b}", mode);
        var expected = new XElement(M + "eqArr", Row(Run("a"), Box(), Run("b")),
            Row(new XElement(M + "phant", new XElement(M + "phantPr",
                new XElement(M + "show", new XAttribute(M + "val", "0")),
                new XElement(M + "zeroAsc", new XAttribute(M + "val", "1")),
                new XElement(M + "zeroDesc", new XAttribute(M + "val", "1"))), Row(Run("x")))));
        AssertXml(expected, Assert.Single(arrow.Descendants(M + "eqArr")));
        AssertXml(new XElement(M + "lim", Run("x")), Assert.Single(arrow.Descendants(M + "lim")));

        var nested = Convert(@"\xleftarrow[\begin{aligned}a\&b&=c\end{aligned}]{x}", mode);
        foreach (var name in new[] { "phant", "lim" })
            AssertXml(AlignedRow(), Assert.Single(nested.Descendants(M + name).Descendants(M + "eqArr").Elements(M + "e")));
    }

    [Theory] // C2
    [InlineData(@"\begin{align}a\&b&=c&x&=y\\dd&=e&z&=w\end{align}", MathMode.Display, 3, 3)]
    [InlineData(@"\begin{align*}a\&b&=c&x&=y\\dd&=e&z&=w\end{align*}", MathMode.Display, 3, 3)]
    [InlineData(@"\begin{gather}a\&b\\c\end{gather}", MathMode.Display, 0, 0)]
    [InlineData(@"\begin{equation}a\&b\tag{1}\end{equation}", MathMode.Display, 0)]
    [InlineData(@"\begin{gathered}a\&b\\c\end{gathered}", MathMode.Inline, 0, 0)]
    [InlineData(@"\begin{gathered}a\&b\\c\end{gathered}", MathMode.Display, 0, 0)]
    [InlineData(@"\begin{split}a\&b&=c\\d&=e\end{split}", MathMode.Inline, 1, 1)]
    [InlineData(@"\begin{split}a\&b&=c\\d&=e\end{split}", MathMode.Display, 1, 1)]
    public void AlignmentPointsRemainPlainRuns(string source, MathMode mode, params int[] counts)
    {
        var paragraph = Convert(source, mode);
        var rows = Assert.Single(paragraph.Descendants(M + "eqArr")).Elements(M + "e").ToArray();
        var box = Assert.Single(paragraph.Descendants(M + "box"));
        Assert.Same(rows[0], box.Parent);
        AssertXml(Box(), box);
        var alignment = Run("&");
        Assert.Equal(counts, rows.Select(row => row.Elements(M + "r").Count(run => XNode.DeepEquals(run, alignment))));
    }

    [Theory] // C2
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void UngroupedStyleArgumentAndMacroExpansionKeepTheLiteralAmpersand(MathMode mode)
    {
        var bold = Convert(@"\begin{aligned}\mathbf\&&=c\end{aligned}", mode);
        AssertXml(new XElement(M + "eqArr", Row(Box("b"), Run("&"), Run("="), Run("c"))), Assert.Single(Math(bold).Elements()));

        var macros = LatexMacros.Parse(@"\newcommand{\amp}{\&}");
        var expanded = OmmlConverter.Convert(new LatexInput(@"\begin{aligned}a\amp b&=c\end{aligned}", mode), macros);
        AssertXml(new XElement(M + "eqArr", AlignedRow()), Assert.Single(Math(expanded).Elements()));
        AssertXml(Convert(@"\begin{aligned}a\&b&=c\end{aligned}", mode), expanded);
    }

    [Theory] // C3
    [InlineData(@"a\&b")]
    [InlineData(@"\&")]
    [InlineData(@"x^{a\&b}")]
    [InlineData(@"\frac{\&}{2}")]
    [InlineData(@"\begin{cases}a\&b&c\end{cases}")]
    [InlineData(@"\begin{aligned}\&^2&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\frac{a\&b}{2}&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}{\scriptstyle a\&b}&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\left(a\&b\right)&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\sqrt{a\&b}&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\text{a\&b}&=c\end{aligned}", "a&b")]
    [InlineData(@"\begin{aligned}\operatorname{a\&b}x&=c\end{aligned}", "a&b")]
    public void AmpersandsOutsideRowsOrInsideStructuresAreNotBoxed(string source, string expectedText = "&")
    {
        foreach (var mode in new[] { MathMode.Inline, MathMode.Display })
        {
            var paragraph = Convert(source, mode);
            var literal = Assert.Single(paragraph.Descendants(M + "r"), run =>
                run.Value.Contains("&") && !(run.Value == "&" && run.Parent?.Parent?.Name == M + "eqArr"));
            Assert.Equal(expectedText, literal.Value);
            Assert.Empty(literal.Attributes());
            Assert.DoesNotContain(paragraph.Descendants(M + "box"), box =>
                box.Element(M + "boxPr") is null && box.Element(M + "e") is { } content
                && content.Elements().Count() == 1 && content.Element(M + "r")?.Element(M + "t")?.Value == "&");
            if (source == @"a\&b")
                AssertXml(new XElement(M + "oMath", Run("a"), Run("&"), Run("b")), Math(paragraph));
        }
    }

    [Fact] // C4
    public void ApproximateConversionKeepsAlignedRows()
    {
        var input = new LatexInput(TwoRows, MathMode.Inline);
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Empty(result.Approximations);
        AssertXml(OmmlConverter.Convert(input), result.Paragraph);
    }

    [Theory] // C4
    [InlineData(@"\begin{multline}a\&b\\c\end{multline}", @"\begin{gather}c\end{gather}")]
    [InlineData(@"\begin{multline*}a\&b\\c\end{multline*}", @"\begin{gather*}c\end{gather*}")]
    public void MultlineBoxesTheLiteralAndKeepsFinalRowNumbering(string source, string lastLine)
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Display), LatexMacros.Empty);
        Assert.Single(result.Approximations);
        var last = Assert.Single(Convert(lastLine, MathMode.Display).Descendants(M + "eqArr").Elements(M + "e"));
        Assert.Collection(result.Paragraph.Descendants(M + "eqArr").Elements(M + "e"),
            first => AssertXml(Row(Run("a"), Box(), Run("b")), first),
            second => AssertXml(last, second));
    }

    [Fact] // L1
    public void BoxCountsTowardsTheNestingLimit()
    {
        static string Nested(int count) => string.Concat(Enumerable.Repeat(@"\sqrt{", count))
            + @"\begin{aligned}a\&b\end{aligned}" + new string('}', count);

        var error = Assert.Throws<LatexConversionException>(() => Convert(Nested(122), MathMode.Inline));
        Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
        Assert.Equal(732, error.Position);
        var paragraph = Convert(Nested(121), MathMode.Inline);
        AssertXml(Row(Run("a"), Box(), Run("b")), Assert.Single(paragraph.Descendants(M + "eqArr").Elements(M + "e")));
    }

    [Theory] // W1, W2
    [InlineData(TwoRows, MathMode.Inline, "\\begin{aligned}\n  a\\&b &= c\\\\\n  dd &= e\n\\end{aligned}")]
    [InlineData(TwoRows, MathMode.Display, DisplayRows)]
    [InlineData(@"\begin{aligned}a\;\&\;b&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}a\;\&\;b &= c\end{aligned}")]
    [InlineData(@"\begin{gathered}a\&b\\c\end{gathered}", MathMode.Display, "\\begin{gather*}\n  a\\&b\\\\\n  c\n\\end{gather*}")]
    [InlineData(@"\begin{aligned}\&&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\& &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\&\&&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\&\& &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\&:=b&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\&:=b &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\&:=b&=c\end{aligned}", MathMode.Display, "\\begin{align*}\n  \\&:=b &= c\n\\end{align*}")]
    [InlineData(@"\begin{aligned}\mathrm{a\&b}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\mathrm{a}\mathrm{\&}\mathrm{b} &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\textcolor{red}{a\&b}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\color[HTML]{FF0000}a\color[HTML]{FF0000}\&\color[HTML]{FF0000}b &= c\end{aligned}")]
    [InlineData(@"\begin{align}a\&b&=c\label{x}\\d&=e\end{align}", MathMode.Display,
        "\\begin{align}\n  a\\&b &= c\\label{x}\\\\\n  d &= e\n\\end{align}")]
    [InlineData(@"\begin{split}a\&b&=c\\d&=e\end{split}", MathMode.Display,
        "\\begin{align*}\n  a\\&b &= c\\\\\n  d &= e\n\\end{align*}")]
    [InlineData(@"a\&b\tag{1}", MathMode.Display, @"a\&b\tag{1}")]
    [InlineData(@"\begin{aligned}\begin{aligned}a\&b&=c\end{aligned}&=d\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\begin{aligned}a\&b &= c\end{aligned} &= d\end{aligned}")]
    public void WriterPreservesLiteralAmpersandsOnRoundTrip(string source, MathMode mode, string expected)
    {
        var paragraph = Convert(source, mode);
        var latex = OmmlLatexWriter.Write(Math(paragraph), mode);
        Assert.Equal(expected, latex);
        AssertXml(paragraph, Convert(latex, mode));
    }

    [Fact] // W1
    public void WriterReadsMergedRunsAsReopenedByWord()
    {
        // Word keeps the box but merges the adjacent runs, including the alignment marks.
        var math = new XElement(M + "oMath", new XElement(M + "eqArr",
            Row(Run("a"), Box(), Run("b&=c")), Row(Run("dd&=e"))));
        Assert.Equal(DisplayRows, OmmlLatexWriter.Write(math, MathMode.Display));
    }

    [Fact] // W3
    public void WriterReadsLegacyPlainAmpersandsOutsideRows()
    {
        var plain = new XElement(M + "oMath", Run("a"), Run("&"), Run("b"));
        Assert.Equal(@"a\&b", OmmlLatexWriter.Write(plain, MathMode.Inline));
        var fraction = new XElement(M + "oMath", new XElement(M + "f",
            new XElement(M + "num", Run("&")), new XElement(M + "den", Run("2"))));
        Assert.Equal(@"\frac{\&}{2}", OmmlLatexWriter.Write(fraction, MathMode.Display));
    }
}
