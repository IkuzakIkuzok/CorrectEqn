using System;
using System.Linq;
using System.Threading.Tasks;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class ConversionTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static XElement Convert(string body, MathMode mode = MathMode.Inline) => OmmlConverter.Convert(new LatexInput(body, mode));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));
    private static XElement One(XElement element, string name) => Assert.Single(element.Descendants(M + name));
    private static void Value(XElement element, string name, string value) => Assert.Equal(value, (string?)One(element, name).Attribute(M + "val"));

    [Theory]
    [InlineData("$x+1$", false, "x+1", MathMode.Inline)] // A1
    [InlineData(@"\[ E=mc^2 \]", true, " E=mc^2 ", MathMode.Display)] // A2
    [InlineData("$$a$$", true, "a", MathMode.Display)]
    [InlineData(@"\(a\)", false, "a", MathMode.Inline)]
    [InlineData("a+b", true, "a+b", MathMode.Display)] // A3
    [InlineData("a+b", false, "a+b", MathMode.Inline)]
    [InlineData(@"\begin{align}a&=b\end{align}", true, @"\begin{align}a&=b\end{align}", MathMode.Display)] // A4
    [InlineData(@"\begin{alignat*}{2}a&=b\end{alignat*}", true, @"\begin{alignat*}{2}a&=b\end{alignat*}", MathMode.Display)]
    [InlineData(@"\begin{flalign}a&=b\end{flalign}", true, @"\begin{flalign}a&=b\end{flalign}", MathMode.Display)]
    [InlineData(@"\begin{xxalignat}{1}a&=b\end{xxalignat}", true, @"\begin{xxalignat}{1}a&=b\end{xxalignat}", MathMode.Display)]
    [InlineData(" \n $x$ \n", true, "x", MathMode.Inline)]
    public void ReaderSelectsModeAndBody(string source, bool whole, string body, MathMode mode)
    {
        var input = LatexInputReader.Read(source, whole);
        Assert.Equal(body, input.Body);
        Assert.Equal(mode, input.Mode);
    }

    [Theory]
    [InlineData("$$a$$", false, LatexErrorKind.DisplayRequiresWholeParagraph)] // A5
    [InlineData(@"\begin{align}a\end{align}", false, LatexErrorKind.DisplayRequiresWholeParagraph)]
    [InlineData(@"\begin{alignat*}{2}a&=b\end{alignat*}", false, LatexErrorKind.DisplayRequiresWholeParagraph, 0)]
    [InlineData(@"\begin{flalign}a&=b\end{flalign}", false, LatexErrorKind.DisplayRequiresWholeParagraph, 0)]
    [InlineData(@"\begin{xxalignat}{1}a&=b\end{xxalignat}", false, LatexErrorKind.DisplayRequiresWholeParagraph, 0)]
    [InlineData("  ", true, LatexErrorKind.Empty)] // A6
    [InlineData("$ $", true, LatexErrorKind.Empty)]
    public void ReaderRejectsInvalidSelection(string source, bool whole, LatexErrorKind kind, int? position = null)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexInputReader.Read(source, whole));
        Assert.Equal(kind, error.Kind);
        Assert.InRange(error.Position, 0, source.Length);
        if (position.HasValue) Assert.Equal(position.Value, error.Position);
    }

    [Fact] // A7
    public void ModesHaveExactlyOneMathContainer()
    {
        var inline = Convert("x");
        Assert.Equal(W + "p", inline.Name);
        Assert.Equal(M + "oMath", Assert.Single(inline.Elements()).Name);
        Assert.Empty(inline.Descendants(M + "oMathPara"));
        var display = Convert("x", MathMode.Display);
        Assert.Equal(W + "p", display.Name);
        var container = Assert.Single(display.Elements());
        Assert.Equal(M + "oMathPara", container.Name);
        Assert.Equal(M + "oMath", Assert.Single(container.Elements()).Name);
    }

    [Theory] // A8, A9
    [InlineData(@"\frac{a}{b+c}", "a", "b+c")]
    [InlineData(@"\frac12", "1", "2")]
    [InlineData(@"\dfrac12", "1", "2")]
    [InlineData(@"\tfrac12", "1", "2")]
    public void FractionsHaveNumeratorAndDenominator(string source, string numerator, string denominator)
    {
        var fraction = One(Convert(source, source.StartsWith(@"\dfrac") ? MathMode.Display : MathMode.Inline), "f");
        Assert.Equal(numerator, Text(fraction.Element(M + "num")!));
        Assert.Equal(denominator, Text(fraction.Element(M + "den")!));
    }

    [Fact] // A10
    public void RadicalsRepresentOptionalDegree()
    {
        var square = One(Convert(@"\sqrt{x}"), "rad");
        Value(square, "degHide", "1");
        Assert.Equal("x", Text(square.Element(M + "e")!));
        var cube = One(Convert(@"\sqrt[3]{x}"), "rad");
        Assert.Equal("3", Text(cube.Element(M + "deg")!));
        Assert.Equal("x", Text(cube.Element(M + "e")!));
    }

    [Theory] // A11
    [InlineData("x^2", "sSup", null, "2")]
    [InlineData("x_i", "sSub", "i", null)]
    [InlineData("x_i^2", "sSubSup", "i", "2")]
    [InlineData("x^2_i", "sSubSup", "i", "2")]
    public void ScriptsHaveExpectedBaseAndSlots(string source, string name, string? sub, string? sup)
    {
        var script = One(Convert(source), name);
        Assert.Equal("x", Text(script.Element(M + "e")!));
        Assert.Equal(sub, script.Element(M + "sub") is XElement lower ? Text(lower) : null);
        Assert.Equal(sup, script.Element(M + "sup") is XElement upper ? Text(upper) : null);
    }

    [Theory] // A11
    [InlineData("{}^{14}C", "14", "C")]
    [InlineData("^2", "2", "")]
    public void MissingBaseIsEmpty(string source, string exponent, string following)
    {
        var math = One(Convert(source), "oMath");
        var script = One(math, "sSup");
        Assert.Empty(script.Element(M + "e")!.Elements());
        Assert.Equal(exponent, Text(script.Element(M + "sup")!));
        Assert.Equal(following, string.Concat(script.ElementsAfterSelf().Select(Text)));
    }

    [Fact] // A12
    public void GroupedScriptsNest()
    {
        var outer = One(Convert("x^{a^b}"), "oMath").Element(M + "sSup")!;
        Assert.Equal("x", Text(outer.Element(M + "e")!));
        var inner = outer.Element(M + "sup")!.Element(M + "sSup")!;
        Assert.Equal("a", Text(inner.Element(M + "e")!));
        Assert.Equal("b", Text(inner.Element(M + "sup")!));
    }

    [Fact] // A13
    public void SumOwnsLimitsAndOperand()
    {
        var sum = One(Convert(@"\sum_{i=1}^{n} a_i"), "nary");
        Value(sum, "chr", "∑");
        Value(sum, "limLoc", "undOvr");
        Assert.Equal("i=1", Text(sum.Element(M + "sub")!));
        Assert.Equal("n", Text(sum.Element(M + "sup")!));
        var operand = One(sum.Element(M + "e")!, "sSub");
        Assert.Equal("a", Text(operand.Element(M + "e")!));
        Assert.Equal("i", Text(operand.Element(M + "sub")!));
    }

    [Fact] // A14
    public void IntegralOwnsProductAndHidesAbsentLimits()
    {
        var integral = One(Convert(@"\int_0^1 f(x)\,dx"), "nary");
        Value(integral, "chr", "∫");
        Value(integral, "limLoc", "subSup");
        Assert.Equal("0", Text(integral.Element(M + "sub")!));
        Assert.Equal("1", Text(integral.Element(M + "sup")!));
        Assert.Equal("f(x)\u2009dx", Text(integral.Element(M + "e")!));
        var bare = One(Convert(@"\int f"), "nary");
        Value(bare, "subHide", "1");
        Value(bare, "supHide", "1");
        Assert.Equal("f", Text(bare.Element(M + "e")!));
    }

    [Theory] // A15
    [InlineData(@"\sum\nolimits_i x", "subSup")]
    [InlineData(@"\int\limits_0^1 x", "undOvr")]
    public void ExplicitLimitPlacementWins(string source, string location) => Value(One(Convert(source), "nary"), "limLoc", location);

    [Theory] // A16
    [InlineData(@"\sin x", "sin", "x")]
    [InlineData(@"\operatorname{tr} A", "tr", "A")]
    public void FunctionsHaveUprightNameAndOperand(string source, string name, string operand)
    {
        var function = One(Convert(source), "func");
        Assert.Equal(name, Text(function.Element(M + "fName")!));
        Value(function.Element(M + "fName")!, "sty", "p");
        Assert.Equal(operand, Text(function.Element(M + "e")!));
    }

    [Fact] // A17
    public void LimitHasLowerNameLimit()
    {
        var function = One(Convert(@"\lim_{x\to 0} f(x)", MathMode.Display), "func");
        var limit = function.Element(M + "fName")!.Element(M + "limLow")!;
        Assert.Equal("lim", Text(limit.Element(M + "e")!));
        Assert.Equal("x→0", Text(limit.Element(M + "lim")!));
    }

    [Theory] // A18
    [InlineData(@"\left( \frac{a}{b} \right)", "(", ")", null, 1)]
    [InlineData(@"\left. x \right\vert", "", "|", null, 1)]
    [InlineData(@"\left\langle a \middle\vert b \right\rangle", "⟨", "⟩", "|", 2)]
    public void DelimitersHaveExpectedPropertiesAndEntries(string source, string begin, string end, string? separator, int entries)
    {
        var delimiter = One(Convert(source), "d");
        Value(delimiter, "begChr", begin);
        Value(delimiter, "endChr", end);
        Assert.Equal(entries, delimiter.Elements(M + "e").Count());
        if (separator is not null) Value(delimiter, "sepChr", separator);
        if (source.Contains("frac")) Assert.NotNull(One(delimiter, "f"));
    }

    [Theory] // A19, A42
    [InlineData(@"\alpha+\Omega", "α+Ω")]
    [InlineData(@"a\leq b", "a≤b")]
    [InlineData(@"x\to\infty", "x→∞")]
    [InlineData(@"a\neq b", "a≠b")]
    [InlineData("3-2", "3−2")]
    [InlineData("a % comment\n + b", "a+b")]
    [InlineData("123.45", "123.45")]
    [InlineData("x'*x''", "x′∗x″")]
    [InlineData("α→日本語", "α→日本語")]
    [InlineData(@"\epsilon\varepsilon\phi\varphi\setminus\bullet", "ϵεϕφ∖•")]
    [InlineData(@"\,\:\;\!\quad\qquad\ ~", "\u2009\u205f\u2004\u2003\u2003\u2003 \u00a0")]
    [InlineData(@"\bigl(\Bigm|\Biggr)", "(|)")]
    [InlineData(@"\displaystyle a\textstyle\label{test}", "a")]
    public void CharactersAreMapped(string source, string expected) => Assert.Equal(expected, Text(Convert(source)));

    [Theory] // A20
    [InlineData(@"\hat{x}", "\u0302")]
    [InlineData(@"\vec{v}", "\u20d7")]
    [InlineData(@"\bar{x}", "\u0305")]
    [InlineData(@"\dot{x}", "\u0307")]
    public void AccentsUseCombiningCharacters(string source, string character) => Value(One(Convert(source), "acc"), "chr", character);

    [Fact] // A21
    public void BarsBracesAndOversetsHaveRequiredStructure()
    {
        var bar = One(Convert(@"\overline{AB}"), "bar");
        Value(bar, "pos", "top");
        Assert.Equal("AB", Text(bar.Element(M + "e")!));
        var lower = One(Convert(@"\underbrace{a+b}_{n}"), "limLow");
        Value(One(lower.Element(M + "e")!, "groupChr"), "chr", "⏟");
        Assert.Equal("n", Text(lower.Element(M + "lim")!));
        var upper = One(Convert(@"\overset{!}{=}"), "limUpp");
        Assert.Equal("!", Text(upper.Element(M + "lim")!));
        Assert.Equal("=", Text(upper.Element(M + "e")!));
    }

    [Theory] // A22
    [InlineData(@"\mathbb{R}", "scr", "double-struck")]
    [InlineData(@"\mathcal{L}", "scr", "script")]
    [InlineData(@"\mathbf{v}", "sty", "b")]
    public void MathAlphabetPropertiesAreOnRuns(string source, string property, string value) => Value(One(Convert(source), "rPr"), property, value);

    [Fact] // A22
    public void StyleDoesNotLeakBeyondGroup()
    {
        var runs = Convert(@"\mathrm{d}x").Descendants(M + "r").ToArray();
        Value(runs[0], "sty", "p");
        Assert.Equal("d", Text(runs[0]));
        Assert.Equal("x", Text(runs[1]));
        Assert.Empty(runs[1].Descendants(M + "sty"));
    }

    [Theory] // A23
    [InlineData(@"\text{速度 } v", "速度 ")]
    [InlineData(@"\textrm{ a  b } v", " a  b ")]
    [InlineData(@"\mbox{a%$\alpha{b}} v", @"a%$\alpha{b}")]
    public void TextIsVerbatimNormalText(string source, string expected)
    {
        var runs = Convert(source).Descendants(M + "r").ToArray();
        Assert.Equal(2, runs.Length);
        Assert.NotNull(One(runs[0], "rPr").Element(M + "nor"));
        Assert.Equal(expected, Text(runs[0]));
        Assert.Equal("preserve", (string?)One(runs[0], "t").Attribute(XNamespace.Xml + "space"));
        Assert.Equal("v", Text(runs[1]));
    }

    [Theory] // A24, A25
    [InlineData("pmatrix", "(", ")")]
    [InlineData("bmatrix", "[", "]")]
    [InlineData("vmatrix", "|", "|")]
    [InlineData("Vmatrix", "‖", "‖")]
    [InlineData("Bmatrix", "{", "}")]
    [InlineData("matrix", null, null)]
    public void MatricesHaveRowsCellsAndOptionalDelimiters(string name, string? begin, string? end)
    {
        var xml = Convert(@"\begin{" + name + @"}1&2\\3&4\end{" + name + "}");
        var matrix = One(xml, "m");
        var rows = matrix.Elements(M + "mr").ToArray();
        Assert.Equal(2, rows.Length);
        Assert.All(rows, row => Assert.Equal(2, row.Elements(M + "e").Count()));
        Assert.Equal(["1", "2", "3", "4"], rows.SelectMany(r => r.Elements(M + "e")).Select(Text));
        if (begin is null) Assert.Empty(xml.Descendants(M + "d"));
        else { Value(One(xml, "d"), "begChr", begin); Value(One(xml, "d"), "endChr", end!); }
    }

    [Theory] // A26
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void CasesUseOpenBraceAndLeftAlignedMatrix(MathMode mode)
    {
        var xml = Convert(@"f(x)=\begin{cases}1 & x>0\\0 & \text{otherwise}\end{cases}", mode);
        var delimiter = One(xml, "d");
        Value(delimiter, "begChr", "{");
        Value(delimiter, "endChr", "");
        var matrix = Assert.Single(Assert.Single(delimiter.Elements(M + "e")).Elements());
        Assert.Equal(M + "m", matrix.Name);
        var rows = matrix.Elements(M + "mr").ToArray();
        Assert.Equal(2, rows.Length);
        Assert.Equal(["1", "x>0"], rows[0].Elements(M + "e").Select(Text));
        Assert.Equal(["0", "otherwise"], rows[1].Elements(M + "e").Select(Text));
        var properties = matrix.Element(M + "mPr")!.Element(M + "mcs")!.Element(M + "mc")!.Element(M + "mcPr")!;
        Value(properties, "count", "2");
        Value(properties, "mcJc", "left");
        Assert.Empty(xml.Descendants(M + "eqArr"));
        Assert.DoesNotContain(xml.Descendants(M + "t"), text => text.Value == "&");
        Assert.Empty(xml.Descendants(M + "aln"));
    }

    [Theory] // A26
    [InlineData(@"a\\b&c", "a", "", "b", "c")]
    [InlineData(@"a&b\\c", "a", "b", "c", "")]
    [InlineData(@"a\\b&c\\", "a", "", "b", "c")]
    public void CasesPadRowsToWidestRow(string body, string first, string second, string third, string fourth)
    {
        var xml = Convert(@"\begin{cases}" + body + @"\end{cases}");
        var rows = One(xml, "m").Elements(M + "mr").ToArray();
        Assert.Equal(2, rows.Length);
        Assert.All(rows, row => Assert.Equal(2, row.Elements(M + "e").Count()));
        var cells = rows.SelectMany(row => row.Elements(M + "e")).ToArray();
        Assert.Equal([first, second, third, fourth], cells.Select(Text));
        Assert.All(cells.Where(cell => Text(cell) == ""), cell => Assert.Empty(cell.Nodes()));
        Value(One(xml, "mcPr"), "count", "2");
        Value(One(xml, "mcPr"), "mcJc", "left");
        Assert.Empty(xml.Descendants(M + "eqArr"));
        Assert.DoesNotContain(xml.Descendants(M + "t"), text => text.Value == "&");
        Assert.Empty(xml.Descendants(M + "aln"));
    }

    [Fact] // A27
    public void AlignHasOneAlignmentRunPerRow()
    {
        var xml = Convert(@"\begin{align*}a&=b+c\\&=d\end{align*}", MathMode.Display);
        var rows = One(xml, "eqArr").Elements(M + "e").ToArray();
        Assert.Equal(2, rows.Length);
        Assert.Equal(["a&=b+c", "&=d"], rows.Select(Text));
        Assert.All(rows, row => Assert.Single(row.Descendants(M + "t"), text => text.Value == "&"));
        Assert.Empty(xml.Descendants(M + "aln"));
    }

    [Fact] // A28
    public void TrailingRowSeparatorDoesNotCreateRow()
    {
        var array = One(Convert(@"\begin{gather*}a\\b\\\end{gather*}", MathMode.Display), "eqArr");
        Assert.Equal(["a", "b"], array.Elements(M + "e").Select(Text));
    }

    [Fact] // A29
    public void AlignedWorksInline()
    {
        var math = Convert(@"\begin{aligned}a&=b\end{aligned}").Element(M + "oMath")!;
        Assert.Equal("a&=b", Text(One(math, "eqArr")));
        Assert.Single(math.Descendants(M + "t"), text => text.Value == "&");
        Assert.Empty(math.Descendants(M + "aln"));
    }

    [Theory]
    [InlineData("align")]
    [InlineData("align*")]
    [InlineData("aligned")]
    [InlineData("split")]
    public void AlignmentRunsPreservePositionsAndSeparateNumbers(string environment)
    {
        var xml = Convert(@"\begin{" + environment + @"}&12&34&&56&\end{" + environment + "}", MathMode.Display);
        var row = Assert.Single(One(xml, "eqArr").Elements(M + "e"));
        var content = row.Elements().TakeWhile(run => Text(run) != "#").ToArray();
        string[] expected = environment == "split"
            ? ["&", "12", "&", "34", "&", "&", "56", "&"]
            : ["&", "12", "\u2003", "&", "34", "&", "\u2003", "&", "56", "&"];
        Assert.Equal(expected, content.Select(Text));
        Assert.All(content, run =>
        {
            Assert.Equal(M + "r", run.Name);
            Assert.Equal(M + "t", Assert.Single(run.Elements()).Name);
        });
        Assert.Empty(xml.Descendants(M + "aln"));
    }

    [Fact] // A30
    public void ExplicitTagEndsRowWithoutField()
    {
        var xml = Convert(@"E=mc^2 \tag{1.2}", MathMode.Display);
        var row = Assert.Single(One(xml, "eqArr").Elements(M + "e"));
        var suffix = row.Elements().Reverse().Take(4).Reverse().ToArray();
        Assert.Equal(["#", "(", "1.2", ")"], suffix.Select(Text));
        Assert.Single(suffix[2].Elements(M + "rPr").Elements(M + "nor"));
        Assert.Empty(xml.Descendants(W + "fldSimple"));
        Assert.Empty(xml.Descendants(W + "instrText"));
    }

    [Fact] // A31
    public void AutomaticNumberHasExactComplexFieldRunSequence()
    {
        var xml = Convert(@"\begin{equation}a\end{equation}", MathMode.Display);
        var row = Assert.Single(One(xml, "eqArr").Elements(M + "e"));
        var suffix = row.Elements().SkipWhile(r => Text(r) != "#").ToArray();
        Assert.Equal(8, suffix.Length);
        Assert.All(suffix, run => Assert.Equal(M + "r", run.Name));
        Assert.Equal("(", Text(suffix[1]));
        Assert.Equal("begin", (string?)suffix[2].Element(W + "fldChar")!.Attribute(W + "fldCharType"));
        Assert.Equal(@" SEQ Equation \* ARABIC ", suffix[3].Element(W + "instrText")!.Value);
        Assert.Equal("preserve", (string?)suffix[3].Element(W + "instrText")!.Attribute(XNamespace.Xml + "space"));
        Assert.Equal("separate", (string?)suffix[4].Element(W + "fldChar")!.Attribute(W + "fldCharType"));
        Assert.Equal("1", Text(suffix[5]));
        Assert.Equal("end", (string?)suffix[6].Element(W + "fldChar")!.Attribute(W + "fldCharType"));
        Assert.Equal(")", Text(suffix[7]));
    }

    [Fact] // A32
    public void NumberingIsPerRowWithSuppressionAndStarTag()
    {
        var rows = One(Convert(@"\begin{align}a\\b\notag\\c\tag*{★}\end{align}", MathMode.Display), "eqArr").Elements(M + "e").ToArray();
        Assert.Equal(3, rows.Length);
        Assert.Single(rows[0].Descendants(W + "instrText"));
        Assert.Equal("b", Text(rows[1]));
        Assert.Empty(rows[1].Descendants(W + "instrText"));
        Assert.Equal("c#★", Text(rows[2]));
        Assert.Empty(rows[2].Descendants(W + "instrText"));
    }

    [Theory] // A33
    [InlineData(@"\begin{equation*}a\end{equation*}")]
    [InlineData(@"\[a\]")]
    [InlineData(@"\begin{equation}a\nonumber\end{equation}")]
    public void UnnumberedDisplayHasNoNumber(string source)
    {
        var xml = OmmlConverter.Convert(LatexInputReader.Read(source, true));
        Assert.Equal("a", Text(xml));
        Assert.Empty(xml.Descendants(W + "instrText"));
    }

    [Theory] // A33b
    [InlineData(@"E=mc^2 \tag{1}")]
    [InlineData(@"a\tag*{X}")]
    [InlineData(@"\begin{equation}a\end{equation}")]
    [InlineData(@"\begin{align}a&=b\\&=c\notag\end{align}")]
    [InlineData(@"\begin{gather}a\notag\\b\end{gather}")]
    [InlineData(@"\begin{align*}a&=b\tag{1}\end{align*}")]
    public void NumberedArraysStartWithMaximumDistanceProperty(string source)
    {
        var array = One(Convert(source, MathMode.Display), "eqArr");
        var properties = Assert.Single(array.Elements(M + "eqArrPr"));
        Assert.Same(properties, array.Elements().First());
        var maximumDistance = Assert.Single(properties.Elements());
        Assert.Equal(M + "maxDist", maximumDistance.Name);
        Assert.Equal("1", (string?)maximumDistance.Attribute(M + "val"));
    }

    [Theory] // A33b
    [InlineData(@"\begin{align*}a&=b\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{aligned}a&=b\end{aligned}", MathMode.Inline)]
    [InlineData(@"\begin{gather*}a\\b\end{gather*}", MathMode.Display)]
    [InlineData(@"\begin{split}a&=b\end{split}", MathMode.Inline)]
    [InlineData(@"\begin{align}a\notag\\b\nonumber\end{align}", MathMode.Display)]
    [InlineData(@"\begin{gather}a\nonumber\end{gather}", MathMode.Display)]
    public void UnnumberedArraysHaveNoArrayProperties(string source, MathMode mode)
    {
        var array = One(Convert(source, mode), "eqArr");
        Assert.Empty(array.Descendants(M + "eqArrPr"));
    }

    [Theory] // A34-A41
    [InlineData(@"a \tag{1}", LatexErrorKind.MisplacedToken, null, 2)]
    [InlineData(@"\begin{align}a\end{align}", LatexErrorKind.MisplacedToken, null, 0)]
    [InlineData(@"\foo{x}", LatexErrorKind.UnsupportedCommand, @"\foo", 0)]
    [InlineData(@"\begin{multline}a\end{multline}", LatexErrorKind.UnsupportedEnvironment, "multline", 0)]
    [InlineData(@"\frac{a", LatexErrorKind.UnbalancedGroup, null, -1)]
    [InlineData("a}", LatexErrorKind.UnbalancedGroup, null, 1)]
    [InlineData(@"\begin{pmatrix}a\end{bmatrix}", LatexErrorKind.UnbalancedGroup, null, -1)]
    [InlineData(@"\left( a", LatexErrorKind.UnbalancedGroup, null, -1)]
    [InlineData(@"\frac{a}", LatexErrorKind.MissingArgument, @"\frac", -1)]
    [InlineData(@"\sqrt", LatexErrorKind.MissingArgument, @"\sqrt", -1)]
    [InlineData(@"\left x a \right)", LatexErrorKind.InvalidDelimiter, null, 6)]
    [InlineData("x^a^b", LatexErrorKind.DoubleScript, null, 3)]
    [InlineData("x_a_b", LatexErrorKind.DoubleScript, null, 3)]
    [InlineData("a & b", LatexErrorKind.MisplacedToken, null, 2)]
    [InlineData(@"a \\ b", LatexErrorKind.MisplacedToken, null, 2)]
    [InlineData("a$b", LatexErrorKind.MisplacedToken, null, 1)]
    [InlineData(" ", LatexErrorKind.Empty, null, -1)]
    [InlineData("% comment", LatexErrorKind.Empty, null, -1)]
    [InlineData(@"a\notag", LatexErrorKind.MisplacedToken, null, 1)]
    [InlineData(@"a\nonumber", LatexErrorKind.MisplacedToken, null, 1)]
    public void InvalidInputsHaveDomainErrorAndPosition(string source, LatexErrorKind kind, string? detail, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(detail, error.Detail);
        if (position >= 0) Assert.Equal(position, error.Position);
        Assert.InRange(error.Position, 0, source.Length);
    }

    [Theory] // A43 (A8, A24, A27, A31)
    [InlineData(@"\frac{a}{b+c}")]
    [InlineData(@"\begin{pmatrix}1&2\\3&4\end{pmatrix}")]
    [InlineData(@"\begin{align*}a&=b+c\\&=d\end{align*}")]
    [InlineData(@"\begin{equation}a\end{equation}")]
    public void FlatOpcHasOnlyStandardPartsAndContent(string source)
    {
        var paragraph = Convert(source, MathMode.Display);
        var serialized = FlatOpcPackage.Create(paragraph);
        var package = XElement.Parse(serialized);
        XNamespace pkg = "http://schemas.microsoft.com/office/2006/xmlPackage";
        XNamespace rel = "http://schemas.openxmlformats.org/package/2006/relationships";
        Assert.Equal(pkg + "package", package.Name);
        var parts = package.Elements(pkg + "part").ToArray();
        Assert.Equal(["/_rels/.rels", "/word/document.xml"], parts.Select(p => (string?)p.Attribute(pkg + "name")));
        Assert.Equal("word/document.xml", (string?)Assert.Single(parts[0].Descendants(rel + "Relationship")).Attribute("Target"));
        var inserted = Assert.Single(parts[1].Descendants(W + "body")).Element(W + "p")!;
        Assert.True(XNode.DeepEquals(paragraph, inserted));
        Assert.DoesNotContain(package.Descendants(), e => new[] { "customXml", "sdt", "docVar", "bookmarkStart" }.Contains(e.Name.LocalName));
        Assert.DoesNotContain("CorrectEqn", serialized);
        Assert.Null(paragraph.Parent);
    }

    [Fact] // A44
    public void PublicEntryPointsRejectNull()
    {
        Assert.Throws<ArgumentNullException>(() => new LatexInput(null!, MathMode.Inline));
        Assert.Throws<ArgumentNullException>(() => LatexInputReader.Read(null!, false));
        Assert.Throws<ArgumentNullException>(() => OmmlConverter.Convert(null!));
        Assert.Throws<ArgumentNullException>(() => FlatOpcPackage.Create(null!));
    }

    [Fact]
    public void DuplicateTagsAreMisplaced()
    {
        const string source = @"a\tag{1}\tag{2}";
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, MathMode.Display));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
        Assert.Equal(8, error.Position);
    }

    [Fact]
    public void ReaderDoesNotSplitMultipleEquations()
    {
        var input = LatexInputReader.Read("$a$ and $b$", false);
        Assert.Equal(LatexErrorKind.MisplacedToken, Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input)).Kind);
    }

    [Fact]
    public void NumericRunsAndUppercaseGreekHaveExpectedProperties()
    {
        Assert.Equal("123.45", Text(One(Convert("123.45"), "r")));
        Value(One(Convert(@"\Omega"), "rPr"), "sty", "p");
    }

    [Theory]
    [InlineData(@"\sum_i a+b", "a", "+b")]
    [InlineData(@"\sum_i a=b", "a", "=b")]
    [InlineData(@"\sum_i {a+b}-c", "a+b", "−c")]
    [InlineData(@"\sum_i a\leq b", "a", "≤b")]
    public void NaryOperandsEndAtSameLevelRelations(string source, string operand, string remainder)
    {
        var nary = One(Convert(source), "nary");
        Assert.Equal(operand, Text(nary.Element(M + "e")!));
        Assert.Equal(remainder, string.Concat(nary.ElementsAfterSelf().Select(Text)));
    }

    [Fact]
    public void FunctionScriptsBelongToName()
    {
        var function = One(Convert(@"\sin^2 x"), "func");
        var superscript = One(function.Element(M + "fName")!, "sSup");
        Assert.Equal("sin", Text(superscript.Element(M + "e")!));
        Assert.Equal("2", Text(superscript.Element(M + "sup")!));
        Assert.Equal("x", Text(function.Element(M + "e")!));
    }

    [Fact]
    public void BinomialUsesBarlessFractionInParentheses()
    {
        var delimiter = One(Convert(@"\binom{n}{k}"), "d");
        Value(delimiter, "begChr", "(");
        Value(delimiter, "endChr", ")");
        var fraction = One(delimiter, "f");
        Value(fraction, "type", "noBar");
        Assert.Equal("n", Text(fraction.Element(M + "num")!));
        Assert.Equal("k", Text(fraction.Element(M + "den")!));
    }

    [Theory]
    [InlineData(@"\biglll(")]
    [InlineData(@"\bigrl(")]
    public void UnknownSizeVariantsAreUnsupported(string source)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(source.Substring(0, source.Length - 1), error.Detail);
    }

    [Fact]
    public void ConversionsAreIndependentAcrossThreads()
    {
        var results = new XElement[32];
        Parallel.For(0, results.Length, i => results[i] = Convert(@"\frac{x_i}{2}"));
        Assert.All(results, result => Assert.True(XNode.DeepEquals(results[0], result)));
        results[0].RemoveNodes();
        Assert.All(results.Skip(1), result => Assert.NotEmpty(result.Elements()));
    }
}
