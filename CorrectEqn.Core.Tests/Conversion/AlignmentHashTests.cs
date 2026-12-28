using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AlignmentHashTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;
    private const string TwoRows = @"\begin{aligned}a\#b&=c\\dd&=e\end{aligned}";
    private const string TextRows = @"\begin{aligned}\text{\#}&=c\\dd&=e\end{aligned}";
    private const string Tagged = @"x\#y\tag{1}";
    private const string Labeled = @"\begin{align}a\#b&=c\label{x}\\d&=e\end{align}";

    private static XElement Convert(string source, MathMode mode) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static XElement Math(XElement paragraph) => Assert.Single(paragraph.Descendants(M + "oMath"));
    private static XElement ArrayOf(params XElement[] rows) => new(M + "eqArr", rows);
    private static XElement Numbered(XElement row) => new(M + "eqArr",
        new XElement(M + "eqArrPr", new XElement(M + "maxDist", new XAttribute(M + "val", "1"))), row);
    private static XElement Row(params XElement[] children) => new(M + "e", children);
    private static XElement Aligned(params XElement[] left) => Row([.. left, Run("&"), Run("="), Run("c")]);
    private static XElement Box(XElement run) => new(M + "box", Row(run));
    private static XElement Hash() => Box(Run("#"));
    private static XElement Run(string value, string? style = null, XElement? wordProperty = null) => new(M + "r",
        style is null ? null : new XElement(M + "rPr", style == "nor" ? new XElement(M + "nor")
            : new XElement(M + "sty", new XAttribute(M + "val", style))),
        wordProperty is null ? null : new XElement(W + "rPr", wordProperty),
        new XElement(M + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), value));
    private static XElement Text(string value, XElement? property = null) => Run(value, "nor", property);
    private static XElement Red() => new(W + "color", new XAttribute(W + "val", "FF0000"));

    private static void AssertXml(XElement expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(expected, actual), $"Expected {expected}\nActual {actual}");

    private static void AssertArray(string source, MathMode mode, XElement expected) =>
        AssertXml(expected, Assert.Single(Math(Convert(source, mode)).Elements()));

    [Theory] // C1
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void LiteralHashesKeepTheirFormattingAndNeighbors(MathMode mode)
    {
        void Check(string source, params XElement[] rows) => AssertArray(source, mode, ArrayOf(rows));

        Check(TwoRows, Aligned(Run("a"), Hash(), Run("b")), Row(Run("d"), Run("d"), Run("&"), Run("="), Run("e")));
        Check(@"\begin{aligned}\mathrm{a\#b}&=c\end{aligned}", Aligned(Run("a", "p"), Box(Run("#", "p")), Run("b", "p")));
        Check(@"\begin{aligned}\textcolor{red}{a\#b}&=c\end{aligned}",
            Aligned(Run("a", wordProperty: Red()), Box(Run("#", wordProperty: Red())), Run("b", wordProperty: Red())));
        Check(@"\begin{aligned}a\;\#\;b&=c\end{aligned}", Aligned(Run("a"), Run("\u2004"), Hash(), Run("\u2004"), Run("b")));
        Check(@"\begin{aligned}\#\#&=c\end{aligned}", Aligned(Hash(), Hash()));
        Check(@"\begin{aligned}\&\#&=c\end{aligned}", Aligned(Box(Run("&")), Hash()));
        Check(@"\begin{aligned}\begin{aligned}a\#b&=c\end{aligned}&=d\end{aligned}",
            Row(ArrayOf(Aligned(Run("a"), Hash(), Run("b"))), Run("&"), Run("="), Run("d")));
    }

    [Fact] // C2
    public void TaggedDisplayEquationDistinguishesTheLiteralHashFromTheNumberSeparator()
    {
        AssertArray(Tagged, MathMode.Display, Numbered(Row(Run("x"), Hash(), Run("y"), Run("#"), Run("("), Text("1"), Run(")"))));
        var error = Assert.Throws<LatexConversionException>(() => Convert(Tagged, MathMode.Inline));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
        Assert.Equal(4, error.Position);
    }

    [Theory] // C2
    [InlineData(Tagged, MathMode.Display, 1, 0, 1)]
    [InlineData(@"\begin{equation}x\#y\end{equation}", MathMode.Display, 1, 0, 1)]
    [InlineData(@"\begin{align}a\#b&=c&x&=y\\dd&=e&z&=w\end{align}", MathMode.Display, 2, 3, 1)]
    [InlineData(@"\begin{gather}a\#b\\c\end{gather}", MathMode.Display, 2, 0, 1)]
    [InlineData(@"\begin{split}a\#b&=c\\d&=e\end{split}", MathMode.Inline, 2, 1, 0)]
    [InlineData(@"\begin{split}a\#b&=c\\d&=e\end{split}", MathMode.Display, 2, 1, 0)]
    [InlineData(@"\begin{gathered}a\#b\\c\end{gathered}", MathMode.Inline, 2, 0, 0)]
    [InlineData(@"\begin{gathered}a\#b\\c\end{gathered}", MathMode.Display, 2, 0, 0)]
    public void AlignmentPointsAndNumberSeparatorsRemainPlainRuns(string source, MathMode mode, int rowCount,
        int alignments, int separators)
    {
        var paragraph = Convert(source, mode);
        var rows = Assert.Single(paragraph.Descendants(M + "eqArr")).Elements(M + "e").ToArray();
        Assert.Equal(rowCount, rows.Length);
        var box = Assert.Single(paragraph.Descendants(M + "box"));
        Assert.Same(rows[0], box.Parent);
        AssertXml(Hash(), box);
        var alignment = Run("&");
        var separator = Run("#");
        foreach (var row in rows)
        {
            var runs = row.Elements(M + "r");
            Assert.Equal(alignments, runs.Count(run => XNode.DeepEquals(run, alignment)));
            Assert.Equal(separators, runs.Count(run => XNode.DeepEquals(run, separator)));
        }
    }

    [Theory] // C3
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void ArrowBoxesTheUpperRowAndBothCopiesOfANestedLowerRow(MathMode mode)
    {
        var arrow = Convert(@"\xrightarrow[x]{a\#b}", mode);
        var phantom = new XElement(M + "phant", new XElement(M + "phantPr",
            new XElement(M + "show", new XAttribute(M + "val", "0")),
            new XElement(M + "zeroAsc", new XAttribute(M + "val", "1")),
            new XElement(M + "zeroDesc", new XAttribute(M + "val", "1"))), Row(Run("x")));
        AssertXml(ArrayOf(Row(Run("a"), Hash(), Run("b")), Row(phantom)), Assert.Single(arrow.Descendants(M + "eqArr")));
        AssertXml(new XElement(M + "lim", Run("x")), Assert.Single(arrow.Descendants(M + "lim")));

        var nested = Convert(@"\xleftarrow[\begin{aligned}a\#b&=c\end{aligned}]{x}", mode);
        foreach (var name in new[] { "phant", "lim" })
            AssertXml(ArrayOf(Aligned(Run("a"), Hash(), Run("b"))), Assert.Single(nested.Descendants(M + name).Descendants(M + "eqArr")));
    }

    [Theory] // C4
    [InlineData(@"a\#b")]
    [InlineData(@"\#")]
    [InlineData(@"x^{a\#b}")]
    [InlineData(@"\frac{\#}{2}")]
    [InlineData(@"\begin{cases}a\#b&c\end{cases}")]
    [InlineData(@"\begin{matrix}a\#b\end{matrix}")]
    [InlineData(@"\begin{aligned}\#^2&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\frac{a\#b}{2}&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}{\scriptstyle a\#b}&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\left(a\#b\right)&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\sqrt{a\#b}&=c\end{aligned}")]
    [InlineData(@"\begin{aligned}\operatorname{a\#b}x&=c\end{aligned}", "a#b", "p")]
    public void HashesOutsideRowsOrInStructuresStayUnboxed(string source, string text = "#", string? style = null)
    {
        foreach (var mode in new[] { MathMode.Inline, MathMode.Display })
        {
            var math = Math(Convert(source, mode));
            var literal = Assert.Single(math.Descendants(M + "r"), run => run.Value.Contains("#"));
            AssertXml(Run(text, style), literal);
            Assert.DoesNotContain(literal.Ancestors(M + "box"), box => box.Element(M + "boxPr") is null
                && box.Element(M + "e")?.Elements().SequenceEqual([literal]) == true);
            if (source == @"a\#b")
                AssertXml(new XElement(M + "oMath", Run("a"), Run("#"), Run("b")), math);
        }
    }

    [Fact] // C5
    public void IsolatedEscapedTextHashesKeepTheirFormatting()
    {
        static void Check(string source, params XElement[] rows) => AssertArray(source, MathMode.Display, ArrayOf(rows));

        Check(TextRows, Aligned(Box(Text("#"))), Row(Run("d"), Run("d"), Run("&"), Run("="), Run("e")));
        Check(@"\begin{aligned}a\text{\#}b&=c\end{aligned}", Aligned(Run("a"), Box(Text("#")), Run("b")));
        Check(@"\begin{aligned}\textbf{\#}&=c\end{aligned}", Aligned(Box(Text("#", new XElement(W + "b")))));
        Check(@"\begin{aligned}\textit{\#}&=c\end{aligned}", Aligned(Box(Text("#", new XElement(W + "i")))));
        Check(@"\begin{aligned}\mbox{\#}&=c\end{aligned}", Aligned(Box(Text("#"))));
        Check(@"\begin{aligned}\textrm{\#}&=c\end{aligned}", Aligned(Box(Text("#"))));
        Check(@"\begin{aligned}\text{\#}\text{b}&=c\end{aligned}", Aligned(Box(Text("#")), Text("b")));
        Check(@"\begin{aligned}\textcolor{red}{\text{\#}}&=c\end{aligned}", Aligned(Box(Text("#", Red()))));
        Check(@"\begin{gathered}\text{\#}\\c\end{gathered}", Row(Box(Text("#"))), Row(Run("c")));
        AssertArray(@"\text{\#}\tag{1}", MathMode.Display, Numbered(Row(Box(Text("#")), Run("#"), Run("("), Text("1"), Run(")"))));
    }

    [Fact] // C6
    public void UnescapedMixedAndNestedTextStaysUnboxed()
    {
        static void Check(string source, XElement expected) => AssertArray(source, MathMode.Display, ArrayOf(Aligned(expected)));

        Check(@"\begin{aligned}\text{#}&=c\end{aligned}", Text("#"));
        Check(@"\begin{aligned}\text{ \# }&=c\end{aligned}", Text(" # "));
        Check(@"\begin{aligned}\text{\#\#}&=c\end{aligned}", Text("##"));
        Check(@"\begin{aligned}\text{a\#b}&=c\end{aligned}", Text("a#b"));
        Check(@"\begin{aligned}\text{\&\#}&=c\end{aligned}", Text("&#"));
        Check(@"\begin{aligned}\frac{\text{\#}}{2}&=c\end{aligned}",
            new XElement(M + "f", new XElement(M + "num", Text("#")), new XElement(M + "den", Run("2"))));
    }

    [Theory] // C7
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void UngroupedStyleArgumentAndMacroExpansionKeepTheLiteralHash(MathMode mode)
    {
        AssertArray(@"\begin{aligned}\mathbf\#&=c\end{aligned}", mode, ArrayOf(Aligned(Box(Run("#", "b")))));
        var macros = LatexMacros.Parse(@"\newcommand{\hash}{\#}");
        var expanded = OmmlConverter.Convert(new LatexInput(@"\begin{aligned}a\hash b&=c\end{aligned}", mode), macros);
        AssertXml(ArrayOf(Aligned(Run("a"), Hash(), Run("b"))), Assert.Single(Math(expanded).Elements()));
        AssertXml(Convert(@"\begin{aligned}a\#b&=c\end{aligned}", mode), expanded);
    }

    [Theory] // C8
    [InlineData(@"\begin{multline}a\#b\\c\end{multline}", @"\begin{gather}c\end{gather}")]
    [InlineData(@"\begin{multline*}a\#b\\c\end{multline*}", @"\begin{gather*}c\end{gather*}")]
    public void MultlineBoxesTheHashAndKeepsFinalRowNumbering(string source, string lastLine)
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Display), LatexMacros.Empty);
        Assert.Single(result.Approximations);
        var last = Assert.Single(Convert(lastLine, MathMode.Display).Descendants(M + "eqArr").Elements(M + "e"));
        Assert.Collection(result.Paragraph.Descendants(M + "eqArr").Elements(M + "e"),
            first => AssertXml(Row(Run("a"), Hash(), Run("b")), first),
            second => AssertXml(last, second));
    }

    [Theory] // C8
    [InlineData(TwoRows, MathMode.Inline)]
    [InlineData(TwoRows, MathMode.Display)]
    [InlineData(TextRows, MathMode.Inline)]
    [InlineData(TextRows, MathMode.Display)]
    public void ApproximateConversionMatchesStrictConversion(string source, MathMode mode)
    {
        var input = new LatexInput(source, mode);
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Empty(result.Approximations);
        Assert.Single(result.Paragraph.Descendants(M + "box"));
        AssertXml(OmmlConverter.Convert(input), result.Paragraph);
    }

    [Fact] // C9
    public void LiteralHashStaysOutsideTheNumberBookmark()
    {
        static XElement Start(string name) => new(W + "bookmarkStart", new XAttribute(W + "name", name), new XAttribute(W + "id", "0"));
        static XElement End() => new(W + "bookmarkEnd", new XAttribute(W + "id", "0"));
        static XElement Field(string type) => new(M + "r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", type)));

        AssertArray(@"x\#\label{e}\tag{1}", MathMode.Display,
            Numbered(Row(Run("x"), Hash(), Run("#"), Run("("), Start("CEq_e"), Text("1"), End(), Run(")"))));
        var rows = Math(Convert(Labeled, MathMode.Display)).Elements(M + "eqArr").Elements(M + "e");
        AssertXml(Row(Run("a"), Hash(), Run("b"), Run("&"), Run("="), Run("c"), Run("#"), Run("("),
            Start("CEq_x"), Field("begin"),
            new XElement(M + "r", new XElement(W + "instrText", new XAttribute(XNamespace.Xml + "space", "preserve"),
                @" SEQ Equation \* ARABIC ")),
            Field("separate"), Run("1"), Field("end"), End(), Run(")")), rows.First());
    }

    [Theory] // L1
    [InlineData(@"a\#b")]
    [InlineData(@"\text{\#}")]
    public void HashBoxCountsTowardsTheNestingLimit(string body)
    {
        string Nested(int count) => string.Concat(Enumerable.Repeat(@"\sqrt{", count))
            + @"\begin{aligned}" + body + @"\end{aligned}" + new string('}', count);

        var error = Assert.Throws<LatexConversionException>(() => Convert(Nested(122), MathMode.Inline));
        Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
        Assert.Equal(732, error.Position);
        var paragraph = Convert(Nested(121), MathMode.Inline);
        var expected = body == @"a\#b" ? Row(Run("a"), Hash(), Run("b")) : Row(Box(Text("#")));
        AssertXml(expected, Assert.Single(paragraph.Descendants(M + "eqArr").Elements(M + "e")));
    }

    [Theory] // W1
    [InlineData(TwoRows, MathMode.Inline, "\\begin{aligned}\n  a\\#b &= c\\\\\n  dd &= e\n\\end{aligned}")]
    [InlineData(TwoRows, MathMode.Display, "\\begin{align*}\n  a\\#b &= c\\\\\n  dd &= e\n\\end{align*}")]
    [InlineData(@"\begin{aligned}a\;\#\;b&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}a\;\#\;b &= c\end{aligned}")]
    [InlineData(@"\begin{gathered}a\#b\\c\end{gathered}", MathMode.Display,
        "\\begin{gather*}\n  a\\#b\\\\\n  c\n\\end{gather*}")]
    [InlineData(@"\begin{aligned}\#&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\# &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\#\#&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\#\# &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\&\#&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\&\# &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\#:=b&=c\end{aligned}", MathMode.Inline, @"\begin{aligned}\#:=b &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\#:=b&=c\end{aligned}", MathMode.Display,
        "\\begin{align*}\n  \\#:=b &= c\n\\end{align*}")]
    [InlineData(@"\begin{aligned}\mathrm{a\#b}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\mathrm{a}\mathrm{\#}\mathrm{b} &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\textcolor{red}{a\#b}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\color[HTML]{FF0000}a\color[HTML]{FF0000}\#\color[HTML]{FF0000}b &= c\end{aligned}")]
    [InlineData(Labeled, MathMode.Display, "\\begin{align}\n  a\\#b &= c\\label{x}\\\\\n  d &= e\n\\end{align}")]
    [InlineData(@"\begin{split}a\#b&=c\\d&=e\end{split}", MathMode.Display,
        "\\begin{align*}\n  a\\#b &= c\\\\\n  d &= e\n\\end{align*}")]
    [InlineData(@"\begin{gather}a\#b\\c\end{gather}", MathMode.Display,
        "\\begin{gather}\n  a\\#b\\\\\n  c\n\\end{gather}")]
    [InlineData(Tagged, MathMode.Display, Tagged)]
    [InlineData(@"x\#\label{e}\tag{1}", MathMode.Display, @"x\#\tag{1}\label{e}")]
    [InlineData(@"\begin{equation}x\#y\end{equation}", MathMode.Display, "\\begin{equation}\n  x\\#y\n\\end{equation}")]
    [InlineData(@"\begin{aligned}\begin{aligned}a\#b&=c\end{aligned}&=d\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\begin{aligned}a\#b &= c\end{aligned} &= d\end{aligned}")]
    [InlineData(@"\xrightarrow[x]{a\#b}", MathMode.Inline, @"\xrightarrow[x]{a\#b}")]
    [InlineData(@"\begin{aligned}\text{\#}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\text{\#} &= c\end{aligned}")]
    [InlineData(@"\begin{gathered}\text{\#}\\c\end{gathered}", MathMode.Display,
        "\\begin{gather*}\n  \\text{\\#}\\\\\n  c\n\\end{gather*}")]
    [InlineData(@"\text{\#}\tag{1}", MathMode.Display, @"\text{\#}\tag{1}")]
    [InlineData(@"\begin{aligned}\text{\#}\text{b}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\text{\#}\text{b} &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\textcolor{red}{\text{\#}}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\color[HTML]{FF0000}\text{\#} &= c\end{aligned}")]
    [InlineData(@"\begin{aligned}\text{#}&=c\end{aligned}", MathMode.Inline,
        @"\begin{aligned}\text{#} &= c\end{aligned}")]
    public void WriterPreservesLiteralHashesOnRoundTrip(string source, MathMode mode, string expected)
    {
        var paragraph = Convert(source, mode);
        var latex = OmmlLatexWriter.Write(Math(paragraph), mode);
        Assert.Equal(expected, latex);
        AssertXml(paragraph, Convert(latex, mode));
    }

    [Fact] // W2
    public void WriterReadsMergedRunsAsReopenedByWord()
    {
        var tagged = new XElement(M + "oMath", Numbered(Row(Run("x"), Hash(), Run("y#("), Text("1"), Run(")"))));
        Assert.Equal(Tagged, OmmlLatexWriter.Write(tagged, MathMode.Display));
        var aligned = new XElement(M + "oMath", ArrayOf(Row(Run("a"), Hash(), Run("b&=c"))));
        Assert.Equal(@"\begin{aligned}a\#b &= c\end{aligned}", OmmlLatexWriter.Write(aligned, MathMode.Inline));
    }

    [Fact] // W3
    public void WriterRefusesLegacyMathHashesInRowsBeforeAndAfterWordMergesRuns()
    {
        static void Refused(XElement array, MathMode mode) =>
            Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(new XElement(M + "oMath", array), mode));

        Refused(Numbered(Row(Run("x"), Run("#"), Run("y"), Run("#"), Run("("), Text("1"), Run(")"))), MathMode.Display);
        Refused(ArrayOf(Row(Run("x"), Run("#"), Run("y"))), MathMode.Inline);
        Refused(ArrayOf(Aligned(Run("a"), Run("#"), Run("b"))), MathMode.Inline);
        Refused(Numbered(Row(Run("x#y#("), Text("1"), Run(")"))), MathMode.Display);
        Refused(ArrayOf(Row(Run("x#y"))), MathMode.Inline);
        Refused(ArrayOf(Row(Run("a#b&=c"))), MathMode.Inline);
    }

    [Fact] // W4
    public void LegacyTextHashesInRowsAndMathHashesElsewhereRoundTrip()
    {
        static void Check(MathMode mode, string expected, params XElement[] children)
        {
            var math = new XElement(M + "oMath", children);
            var latex = OmmlLatexWriter.Write(math, mode);
            Assert.Equal(expected, latex);
            AssertXml(math, Math(Convert(latex, mode)));
        }

        Check(MathMode.Inline, @"\begin{aligned}\text{#} &= c\end{aligned}", ArrayOf(Aligned(Text("#"))));
        Check(MathMode.Display, @"\text{#}\tag{1}", Numbered(Row(Text("#"), Run("#"), Run("("), Text("1"), Run(")"))));
        Check(MathMode.Inline, @"a\#b", Run("a"), Run("#"), Run("b"));
        Check(MathMode.Display, @"\frac{\#}{2}",
            new XElement(M + "f", new XElement(M + "num", Run("#")), new XElement(M + "den", Run("2"))));
    }
}
