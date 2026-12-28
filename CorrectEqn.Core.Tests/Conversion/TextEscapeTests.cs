using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class TextEscapeTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;
    private const string TwoRows = @"\begin{aligned}\text{\&}&=c\\dd&=e\end{aligned}";
    private const string BetweenLetters = @"\begin{aligned}a\text{\&}b&=c\\dd&=e\end{aligned}";
    private const string Adjacent = @"\begin{aligned}\text{\&}\text{b}&=c\end{aligned}";
    private const string Unescaped = @"\begin{aligned}\text{&}&=c\end{aligned}";
    private const string Mixed = @"\begin{aligned}\text{a\&b}&=c\end{aligned}";

    private static XElement Convert(string source, MathMode mode) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static XElement Math(XElement paragraph) => Assert.Single(paragraph.Descendants(M + "oMath"));
    private static XElement Row(params XElement[] children) => new(M + "e", children);
    private static XElement Run(string value) => new(M + "r",
        new XElement(M + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), value));

    private static XElement Text(string value, string? formatting = null)
    {
        var run = Run(value);
        if (formatting is not null)
            run.AddFirst(new XElement(W + "rPr", new XElement(W + formatting,
                formatting == "color" ? new XAttribute(W + "val", "FF0000") : null)));
        run.AddFirst(new XElement(M + "rPr", new XElement(M + "nor")));
        return run;
    }

    private static XElement Box(string? formatting = null) => new(M + "box", Row(Text("&", formatting)));
    private static XElement SecondRow() => Row(Run("d"), Run("d"), Run("&"), Run("="), Run("e"));

    private static void AssertXml(XElement expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(expected, actual), $"Expected {expected}\nActual {actual}");

    private static void AssertRows(XElement paragraph, params XElement[] expected)
    {
        var rows = Assert.Single(paragraph.Descendants(M + "eqArr")).Elements(M + "e").ToArray();
        Assert.Equal(expected.Length, rows.Length);
        for (var i = 0; i < rows.Length; i++) AssertXml(expected[i], rows[i]);
        Assert.Equal(expected.Descendants(M + "box").Count(), paragraph.Descendants(M + "box").Count());
        Assert.Empty(paragraph.Descendants(M + "r").Attributes());
    }

    [Theory] // C1, C2
    [InlineData(@"\text{\&}", "&")]
    [InlineData(@"\text{a\%b}", "a%b")]
    [InlineData(@"\text{\$5}", "$5")]
    [InlineData(@"\text{\{x\}}", "{x}")]
    [InlineData(@"\text{\&\%\$\#\_\{\}}", "&%$#_{}")]
    [InlineData(@"\textrm{\&}", "&")]
    [InlineData(@"\mbox{a\%b}", "a%b")]
    [InlineData(@"\textbf{\#}", "#", "b")]
    [InlineData(@"\textit{\_}", "_", "i")]
    [InlineData(@"\text{\textbackslash}", @"\")]
    [InlineData(@"\text{a\textbackslash b}", @"a\b")]
    [InlineData(@"\text{a\textbackslash  b}", @"a\b")]
    [InlineData(@"\text{a\textbackslash{}b}", @"a\b")]
    [InlineData(@"\text{a\textbackslash {}b}", @"a\b")]
    [InlineData(@"\text{a\textbackslash{} b}", @"a\ b")]
    [InlineData(@"\text{a\textbackslash{x}}", @"a\{x}")]
    [InlineData(@"\text{\textbackslash\&}", @"\&")]
    [InlineData(@"\text{dir\textbackslash{}temp}", @"dir\temp")]
    [InlineData(@"\text{\label{x}a\&b}", "a&b")]
    [InlineData(@"\text{a%b}", "a%b")]
    [InlineData(@"\text{a{b}c}", "a{b}c")]
    [InlineData(@"\text{\alpha}", @"\alpha")]
    [InlineData(@"\text{\\}", @"\\")]
    [InlineData(@"\text{a\ b}", @"a\ b")]
    [InlineData(@"\text{a~b}", "a~b")]
    [InlineData(@"\text{a^b}", "a^b")]
    [InlineData(@"\text{\textbackslashx}", @"\textbackslashx")]
    [InlineData(@"\mbox{a%$\alpha{b}}", @"a%$\alpha{b}")]
    public void TextCommandsReadOnlySupportedEscapes(string source, string expected, string? formatting = null)
    {
        foreach (var mode in new[] { MathMode.Inline, MathMode.Display })
            AssertXml(new XElement(M + "oMath", Text(expected, formatting)), Math(Convert(source, mode)));
    }

    [Theory] // C3
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void OnlyAnEscapedAmpersandAloneInADirectRowRunIsBoxed(MathMode mode)
    {
        void Check(string source, params XElement[] rows) => AssertRows(Convert(source, mode), rows);

        Check(TwoRows, Row(Box(), Run("&"), Run("="), Run("c")), SecondRow());
        Check(BetweenLetters, Row(Run("a"), Box(), Run("b"), Run("&"), Run("="), Run("c")), SecondRow());
        Check(@"\begin{aligned}\textbf{\&}&=c\\dd&=e\end{aligned}",
            Row(Box("b"), Run("&"), Run("="), Run("c")), SecondRow());
        Check(@"\begin{aligned}\mbox{\&}&=c\end{aligned}", Row(Box(), Run("&"), Run("="), Run("c")));
        Check(Adjacent, Row(Box(), Text("b"), Run("&"), Run("="), Run("c")));
        Check(@"\begin{gathered}\text{\&}\\c\end{gathered}", Row(Box()), Row(Run("c")));
        Check(@"\begin{aligned}\textcolor{red}{\text{\&}}&=c\end{aligned}",
            Row(Box("color"), Run("&"), Run("="), Run("c")));
        Check(Unescaped, Row(Text("&"), Run("&"), Run("="), Run("c")));
        Check(@"\begin{aligned}\text{ \& }&=c\end{aligned}", Row(Text(" & "), Run("&"), Run("="), Run("c")));
        Check(@"\begin{aligned}\text{\&\&}&=c\end{aligned}", Row(Text("&&"), Run("&"), Run("="), Run("c")));
        Check(Mixed, Row(Text("a&b"), Run("&"), Run("="), Run("c")));
        Check(@"\begin{aligned}\frac{\text{\&}}{2}&=c\end{aligned}",
            Row(new XElement(M + "f", new XElement(M + "num", Text("&")), new XElement(M + "den", Run("2"))),
                Run("&"), Run("="), Run("c")));
        Check(@"\xrightarrow[x]{\text{\&}}", Row(Box()),
            Row(new XElement(M + "phant", new XElement(M + "phantPr",
                new XElement(M + "show", new XAttribute(M + "val", "0")),
                new XElement(M + "zeroAsc", new XAttribute(M + "val", "1")),
                new XElement(M + "zeroDesc", new XAttribute(M + "val", "1"))), Row(Run("x")))));
    }

    [Theory] // C3
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void CasesAndStandaloneTextHaveNoBoxesOrRunAttributes(MathMode mode)
    {
        var cases = Convert(@"\begin{cases}\text{\&}&c\end{cases}", mode);
        AssertXml(new XElement(M + "mr", Row(Text("&")), Row(Run("c"))), Assert.Single(cases.Descendants(M + "mr")));
        var standalone = Convert(@"\text{\&}", mode);
        AssertXml(new XElement(M + "oMath", Text("&")), Math(standalone));
        foreach (var paragraph in new[] { cases, standalone })
        {
            Assert.Empty(paragraph.Descendants(M + "eqArr"));
            Assert.Empty(paragraph.Descendants(M + "box"));
            Assert.Empty(paragraph.Descendants(M + "r").Attributes());
        }
    }

    [Fact] // C3
    public void NumberedRowsBoxTextAndKeepTheNumberRuns()
    {
        static XElement Field(string type) => new(M + "r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", type)));
        static XElement NumberedRow(XElement first, string last) => Row(first, Run("&"), Run("="), Run(last),
            Run("#"), Run("("), Field("begin"),
            new XElement(M + "r", new XElement(W + "instrText", new XAttribute(XNamespace.Xml + "space", "preserve"),
                @" SEQ Equation \* ARABIC ")), Field("separate"), Run("1"), Field("end"), Run(")"));

        AssertRows(Convert(@"\text{\&}\tag{1}", MathMode.Display), Row(Box(), Run("#"), Run("("), Text("1"), Run(")")));
        AssertRows(Convert(@"\begin{align}\text{\&}&=c\\d&=e\end{align}", MathMode.Display),
            NumberedRow(Box(), "c"), NumberedRow(Run("d"), "e"));
    }

    [Fact] // C4
    public void TextEscapesAreReadAfterMacroExpansion()
    {
        var amp = LatexMacros.Parse(@"\newcommand{\amp}{\&}");
        var row = new LatexInput(@"\begin{aligned}\text{\amp}&=c\end{aligned}", MathMode.Inline);
        AssertRows(OmmlConverter.Convert(row, amp), Row(Box(), Run("&"), Run("="), Run("c")));

        var pct = LatexMacros.Parse(@"\newcommand{\pct}[1]{\text{#1\%}}");
        var paragraph = OmmlConverter.Convert(new LatexInput(@"\pct{50}", MathMode.Inline), pct);
        AssertXml(new XElement(M + "oMath", Text("50%")), Math(paragraph));
    }

    [Fact] // C4
    public void ApproximateMultlineBoxesTheEscapedAmpersand()
    {
        var input = new LatexInput(@"\begin{multline}\text{\&}\\c\end{multline}", MathMode.Display);
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Single(result.Approximations);
        Assert.Single(result.Paragraph.Descendants(M + "box"));
        AssertXml(Row(Box()), Assert.Single(result.Paragraph.Descendants(M + "eqArr")).Elements(M + "e").First());
    }

    [Theory] // C5
    [InlineData(@"\textbackslash", LatexErrorKind.UnsupportedCommand, 0)]
    [InlineData(@"\text{\textbackslash", LatexErrorKind.UnbalancedGroup, 20)]
    [InlineData(@"\text{a\}", LatexErrorKind.UnbalancedGroup, 9)]
    public void UnsupportedAndUnbalancedInputsKeepTheirErrors(string source, LatexErrorKind kind, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, MathMode.Inline));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
    }

    [Fact] // C6
    public void BoxCountsTowardsTheNestingLimit()
    {
        static string Nested(int count) => string.Concat(Enumerable.Repeat(@"\sqrt{", count))
            + @"\begin{aligned}a\text{\&}b\end{aligned}" + new string('}', count);

        var error = Assert.Throws<LatexConversionException>(() => Convert(Nested(122), MathMode.Inline));
        Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
        Assert.Equal(732, error.Position);
        AssertRows(Convert(Nested(121), MathMode.Inline), Row(Run("a"), Box(), Run("b")));
    }

    [Theory] // W1
    [InlineData(@"\text{a\&b}", @"\text{a\&b}")]
    [InlineData(@"\text{a\%b}", @"\text{a\%b}")]
    [InlineData(@"\text{\&\%\$\#\_\{\}}", @"\text{\&\%\$\#\_\{\}}")]
    [InlineData(@"\text{\textbackslash}", @"\text{\textbackslash}")]
    [InlineData(@"\text{a\textbackslash  b}", @"\text{a\textbackslash{}b}")]
    [InlineData(@"\text{a\textbackslash{} b}", @"\text{a\textbackslash{} b}")]
    [InlineData(@"\text{a\textbackslash{x}}", @"\text{a\textbackslash\{x\}}")]
    [InlineData(@"\text{\textbackslash\&}", @"\text{\textbackslash\&}")]
    [InlineData(@"\text{\textbackslashx}", @"\text{\textbackslash{}textbackslashx}")]
    [InlineData(@"\text{a%b}", @"\text{a\%b}")]
    [InlineData(@"\text{a{b}c}", @"\text{a\{b\}c}")]
    [InlineData(@"\text{\alpha}", @"\text{\textbackslash{}alpha}")]
    [InlineData(@"\text{\\}", @"\text{\textbackslash\textbackslash}")]
    [InlineData(@"\text{a\ b}", @"\text{a\textbackslash{} b}")]
    [InlineData(@"\mbox{a%$\alpha{b}}", @"\text{a\%\$\textbackslash{}alpha\{b\}}")]
    [InlineData(@"\text{a~b}", @"\text{a~b}")]
    [InlineData(@"\text{a^b}", @"\text{a^b}")]
    [InlineData(TwoRows, "\\begin{align*}\n  \\text{\\&} &= c\\\\\n  dd &= e\n\\end{align*}")]
    [InlineData(TwoRows, "\\begin{aligned}\n  \\text{\\&} &= c\\\\\n  dd &= e\n\\end{aligned}", MathMode.Inline)]
    [InlineData(BetweenLetters, "\\begin{aligned}\n  a\\text{\\&}b &= c\\\\\n  dd &= e\n\\end{aligned}", MathMode.Inline)]
    [InlineData(Adjacent, "\\begin{align*}\n  \\text{\\&}\\text{b} &= c\n\\end{align*}")]
    [InlineData(Unescaped, "\\begin{align*}\n  \\text{&} &= c\n\\end{align*}")]
    [InlineData(Mixed, "\\begin{align*}\n  \\text{a\\&b} &= c\n\\end{align*}")]
    [InlineData(@"\text{\&}\tag{1}", @"\text{\&}\tag{1}")]
    [InlineData(@"\begin{matrix}\& &\text{A&B}\\&x\end{matrix}",
        "\\begin{matrix}\n  \\& & \\text{A\\&B}\\\\\n  & x\n\\end{matrix}")]
    public void WriterEscapesTextAndReproducesTheParagraph(string source, string expected, MathMode mode = MathMode.Display)
    {
        var paragraph = Convert(source, mode);
        var latex = OmmlLatexWriter.Write(Math(paragraph), mode);
        Assert.Equal(expected, latex);
        AssertXml(paragraph, Convert(latex, mode));
    }

    [Theory] // W2
    [InlineData("50%", @"x\text{50\%}")]
    [InlineData("a&b", @"x\text{a\&b}")]
    [InlineData("{x}", @"x\text{\{x\}}")]
    [InlineData("a{b", @"x\text{a\{b}")]
    [InlineData("a}b", @"x\text{a\}b}")]
    [InlineData(@"dir\temp", @"x\text{dir\textbackslash{}temp}")]
    [InlineData(@"\", @"x\text{\textbackslash}")]
    [InlineData("x % y", @"x\text{x \% y}")]
    [InlineData("a^b", @"x\text{a^b}")]
    public void WriterReadsTextTypedInWord(string value, string expected)
    {
        var math = new XElement(M + "oMath", Run("x"), Text(value));
        Assert.Equal(expected, OmmlLatexWriter.Write(math, MathMode.Display));
    }

    [Theory] // W3
    [InlineData(@"\&", @"\text{\textbackslash\&}")]
    [InlineData(@"a\%b", @"\text{a\textbackslash\%b}")]
    [InlineData(@"\alpha", @"\text{\textbackslash{}alpha}")]
    [InlineData(@"\\", @"\text{\textbackslash\textbackslash}")]
    public void WriterPreservesBackslashesInLegacyText(string value, string expected)
    {
        var math = new XElement(M + "oMath", Text(value));
        Assert.Equal(expected, OmmlLatexWriter.Write(math, MathMode.Display));
    }

    [Fact] // W3
    public void WriterPreservesLegacyUnboxedTextInRows()
    {
        var plain = new XElement(M + "oMath", new XElement(M + "eqArr",
            Row(Text("&"), Run("&"), Run("="), Run("c")), SecondRow()));
        Assert.Equal("\\begin{align*}\n  \\text{&} &= c\\\\\n  dd &= e\n\\end{align*}",
            OmmlLatexWriter.Write(plain, MathMode.Display));
        var escaped = new XElement(M + "oMath", new XElement(M + "eqArr",
            Row(Text(@"\&"), Run("&"), Run("="), Run("c"))));
        Assert.Equal("\\begin{align*}\n  \\text{\\textbackslash\\&} &= c\n\\end{align*}",
            OmmlLatexWriter.Write(escaped, MathMode.Display));
    }
}
