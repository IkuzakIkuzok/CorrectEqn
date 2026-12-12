using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class StyleSwitchTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string body, MathMode mode = MathMode.Inline) => OmmlConverter.Convert(new LatexInput(body, mode));
    private static ApproximateConversion Approximate(string body, MathMode mode = MathMode.Inline) => OmmlConverter.ConvertApproximately(new LatexInput(body, mode), LatexMacros.Empty);
    private static string Text(XElement xml) => string.Concat(xml.Descendants(M + "t").Select(t => t.Value));
    private static string[] Sizes(XElement xml) => [.. xml.Descendants(M + "argSz").Select(e => (string)e.Attribute(M + "val")!)];
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual), actual.ToString());

    [Theory] // A1, A2, A8, A12
    [InlineData(@"a+\scriptstyle b+c", "-1", "b+c", MathMode.Inline)]
    [InlineData(@"a+\scriptstyle b+c", "-1", "b+c", MathMode.Display)]
    [InlineData(@"\scriptscriptstyle x", "-2", "x", MathMode.Inline)]
    [InlineData(@"x_{\scriptscriptstyle y}", "-1", "y", MathMode.Inline)]
    [InlineData(@"x_{\textstyle y}", "1", "y", MathMode.Inline)]
    [InlineData(@"x_{\displaystyle y}", "1", "y", MathMode.Inline)]
    [InlineData(@"\scriptstyle a\textstyle b", "-1,1", "ab", MathMode.Inline)]
    [InlineData(@"\scriptstyle a{\scriptscriptstyle b}c", "-1,-1", "abc", MathMode.Inline)]
    [InlineData(@"\scriptstyle\sum_i a", "-1", "ia", MathMode.Inline)]
    [InlineData(@"x_{\textstyle\sum_i a}", "1", "ia", MathMode.Inline)]
    public void ExactSizes(string source, string sizes, string boxed, MathMode mode)
    {
        var xml = Convert(source, mode);
        Assert.Equal(sizes.Split(','), Sizes(xml));
        var boxes = xml.Descendants(M + "box").ToArray();
        Assert.Equal(boxed, Text(boxes[0]));
        Assert.All(boxes, box => Assert.NotNull(box.Element(M + "e")!.Element(M + "argPr")!.Element(M + "argSz")));
        if (boxes.Length > 1) Assert.Contains(boxes[1], boxes[0].Descendants());
        if (source.StartsWith("a+")) Assert.Equal("a+", string.Concat(boxes[0].ElementsBeforeSelf().Select(Text)));
        Assert.Empty(Approximate(source, mode).Approximations);
    }

    [Theory] // A3, A3b, A4, A17, A20b, A23, A28
    [InlineData(@"\displaystyle x", "x", MathMode.Display)]
    [InlineData(@"\textstyle x", "x", MathMode.Inline)]
    [InlineData(@"x_{\scriptstyle y}", "x_y", MathMode.Inline)]
    [InlineData(@"\begin{aligned}\displaystyle a\end{aligned}", @"\begin{aligned}a\end{aligned}", MathMode.Display)]
    [InlineData(@"\displaystyle\frac ab", @"\frac ab", MathMode.Display)]
    [InlineData(@"\displaystyle\sum_i a", @"\sum_i a", MathMode.Display)]
    [InlineData(@"\textstyle\frac ab", @"\frac ab", MathMode.Inline)]
    [InlineData(@"\textstyle\binom ab", @"\binom ab", MathMode.Inline)]
    [InlineData(@"\textstyle\sum_i a", @"\sum_i a", MathMode.Inline)]
    [InlineData(@"x_{\scriptstyle\frac ab}", @"x_{\frac ab}", MathMode.Inline)]
    [InlineData(@"x_{y_{\scriptscriptstyle\frac ab}}", @"x_{y_{\frac ab}}", MathMode.Inline)]
    [InlineData(@"\displaystyle x^2", "x^2", MathMode.Inline)]
    [InlineData(@"\displaystyle\lim_{n\to\infty}a_n", @"\lim_{n\to\infty}a_n", MathMode.Inline)]
    [InlineData(@"\displaystyle\sqrt{x}", @"\sqrt{x}", MathMode.Inline)]
    [InlineData(@"\textstyle x^2", "x^2", MathMode.Display)]
    [InlineData(@"\displaystyle\begin{pmatrix}a\end{pmatrix}", @"\begin{pmatrix}a\end{pmatrix}", MathMode.Inline)]
    [InlineData(@"\dfrac ab", @"\frac ab", MathMode.Display)]
    [InlineData(@"\tfrac ab", @"\frac ab", MathMode.Inline)]
    [InlineData(@"\dbinom ab", @"\binom ab", MathMode.Display)]
    [InlineData(@"\tbinom ab", @"\binom ab", MathMode.Inline)]
    [InlineData(@"x_{\begin{smallmatrix}a\end{smallmatrix}}", @"x_{\begin{matrix}a\end{matrix}}", MathMode.Inline)]
    [InlineData(@"x_{\begin{smallmatrix}\frac ab\end{smallmatrix}}", @"x_{\begin{matrix}\frac ab\end{matrix}}", MathMode.Inline)]
    [InlineData(@"\mathrlap[\scriptstyle]{x}", @"\mathrlap{\scriptstyle x}", MathMode.Inline)]
    [InlineData(@"\mathrlap[ \textstyle ]{x}", @"\mathrlap{x}", MathMode.Inline)]
    [InlineData(@"\mathrlap[]{x}", @"\mathrlap{x}", MathMode.Inline)]
    [InlineData(@"\mathrlap[   ]{x}", @"\mathrlap{x}", MathMode.Inline)]
    [InlineData(@"{\scriptstyle}x", "x", MathMode.Inline)]
    [InlineData(@"x\scriptstyle", "x", MathMode.Inline)]
    [InlineData(@"\scriptstyle", "{}", MathMode.Inline)]
    [InlineData(@"x_{y_{\textstyle}}", "x_{y_{}}", MathMode.Inline)]
    [InlineData(@"1\textstyle2", "12", MathMode.Inline)]
    [InlineData(@"1\displaystyle2", "12", MathMode.Inline)]
    [InlineData(@"\sum_i\displaystyle a", @"\sum_i a", MathMode.Display)]
    [InlineData(@"\sin\textstyle x", @"\sin x", MathMode.Inline)]
    [InlineData(@"\lim_{n}\textstyle\color{red}x", @"\lim_{n}\color{red}x", MathMode.Inline)]
    public void ExactEquivalents(string source, string expected, MathMode mode)
    {
        Equal(Convert(expected, mode), Convert(source, mode));
        var approximate = Approximate(source, mode);
        Equal(Convert(expected, mode), approximate.Paragraph);
        Assert.Empty(approximate.Approximations);
    }

    [Theory] // A5
    [InlineData(@"{\scriptstyle a}b")]
    [InlineData(@"\textcolor{red}{\scriptstyle a}b")]
    [InlineData(@"\sqrt{\scriptstyle a}b")]
    public void GroupBoundaries(string source)
    {
        var xml = Convert(source);
        Assert.Equal("a", Text(Assert.Single(xml.Descendants(M + "box"))));
        Assert.Equal("b", Text(xml.Descendants(M + "oMath").Single().Elements().Last()));
    }

    [Fact] // A6, A7
    public void AlignmentAndMiddleBoundaries()
    {
        var rows = Convert(@"\begin{aligned}\scriptstyle a&=b\\c\end{aligned}", MathMode.Display).Descendants(M + "eqArr").Single().Elements(M + "e").ToArray();
        Assert.Equal("a", Text(Assert.Single(rows[0].Descendants(M + "box"))));
        Assert.Equal("&=b", string.Concat(rows[0].Elements().Skip(1).Select(Text)));
        Assert.Empty(rows[1].Descendants(M + "box"));
        var entries = Convert(@"\left(\scriptstyle a\middle|b\right)").Descendants(M + "d").Single().Elements(M + "e").ToArray();
        Assert.Equal(2, entries.Length);
        Assert.All(entries, entry => Assert.Equal("-1", Assert.Single(Sizes(entry))));
        Assert.Equal(["a", "b"], entries.Select(Text));
    }

    [Theory] // A9-A15, A19
    [InlineData(@"\scriptstyle\frac ab", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Inline)]
    [InlineData(@"\displaystyle\frac ab", @"\displaystyle", "", ApproximationKind.StyleNotApplied, MathMode.Inline)]
    [InlineData(@"\textstyle\binom ab", @"\textstyle", "", ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"x_{\textstyle\sfrac12}", @"\textstyle", "1", ApproximationKind.StyleSizeOnly, MathMode.Inline)]
    [InlineData(@"\scriptstyle\binom ab", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Inline)]
    [InlineData(@"\displaystyle\binom ab", @"\displaystyle", "", ApproximationKind.StyleNotApplied, MathMode.Inline)]
    [InlineData(@"\displaystyle\sum_i a", @"\displaystyle", "", ApproximationKind.StyleNotApplied, MathMode.Inline)]
    [InlineData(@"\textstyle\int_0^1", @"\textstyle", "", ApproximationKind.StyleNotApplied, MathMode.Display)]
    [InlineData(@"\scriptstyle\sum a", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Display)]
    [InlineData(@"\scriptstyle\begin{pmatrix}a\end{pmatrix}", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Display)]
    [InlineData(@"\scriptstyle\boxed{a}", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Display)]
    [InlineData(@"\scriptstyle\begin{aligned}a\end{aligned}", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Display)]
    [InlineData(@"x_{y_{\textstyle z}}", @"\textstyle", "2", ApproximationKind.StyleSizePartly, MathMode.Inline)]
    [InlineData(@"\scriptstyle\begin{matrix}\frac ab\end{matrix}", @"\scriptstyle", "-1", ApproximationKind.StyleSizeOnly, MathMode.Inline)]
    [InlineData(@"x_{\dfrac ab}", @"\dfrac", "1", ApproximationKind.StyleSizeOnly, MathMode.Inline)]
    [InlineData(@"x_{y_{\dfrac ab}}", @"\dfrac", "2", ApproximationKind.StyleSizePartly, MathMode.Inline)]
    public void UnsupportedStyles(string source, string command, string sizes, ApproximationKind kind, MathMode mode)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(source.IndexOf(command, StringComparison.Ordinal), error.Position);
        var result = Approximate(source, mode);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(command, entry.Original);
        Assert.Equal("", entry.Replacement);
        Assert.Equal(kind, entry.Kind);
        Assert.Equal(sizes == "" ? [] : sizes.Split(','), Sizes(result.Paragraph));
        Assert.NotEmpty(result.Paragraph.Descendants(M + "t"));
        var unboxed = new XElement(result.Paragraph);
        foreach (var box in unboxed.Descendants(M + "box").Reverse().ToArray())
            box.ReplaceWith([.. box.Element(M + "e")!.Elements().Where(e => e.Name != M + "argPr")]);
        Equal(Convert(source.Replace(command, command == @"\dfrac" ? @"\frac" : ""), mode), unboxed);
    }

    [Theory] // A18
    [InlineData(@"\dfrac", @"\frac", MathMode.Inline)]
    [InlineData(@"\tfrac", @"\frac", MathMode.Display)]
    [InlineData(@"\dbinom", @"\binom", MathMode.Inline)]
    [InlineData(@"\tbinom", @"\binom", MathMode.Display)]
    public void FractionVariants(string command, string replacement, MathMode mode)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(command + " ab", mode));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(0, error.Position);
        var result = Approximate(command + " ab", mode);
        Equal(Convert(replacement + " ab", mode), result.Paragraph);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(command, entry.Original);
        Assert.Equal(replacement, entry.Replacement);
        Assert.Equal(ApproximationKind.Replacement, entry.Kind);
    }

    [Fact] // A9b, A10b, A16
    public void OrderingAndDeduplication()
    {
        var source = @"\scriptstyle\dbinom ab";
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(@"\scriptstyle", error.Detail);
        Assert.Equal(0, error.Position);
        Assert.Equal([@"\scriptstyle", @"\dbinom"], Approximate(source).Approximations.Select(e => e.Command));
        var entries = Approximate(@"\displaystyle\frac ab + x_{\displaystyle\frac ab}").Approximations;
        Assert.Equal([@"\displaystyle", @"\displaystyle"], entries.Select(e => e.Command));
        Assert.Equal([ApproximationKind.StyleNotApplied, ApproximationKind.StyleSizeOnly], entries.Select(e => e.Kind));
        Assert.Single(Approximate(@"\displaystyle\frac ab+\displaystyle\sum_i a").Approximations);
        Assert.Equal([@"\scriptstyle", @"\color"], Approximate(@"\scriptstyle\frac ab\color{red!50}x").Approximations.Select(e => e.Command));
    }

    [Theory] // A20, A20b, A22
    [InlineData(@"a&b\\c&d", MathMode.Inline)]
    [InlineData(@"a&b\\c&d", MathMode.Display)]
    [InlineData(@"a\\*b", MathMode.Inline)]
    public void SmallMatrix(string cells, MathMode mode)
    {
        var xml = Convert(@"\begin{smallmatrix}" + cells + @"\end{smallmatrix}", mode);
        Assert.Equal("-1", Assert.Single(Sizes(xml)));
        Equal(Convert(@"\begin{matrix}" + cells + @"\end{matrix}", mode).Descendants(M + "m").Single(), xml.Descendants(M + "m").Single());
        Assert.Empty(Approximate(@"\begin{smallmatrix}" + cells + @"\end{smallmatrix}", mode).Approximations);
        var switched = Convert(@"\scriptstyle\begin{smallmatrix}a\end{smallmatrix}");
        Assert.Equal("-1", Assert.Single(Sizes(switched)));
        Assert.Equal(M + "m", switched.Descendants(M + "box").Single().Element(M + "e")!.Elements().Last().Name);
    }

    [Theory] // A20c, A21
    [InlineData(@"x_{y_{\begin{smallmatrix}a\end{smallmatrix}}}", "", ApproximationKind.StyleNotApplied, MathMode.Inline)]
    [InlineData(@"\begin{smallmatrix}\frac ab\end{smallmatrix}", "-1", ApproximationKind.StyleSizeOnly, MathMode.Inline)]
    [InlineData(@"\begin{smallmatrix}\sum_i a\end{smallmatrix}", "-1", ApproximationKind.StyleSizeOnly, MathMode.Display)]
    public void ApproximateSmallMatrix(string source, string size, ApproximationKind kind, MathMode mode)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(LatexErrorKind.UnsupportedEnvironment, error.Kind);
        Assert.Equal("smallmatrix", error.Detail);
        Assert.Equal(source.IndexOf(@"\begin", StringComparison.Ordinal), error.Position);
        var result = Approximate(source, mode);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(@"\begin{smallmatrix}", entry.Command);
        Assert.Equal(entry.Command, entry.Original);
        Assert.Equal("", entry.Replacement);
        Assert.Equal(kind, entry.Kind);
        Assert.Equal(size == "" ? [] : [size], Sizes(result.Paragraph));
        var expected = Convert(source.Replace("smallmatrix", "matrix"), mode);
        if (size == "") Equal(expected, result.Paragraph);
        else Equal(expected.Descendants(M + "m").Single(), result.Paragraph.Descendants(M + "m").Single());
    }

    [Fact] // A22, A24, A25, A29, A30
    public void OptionsColorsAndExistingKinds()
    {
        var matrix = Approximate(@"\begin{smallmatrix}a\\[2pt]b\end{smallmatrix}");
        var plain = Approximate(@"\begin{matrix}a\\[2pt]b\end{matrix}");
        Equal(plain.Paragraph.Descendants(M + "m").Single(), matrix.Paragraph.Descendants(M + "m").Single());
        Assert.Equal("-1", Assert.Single(Sizes(matrix.Paragraph)));
        Assert.Equal(ApproximationKind.Replacement, Assert.Single(matrix.Approximations).Kind);
        Assert.Equal(@"\scriptstyle", Assert.Single(Approximate(@"\mathrlap[\scriptstyle]{\frac ab}").Approximations).Command);
        var overlap = Approximate(@"\mathrlap[x]{y}");
        Equal(Convert(@"\mathrlap{y}"), overlap.Paragraph);
        Assert.Equal("\\mathrlap[\u2026]{x}", Assert.Single(overlap.Approximations).Original);
        Assert.Equal(@"\mathrlap", Assert.Throws<LatexConversionException>(() => Convert(@"\mathrlap[x]{y}")).Detail);
        XNamespace w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        var colored = Convert(@"\color{red}\scriptstyle ab");
        var box = Assert.Single(colored.Descendants(M + "box"));
        Assert.Equal("-1", Assert.Single(Sizes(box)));
        Assert.All(box.Descendants(M + "r"), run => Assert.Equal("FF0000", (string?)run.Element(w + "rPr")!.Element(w + "color")!.Attribute(w + "val")));
        foreach (var source in new[] { @"\color{red!50}x", @"\mathllap{x}", @"\begin{aligned}a\\[2pt]b\end{aligned}" })
            Assert.Equal(ApproximationKind.Replacement, Assert.Single(Approximate(source, MathMode.Display).Approximations).Kind);
    }

    [Theory] // A26
    [InlineData(@"\mathllap[\scriptstyle]{x}", @"{\scriptstyle x}", @"\mathllap")]
    [InlineData(@"\mathclap[\displaystyle]{x}", "{x}", @"\mathclap")]
    [InlineData(@"\mathllap{x}", "{x}", @"\mathllap")]
    public void ApproximateOverlap(string source, string expected, string command)
    {
        var result = Approximate(source);
        Equal(Convert(expected), result.Paragraph);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(command + "{x}", entry.Original);
        Assert.Equal("x", entry.Replacement);
    }

    [Theory] // A27
    [InlineData(@"\scriptstyle")]
    [InlineData(@"\scriptscriptstyle")]
    public void StylesAreBuiltIn(string command) => Assert.Equal(LatexErrorKind.InvalidMacroDefinition,
        Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{" + command + "}{x}")).Kind);

    [Fact]
    public void SwitchesAfterOperatorsContinueThroughTheGroup()
    {
        foreach (var source in new[] { @"\sum a\scriptstyle b+c", @"\sin\scriptstyle b+c" })
        {
            var xml = Convert(source);
            var box = Assert.Single(xml.Descendants(M + "box"));
            Assert.Equal("b+c", Text(box));
            Assert.Equal("-1", Assert.Single(Sizes(box)));
        }
        var numbers = Convert(@"1\scriptstyle2").Descendants(M + "r").ToArray();
        Assert.Equal(["1", "2"], numbers.Select(Text));
        Assert.Equal(M + "e", numbers[1].Parent!.Name);
        Assert.Equal(M + "box", numbers[1].Parent!.Parent!.Name);
    }

    [Fact]
    public void MiddleSegmentsShareReproducibilityAndRestoreStyle()
    {
        var source = @"\left(\scriptstyle a\middle|\frac ab\right)\scriptstyle c";
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(@"\scriptstyle", error.Detail);
        Assert.Equal(source.IndexOf(@"\scriptstyle", StringComparison.Ordinal), error.Position);
        var result = Approximate(source);
        Assert.Equal(["-1", "-1", "-1"], Sizes(result.Paragraph));
        Assert.Single(result.Approximations);
    }

    [Theory]
    [InlineData(@"\frac{\scriptstyle x}y", "-1", MathMode.Display)]
    [InlineData(@"\frac{\textstyle x}y", "1", MathMode.Inline)]
    [InlineData(@"\cfrac{\scriptstyle x}y", "-1", MathMode.Display)]
    [InlineData(@"\sqrt[\scriptstyle n]{x}", "1", MathMode.Inline)]
    [InlineData(@"\prescript{\textstyle a}{b}{x}", "1", MathMode.Inline)]
    [InlineData(@"\overset{\textstyle a}{x}", "1", MathMode.Inline)]
    [InlineData(@"\underset{\textstyle a}{x}", "1", MathMode.Inline)]
    [InlineData(@"\stackrel{\textstyle a}{x}", "1", MathMode.Inline)]
    [InlineData(@"\overbrace{x}^{\textstyle a}", "1", MathMode.Inline)]
    [InlineData(@"\underbracket{x}_{\textstyle a}", "1", MathMode.Inline)]
    [InlineData(@"\xrightarrow[\textstyle a]{b}", "1,1", MathMode.Inline)]
    [InlineData(@"\lim_{\textstyle a}x", "1", MathMode.Inline)]
    [InlineData(@"\sum_{\textstyle a}x", "1", MathMode.Inline)]
    [InlineData(@"\sfrac{\textstyle x}y", "1", MathMode.Inline)]
    [InlineData(@"\nicefrac{\textstyle x}y", "1", MathMode.Inline)]
    [InlineData(@"x_{\begin{matrix}\scriptstyle a\end{matrix}}", "-1", MathMode.Inline)]
    [InlineData(@"\begin{cases}\scriptstyle a\end{cases}", "-1", MathMode.Display)]
    [InlineData(@"\boxed{\scriptstyle a}", "-1", MathMode.Inline)]
    [InlineData(@"\ab*(\scriptstyle a)\scriptstyle b", "-1,-1", MathMode.Inline)]
    [InlineData(@"\pab*{\scriptstyle a}\scriptstyle b", "-1,-1", MathMode.Inline)]
    public void NativeStyleTransitions(string source, string sizes, MathMode mode) => Assert.Equal(sizes.Split(','), Sizes(Convert(source, mode)));
}
