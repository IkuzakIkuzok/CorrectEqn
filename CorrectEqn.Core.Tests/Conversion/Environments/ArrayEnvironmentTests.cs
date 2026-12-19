using CorrectEqn.Core.Latex;
using System;
using System.Diagnostics;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Environments;

public sealed class ArrayEnvironmentTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static string Array(string spec, string body = "a", string option = "") => @"\begin{array}" + option + "{" + spec + "}" + body + @"\end{array}";
    private static XElement Convert(string source, bool approximate = false, MathMode mode = MathMode.Display)
        => approximate ? Approximate(source).Paragraph : OmmlConverter.Convert(new LatexInput(source, mode));
    private static ApproximateConversion Approximate(string source) => OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Display), LatexMacros.Empty);
    private static XElement Matrix(XElement xml) => xml.Descendants(M + "m").First();
    private static string Text(XElement xml) => string.Concat(xml.Descendants(M + "t").Select(t => t.Value));
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual), actual.ToString());
    private static void Parts(XElement parent, bool left = true, bool right = true)
    {
        Assert.Equal((left ? new[] { "r" } : []).Concat(["m"]).Concat(right ? ["r"] : []), parent.Elements().Select(e => e.Name.LocalName));
        foreach (var run in parent.Elements(M + "r")) Assert.Equal("\u2002", Text(run)); // EN SPACE
    }
    private static void Rows(XElement matrix, params string[][] rows)
    {
        var actual = matrix.Elements(M + "mr").ToArray();
        Assert.Equal(rows.Length, actual.Length);
        for (var i = 0; i < rows.Length; i++)
        {
            var cells = actual[i].Elements(M + "e").ToArray();
            Assert.Equal(rows[i], cells.Select(Text));
            for (var j = 0; j < cells.Length; j++)
                if (rows[i][j] == "") Assert.Empty(cells[j].Elements());
        }
    }
    private static void Error(string source, LatexErrorKind kind, string? detail, int position)
    {
        foreach (var approximate in new[] { false, true })
        {
            var error = Assert.Throws<LatexConversionException>(() => Convert(source, approximate));
            Assert.Equal(kind, error.Kind);
            Assert.Equal(detail, error.Detail);
            Assert.Equal(position, error.Position);
        }
    }

    [Fact]
    public void AlignmentsRowsAndPadding()
    {
        var xml = Convert(Array("lcr", @"a&b&c\\dd&e&f"));
        Parts(Assert.Single(xml.Descendants(M + "oMath")));
        var matrix = Matrix(xml);
        Assert.Equal(["left", "center", "right"], matrix.Descendants(M + "mcJc").Select(e => (string?)e.Attribute(M + "val")));
        Assert.All(matrix.Descendants(M + "count"), e => Assert.Equal("1", (string?)e.Attribute(M + "val")));
        Assert.Empty(matrix.Descendants(M + "baseJc"));
        Rows(matrix, ["a", "b", "c"], ["dd", "e", "f"]);
    }

    [Theory]
    [InlineData("ccr")]
    [InlineData("*{2}{c}r")]
    [InlineData("*{2}{*{1}{c}}r")]
    [InlineData(" c c r ")]
    public void RepetitionGroupsAlignment(string spec)
    {
        var xml = Convert(Array(spec));
        Equal(Convert(Array("ccr")), xml);
        Assert.Equal(["2", "1"], xml.Descendants(M + "count").Select(e => (string?)e.Attribute(M + "val")));
        Assert.Equal(["center", "right"], xml.Descendants(M + "mcJc").Select(e => (string?)e.Attribute(M + "val")));
    }

    [Theory]
    [InlineData("[t]", "top", MathMode.Display)]
    [InlineData("[b]", "bottom", MathMode.Display)]
    [InlineData("[c]", null, MathMode.Display)]
    [InlineData("", null, MathMode.Display)]
    [InlineData(" % comment\n [t]", "top", MathMode.Display)]
    [InlineData("[t]", "top", MathMode.Inline)]
    public void VerticalPosition(string option, string? value, MathMode mode)
    {
        var properties = Matrix(Convert(Array("c", option: option), mode: mode)).Element(M + "mPr")!;
        Assert.Equal(value, (string?)properties.Element(M + "baseJc")?.Attribute(M + "val"));
        Assert.Equal(value is null ? new[] { "mcs" } : ["baseJc", "mcs"], properties.Elements().Select(e => e.Name.LocalName));
    }

    [Fact]
    public void InvalidPositionAndMissingSpecification()
    {
        Error("x+" + Array("c", option: "[x]"), LatexErrorKind.UnsupportedEnvironment, "array[x]", 2);
        Error(@"\begin{array}a\end{array}", LatexErrorKind.MissingArgument, @"\begin", 13);
    }

    [Theory]
    [InlineData("@{}cc", false, true)]
    [InlineData("cc@{}", true, false)]
    [InlineData("@{}cc@{}", false, false)]
    [InlineData("@{ }cc", false, true)]
    public void EdgeRemoval(string spec, bool left, bool right)
        => Parts(Assert.Single(Convert(Array(spec)).Descendants(M + "oMath")), left, right);

    [Fact]
    public void DelimitersAndColor()
    {
        var delimiter = Assert.Single(Convert(@"\left(" + Array("cc", "a&b") + @"\right)").Descendants(M + "d"));
        Parts(delimiter.Element(M + "e")!);
        var xml = Convert(@"\color{red}" + Array("c"));
        foreach (var run in Assert.Single(xml.Descendants(M + "oMath")).Elements(M + "r"))
            Assert.Equal("FF0000", (string?)Assert.Single(run.Descendants(W + "color")).Attribute(W + "val"));
    }

    [Theory]
    [InlineData("c|c", @"\begin{array}{c|c}")]
    [InlineData("c@{}c", @"\begin{array}{c@{}c}")]
    public void ColumnApproximations(string spec, string original)
    {
        var source = Array(spec, "a&b");
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(LatexErrorKind.UnsupportedEnvironment, error.Kind);
        Assert.Equal("array{" + spec + "}", error.Detail);
        Assert.Equal(0, error.Position);
        var result = Approximate(source);
        Equal(Convert(Array("cc", "a&b")), result.Paragraph);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(original, entry.Original);
        Assert.Equal(@"\begin{array}{cc}", entry.Replacement);
    }

    [Fact]
    public void RulesAndApproximationOrdering()
    {
        var source = Array("cc", @"\hline a&b\\\hline\cline{1-2} c&d\\\hline");
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(@"\hline", error.Detail);
        Assert.Equal(source.IndexOf(@"\hline", StringComparison.Ordinal), error.Position);
        var result = Approximate(source);
        Equal(Convert(Array("cc", @"a&b\\c&d")), result.Paragraph);
        Assert.Equal([@"\hline", "\\cline{\u2026}"], result.Approximations.Select(e => e.Original));
        Assert.All(result.Approximations, e => Assert.Equal("", e.Replacement));
        result = Approximate(Array("c|c@{}c|c", "a"));
        Equal(Convert(Array("cccc")), result.Paragraph);
        Assert.Equal([@"\begin{array}{c|c}", @"\begin{array}{c@{}c}"], result.Approximations.Select(e => e.Original));
        Equal(Convert(Array("c", @"a\\b")), Approximate(Array("c", "\\hline % comment\n\\cline{raw{group}} a\\\\*\\hline % row\n b\\\\\\cline{1-1}")).Paragraph);
    }

    [Theory]
    [InlineData(@"a\hline b", @"\hline")]
    [InlineData(@"\begin{array}{c}a\hline\end{array}", @"\hline")]
    [InlineData(@"a\cline{1-2}", @"\cline")]
    [InlineData(@"\begin{array}{c}a\cline{1-2}\end{array}", @"\cline")]
    public void MisplacedRules(string source, string command)
        => Error(source, LatexErrorKind.UnsupportedCommand, command, source.IndexOf(command, StringComparison.Ordinal));

    [Theory]
    [InlineData("p{2cm}")]
    [InlineData("c@{,}c")]
    [InlineData(@">{\bf}c")]
    [InlineData("")]
    [InlineData("*{0}{c}")]
    [InlineData("*{x}{c}")]
    [InlineData("q")]
    [InlineData("!{}c")]
    [InlineData("<{}c")]
    [InlineData("m{2cm}")]
    [InlineData("b{2cm}")]
    [InlineData("w{l}{2cm}")]
    [InlineData("*{2}")]
    public void InvalidSpecifications(string spec)
        => Error("x+" + Array(spec), LatexErrorKind.UnsupportedEnvironment, "array{" + spec + "}", 2);

    [Theory]
    [InlineData("a&b&c")]
    [InlineData("a&b&")]
    [InlineData("&&&")]
    public void ExtraCells(string body)
    {
        var source = Array("cc", body);
        var first = source.IndexOf('&');
        Error(source, LatexErrorKind.MisplacedToken, null, source.IndexOf('&', first + 1));
    }

    [Fact]
    public void ShortAndExplicitlyEmptyRows()
    {
        Rows(Matrix(Convert(Array("ccc", @"a\\b&c"))), ["a", "", ""], ["b", "c", ""]);
        Rows(Matrix(Convert(Array("ccc", @"a&&c\\&b&\\&&"))), ["a", "", "c"], ["", "b", ""], ["", "", ""]);
        Rows(Matrix(Convert(Array("cccc", @"&b&\\a"))), ["", "b", "", ""], ["a", "", "", ""]);
        Rows(Matrix(Convert(@"\begin{pmatrix}&b&\\a\end{pmatrix}")), ["", "b", ""], ["a", "", ""]);
    }

    [Theory]
    [InlineData("matrix")]
    [InlineData("pmatrix")]
    [InlineData("bmatrix")]
    [InlineData("Bmatrix")]
    [InlineData("vmatrix")]
    [InlineData("Vmatrix")]
    [InlineData("smallmatrix")]
    public void MatrixRowsArePadded(string name)
        => Rows(Matrix(Convert(@"\begin{" + name + @"}a&b&c\\d\end{" + name + "}")), ["a", "b", "c"], ["d", "", ""]);

    [Fact]
    public void TextStyleAndCellScope()
    {
        Equal(Matrix(Convert(@"\begin{matrix}\frac{a}{b}\end{matrix}")).Element(M + "mr")!, Matrix(Convert(Array("c", @"\frac{a}{b}"))).Element(M + "mr")!);
        Equal(Matrix(Convert(@"\begin{matrix}\scriptstyle a&b\\c&d\end{matrix}")).Element(M + "mr")!, Matrix(Convert(Array("cc", @"\scriptstyle a&b\\c&d"))).Element(M + "mr")!);
    }

    [Theory]
    [InlineData("cell")]
    [InlineData("script")]
    [InlineData("aligned")]
    public void NestedArray(string context)
    {
        var inner = Array("c", @"a\\b");
        var source = context == "cell" ? Array("c", inner) : context == "script" ? "x_{" + inner + "}" : @"\begin{aligned}" + inner + @"\end{aligned}";
        var matrices = Convert(source).Descendants(M + "m").ToArray();
        Assert.Equal(context == "cell" ? 2 : 1, matrices.Length);
        Rows(matrices.Last(), ["a"], ["b"]);
        Parts(matrices.Last().Parent!);
    }

    [Theory]
    [InlineData("^{2}", "sSup", "c", true)]
    [InlineData("_{i}", "sSub", "c", true)]
    [InlineData("^{2}_{i}", "sSubSup", "c", true)]
    [InlineData("^{2}", "sSup", "@{}c@{}", false)]
    public void ScriptsOwnWholeArray(string suffix, string element, string spec, bool edges)
    {
        var math = Assert.Single(Convert(Array(spec) + suffix).Descendants(M + "oMath"));
        var script = Assert.Single(math.Elements());
        Assert.Equal(M + element, script.Name);
        Parts(script.Element(M + "e")!, edges, edges);
    }

    [Theory]
    [InlineData("sum", "nary")]
    [InlineData("sqrt", "rad")]
    public void OperandOwnsWholeArray(string command, string element)
    {
        var source = command == "sum" ? @"\sum_i " + Array("c") : @"\sqrt{" + Array("c") + "}";
        Parts(Assert.Single(Convert(source).Descendants(M + element)).Element(M + "e")!);
    }

    [Theory]
    [InlineData("*{255}{c}")]
    [InlineData("*{15}{*{17}{c}}")]
    public void MaximumColumns(string spec)
    {
        var matrix = Matrix(Convert(Array(spec)));
        Assert.Equal("255", (string?)Assert.Single(matrix.Descendants(M + "count")).Attribute(M + "val"));
        Assert.Equal("center", (string?)Assert.Single(matrix.Descendants(M + "mcJc")).Attribute(M + "val"));
        Rows(matrix, new[] { "a" }.Concat(Enumerable.Repeat("", 254)).ToArray());
    }

    [Fact]
    public void ExcessiveColumnsAreRejectedWithoutExpansion()
    {
        var timer = Stopwatch.StartNew();
        foreach (var spec in new[] { "*{256}{c}", "*{16}{*{16}{c}}", "c*{255}{c}", "*{1000000000}{c}", "*{99999999999999999999999}{c}", "*{1000000}{*{1000000}{*{1000000}{c}}}" })
            Error(Array(spec), LatexErrorKind.UnsupportedEnvironment, "array{" + spec + "}", 0);
        Assert.True(timer.Elapsed < TimeSpan.FromSeconds(5));
    }
}
