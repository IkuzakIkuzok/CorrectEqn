using CorrectEqn.Core.Latex;
using System;
using System.Diagnostics;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AmsmathFractionTests
{
    private const string Definitions = @"\newcommand{\half}{1\over 2}\newcommand{\ov}{\over}";

    private static void SameMath(XElement expected, XElement actual)
    {
        var math = OpenXmlNamespaces.Math + "oMath";
        Assert.True(XNode.DeepEquals(Assert.Single(expected.Descendants(math)), Assert.Single(actual.Descendants(math))),
            $"Expected {expected}\nActual {actual}");
    }

    private static void Equivalent(string source, string expected, MathMode mode, LatexMacros macros)
    {
        var input = new LatexInput(source, mode);
        var baseline = new LatexInput(expected, mode);
        SameMath(OmmlConverter.Convert(baseline), OmmlConverter.Convert(input, macros));
        var result = OmmlConverter.ConvertApproximately(input, macros);
        var reference = OmmlConverter.ConvertApproximately(baseline, LatexMacros.Empty);
        SameMath(reference.Paragraph, result.Paragraph);
        Assert.Equal(reference.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)),
            result.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)));
    }

    [Theory] // C1
    [InlineData(@"a\over b", @"\frac{a}{b}")]
    [InlineData(@"1\over 2", @"\frac{1}{2}")]
    [InlineData(@"a\atop b", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"n\choose k", @"\binom{n}{k}")]
    [InlineData(@"n\brack k", @"\genfrac{[}{]}{0pt}{}{n}{k}")]
    [InlineData(@"n\brace k", @"\genfrac{\{}{\}}{0pt}{}{n}{k}")]
    [InlineData(@"a\overwithdelims() b", @"\left(\frac{a}{b}\right)")]
    [InlineData(@"a\overwithdelims\{\} b", @"\left\{\frac{a}{b}\right\}")]
    [InlineData(@"a\atopwithdelims[] b", @"\genfrac{[}{]}{0pt}{}{a}{b}")]
    [InlineData(@"a\atopwithdelims.. b", @"\genfrac{.}{.}{0pt}{}{a}{b}")]
    [InlineData(@"a\abovewithdelims() 0pt b", @"\binom{a}{b}")]
    [InlineData(@"a\over b", @"\frac{a}{b}", MathMode.Display)]
    [InlineData(@"a\above 0,0pt b", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"a\above 0pt b", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"a\above -0pt b", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"a\above 0PT b", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"x{a\over b}y", @"x{\frac{a}{b}}y")]
    [InlineData(@"{a+b\over c}", @"{\frac{a+b}{c}}")]
    [InlineData(@"{n\choose k}", @"{\binom{n}{k}}")]
    [InlineData(@"{a\over b}+{c\atop d}", @"{\frac{a}{b}}+{\genfrac{}{}{0pt}{}{c}{d}}")]
    [InlineData(@"{a\over b}\over c", @"\frac{\frac{a}{b}}{c}")]
    [InlineData(@"\frac{a\over b}{c}", @"\frac{\frac{a}{b}}{c}")]
    [InlineData(@"\sqrt{a\over b}", @"\sqrt{\frac{a}{b}}")]
    [InlineData(@"\sqrt[a\over b]{c}", @"\sqrt[\frac{a}{b}]{c}")]
    [InlineData(@"x^{a\over b}", @"x^{\frac{a}{b}}")]
    [InlineData(@"\xrightarrow[a\over b]{c}", @"\xrightarrow[\frac{a}{b}]{c}")]
    [InlineData(@"\xleftarrow[a\over b]{c}", @"\xleftarrow[\frac{a}{b}]{c}")]
    [InlineData(@"\xrightarrow{a\over b}", @"\xrightarrow{\frac{a}{b}}")]
    [InlineData(@"\overset{a\over b}{x}", @"\overset{\frac{a}{b}}{x}")]
    [InlineData(@"\underset{a\over b}{x}", @"\underset{\frac{a}{b}}{x}")]
    [InlineData(@"\overbrace{a\over b}^{c\over d}", @"\overbrace{\frac{a}{b}}^{\frac{c}{d}}")]
    [InlineData(@"\sum_{i\over j} x", @"\sum_{\frac{i}{j}} x")]
    [InlineData(@"\lim_{a\over b}", @"\lim_{\frac{a}{b}}")]
    [InlineData(@"\prescript{a\over b}{c}{x}", @"\prescript{\frac{a}{b}}{c}{x}")]
    [InlineData(@"\boxed{a\over b}", @"\boxed{\frac{a}{b}}")]
    [InlineData(@"\mathrm{a\over b}", @"\mathrm{\frac{a}{b}}")]
    [InlineData(@"\ensuremath{a\over b}", @"\ensuremath{\frac{a}{b}}")]
    [InlineData(@"\root a\over b\of x", @"\sqrt[\frac{a}{b}]{x}")]
    [InlineData(@"\left(a\over b\right)", @"\left(\frac{a}{b}\right)")]
    [InlineData(@"\left(a\over b\middle| c\over d\right)", @"\left(\frac{a}{b}\middle|\frac{c}{d}\right)")]
    [InlineData(@"\left.a\over b\right|", @"\left.\frac{a}{b}\right|")]
    [InlineData(@"\ab(a\over b)", @"\ab(\frac{a}{b})")]
    [InlineData(@"\left(\right.a\over b", @"\frac{\left(\right.a}{b}")]
    [InlineData(@"\sin(a\over b)", @"\frac{\sin(a}{b)}")]
    [InlineData(@"\begin{matrix}a\over b&c\\d&e\atop f\end{matrix}", @"\begin{matrix}\frac{a}{b}&c\\d&\genfrac{}{}{0pt}{}{e}{f}\end{matrix}")]
    [InlineData(@"\begin{cases}a\over b&x\\c\end{cases}", @"\begin{cases}\frac{a}{b}&x\\c\end{cases}")]
    [InlineData(@"\begin{cases}a&b\over c\end{cases}", @"\begin{cases}a&\frac{b}{c}\end{cases}")]
    [InlineData(@"\begin{array}{cc}a\over b&c\end{array}", @"\begin{array}{cc}\frac{a}{b}&c\end{array}")]
    [InlineData(@"\begin{aligned}a\over b&=c\over d\end{aligned}", @"\begin{aligned}\frac{a}{b}&\frac{=c}{d}\end{aligned}")]
    [InlineData(@"\begin{aligned}a&=b\over c\end{aligned}", @"\begin{aligned}a&\frac{=b}{c}\end{aligned}")]
    [InlineData(@"\begin{gathered}a\over b\\c\end{gathered}", @"\begin{gathered}\frac{a}{b}\\c\end{gathered}")]
    [InlineData(@"\begin{gather}a\over b\\c\end{gather}", @"\begin{gather}\frac{a}{b}\\c\end{gather}", MathMode.Display)]
    [InlineData(@"\begin{align}a\over b&=c\end{align}", @"\begin{align}\frac{a}{b}&=c\end{align}", MathMode.Display)]
    [InlineData(@"\begin{split}a\over b&=c\end{split}", @"\begin{split}\frac{a}{b}&=c\end{split}", MathMode.Display)]
    [InlineData(@"\begin{equation}a\over b\end{equation}", @"\begin{equation}\frac{a}{b}\end{equation}", MathMode.Display)]
    [InlineData(@"\over b", @"\frac{}{b}")]
    [InlineData(@"a\over", @"\frac{a}{}")]
    [InlineData(@"{}\over{}", @"\frac{}{}")]
    [InlineData(@"\sin x\over y", @"\frac{\sin x}{y}")]
    [InlineData(@"\sum_i a\over b", @"\frac{\sum_i a}{b}")]
    [InlineData(@"\operatorname{f}a\over b", @"\frac{\operatorname{f}a}{b}")]
    [InlineData(@"\overline{x}\over y", @"\frac{\overline{x}}{y}")]
    [InlineData(@"a\over -b", @"\frac{a}{-b}")]
    [InlineData(@"a-\over b", @"\frac{a-}{b}")]
    [InlineData(@"a=\over b", @"\frac{a=}{b}")]
    [InlineData(@"a\over =b", @"\frac{a}{=b}")]
    [InlineData(@"x: \over y", @"\frac{x:}{y}")]
    [InlineData(@"12\over 34", @"\frac{12}{34}")]
    [InlineData(@"1.\over 5", @"\frac{1.}{5}")]
    [InlineData(@"a'\over b", @"\frac{a'}{b}")]
    [InlineData(@"a\over^2 b", @"\frac{a}{^2 b}")]
    [InlineData(@"a\,\over b", @"\frac{a\,}{b}")]
    [InlineData(@"\sin\over x", @"\frac{\sin}{x}")]
    [InlineData(@"\sin(x)\over y", @"\frac{\sin(x)}{y}")]
    [InlineData(@"\sin(x+{a\over b})", @"\sin(x+{\frac{a}{b}})")]
    [InlineData(@"a\over\sin(x)", @"\frac{a}{\sin(x)}")]
    [InlineData(@"\sum_i\over b", @"\frac{\sum_i}{b}", MathMode.Display)]
    [InlineData(@"a\over\sum_i b", @"\frac{a}{\sum_i b}", MathMode.Display)]
    [InlineData(@"\sin\over x", @"\frac{\sin}{x}", MathMode.Display)]
    [InlineData(@"{\displaystyle a\over b}", @"{\frac{\displaystyle a}{b}}")]
    [InlineData(@"\scriptstyle a\over b", @"\frac{\scriptstyle a}{b}")]
    [InlineData(@"a\over\scriptstyle b", @"\frac{a}{\scriptstyle b}")]
    [InlineData(@"{a\over\color{red}b c}", @"{\frac{a}{\color{red}bc}}")]
    [InlineData(@"\color{red}{a\over b}", @"\color{red}{\frac{a}{b}}")]
    [InlineData(@"\textcolor{red}{a\over b}", @"\textcolor{red}{\frac{a}{b}}")]
    [InlineData(@"\textcolor{red}{a\atop b}", @"\textcolor{red}{\genfrac{}{}{0pt}{}{a}{b}}")]
    [InlineData(@"\textcolor{red}{n\brack k}", @"\textcolor{red}{\genfrac{[}{]}{0pt}{}{n}{k}}")]
    [InlineData(@"a\over b\tag{1}", @"\frac{a}{b}\tag{1}", MathMode.Display)]
    [InlineData(@"\tag{1}a\over b", @"\tag{1}\frac{a}{b}", MathMode.Display)]
    [InlineData(@"\label{x}a\over b", @"\label{x}\frac{a}{b}", MathMode.Display)]
    [InlineData(@"a\over b\label{x}", @"\frac{a}{b}\label{x}", MathMode.Display)]
    [InlineData(@"\label{a}\tag{1}a\over b", @"\label{a}\tag{1}\frac{a}{b}", MathMode.Display)]
    [InlineData(@"a\over b\notag", @"\frac{a}{b}\notag", MathMode.Display)]
    [InlineData(@"a\over b\nonumber", @"\frac{a}{b}\nonumber", MathMode.Display)]
    public void InfixFractions(string source, string expected, MathMode mode = MathMode.Inline) =>
        Equivalent(source, expected, mode, LatexMacros.Empty);

    [Theory] // C1
    [InlineData(@"x+\half", @"\frac{x+1}{2}")]
    [InlineData(@"x+{\half}", @"x+{\frac{1}{2}}")]
    [InlineData(@"{\half}\over 3", @"\frac{\frac{1}{2}}{3}")]
    [InlineData(@"a\ov b", @"\frac{a}{b}")]
    public void ExpandedFractions(string source, string expected) =>
        Equivalent(source, expected, MathMode.Inline, LatexMacros.Parse(Definitions));

    [Theory] // C2
    [InlineData(@"\genfrac{}{}{}{}{a}{b}", @"\frac{a}{b}")]
    [InlineData(@"\genfrac(){0pt}{}{a}{b}", @"\binom{a}{b}")]
    [InlineData(@"\genfrac{(}{)}{0pt}{}{a}{b}", @"\binom{a}{b}")]
    [InlineData(@"\genfrac{(}{)}{}{}{a}{b}", @"\left(\frac{a}{b}\right)")]
    [InlineData(@"\genfrac{.}{.}{}{}{a}{b}", @"\left.\frac{a}{b}\right.")]
    [InlineData(@"\genfrac{\langle}{\rangle}{}{}{a}{b}", @"\left\langle\frac{a}{b}\right\rangle")]
    [InlineData(@"\genfrac\langle\rangle{}{}{a}{b}", @"\left\langle\frac{a}{b}\right\rangle")]
    [InlineData(@"\genfrac{}{}{0.0mm}{}{a}{b}", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac{}{}{ 0 pt }{ }{a}{b}", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac{}{}{+0pt}{}{a}{b}", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"a\above 0 pt b", @"\genfrac{}{}{0pt}{}{a}{b}")]
    [InlineData(@"\genfrac{}{}{ }{}{a}{b}", @"\frac{a}{b}")]
    [InlineData(@"\genfrac{}{}{}{ 1 }{a}{b}", @"\tfrac{a}{b}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{}{1}{a}{b}", @"\tfrac{a}{b}")]
    [InlineData(@"\genfrac{}{}{}{1}{a}{b}", @"\tfrac{a}{b}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{}{0}{a}{b}", @"\dfrac{a}{b}", MathMode.Display)]
    [InlineData(@"\genfrac{(}{)}{0pt}{1}{a}{b}", @"\tbinom{a}{b}", MathMode.Display)]
    [InlineData(@"x^{\genfrac{}{}{}{2}{a}{b}}", @"x^{\frac{a}{b}}")]
    [InlineData(@"\frac{1}{\genfrac{}{}{}{0}{a}{b}}", @"\frac{1}{\dfrac{a}{b}}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{0pt}{1}{a}{b}", @"{\textstyle\genfrac{}{}{0pt}{}{a}{b}}", MathMode.Display)]
    [InlineData(@"\genfrac{[}{]}{0pt}{1}{a}{b}", @"\left[{\textstyle\genfrac{}{}{0pt}{}{a}{b}}\right]", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{}1{a}{b}", @"\genfrac{}{}{}{1}{a}{b}")]
    [InlineData(@"\genfrac{}{}{}1{a}{b}", @"\tfrac{a}{b}", MathMode.Display)]
    [InlineData(@"\genfrac(){0pt}1{a}{b}", @"\tbinom{a}{b}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{0pt}0{a}{b}", @"\genfrac{}{}{0pt}{0}{a}{b}", MathMode.Display)]
    [InlineData(@"\genfrac{}{}{}12{b}", @"\genfrac{}{}{}{1}{2}{b}", MathMode.Display)]
    public void GeneralizedFractions(string source, string expected, MathMode mode = MathMode.Inline) =>
        Equivalent(source, expected, mode, LatexMacros.Empty);

    [Theory] // C3
    [InlineData(@"\root 3\of x", @"\sqrt[3]{x}")]
    [InlineData(@"\root {3}\of x", @"\sqrt[3]{x}")]
    [InlineData(@"\root 3\of {x+1}", @"\sqrt[3]{x+1}")]
    [InlineData(@"\root n+1\of x^2", @"\sqrt[n+1]{x}^2")]
    [InlineData(@"\root\of x", @"\sqrt[]{x}")]
    public void RootDegrees(string source, string expected) =>
        Equivalent(source, expected, MathMode.Inline, LatexMacros.Empty);

    [Fact] // C1
    public void SmallMatrixNeedsTheSameApproximation()
    {
        var input = new LatexInput(@"\begin{smallmatrix}a\over b\end{smallmatrix}", MathMode.Inline);
        var baseline = new LatexInput(@"\begin{smallmatrix}\frac{a}{b}\end{smallmatrix}", MathMode.Inline);
        foreach (var equation in new[] { input, baseline })
        {
            var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(equation));
            Assert.Equal((LatexErrorKind.UnsupportedEnvironment, 0, "smallmatrix"), (error.Kind, error.Position, error.Detail));
        }
        var actual = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        var expected = OmmlConverter.ConvertApproximately(baseline, LatexMacros.Empty);
        SameMath(expected.Paragraph, actual.Paragraph);
        Assert.Equal(expected.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)),
            actual.Approximations.Select(a => (a.Original, a.Replacement, a.Kind)));
    }

    private static void ConvertsWithinThreeSeconds(string source)
    {
        var input = new LatexInput(source, MathMode.Display);
        var watch = Stopwatch.StartNew();
        OmmlConverter.Convert(input);
        watch.Stop();
        Assert.True(watch.Elapsed < TimeSpan.FromSeconds(3), $"Conversion took {watch.Elapsed}.");
    }

    [Fact] // C12
    public void DeeplyNestedFraction() => ConvertsWithinThreeSeconds(
        string.Concat(Enumerable.Repeat("{" + string.Concat(Enumerable.Repeat("x+", 40)), 200)) + @"a\over b" + new string('}', 200));

    [Fact] // C12
    public void ManyFractions() => ConvertsWithinThreeSeconds(string.Concat(Enumerable.Repeat(@"{a\over b}", 30_000)));

    [Fact] // C12
    public void ManyRoots() => ConvertsWithinThreeSeconds(string.Concat(Enumerable.Repeat(@"\root 3\of x", 30_000)));

    [Theory] // C12
    [InlineData("{", @"a\over b", 255)]
    [InlineData(@"x\over{", "a", 1785)]
    public void ExcessiveNesting(string prefix, string middle, int position)
    {
        var input = new LatexInput(string.Concat(Enumerable.Repeat(prefix, 100_000)) + middle + new string('}', 100_000), MathMode.Display);
        foreach (var approximate in new[] { false, true })
        {
            var watch = Stopwatch.StartNew();
            var error = Assert.Throws<LatexConversionException>(() =>
            {
                if (approximate) OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
                else OmmlConverter.Convert(input);
            });
            watch.Stop();
            Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
            Assert.Equal(position, error.Position);
            Assert.True(watch.Elapsed < TimeSpan.FromSeconds(2), $"Conversion took {watch.Elapsed}.");
        }
    }
}
