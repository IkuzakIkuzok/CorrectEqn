using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using CorrectEqn.Core.Writing;
using System;
using System.IO;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Writing;

public sealed class OmmlLatexWriterTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly XNamespace W = OpenXmlNamespaces.WordprocessingML;

    private static XElement Convert(string source, MathMode mode) =>
        Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode)).Descendants(M + "oMath"));

    // Independent comparison of the converter's output with Word's representation.
    // Keep italic styles for spelling tests, but compare equations as Word stores them.
    private static XElement Normalize(XElement source, bool asWord = false)
    {
        var math = new XElement(source);
        math.DescendantsAndSelf().Attributes(XNamespace.Xml + "space").Remove();
        if (asWord)
        {
            foreach (var run in math.Descendants(M + "r"))
            {
                var properties = run.Element(M + "rPr");
                if (properties is null) continue;
                properties.Elements(M + "sty").Where(s => (string?)s.Attribute(M + "val") == "i").Remove();
                // A math alphabet leaves signs unchanged (WORD-BEHAVIOR.md).
                if (properties.Element(M + "nor") is null && properties.Element(M + "sty") is null
                    && !run.Value.Any(char.IsLetterOrDigit)) properties.Elements(M + "scr").Remove();
            }
        }
        foreach (var properties in math.Descendants(W + "rPr"))
        {
            var text = properties.Parent?.Element(M + "rPr")?.Element(M + "nor") is not null;
            properties.Elements().Where(e => e.Name != W + "color" && !(text && (e.Name == W + "b" || e.Name == W + "i"))).Remove();
        }
        // Word keeps the color of a structure's own characters.
        math.Descendants(M + "ctrlPr").Where(c => c.Element(W + "rPr")?.Element(W + "color") is null
            || c.Parent?.Parent is not { } structure || structure.Name.Namespace != M
            || structure.Name.LocalName is not ("acc" or "bar" or "borderBox" or "d" or "f" or "groupChr" or "nary" or "rad")
            || c.Parent.Name != M + (structure.Name.LocalName + "Pr")).Remove();
        math.Descendants(W + "bookmarkStart").Attributes(W + "id").Remove();
        math.Descendants(W + "bookmarkEnd").Attributes(W + "id").Remove();
        foreach (var instruction in math.Descendants(W + "instrText").ToList()) instruction.Name = M + "t";
        foreach (var row in math.Descendants(M + "eqArr").Elements(M + "e"))
        {
            var inField = false;
            var result = false;
            foreach (var run in row.Elements(M + "r").ToList())
            {
                var type = (string?)run.Element(W + "fldChar")?.Attribute(W + "fldCharType");
                if (type == "begin") inField = true;
                if (!inField) continue;
                run.Elements(M + "rPr").Remove();
                if (type == "end") inField = result = false;
                else if (type == "separate") result = true;
                else if (result) run.Remove();
            }
        }
        foreach (var (parent, property, value) in new[]
        {
            ("radPr", "degHide", "0"), ("naryPr", "subHide", "0"), ("naryPr", "supHide", "0"),
            ("dPr", "begChr", "("), ("dPr", "endChr", ")"), ("naryPr", "chr", "∫"), ("accPr", "chr", "\u0302"),
        })
            math.Descendants(M + parent).Elements(M + property).Where(p => (string?)p.Attribute(M + "val") == value).Remove();
        foreach (var matrix in math.Descendants(M + "m"))
        {
            var groups = matrix.Element(M + "mPr")?.Element(M + "mcs");
            if (groups is null || groups.Elements(M + "mc").Count() != 1) continue;
            var properties = groups.Element(M + "mc")!.Element(M + "mcPr")!;
            if ((int?)properties.Element(M + "count")?.Attribute(M + "val") == matrix.Element(M + "mr")!.Elements().Count()
                && (string?)properties.Element(M + "mcJc")?.Attribute(M + "val") == "center") groups.Remove();
        }
        math.Descendants().Where(p => p.Name.LocalName.EndsWith("Pr", StringComparison.Ordinal) && !p.HasElements).Remove();
        math.Descendants(M + "r").Where(r => r.Element(M + "t")?.Value == "").Remove();
        foreach (var parent in math.DescendantsAndSelf().ToList())
        {
            XElement? previous = null;
            foreach (var child in parent.Elements().ToList())
            {
                if (child.Name != M + "r" || child.Element(M + "t") is null) previous = null;
                else if (previous is null || !XNode.DeepEquals(previous.Element(M + "rPr"), child.Element(M + "rPr"))
                    || !XNode.DeepEquals(previous.Element(W + "rPr"), child.Element(W + "rPr"))) previous = child;
                else
                {
                    previous.Element(M + "t")!.Value += child.Element(M + "t")!.Value;
                    child.Remove();
                }
            }
        }
        return math;
    }

    private static void RoundTrip(string source, MathMode mode, string? expected = null, string? contains = null)
    {
        var equation = Convert(source, mode);
        var normalized = Normalize(equation);
        var expectedMath = Normalize(equation, asWord: true);
        foreach (var input in new[] { equation, normalized })
        {
            var original = new XElement(input);
            var latex = OmmlLatexWriter.Write(input, mode);
            Assert.True(XNode.DeepEquals(original, input), "Write modified its input");
            var lines = latex.Split(["\n"], StringSplitOptions.None);
            Assert.NotEmpty(lines[0]);
            Assert.NotEmpty(lines[lines.Length - 1]);
            Assert.All(lines, line => Assert.DoesNotMatch(@"[\r\n]| \z", line));
            if (expected is not null) Assert.Equal(expected, latex);
            if (contains is not null) Assert.Contains(contains, latex);
            var result = Normalize(Convert(latex, mode), asWord: true);
            Assert.True(XNode.DeepEquals(expectedMath, result), $"{mode} {source} → {latex}\n{expectedMath}\n{result}");
        }
    }

    [Theory]
    [InlineData("x^2", "x^{2}")]
    [InlineData(@"\frac ab", @"\frac{a}{b}")]
    [InlineData(@"\alpha x+\beta", @"\alpha x+\beta")]
    [InlineData(@"\sqrt[3]x", @"\sqrt[3]{x}")]
    [InlineData(@"\sum_{i=1}^n i", @"\sum_{i=1}^{n}i")]
    [InlineData(@"\mathrm d x", @"\mathrm{d}x")]
    [InlineData(@"\hat x", @"\hat{x}")]
    [InlineData(@"\left(a\right)", @"\left(a\right)")]
    [InlineData("f(x,y)", "f(x,y)")]
    [InlineData(@"\sin^2 x + \cos^2 x = 1", @"\sin^{2}x+\cos^{2}x=1")]
    [InlineData(@"\int_0^\infty e^{-x^2}\,dx", @"\int_{0}^{\infty}e^{-x^{2}}\,dx")]
    [InlineData(@"\sum_{k=0}^{n} \binom{n}{k}", @"\sum_{k=0}^{n}\binom{n}{k}")]
    [InlineData(@"\operatorname{rank} A", @"\operatorname{rank}A")]
    [InlineData(@"\mathbb{R}^n", @"\mathbb{R}^{n}")]
    [InlineData("x'' + y'", "x''+y'")]
    [InlineData(@"\begin{pmatrix}a&b\\c&d\end{pmatrix}",
        "\\begin{pmatrix}\n  a & b\\\\\n  c & d\n\\end{pmatrix}")]
    [InlineData(@"\begin{cases}1 & x>0\\0&\text{otherwise}\end{cases}",
        "\\begin{cases}\n  1 & x>0\\\\\n  0 & \\text{otherwise}\n\\end{cases}")]
    [InlineData(@"\underbrace{a+b}_{2}", @"\underbrace{a+b}_{2}")]
    [InlineData(@"\overbrace{a+b}^n", @"\overbrace{a+b}^{n}")]
    [InlineData(@"\begin{bmatrix}x\end{bmatrix}", @"\begin{bmatrix}x\end{bmatrix}")]
    [InlineData(@"\begin{bmatrix}x&y\end{bmatrix}",
        @"\begin{bmatrix}x & y\end{bmatrix}")]
    [InlineData(@"\begin{Bmatrix}x\end{Bmatrix}", @"\begin{Bmatrix}x\end{Bmatrix}")]
    [InlineData(@"\begin{Bmatrix}x&y\end{Bmatrix}",
        @"\begin{Bmatrix}x & y\end{Bmatrix}")]
    [InlineData(@"\begin{vmatrix}x\end{vmatrix}", @"\begin{vmatrix}x\end{vmatrix}")]
    [InlineData(@"\begin{vmatrix}x&y\end{vmatrix}",
        @"\begin{vmatrix}x & y\end{vmatrix}")]
    [InlineData(@"\begin{Vmatrix}x\end{Vmatrix}", @"\begin{Vmatrix}x\end{Vmatrix}")]
    [InlineData(@"\begin{Vmatrix}x&y\end{Vmatrix}",
        @"\begin{Vmatrix}x & y\end{Vmatrix}")]
    [InlineData(@"\begin{matrix}x\end{matrix}", @"\begin{matrix}x\end{matrix}")]
    [InlineData(@"\begin{matrix}x&y\end{matrix}",
        @"\begin{matrix}x & y\end{matrix}")]
    [InlineData(@"\sin x+\cos y", @"\sin x+\cos y")]
    [InlineData(@"{\sin x}y+{ab}^2+\int{a+b}", @"{\sin x}y+{ab}^{2}+\int{a+b}")]
    [InlineData(@"a;b,\,c,x_{i,\,j}", @"a;b,\,c,x_{i,\,j}")]
    [InlineData(@"a{,}b;c,\,", @"a{,}b;c,\,")]
    [InlineData(@"x\prime\prime+y\prime\prime^2", @"x{'}'+y'{'}^{2}")]
    [InlineData(@"\begin{matrix}[x]\\{}[y]\end{matrix}",
        "\\begin{matrix}\n  [x]\\\\\n  {}[y]\n\\end{matrix}")]
    [InlineData(@"\begin{aligned}{}[x]&=y\end{aligned}",
        @"\begin{aligned}{}[x] &= y\end{aligned}")]
    [InlineData(@"\left\{\begin{array}{@{}lr@{}}a&b\end{array}\right.",
        @"\left\{\begin{array}{@{}lr@{}}a & b\end{array}\right.")]
    [InlineData(@"\left(\begin{matrix}x\end{matrix}+y\right)", @"\left(\begin{matrix}x\end{matrix}+y\right)")]
    [InlineData(@"\underset{n}{\overbrace{x}}", @"\underset{n}{\overbrace{x}}")]
    [InlineData(@"\textcolor{red}{x}+y", @"{\color[HTML]{FF0000}x}+y")]
    [InlineData(@"\mathbf{ab}\mathbf c+\mathbb R", @"\mathbf{abc}+\mathbb{R}")]
    [InlineData(@"\le\land\rightarrow", @"\leq\wedge\to")]
    [InlineData(@"\{\}\#\%\&\_\$", @"\{\}\#\%\&\_\$")]
    [InlineData(@"\thinspace\medspace\thickspace\quad x", @"\,\:\;\quad x")]
    [InlineData(@"\widehat\alpha", @"\hat{\alpha}")]
    [InlineData(@"\text{a b}\text{ c}", @"\text{a b c}")]
    [InlineData(@"x=\begin{pmatrix}a&b\\c&d\end{pmatrix}+y",
        "x=\\begin{pmatrix}\n  a & b\\\\\n  c & d\n\\end{pmatrix}+y")]
    [InlineData(@"\begin{pmatrix}a&b\end{pmatrix}",
        @"\begin{pmatrix}a & b\end{pmatrix}")]
    [InlineData(@"\left(\begin{matrix}x&y\end{matrix}+y\right)",
        @"\left(\begin{matrix}x & y\end{matrix}+y\right)")]
    [InlineData(@"\begin{array}[t]{@{}lr@{}}a&b\\c&\end{array}",
        "\\begin{array}[t]{@{}lr@{}}\n  a & b\\\\\n  c &\n\\end{array}")]
    [InlineData(@"\begin{matrix}\& &\text{A&B}\\&x\end{matrix}",
        "\\begin{matrix}\n  \\& & \\text{A\\&B}\\\\\n  & x\n\\end{matrix}")]
    [InlineData(@"\begin{matrix}a\\{}\end{matrix}",
        "\\begin{matrix}\n  a\\\\\n  {}\n\\end{matrix}")]
    [InlineData(@"\begin{aligned}[b]a&<=b\\c&\leq=1\end{aligned}",
        "\\begin{aligned}[b]\n  a &<= b\\\\\n  c &\\leq= 1\n\\end{aligned}")]
    [InlineData(@"\begin{smallmatrix}1&:=b\\2&:=\end{smallmatrix}",
        "\\begin{smallmatrix}\n  1 &:= b\\\\\n  2 &:=\n\\end{smallmatrix}")]
    [InlineData(@"\begin{matrix}a&&b\\c&&\end{matrix}",
        "\\begin{matrix}\n  a & & b\\\\\n  c & &\n\\end{matrix}")]
    [InlineData(@"\begin{matrix}a\\b\ \end{matrix}",
        "\\begin{matrix}\n  a\\\\\n  b\\ {}\n\\end{matrix}")]
    public void CanonicalSpelling(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Theory] // C5
    [InlineData(@"a+\ldots+b", @"a+\ldots+b")]
    [InlineData(@"a_1+\dots+a_n", @"a_{1}+\cdots+a_{n}")]
    [InlineData(@"x_1,\dots,x_n", @"x_{1},\dots,x_{n}")]
    [InlineData(@"a\dots b", @"a\dots b")]
    [InlineData(@"{a\dots}+b", @"a\ldots+b")]
    [InlineData(@"a\dots{}+b", @"a\ldots+b")]
    [InlineData(@"a\ldots\boldsymbol{+}b", @"a\ldots\boldsymbol{+}b")]
    [InlineData(@"a\ldots\boldsymbol{a}b", @"a\dots\boldsymbol{a}b")]
    [InlineData(@"a\ldots\le b", @"a\ldots\leq b")]
    [InlineData(@"a\dots\neq b", @"a\dots\neq b")]
    [InlineData(@"a\ldots\not=b", @"a\dots\neq b")]
    [InlineData(@"\operatorname{a\ldots+b}x", @"\operatorname{a\ldots+b}x")]
    [InlineData(@"\operatorname{a\ldots,b}x", @"\operatorname{a\dots,b}x")]
    [InlineData(@"\mathrm{a\ldots=b}", @"\mathrm{a\ldots=b}")]
    [InlineData(@"\ldots\sum_i b", @"\ldots\sum_{i}b")]
    [InlineData(@"a\ldots\cdotp b", @"a\ldots\centerdot b")]
    [InlineData(@"a\ldots\ldots+b", @"a\dots\ldots+b")]
    [InlineData(@"\mathbf{\ldots}+b", @"\mathbf{\dots}+b")]
    [InlineData(@"{\color{red}\ldots}+b", @"{\color[HTML]{FF0000}\dots}+b")]
    [InlineData(@"\sqrt{\ldots}+b", @"\sqrt{\dots}+b")]
    [InlineData(@"x^{\ldots}+b", @"x^{\dots}+b")]
    [InlineData(@"a\ldots" + "\u2212b", @"a\ldots-b")] // MINUS SIGN
    [InlineData(@"a\ldots→b", @"a\ldots\to b")]
    [InlineData(@"a\ldots×b", @"a\ldots\times b")]
    [InlineData(@"a+\ldots+\cdots+b", @"a+\ldots+\cdots+b")]
    [InlineData(@"\ldots", @"\dots")]
    [InlineData("\\text{a\u2026+b}", "\\text{a\u2026+b}")] // HORIZONTAL ELLIPSIS
    [InlineData(@"\begin{aligned}a\ldots&=b\end{aligned}", "\\begin{align*}\n  a\\dots &= b\n\\end{align*}", MathMode.Display)]
    [InlineData(@"a\ldots+b\tag{1}\label{\dots+}", @"a\ldots+b\tag{1}\label{\dots+}", MathMode.Display)]
    public void DotsFollowTheWrittenTokens(string source, string expected, MathMode mode = MathMode.Inline) =>
        RoundTrip(source, mode, expected);

    [Theory] // C5
    [InlineData(@"a\And b", @"a\And b")]
    [InlineData(@"x^{a\And b}", @"x^{a\And b}")]
    [InlineData(@"\And b", @"\And b")]
    [InlineData(@"a\And", @"a\And")]
    [InlineData(@"a=\And b", @"a=\And b")]
    [InlineData(@"a\And=b", @"a\And=b")]
    [InlineData(@"a+\And b", @"a+\And b")]
    [InlineData(@"a\And+b", @"a\And+b")]
    [InlineData(@"(\And b)", @"(\And b)")]
    [InlineData(@"a,\And b", @"a,\And b")]
    [InlineData(@"a\And\And b", @"a\And\And b")]
    [InlineData(@"\sum\And b", @"\sum\And b")]
    [InlineData(@"\sum x\And y", @"\sum x\And y")]
    [InlineData(@"\sin x\And y", @"\sin x\And y")]
    [InlineData(@"\lim_{x}\And y", @"\lim_{x}\And y")]
    [InlineData(@"1:\And b", @"1:\And b")]
    [InlineData(@"a\dots\And b", @"a\cdots\And b")]
    [InlineData(@"a\ldots\And b", @"a\ldots\And b")]
    [InlineData(@"a\And^2 b", @"a\And^{2}b")]
    [InlineData(@"a\And_1^2 b", @"a\And_{1}^{2}b")]
    [InlineData(@"{\And}", @"\And")]
    [InlineData(@"a{\And}b", @"a{\And}b")]
    [InlineData(@"a\;{\And}z\;b", @"a\;{\And}z\;b")]
    [InlineData(@"a\;\And\;b", @"a\;\And\;b")]
    [InlineData(@"{a\And}b", @"a\;{\And}b")]
    [InlineData(@"a\And)", @"a\And)")]
    [InlineData(@"\mathbf{a\And b}", @"\mathbf{a\;}\mathbf{\And}\mathbf{\;b}")]
    [InlineData(@"\textcolor{red}{a\And b}", @"\color[HTML]{FF0000}a\color[HTML]{FF0000}\And\color[HTML]{FF0000}b")]
    [InlineData(@"a\textcolor{red}{\And}b", @"a{\color[HTML]{FF0000}\And}b")]
    [InlineData(@"\frac{a\And b}{c}", @"\frac{a\And b}{c}")]
    [InlineData(@"\left(a\And b\right)", @"\left(a\And b\right)")]
    [InlineData(@"\stackrel{a}{\And}b", @"\overset{a}{\And}b")]
    [InlineData(@"\hat\And b", @"\hat{\And}b")]
    [InlineData(@"a\And\not=b", @"a\And\neq b")]
    [InlineData(@"a\And\implies b", @"a\And\;\Longrightarrow\;b")]
    [InlineData(@"a\;\;\&\;\;b", @"a\;\;\&\;\;b")]
    [InlineData(@"\begin{aligned}a\And b&=c\end{aligned}", "\\begin{align*}\n  a\\And b &= c\n\\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{aligned}a&\And b\end{aligned}", "\\begin{align*}\n  a & \\And b\n\\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{cases}a\And b&c\\d&e\end{cases}", "\\begin{cases}\n  a\\And b & c\\\\\n  d & e\n\\end{cases}", MathMode.Display)]
    [InlineData(@"a\And b\tag{1}", @"a\And b\tag{1}", MathMode.Display)]
    [InlineData(@"a\dots\DOTSB b", @"a\cdots b")]
    public void RoundTripsAmsmathAndWithDotsHints(string source, string expected, MathMode mode = MathMode.Inline) =>
        RoundTrip(source, mode, expected);

    [Fact] // C6
    public void EditedAndBoxIsRefused()
    {
        var box = new XElement(M + "box", new XElement(M + "e", WordMathRun("\u2004&z\u2004")));
        var math = new XElement(M + "oMath", WordMathRun("a"), box, WordMathRun("b"));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Equal("m:t", error.Construct);
        Assert.Equal("m:t", error.Message);
    }

    [Theory]
    [InlineData(@"\boldsymbol{x := -1}", @"\boldsymbol{x\;}\boldsymbol{:=-}\boldsymbol{1}")]
    [InlineData(@"\mathbf{x \xrightarrow{T} -x}", @"\mathbf{x\;}\mathbf{\xrightarrow{\mathbf{T}}-}\mathbf{x}")]
    public void RelationWithFont(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"X_n \underset{n\to\infty}{\xrightarrow{d}} X", @"X_{n}\underset{n\to\infty}{\xrightarrow{d}}X")]
    [InlineData(@"A \xrightarrow{f}^{x} = B", @"A\xrightarrow{f}^{x}=B")]
    [InlineData(@"A \xrightarrow{f}_{*} \cong B", @"A\xrightarrow{f}_{*}\cong B")]
    [InlineData(@"A \underset{n}{\xrightarrow{d}} = B", @"A\underset{n}{\xrightarrow{d}}=B")]
    [InlineData(@"A \xrightarrow{f}_{y}^{x} = B", @"A\xrightarrow{f}_{y}^{x}=B")]
    [InlineData(@"A \xrightarrow{f}^{x} - B", @"A\xrightarrow{f}^{x}-B")]
    [InlineData(@"A \xleftarrow{f}_{*} \cong B", @"A\xleftarrow{f}_{*}\cong B")]
    [InlineData(@"A \xrightarrow[b]{a}^{x} = B", @"A\xrightarrow[b]{a}^{x}=B")]
    [InlineData(@"A \xrightarrow{f}^{x} B", @"A\xrightarrow{f}^{x}B")]
    [InlineData(@"\overset{h}{\xrightarrow{f}}", @"\overset{h}{\xrightarrow{f}}")]
    [InlineData(@"\underset{c}{\xrightarrow[b]{a}}", @"\underset{c}{\xrightarrow[b]{a}}")]
    [InlineData(@"A \xrightarrow[b]{a} = B", @"A\xrightarrow[b]{a}=B")]
    [InlineData(@"A =^{x} \xrightarrow{f} B", @"A=^{x}\xrightarrow{f}B")]
    [InlineData(@"\textcolor{blue}{\xrightarrow{(}}^{\cong}", @"{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}(}}^{\cong}")]
    [InlineData(@"A \mathbf{\xrightarrow{f}}^{x} = B", @"A\mathbf{\xrightarrow{\mathbf{f}}}^{x}=B")]
    public void ArrowSpelling(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"\mathcal{\sin}", @"\mathcal{\sin}")]
    [InlineData(@"\mathcal{\sin x}", @"\mathcal{\sin\mathcal{x}}")]
    [InlineData(@"\mathcal{\sin} x", @"\mathcal{\sin}x")]
    [InlineData(@"\mathit{\sin}", @"\mathit{\sin}")]
    [InlineData(@"\mathit{\sin x}", @"\mathit{\sin\mathit{x}}")]
    [InlineData(@"\mathsf{\sin x}", @"\mathsf{\sin\mathsf{x}}")]
    [InlineData(@"\mathtt{\sin}", @"\mathtt{\sin}")]
    [InlineData(@"\mathbb{\sin}", @"\mathbb{\sin}")]
    [InlineData(@"\mathfrak{\sin}", @"\mathfrak{\sin}")]
    [InlineData(@"\boldsymbol{\mathcal{\sin}}", @"\boldsymbol{\mathcal{\sin}}")]
    [InlineData(@"\mathcal{\lim_{n} a}", @"\mathcal{\lim_{\mathcal{n}}\mathcal{a}}")]
    [InlineData(@"\mathcal{\operatorname{foo} x}", @"\mathcal{\operatorname{foo}\mathcal{x}}")]
    [InlineData(@"\mathsf{\operatorname*{foo}_x y}", @"\mathsf{\operatorname{foo}_{\mathsf{x}}\mathsf{y}}")]
    [InlineData(@"\mathcal{\sin^2 x}", @"\mathcal{\sin^{\mathcal{2}}\mathcal{x}}")]
    [InlineData(@"\color{red}\mathcal{\sin x}", @"\color[HTML]{FF0000}\mathcal{\sin\color[HTML]{FF0000}\mathcal{x}}")]
    [InlineData(@"\mathcal{\color{red}\sin x}", @"\color[HTML]{FF0000}\mathcal{\sin\color[HTML]{FF0000}\mathcal{x}}")]
    public void FunctionNameFont(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"\mathbf{\det \mathcal{A}}", @"\mathbf{\det\mathcal{A}}")]
    [InlineData(@"\mathbf{\det \mathrm{A}}", @"\mathbf{\det\mathrm{A}}")]
    [InlineData(@"\mathbf{\sin \mathit{x}}", @"\mathbf{\sin\mathit{x}}")]
    [InlineData(@"\mathbf{\sin\mathnormal{x}}", @"\mathbf{\sin\mathit{x}}")]
    [InlineData(@"\mathcal{\sin \mathnormal{x}}", @"\mathcal{\sin\mathit{x}}")]
    [InlineData(@"\mathbf{\sin\mathcal{A}}", @"\mathbf{\sin\mathcal{A}}")]
    [InlineData(@"\boldsymbol{\mathit{\sin x}}", @"\boldsymbol{\mathit{\sin\boldsymbol{x}}}")]
    [InlineData(@"\boldsymbol{\mathit{\operatorname*{bar}}}\,", @"\boldsymbol{\mathit{\operatorname{bar}}}\,")]
    [InlineData(@"\mathbf{\sin} x", @"\boldsymbol{\sin}x")]
    [InlineData(@"\mathbf{\sin x}", @"\boldsymbol{\sin\mathbf{x}}")]
    [InlineData(@"\boldsymbol{\sin x}", @"\boldsymbol{\sin\boldsymbol{x}}")]
    [InlineData(@"\mathbf{\det A}", @"\boldsymbol{\det\mathbf{A}}")]
    [InlineData(@"\boldsymbol{\sin\mathcal{A}}", @"\boldsymbol{\sin\boldsymbol{\mathcal{A}}}")]
    [InlineData(@"\mathbf{\lim_{n} a}", @"\boldsymbol{\lim_{\mathbf{n}}\mathbf{a}}")]
    [InlineData(@"\boldsymbol{\sin \mathit{x}}", @"\boldsymbol{\sin\boldsymbol{x}}")]
    public void BoldFunctionName(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"\mathcal{\liminf}", @"\mathcal{\liminf}")]
    [InlineData(@"\mathcal{\liminf_n a}", @"\mathcal{\liminf_{\mathcal{n}}\mathcal{a}}")]
    [InlineData(@"\mathbb{\limsup x}", @"\mathbb{\limsup\mathbb{x}}")]
    [InlineData(@"\mathcal{\operatorname{a-b}}", @"\mathcal{\operatorname{a-b}}")]
    [InlineData(@"\mathcal{\operatorname{a-b} x}", @"\mathcal{\operatorname{a-b}\mathcal{x}}")]
    [InlineData(@"\mathfrak{\projlim}", @"\mathfrak{\projlim}")]
    [InlineData(@"\mathtt{\operatorname{f(x)}}", @"\mathtt{\operatorname{f(x)}}")]
    [InlineData(@"\mathcal{\operatorname{a b}}", @"\mathcal{\operatorname{ab}}")]
    [InlineData(@"\mathcal{\lim_{n+1} a}", @"\mathcal{\lim_{\mathcal{n}+\mathcal{1}}\mathcal{a}}")]
    public void MathAlphabetFunctionName(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"\mathit{\sin \mathrm{\liminf}}", @"\mathit{\sin\mathrm{\liminf}}")]
    [InlineData(@"\mathit{\sin \mathbb{=^{x}}}", @"\mathit{\sin{=^{\mathbb{x}}}}")]
    [InlineData(@"\mathnormal{\operatorname{foo}\mathfrak{\,:}}", @"\mathit{\operatorname{foo}{\,:}}")]
    [InlineData(@"\mathit{\sin \mathrm{\liminf} x}", @"\mathit{\sin\mathrm{\liminf}\mathit{x}}")]
    [InlineData(@"\mathbf{\sin \mathbb{+} x}", @"\mathbf{\sin\mathit{+}\mathbf{x}}")]
    [InlineData(@"\mathit{\sin x\mathbb{(}y\mathbb{)}}", @"\mathit{\sin\mathit{x}(\mathit{y})}")]
    [InlineData(@"\mathit{\sin x\mathbb{:=}y}", @"\mathit{\sin\mathit{x}{:=}\mathit{y}}")]
    [InlineData(@"\mathit{\sin x\mathbb{\xrightarrow{a}}y}", @"\mathit{\sin\mathit{x}{\xrightarrow{\mathbb{a}}}\mathit{y}}")]
    [InlineData(@"\mathit{\sin \mathfrak{:}}", @"\mathit{\sin{:}}")]
    public void FunctionFontScope(string source, string expected) =>
        RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"\mathbf{A\xrightarrow{f}^{x}=B}", @"\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathbf{x}}=}\mathbf{\;B}")]
    [InlineData(@"\textcolor{blue}{:}\xleftarrow{x}", @"{\color[HTML]{0000FF}:}\xleftarrow{x}")]
    [InlineData(@"\textcolor{blue}{\le \xleftarrow{x}}:\cong",
        @"{\color[HTML]{0000FF}\leq\xleftarrow{\color[HTML]{0000FF}x}}:\cong")]
    [InlineData(@"{\color{blue}:}\xleftarrow{x}", @"{\color[HTML]{0000FF}:}\xleftarrow{x}")]
    [InlineData(@"{\color{blue}\le \xleftarrow{x}}:\cong", @"{\color[HTML]{0000FF}\leq\xleftarrow{\color[HTML]{0000FF}x}}:\cong")]
    [InlineData(@"\textcolor{blue}{\xrightarrow{x}}\mathfrak{:}",
        @"{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}\mathbb{:}")]
    [InlineData(@"a\textcolor{blue}{:}\mathfrak{=}\textcolor{red}{\xrightarrow{x}}\mathfrak{:}b",
        @"a{\color[HTML]{0000FF}:}={\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}x}}\mathbb{:}b")]
    [InlineData(@"\textcolor{blue}{:=}\textcolor{red}{\xrightarrow{a}}b",
        @"{\color[HTML]{0000FF}:=\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}a}}b")]
    [InlineData(@"\textcolor{red}{A\xrightarrow{f}^{x}}=B",
        @"{\color[HTML]{FF0000}A\;}{\color[HTML]{FF0000}\xrightarrow{\color[HTML]{FF0000}f}^{\color[HTML]{FF0000}x}}=B")]
    [InlineData(@"\mathbf{A\xrightarrow{f}^{\mathcal{x}}=B}",
        @"\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\mathcal{x}}=}\mathbf{\;B}")]
    [InlineData(@"\mathbf{A\xrightarrow{f}^{\text{t}}=B}",
        @"\mathbf{A\;}\mathbf{\xrightarrow{\mathbf{f}}^{\text{t}}=}\mathbf{\;B}")]
    [InlineData(@"A\xrightarrow{f}^{\mathcal{x}}=B", @"A\xrightarrow{f}^{\mathcal{x}}=B")]
    [InlineData(@"a\textcolor{blue}{\xrightarrow{x}}:=b", @"a{\color[HTML]{0000FF}\xrightarrow{\color[HTML]{0000FF}x}}:=b")]
    [InlineData(@"1:\textcolor{blue}{=}b", @"1:{\color[HTML]{0000FF}=}b")]
    [InlineData(@"a\,=\color{red}:\!b", @"a\,=\color[HTML]{FF0000}:\color[HTML]{FF0000}b")]
    [InlineData(@"=\xleftarrow{x}^{\textcolor{blue}{+}\cong}", @"=\xleftarrow{x}^{{\color[HTML]{0000FF}+}\cong}")]
    [InlineData(@"\mathsf{\xleftarrow{x}}^{\liminf }=a", @"\mathsf{\xleftarrow{\mathsf{x}}}^{\liminf}=a")]
    public void ScriptedAndColoredRelations(string source, string expected) =>
        RoundTrip(source, MathMode.Inline, expected);

    [Theory]
    [InlineData(@"\mathbf{\begin{aligned}x&=y\end{aligned}}", MathMode.Inline,
        @"\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}")]
    [InlineData(@"\textcolor{red}{\begin{aligned}x&=y\end{aligned}}", MathMode.Inline,
        @"\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}x & \color[HTML]{FF0000}=y\end{aligned}")]
    [InlineData(@"\mathbf{\begin{aligned}x&=y\\z&=w\end{aligned}}", MathMode.Display,
        "\\mathbf{\\begin{aligned}\n  \\mathbf{x} & \\mathbf{=y}\\\\\n  \\mathbf{z} & \\mathbf{=w}\n\\end{aligned}}")]
    [InlineData(@"\textcolor{red}{\begin{gathered}x\\y\end{gathered}}", MathMode.Display,
        "\\begin{gather*}\n  \\color[HTML]{FF0000}x\\\\\n  \\color[HTML]{FF0000}y\n\\end{gather*}")]
    [InlineData(@"\mathbf{\begin{split}x&=y\end{split}}", MathMode.Inline,
        @"\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}")]
    [InlineData(@"\mathbf{\begin{aligned}x&=\mathbb{=}y\end{aligned}}", MathMode.Inline,
        @"\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=}\mathit{=}\mathbf{y}\end{aligned}}")]
    [InlineData(@"\color{red}\begin{aligned}a&=b\end{aligned}", MathMode.Display,
        "\\color[HTML]{FF0000}\\begin{align*}\n  \\color[HTML]{FF0000}a & \\color[HTML]{FF0000}=b\n\\end{align*}")]
    [InlineData(@"\color{red}\begin{align*}a&=b\end{align*}", MathMode.Display,
        "\\color[HTML]{FF0000}\\begin{align*}\n  \\color[HTML]{FF0000}a & \\color[HTML]{FF0000}=b\n\\end{align*}")]
    [InlineData(@"\color{red}\begin{align}a&=b\\c&=d\end{align}", MathMode.Display,
        "\\color[HTML]{FF0000}\\begin{align}\n  \\color[HTML]{FF0000}a & \\color[HTML]{FF0000}=b\\\\\n  \\color[HTML]{FF0000}c & \\color[HTML]{FF0000}=d\n\\end{align}")]
    [InlineData(@"x\color{red}\begin{aligned}a&=b\end{aligned}", MathMode.Display,
        @"x\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}a & \color[HTML]{FF0000}=b\end{aligned}")]
    [InlineData(@"\mathbf{\begin{aligned}x&=y\end{aligned}}\textcolor{red}{\begin{aligned}x&=y\end{aligned}}", MathMode.Inline,
        @"\mathbf{\begin{aligned}\mathbf{x} & \mathbf{=y}\end{aligned}}\color[HTML]{FF0000}\begin{aligned}\color[HTML]{FF0000}x & \color[HTML]{FF0000}=y\end{aligned}")]
    public void FormattedEquationArrays(string source, MathMode mode, string expected) =>
        RoundTrip(source, mode, expected);

    private const string TaggedAlignment = "\\begin{align*}\n  a &= b\\tag{1}\n\\end{align*}";

    [Theory]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}", TaggedAlignment)]
    [InlineData(@"\begin{aligned}a&=b\\c&=d\tag{2}\end{aligned}", "\\begin{align*}\n  a &= b\\\\\n  c &= d\\tag{2}\n\\end{align*}")]
    [InlineData(@"\begin{gathered}a\\b\tag*{A}\end{gathered}", "\\begin{gather*}\n  a\\\\\n  b\\tag*{A}\n\\end{gather*}")]
    [InlineData(@"\begin{split}a&=b\tag{1}\end{split}", TaggedAlignment)]
    [InlineData(@"{\begin{aligned}a&=b\tag{1}\end{aligned}}", TaggedAlignment)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}\label{q}", TaggedAlignment)]
    [InlineData(@"\color{red}\begin{aligned}a&=b\tag{1}\end{aligned}",
        "\\color[HTML]{FF0000}\\begin{align*}\n  \\color[HTML]{FF0000}a & \\color[HTML]{FF0000}=b\\tag{1}\n\\end{align*}")]
    [InlineData(@"\textcolor{red}{\begin{aligned}a&=b\tag{1}\end{aligned}}",
        "\\color[HTML]{FF0000}\\begin{align*}\n  \\color[HTML]{FF0000}a & \\color[HTML]{FF0000}=b\\tag{1}\n\\end{align*}")]
    [InlineData(@"\mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}}",
        @"\mathbf{\begin{aligned}\mathbf{a} & \mathbf{=b}\tag{1}\end{aligned}}")]
    [InlineData(@"x\begin{aligned}a&=b\end{aligned}\tag{1}", @"x\begin{aligned}a &= b\end{aligned}\tag{1}")]
    [InlineData(@"\begin{aligned}a&=b\notag\end{aligned}x", @"\begin{aligned}a &= b\end{aligned}x")]
    [InlineData(@"\displaystyle\begin{aligned}a&=b\tag{1}\end{aligned}", TaggedAlignment)]
    [InlineData(@"\textstyle\begin{aligned}a&=b\tag{1}\end{aligned}", TaggedAlignment)]
    [InlineData(@"{}\begin{aligned}a&=b\tag{1}\end{aligned}", TaggedAlignment)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}{}", TaggedAlignment)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}\notag", TaggedAlignment)]
    [InlineData(@"\begin{aligned}a&=b\tag{1}\end{aligned}\nonumber", TaggedAlignment)]
    [InlineData(@"\label{q}\begin{aligned}a&=b\tag{1}\end{aligned}", TaggedAlignment)]
    [InlineData(@"\color{red}{\begin{gathered}a\\b\tag*{A}\end{gathered}}",
        "\\begin{gather*}\n  \\color[HTML]{FF0000}a\\\\\n  \\color[HTML]{FF0000}b\\tag*{A}\n\\end{gather*}")]
    public void WholeEquationTags(string source, string expected) =>
        RoundTrip(source, MathMode.Display, expected);

    [Theory]
    [InlineData(@"\begin{smallmatrix}a\begin{smallmatrix}b\end{smallmatrix}\end{smallmatrix}",
        @"\begin{smallmatrix}a\begin{smallmatrix}b\end{smallmatrix}\end{smallmatrix}")]
    [InlineData(@"\scriptstyle a\begin{smallmatrix}b\end{smallmatrix}", @"\scriptstyle a\begin{smallmatrix}b\end{smallmatrix}")]
    [InlineData(@"\begin{smallmatrix}a\begin{smallmatrix}b&c\\d\end{smallmatrix}\end{smallmatrix}",
        "\\begin{smallmatrix}a\\begin{smallmatrix}\n  b & c\\\\\n  d &\n\\end{smallmatrix}\\end{smallmatrix}")]
    [InlineData(@"\scriptstyle\begin{smallmatrix}b\end{smallmatrix}", @"\begin{smallmatrix}b\end{smallmatrix}")]
    [InlineData(@"\textstyle\begin{smallmatrix}b\end{smallmatrix}", @"\begin{smallmatrix}b\end{smallmatrix}")]
    [InlineData(@"x^{\begin{smallmatrix}a\end{smallmatrix}}", @"x^{\begin{matrix}a\end{matrix}}")]
    [InlineData(@"x^{a\begin{smallmatrix}b\end{smallmatrix}}", @"x^{a\begin{matrix}b\end{matrix}}")]
    [InlineData(@"\tfrac{\begin{smallmatrix}b\end{smallmatrix}}{2}", @"\frac{\begin{matrix}b\end{matrix}}{2}")]
    [InlineData(@"\begin{smallmatrix}\textstyle \,\int\end{smallmatrix}", @"\begin{smallmatrix}\textstyle\,\int\end{smallmatrix}")]
    public void SmallMatrixSize(string source, string expected) =>
        RoundTrip(source, MathMode.Inline, expected);

    private static XElement WordMathRun(string text, XElement? property = null) =>
        new(M + "r", property is null ? null : new XElement(M + "rPr", property), new XElement(M + "t", text));

    private static XElement BoldStyle() => new(M + "sty", new XAttribute(M + "val", "b"));

    [Fact]
    public void WordDropsItalicStyleFromFunctionNamesAndOperands()
    {
        static XElement Function(XElement name, params XElement[] operand) =>
            new(M + "func", new XElement(M + "fName", name), new XElement(M + "e", operand));
        static XElement Box(string sign) => new(M + "box", new XElement(M + "e", WordMathRun(sign)));
        static string Write(XElement item) => OmmlLatexWriter.Write(new XElement(M + "oMath", item), MathMode.Inline);

        Assert.Equal(@"\mathit{\sin x}", Write(Function(WordMathRun("sin"), WordMathRun("x"))));
        Assert.Equal(@"\mathbf{\sin\mathit{x}}", Write(Function(WordMathRun("sin", BoldStyle()), WordMathRun("x"))));
        var monospace = new XElement(M + "scr", new XAttribute(M + "val", "monospace"));
        Assert.Equal(@"\mathtt{\liminf\mathit{\alpha}}", Write(Function(WordMathRun("lim\u2009inf", monospace), WordMathRun("α"))));
        var upright = new XElement(M + "sty", new XAttribute(M + "val", "p"));
        Assert.Equal(@"\mathit{\sin\mathrm{\liminf}}", Write(Function(WordMathRun("sin"), Function(WordMathRun("lim\u2009inf", upright)))));
        var limit = new XElement(M + "sSub", new XElement(M + "e", WordMathRun("lim")), new XElement(M + "sub", WordMathRun("x")));
        Assert.Equal(@"\mathit{\lim_{x}}", Write(Function(limit)));
        Assert.Equal(@"\mathit{\operatorname{foo}}", Write(Function(WordMathRun("foo"))));
        Assert.Equal(@"\mathit{\sin x{:=}y}", Write(Function(WordMathRun("sin"), WordMathRun("x"), Box(":"), Box("="), WordMathRun("y"))));
    }

    [Fact]
    public void ItalicDigitKeepsItsCommandOnlyBeforeWordDropsTheStyle()
    {
        RoundTrip(@"\mathit{1}", MathMode.Inline, @"\mathit{1}");
        var math = new XElement(M + "oMath", WordMathRun("1"));
        Assert.Equal("1", OmmlLatexWriter.Write(math, MathMode.Inline));
    }

    [Fact]
    public void WordMergesBoldAlignmentAndNumberSeparatorsIntoRowText()
    {
        var math = new XElement(M + "oMath", new XElement(M + "eqArr",
            new XElement(M + "eqArrPr", new XElement(M + "maxDist", new XAttribute(M + "val", "1"))),
            new XElement(M + "e", WordMathRun("a&=b#(", BoldStyle()), WordMathRun("1", new XElement(M + "nor")),
                WordMathRun(")", BoldStyle()))));
        Assert.Equal(@"\mathbf{\begin{aligned}\mathbf{a} & \mathbf{=b}\tag{1}\end{aligned}}",
            OmmlLatexWriter.Write(math, MathMode.Display));
    }

    [Fact]
    public void AlignmentMarkersWithDifferentFontsAreRefused()
    {
        var math = Convert(@"\mathbf{\begin{aligned}x&=y\\z&=w\end{aligned}}", MathMode.Display);
        var secondRow = math.Elements(M + "eqArr").Elements(M + "e").ElementAt(1);
        var marker = Assert.Single(secondRow.Elements(M + "r"), run => run.Value == "&");
        marker.Element(M + "rPr")!.Remove();
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));
        Assert.Equal("m:r", error.Construct);
    }

    [Fact]
    public void AutomaticallyNumberedArrayWithBoldMarkersIsRefused()
    {
        var math = Convert(@"\begin{align}a&=b\\c&=d\end{align}", MathMode.Display);
        foreach (var row in math.Elements(M + "eqArr").Elements(M + "e"))
        {
            var marker = Assert.Single(row.Elements(M + "r"), run => run.Value == "&");
            marker.AddFirst(new XElement(M + "rPr", BoldStyle()));
        }
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));
        Assert.Equal("m:eqArr", error.Construct);
    }

    [Theory]
    [InlineData(@"\textbf{ab}", @"\textbf{ab}")]
    [InlineData(@"\textit{ab}", @"\textit{ab}")]
    [InlineData(@"\color{red}\textbf{a}", @"\color[HTML]{FF0000}\textbf{a}")]
    [InlineData(@"\text{a}\textbf{b}", @"\text{a}\textbf{b}")]
    [InlineData(@"\textbf{a}\textbf{b}", @"\textbf{ab}")]
    [InlineData(@"\textit{a\&b}", @"\textit{a\&b}")]
    [InlineData(@"\mathbf{\text{ab}\textit{cd}}", @"\text{ab}\textit{cd}")]
    public void FormattedText(string source, string expected) => RoundTrip(source, MathMode.Inline, expected);

    [Fact]
    public void ScriptedArrowAtCellStart() =>
        RoundTrip(@"\begin{array}{lc}a&\xrightarrow{x}^{y} b\end{array}", MathMode.Display);

    [Fact]
    public void BoldTextInTag() => RoundTrip(@"x\tag{$\textbf{b}$}", MathMode.Display, @"x\tag{$\textbf{b}$}");

    [Fact]
    public void BoldHashInAlignmentRow() =>
        RoundTrip(@"\begin{aligned}\textbf{\#}&=c\\d&=e\end{aligned}", MathMode.Display, contains: @"\textbf{\#}");

    [Theory]
    [InlineData(MathMode.Inline, @"\renewcommand{\vec}[1]{\mathbf{#1}}", @"\vec{a}+b", "m:acc", @"\vec{a}+b")]
    [InlineData(MathMode.Display, @"\renewcommand{\vec}[1]{\mathbf{#1}}", @"\vec{a}+b", "m:acc", @"\vec{a}+b")]
    [InlineData(MathMode.Inline, @"\renewcommand{\alpha}{\nosuchcommand}", @"a+\alpha", @"\nosuchcommand", @"a+\alpha")]
    [InlineData(MathMode.Inline, @"\renewcommand{\frac}[3]{#1#2#3}", @"\frac{a}{b}", @"\frac", @"\frac{a}{b}")]
    [InlineData(MathMode.Inline, @"\renewcommand{\leq}{<}", @"a\le b", "m:t", @"a\leq b")]
    [InlineData(MathMode.Display, @"\renewcommand{\sum}{\prod}", @"\sum_{i}x_{i}", "m:chr", @"\sum_{i}x_{i}")]
    public void RedefinitionPreventsRoundTrip(MathMode mode, string definitions, string source, string construct, string original)
    {
        var math = Convert(source, mode);
        var macros = LatexMacros.Parse(definitions);
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, mode, macros));
        Assert.Equal(construct, error.Construct);
        Assert.Equal(original, OmmlLatexWriter.Write(math, mode, LatexMacros.Empty));
        Assert.Equal(original, OmmlLatexWriter.Write(math, mode));
    }

    [Theory]
    [InlineData(@"\renewcommand{\vec}[1]{\mathbf{#1}}", "a+b")]
    [InlineData(@"\newcommand{\R}{\mathbb{R}}", @"x\in\mathbb{R}")]
    public void UnusedMacrosKeepSpelling(string definitions, string source)
    {
        var math = Convert(source, MathMode.Inline);
        Assert.Equal(source, OmmlLatexWriter.Write(math, MathMode.Inline, LatexMacros.Parse(definitions)));
    }

    [Fact]
    public void NullMacrosAreRejected()
    {
        var math = Convert("x", MathMode.Inline);
        Assert.Throws<ArgumentNullException>(() => OmmlLatexWriter.Write(math, MathMode.Inline, null!));
    }

    [Fact]
    public void DisplayModePreservesInlineLimitPlacement()
    {
        var math = Convert(@"\lim_{n\to\infty}a_n", MathMode.Inline);
        Assert.Equal(@"\lim\nolimits_{n\to\infty}a_{n}", OmmlLatexWriter.Write(math, MathMode.Display, LatexMacros.Empty));
    }

    [Theory]
    [InlineData("a:=b")]
    [InlineData("f:=x")]
    [InlineData("x:y")]
    [InlineData("a=:b")]
    [InlineData("a+:=b")]
    [InlineData(@"\{x:x>0\}")]
    [InlineData(@"a\xrightarrow{f}b")]
    [InlineData(@"a\xleftarrow{f}b")]
    [InlineData("x:=-1")]
    [InlineData(@"a\;:=\;b")]
    [InlineData(@"a\,:=\,b")]
    [InlineData(@"\;:=b")]
    [InlineData(@"a:=\;")]
    public void CorrectedRelationSpelling(string source) => RoundTrip(source, MathMode.Inline, source);

    [Fact]
    public void ColoredRelationRegeneratesColoredSpaces()
    {
        var math = Convert(@"\color{red}a:=b", MathMode.Inline);
        var latex = OmmlLatexWriter.Write(math, MathMode.Inline);
        Assert.DoesNotContain(@"\;", latex);
        Assert.DoesNotContain("{:=}", latex);
        Assert.True(XNode.DeepEquals(Normalize(math), Normalize(Convert(latex, MathMode.Inline))), latex);
    }

    [Theory]
    [InlineData("")]
    [InlineData("+c:d")]
    public void MissingRelationSpaceOnlyAffectsThatRelation(string suffix)
    {
        var source = "a:=b" + suffix;
        var math = Convert(source, MathMode.Inline);
        var space = math.Element(M + "box")!.ElementsAfterSelf(M + "r").First();
        Assert.Equal("\u2004", space.Element(M + "t")!.Value);
        space.Remove();

        var latex = OmmlLatexWriter.Write(math, MathMode.Inline);
        Assert.NotEqual(source, latex);
        Assert.EndsWith(suffix, latex);
        Assert.True(XNode.DeepEquals(Normalize(math), Normalize(Convert(latex, MathMode.Inline))), latex);
    }

    [Theory] // C6
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", @"\sum_{\substack{i<n\\j>0}}a")]
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", @"\sum_{\substack{i<n\\j>0}}a", MathMode.Display)]
    [InlineData(@"\sum_{\begin{subarray}{c}i<n\\j>0\end{subarray}}a", @"\sum_{\substack{i<n\\j>0}}a")]
    [InlineData(@"\sum_{\begin{subarray}{l}i<n\\j>0\end{subarray}}a", @"\sum_{\begin{subarray}{l}" + "\n" + @"  i<n\\" + "\n" + @"  j>0" + "\n" + @"\end{subarray}}a", MathMode.Display)]
    [InlineData(@"x\substack{a\\b}", @"x\begin{smallmatrix}" + "\n" + @"  a\\" + "\n" + @"  b" + "\n" + @"\end{smallmatrix}")]
    [InlineData(@"x_{\substack{a}}", @"x_{\begin{matrix}a\end{matrix}}")]
    [InlineData(@"x_{\substack{a\\b\\\\}}", @"x_{\substack{a\\b\\{}}}")]
    [InlineData(@"x_{\begin{subarray}{l}ab\\c\end{subarray}}", @"x_{\begin{subarray}{l}" + "\n" + @"  ab\\" + "\n" + @"  c" + "\n" + @"\end{subarray}}")]
    [InlineData(@"x\begin{subarray}{l}ab\\c\end{subarray}", @"x\begin{subarray}{l}" + "\n" + @"  ab\\" + "\n" + @"  c" + "\n" + @"\end{subarray}")]
    [InlineData(@"x_{\begin{subarray}{l}a\end{subarray}}", @"x_{\begin{array}{@{}l@{}}a\end{array}}")]
    [InlineData(@"x\begin{subarray}{l}a\end{subarray}", @"x\begin{subarray}{l}a\end{subarray}")]
    [InlineData(@"x_{\begin{array}{@{}l@{}}a\\b\end{array}}", @"x_{\begin{subarray}{l}" + "\n" + @"  a\\" + "\n" + @"  b" + "\n" + @"\end{subarray}}")]
    [InlineData(@"x_{\begin{matrix}a\\b\end{matrix}}", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{y_{\begin{matrix}a\\b\end{matrix}}}", @"x_{y_{\begin{matrix}" + "\n" + @"  a\\" + "\n" + @"  b" + "\n" + @"\end{matrix}}}")]
    [InlineData(@"x_{\begin{array}{c}a\\b\end{array}}", @"x_{\enspace\substack{a\\b}\enspace}")]
    [InlineData(@"x_{\begin{array}[t]{c}a\\b\end{array}}", @"x_{\enspace\begin{array}[t]{@{}c@{}}" + "\n" + @"  a\\" + "\n" + @"  b" + "\n" + @"\end{array}\enspace}")]
    [InlineData(@"x_{\begin{matrix}a&b\\c&d\end{matrix}}", @"x_{\begin{matrix}" + "\n" + @"  a & b\\" + "\n" + @"  c & d" + "\n" + @"\end{matrix}}")]
    [InlineData(@"x_{\substack{a\\*}}", @"x_{\begin{matrix}a\end{matrix}}")]
    [InlineData(@"x_{\substack{a\\{}}}", @"x_{\substack{a\\{}}}")]
    [InlineData(@"x_{\substack{\textstyle a\\b}}", @"x_{\substack{\textstyle a\\b}}")]
    [InlineData(@"x_{\substack{a\\\begin{matrix}b\\c\end{matrix}}}", @"x_{\substack{a\\\substack{b\\c}}}")]
    [InlineData(@"x_{\begin{subarray}{l}a\\\begin{subarray}{l}b\\c\end{subarray}\end{subarray}}",
        @"x_{\begin{subarray}{l}" + "\n" + @"  a\\" + "\n" + @"  \begin{subarray}{l}" + "\n" + @"    b\\" + "\n" + @"    c" + "\n" + @"  \end{subarray}" + "\n" + @"\end{subarray}}")]
    [InlineData(@"\begin{array}{l}\begin{subarray}{l}a\\b\end{subarray}\end{array}",
        @"\enspace\begin{array}{@{}l@{}}\begin{subarray}{l}" + "\n" + @"  a\\" + "\n" + @"  b" + "\n" + @"\end{subarray}\end{array}\enspace")]
    [InlineData(@"x_{\begin{subarray}{l}a\\\begin{matrix}b&c\\d&e\end{matrix}\end{subarray}}",
        @"x_{\begin{subarray}{l}" + "\n" + @"  a\\" + "\n" + @"  \begin{smallmatrix}" + "\n" + @"    b & c\\" + "\n" + @"    d & e" + "\n" + @"  \end{smallmatrix}" + "\n" + @"\end{subarray}}")]
    [InlineData(@"x_{\begin{subarray}{l}a\\\substack{b\\c}\end{subarray}}",
        @"x_{\begin{subarray}{l}" + "\n" + @"  a\\" + "\n" + @"  \substack{b\\c}" + "\n" + @"\end{subarray}}")]
    [InlineData(@"x_{\substack{a\\\begin{subarray}{l}b\\c\end{subarray}}}",
        @"x_{\substack{a\\\begin{subarray}{l}" + "\n" + @"  b\\" + "\n" + @"  c" + "\n" + @"\end{subarray}}}")]
    [InlineData(@"\begin{smallmatrix}a&\begin{smallmatrix}b\\c\end{smallmatrix}\end{smallmatrix}",
        @"\begin{smallmatrix}a & \substack{b\\c}\end{smallmatrix}")]
    [InlineData(@"\begin{matrix}a&\begin{matrix}b\\c\end{matrix}\end{matrix}",
        @"\begin{matrix}a & \begin{matrix}" + "\n" + @"  b\\" + "\n" + @"  c" + "\n" + @"\end{matrix}\end{matrix}")]
    [InlineData(@"\scriptstyle z\substack{a\\b}", @"\scriptstyle z\substack{a\\b}")]
    [InlineData(@"x_{\substack{a\\{}[b]}}", @"x_{\substack{a\\{}[b]}}")]
    [InlineData(@"x_{\substack{a\\{}*b}}", @"x_{\substack{a\\{}*b}}")]
    [InlineData(@"\begin{subarray}{l}ab\\c\end{subarray}", @"\begin{subarray}{l}" + "\n" + @"  ab\\" + "\n" + @"  c" + "\n" + @"\end{subarray}")]
    [InlineData(@"x_{\begin{pmatrix}a\\b\end{pmatrix}}", @"x_{\begin{pmatrix}" + "\n" + @"  a\\" + "\n" + @"  b" + "\n" + @"\end{pmatrix}}")]
    [InlineData(@"a\mspace{3mu}b\mspace{18mu}c", @"a\,b\quad c")]
    public void StackReadBack(string source, string expected, MathMode mode = MathMode.Inline) =>
        RoundTrip(source, mode, expected);

    public static TheoryData<string> Commands()
    {
        var data = new TheoryData<string>();
        // Enumerate the vocabulary only. Expectations come from the public converter.
        foreach (var name in LatexSymbols.Characters.Keys.Concat(LatexSymbols.Nary.Keys)
            .Concat(LatexSymbols.Functions).Concat(LatexSymbols.LimitFunctions))
            data.Add(@"\" + name);
        foreach (var name in LatexSymbols.Accents.Keys.Concat(LatexSymbols.NamedAutoBraces.Keys))
            data.Add(@"\" + name + "{a}");
        foreach (var name in LatexSymbols.SizedDelimiterCommands) data.Add(@"\" + name + "(");
        foreach (var size in LatexSymbols.AutoBraceSizes) data.Add(@"\ab\" + size + "(a)");
        foreach (var pair in LatexSymbols.AutoBracePairs) data.Add(@"\ab" + pair.Key + " a" + pair.Value);
        foreach (var name in LatexSymbols.Environments.Except(LatexSymbols.DisplayEnvironments))
            data.Add(@"\begin{" + name + "}" + (name is "array" or "subarray" ? "{c}" : name == "alignedat" ? "{1}" : "") + @"a\end{" + name + "}");
        return data;
    }

    [Theory]
    [MemberData(nameof(Commands))]
    public void EveryCommand(string source) => RoundTrip(source, MathMode.Inline);

    // Reading and replacing an existing equation in WORD-BEHAVIOR.md, including
    // the single inline equation Word promotes to display.
    [Theory]
    [InlineData("a+b")]
    [InlineData(@"\alpha+\beta")]
    [InlineData(@"\color{red}{x}+y")]
    [InlineData(@"\int_0^1 f(x)\,dx")]
    [InlineData(@"\overbrace{a+b}^{n}")]
    [InlineData(@"\lim_{x\to 0} f")]
    [InlineData(@"\sum_{i=1}^{n} i")]
    [InlineData(@"\frac{a}{b}")]
    [InlineData("x_{i}^{2}")]
    [InlineData(@"\sin x")]
    [InlineData(@"\operatorname{tr} A")]
    [InlineData(@"\sqrt[3]{x}")]
    [InlineData(@"\left(a+b\right)")]
    [InlineData(@"\begin{pmatrix}a&b\\c&d\end{pmatrix}")]
    [InlineData(@"\hat{x}")]
    [InlineData(@"\mathbf{x}")]
    [InlineData(@"\mathrm{d}")]
    [InlineData(@"\int x")]
    public void WordProbe(string source) => BothModes(source);

    // Reproduce the changes WordOpenXML makes to the converter's math runs and properties.
    private static XElement WordForm(XElement equation)
    {
        var math = new XElement(equation);
        foreach (var text in math.Descendants(M + "r").Elements(M + "t"))
        {
            if (text.Parent!.Element(M + "rPr")?.Element(M + "nor") is not null) continue;
            var scope = text.Ancestors().FirstOrDefault(a => a.Name.Namespace == M
                && a.Name.LocalName is "fName" or "sub" or "sup" or "lim");
            if (scope?.Name == M + "fName") continue;
            text.Value = text.Value
                .Replace('\u2212', '-') // MINUS SIGN
                .Replace('\u2217', '*') // ASTERISK OPERATOR
                .Replace('\u2032', '\''); // PRIME
        }
        foreach (var (parent, property, value) in new[]
        {
            ("barPr", "pos", "bot"), ("groupChrPr", "pos", "bot"), ("groupChrPr", "vertJc", "top"),
            ("groupChrPr", "chr", "\u23DF"), // BOTTOM CURLY BRACKET
            ("dPr", "begChr", "("), ("dPr", "sepChr", "|"), ("dPr", "endChr", ")"),
        })
            math.Descendants(M + parent).Elements(M + property).Where(p => (string?)p.Attribute(M + "val") == value).Remove();
        math.Descendants().Where(p => (p.Name == M + "groupChrPr" || p.Name == M + "dPr") && !p.HasElements).Remove();
        return math;
    }

    [Theory]
    [InlineData(MathMode.Inline, "a-b")]
    [InlineData(MathMode.Inline, "-1")]
    [InlineData(MathMode.Inline, "x^{-1}")]
    [InlineData(MathMode.Inline, "f'")]
    [InlineData(MathMode.Inline, "f'''")]
    [InlineData(MathMode.Inline, @"f^{\prime}", "f^{'}")]
    [InlineData(MathMode.Inline, @"\mathrm{a-b}")]
    [InlineData(MathMode.Inline, "x^{-1}+a*b+f'")]
    [InlineData(MathMode.Display, "a-b")]
    [InlineData(MathMode.Display, "x^{-1}+a*b+f'")]
    [InlineData(MathMode.Display, @"\sum_{i}(-1)^i a_i", @"\sum_{i}(-1)^{i}a_{i}")]
    [InlineData(MathMode.Inline, "a*b")]
    [InlineData(MathMode.Inline, @"a\ast b", "a*b")]
    [InlineData(MathMode.Inline, @"a\xrightarrow{f}b")]
    [InlineData(MathMode.Inline, @"a\xleftarrow{f}b")]
    [InlineData(MathMode.Inline, @"\underline{x}")]
    [InlineData(MathMode.Inline, @"\overline{x}")]
    [InlineData(MathMode.Inline, @"\overrightarrow{ab}")]
    [InlineData(MathMode.Inline, @"\underrightarrow{ab}")]
    [InlineData(MathMode.Inline, @"\overbrace{a+b}^{n}")]
    [InlineData(MathMode.Inline, @"\underbrace{a+b}_{n}")]
    [InlineData(MathMode.Display, @"\underline{\underline{x}_2}_2", @"\underline{\underline{x}_{2}}_{2}")]
    [InlineData(MathMode.Inline, @"\text{e-mail}")]
    [InlineData(MathMode.Inline, @"\text{a*b}")]
    [InlineData(MathMode.Inline, @"\text{it's}")]
    [InlineData(MathMode.Inline, @"\operatorname{a-b}x")]
    [InlineData(MathMode.Inline, @"\sin^{-1}x")]
    [InlineData(MathMode.Inline, @"\log_{-1}x")]
    [InlineData(MathMode.Inline, @"\lim_{x\to-1}f(x)")]
    [InlineData(MathMode.Inline, @"\lim_{x\to0^{-}}f")]
    [InlineData(MathMode.Inline, @"\max_{x^{*}}f")]
    [InlineData(MathMode.Inline, @"\inf_{x'}f")]
    [InlineData(MathMode.Inline, @"\sin^{-1}_{-2}x", @"\sin_{-2}^{-1}x")]
    [InlineData(MathMode.Inline, @"\operatorname{a-b}^{-1}x")]
    [InlineData(MathMode.Display, @"\lim_{x\to-1}f(x)")]
    [InlineData(MathMode.Display, @"\inf_{x'}f")]
    [InlineData(MathMode.Display, @"\operatorname*{arg\,max}_{x\ge-1}f", @"\operatorname*{arg\,max}_{x\geq-1}f")]
    [InlineData(MathMode.Inline, @"\sin^{\operatorname{a-b}}x")]
    [InlineData(MathMode.Inline, @"\sin_{\text{e-mail}}x")]
    [InlineData(MathMode.Inline, @"\sin x-\cos x")]
    [InlineData(MathMode.Inline, @"\underbrace{a+b}")]
    [InlineData(MathMode.Inline, @"\underbrace{a+b}_{2}")]
    [InlineData(MathMode.Display, @"\underbrace{a+b}_{n}")]
    [InlineData(MathMode.Inline, @"\left(a\middle|b\right)")]
    [InlineData(MathMode.Inline, @"\left\{x\,\middle|\,y\right\}")]
    [InlineData(MathMode.Inline, @"\left.a\middle|b\right.")]
    [InlineData(MathMode.Inline, @"\left(a\middle/b\right)")]
    [InlineData(MathMode.Display, @"\left(a\middle|b\middle|c\right)")]
    public void WordAndConverterFormsHaveSameSpelling(MathMode mode, string source, string? expected = null)
    {
        var equation = Convert(source, mode);
        var word = WordForm(equation);
        Assert.Equal(expected ?? source, OmmlLatexWriter.Write(word, mode));
        Assert.Equal(expected ?? source, OmmlLatexWriter.Write(equation, mode));
    }

    private static void MergeRunsAsWord(XElement equation, int first, int last, int keep)
    {
        var runs = equation.Descendants(M + "r").ToList();
        var span = runs.GetRange(first, last - first + 1);
        runs[keep].Element(M + "t")!.Value = string.Concat(span.Select(run => run.Element(M + "t")!.Value));
        span.Where(run => run != runs[keep]).Remove();
    }

    [Theory]
    [InlineData(MathMode.Display, @"x\in\mathbb{R}\tag{1}", 1, 4, 2)]
    [InlineData(MathMode.Display, @"\mathcal{L}\tag*{(A)}", 0, 1, 0)]
    [InlineData(MathMode.Inline, @"x\in\mathbb{R}", 1, 2, 2)]
    [InlineData(MathMode.Inline, @"a,\mathbb{R},b", 1, 5, 3)]
    [InlineData(MathMode.Inline, @"\mathcal{L}(x)", 0, 1, 0)]
    [InlineData(MathMode.Display, @"x\in\mathbb{R}", 1, 2, 2)]
    [InlineData(MathMode.Inline, @"\mathbb{1}.", 0, 1, 0)]
    [InlineData(MathMode.Inline, @"\mathbb{1.5}.", 0, 1, 0)]
    public void MathAlphabetMergedByWordReadsBackAsSource(MathMode mode, string source, int first, int last, int keep)
    {
        var equation = Convert(source, mode);
        MergeRunsAsWord(equation, first, last, keep);
        Assert.Equal(source, OmmlLatexWriter.Write(equation, mode));
    }

    [Theory]
    [InlineData(MathMode.Inline, @"\mathbb{\in}x", @"\in x")]
    [InlineData(MathMode.Inline, @"\mathbb{A+B}", @"\mathbb{A}+\mathbb{B}")]
    [InlineData(MathMode.Inline, @"\mathbb{é}+\mathcal{L}_{\mathbb{1}}")]
    [InlineData(MathMode.Inline, @"\mathbb{R}^{n}\to\mathbb{R}")]
    [InlineData(MathMode.Display, @"\mathbb{R}\tag{1}")]
    [InlineData(MathMode.Display, @"{\color{red}\mathbb{R}},\tag{1}", @"{\color[HTML]{FF0000}\mathbb{R}},\tag{1}")]
    [InlineData(MathMode.Inline, @"{\color{red}\mathbb{A+B}}", @"\color[HTML]{FF0000}\mathbb{A}+\mathbb{B}")]
    [InlineData(MathMode.Inline, @"\mathbb{𝔄+B}", @"\mathbb{𝔄}+\mathbb{B}")]
    [InlineData(MathMode.Inline, @"\mathsf{a+b}")]
    [InlineData(MathMode.Inline, @"\mathsf{\nabla}")]
    [InlineData(MathMode.Inline, @"\boldsymbol{\mathsf{\nabla}}")]
    [InlineData(MathMode.Inline, @"\mathbf{\mathsf{\partial}}", @"\mathsf{\partial}")]
    [InlineData(MathMode.Inline, @"\mathbb{1.5}")]
    [InlineData(MathMode.Display, @"\mathtt{3.14}")]
    [InlineData(MathMode.Inline, @"\mathbb{1.}", @"\mathbb{1}.")]
    [InlineData(MathMode.Inline, @"\mathbb{.5}", @".\mathbb{5}")]
    public void MathAlphabetSpelling(MathMode mode, string source, string? expected = null)
    {
        Assert.Equal(expected ?? source, OmmlLatexWriter.Write(Convert(source, mode), mode));
    }

    [Theory]
    [InlineData(MathMode.Inline, @"\underbrace{a+b}")]
    [InlineData(MathMode.Inline, @"\underbrace{a+b}_{2}")]
    [InlineData(MathMode.Display, @"\underbrace{a+b}_{n}")]
    public void MissingGroupCharacterMeansUnderbrace(MathMode mode, string source)
    {
        var equation = Convert(source, mode);
        equation.Descendants(M + "groupChrPr").Elements(M + "chr").Single().Remove();
        Assert.Equal(source, OmmlLatexWriter.Write(equation, mode));
    }

    [Fact]
    public void OverbraceWithoutGroupCharacterIsRefused()
    {
        var equation = Convert(@"\overbrace{a+b}", MathMode.Inline);
        equation.Descendants(M + "groupChrPr").Elements(M + "chr").Single().Remove();
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(equation, MathMode.Inline));
        Assert.Equal("m:chr", error.Construct);
    }

    [Theory]
    [InlineData(@"\underline{x}")]
    [InlineData(@"\overline{x}")]
    public void MissingBarPropertiesMeanUnderline(string source)
    {
        var equation = Convert(source, MathMode.Inline);
        equation.Descendants(M + "barPr").Remove();
        Assert.Equal(@"\underline{x}", OmmlLatexWriter.Write(equation, MathMode.Inline));
    }

    [Fact]
    public void OperatorNamePreservesMinusSign()
    {
        var equation = Convert(@"\operatorname{a-b}x", MathMode.Inline);
        var name = equation.Descendants(M + "fName").Descendants(M + "t").Single();
        name.Value = name.Value.Replace('-', '\u2212'); // MINUS SIGN
        Assert.Equal("\\operatorname{a\u2212b}x", OmmlLatexWriter.Write(equation, MathMode.Inline)); // MINUS SIGN
    }

    [Theory]
    [InlineData("a~b", "U+007E in m:t", @"\text{a~b}")]
    [InlineData("a^b", "U+005E in m:t", @"\text{a^b}")]
    public void UnsupportedMathCharactersRemainLiteralInText(string value, string construct, string expected)
    {
        var math = Convert("x", MathMode.Inline);
        math.Descendants(M + "t").Single().Value = value;
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Equal(construct, error.Construct);

        var text = Convert(@"\text{x}", MathMode.Inline);
        text.Descendants(M + "t").Single().Value = value;
        Assert.Equal(expected, OmmlLatexWriter.Write(text, MathMode.Inline));
    }

    private static void BothModes(string source)
    {
        RoundTrip(source, MathMode.Inline);
        RoundTrip(source, MathMode.Display);
    }

    // Supported LaTeX rows. Aliases, color names, and text bold/italic lose their
    // spelling or Word-only formatting, but still have to match normalized OMML.
    [Theory]
    [InlineData("abc123+-=<>()[a,b].;:!/?'|日本語")]
    [InlineData(@"\alpha+\Gamma+\varGamma+\vartheta")]
    [InlineData(@"\pm\otimes\land\wr")]
    [InlineData(@"\le\ge\neq\approx\subseteq\in")]
    [InlineData(@"a\xrightarrow[b]{c}d\iff e\xleftarrow[f]{}g")]
    [InlineData(@"\infty\partial\nabla\prime\ldots\triangle")]
    [InlineData(@"\beth\Bbbk\blacktriangle\complement")]
    [InlineData(@"\#\%\&\_\$\{\}\backslash\|")]
    [InlineData(@"a\,\:\;\!\quad\qquad~\thinspace\medspace\thickspace\negthinspace\negmedspace\negthickspace\nobreakspace\enspace\ b")]
    [InlineData(@"\!")]
    [InlineData(@"\frac ab+\tfrac ab+\sfrac ab+\nicefrac ab+\binom nk+\tbinom nk")]
    [InlineData(@"\boxed{x^2}")]
    [InlineData(@"\cancel a\bcancel b\xcancel c")]
    [InlineData(@"\not=\not\in\not\subseteq")]
    [InlineData(@"\sqrt{x}+\sqrt[3]{x}")]
    [InlineData(@"x^a+x_b+x_a^b+{}^{14}C+\prescript{a}{b}{c}")]
    [InlineData(@"\sum\nolimits_{i=1}^n i+\int\limits_a^b f(x)\,dx")]
    [InlineData(@"\sin(x)+\cos^2 x+\operatorname{tr} A")]
    [InlineData(@"\lim\limits_{x\to0}x+\max\nolimits_i x_i+\operatorname*{arg max}_{x} f(x)")]
    [InlineData(@"\left\langle a\middle|b\right\rangle+\left.x\right|+\Bigl[x\Bigr]+\ab<a>+\pab{b}")]
    [InlineData(@"\left\lfloor x\right\rceil+\left\{a\middle/b\right.")]
    [InlineData(@"\hat x+\widehat{xy}+\vec v+\mathring A")]
    [InlineData(@"\overline x+\underline y+\overbracket{x}+\underbracket{y}+\overparen{a}+\underparen{b}")]
    [InlineData(@"\overbrace{a+b}^n+\underbrace{a+b}_n+\overset a=+\stackrel b=+\underset c=")]
    [InlineData(@"\overrightarrow{a}\overleftarrow b\overleftrightarrow c\underrightarrow d\underleftarrow e\underleftrightarrow f")]
    [InlineData(@"a\bmod b+\pmod{n}+\mod{n}+\pod{n}")]
    [InlineData(@"\phantom x+\hphantom y+\vphantom z+\smash{x}+\smash[t]{y}+\smash[b]{z}+\mathrlap{a}")]
    [InlineData(@"\ensuremath{x+y}")]
    [InlineData(@"{\color{red}xy}+{\color[HTML]{0000FF}\mathbf x}+\textcolor[rgb]{0,1,0}{z}")]
    [InlineData(@"\mathrm{ab}\mathit c\mathbf d\mathsf e\mathtt f\mathbb g\mathcal h\mathfrak i\boldsymbol j\bm k\mathnormal l")]
    [InlineData(@"\text{two words}\textrm{a}\mbox{ b}\textbf{c}\textit{d}")]
    [InlineData(@"\begin{matrix}a&b\\c\end{matrix}+\begin{smallmatrix}1&2\\3&4\end{smallmatrix}")]
    [InlineData(@"\begin{array}[t]{@{}l*{2}{cr}}a&b&c\\d&e\end{array}")]
    [InlineData(@"\begin{cases}a&x>0\\b&x\le0\end{cases}")]
    [InlineData(@"\begin{aligned}[b]a&=b&c&=d\\e&=f\end{aligned}")]
    [InlineData(@"\begin{gathered}x\\y\end{gathered}+\begin{split}a&=b\\c&=d\end{split}")]
    [InlineData(@"{\displaystyle x}+{\textstyle y}+{\scriptstyle z}+{\scriptscriptstyle w}")]
    [InlineData(@"\sqrt{x^{\frac{1}{2}}}")]
    [InlineData(@"\frac{1}{1+\frac{1}{x}}")]
    [InlineData(@"\frac{\sin^2 x}{\left(1+\sqrt{a}\right)^2}")]
    [InlineData(@"\textcolor{blue}{\frac{\mathbf{A}}{\hat{x}}}")]
    [InlineData(@"\begin{pmatrix}\frac ab&\sqrt{x}\\\lim_{x\to 0}f&x_i\end{pmatrix}")]
    [InlineData(@"\boldsymbol{\mathbb{A}+\mathsf{B}+\mathrm{C}}")]
    [InlineData(@"\mathrm{\xrightarrow[\mathbb{R}]{x}}")]
    [InlineData(@"a\,=\color{red}:\!b")]
    [InlineData(@"a+\,:\!b")]
    [InlineData(@"x:=-1")]
    [InlineData(@"a!:=b")]
    [InlineData(@"a:\scriptstyle \to x")]
    [InlineData(@"a:\scriptstyle +b")]
    [InlineData(@"a=\scriptstyle :b")]
    [InlineData(@"a:\scriptstyle \iff")]
    [InlineData(@"a\triangle\xrightarrow{x}b")]
    [InlineData(@"a\mathrm{:}:b")]
    [InlineData(@"\sum_i{+}+\sum_i{=}+\sum_i{]}")]
    [InlineData(@"\mathbf{\textcolor{red}{x}y}")]
    public void SupportedAndNested(string source) => BothModes(source);

    [Theory]
    [InlineData(@"\dfrac{a}{b}+\cfrac{1}{2}+\dbinom{n}{k}")]
    [InlineData(@"\sideset{_a^b}{_c^d}\sum_{i=1}^n x_i")]
    [InlineData(@"\begin{equation*}a=b\end{equation*}")]
    [InlineData(@"\begin{equation}x\notag\end{equation}")]
    [InlineData(@"\begin{align}a&=b\nonumber\\c&=d\notag\end{align}")]
    [InlineData(@"\begin{align*}a&=b\\c&=d\end{align*}")]
    [InlineData(@"\begin{gather}a\notag\\b\notag\end{gather}")]
    [InlineData(@"\begin{gather*}a\\b\end{gather*}")]
    public void DisplayConstructs(string source) => RoundTrip(source, MathMode.Display);

    [Theory] // C12, C13
    [InlineData(@"\begin{aligned}a&=b\\c&=d\end{aligned}.",
        "\\begin{aligned}\n  a &= b\\\\\n  c &= d\n\\end{aligned}.")]
    [InlineData(@"\begin{aligned}a\\b\end{aligned}.",
        "\\begin{aligned}\n  a\\\\\n  b\n\\end{aligned}.")]
    [InlineData(@"x\begin{aligned}a&=b&c&=d\end{aligned}", @"x\begin{aligned}a &= b & c &= d\end{aligned}")]
    [InlineData(@"\begin{align*}a&=b\\c&=d\end{align*}",
        "\\begin{align*}\n  a &= b\\\\\n  c &= d\n\\end{align*}")]
    [InlineData(@"\frac{\begin{aligned}a&=b\\c\end{aligned}}{2}",
        "\\frac{\\begin{aligned}\n  a &= b\\\\\n  c\n\\end{aligned}}{2}")]
    [InlineData(@"\begin{gather*}a\\b\end{gather*}", "\\begin{gather*}\n  a\\\\\n  b\n\\end{gather*}")]
    [InlineData(@"\begin{equation}x=1.\end{equation}", "\\begin{equation}\n  x=1.\n\\end{equation}")]
    public void OnlyLoneArraysUseDisplayEnvironments(string source, string expected)
    {
        var math = Convert(source, MathMode.Display);
        var latex = OmmlLatexWriter.Write(math, MathMode.Display);
        Assert.Equal(expected, latex);
        Assert.True(XNode.DeepEquals(math, Convert(latex, MathMode.Display)));
    }

    [Theory] // C15
    [InlineData(@"\begin{equation}x=1\end{equation}", "w:fldChar")]
    [InlineData(@"\begin{equation}a\tag{A}\end{equation}", "m:eqArr")]
    public void NumberedArrayWithSiblingIsRefused(string source, string construct)
    {
        var math = Convert(source, MathMode.Display);
        math.Add(new XElement(M + "r", new XElement(M + "t", ".")));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));
        Assert.Equal(construct, error.Construct);
    }

    [Theory] // C7
    [InlineData(@"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{2}a&=b&cc&=d\\aaa&=bbb&c&=ddd\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & cc &= d\\" + "\n" + @"  aaa &= bbb & c &= ddd" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{2}a&=b\\c&=d\end{alignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a &= b\\" + "\n" + @"  c &= d" + "\n" + @"\end{align*}")]
    [InlineData(@"\begin{alignat}{1}a&=b\\c&=d\end{alignat}", MathMode.Display,
        @"\begin{align}" + "\n" + @"  a &= b\\" + "\n" + @"  c &= d" + "\n" + @"\end{align}")]
    [InlineData(@"\begin{alignat}{2}a&=b&c&=d\notag\end{alignat}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{3}a&=b&c&=d&e&=f\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{3}" + "\n" + @"  a &= b & c &= d & e &= f" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{ 2 }a&=b&c&=d\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{02}a&=b&c&=d\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{999}a&=b\end{alignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a &= b" + "\n" + @"\end{align*}")]
    [InlineData(@"\begin{alignat*}{2}[x]&=b\end{alignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  [x] &= b" + "\n" + @"\end{align*}")]
    [InlineData(@"\begin{alignat*}{2}&a=b&&c=d\\&aaa=bbb&&c=ddd\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  & a=b & & c=d\\" + "\n" + @"  & aaa=bbb & & c=ddd" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{2}a&=b\quad&c&=d\end{alignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{align*}")]
    [InlineData(@"\begin{alignat*}{2}a&=b&\quad c&=d\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & \quad c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{2}a&=b&c&\le d\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &\leq d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{1}a\&b&=c\end{alignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a\&b &= c" + "\n" + @"\end{align*}")]
    [InlineData(@"\color{red}\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Display,
        @"\color[HTML]{FF0000}\begin{alignat*}{2}" + "\n" + @"  \color[HTML]{FF0000}a & \color[HTML]{FF0000}=b & \color[HTML]{FF0000}c & \color[HTML]{FF0000}=d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat*}{2}a&=b\label{eq:x}&c&=d\end{alignat*}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{alignat}{2}a&=b\label{eq:x}\\c&=d\end{alignat}", MathMode.Display,
        @"\begin{align}" + "\n" + @"  a &= b\label{eq:x}\\" + "\n" + @"  c &= d" + "\n" + @"\end{align}")]
    [InlineData(@"\begin{alignat*}{2}a&=\begin{alignedat}{2}x&=y&z&=w\end{alignedat}\end{alignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a &= \begin{alignedat}{2}x &= y & z &= w\end{alignedat}" + "\n" + @"\end{align*}")]
    [InlineData(@"\begin{alignedat}{2}a&=b&c&=d\end{alignedat}", MathMode.Inline,
        @"\begin{alignedat}{2}a &= b & c &= d\end{alignedat}")]
    [InlineData(@"\begin{alignedat}{2}a&=b&c&=d\end{alignedat}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"x+\begin{alignedat}{2}a&=b&c&=d\\e&=f\end{alignedat}", MathMode.Inline,
        @"x+\begin{alignedat}{2}" + "\n" + @"  a &= b & c &= d\\" + "\n" + @"  e &= f" + "\n" + @"\end{alignedat}")]
    [InlineData(@"\begin{alignedat}[t]{2}a&=b&c&=d\\e&=f\end{alignedat}", MathMode.Inline,
        @"\begin{alignedat}[t]{2}" + "\n" + @"  a &= b & c &= d\\" + "\n" + @"  e &= f" + "\n" + @"\end{alignedat}")]
    [InlineData(@"\begin{alignedat}[b]{2}a&=b\\e&=f\end{alignedat}", MathMode.Inline,
        @"\begin{aligned}[b]" + "\n" + @"  a &= b\\" + "\n" + @"  e &= f" + "\n" + @"\end{aligned}")]
    [InlineData(@"\begin{alignedat}[c]{1}a&=b\\e&=f\end{alignedat}", MathMode.Inline,
        @"\begin{aligned}" + "\n" + @"  a &= b\\" + "\n" + @"  e &= f" + "\n" + @"\end{aligned}")]
    [InlineData(@"\begin{alignedat}{2}[t]a&=b\end{alignedat}", MathMode.Inline,
        @"\begin{aligned}{}[t]a &= b\end{aligned}")]
    [InlineData(@"\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\tag{1}", MathMode.Display,
        @"\begin{alignedat}{2}a &= b & c &= d\end{alignedat}\tag{1}")]
    [InlineData(@"\begin{equation}\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\end{equation}", MathMode.Display,
        @"\begin{equation}" + "\n" + @"  \begin{alignedat}{2}a &= b & c &= d\end{alignedat}" + "\n" + @"\end{equation}")]
    [InlineData(@"\frac{\begin{alignedat}{2}a&=b&c&=d\end{alignedat}}{2}", MathMode.Inline,
        @"\frac{\begin{alignedat}{2}a &= b & c &= d\end{alignedat}}{2}")]
    [InlineData(@"\begin{alignedat}{2}a&=b\tag{1}\end{alignedat}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a &= b\tag{1}" + "\n" + @"\end{align*}")]
    [InlineData(@"\mathbf{\begin{alignedat}{2}a&=b&c&=d\end{alignedat}}", MathMode.Inline,
        @"\mathbf{\begin{alignedat}{2}\mathbf{a} & \mathbf{=b} & \mathbf{c} & \mathbf{=d}\end{alignedat}}")]
    [InlineData(@"\textcolor{red}{\begin{alignedat}{2}a&=b&c&=d\end{alignedat}}", MathMode.Inline,
        @"\color[HTML]{FF0000}\begin{alignedat}{2}\color[HTML]{FF0000}a & \color[HTML]{FF0000}=b & \color[HTML]{FF0000}c & \color[HTML]{FF0000}=d\end{alignedat}")]
    [InlineData(@"\begin{xalignat}{2}a&=b&c&=d\end{xalignat}", MathMode.Display,
        @"\begin{align}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{align}")]
    [InlineData(@"\begin{xalignat*}{2}a&=b&c&=d\end{xalignat*}", MathMode.Display,
        @"\begin{align*}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{align*}")]
    [InlineData(@"\begin{alignedat}{2}a&=b&c&=d\notag\end{alignedat}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{split}a&=b&c&=d\end{split}", MathMode.Display,
        @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}")]
    [InlineData(@"\begin{equation}\begin{split}a&=b&c&=d\end{split}\end{equation}", MathMode.Display,
        @"\begin{equation}" + "\n" + @"  \begin{alignedat}{2}a &= b & c &= d\end{alignedat}" + "\n" + @"\end{equation}")]
    public void AlignmentRoundTrip(string source, MathMode mode, string expected)
    {
        RoundTrip(source, mode, expected);
        var result = OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);
        Assert.Empty(result.Approximations);
        Assert.Equal(expected, OmmlLatexWriter.Write(Assert.Single(result.Paragraph.Descendants(M + "oMath")), mode));
    }

    private static void CheckArraySpelling(XElement math, MathMode mode, string expected)
    {
        var latex = OmmlLatexWriter.Write(math, mode);
        Assert.Equal(expected, latex);
        Assert.Equal(expected, OmmlLatexWriter.Write(Convert(latex, mode), mode));
    }

    [Theory] // C7
    [InlineData(MathMode.Inline, @"\begin{alignedat}{2}a & b &= c\end{alignedat}",
        "a&b&=c")] // L1
    [InlineData(MathMode.Inline, @"\begin{alignedat}{2}a &= b & c &= d\end{alignedat}",
        "a&=b&c&=d")] // L2
    [InlineData(MathMode.Inline, @"\begin{aligned}a &= b & c &= d\end{aligned}",
        "a&=b\u2003&c&=d")] // L3
    [InlineData(MathMode.Display, @"\begin{alignat*}{2}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{alignat*}",
        "a&=b&c&=d")] // L4
    [InlineData(MathMode.Display, @"\begin{alignat*}{2}" + "\n" + @"  a &= b\quad & c &= d\\" + "\n" + @"  e &= f & g &= h" + "\n" + @"\end{alignat*}",
        "a&=b\u2003&c&=d", "e&=f&g&=h")] // L5
    [InlineData(MathMode.Inline, @"\begin{alignedat}{2}a &= b & c\end{alignedat}",
        "a&=b&c")] // L6
    [InlineData(MathMode.Inline, @"\begin{aligned}a &= b & c\end{aligned}",
        "a&=b\u2003&c")] // L7
    [InlineData(MathMode.Display, @"\begin{align*}" + "\n" + @"  a &= b & c &= d\\" + "\n" + @"  e &= f" + "\n" + @"\end{align*}",
        "a&=b\u2003&c&=d", "e&=f")] // L8
    [InlineData(MathMode.Display, @"\begin{alignat*}{2}" + "\n" + @"  a & & b" + "\n" + @"\end{alignat*}",
        "a&&b")] // L12
    [InlineData(MathMode.Display, @"\begin{alignat*}{3}" + "\n" + @"  & a & & b & & c" + "\n" + @"\end{alignat*}",
        "&a&&b&&c")] // L13
    [InlineData(MathMode.Display, @"\begin{alignat*}{3}" + "\n" + @"  a &= b\quad & c &= d & e &= f" + "\n" + @"\end{alignat*}",
        "a&=b\u2003&c&=d&e&=f")] // L14
    [InlineData(MathMode.Display, @"\begin{alignat*}{2}" + "\n" + @"  a &= b & \quad c &= d" + "\n" + @"\end{alignat*}",
        "a&=b&\u2003c&=d")] // L15
    public void AlignmentSpacingAppliesToTheWholeArray(MathMode mode, string expected, params string[] rows)
    {
        var array = new XElement(M + "eqArr", rows.Select(text => new XElement(M + "e", WordMathRun(text))));
        CheckArraySpelling(new XElement(M + "oMath", array), mode, expected);
    }

    [Fact] // L9
    public void NumberedArrayWithTouchingPairsIsRefused()
    {
        var array = new XElement(M + "eqArr",
            new XElement(M + "eqArrPr", new XElement(M + "maxDist", new XAttribute(M + "val", "1"))),
            new XElement(M + "e", WordMathRun("a&=b&c&=d#(1)")));
        var math = new XElement(M + "oMath", array);
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));
        Assert.Equal("m:eqArr", error.Construct);
    }

    [Fact] // L10
    public void AlignedatKeepsVerticalPosition()
    {
        var array = new XElement(M + "eqArr",
            new XElement(M + "eqArrPr", new XElement(M + "baseJc", new XAttribute(M + "val", "top"))),
            new XElement(M + "e", WordMathRun("a&=b&c&=d")), new XElement(M + "e", WordMathRun("e&=f")));
        CheckArraySpelling(new XElement(M + "oMath", array), MathMode.Inline,
            @"\begin{alignedat}[t]{2}" + "\n" + @"  a &= b & c &= d\\" + "\n" + @"  e &= f" + "\n" + @"\end{alignedat}");
    }

    [Fact] // L11
    public void AlignedatAfterText()
    {
        var array = new XElement(M + "eqArr", new XElement(M + "e", WordMathRun("a&=b&c&=d")));
        CheckArraySpelling(new XElement(M + "oMath", WordMathRun("x+"), array), MathMode.Inline,
            @"x+\begin{alignedat}{2}a &= b & c &= d\end{alignedat}");
    }

    [Theory]
    [InlineData("&c&=d", MathMode.Display, @"\begin{align*}" + "\n" + @"  a &= b & c &= d" + "\n" + @"\end{align*}")] // L16
    [InlineData("z&c&=d", MathMode.Inline, @"\begin{alignedat}{2}a &= b\quad z & c &= d\end{alignedat}")] // L17
    public void AlignmentGapInASeparateRun(string lastRun, MathMode mode, string expected)
    {
        var row = new XElement(M + "e", WordMathRun("a&=b"), WordMathRun("\u2003"), WordMathRun(lastRun));
        CheckArraySpelling(new XElement(M + "oMath", new XElement(M + "eqArr", row)), mode, expected);
    }

    [Fact]
    public void TopLevelDisplayArrayUsesAnUnnumberedEnvironment()
    {
        const string source = @"\begin{align*}a&=b&c&=d\\x&=y\end{align*}";
        RoundTrip(source, MathMode.Display, "\\begin{align*}\n  a &= b & c &= d\\\\\n  x &= y\n\\end{align*}");
    }

    [Theory]
    [InlineData("docs/USAGE.md", "## Editing an existing equation ",
        "With the cursor in an equation (or the equation selected), **LaTeX Editor** opens with that equation written as " +
        "LaTeX, and **Ctrl+Enter** (**Replace**) replaces it. " +
        "Equation numbers, `\\tag` and `\\label` are written back too, and a " +
        "replacement keeps references to the labels it keeps; it cannot remove a label that is referenced in the document. " +
        "Equations with tracked changes, with parts that cannot be written as LaTeX, or with a comment cannot be edited " +
        "this way. The editor also refuses to open an equation if a command redefined in the macro file would change " +
        "the equation when converted back from LaTeX. " +
        "An equation has a comment when a comment's range overlaps it without also covering text on both sides of " +
        "it; a comment on a whole sentence that contains the equation is kept by the replacement and does not count. " +
        "If a comment on an equation is still being written (not yet posted), editing the equation in the editor can lose " +
        "the comment's range: discard the draft comment, edit the equation, then add the comment again.")]
    [InlineData("docs/USAGE.ja.md", "## 既存の数式の編集 ",
        "数式の中にカーソルを置いて（または数式を選択して）**LaTeX エディタ** を押すと、その数式を LaTeX に戻した状態で" +
        "エディタが開き、**Ctrl+Enter**（**置き換え**）で置き換えます。" +
        "式番号、`\\tag`、`\\label`" +
        " も LaTeX に戻り、置き換えても残したラベルへの参照はそのまま使えます。文書中で参照されている" +
        "ラベルは、置き換えでなくすことはできません。変更履歴のある数式、" +
        "LaTeX に戻せない部分を含む数式、コメントが付いた数式は、この方法では編集できません。" +
        "マクロ定義ファイルで既存のコマンドを再定義している場合、その定義では LaTeX から同じ数式に戻らない数式も、この方法では編集できません。" +
        "コメントが付いた数式とは、コメントの範囲が数式と重なり、数式の前後の文字をどちらも含んではいないものです" +
        "（数式を含む文全体に付いたコメントは置き換えても残るため、対象外です）。" +
        "投稿前のコメントがある数式をエディタで編集すると、コメントの対象範囲が失われることがあります。" +
        "エディタで数式を編集する場合は、書きかけのコメントを取り消し、数式の編集後にコメントを付け直してください。")]
    public void UserGuideDescribesReplacementUnderItsHeading(string file, string preceding, string description)
    {
        var root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !File.Exists(Path.Combine(root.FullName, "CorrectEqn.slnx"))) root = root.Parent;
        Assert.NotNull(root);
        Assert.Contains(preceding + description, string.Join(" ", File.ReadAllLines(Path.Combine(root.FullName, file)).Where(line => line.Length > 0)));
    }

    [Fact]
    public void LayoutBreakersAreRecreatedWithoutWritingPhantoms()
    {
        var source = string.Concat(Enumerable.Repeat(@"\sqrt{", 20)) + "x" + new string('}', 20);
        RoundTrip(source, MathMode.Inline, source);
    }

    [Fact]
    public void WordFormattingAndEmptyRunsDoNotChangeTheEquation()
    {
        var math = Convert(@"\frac{a}{b}", MathMode.Inline);
        math.Element(M + "f")!.AddFirst(new XElement(M + "fPr", new XElement(M + "ctrlPr")));
        math.Add(new XElement(M + "r", new XElement(M + "t", "")));
        foreach (var run in math.Descendants(M + "r"))
            run.AddFirst(new XElement(W + "rPr", new XElement(W + "rFonts", new XAttribute(W + "ascii", "Cambria Math"))));
        Assert.Equal(@"\frac{a}{b}", OmmlLatexWriter.Write(math, MathMode.Inline));
    }

    private static XElement WordTextRun(string text, string? properties = null) =>
        new(M + "r", new XElement(M + "rPr", new XElement(M + "nor")),
            properties is null ? null : XElement.Parse($"<w:rPr xmlns:w='{W}'>{properties}</w:rPr>"),
            new XElement(M + "t", text));

    [Theory]
    [InlineData("<w:b/>", @"\textbf{ab}")]
    [InlineData("<w:b w:val='1'/>", @"\textbf{ab}")]
    [InlineData("<w:b w:val='true'/>", @"\textbf{ab}")]
    [InlineData("<w:b w:val='0'/>", @"\text{ab}")]
    [InlineData("<w:b w:val='false'/>", @"\text{ab}")]
    [InlineData("<w:i w:val='on'/>", @"\textit{ab}")]
    [InlineData("<w:i w:val='off'/>", @"\text{ab}")]
    [InlineData("<w:b/><w:i w:val='0'/>", @"\textbf{ab}")]
    [InlineData("<w:rFonts w:ascii='Cambria Math' w:hAnsi='Cambria Math'/><w:b/><w:bCs/>", @"\textbf{ab}")]
    [InlineData("<w:b/><w:color w:val='FF0000'/>", @"\color[HTML]{FF0000}\textbf{ab}")]
    public void WordTextFormatting(string properties, string expected)
    {
        var math = new XElement(M + "oMath", WordTextRun("ab", properties));
        Assert.Equal(expected, OmmlLatexWriter.Write(math, MathMode.Inline));
    }

    [Fact]
    public void BoldItalicWordTextIsRefused()
    {
        var math = new XElement(M + "oMath", WordTextRun("ab", "<w:b/><w:i/>"));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Equal("w:i", error.Construct);
    }

    [Theory]
    [InlineData("b")]
    [InlineData("i")]
    public void WordTextFormattingIsIgnoredOnMathRuns(string property)
    {
        var run = new XElement(M + "r", new XElement(W + "rPr", new XElement(W + property)), new XElement(M + "t", "x"));
        Assert.Equal("x", OmmlLatexWriter.Write(new XElement(M + "oMath", run), MathMode.Inline));
    }

    [Fact]
    public void AdjacentPlainAndBoldWordTextStaySeparate()
    {
        var math = new XElement(M + "oMath", WordTextRun("a"), WordTextRun("b", "<w:b/>"));
        Assert.Equal(@"\text{a}\textbf{b}", OmmlLatexWriter.Write(math, MathMode.Inline));
    }

    [Theory]
    [InlineData("fldChar")]
    [InlineData("bookmarkStart")]
    [InlineData("ins")]
    public void WordMarkupIsRefused(string name)
    {
        var math = new XElement(M + "oMath", new XElement(W + name));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Equal("w:" + name, error.Construct);
    }

    [Fact]
    public void UnreadableCharacterIsNamed()
    {
        var math = new XElement(M + "oMath", new XElement(M + "r", new XElement(M + "t", "^")));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Equal("U+005E in m:t", error.Construct);
    }

    [Fact]
    public void UnsupportedMathElementIsNamed()
    {
        // The converter never emits an m:box with an operator emulator property.
        var math = Convert("!", MathMode.Inline);
        math.Element(M + "box")!.AddFirst(new XElement(M + "boxPr", new XElement(M + "opEmu")));
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Inline));
        Assert.Contains("box", error.Construct);
    }

    [Theory]
    [InlineData(@"\begin{equation}x\end{equation}",
        "\\begin{equation}\n  x\n\\end{equation}")]
    [InlineData(@"x\tag{a}\label{eq:a}")]
    [InlineData(@"x\tag*{a}")]
    [InlineData(@"\begin{equation}a=b\label{eq:a}\end{equation}",
        "\\begin{equation}\n  a=b\\label{eq:a}\n\\end{equation}")]
    [InlineData(@"\begin{equation}a=b\end{equation}",
        "\\begin{equation}\n  a=b\n\\end{equation}")]
    [InlineData(@"\begin{align}a&=b\label{eq:a}\\c&=d\nonumber\end{align}",
        "\\begin{align}\n  a &= b\\label{eq:a}\\\\\n  c &= d\\notag\n\\end{align}")]
    [InlineData(@"\begin{gather}a\notag\\b\label{eq:b}\end{gather}",
        "\\begin{gather}\n  a\\notag\\\\\n  b\\label{eq:b}\n\\end{gather}")]
    [InlineData(@"x\tag*{B}")]
    [InlineData(@"x\tag{A}\label{eq:x}")]
    [InlineData(@"\begin{equation*}a\tag{A}\end{equation*}", @"a\tag{A}")]
    [InlineData(@"\begin{align*}a&=b\tag{1a}\\c&=d\end{align*}",
        "\\begin{align*}\n  a &= b\\tag{1a}\\\\\n  c &= d\n\\end{align*}")]
    [InlineData(@"\begin{gather*}a\\b\end{gather*}",
        "\\begin{gather*}\n  a\\\\\n  b\n\\end{gather*}")]
    [InlineData(@"x\tag*{(A)}\label{eq:x}")]
    [InlineData(@"\begin{align}a&=b\end{align}",
        "\\begin{align}\n  a &= b\n\\end{align}")]
    [InlineData(@"\begin{gather}a\tag{A}\label{eq:a}\\b\label{eq:b}\\c\notag\end{gather}",
        "\\begin{gather}\n  a\\tag{A}\\label{eq:a}\\\\\n  b\\label{eq:b}\\\\\n  c\\notag\n\\end{gather}")]
    [InlineData(@"\begin{gather*}a\tag*{B}\\b\end{gather*}",
        "\\begin{gather*}\n  a\\tag*{B}\\\\\n  b\n\\end{gather*}")]
    [InlineData(@"\begin{gather}\begin{matrix}a&b\end{matrix}\\c\end{gather}",
        "\\begin{gather}\n  \\begin{matrix}a & b\\end{matrix}\\\\\n  c\n\\end{gather}")]
    [InlineData(@"\begin{align*}a&=b\tag{1}\end{align*}",
        "\\begin{align*}\n  a &= b\\tag{1}\n\\end{align*}")]
    [InlineData(@"\begin{equation}\frac{a}{b}\label{eq:frac}\end{equation}",
        "\\begin{equation}\n  \\frac{a}{b}\\label{eq:frac}\n\\end{equation}")]
    [InlineData(@"\begin{gather}x\label{eq:z}\\y\label{eq:a}\end{gather}",
        "\\begin{gather}\n  x\\label{eq:z}\\\\\n  y\\label{eq:a}\n\\end{gather}")]
    [InlineData(@"x\tag{A&B}\label{eq:t}", @"x\tag{A\&B}\label{eq:t}")]
    [InlineData(@"\begin{equation}\begin{split}a&=b\\c&=d\end{split}\label{eq:s}\end{equation}",
        "\\begin{equation}\n  \\begin{aligned}\n    a &= b\\\\\n    c &= d\n  \\end{aligned}\\label{eq:s}\n\\end{equation}")]
    [InlineData(@"\begin{align*}a&=b&c&=d\\&\le e\end{align*}",
        "\\begin{align*}\n  a &= b & c &= d\\\\\n  &\\leq e\n\\end{align*}")]
    [InlineData(@"\begin{gather*}a\\{}[x]\end{gather*}",
        "\\begin{gather*}\n  a\\\\\n  {}[x]\n\\end{gather*}")]
    [InlineData(@"\begin{align*}a\, & -b\\c&\le2\end{align*}",
        "\\begin{align*}\n  a\\, & -b\\\\\n  c &\\leq 2\n\\end{align*}")]
    [InlineData(@"\begin{align*}x&=\begin{pmatrix}a&b\\c&d\end{pmatrix}+y\\z&=0\end{align*}",
        "\\begin{align*}\n  x &= \\begin{pmatrix}\n    a & b\\\\\n    c & d\n  \\end{pmatrix}+y\\\\\n  z &= 0\n\\end{align*}")]
    [InlineData(@"\begin{align*}a&:=b\end{align*}",
        "\\begin{align*}\n  a &:= b\n\\end{align*}")]
    [InlineData(@"\begin{align*}&:=b\end{align*}",
        "\\begin{align*}\n  &:= b\n\\end{align*}")]
    [InlineData(@"\begin{equation}x_{\begin{smallmatrix}a&b\\c&d\end{smallmatrix}}\end{equation}",
        "\\begin{equation}\n  x_{\\begin{matrix}\n    a & b\\\\\n    c & d\n  \\end{matrix}}\n\\end{equation}")]
    public void DisplayNumbering(string source, string? expected = null) => RoundTrip(source, MathMode.Display, expected ?? source);

    [Fact] // W1
    public void HashBeforeTheAutomaticNumberRoundTrips() =>
        RoundTrip(@"\begin{equation}x\#y\end{equation}", MathMode.Display, "\\begin{equation}\n  x\\#y\n\\end{equation}");

    [Fact]
    public void WordSequenceWithLabelIgnoresTheDisplayedResult()
    {
        var math = XElement.Parse($"""
            <m:oMath xmlns:m="{M}" xmlns:w="{W}">
              <m:eqArr>
                <m:eqArrPr><m:maxDist m:val="1"/></m:eqArrPr>
                <m:e>
                  <m:r><m:t>a=b#(</m:t></m:r>
                  <w:bookmarkStart w:id="0" w:name="CEq_eq_ca"/>
                  <m:r><m:rPr><m:sty m:val="p"/></m:rPr><w:fldChar w:fldCharType="begin"/></m:r>
                  <m:r><m:rPr><m:sty m:val="p"/></m:rPr><m:t>{EquationFieldCodes.Sequence}</m:t></m:r>
                  <m:r><m:rPr><m:sty m:val="p"/></m:rPr><w:fldChar w:fldCharType="separate"/></m:r>
                  <m:r><m:rPr><m:sty m:val="p"/></m:rPr><m:t>42</m:t></m:r>
                  <m:r><m:rPr><m:sty m:val="p"/></m:rPr><w:fldChar w:fldCharType="end"/></m:r>
                  <w:bookmarkEnd w:id="0"/>
                  <m:r><m:t>)</m:t></m:r>
                </m:e>
              </m:eqArr>
            </m:oMath>
            """);
        Assert.Equal("\\begin{equation}\n  a=b\\label{eq:a}\n\\end{equation}", OmmlLatexWriter.Write(math, MathMode.Display));
    }

    [Fact]
    public void WordTagWithLabelInsideParentheses()
    {
        var math = XElement.Parse($"""
            <m:oMath xmlns:m="{M}" xmlns:w="{W}">
              <m:eqArr>
                <m:eqArrPr><m:maxDist m:val="1"/></m:eqArrPr>
                <m:e>
                  <m:r><m:t>a#(</m:t></m:r>
                  <w:bookmarkStart w:id="17" w:name="CEq_eq_ct"/>
                  <m:r><m:t>A</m:t></m:r>
                  <w:bookmarkEnd w:id="17"/>
                  <m:r><m:t>)</m:t></m:r>
                </m:e>
              </m:eqArr>
            </m:oMath>
            """);
        Assert.Equal(@"a\tag{$A$}\label{eq:t}", OmmlLatexWriter.Write(math, MathMode.Display));
    }

    [Theory]
    [InlineData(@"\begin{equation}x\end{equation}", "w:fldChar")]
    [InlineData(@"x\tag{A}\label{eq:x}", "w:bookmarkStart")]
    public void NumberMarkupOutsideTheNumberIsRefused(string source, string construct)
    {
        var math = Convert(source, MathMode.Display);
        var marker = math.Descendants(M + "t").Single(text => text.Value == "#");
        marker.Value = "+";
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));
        Assert.Equal(construct, error.Construct);
    }

    [Theory]
    [InlineData("fldChar")]
    [InlineData("bookmarkStart")]
    public void ForeignNumberMarkupIsRefused(string construct)
    {
        var math = Convert(@"\begin{equation}a=b\label{eq:a}\end{equation}", MathMode.Display);
        if (construct == "fldChar") math.Descendants(W + "instrText").Single().Value = " PAGE ";
        else math.Descendants(W + "bookmarkStart").Single().SetAttributeValue(W + "name", "MyMark");
        var error = Assert.Throws<OmmlNotWritableException>(() => OmmlLatexWriter.Write(math, MathMode.Display));
        Assert.Equal("w:" + construct, error.Construct);
    }
}
