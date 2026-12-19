using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Symbols;

public sealed class LatexSymbolTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string body) => OmmlConverter.Convert(new LatexInput(body, MathMode.Inline));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));

    // Copied from spec 20261210-latex-symbols/symbols.md; independent of production tables.
    public static TheoryData<string, int, string> Symbols => new()
    {
        { @"\asymp", 0x224D, "rel" },
        { @"\bowtie", 0x22C8, "rel" },
        { @"\dashv", 0x22A3, "rel" },
        { @"\doteq", 0x2250, "rel" },
        { @"\frown", 0x2322, "rel" },
        { @"\smile", 0x2323, "rel" },
        { @"\models", 0x22A7, "rel" },
        { @"\prec", 0x227A, "rel" },
        { @"\preceq", 0x2AAF, "rel" },
        { @"\succ", 0x227B, "rel" },
        { @"\succeq", 0x2AB0, "rel" },
        { @"\sqsubseteq", 0x2291, "rel" },
        { @"\sqsupseteq", 0x2292, "rel" },
        { @"\vdash", 0x22A2, "rel" },
        { @"\owns", 0x220B, "rel" },
        { @"\hookleftarrow", 0x21A9, "rel" },
        { @"\hookrightarrow", 0x21AA, "rel" },
        { @"\leftharpoondown", 0x21BD, "rel" },
        { @"\leftharpoonup", 0x21BC, "rel" },
        { @"\rightharpoondown", 0x21C1, "rel" },
        { @"\rightharpoonup", 0x21C0, "rel" },
        { @"\Longleftarrow", 0x27F8, "rel" },
        { @"\longleftrightarrow", 0x27F7, "rel" },
        { @"\longmapsto", 0x27FC, "rel" },
        { @"\nearrow", 0x2197, "rel" },
        { @"\nwarrow", 0x2196, "rel" },
        { @"\searrow", 0x2198, "rel" },
        { @"\swarrow", 0x2199, "rel" },
        { @"\Uparrow", 0x21D1, "rel" },
        { @"\Downarrow", 0x21D3, "rel" },
        { @"\updownarrow", 0x2195, "rel" },
        { @"\Updownarrow", 0x21D5, "rel" },
        { @"\amalg", 0x2A3F, "bin" },
        { @"\bigtriangledown", 0x25BD, "bin" },
        { @"\bigtriangleup", 0x25B3, "bin" },
        { @"\dagger", 0x2020, "bin" },
        { @"\ddagger", 0x2021, "bin" },
        { @"\odot", 0x2299, "bin" },
        { @"\oslash", 0x2298, "bin" },
        { @"\sqcap", 0x2293, "bin" },
        { @"\sqcup", 0x2294, "bin" },
        { @"\star", 0x22C6, "bin" },
        { @"\triangleleft", 0x25C1, "bin" },
        { @"\triangleright", 0x25B7, "bin" },
        { @"\uplus", 0x228E, "bin" },
        { @"\wr", 0x2240, "bin" },
        { @"\diamond", 0x22C4, "bin" },
        { @"\bigcirc", 0x25EF, "bin" },
        { @"\clubsuit", 0x2663, "ord" },
        { @"\diamondsuit", 0x2662, "ord" },
        { @"\heartsuit", 0x2661, "ord" },
        { @"\spadesuit", 0x2660, "ord" },
        { @"\flat", 0x266D, "ord" },
        { @"\natural", 0x266E, "ord" },
        { @"\sharp", 0x266F, "ord" },
        { @"\wp", 0x2118, "ord" },
        { @"\surd", 0x221A, "ord" },
        { @"\triangle", 0x25B3, "ord" },
        { @"\imath", 0x0131, "ord" },
        { @"\jmath", 0x0237, "ord" },
        { @"\mathdollar", 0x0024, "ord" },
        { @"\mathparagraph", 0x00B6, "ord" },
        { @"\mathsection", 0x00A7, "ord" },
        { @"\mathsterling", 0x00A3, "ord" },
        { @"\mathellipsis", 0x2026, "ord" },
        { @"\cdotp", 0x00B7, "ord" },
        { @"\colon", 0x003A, "ord" },
        { @"\dotsb", 0x22EF, "ord" },
        { @"\dotsi", 0x22EF, "ord" },
        { @"\dotsm", 0x22EF, "ord" },
        { @"\dotsc", 0x2026, "ord" },
        { @"\dotso", 0x2026, "ord" },
        { @"\varGamma", 0x0393, "ord-italic" },
        { @"\varDelta", 0x0394, "ord-italic" },
        { @"\varTheta", 0x0398, "ord-italic" },
        { @"\varLambda", 0x039B, "ord-italic" },
        { @"\varXi", 0x039E, "ord-italic" },
        { @"\varPi", 0x03A0, "ord-italic" },
        { @"\varSigma", 0x03A3, "ord-italic" },
        { @"\varUpsilon", 0x03A5, "ord-italic" },
        { @"\varPhi", 0x03A6, "ord-italic" },
        { @"\varPsi", 0x03A8, "ord-italic" },
        { @"\varOmega", 0x03A9, "ord-italic" },
        { @"\bigodot", 0x2A00, "nary" },
        { @"\bigsqcup", 0x2A06, "nary" },
        { @"\biguplus", 0x2A04, "nary" },
        { @"\bigvee", 0x22C1, "nary" },
        { @"\bigwedge", 0x22C0, "nary" },
        { @"\iiiint", 0x2A0C, "nary" },
        { @"\lbrace", 0x007B, "delim" },
        { @"\rbrace", 0x007D, "delim" },
        { @"\backslash", 0x005C, "delim" },
        { @"\mathring", 0x030A, "accent" },
        { @"\dddot", 0x20DB, "accent" },
        { @"\ddddot", 0x20DC, "accent" },
    };

    public static TheoryData<string, int> Relations => SymbolsOfClass("rel");
    public static TheoryData<string, int> NaryOperators => SymbolsOfClass("nary");

    private static TheoryData<string, int> SymbolsOfClass(string symbolClass)
    {
        var symbols = new TheoryData<string, int>();
        foreach (var row in Symbols.Where(row => (string)row[2] == symbolClass))
            symbols.Add((string)row[0], (int)row[1]);
        return symbols;
    }

    [Theory]
    [MemberData(nameof(Relations))]
    public void RelationCommandEndsNaryOperand(string command, int codePoint) => AssertRelationBoundary(command, codePoint);

    [Theory]
    [MemberData(nameof(Relations))]
    public void LiteralRelationEndsNaryOperand(string command, int codePoint)
    {
        Assert.StartsWith(@"\", command);
        AssertRelationBoundary(char.ConvertFromUtf32(codePoint), codePoint);
    }

    private static void AssertRelationBoundary(string relation, int codePoint)
    {
        var math = Assert.Single(Convert(@"\sum_i a_i " + relation + " b").Descendants(M + "oMath"));
        var children = math.Elements().ToArray();
        Assert.Equal(3, children.Length);
        Assert.Equal(M + "nary", children[0].Name);
        var operand = children[0].Element(M + "e")!;
        var subscript = Assert.Single(operand.Elements());
        Assert.Equal(M + "sSub", subscript.Name);
        Assert.Equal("a", Text(subscript.Element(M + "e")!));
        Assert.Equal("i", Text(subscript.Element(M + "sub")!));
        Assert.Equal("ai", Text(operand));
        Assert.Equal(M + "r", children[1].Name);
        Assert.Equal(char.ConvertFromUtf32(codePoint), Text(children[1]));
        Assert.Equal(M + "r", children[2].Name);
        Assert.Equal("b", Text(children[2]));
    }

    [Theory]
    [MemberData(nameof(Symbols))]
    public void CommandProducesExpectedStructure(string command, int codePoint, string symbolClass)
    {
        var argument = symbolClass == "nary" ? "_{i=1}^{n} A" : symbolClass == "accent" ? command == @"\mathring" ? "{A}" : "{x}" : "";
        var math = Assert.Single(Convert(command + argument).Descendants(M + "oMath"));
        var element = Assert.Single(math.Elements());
        if (command == @"\triangle")
        {
            Assert.Equal(M + "box", element.Name);
            Assert.Null(element.Element(M + "boxPr"));
            element = Assert.Single(element.Element(M + "e")!.Elements());
        }
        var expected = char.ConvertFromUtf32(codePoint);
        if (symbolClass == "nary")
        {
            Assert.Equal(M + "nary", element.Name);
            Assert.Equal(expected, (string?)element.Element(M + "naryPr")!.Element(M + "chr")!.Attribute(M + "val"));
            Assert.Equal(command == @"\iiiint" ? "subSup" : "undOvr",
                (string?)element.Element(M + "naryPr")!.Element(M + "limLoc")!.Attribute(M + "val"));
            Assert.Equal("A", Text(element.Element(M + "e")!));
            Assert.Equal("i=1", Text(element.Element(M + "sub")!));
            Assert.Equal("n", Text(element.Element(M + "sup")!));
        }
        else if (symbolClass == "accent")
        {
            Assert.Equal(M + "acc", element.Name);
            Assert.Equal(expected, (string?)element.Element(M + "accPr")!.Element(M + "chr")!.Attribute(M + "val"));
            Assert.Equal(command == @"\mathring" ? "A" : "x", Text(element.Element(M + "e")!));
        }
        else
        {
            Assert.Equal(M + "r", element.Name);
            Assert.Equal(expected, Assert.Single(element.Elements(M + "t")).Value);
            Assert.Empty(element.Descendants(M + "sty"));
        }
    }

    [Fact]
    public void GammaRemainsUpright()
    {
        var run = Assert.Single(Convert(@"\Gamma").Descendants(M + "r"));
        Assert.Equal("\u0393", Text(run));
        Assert.Equal("p", (string?)Assert.Single(run.Descendants(M + "sty")).Attribute(M + "val"));
    }

    [Theory]
    [MemberData(nameof(NaryOperators))]
    public void NaryLimitOverridesWork(string command, int codePoint)
    {
        foreach (var modifier in new[] { @"\limits", @"\nolimits" })
        {
            var nary = Assert.Single(Convert(command + modifier + "_{i=1}^{n} A").Descendants(M + "nary"));
            Assert.Equal(char.ConvertFromUtf32(codePoint), (string?)nary.Element(M + "naryPr")!.Element(M + "chr")!.Attribute(M + "val"));
            Assert.Equal(modifier == @"\limits" ? "undOvr" : "subSup",
                (string?)nary.Element(M + "naryPr")!.Element(M + "limLoc")!.Attribute(M + "val"));
            Assert.Equal("A", Text(nary.Element(M + "e")!));
        }
    }

    [Theory]
    [InlineData(@"\left\lbrace x \right\rbrace", "{", "}")]
    [InlineData(@"\left\backslash x \right.", @"\", "")]
    public void NamedDelimitersProduceDelimiter(string source, string begin, string end)
    {
        var delimiter = Assert.Single(Convert(source).Descendants(M + "d"));
        Assert.Equal(begin, (string?)delimiter.Element(M + "dPr")!.Element(M + "begChr")!.Attribute(M + "val"));
        Assert.Equal(end, (string?)delimiter.Element(M + "dPr")!.Element(M + "endChr")!.Attribute(M + "val"));
        Assert.Equal("x", Text(delimiter.Element(M + "e")!));
    }

    [Fact]
    public void BareBracesProduceRuns()
    {
        var math = Assert.Single(Convert(@"\lbrace x \rbrace").Descendants(M + "oMath"));
        Assert.Equal(["{", "x", "}"], math.Elements().Select(Text));
        Assert.All(math.Elements(), run => Assert.Equal(M + "r", run.Name));
    }

    [Theory]
    [InlineData(@"\arrowvert")]
    [InlineData(@"\Arrowvert")]
    [InlineData(@"\bracevert")]
    [InlineData(@"\lgroup")]
    [InlineData(@"\rgroup")]
    [InlineData(@"\lmoustache")]
    [InlineData(@"\rmoustache")]
    [InlineData(@"\ldotp")]
    [InlineData(@"\smallint")]
    [InlineData(@"\idotsint")]
    [InlineData(@"\not\preceq")]
    [InlineData(@"\not\models")]
    public void UnsupportedCommandsReportDetail(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(command));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
    }

    [Theory]
    [InlineData(@"\not\prec", "\u2280")]
    [InlineData(@"\not\succ", "\u2281")]
    [InlineData(@"\not\sqsubseteq", "\u22E2")]
    [InlineData(@"\not\vdash", "\u22AC")]
    [InlineData(@"\not\asymp", "\u226D")]
    public void NegationProducesOneRun(string command, string expected)
    {
        var math = Assert.Single(Convert(command).Descendants(M + "oMath"));
        var run = Assert.Single(math.Elements());
        Assert.Equal(M + "r", run.Name);
        Assert.Equal(expected, Assert.Single(run.Elements(M + "t")).Value);
    }

    [Fact]
    public void NewCommandRejectsPrec()
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\prec}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }
}

