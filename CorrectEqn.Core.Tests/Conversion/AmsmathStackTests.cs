using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AmsmathStackTests
{
    private const string Definitions = @"\newcommand{\thin}{\mspace{3mu}}\newcommand{\sp}[1]{\mspace{#1}}\newcommand{\w}{3mu}"
        + @"\newcommand{\mylim}[2]{\substack{#1\\#2}}\newcommand{\st}{\substack}\newcommand{\row}{i\\j}";
    private static readonly XNamespace M = OpenXmlNamespaces.Math;

    private static XElement Math(XElement paragraph) => Assert.Single(paragraph.Descendants(M + "oMath"));

    private static void SameMath(XElement expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(Math(expected), Math(actual)), $"Expected {expected}\nActual {actual}");

    private static void Equivalent(string source, string expected, MathMode mode, LatexMacros macros)
    {
        var input = new LatexInput(source, mode);
        var reference = new LatexInput(expected, mode);
        SameMath(OmmlConverter.Convert(reference), OmmlConverter.Convert(input, macros));
        var result = OmmlConverter.ConvertApproximately(input, macros);
        SameMath(OmmlConverter.ConvertApproximately(reference, LatexMacros.Empty).Paragraph, result.Paragraph);
        Assert.Empty(result.Approximations);
    }

    [Theory] // C1
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", @"\sum_{\begin{smallmatrix}i<n\\j>0\end{smallmatrix}}a")]
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", @"\sum_{\begin{smallmatrix}i<n\\j>0\end{smallmatrix}}a", MathMode.Display)]
    [InlineData(@"\sum_{\begin{subarray}{c}i<n\\j>0\end{subarray}}a", @"\sum_{\substack{i<n\\j>0}}a", MathMode.Display)]
    [InlineData(@"\sum_{\begin{subarray}{ l }i<n\\j>0\end{subarray}}a", @"\sum_{\begin{subarray}{l}i<n\\j>0\end{subarray}}a", MathMode.Display)]
    [InlineData(@"\sum\limits_{\substack{i\\j}}a", @"\sum\limits_{\begin{smallmatrix}i\\j\end{smallmatrix}}a")]
    [InlineData(@"\lim_{\substack{x\to0\\y\to0}}f", @"\lim_{\begin{smallmatrix}x\to0\\y\to0\end{smallmatrix}}f", MathMode.Display)]
    [InlineData(@"\prod_{\substack{p\text{ prime}\\p<n}}p", @"\prod_{\begin{smallmatrix}p\text{ prime}\\p<n\end{smallmatrix}}p", MathMode.Display)]
    [InlineData(@"x\substack{a\\b}", @"x\begin{smallmatrix}a\\b\end{smallmatrix}")]
    [InlineData(@"x\substack{a\\b}", @"x\begin{smallmatrix}a\\b\end{smallmatrix}", MathMode.Display)]
    [InlineData(@"\substack{a\\b}", @"\begin{smallmatrix}a\\b\end{smallmatrix}", MathMode.Display)]
    [InlineData(@"x_{\substack{a\\b}}", @"x_{\begin{smallmatrix}a\\b\end{smallmatrix}}")]
    [InlineData(@"\sum_{\substack{\frac ab\\c}}", @"\sum_{\begin{smallmatrix}\frac ab\\c\end{smallmatrix}}", MathMode.Display)]
    [InlineData(@"x_{\substack{a}}", @"x_{\begin{smallmatrix}a\end{smallmatrix}}")]
    [InlineData(@"x_{\substack{a\\b\\}}", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{\substack{a\\b\\\\}}", @"x_{\begin{smallmatrix}a\\b\\\\\end{smallmatrix}}")]
    [InlineData(@"x_{\substack{}}", @"x_{\begin{smallmatrix}\end{smallmatrix}}")]
    [InlineData(@"x_{\substack{\\}}", @"x_{\begin{smallmatrix}\\\end{smallmatrix}}")]
    [InlineData(@"x_{\substack a}", @"x_{\substack{a}}")]
    [InlineData(@"x_\substack{a\\b}", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{\substack\alpha}", @"x_{\substack{\alpha}}")]
    [InlineData(@"x_{\substack{a\\*b}}", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{\substack{a%}" + "\n" + @"\\b}}", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{\substack{a\over b\\c}}", @"x_{\begin{smallmatrix}a\over b\\c\end{smallmatrix}}")]
    [InlineData(@"x_{\substack{a\over b\\c\over d}}", @"x_{\substack{\frac ab\\\frac cd}}")]
    [InlineData(@"x_{\substack{{a\over b}\\c}}", @"x_{\substack{\frac ab\\c}}")]
    [InlineData(@"a\over\substack{b\\c}", @"\frac a{\substack{b\\c}}")]
    [InlineData(@"\color{red}\substack{a\\b}", @"\color{red}\begin{smallmatrix}a\\b\end{smallmatrix}")]
    [InlineData(@"\textcolor{red}{\substack{a\\b}}", @"\textcolor{red}{\begin{smallmatrix}a\\b\end{smallmatrix}}")]
    [InlineData(@"\substack{\color{red}a\\b}", @"\begin{smallmatrix}\color{red}a\\b\end{smallmatrix}")]
    [InlineData(@"\substack{a\color{red}\\b}", @"\begin{smallmatrix}a\color{red}\\b\end{smallmatrix}")]
    [InlineData(@"\mathbf{\substack{a\\b}}", @"\mathbf{\begin{smallmatrix}a\\b\end{smallmatrix}}")]
    [InlineData(@"\left(\substack{a\\b}\right)", @"\left(\begin{smallmatrix}a\\b\end{smallmatrix}\right)")]
    [InlineData(@"\begin{matrix}\substack{a\\b}&c\end{matrix}", @"\begin{matrix}\begin{smallmatrix}a\\b\end{smallmatrix}&c\end{matrix}")]
    [InlineData(@"\begin{aligned}x&=\sum_{\substack{i\\j}}a\\y&=b\end{aligned}", @"\begin{aligned}x&=\sum_{\begin{smallmatrix}i\\j\end{smallmatrix}}a\\y&=b\end{aligned}", MathMode.Display)]
    [InlineData(@"\substack{a\\b}\tag{1}", @"\begin{smallmatrix}a\\b\end{smallmatrix}\tag{1}", MathMode.Display)]
    [InlineData(@"\sin\substack{a\\b}", @"\sin\begin{smallmatrix}a\\b\end{smallmatrix}")]
    [InlineData(@"\substack{a\\b}'", @"\begin{smallmatrix}a\\b\end{smallmatrix}'")]
    [InlineData(@"\substack{a\\b}^2", @"\begin{smallmatrix}a\\b\end{smallmatrix}^2")]
    [InlineData(@"{\substack{a\\b}}", @"{\begin{smallmatrix}a\\b\end{smallmatrix}}")]
    [InlineData(@"\displaystyle\substack{a\\b}", @"\displaystyle\begin{smallmatrix}a\\b\end{smallmatrix}")]
    [InlineData(@"\scriptstyle\substack{a\\b}", @"\scriptstyle\begin{smallmatrix}a\\b\end{smallmatrix}")]
    [InlineData(@"\substack{\displaystyle a\\b}", @"\begin{smallmatrix}\displaystyle a\\b\end{smallmatrix}")]
    [InlineData(@"\substack{\substack{a\\b}\\c}", @"\begin{smallmatrix}\begin{smallmatrix}a\\b\end{smallmatrix}\\c\end{smallmatrix}")]
    [InlineData(@"x_{\begin{subarray}{c}a\\b\end{subarray}}", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{\begin{subarray}{c}\end{subarray}}", @"x_{\substack{}}")]
    [InlineData(@"x_{\begin{subarray}{c}a\over b\end{subarray}}", @"x_{\substack{\frac ab}}")]
    [InlineData(@"x_{\begin{array}{@{}l@{}}a\\b\end{array}}", @"x_{\begin{subarray}{l}a\\b\end{subarray}}")]
    [InlineData(@"x_{\substack{a\\b}}", @"x_{\begin{matrix}a\\b\end{matrix}}")]
    public void StackLines(string source, string expected, MathMode mode = MathMode.Inline) =>
        Equivalent(source, expected, mode, LatexMacros.Empty);

    [Theory] // C3
    [InlineData(@"a\mspace{3mu}b", @"a\,b")]
    [InlineData(@"a\mspace{4mu}b", @"a\:b")]
    [InlineData(@"a\mspace{5mu}b", @"a\;b")]
    [InlineData(@"a\mspace{9mu}b", @"a\enspace b")]
    [InlineData(@"a\mspace{18mu}b", @"a\quad b")]
    [InlineData(@"a\mspace{36mu}b", @"a\qquad b")]
    [InlineData(@"a\mspace{0mu}b", "ab")]
    [InlineData(@"a\mspace{-3mu}b", @"a\!b")]
    [InlineData(@"a\mspace{-18mu}b", "ab")]
    [InlineData(@"a\mspace{3.0mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3,0mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3.mu}b", @"a\,b")]
    [InlineData(@"a\mspace{ 3 mu }b", @"a\,b")]
    [InlineData(@"a\mspace{3MU}b", @"a\,b")]
    [InlineData(@"a\mspace{3Mu}b", @"a\,b")]
    [InlineData(@"a\mspace{+3mu}b", @"a\,b")]
    [InlineData(@"a\mspace{- 3mu}b", "ab")]
    [InlineData(@"a\mspace{\thinmuskip}b", @"a\,b")]
    [InlineData(@"a\mspace{\medmuskip}b", @"a\:b")]
    [InlineData(@"a\mspace{\thickmuskip}b", @"a\;b")]
    [InlineData(@"a\mspace{-\thickmuskip}b", "ab")]
    [InlineData(@"a\mspace{6\thinmuskip}b", @"a\quad b")]
    [InlineData(@"a\mspace{3mu plus 1mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu minus 1mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu plus 1mu minus 2mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu plus 1fil}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu plus 1fill}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu plus 1filll}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu plus\thinmuskip}b", @"a\,b")]
    [InlineData(@"a\mspace{3muplus1mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu PLUS 1mu}b", @"a\,b")]
    [InlineData(@"a\mspace{3mu}{}b", @"a\,{}b")]
    [InlineData(@"\mspace{3mu}", @"\,")]
    [InlineData(@"x_{a\mspace{3mu}b}", @"x_{a\,b}")]
    [InlineData(@"\sin\mspace{3mu}x", @"\sin\,x")]
    [InlineData(@"\sin\mspace{-3mu}x", @"\sin\!x")]
    [InlineData(@"\sin\mspace{18mu}x", @"\sin\quad x")]
    [InlineData(@"\operatorname{a\mspace{3mu}b}", @"\operatorname{a\,b}")]
    [InlineData(@"\operatorname{a\mspace{-3mu}b}", @"\operatorname{a\!b}")]
    [InlineData(@"\mathrm{a\mspace{3mu}b}", @"\mathrm{a\,b}")]
    [InlineData(@"\color{red}a\mspace{3mu}b", @"\color{red}a\,b")]
    [InlineData(@"\begin{aligned}a&\mspace{18mu}b\end{aligned}", @"\begin{aligned}a&\quad b\end{aligned}", MathMode.Display)]
    [InlineData(@"a\mspace{3mu}\over b", @"a\,\over b")]
    [InlineData(@"\sqrt[\mspace{3mu}n]{x}", @"\sqrt[\,n]{x}")]
    [InlineData(@"\frac{\mspace{3mu}}{b}", @"\frac{\,}{b}")]
    [InlineData(@"\xrightarrow{\mspace{3mu}}", @"\xrightarrow{\,}")]
    [InlineData(@"a\mspace\thinmuskip b", @"a\,b")]
    [InlineData(@"\sin\mspace\thinmuskip x", @"\sin{\,x}")]
    [InlineData(@"a,\mspace{3mu}", @"a,\,")]
    [InlineData(@"ab: \mspace{3mu}=y", @"ab: \,=y")]
    [InlineData(@"a\mspace{3mu plus -1.2FILL minus + 2\medmuskip}b", @"a\,b")]
    [InlineData(@"a\mspace{,75\medmuskip}b", @"a\,b")]
    [InlineData(@"\text{a\mspace{3mu}b}", @"\text{a\textbackslash{}mspace\{3mu\}b}")]
    public void MathSpaces(string source, string expected, MathMode mode = MathMode.Inline) =>
        Equivalent(source, expected, mode, LatexMacros.Empty);

    [Theory] // C5
    [InlineData(@"a\thin b", @"a\,b")]
    [InlineData(@"a\sp{3mu}b", @"a\,b")]
    [InlineData(@"a\mspace{\w}b", @"a\,b")]
    [InlineData(@"a\sp\w b", @"a\,b")]
    [InlineData(@"\sum_{\mylim{i}{j}}a", @"\sum_{\substack{i\\j}}a")]
    [InlineData(@"\sum_{\st{i\\j}}a", @"\sum_{\substack{i\\j}}a")]
    [InlineData(@"\sum_{\substack{\row}}a", @"\sum_{\substack{i\\j}}a")]
    public void ExpandsMacrosBeforeParsing(string source, string expected) =>
        Equivalent(source, expected, MathMode.Inline, LatexMacros.Parse(Definitions));

    [Theory] // C6a
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void LeftAlignedColumn(MathMode mode)
    {
        static XElement Run(string text) => new(M + "r", new XElement(M + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), text));
        static XElement Value(string name, string value) => new(M + name, new XAttribute(M + "val", value));

        var properties = new XElement(M + "mcPr", Value("count", "1"), Value("mcJc", "left"));
        var matrix = new XElement(M + "m",
            new XElement(M + "mPr", new XElement(M + "mcs", new XElement(M + "mc", properties))),
            new XElement(M + "mr", new XElement(M + "e", Run("a"), Run("b"))),
            new XElement(M + "mr", new XElement(M + "e", Run("c"))));
        var box = new XElement(M + "box", new XElement(M + "e", new XElement(M + "argPr", Value("argSz", "-1")), matrix));
        const string stack = @"\begin{subarray}{l}ab\\c\end{subarray}";
        var math = Math(OmmlConverter.Convert(new LatexInput("x" + stack, mode)));
        Assert.Collection(math.Elements(), run => Assert.True(XNode.DeepEquals(Run("x"), run)),
            actual => Assert.True(XNode.DeepEquals(box, actual), actual.ToString()));

        var script = Math(OmmlConverter.Convert(new LatexInput("x_{" + stack + "}", mode)));
        var sub = Assert.Single(script.Descendants(M + "sub"));
        Assert.True(XNode.DeepEquals(matrix, Assert.Single(sub.Elements())), script.ToString());
        Assert.Empty(script.Descendants(M + "box"));
    }

    [Theory] // C7
    [InlineData(70, null, null)]
    [InlineData(85, 1066, 1804)]
    [InlineData(130, 1066, 1804)]
    [InlineData(300, 3302, 5588)]
    [InlineData(2000, 3302, 5588)]
    public void NestedStacks(int count, int? stackPosition, int? environmentPosition)
    {
        Check(@"\substack{a\\", "}", stackPosition);
        Check(@"\begin{subarray}{c}a\\", @"\end{subarray}", environmentPosition);
        Check(@"\begin{smallmatrix}a\\", @"\end{smallmatrix}", environmentPosition);
        Check(@"\substack ", "", 22, LatexErrorKind.MissingArgument, @"\substack");

        void Check(string start, string end, int? position, LatexErrorKind kind = LatexErrorKind.NestingLimit, string? detail = null)
        {
            var body = string.Concat(Enumerable.Repeat(start, count)) + "b" + string.Concat(Enumerable.Repeat(end, count));
            var input = new LatexInput("x_{" + body + "}", MathMode.Inline);
            if (position is null) OmmlConverter.Convert(input);
            else
            {
                var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input));
                Assert.Equal((kind, position.Value, detail), (error.Kind, error.Position, error.Detail));
            }
        }
    }

    private static void Error(System.Action convert, LatexErrorKind kind, int position, string? detail)
    {
        var error = Assert.Throws<LatexConversionException>(convert);
        Assert.Equal((kind, position, detail), (error.Kind, error.Position, error.Detail));
    }

    [Theory] // C2, C4
    [InlineData(@"x_{\substack}", LatexErrorKind.MissingArgument, 12, @"\substack")]
    [InlineData(@"x_{\substack{a&b}}", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"x_{\substack{a{b\\c}}}", LatexErrorKind.MisplacedToken, 16)]
    [InlineData(@"\substack{a\end{matrix}}", LatexErrorKind.UnbalancedGroup, 11)]
    [InlineData(@"\substack{a\right)}", LatexErrorKind.UnbalancedGroup, 11)]
    [InlineData(@"\substack{a", LatexErrorKind.UnbalancedGroup, 10)]
    [InlineData(@"\substack{a}}", LatexErrorKind.UnbalancedGroup, 12)]
    [InlineData(@"x_{\begin{subarray}{r}a\end{subarray}}", LatexErrorKind.UnsupportedEnvironment, 3, "subarray{r}")]
    [InlineData(@"x_{\begin{subarray}{cc}a\end{subarray}}", LatexErrorKind.UnsupportedEnvironment, 3, "subarray{cc}")]
    [InlineData(@"x_{\begin{subarray}{}a\end{subarray}}", LatexErrorKind.UnsupportedEnvironment, 3, "subarray{}")]
    [InlineData(@"x_{\begin{subarray}{@{}l}a\end{subarray}}", LatexErrorKind.UnsupportedEnvironment, 3, "subarray{@{}l}")]
    [InlineData(@"x_{\begin{subarray}{|l}a\end{subarray}}", LatexErrorKind.UnsupportedEnvironment, 3, "subarray{|l}")]
    [InlineData(@"x_{\begin{subarray}a\end{subarray}}", LatexErrorKind.MissingArgument, 19, @"\begin")]
    [InlineData(@"x_{\begin{subarray}{c}a&b\end{subarray}}", LatexErrorKind.MisplacedToken, 23)]
    [InlineData(@"x_{\begin{subarray}[t]{c}a\end{subarray}}", LatexErrorKind.MissingArgument, 19, @"\begin")]
    [InlineData(@"x_{\begin{subarray}{c}a\\b\end{smallmatrix}}", LatexErrorKind.UnbalancedGroup, 43)]
    [InlineData(@"a\mspace{--3mu}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{\THINMUSKIP}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{\muskip0}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3mu plus 1fillll}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3mu plus 1pt}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3mu minus 1mu plus 1mu}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3pt}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3em}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{mu}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{ }b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3 m u}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace{3mu 4mu}b", LatexErrorKind.MisplacedToken, 9)]
    [InlineData(@"a\mspace3mub", LatexErrorKind.MisplacedToken, 8)]
    [InlineData(@"a\mspace{3mu", LatexErrorKind.UnbalancedGroup, 12)]
    [InlineData(@"a\mspace", LatexErrorKind.MissingArgument, 8, @"\mspace")]
    [InlineData(@"a\thinmuskip b", LatexErrorKind.UnsupportedCommand, 1, @"\thinmuskip")]
    [InlineData(@"a\medmuskip b", LatexErrorKind.UnsupportedCommand, 1, @"\medmuskip")]
    [InlineData(@"a\thickmuskip b", LatexErrorKind.UnsupportedCommand, 1, @"\thickmuskip")]
    [InlineData(@"x_{\begin{subarray}{ r }a\end{subarray}}", LatexErrorKind.UnsupportedEnvironment, 3, "subarray{ r }")]
    public void BothModesRejectInvalidInput(string source, LatexErrorKind kind, int position, string? detail = null)
    {
        var input = new LatexInput(source, MathMode.Inline);
        Error(() => OmmlConverter.Convert(input), kind, position, detail);
        Error(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty), kind, position, detail);
    }

    private static void Entry(Approximation entry, string command, string replacement = "",
        ApproximationKind kind = ApproximationKind.Replacement, string? original = null) =>
        Assert.Equal((command, original ?? command, replacement, kind), (entry.Command, entry.Original, entry.Replacement, entry.Kind));

    [Theory] // C1, C2
    [InlineData(@"x_{y_{\substack{a\\b}}}", 6, @"x_{y_{\begin{smallmatrix}a\\b\end{smallmatrix}}}")]
    [InlineData(@"x_{\scriptscriptstyle\substack{a\\b}}", 21, @"x_{\scriptscriptstyle\begin{smallmatrix}a\\b\end{smallmatrix}}")]
    [InlineData(@"\substack{\frac ab\\c}", 0, @"\begin{smallmatrix}\frac ab\\c\end{smallmatrix}", MathMode.Display)]
    [InlineData(@"\substack{\sum_i a\\c}", 0, @"\begin{smallmatrix}\sum_i a\\c\end{smallmatrix}", MathMode.Display)]
    [InlineData(@"x_{y_{\begin{subarray}{c}a\end{subarray}}}", 6, @"x_{y_{\begin{smallmatrix}a\end{smallmatrix}}}")]
    [InlineData(@"x_{y_{\begin{subarray}{l}a\\b\end{subarray}}}", 6, null)]
    [InlineData(@"\begin{subarray}{l}\frac ab\\c\end{subarray}", 0, null, MathMode.Display)]
    public void ApproximatesStackStyle(string source, int position, string? reference, MathMode mode = MathMode.Inline)
    {
        var input = new LatexInput(source, mode);
        var environment = source.Contains(@"\begin{subarray}");
        var kind = environment ? LatexErrorKind.UnsupportedEnvironment : LatexErrorKind.UnsupportedCommand;
        Error(() => OmmlConverter.Convert(input), kind, position, environment ? "subarray" : @"\substack");
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Entry(Assert.Single(result.Approximations), environment ? @"\begin{subarray}" : @"\substack",
            kind: mode == MathMode.Display ? ApproximationKind.StyleSizeOnly : ApproximationKind.StyleNotApplied);
        if (reference is null) return;
        var baseline = new LatexInput(reference, mode);
        Error(() => OmmlConverter.Convert(baseline), LatexErrorKind.UnsupportedEnvironment, position, "smallmatrix");
        SameMath(OmmlConverter.ConvertApproximately(baseline, LatexMacros.Empty).Paragraph, result.Paragraph);
    }

    [Theory] // C2
    [InlineData(@"x_{\substack{a\\[2pt]b}}", 14, @"\\[2pt]", @"x_{\substack{a\\b}}")]
    [InlineData(@"x_{\substack{[a]\\[b]}}", 16, @"\\[b]", @"x_{\substack{[a]}}")]
    public void DropsRowSpacing(string source, int position, string detail, string expected)
    {
        var input = new LatexInput(source, MathMode.Inline);
        Error(() => OmmlConverter.Convert(input), LatexErrorKind.UnsupportedCommand, position, detail);
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Entry(Assert.Single(result.Approximations), @"\\", @"\\", original: @"\\" + "[\u2026]");
        SameMath(OmmlConverter.Convert(new LatexInput(expected, MathMode.Inline)), result.Paragraph);
    }

    [Theory] // C2
    [InlineData(@"x_{y_{\substack{a\\b}}}\mspace{2mu}", MathMode.Inline, 23)]
    [InlineData(@"\substack{a\\b}\mspace{2mu}\begin{subarray}{l}\frac ab\end{subarray}", MathMode.Display, 15)]
    public void ReadingErrorPrecedesStyleErrorButApproximationsFollowSourceOrder(string source, MathMode mode, int position)
    {
        var input = new LatexInput(source, mode);
        Error(() => OmmlConverter.Convert(input), LatexErrorKind.UnsupportedCommand, position, @"\mspace");
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        if (mode == MathMode.Inline)
            Assert.Collection(result.Approximations,
                a => Entry(a, @"\substack", kind: ApproximationKind.StyleNotApplied), a => Entry(a, @"\mspace{2mu}", @"\,"));
        else
            Assert.Collection(result.Approximations,
                a => Entry(a, @"\mspace{2mu}", @"\,"), a => Entry(a, @"\begin{subarray}", kind: ApproximationKind.StyleSizeOnly));
    }

    [Theory] // C4, C5
    [InlineData(@"a\mspace{2mu}b", @"a\,b", @"\mspace{2mu}", @"\,")]
    [InlineData(@"a\mspace{1mu}b", "ab", @"\mspace{1mu}", "")]
    [InlineData(@"a\mspace{1.5mu}b", "ab", @"\mspace{1.5mu}", "")]
    [InlineData(@"a\mspace{1.6mu}b", @"a\,b", @"\mspace{1.6mu}", @"\,")]
    [InlineData(@"a\mspace{6mu}b", @"a\;b", @"\mspace{6mu}", @"\;")]
    [InlineData(@"a\mspace{7mu}b", @"a\;b", @"\mspace{7mu}", @"\;")]
    [InlineData(@"a\mspace{8mu}b", @"a\enspace b", @"\mspace{8mu}", @"\enspace")]
    [InlineData(@"a\mspace{13.5mu}b", @"a\enspace b", @"\mspace{13.5mu}", @"\enspace")]
    [InlineData(@"a\mspace{27mu}b", @"a\quad b", @"\mspace{27mu}", @"\quad")]
    [InlineData(@"a\mspace{100mu}b", @"a\qquad b", @"\mspace{100mu}", @"\qquad")]
    [InlineData(@"a\mspace{.5mu}b", "ab", @"\mspace{.5mu}", "")]
    [InlineData(@"a\mspace{2\thinmuskip}b", @"a\;b", @"\mspace{2\thinmuskip}", @"\;")]
    [InlineData(@"a\mspace{1.5\thinmuskip}b", @"a\:b", @"\mspace{1.5\thinmuskip}", @"\:")]
    [InlineData(@"x_{a\mspace{2mu}b}", @"x_{a\,b}", @"\mspace{2mu}", @"\,", 4)]
    [InlineData(@"\sin\mspace{2mu}x", @"\sin\,x", @"\mspace{2mu}", @"\,", 4)]
    [InlineData(@"a\mspace{ 2mu }b", @"a\,b", @"\mspace{2mu}", @"\,")]
    [InlineData(@"a\mspace{2mu}b\mspace{ 2mu }c", @"a\,b\,c", @"\mspace{2mu}", @"\,")]
    [InlineData(@"a\sp{2mu}b", @"a\,b", @"\mspace{2mu}", @"\,", 1, Definitions)]
    [InlineData(@"a\mspace{1.5000000000000000000001mu}b", @"a\,b", @"\mspace{1.5000000000000000000001mu}", @"\,")]
    public void ApproximatesWidth(string source, string expected, string command, string replacement, int position = 1, string definitions = "")
    {
        var input = new LatexInput(source, MathMode.Inline);
        var macros = LatexMacros.Parse(definitions);
        Error(() => OmmlConverter.Convert(input, macros), LatexErrorKind.UnsupportedCommand, position, @"\mspace");
        var result = OmmlConverter.ConvertApproximately(input, macros);
        Entry(Assert.Single(result.Approximations), command, replacement);
        SameMath(OmmlConverter.Convert(new LatexInput(expected, MathMode.Inline)), result.Paragraph);
    }

    [Fact] // C4
    public void ListsEachWidthOnceInSourceOrder()
    {
        var input = new LatexInput(@"a\mspace{2mu}b\mspace{2mu}c\mspace{7mu}d\mspace{1mu}e", MathMode.Inline);
        Error(() => OmmlConverter.Convert(input), LatexErrorKind.UnsupportedCommand, 1, @"\mspace");
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Collection(result.Approximations,
            a => Entry(a, @"\mspace{2mu}", @"\,"), a => Entry(a, @"\mspace{7mu}", @"\;"), a => Entry(a, @"\mspace{1mu}"));
        SameMath(OmmlConverter.Convert(new LatexInput(@"a\,b\,c\;de", MathMode.Inline)), result.Paragraph);
    }
}
