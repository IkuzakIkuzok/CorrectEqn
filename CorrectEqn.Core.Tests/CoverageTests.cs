using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class CoverageTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";

    private static XElement Convert(string source, MathMode mode = MathMode.Inline) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));
    private static XElement Math(XElement xml) => Assert.Single(xml.Descendants(M + "oMath"));
    private static XElement OnlyChild(XElement parent, string name)
    {
        var child = Assert.Single(parent.Elements());
        Assert.Equal(M + name, child.Name);
        return child;
    }

    private static void AssertUpright(XElement run) => Assert.Equal("p", (string?)Assert.Single(run.Descendants(M + "sty")).Attribute(M + "val"));
    private static string? Property(XElement element, string properties, string name) => (string?)element.Element(M + properties)!.Element(M + name)!.Attribute(M + "val");

    // Expected data copied from spec 20261211-test-coverage; independent of production tables.
    public static TheoryData<string, int, bool> Symbols => new()
    {
        { @"\beta", 0x03B2, false },
        { @"\gamma", 0x03B3, false },
        { @"\delta", 0x03B4, false },
        { @"\zeta", 0x03B6, false },
        { @"\eta", 0x03B7, false },
        { @"\theta", 0x03B8, false },
        { @"\iota", 0x03B9, false },
        { @"\kappa", 0x03BA, false },
        { @"\lambda", 0x03BB, false },
        { @"\nu", 0x03BD, false },
        { @"\omicron", 0x03BF, false },
        { @"\rho", 0x03C1, false },
        { @"\sigma", 0x03C3, false },
        { @"\tau", 0x03C4, false },
        { @"\upsilon", 0x03C5, false },
        { @"\chi", 0x03C7, false },
        { @"\psi", 0x03C8, false },
        { @"\omega", 0x03C9, false },
        { @"\vartheta", 0x03D1, false },
        { @"\varpi", 0x03D6, false },
        { @"\varrho", 0x03F1, false },
        { @"\varsigma", 0x03C2, false },
        { @"\mp", 0x2213, false },
        { @"\times", 0x00D7, false },
        { @"\ast", 0x2217, false },
        { @"\oplus", 0x2295, false },
        { @"\ominus", 0x2296, false },
        { @"\otimes", 0x2297, false },
        { @"\cap", 0x2229, false },
        { @"\cup", 0x222A, false },
        { @"\wedge", 0x2227, false },
        { @"\land", 0x2227, false },
        { @"\lor", 0x2228, false },
        { @"\lnot", 0x00AC, false },
        { @"\notin", 0x2209, true },
        { @"\perp", 0x27C2, true },
        { @"\gets", 0x2190, true },
        { @"\longrightarrow", 0x27F6, true },
        { @"\longleftarrow", 0x27F5, true },
        { @"\Longrightarrow", 0x27F9, true },
        { @"\Longleftrightarrow", 0x27FA, true },
        { @"\mapsto", 0x21A6, true },
        { @"\implies", 0x27F9, true },
        { @"\iff", 0x27FA, true },
        { @"\uparrow", 0x2191, true },
        { @"\downarrow", 0x2193, true },
        { @"\partial", 0x2202, false },
        { @"\nabla", 0x2207, false },
        { @"\forall", 0x2200, false },
        { @"\emptyset", 0x2205, false },
        { @"\varnothing", 0x2205, false },
        { @"\hbar", 0x210F, false },
        { @"\ell", 0x2113, false },
        { @"\Re", 0x211C, false },
        { @"\Im", 0x2111, false },
        { @"\aleph", 0x2135, false },
        { @"\angle", 0x2220, false },
        { @"\prime", 0x2032, false },
        { @"\ldots", 0x2026, false },
        { @"\vdots", 0x22EE, false },
        { @"\ddots", 0x22F1, false },
        { @"\lfloor", 0x230A, false },
        { @"\rfloor", 0x230B, false },
        { @"\lceil", 0x2308, false },
        { @"\rceil", 0x2309, false },
        { @"\_", 0x005F, false },
    };

    public static TheoryData<string, int, int> Delimiters => new()
    {
        { @"\left\lfloor x \right\rfloor", 0x230A, 0x230B },
        { @"\left\lceil x \right\rceil", 0x2308, 0x2309 },
        { @"\left\lvert x \right\rvert", 0x007C, 0x007C },
        { @"\left\lVert x \right\rVert", 0x2016, 0x2016 },
        { @"\left/ x \right/", 0x002F, 0x002F },
    };

    public static TheoryData<string, int> UppercaseGreek => new()
    {
        { @"\Gamma", 0x0393 },
        { @"\Delta", 0x0394 },
        { @"\Theta", 0x0398 },
        { @"\Lambda", 0x039B },
        { @"\Xi", 0x039E },
        { @"\Pi", 0x03A0 },
        { @"\Sigma", 0x03A3 },
        { @"\Upsilon", 0x03A5 },
        { @"\Phi", 0x03A6 },
        { @"\Psi", 0x03A8 },
        { @"\Omega", 0x03A9 },
    };

    public static TheoryData<string, int, string> LargeOperators => new()
    {
        { @"\sum", 0x2211, "undOvr" },
        { @"\prod", 0x220F, "undOvr" },
        { @"\coprod", 0x2210, "undOvr" },
        { @"\int", 0x222B, "subSup" },
        { @"\iint", 0x222C, "subSup" },
        { @"\iiint", 0x222D, "subSup" },
        { @"\iiiint", 0x2A0C, "subSup" },
        { @"\oint", 0x222E, "subSup" },
        { @"\bigcup", 0x22C3, "undOvr" },
        { @"\bigcap", 0x22C2, "undOvr" },
        { @"\bigoplus", 0x2A01, "undOvr" },
        { @"\bigotimes", 0x2A02, "undOvr" },
        { @"\bigodot", 0x2A00, "undOvr" },
        { @"\bigsqcup", 0x2A06, "undOvr" },
        { @"\biguplus", 0x2A04, "undOvr" },
        { @"\bigvee", 0x22C1, "undOvr" },
        { @"\bigwedge", 0x22C0, "undOvr" },
    };

    public static TheoryData<string, int> Accents => new()
    {
        { @"\hat", 0x0302 },
        { @"\widehat", 0x0302 },
        { @"\bar", 0x0305 },
        { @"\tilde", 0x0303 },
        { @"\widetilde", 0x0303 },
        { @"\vec", 0x20D7 },
        { @"\dot", 0x0307 },
        { @"\ddot", 0x0308 },
        { @"\acute", 0x0301 },
        { @"\grave", 0x0300 },
        { @"\breve", 0x0306 },
        { @"\check", 0x030C },
        { @"\mathring", 0x030A },
        { @"\dddot", 0x20DB },
        { @"\ddddot", 0x20DC },
    };

    public static TheoryData<string, string> Functions => new()
    {
        { @"\sin", "sin" },
        { @"\cos", "cos" },
        { @"\tan", "tan" },
        { @"\cot", "cot" },
        { @"\sec", "sec" },
        { @"\csc", "csc" },
        { @"\arcsin", "arcsin" },
        { @"\arccos", "arccos" },
        { @"\arctan", "arctan" },
        { @"\sinh", "sinh" },
        { @"\cosh", "cosh" },
        { @"\tanh", "tanh" },
        { @"\log", "log" },
        { @"\ln", "ln" },
        { @"\lg", "lg" },
        { @"\exp", "exp" },
        { @"\dim", "dim" },
        { @"\ker", "ker" },
        { @"\deg", "deg" },
        { @"\arg", "arg" },
        { @"\hom", "hom" },
    };

    public static TheoryData<string, string> LimitFunctions => new()
    {
        { @"\lim", "lim" },
        { @"\max", "max" },
        { @"\min", "min" },
        { @"\sup", "sup" },
        { @"\inf", "inf" },
        { @"\liminf", "liminf" },
        { @"\limsup", "limsup" },
        { @"\Pr", "Pr" },
        { @"\det", "det" },
        { @"\gcd", "gcd" },
    };

    [Theory]
    [MemberData(nameof(Symbols))]
    public void SymbolProducesSingleRunAndRelationBoundary(string command, int codePoint, bool relation)
    {
        var run = OnlyChild(Math(Convert(command)), "r");
        Assert.Equal(char.ConvertFromUtf32(codePoint), Assert.Single(run.Elements(M + "t")).Value);
        if (!relation) return;

        var children = Math(Convert(@"\sum_i a_i " + command + " b")).Elements().ToArray();
        Assert.Equal(3, children.Length);
        Assert.Equal(M + "nary", children[0].Name);
        var operand = children[0].Element(M + "e")!;
        var subscript = OnlyChild(operand, "sSub");
        Assert.Equal("a", Text(subscript.Element(M + "e")!));
        Assert.Equal("i", Text(subscript.Element(M + "sub")!));
        Assert.Equal("ai", Text(operand));
        Assert.Equal(M + "r", children[1].Name);
        Assert.Equal(char.ConvertFromUtf32(codePoint), Text(children[1]));
        Assert.Equal(M + "r", children[2].Name);
        Assert.Equal("b", Text(children[2]));
    }

    [Theory]
    [MemberData(nameof(Delimiters))]
    public void DelimitersHaveExpectedCharactersAndOperand(string source, int begin, int end)
    {
        var delimiter = OnlyChild(Math(Convert(source)), "d");
        Assert.Equal(char.ConvertFromUtf32(begin), Property(delimiter, "dPr", "begChr"));
        Assert.Equal(char.ConvertFromUtf32(end), Property(delimiter, "dPr", "endChr"));
        Assert.Equal("x", Text(delimiter.Element(M + "e")!));
    }

    [Theory]
    [MemberData(nameof(UppercaseGreek))]
    public void UppercaseGreekIsUpright(string command, int codePoint)
    {
        var run = OnlyChild(Math(Convert(command)), "r");
        Assert.Equal(char.ConvertFromUtf32(codePoint), Assert.Single(run.Elements(M + "t")).Value);
        AssertUpright(run);
    }

    [Theory]
    [InlineData(@"\alpha", 0x03B1)]
    public void LowercaseGreekHasNoExplicitStyle(string command, int codePoint)
    {
        var run = OnlyChild(Math(Convert(command)), "r");
        Assert.Equal(char.ConvertFromUtf32(codePoint), Assert.Single(run.Elements(M + "t")).Value);
        Assert.Empty(run.Descendants(M + "sty"));
    }

    [Theory]
    [MemberData(nameof(LargeOperators))]
    public void LargeOperatorHasDefaultLimitsAndOperand(string command, int codePoint, string limitLocation)
    {
        var nary = OnlyChild(Math(Convert(command + "_{i=1}^{n} A")), "nary");
        Assert.Equal(char.ConvertFromUtf32(codePoint), Property(nary, "naryPr", "chr"));
        Assert.Equal(limitLocation, Property(nary, "naryPr", "limLoc"));
        Assert.Equal("i=1", Text(nary.Element(M + "sub")!));
        Assert.Equal("n", Text(nary.Element(M + "sup")!));
        Assert.Equal("A", Text(nary.Element(M + "e")!));
    }

    [Theory]
    [MemberData(nameof(Accents))]
    public void AccentHasExpectedCharacterAndOperand(string command, int codePoint)
    {
        var accent = OnlyChild(Math(Convert(command + "{x}")), "acc");
        Assert.Equal(char.ConvertFromUtf32(codePoint), Property(accent, "accPr", "chr"));
        Assert.Equal("x", Text(accent.Element(M + "e")!));
    }

    [Theory]
    [MemberData(nameof(Functions))]
    public void FunctionNameIsUpright(string command, string name)
    {
        var function = OnlyChild(Math(Convert(command + " x")), "func");
        var run = OnlyChild(function.Element(M + "fName")!, "r");
        Assert.Equal(name, Text(run));
        AssertUpright(run);
        Assert.Equal("x", Text(function.Element(M + "e")!));
    }

    [Theory]
    [MemberData(nameof(Functions))]
    public void OrdinaryFunctionSubscriptIsOnName(string command, string name)
    {
        var function = OnlyChild(Math(Convert(command + "_{n} x")), "func");
        var subscript = OnlyChild(function.Element(M + "fName")!, "sSub");
        Assert.Empty(function.Descendants(M + "limLow"));
        var run = OnlyChild(subscript.Element(M + "e")!, "r");
        Assert.Equal(name, Text(run));
        AssertUpright(run);
        Assert.Equal("n", Text(subscript.Element(M + "sub")!));
        Assert.Equal("x", Text(function.Element(M + "e")!));
    }

    [Theory]
    [MemberData(nameof(LimitFunctions))]
    public void LimitFunctionSubscriptIsUnderName(string command, string name)
    {
        var function = OnlyChild(Math(Convert(command + "_{n} x", MathMode.Display)), "func");
        var limit = OnlyChild(function.Element(M + "fName")!, "limLow");
        var run = OnlyChild(limit.Element(M + "e")!, "r");
        Assert.Equal(name, Text(run));
        AssertUpright(run);
        Assert.Equal("n", Text(limit.Element(M + "lim")!));
        Assert.Equal("x", Text(function.Element(M + "e")!));
    }

    [Fact]
    public void UnderlineProducesBottomBar()
    {
        var bar = OnlyChild(Math(Convert(@"\underline{AB}")), "bar");
        Assert.Equal("bot", Property(bar, "barPr", "pos"));
        Assert.Equal("AB", Text(bar.Element(M + "e")!));
    }

    [Fact]
    public void StackrelMatchesOverset()
    {
        var xml = Convert(@"\stackrel{!}{=}");
        Assert.True(XNode.DeepEquals(Convert(@"\overset{!}{=}"), xml));
        var limit = OnlyChild(Math(xml), "limUpp");
        Assert.Equal("!", Text(limit.Element(M + "lim")!));
        Assert.Equal("=", Text(limit.Element(M + "e")!));
    }

    [Fact]
    public void GatheredHasTwoRowsWithoutAlignmentOrFields()
    {
        var xml = Convert(@"\begin{gathered}a\\b\end{gathered}");
        var array = OnlyChild(Math(xml), "eqArr");
        Assert.Empty(array.Descendants(M + "eqArrPr"));
        Assert.Equal(["a", "b"], array.Elements(M + "e").Select(Text));
        Assert.DoesNotContain(xml.Descendants(M + "r"), run => Text(run).Contains("&"));
        Assert.Empty(xml.Descendants(W + "fldSimple"));
        Assert.Empty(xml.Descendants(W + "fldChar"));
        Assert.Empty(xml.Descendants(W + "instrText"));
    }

    [Theory]
    [InlineData(@"a\big/b", "a/b")]
    [InlineData(@"a\biggm\vert b", "a|b")]
    [InlineData(@"a\Biggm\vert b", "a|b")]
    public void SizedDelimitersRemainText(string source, string expected)
    {
        var xml = Convert(source);
        Assert.Equal(expected, Text(Math(xml)));
        Assert.Empty(xml.Descendants(M + "d"));
    }

    [Theory]
    [InlineData("", 0x1D465)]
    [InlineData("a", 0x1D465)]
    public void SupplementaryCharacterOccupiesOneRun(string prefix, int codePoint)
    {
        var character = char.ConvertFromUtf32(codePoint);
        var runs = Math(Convert(prefix + character)).Elements().ToArray();
        Assert.Equal(prefix.Length + 1, runs.Length);
        Assert.All(runs, run => Assert.Equal(M + "r", run.Name));
        if (prefix.Length != 0)
            Assert.Equal(prefix, Assert.Single(runs[0].Elements(M + "t")).Value);
        var text = Assert.Single(runs[runs.Length - 1].Elements(M + "t")).Value;
        Assert.Equal(character, text);
        Assert.Equal(2, text.Length);
    }

    public static TheoryData<string, MathMode, int> ConversionErrors => new()
    {
        { "a\u0001b", MathMode.Inline, 1 },
        { "a\uD835", MathMode.Inline, 1 },
        { "\uDC00a", MathMode.Inline, 0 },
        { "a\uD835b", MathMode.Inline, 1 },
        { @"\begin{pmatrix}a\tag{1}\end{pmatrix}", MathMode.Display, 16 },
        { @"\begin{cases}a\notag\end{cases}", MathMode.Display, 14 },
        { @"\begin{equation}a\\b\end{equation}", MathMode.Display, 17 },
    };

    [Theory]
    // Preserve lone surrogates instead of serializing them through test discovery.
    [MemberData(nameof(ConversionErrors), DisableDiscoveryEnumeration = true)]
    public void ConversionErrorsHaveExactKindAndPosition(string source, MathMode mode, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
        Assert.Equal(position, error.Position);
    }

    [Theory]
    [InlineData("  ", true, LatexErrorKind.Empty, 2)]
    [InlineData("$ $", true, LatexErrorKind.Empty, 1)]
    [InlineData(@" \[ \] ", true, LatexErrorKind.Empty, 3)]
    [InlineData("$$a$$", false, LatexErrorKind.DisplayRequiresWholeParagraph, 2)]
    [InlineData(@" \[a\]", false, LatexErrorKind.DisplayRequiresWholeParagraph, 3)]
    [InlineData(@"\begin{align}a\end{align}", false, LatexErrorKind.DisplayRequiresWholeParagraph, 0)]
    public void InputReaderErrorsHaveExactKindAndPosition(string source, bool wholeParagraph, LatexErrorKind kind, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexInputReader.Read(source, wholeParagraph));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
    }
}
