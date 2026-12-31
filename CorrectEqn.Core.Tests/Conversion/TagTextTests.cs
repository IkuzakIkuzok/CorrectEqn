using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class TagTextTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;

    private static XElement Convert(string source, LatexMacros? macros = null) =>
        Assert.Single(OmmlConverter.Convert(new LatexInput(source, MathMode.Display), macros ?? LatexMacros.Empty)
            .Descendants(M + "oMath"));

    private static XElement Row(params XElement[] items) => new(M + "e", items);
    private static XElement Run(string value, XElement? properties = null) => new(M + "r", properties,
        new XElement(M + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), value));
    private static XElement Text(string value) => Run(value, new XElement(M + "rPr", new XElement(M + "nor")));
    private static XElement Box(XElement run) => new(M + "box", Row(run));
    private static XElement Start(string name) => new(W + "bookmarkStart", new XAttribute(W + "name", name), new XAttribute(W + "id", "0"));
    private static XElement End() => new(W + "bookmarkEnd", new XAttribute(W + "id", "0"));
    private static XElement Field(string type) => new(M + "r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", type)));
    private static XElement[] SequenceField() =>
    [
        Field("begin"),
        new XElement(M + "r", new XElement(W + "instrText", new XAttribute(XNamespace.Xml + "space", "preserve"),
            @" SEQ Equation \* ARABIC ")),
        Field("separate"), Run("1"), Field("end"),
    ];

    private static void AssertNumber(XElement row, params XElement[] expected)
    {
        var separator = Assert.Single(row.Elements(M + "r"), run => run.Value == "#");
        var actual = Row([.. separator.ElementsAfterSelf()]);
        Assert.Empty(row.Descendants(M + "r").Attributes());
        Assert.True(XNode.DeepEquals(Row(expected), actual), $"Expected {Row(expected)}\nActual {actual}");
    }

    private static void AssertTag(string source, params XElement[] runs) =>
        AssertNumber(Assert.Single(Convert(source).Elements(M + "eqArr").Elements(M + "e")), [Run("("), .. runs, Run(")")]);

    [Theory] // C1
    [InlineData(@"x\tag{A}", "A")]
    [InlineData(@"x\tag{1}", "1")]
    [InlineData(@"x\tag{a\&b}", "a&b")]
    [InlineData(@"x\tag{50\%}", "50%")]
    [InlineData(@"x\tag{a&b}", "a&b")]
    [InlineData(@"x\tag{#1}", "#1")]
    [InlineData(@"x\tag{\{x\} \$5 a\_b}", "{x} $5 a_b")]
    [InlineData(@"x\tag{ a }", " a ")]
    [InlineData(@"x\tag{a%b}", "a%b")]
    [InlineData(@"x\tag{\label{q}a}", @"\label{q}a")]
    [InlineData(@"x\tag{a\textbackslash b}", @"a\b")]
    [InlineData(@"x\tag{a\textbackslash   {} b}", @"a\ b")]
    [InlineData(@"x\tag{\alpha\\\textbackslashx~^_}", @"\alpha\\\textbackslashx~^_")]
    [InlineData(@"x\tag{{a}}", "{a}")]
    [InlineData(@"x\tag{\&\#}", "&#")]
    public void TextIsOneUprightRun(string source, string expected) => AssertTag(source, Text(expected));

    [Fact] // C1
    public void MathUsesOrdinaryRunsAndItsOwnColor()
    {
        AssertTag(@"x\tag{$A$}", Run("A"));
        AssertTag(@"x\tag{a$\alpha$b}", Text("a"), Run("\u03B1"), Text("b"));
        AssertTag(@"x\tag{$\mathrm{d}x$}", Run("d", new XElement(M + "rPr",
            new XElement(M + "sty", new XAttribute(M + "val", "p")))), Run("x"));
        AssertTag(@"x\tag{$\,$}", Run("\u2009"));
        AssertTag(@"\color{red}x\tag{$A$}", Run("A"));
        AssertTag(@"x\tag{$\color{red}A$}", Run("A", new XElement(W + "rPr",
            new XElement(W + "color", new XAttribute(W + "val", "FF0000")))));
    }

    [Fact] // C1
    public void BoxesProtectIsolatedCharacters()
    {
        AssertTag(@"x\tag{\&}", Box(Text("&")));
        AssertTag(@"x\tag{#}", Box(Text("#")));
        AssertNumber(Assert.Single(Convert(@"x\tag*{\#}").Descendants(M + "eqArr").Elements(M + "e")), Box(Text("#")));
        AssertTag(@"x\tag{$\#$1}", Box(Run("#")), Text("1"));
        AssertTag(@"x\tag{$a\&b$}", Run("a"), Box(Run("&")), Run("b"));
    }

    [Fact] // C1
    public void BookmarksEncloseOnlyTheNumberAndEmptyStarsKeepARun()
    {
        AssertTag(@"x\tag{$ $}");
        AssertTag(@"x\tag{}");
        AssertTag(@"x\label{e}\tag{a\&b}", Start("CEq_e"), Text("a&b"), End());
        AssertNumber(Assert.Single(Convert(@"x\tag*{}").Descendants(M + "e")), Run(""));
        AssertNumber(Assert.Single(Convert(@"x\tag*{$ $}").Descendants(M + "e")), Run(""));
        AssertNumber(Assert.Single(Convert(@"x\label{e}\tag*{}").Descendants(M + "e")), Start("CEq_e"), Run(""), End());
    }

    [Fact] // C1
    public void ATagLeavesTheNextAutomaticNumberIntact()
    {
        var math = Convert(@"\begin{align}a&=b\tag{x\&y}\\c&=d\end{align}");
        Assert.Collection(math.Descendants(M + "e"),
            row => AssertNumber(row, Run("("), Text("x&y"), Run(")")),
            row => AssertNumber(row, [Run("("), .. SequenceField(), Run(")")]));
    }

    [Fact] // C2
    public void EscapesAreReadAfterMacroExpansion()
    {
        var math = Convert(@"x\tag{\amp}", LatexMacros.Parse(@"\newcommand{\amp}{\&}"));
        AssertNumber(Assert.Single(math.Elements(M + "eqArr").Elements(M + "e")), Run("("), Box(Text("&")), Run(")"));
    }

    private static void AssertError(string source, LatexErrorKind kind, int position, string? detail = null, MathMode mode = MathMode.Display)
    {
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(source, mode)));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    [Theory] // C3
    [InlineData(@"x\label{e}\tag{\&}", 15)]
    [InlineData(@"x\label{e}\tag{\&$A$}", 15)]
    [InlineData(@"x\label{e}\tag{$A$\#}", 18)]
    [InlineData(@"x\tag{$\frac12$}", 6)]
    [InlineData(@"x\tag{$\alpha_1$}", 6)]
    [InlineData(@"x\tag{$a", 6, LatexErrorKind.UnclosedDelimiter, "$")]
    [InlineData(@"x\tag{$a}$", 6, LatexErrorKind.UnclosedDelimiter, "$")]
    [InlineData(@"x\tag{$\tag{1}$}", 7)]
    [InlineData(@"x\tag{$a&b$}", 8)]
    [InlineData(@"x\tag{$a\\b$}", 8)]
    [InlineData(@"x\label{e}\tag{$\#$}", 16)]
    [InlineData(@"x\label{e}\tag{$\text{&}$}", 15)]
    [InlineData(@"x\label{e}\tag{$\text{&}\&$}", 15)]
    [InlineData(@"x\tag{$\text{a\&b}\&$}\label{e}", 18)]
    [InlineData(@"x\tag{#}\label{e}", 6)]
    [InlineData(@"\begin{align}a\label{e}\tag{\&}\\b\label{e}\end{align}", 28)]
    [InlineData(@"\begin{align}a\label{e}\\b\label{e}\tag{\&}\end{align}", 40)]
    [InlineData(@"x\tag{$\hat{a}$}", 6)]
    [InlineData(@"x\tag{$\left(a\right)$}", 6)]
    [InlineData(@"x\tag{$\scriptstyle A$}", 6)]
    [InlineData(@"x\tag{$\mathstrut$}", 6)]
    [InlineData(@"x\tag{$\sin$}", 11)]
    [InlineData(@"x\tag{$\sin x$}", 13)]
    [InlineData(@"x\tag{$\frac1$}", 13)]
    [InlineData(@"x\tag{$\sqrt$}", 12)]
    [InlineData(@"x\tag{$\operatorname{a}$}", 23)]
    [InlineData(@"x\tag{$\notag$}", 7)]
    [InlineData(@"x\tag{$\nonumber$}", 7)]
    [InlineData(@"x\tag{$\rm A$}", 7, LatexErrorKind.UnsupportedCommand, @"\rm")]
    [InlineData(@"x\tag{a", 7, LatexErrorKind.UnbalancedGroup)]
    [InlineData(@"x\tag{%", 7, LatexErrorKind.UnbalancedGroup)]
    [InlineData(@"x\tag", 5, LatexErrorKind.MissingArgument, @"\tag")]
    [InlineData(@"x\tag A", 6, LatexErrorKind.MissingArgument, @"\tag")]
    public void InvalidNumbersReportTheSourcePosition(string source, int position,
        LatexErrorKind kind = LatexErrorKind.MisplacedToken, string? detail = null) => AssertError(source, kind, position, detail);

    [Fact] // C3
    public void LabelLengthIsCheckedBeforeBoxing()
    {
        var label = new string('e', 200);
        AssertError(@"x\label{" + label + @"}\tag{\&}", LatexErrorKind.LabelTooLong, 1, label);
    }

    [Fact] // C4
    public void InlineTagsAreStillMisplaced() =>
        AssertError(@"x\tag{A}", LatexErrorKind.MisplacedToken, 1, mode: MathMode.Inline);

    [Theory]
    [InlineData(@"x\begin{gathered}a\\b\tag*{A}\end{gathered}", 21)]
    [InlineData(@"x\begin{aligned}a&=b\tag{1}\end{aligned}", 20)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}x", 19)]
    [InlineData(@"\begin{aligned}a&=\begin{aligned}b\tag{1}\end{aligned}\end{aligned}", 34)]
    [InlineData(@"\begin{align}a&=\begin{aligned}b\tag{1}\end{aligned}\end{align}", 32)]
    [InlineData(@"\begin{equation}\begin{aligned}a&=b\tag{1}\end{aligned}\end{equation}", 35)]
    [InlineData(@"\sqrt{\begin{aligned}a&=b\tag{1}\end{aligned}}", 25)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}\tag{2}", 19)]
    [InlineData(@"\begin{split}a&=b\end{split}x\begin{gathered}c\tag{1}\end{gathered}", 46)]
    [InlineData(@"\,\begin{aligned}a&=b\tag{1}\end{aligned}", 21)]
    [InlineData(@"\mathstrut\begin{aligned}a&=b\tag{1}\end{aligned}", 29)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}\quad", 19)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}\begin{aligned}c\end{aligned}", 19)]
    [InlineData(@"x\begin{split}a&=b\tag{1}\\c&=d\tag{2}\end{split}", 18)]
    [InlineData(@"\begin{aligned}a\tag{1}\\\begin{gathered}b\tag{2}\end{gathered}\end{aligned}x", 42)]
    public void TaggedInnerEnvironmentMustBeTheWholeEquation(string source, int position) =>
        AssertError(source, LatexErrorKind.MisplacedToken, position);

    [Theory]
    [InlineData(@"x\begin{aligned}a&=b\tag{1}\end{aligned}", 20)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}x", 19)]
    [InlineData(@"\begin{align}a&=\begin{aligned}b\tag{1}\end{aligned}\end{align}", 32)]
    public void MisplacedInnerTagCannotBeApproximated(string source, int position)
    {
        var input = new LatexInput(source, MathMode.Display);
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Null(error.Detail);
    }

    [Fact]
    public void InlineAlignmentCannotHaveATag() =>
        AssertError(@"\begin{aligned}a&=b\tag{1}\end{aligned}", LatexErrorKind.MisplacedToken, 19, mode: MathMode.Inline);

    private static string Groups(int count) => new string('{', count) + "a" + new string('}', count);

    [Fact] // C5
    public void TheBodyAndTagMathHaveTheSameGroupLimit()
    {
        AssertTag(@"x\tag{$" + Groups(254) + "$}", Run("a"));
        AssertError(@"x\tag{$" + Groups(255) + "$}", LatexErrorKind.NestingLimit, 262);
        AssertTag("x" + Groups(254) + @"\tag{1}", Text("1"));
        AssertError("x" + Groups(255) + @"\tag{1}", LatexErrorKind.NestingLimit, 256);
    }

    [Theory] // C5
    [InlineData(@"\tag{\&}", "&")]
    [InlineData(@"\tag{$\#$}", "#")]
    public void ABoxDoesNotIncreaseBodyDepth(string tag, string symbol)
    {
        static string Roots(int count) => string.Concat(Enumerable.Repeat(@"\sqrt{", count)) + "a" + new string('}', count);
        AssertTag(Roots(122) + tag, Box(symbol == "&" ? Text(symbol) : Run(symbol)));
        AssertError(Roots(123) + tag, LatexErrorKind.NestingLimit, 732);
    }

    [Fact] // C5
    public void LargeTextArgumentsStayInOneRun()
    {
        AssertTag(@"x\tag{" + Groups(20000) + "}", Text(Groups(20000)));
        AssertTag(@"x\tag{" + string.Concat(Enumerable.Repeat(@"\&", 50000)) + "}", Text(new string('&', 50000)));
    }

    [Fact]
    public void StructureSearchTreatsTheWholeArgumentAsRawText()
    {
        var options = new LatexFindOptions(LatexFindMode.Structure, true, true, LatexMacros.Empty);
        var result = LatexFind.Find(@"$$x\tag{x$x$}$$", "x", options);
        Assert.Equal(LatexFindFailure.None, result.Failure);
        Assert.Equal(2, Assert.Single(result.Matches).Start);
    }

    [Theory] // W1
    [InlineData(@"x\tag{A}")]
    [InlineData(@"x\tag{a\&b}")]
    [InlineData(@"x\tag{50\%}")]
    [InlineData(@"x\tag{$A$}")]
    [InlineData(@"x\tag{\&}")]
    [InlineData(@"x\tag*{\#}")]
    [InlineData(@"x\tag{$\#$1}")]
    [InlineData(@"x\tag{a$\alpha$b}")]
    [InlineData(@"x\tag{$a\&b$}")]
    [InlineData(@"x\tag{}")]
    [InlineData(@"x\tag*{}")]
    [InlineData(@"x\tag*{(A)}")]
    [InlineData(@"x\tag{a&b}", @"x\tag{a\&b}")]
    [InlineData(@"x\tag{#1}", @"x\tag{\#1}")]
    [InlineData(@"x\tag{a%b}", @"x\tag{a\%b}")]
    [InlineData(@"x\tag{a\textbackslash b}", @"x\tag{a\textbackslash{}b}")]
    [InlineData(@"x\tag{\label{q}a}", @"x\tag{\textbackslash{}label\{q\}a}")]
    [InlineData(@"x\tag{$\label{q}a$}", @"x\tag{$a$}\label{q}")]
    [InlineData(@"x\tag*{$(A)$}", @"x\tag{$A$}")]
    [InlineData(@"x\label{e}\tag{a\&b}", @"x\tag{a\&b}\label{e}")]
    [InlineData(@"x\label{e}\tag*{}", @"x\tag*{}\label{e}")]
    [InlineData(@"\begin{align}a&=b\tag{x\&y}\\c&=d\label{z}\end{align}",
        "\\begin{align}\n  a &= b\\tag{x\\&y}\\\\\n  c &= d\\label{z}\n\\end{align}")]
    [InlineData(@"\text{a#b}\tag{1}", @"\text{a\#b}\tag{1}")]
    [InlineData(@"\color{red}x\tag{$A$}", @"\color[HTML]{FF0000}x\tag{$A$}")]
    public void NumbersRoundTrip(string source, string? expected = null)
    {
        var math = Convert(source);
        var result = OmmlLatexWriter.Write(math, MathMode.Display);
        Assert.Equal(expected ?? source, result);
        Assert.True(XNode.DeepEquals(math, Convert(result)));
    }

    private static XElement NumberedMath(params XElement[] rows) => new(M + "oMath",
        new XElement(M + "eqArr", new XElement(M + "eqArrPr", new XElement(M + "maxDist", new XAttribute(M + "val", "1"))), rows));

    private static void AssertReadBack(XElement math, string expected) =>
        Assert.Equal(expected, OmmlLatexWriter.Write(math, MathMode.Display));

    private static void AssertRefused(XElement math) =>
        Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));

    [Fact] // W2
    public void WordCanMergeTheBodySeparatorAndParentheses()
    {
        AssertReadBack(NumberedMath(Row(Run("x#("), Text("AB"), Run(")C"))), @"x\tag*{$($AB$)C$}");
        AssertReadBack(NumberedMath(Row(Run("x#("), Text("AB"), Run(")"))), @"x\tag{AB}");
        AssertReadBack(NumberedMath(Row(Run("x#(A)"))), @"x\tag{$A$}");
        AssertReadBack(NumberedMath(Row(Run("x#(1-2)"))), @"x\tag{$1-2$}");
        AssertReadBack(NumberedMath(Row(Run("a#("), Start("CEq_eq_ct"), Run("A"), End(), Run(")"))), @"a\tag{$A$}\label{eq:t}");
    }

    [Theory] // W2
    [InlineData("x#(a&b)")]
    [InlineData("x#(#1)")]
    [InlineData("x#y#(1)")]
    public void UndrawnMathInMergedWordNumbersIsRefused(string text) => AssertRefused(NumberedMath(Row(Run(text))));

    [Theory] // W3: Earlier versions wrote the entire number as a single math run.
    [InlineData("(1)", @"x\tag{$1$}")]
    [InlineData("(A)", @"x\tag{$A$}")] // Both \tag{A} and \tag*{(A)}.
    [InlineData("(1.2)", @"x\tag{$1.2$}")]
    [InlineData("(1a)", @"x\tag{$1a$}")]
    [InlineData("(1-2)", @"x\tag{$1-2$}")]
    [InlineData("(1')", @"x\tag{$1'$}")]
    [InlineData("(*)", @"x\tag{$*$}")]
    [InlineData(@"(\alpha)", @"x\tag{$\backslash alpha$}")]
    [InlineData(@"(50\%)", @"x\tag{$50\backslash\%$}")]
    [InlineData("(50%)", @"x\tag{$50\%$}")]
    [InlineData("(a_b)", @"x\tag{$a\_b$}")]
    [InlineData("(a b)", @"x\tag{$a\ b$}")]
    [InlineData("()", @"x\tag{}")]
    [InlineData("A", @"x\tag*{$A$}")]
    [InlineData("", @"x\tag*{}")]
    public void LegacyNumbersKeepTheirMathAppearance(string number, string expected) =>
        AssertReadBack(NumberedMath(Row(Run("x"), Run("#"), Run(number))), expected);

    [Theory] // W3
    [InlineData(@"(a\&b)")]
    [InlineData("(a&b)")]
    [InlineData("(#1)")]
    [InlineData(@"(\#1)")]
    public void RefuseLegacyNumbersThatWouldNeedABox(string number) =>
        AssertRefused(NumberedMath(Row(Run("x"), Run("#"), Run(number))));

    [Fact] // W3
    public void LegacyBookmarksAndArraysKeepTheirNumberBoundaries()
    {
        AssertReadBack(NumberedMath(Row(Run("x"), Run("#"), Run("("), Start("CEq_e"), Run("A"), End(), Run(")"))),
            @"x\tag{$A$}\label{e}");
        AssertReadBack(NumberedMath(Row(Run("x"), Run("#"), Start("CEq_e"), Run("B"), End())), @"x\tag*{$B$}\label{e}");
        AssertReadBack(NumberedMath(Row(Run("a"), Run("#"), Run("(2.1)")), Row(Run("b"))),
            "\\begin{gather*}\n  a\\tag{$2.1$}\\\\\n  b\n\\end{gather*}");
        AssertReadBack(NumberedMath(Row([Run("a"), Run("="), Run("b"), Run("#"), Run("("), Start("CEq_eq_ca"),
            .. SequenceField(), End(), Run(")")])), "\\begin{equation}\n  a=b\\label{eq:a}\n\\end{equation}");
        AssertRefused(NumberedMath(Row(Run("x"), Run("#"), Run("("), Start("CEq_e"), Run(@"a\&b"), End(), Run(")"))));
        AssertRefused(NumberedMath(Row(Run("a"), Run("&"), Run("="), Run("b"), Run("#"), Run(@"(x\&y)")),
            Row([Run("c"), Run("&"), Run("="), Run("d"), Run("#"), Run("("), Start("CEq_z"), .. SequenceField(), End(), Run(")")])));
        AssertRefused(NumberedMath(Row(Run("x"), Run("#"), Run("y"), Run("#"), Run("(1)"))));
    }
}
