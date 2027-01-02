using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Styles;

public sealed class CfracStyleTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static ApproximateConversion Approximate(string source, MathMode mode = MathMode.Display) => OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual), actual.ToString());
    private static void Error(string source, string command, int position, MathMode mode)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(position, error.Position);
    }
    private static void Entry(Approximation entry, string command, string replacement, ApproximationKind kind)
    {
        Assert.Equal(command, entry.Command);
        Assert.Equal(command, entry.Original);
        Assert.Equal(replacement, entry.Replacement);
        Assert.Equal(kind, entry.Kind);
    }

    [Theory] // A1-A5
    [InlineData(@"\cfrac{1}{x}")]
    [InlineData(@"\cfrac1x")]
    [InlineData(@"\cfrac{1}{1+\cfrac{1}{x}}")]
    [InlineData(@"\cfrac{1}{1+\cfrac{1}{1+\cfrac{1}{x}}}")]
    [InlineData(@"\frac{1}{1+\dfrac{1}{x}}")]
    [InlineData(@"\frac{1}{\dbinom{a}{b}}")]
    [InlineData(@"\begin{pmatrix}\dfrac{1}{x}\end{pmatrix}")]
    [InlineData(@"\begin{cases}\cfrac{1}{x}\end{cases}")]
    [InlineData(@"\frac{\displaystyle\frac{1}{x}}{2}")]
    [InlineData(@"\frac{\cfrac{\sum_i a}{2}}{3}")]
    [InlineData(@"\frac{\dfrac{\sum_i a}{2}}{3}")]
    public void FullSizeFractionsAreExact(string source)
    {
        var expected = Convert(source.Replace(@"\cfrac", @"\frac").Replace(@"\dfrac", @"\frac").Replace(@"\dbinom", @"\binom").Replace(@"\displaystyle", ""));
        foreach (var box in expected.Descendants(M + "box").Where(box => (string?)box.Element(M + "e")?.Element(M + "argPr")?.Element(M + "argSz")?.Attribute(M + "val") == "-1").Reverse().ToArray())
            box.ReplaceWith([.. box.Element(M + "e")!.Elements().Where(e => e.Name != M + "argPr")]);
        Assert.Empty(Convert(source).Descendants(M + "argSz"));
        Equal(expected, Convert(source));
        var result = Approximate(source);
        Equal(expected, result.Paragraph);
        Assert.Empty(result.Approximations);
    }

    [Theory] // A6-A8
    [InlineData(@"\frac{\displaystyle\sum_i a}{2}", @"\displaystyle", 6)]
    [InlineData(@"\frac{\dfrac{\displaystyle\sum_i a}{2}}{3}", @"\displaystyle", 13)]
    public void OnlyIrreproducibleScopeIsReported(string source, string command, int position)
    {
        Error(source, command, position, MathMode.Display);
        Entry(Assert.Single(Approximate(source).Approximations), command, "", ApproximationKind.StyleNotApplied);
    }

    [Fact] // A9
    public void ScriptFractionGetsSizeBox()
    {
        const string source = @"x_{\cfrac{1}{2}}";
        Error(source, @"\cfrac", 3, MathMode.Display);
        var result = Approximate(source);
        Entry(Assert.Single(result.Approximations), @"\cfrac", "", ApproximationKind.StyleSizeOnly);
        Assert.Equal("1", (string?)Assert.Single(result.Paragraph.Descendants(M + "argSz")).Attribute(M + "val"));
        var box = Assert.Single(result.Paragraph.Descendants(M + "box"));
        var content = box.Element(M + "e")!.Elements().Where(e => e.Name != M + "argPr").ToArray();
        Assert.Equal(M + "f", Assert.Single(content).Name);
        box.ReplaceWith(content);
        Equal(Convert(@"x_{\frac{1}{2}}"), result.Paragraph);
    }

    [Theory] // A10, A12
    [InlineData(@"x_{\begin{pmatrix}\cfrac{1}{2}\end{pmatrix}}", @"\cfrac", 18, MathMode.Display)]
    [InlineData(@"x_{\begin{pmatrix}\dfrac{1}{2}\end{pmatrix}}", @"\dfrac", 18, MathMode.Display)]
    [InlineData(@"\cfrac{1}{x}", @"\cfrac", 0, MathMode.Inline)]
    [InlineData(@"\cfrac{\sum_i a}{2}", @"\cfrac", 0, MathMode.Inline)]
    public void SizeZeroApproximationUsesReplacement(string source, string command, int position, MathMode mode)
    {
        Error(source, command, position, mode);
        var result = Approximate(source, mode);
        Entry(Assert.Single(result.Approximations), command, @"\frac", ApproximationKind.Replacement);
        Equal(Convert(source.Replace(command, @"\frac"), mode), result.Paragraph);
    }

    [Fact] // A11
    public void TextStyleInsideScriptDoesNotEnableFullSizeRule()
    {
        const string source = @"x_{\textstyle\dfrac{1}{2}}";
        Error(source, @"\textstyle", 3, MathMode.Display);
        Assert.Collection(Approximate(source).Approximations,
            entry => Entry(entry, @"\textstyle", "", ApproximationKind.StyleSizeOnly),
            entry => Entry(entry, @"\dfrac", @"\frac", ApproximationKind.Replacement));
    }

    [Theory] // A13
    [InlineData(@"\dfrac")]
    [InlineData(@"\cfrac")]
    public void InlineNestedFractionsRemainApproximate(string command)
    {
        var source = @"\frac{1}{1+" + command + "{1}{x}}";
        Error(source, command, source.IndexOf(command, StringComparison.Ordinal), MathMode.Inline);
        Entry(Assert.Single(Approximate(source, MathMode.Inline).Approximations), command, "", ApproximationKind.StyleSizeOnly);
    }

    [Theory] // C4
    [InlineData(@"\cfrac[c]{1}{2+x}")]
    [InlineData(@"\cfrac[ c ]{1}{2+x}")]
    [InlineData(@"\cfrac [c]{1}{2+x}")]
    public void CenteredNumeratorIsExact(string source)
    {
        var expected = Convert(@"\cfrac{1}{2+x}");
        Equal(expected, Convert(source));
        var result = Approximate(source);
        Equal(expected, result.Paragraph);
        Assert.Empty(result.Approximations);
    }

    [Theory] // C4
    [InlineData(@"\cfrac[l]{1}{2+x}", 6, MathMode.Display)]
    [InlineData(@"\cfrac[r]{1}{2+x}", 6, MathMode.Display)]
    [InlineData(@"\cfrac[l]{1}{2+\cfrac[r]{1}{x}}", 6, MathMode.Display)]
    [InlineData(@"x+\cfrac[l]{1}{2}", 8, MathMode.Inline)]
    [InlineData(@"x+\cfrac[l]{1}{2}+\cfrac{1}{3}", 8, MathMode.Inline)]
    [InlineData(@"x+\cfrac{1}{2}+\cfrac[l]{1}{3}", 21, MathMode.Inline, true)]
    [InlineData(@"\frac{1}{1+\cfrac[l]{1}{x}}", 17, MathMode.Inline, false, ApproximationKind.StyleSizeOnly)]
    public void NumeratorAlignmentIsListedSeparatelyFromStyle(string source, int position, MathMode mode,
        bool styleFirst = false, ApproximationKind style = ApproximationKind.Replacement)
    {
        Error(source, @"\cfrac", position, mode);
        var result = Approximate(source, mode);
        Equal(Approximate(source.Replace("[l]", "").Replace("[r]", ""), mode).Paragraph, result.Paragraph);
        Assert.Equal(mode == MathMode.Display ? 1 : 2, result.Approximations.Count);
        Entry(result.Approximations[styleFirst ? 1 : 0], @"\cfrac" + "[\u2026]{a}{b}", @"\cfrac{a}{b}", ApproximationKind.Replacement);
        if (mode == MathMode.Inline)
            Entry(result.Approximations[styleFirst ? 0 : 1], @"\cfrac", style == ApproximationKind.Replacement ? @"\frac" : "", style);
    }

    [Theory] // A14
    [InlineData(@"\cfrac[x]{1}{x}", LatexErrorKind.UnsupportedCommand)]
    [InlineData(@"\cfrac[x]{1}{2}", LatexErrorKind.UnsupportedCommand)]
    [InlineData(@"\cfrac[]{1}{2}", LatexErrorKind.UnsupportedCommand)]
    [InlineData(@"\cfrac[lr]{1}{2}", LatexErrorKind.UnsupportedCommand)]
    [InlineData(@"\cfrac[L]{1}{2}", LatexErrorKind.UnsupportedCommand)]
    [InlineData(@"\cfrac[", LatexErrorKind.UnclosedOptionalArgument)]
    [InlineData(@"\cfrac[l{1}{2}", LatexErrorKind.UnclosedOptionalArgument)]
    [InlineData(@"\cfrac", LatexErrorKind.MissingArgument)]
    public void InvalidArgumentsKeepTheirErrors(string source, LatexErrorKind kind)
    {
        foreach (var mode in new[] { MathMode.Inline, MathMode.Display })
        {
            var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
            Assert.Equal(kind, error.Kind);
            Assert.Equal(6, error.Position);
            Assert.Equal(@"\cfrac", error.Detail);
            error = Assert.Throws<LatexConversionException>(() => Approximate(source, mode));
            Assert.Equal(kind, error.Kind);
            Assert.Equal(6, error.Position);
            Assert.Equal(@"\cfrac", error.Detail);
        }
    }
}
