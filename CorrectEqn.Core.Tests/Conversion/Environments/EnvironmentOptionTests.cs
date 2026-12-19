using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Environments;

public sealed class EnvironmentOptionTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static string Environment(string name, string body) => @"\begin{" + name + "}" + body + @"\end{" + name + "}";
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static ApproximateConversion Approximate(string source) => OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Display), LatexMacros.Empty);
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual));
    private static void RowApproximation(ApproximateConversion result)
    {
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(@"\\", entry.Command);
        Assert.Equal("\\\\[\u2026]", entry.Original);
        Assert.Equal(@"\\", entry.Replacement);
    }

    [Theory]
    [InlineData("aligned", MathMode.Inline)]
    [InlineData("aligned", MathMode.Display)]
    [InlineData("gathered", MathMode.Inline)]
    [InlineData("gathered", MathMode.Display)]
    public void AlignmentOptionsSetBaselineAndConsumeOption(string name, MathMode mode)
    {
        var body = name == "aligned" ? @"a&=b\\c&=d" : @"a\\b";
        foreach (var (option, value) in new[] { ("t", "top"), ("b", "bottom") })
        {
            var result = Convert(Environment(name, "[" + option + "]" + body), mode);
            var properties = Assert.Single(result.Descendants(M + "eqArrPr"));
            var baseline = Assert.Single(properties.Elements());
            Assert.Equal(M + "baseJc", baseline.Name);
            Assert.Equal(value, (string?)baseline.Attribute(M + "val"));
            Assert.Equal(Convert(Environment(name, body), mode).Descendants(M + "t").Select(run => run.Value),
                result.Descendants(M + "t").Select(run => run.Value));
        }
        Equal(Convert(Environment(name, body), mode), Convert(Environment(name, "[c]" + body), mode));
        foreach (var option in new[] { "[ t ]", " [t]", "%c\n[t]" })
            Equal(Convert(Environment(name, "[t]" + body), mode), Convert(Environment(name, option + body), mode));
    }

    [Theory]
    [InlineData("x")]
    [InlineData("")]
    [InlineData("top")]
    [InlineData(" x ")]
    public void InvalidAlignmentFailsInBothModes(string option)
    {
        foreach (var name in new[] { "aligned", "gathered" })
        {
            var source = Environment(name, "[" + option + "]a");
            foreach (var approximate in new[] { false, true })
            {
                var error = Assert.Throws<LatexConversionException>(() => approximate ? Approximate(source).Paragraph : Convert(source));
                Assert.Equal(LatexErrorKind.UnsupportedEnvironment, error.Kind);
                Assert.Equal(name + "[" + option.Trim() + "]", error.Detail);
            }
        }
    }

    [Theory]
    [InlineData(@"\begin{aligned}[t a\end{aligned}")]
    [InlineData(@"\begin{aligned}a\\[2pt")]
    public void UnclosedOptionsFailInBothModes(string source)
    {
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, Assert.Throws<LatexConversionException>(() => Convert(source)).Kind);
        Assert.Equal(LatexErrorKind.UnclosedOptionalArgument, Assert.Throws<LatexConversionException>(() => Approximate(source)).Kind);
    }

    [Fact]
    public void NestedAlignmentPreservesOuterNumbering()
    {
        var result = Convert(Environment("align", "x=" + Environment("aligned", @"[t]a\\b")));
        var arrays = result.Descendants(M + "eqArr").ToArray();
        Assert.Equal(2, arrays.Length);
        Assert.Equal("1", (string?)Assert.Single(arrays[0].Element(M + "eqArrPr")!.Elements()).Attribute(M + "val"));
        Assert.Equal(M + "maxDist", arrays[0].Element(M + "eqArrPr")!.Elements().Single().Name);
        Assert.Single(arrays[0].Descendants(W + "instrText"));
        var baseline = Assert.Single(arrays[1].Element(M + "eqArrPr")!.Elements());
        Assert.Equal(M + "baseJc", baseline.Name);
        Assert.Equal("top", (string?)baseline.Attribute(M + "val"));
    }

    [Fact]
    public void ColorControlPropertiesFollowBaseline()
    {
        var result = Convert(@"\textcolor{red}{" + Environment("aligned", @"[b]a\\b") + "}");
        Assert.Equal([M + "baseJc", M + "ctrlPr"], Assert.Single(result.Descendants(M + "eqArrPr")).Elements().Select(e => e.Name));
    }

    [Theory]
    [InlineData("split", "[t]a")]
    [InlineData("pmatrix", "[t]")]
    public void OtherEnvironmentBracketsRemainContent(string name, string body)
    {
        var result = Convert(Environment(name, body));
        Assert.Equal(body, string.Concat(result.Descendants(M + "t").Select(e => e.Value)));
        Assert.Empty(result.Descendants(M + "baseJc"));
    }

    [Theory]
    [InlineData("aligned")]
    [InlineData("align")]
    [InlineData("align*")]
    [InlineData("gather")]
    [InlineData("gather*")]
    [InlineData("gathered")]
    [InlineData("split")]
    [InlineData("matrix")]
    [InlineData("pmatrix")]
    [InlineData("bmatrix")]
    [InlineData("Bmatrix")]
    [InlineData("vmatrix")]
    [InlineData("Vmatrix")]
    [InlineData("cases")]
    public void RowBreakModifiersApplyAcrossEnvironments(string name)
    {
        var expected = Convert(Environment(name, @"a\\b"));
        foreach (var suffix in new[] { "*", " *" })
        {
            var source = Environment(name, @"a\\" + suffix + "b");
            Equal(expected, Convert(source));
            var result = Approximate(source);
            Equal(expected, result.Paragraph);
            Assert.Empty(result.Approximations);
        }
        foreach (var suffix in new[] { "[2pt]", "*[2pt]", " [2pt]", "[1ex]", "[{]}]", "%c\n[2pt]", "[ 2pt ]" })
        {
            var source = Environment(name, @"a\\" + suffix + "b");
            var error = Assert.Throws<LatexConversionException>(() => Convert(source));
            Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
            Assert.Equal(@"\\", source.Substring(error.Position, 2));
            Assert.Equal(source.IndexOf(@"\\", StringComparison.Ordinal), error.Position);
            Assert.Equal(@"\\" + suffix.Substring(suffix.IndexOf('[')), error.Detail);
            var result = Approximate(source);
            Equal(expected, result.Paragraph);
            RowApproximation(result);
        }
    }

    [Fact]
    public void RepeatedSpacingProducesOneEntry()
    {
        var result = Approximate(Environment("aligned", @"a\\[2pt]b\\[3pt]c"));
        Equal(Convert(Environment("aligned", @"a\\b\\c")), result.Paragraph);
        RowApproximation(result);
    }

    [Fact]
    public void TrailingBreakDoesNotAddRow()
    {
        var expected = Convert(Environment("aligned", @"a\\"));
        Assert.Single(Assert.Single(expected.Descendants(M + "eqArr")).Elements(M + "e"));
        Equal(expected, Convert(Environment("aligned", @"a\\*")));
        var result = Approximate(Environment("aligned", @"a\\[2pt]"));
        Equal(expected, result.Paragraph);
        RowApproximation(result);
    }

    [Fact]
    public void LocatorKeepsRowSpacingInsideDisplayDelimiters()
    {
        const string math = @"\[ \begin{aligned}a\\[2pt]b\end{aligned} \]";
        var result = LatexMathLocator.Find("x " + math + " y", 25);
        Assert.True(result.HasValue);
        Assert.Equal((2, 2 + math.Length), result.Value);
    }

    [Theory]
    [InlineData(@"a\\[2pt]b\label{x}")]
    [InlineData(@"a\tag{A}\\*[2pt]b\notag")]
    public void RowMetadataIsPreserved(string body)
    {
        var result = Approximate(Environment("align", body));
        Equal(Convert(Environment("align", body.Replace("*[2pt]", "").Replace("[2pt]", ""))), result.Paragraph);
        var rows = Assert.Single(result.Paragraph.Descendants(M + "eqArr")).Elements(M + "e").ToArray();
        Assert.Equal(2, rows.Length);
        if (body.Contains(@"\label"))
        {
            Assert.All(rows, row => Assert.Single(row.Descendants(W + "instrText")));
            Assert.Empty(rows[0].Descendants(W + "bookmarkStart"));
            Assert.Single(rows[1].Descendants(W + "bookmarkStart"));
        }
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ApproximationEntriesFollowFirstOccurrence(bool colorFirst)
    {
        const string color = @"\color{red!50}x";
        var array = Environment("aligned", @"a\\[2pt]b");
        var result = Approximate(colorFirst ? color + array : array + color);
        Assert.Equal(colorFirst ? new[] { @"\color", @"\\" } : [@"\\", @"\color"],
            result.Approximations.Select(entry => entry.Command));
    }

    [Theory]
    [InlineData(@"a\\b")]
    [InlineData(@"a\\*b")]
    [InlineData(@"a\\[2pt]b")]
    public void RowBreakOutsideEnvironmentRemainsMisplaced(string source)
    {
        Assert.Equal(LatexErrorKind.MisplacedToken, Assert.Throws<LatexConversionException>(() => Convert(source)).Kind);
        Assert.Equal(LatexErrorKind.MisplacedToken, Assert.Throws<LatexConversionException>(() => Approximate(source)).Kind);
    }
}
