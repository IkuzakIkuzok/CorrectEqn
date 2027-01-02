using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Symbols;

public sealed class ExactCommandTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static XElement Convert(string source) => OmmlConverter.Convert(new LatexInput(source, MathMode.Inline));
    private static XElement Math(string source) => Assert.Single(Convert(source).Descendants(M + "oMath"));

    [Theory]
    [InlineData(@"\dbinom{a}{b}", @"\binom{a}{b}")]
    [InlineData(@"\tbinom{a}{b}", @"\binom{a}{b}")]
    [InlineData(@"\cfrac{1}{x}", @"\frac{1}{x}")]
    [InlineData(@"\bm{x}", @"\boldsymbol{x}")]
    [InlineData(@"\mathnormal{x}", @"\mathit{x}")]
    [InlineData(@"\ensuremath{x}", "{x}")]
    [InlineData(@"a\thinspace b", @"a\,b")]
    [InlineData(@"a\medspace b", @"a\:b")]
    [InlineData(@"a\thickspace b", @"a\;b")]
    [InlineData(@"a\negthinspace b", @"a\!b")]
    [InlineData(@"a\negmedspace b", @"a\!b")]
    [InlineData(@"a\negthickspace b", @"a\!b")]
    [InlineData(@"a\nobreakspace b", "a~b")]
    [InlineData(@"a \bmod b", @"a \:\mathrm{mod}\: b")]
    [InlineData(@"x\equiv y \pmod{n}", @"x\equiv y \quad(\mathrm{mod}\,\,n)")]
    [InlineData(@"x\equiv y \mod{n}", @"x\equiv y \quad\mathrm{mod}\,\,n")]
    [InlineData(@"x = y \pod{n}", @"x = y \quad(n)")]
    [InlineData(@"\pmod{n+1}", @"\quad(\mathrm{mod}\,\,n+1)")]
    [InlineData(@"\dbinom ab", @"\binom{a}{b}")]
    [InlineData(@"\tbinom ab", @"\binom{a}{b}")]
    [InlineData(@"\cfrac1x", @"\frac{1}{x}")]
    public void EquivalentCommandsHaveIdenticalXml(string source, string expected)
    {
        var mode = source.StartsWith(@"\dbinom") || source.StartsWith(@"\cfrac") ? MathMode.Display : MathMode.Inline;
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(new LatexInput(expected, mode)), OmmlConverter.Convert(new LatexInput(source, mode))));
    }

    [Fact]
    public void EnSpaceIsOneSeparateRun()
    {
        var runs = Math(@"a\enspace b").Elements().ToArray();
        Assert.All(runs, run => Assert.Equal(M + "r", run.Name));
        Assert.Equal(["a", "\u2002", "b"], runs.Select(run => Assert.Single(run.Elements(M + "t")).Value)); // EN SPACE
    }

    [Theory]
    [InlineData(@"\cfrac[l]{1}{x}", @"\cfrac")]
    [InlineData(@"\cfrac[x]{1}{2}", @"\cfrac")]
    [InlineData(@"\textsf{x}", @"\textsf")]
    [InlineData(@"\texttt{x}", @"\texttt")]
    public void UnsupportedCommandsReportDetail(string source, string detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(detail, error.Detail);
    }

    [Theory]
    [InlineData("phantom", "xyz", "show")]
    [InlineData("hphantom", @"\frac{a}{b}", "show", "zeroAsc", "zeroDesc")]
    [InlineData("vphantom", @"\frac{a}{b}", "show", "zeroWid")]
    public void PhantomsHaveExactPropertiesAndContent(string command, string argument, params string[] names)
    {
        var children = Math("a\\" + command + "{" + argument + "}b").Elements().ToArray();
        Assert.Equal(["r", "phant", "r"], children.Select(e => e.Name.LocalName));
        Assert.Equal("a", children[0].Value);
        Assert.Equal("b", children[2].Value);
        var phantom = children[1];
        Assert.Equal(["phantPr", "e"], phantom.Elements().Select(e => e.Name.LocalName));
        var properties = phantom.Element(M + "phantPr")!.Elements().ToArray();
        Assert.Equal(names, properties.Select(p => p.Name.LocalName));
        Assert.Equal(names.Select(n => n == "show" ? "0" : "1"), properties.Select(p => (string?)p.Attribute(M + "val")));
        AssertContent(phantom.Element(M + "e")!, argument);
    }

    [Theory]
    [InlineData("overrightarrow", "→", "top", "bot")]
    [InlineData("overleftarrow", "←", "top", "bot")]
    [InlineData("overleftrightarrow", "↔", "top", "bot")]
    [InlineData("underrightarrow", "→", "bot", "top")]
    [InlineData("underleftarrow", "←", "bot", "top")]
    [InlineData("underleftrightarrow", "↔", "bot", "top")]
    public void ArrowsHaveExactPropertiesAndContent(string command, string character, string position, string justification)
    {
        foreach (var argument in new[] { "AB", @"\frac{a}{b}" })
        {
            var arrow = Assert.Single(Math("\\" + command + "{" + argument + "}").Elements());
            Assert.Equal(M + "groupChr", arrow.Name);
            Assert.Equal(["groupChrPr", "e"], arrow.Elements().Select(e => e.Name.LocalName));
            var properties = arrow.Element(M + "groupChrPr")!.Elements().ToArray();
            Assert.Equal(["chr", "pos", "vertJc"], properties.Select(p => p.Name.LocalName));
            Assert.Equal([character, position, justification], properties.Select(p => (string?)p.Attribute(M + "val")));
            AssertContent(arrow.Element(M + "e")!, argument);
        }
    }

    private static void AssertContent(XElement actual, string source)
        => Assert.True(XNode.DeepEquals(new XElement(M + "e", Math(source).Elements()), actual));

    [Theory]
    [InlineData("textbf", "bold text", "b")]
    [InlineData("textit", "x y", "i")]
    public void StyledTextHasOrderedRunProperties(string command, string text, string style)
    {
        var run = Assert.Single(Math("\\" + command + "{" + text + "}").Elements());
        Assert.Equal(M + "r", run.Name);
        Assert.Equal([M + "rPr", W + "rPr", M + "t"], run.Elements().Select(e => e.Name));
        Assert.True(XNode.DeepEquals(new XElement(M + "rPr", new XElement(M + "nor")), run.Element(M + "rPr")));
        Assert.True(XNode.DeepEquals(new XElement(W + "rPr", new XElement(W + style)), run.Element(W + "rPr")));
        Assert.True(XNode.DeepEquals(Math("\\text{" + text + "}").Element(M + "r")!.Element(M + "t"), run.Element(M + "t")));
    }

    public static TheoryData<string> ArgumentCommands => [.. ("bm mathnormal ensuremath pmod mod pod phantom hphantom vphantom overrightarrow overleftarrow overleftrightarrow " +
        "underrightarrow underleftarrow underleftrightarrow textbf").Split(' ')];

    [Theory]
    [MemberData(nameof(ArgumentCommands))]
    [InlineData("dbinom")]
    [InlineData("tbinom")]
    [InlineData("cfrac")]
    [InlineData("textit")]
    public void MissingArgumentsReportCommand(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert("\\" + command));
        Assert.Equal(LatexErrorKind.MissingArgument, error.Kind);
        Assert.Equal("\\" + command, error.Detail);
    }

    [Theory]
    [MemberData(nameof(ArgumentCommands))]
    [InlineData("dbinom")]
    [InlineData("tbinom")]
    [InlineData("cfrac")]
    [InlineData("bmod")]
    [InlineData("thinspace")]
    [InlineData("medspace")]
    [InlineData("thickspace")]
    [InlineData("negthinspace")]
    [InlineData("negmedspace")]
    [InlineData("negthickspace")]
    [InlineData("nobreakspace")]
    [InlineData("enspace")]
    [InlineData("textit")]
    public void NewNamesAreReserved(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\" + command + "}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }

    [Theory]
    [MemberData(nameof(ArgumentCommands))]
    public void SingleTokenArgumentsMatchGroups(string command)
    {
        if (command == "textbf") return; // Text uses raw groups, as does \text.
        Assert.True(XNode.DeepEquals(Convert("\\" + command + " x"), Convert("\\" + command + "{x}")));
    }

    [Theory]
    [InlineData("mathrm", null, "p")]
    [InlineData("mathit", null, "i")]
    [InlineData("mathnormal", null, "i")]
    [InlineData("mathbf", null, "b")]
    [InlineData("mathsf", "sans-serif", "p")]
    [InlineData("mathtt", "monospace", null)]
    [InlineData("mathbb", "double-struck", null)]
    [InlineData("mathcal", "script", null)]
    [InlineData("mathfrak", "fraktur", null)]
    public void FamiliesReplaceBothProperties(string command, string? script, string? style)
    {
        foreach (var argument in new[] { "x", @"\Gamma" })
            AssertFont(Assert.Single(Math("\\" + command + "{" + argument + "}").Elements()), script, style);
    }

    private static void AssertFont(XElement run, string? script, string? style)
    {
        var expected = new XElement(M + "rPr");
        if (script is not null) expected.Add(new XElement(M + "scr", new XAttribute(M + "val", script)));
        if (style is not null) expected.Add(new XElement(M + "sty", new XAttribute(M + "val", style)));
        Assert.True(XNode.DeepEquals(expected, run.Element(M + "rPr")));
        Assert.Equal([M + "rPr", M + "t"], run.Elements().Select(e => e.Name));
        Assert.Empty(run.Attributes());
    }

    [Theory]
    [InlineData(@"\mathbb{\mathit{x}}", null, "i")]
    [InlineData(@"\mathbb{\mathrm{x}}", null, "p")]
    [InlineData(@"\mathrm{\mathbb{R}}", "double-struck", null)]
    [InlineData(@"\mathcal{\mathbf{A}}", null, "b")]
    [InlineData(@"\mathit{\mathsf{x}}", "sans-serif", "p")]
    [InlineData(@"\boldsymbol{x}", null, "bi")]
    [InlineData(@"\boldsymbol{\Gamma}", null, "b")]
    [InlineData(@"\boldsymbol{\mathcal{A}}", "script", "bi")]
    [InlineData(@"\boldsymbol{\mathrm{x}}", null, "b")]
    [InlineData(@"\mathrm{\boldsymbol{x}}", null, "bi")]
    [InlineData(@"\bm{1}", null, "bi")]
    [InlineData(@"\boldsymbol{\mathbf{x}}", null, "b")]
    [InlineData(@"\boldsymbol{\mathit{x}}", null, "bi")]
    [InlineData(@"\boldsymbol{\boldsymbol{x}}", null, "bi")]
    public void NestedFontsAndBoldFollowContract(string source, string? script, string? style)
        => AssertFont(Assert.Single(Math(source).Elements()), script, style);

    [Theory]
    [InlineData(@"\mathbf{\text{a}}", "a", "b")]
    [InlineData(@"\mathrm{x\text{ if }y}", " if ", "p")]
    [InlineData(@"\boldsymbol{x\textbf{ if }y}", " if ", "bi")]
    public void FontCommandsLeaveTextUnchanged(string source, string text, string style)
    {
        var runs = Math(source).Elements().ToArray();
        var textRun = Assert.Single(runs, r => r.Element(M + "rPr")?.Element(M + "nor") is not null);
        Assert.Equal(text, textRun.Element(M + "t")!.Value);
        Assert.Equal(M + "nor", Assert.Single(textRun.Element(M + "rPr")!.Elements()).Name);
        var textCommand = source.Contains("textbf") ? "textbf" : "text";
        Assert.True(XNode.DeepEquals(Assert.Single(Math("\\" + textCommand + "{" + text + "}").Elements()), textRun));
        foreach (var run in runs.Where(r => r != textRun)) AssertFont(run, null, style);
    }

    [Fact]
    public void FontsReachNestedStructuresAndPreserveInnerChoices()
    {
        var runs = Math(@"\mathsf{\frac{x}{\mathbb{R}}+y_i}").Descendants(M + "r").ToArray();
        Assert.Equal(["x", "R", "+", "y", "i"], runs.Select(r => r.Element(M + "t")!.Value));
        foreach (var run in runs)
        {
            var inner = run.Element(M + "t")!.Value == "R";
            AssertFont(run, inner ? "double-struck" : "sans-serif", inner ? null : "p");
        }
    }

    [Fact]
    public void ReusedArrowLabelsPreserveInnerFontChoices()
    {
        var runs = Math(@"\mathrm{\xrightarrow[\mathbb{R}]{x}}").Descendants(M + "r")
            .Where(r => r.Element(M + "t")!.Value == "R").ToArray();
        Assert.Equal(2, runs.Length);
        Assert.All(runs, run => AssertFont(run, "double-struck", null));
    }
}
