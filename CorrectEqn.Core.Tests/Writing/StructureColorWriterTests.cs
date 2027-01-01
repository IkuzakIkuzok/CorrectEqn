using CorrectEqn.Core.Writing;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Writing;

public sealed class StructureColorWriterTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;

    private static XElement Convert(string source, MathMode mode) =>
        Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode)).Descendants(M + "oMath"));

    private static void RemoveInvisibleControls(XElement math)
    {
        foreach (var control in math.Descendants(M + "ctrlPr").ToList())
        {
            var properties = control.Parent!;
            if (properties.Name.LocalName is not ("sSupPr" or "sSubPr" or "sSubSupPr" or "sPrePr" or "funcPr"
                or "limLowPr" or "limUppPr" or "eqArrPr" or "mPr" or "phantPr" or "boxPr")) continue;
            control.Remove();
            if (!properties.HasAttributes && !properties.Nodes().Any()) properties.Remove();
        }
    }

    private static void RoundTrip(string source, MathMode mode, string expected, bool exact)
    {
        var original = Convert(source, mode);
        var written = OmmlLatexWriter.Write(original, mode);
        Assert.Equal(expected, written);
        var replacement = Convert(written, mode);
        if (!exact)
        {
            RemoveInvisibleControls(original);
            RemoveInvisibleControls(replacement);
        }
        Assert.True(XNode.DeepEquals(original, replacement), $"{original}\n{replacement}");
    }

    [Theory]
    [InlineData(@"\textcolor{red}{\frac{a}{b}}",
        @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}", true)]
    [InlineData(@"a\textcolor{red}{\frac{a}{b}}c",
        @"a{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}c", true)]
    [InlineData(@"\color{red}\frac{a}{b}", @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}", true)]
    [InlineData(@"\color{red}a\frac{b}{c}d",
        @"\color[HTML]{FF0000}a\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}b}{\color[HTML]{FF0000}c}\color[HTML]{FF0000}d", true)]
    [InlineData(@"\textcolor{red}{\frac{\textcolor{blue}{a}}{\textcolor{blue}{b}}}",
        @"\color[HTML]{FF0000}\frac{\color[HTML]{0000FF}a}{\color[HTML]{0000FF}b}", true)]
    [InlineData(@"\textcolor{red}{\sqrt{x}}", @"\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\sqrt{\textcolor{blue}{x}}}", @"\color[HTML]{FF0000}\sqrt{\color[HTML]{0000FF}x}", true)]
    [InlineData(@"\textcolor{red}{\sqrt[3]{x}}",
        @"\color[HTML]{FF0000}\sqrt[\color[HTML]{FF0000}3]{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\left(x\right)}", @"\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\right)", true)]
    [InlineData(@"\textcolor{red}{\left(\textcolor{blue}{x}\right)}",
        @"\color[HTML]{FF0000}\left(\color[HTML]{0000FF}x\right)", true)]
    [InlineData(@"\left(\textcolor{red}{x}\right)", @"\left(\color[HTML]{FF0000}x\right)", true)]
    [InlineData(@"\textcolor{red}{\sum_{i}x_i}",
        @"\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}\color[HTML]{FF0000}x_{\color[HTML]{FF0000}i}", true)]
    [InlineData(@"\textcolor{red}{\sum_{i}}x_i", @"{\color[HTML]{FF0000}\sum_{\color[HTML]{FF0000}i}}x_{i}", true)]
    [InlineData(@"\textcolor{red}{\int_0^1 f}",
        @"\color[HTML]{FF0000}\int_{\color[HTML]{FF0000}0}^{\color[HTML]{FF0000}1}\color[HTML]{FF0000}f", true)]
    [InlineData(@"\textcolor{red}{\hat{x}}", @"\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\overline{x}}", @"\color[HTML]{FF0000}\overline{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\underbrace{x}_{n}}",
        @"\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}_{\color[HTML]{FF0000}n}", true)]
    [InlineData(@"\textcolor{red}{\overbrace{x}}", @"\color[HTML]{FF0000}\overbrace{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\boxed{x}}", @"\color[HTML]{FF0000}\boxed{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\cancel{x}}", @"\color[HTML]{FF0000}\cancel{\color[HTML]{FF0000}x}", true)]
    [InlineData(@"\textcolor{red}{\binom{n}{k}}",
        @"\color[HTML]{FF0000}\binom{\color[HTML]{FF0000}n}{\color[HTML]{FF0000}k}", true)]
    [InlineData(@"\textcolor{red}{\sin x}", @"\color[HTML]{FF0000}\sin\color[HTML]{FF0000}x", true)]
    [InlineData(@"\textcolor{red}{\lim_{n} a}",
        @"\color[HTML]{FF0000}\lim_{\color[HTML]{FF0000}n}\color[HTML]{FF0000}a", true)]
    [InlineData(@"\textcolor{red}{x^{2}}", @"\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}", true)]
    [InlineData(@"\textcolor{red}{\begin{pmatrix}a&b\end{pmatrix}}",
        @"\color[HTML]{FF0000}\begin{pmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{pmatrix}", true)]
    [InlineData(@"\textcolor{red}{\phantom{x}}", @"\phantom{\color[HTML]{FF0000}x}", false)]
    [InlineData(@"\textcolor{red}{\underset{a}{b}}", @"\underset{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}", false)]
    [InlineData(@"\textcolor{red}{\xrightarrow{f}}", @"\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}", true)]
    [InlineData(@"\textcolor{red}{\frac{\sqrt{a}}{b}}",
        @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{\color[HTML]{FF0000}b}", true)]
    [InlineData(@"\frac{\textcolor{red}{\sqrt{a}}}{b}", @"\frac{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}a}}{b}", true)]
    [InlineData(@"\textcolor{red}{\frac{a}{b}}\frac{c}{d}",
        @"{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}\frac{c}{d}", true)]
    [InlineData(@"\textcolor{red}{\frac{a}{b}}+\textcolor{blue}{\frac{c}{d}}",
        @"{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}+\color[HTML]{0000FF}\frac{\color[HTML]{0000FF}c}{\color[HTML]{0000FF}d}", true)]
    [InlineData(@"\frac{\color{red}a}{\color{red}b}", @"\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}", true)]
    [InlineData(@"\textcolor{red}{1:\frac{b}{c}}",
        @"\color[HTML]{FF0000}1\color[HTML]{FF0000}:\color[HTML]{FF0000}\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}b}{\color[HTML]{FF0000}c}", true)]
    [InlineData(@"\textcolor{red}{\mathbf{\frac{a}{b}}}",
        @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\mathbf{a}}{\color[HTML]{FF0000}\mathbf{b}}", true)]
    [InlineData(@"\mathbf{\textcolor{red}{\frac{a}{b}}}",
        @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}\mathbf{a}}{\color[HTML]{FF0000}\mathbf{b}}", true)]
    [InlineData(@"\textcolor{red}{\frac{a}{b}}^{2}",
        @"{\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}a}{\color[HTML]{FF0000}b}}^{2}", true)]
    [InlineData(@"\textcolor{red}{\begin{smallmatrix}a&b\end{smallmatrix}}",
        @"\begin{smallmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{smallmatrix}", false)]
    [InlineData(@"\color{red}\begin{smallmatrix}a&b\end{smallmatrix}",
        @"\begin{smallmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{smallmatrix}", false)]
    [InlineData(@"a\textcolor{red}{\begin{smallmatrix}a\end{smallmatrix}}b",
        @"a\begin{smallmatrix}\color[HTML]{FF0000}a\end{smallmatrix}b", false)]
    [InlineData(@"\textcolor{red}{\begin{bmatrix}a&b\end{bmatrix}}",
        @"\color[HTML]{FF0000}\begin{bmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{bmatrix}", true)]
    [InlineData(@"\textcolor{red}{\begin{Bmatrix}a&b\end{Bmatrix}}",
        @"\color[HTML]{FF0000}\begin{Bmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{Bmatrix}", true)]
    [InlineData(@"\textcolor{red}{\begin{vmatrix}a&b\end{vmatrix}}",
        @"\color[HTML]{FF0000}\begin{vmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{vmatrix}", true)]
    [InlineData(@"\textcolor{red}{\begin{Vmatrix}a&b\end{Vmatrix}}",
        @"\color[HTML]{FF0000}\begin{Vmatrix}\color[HTML]{FF0000}a & \color[HTML]{FF0000}b\end{Vmatrix}", true)]
    [InlineData(@"\textcolor{red}{\begin{cases}a&b\\c&d\end{cases}}",
        "\\color[HTML]{FF0000}\\begin{cases}\n  \\color[HTML]{FF0000}a & \\color[HTML]{FF0000}b\\\\\n  \\color[HTML]{FF0000}c & \\color[HTML]{FF0000}d\n\\end{cases}", true)]
    [InlineData(@"\left(\color{red}\begin{matrix}a\end{matrix}\right)",
        @"\begin{pmatrix}\color[HTML]{FF0000}a\end{pmatrix}", false)]
    [InlineData(@"\underbrace{\color{red}x}_{n}", @"\underbrace{\color[HTML]{FF0000}x}_{n}", true)]
    [InlineData(@"\textcolor{red}{\underbrace{x}}_{n}",
        @"{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}_{n}", true)]
    [InlineData(@"\begin{pmatrix}\textcolor{red}{a}&b\end{pmatrix}",
        @"\begin{pmatrix}\color[HTML]{FF0000}a & b\end{pmatrix}", true)]
    [InlineData(@"\textcolor{red}{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{\sqrt{x}}}}}}}}}",
        @"\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}\sqrt{\color[HTML]{FF0000}x}}}}}}}}", true)]
    [InlineData(@"\color{red}\hat{\hat{\hat{\hat{\hat{\hat{\hat{\hat{x}}}}}}}}",
        @"\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}\hat{\color[HTML]{FF0000}x}}}}}}}}", true)]
    [InlineData(@"\textcolor{red}{\left(x\middle|y\right)}",
        @"\color[HTML]{FF0000}\left(\color[HTML]{FF0000}x\middle|\color[HTML]{FF0000}y\right)", true)]
    public void InlineRoundTrip(string source, string expected, bool exact) =>
        RoundTrip(source, MathMode.Inline, expected, exact);

    [Fact]
    public void SidesetWithLimit() =>
        RoundTrip(@"\textcolor{red}{\sideset{_a}{_b}\sum_i} x", MathMode.Display,
            @"\underset{\color[HTML]{FF0000}i}{\color[HTML]{FF0000}\sideset{_{\color[HTML]{FF0000}a}^{}}{_{\color[HTML]{FF0000}b}}\sum}x",
            exact: false);

    private static void AssertWritten(XElement math, MathMode mode, string? expected)
    {
        if (expected is null)
        {
            var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, mode));
            Assert.Equal("m:ctrlPr", error.Construct);
        }
        else Assert.Equal(expected, OmmlLatexWriter.Write(math, mode));
    }

    // Equations saved and reopened in Word, including the spaces on either side of the boxed colon.
    private const string Word8 =
        """<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><m:f><m:fPr><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:fPr><m:num><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>ab</m:t></m:r></m:num><m:den><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>c</m:t></m:r></m:den></m:f></m:oMath>""";

    private const string Word9 =
        """<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>ab </m:t></m:r><m:box><m:boxPr><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:boxPr><m:e><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>:</m:t></m:r></m:e></m:box><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t> c</m:t></m:r></m:oMath>""";

    private const string Word15 =
        """<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><m:f><m:fPr><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:fPr><m:num><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /></w:rPr><m:t>ab</m:t></m:r><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /></w:rPr></m:ctrlPr></m:num><m:den><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /></w:rPr><m:t>c</m:t></m:r><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /></w:rPr></m:ctrlPr></m:den></m:f></m:oMath>""";

    private const string Word16 =
        """<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><m:f><m:fPr><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /></w:rPr></m:ctrlPr></m:fPr><m:num><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>ab</m:t></m:r><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:num><m:den><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>c</m:t></m:r><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:den></m:f></m:oMath>""";

    private const string Word17 =
        """<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><m:rad><m:radPr><m:degHide m:val="1" /><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /></w:rPr></m:ctrlPr></m:radPr><m:deg><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:deg><m:e><m:r><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr><m:t>ab</m:t></m:r><m:ctrlPr><w:rPr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:rFonts w:ascii="Cambria Math" w:hAnsi="Cambria Math" /><w:color w:val="FF0000" /></w:rPr></m:ctrlPr></m:e></m:rad></m:oMath>""";

    [Theory]
    [InlineData(Word8, @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}")]
    [InlineData(Word9, @"\color[HTML]{FF0000}ab\color[HTML]{FF0000}:\color[HTML]{FF0000}c")]
    [InlineData(Word15, null)]
    [InlineData(Word16, @"\frac{\color[HTML]{FF0000}ab}{\color[HTML]{FF0000}c}")]
    [InlineData(Word17, @"\sqrt{\color[HTML]{FF0000}ab}")]
    public void SavedByWord(string xml, string? expected) =>
        AssertWritten(XElement.Parse(xml, LoadOptions.PreserveWhitespace), MathMode.Display, expected);

    [Theory]
    [InlineData(@"\frac{a}{b}", "f", null)]
    [InlineData(@"\color{red}a:b", "box", @"\color[HTML]{FF0000}a\color[HTML]{FF0000}:\color[HTML]{FF0000}b")]
    public void AddedControlColor(string source, string structure, string? expected)
    {
        var math = Convert(source, MathMode.Inline);
        var targets = math.Descendants(M + structure).ToList();
        Assert.NotEmpty(targets);
        foreach (var target in targets)
            target.AddFirst(new XElement(M + (structure + "Pr"), new XElement(M + "ctrlPr",
                new XElement(W + "rPr", new XElement(W + "color", new XAttribute(W + "val", "FF0000"))))));
        AssertWritten(math, MathMode.Inline, expected);
    }

    [Theory]
    [InlineData(@"\textcolor{red}{\frac{\sqrt{a}}{b}}", MathMode.Inline, "radPr", null)]
    [InlineData(@"\textcolor{red}{\frac{x^{2}}{b}}", MathMode.Inline, "sSupPr",
        @"\color[HTML]{FF0000}\frac{\color[HTML]{FF0000}x^{\color[HTML]{FF0000}2}}{\color[HTML]{FF0000}b}")]
    [InlineData(@"\textcolor{red}{\underbrace{x}_{\sqrt{n}}}", MathMode.Inline, "radPr",
        @"\underset{\sqrt{\color[HTML]{FF0000}n}}{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}")]
    [InlineData(@"\textcolor{red}{\sideset{_{\sqrt{a}}}{_b}\sum}", MathMode.Display, "radPr", null)]
    public void RemovedControlColor(string source, MathMode mode, string properties, string? expected)
    {
        var math = Convert(source, mode);
        Assert.Single(math.Descendants(M + properties).Elements(M + "ctrlPr")).Remove();
        AssertWritten(math, mode, expected);
    }

    [Theory]
    [InlineData(@"\textcolor{red}{\frac{a}{b}}", MathMode.Inline, "f", "num", null)]
    [InlineData(@"\textcolor{red}{x^{2}}", MathMode.Inline, "sSup", "e", @"x^{\color[HTML]{FF0000}2}")]
    [InlineData(@"\textcolor{red}{\sideset{_a}{_b}\sum}", MathMode.Display, "sPre", "sub", null)]
    [InlineData(@"\textcolor{red}{\underbrace{x}_{n}}", MathMode.Inline, "limLow", "lim",
        @"\underset{n}{\color[HTML]{FF0000}\underbrace{\color[HTML]{FF0000}x}}")]
    [InlineData(@"\textcolor{red}{\overbrace{x}^{n}}", MathMode.Inline, "limUpp", "lim",
        @"\overset{n}{\color[HTML]{FF0000}\overbrace{\color[HTML]{FF0000}x}}")]
    public void UncoloredArgument(string source, MathMode mode, string structure, string argument, string? expected)
    {
        var math = Convert(source, mode);
        var target = Assert.Single(math.Descendants(M + structure).Elements(M + argument));
        var colors = target.Descendants(W + "color").ToList();
        Assert.NotEmpty(colors);
        colors.Remove();
        AssertWritten(math, mode, expected);
    }
}
