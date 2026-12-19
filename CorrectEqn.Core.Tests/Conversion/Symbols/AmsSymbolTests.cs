using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Symbols;

public sealed class AmsSymbolTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string body) => OmmlConverter.Convert(new LatexInput(body, MathMode.Inline));
    private static string Text(XElement element) => string.Concat(element.DescendantsAndSelf(M + "t").Select(t => t.Value));

    // Copied from spec 20261210-amssymb-symbols/symbols.md; independent of the production tables.
    public static TheoryData<string, int, string> Symbols => new()
    {
        { @"\Box", 0x25A1, "ord" },
        { @"\Diamond", 0x25CA, "ord" },
        { @"\leadsto", 0x21DD, "rel" },
        { @"\dashrightarrow", 0x290F, "rel" },
        { @"\dashleftarrow", 0x290E, "rel" },
        { @"\dasharrow", 0x290F, "rel" },
        { @"\Join", 0x22C8, "rel" },
        { @"\approxeq", 0x224A, "rel" },
        { @"\backepsilon", 0x03F6, "rel" },
        { @"\backsim", 0x223D, "rel" },
        { @"\backsimeq", 0x22CD, "rel" },
        { @"\because", 0x2235, "rel" },
        { @"\between", 0x226C, "rel" },
        { @"\blacktriangleleft", 0x25C0, "rel" },
        { @"\blacktriangleright", 0x25B6, "rel" },
        { @"\Bumpeq", 0x224E, "rel" },
        { @"\bumpeq", 0x224F, "rel" },
        { @"\circeq", 0x2257, "rel" },
        { @"\circlearrowleft", 0x21BA, "rel" },
        { @"\circlearrowright", 0x21BB, "rel" },
        { @"\curlyeqprec", 0x22DE, "rel" },
        { @"\curlyeqsucc", 0x22DF, "rel" },
        { @"\curvearrowleft", 0x21B6, "rel" },
        { @"\curvearrowright", 0x21B7, "rel" },
        { @"\Doteq", 0x2251, "rel" },
        { @"\doteqdot", 0x2251, "rel" },
        { @"\downdownarrows", 0x21CA, "rel" },
        { @"\downharpoonleft", 0x21C3, "rel" },
        { @"\downharpoonright", 0x21C2, "rel" },
        { @"\eqcirc", 0x2256, "rel" },
        { @"\eqsim", 0x2242, "rel" },
        { @"\eqslantgtr", 0x2A96, "rel" },
        { @"\eqslantless", 0x2A95, "rel" },
        { @"\fallingdotseq", 0x2252, "rel" },
        { @"\geqq", 0x2267, "rel" },
        { @"\geqslant", 0x2A7E, "rel" },
        { @"\ggg", 0x22D9, "rel" },
        { @"\gggtr", 0x22D9, "rel" },
        { @"\gnapprox", 0x2A8A, "rel" },
        { @"\gneq", 0x2A88, "rel" },
        { @"\gneqq", 0x2269, "rel" },
        { @"\gnsim", 0x22E7, "rel" },
        { @"\gtrapprox", 0x2A86, "rel" },
        { @"\gtreqless", 0x22DB, "rel" },
        { @"\gtreqqless", 0x2A8C, "rel" },
        { @"\gtrless", 0x2277, "rel" },
        { @"\gtrsim", 0x2273, "rel" },
        { @"\leftarrowtail", 0x21A2, "rel" },
        { @"\leftleftarrows", 0x21C7, "rel" },
        { @"\leftrightarrows", 0x21C6, "rel" },
        { @"\leftrightharpoons", 0x21CB, "rel" },
        { @"\leftrightsquigarrow", 0x21AD, "rel" },
        { @"\leqq", 0x2266, "rel" },
        { @"\leqslant", 0x2A7D, "rel" },
        { @"\lessapprox", 0x2A85, "rel" },
        { @"\lesseqgtr", 0x22DA, "rel" },
        { @"\lesseqqgtr", 0x2A8B, "rel" },
        { @"\lessgtr", 0x2276, "rel" },
        { @"\lesssim", 0x2272, "rel" },
        { @"\Lleftarrow", 0x21DA, "rel" },
        { @"\lll", 0x22D8, "rel" },
        { @"\llless", 0x22D8, "rel" },
        { @"\lnapprox", 0x2A89, "rel" },
        { @"\lneq", 0x2A87, "rel" },
        { @"\lneqq", 0x2268, "rel" },
        { @"\lnsim", 0x22E6, "rel" },
        { @"\looparrowleft", 0x21AB, "rel" },
        { @"\looparrowright", 0x21AC, "rel" },
        { @"\Lsh", 0x21B0, "rel" },
        { @"\multimap", 0x22B8, "rel" },
        { @"\ncong", 0x2247, "rel" },
        { @"\ngeq", 0x2271, "rel" },
        { @"\ngtr", 0x226F, "rel" },
        { @"\nLeftarrow", 0x21CD, "rel" },
        { @"\nleftarrow", 0x219A, "rel" },
        { @"\nLeftrightarrow", 0x21CE, "rel" },
        { @"\nleftrightarrow", 0x21AE, "rel" },
        { @"\nleq", 0x2270, "rel" },
        { @"\nless", 0x226E, "rel" },
        { @"\nmid", 0x2224, "rel" },
        { @"\nparallel", 0x2226, "rel" },
        { @"\nprec", 0x2280, "rel" },
        { @"\nRightarrow", 0x21CF, "rel" },
        { @"\nrightarrow", 0x219B, "rel" },
        { @"\nsim", 0x2241, "rel" },
        { @"\nsubseteq", 0x2288, "rel" },
        { @"\nsucc", 0x2281, "rel" },
        { @"\nsupseteq", 0x2289, "rel" },
        { @"\ntriangleleft", 0x22EA, "rel" },
        { @"\ntrianglelefteq", 0x22EC, "rel" },
        { @"\ntriangleright", 0x22EB, "rel" },
        { @"\ntrianglerighteq", 0x22ED, "rel" },
        { @"\nVDash", 0x22AF, "rel" },
        { @"\nVdash", 0x22AE, "rel" },
        { @"\nvDash", 0x22AD, "rel" },
        { @"\nvdash", 0x22AC, "rel" },
        { @"\pitchfork", 0x22D4, "rel" },
        { @"\precapprox", 0x2AB7, "rel" },
        { @"\preccurlyeq", 0x227C, "rel" },
        { @"\precnapprox", 0x2AB9, "rel" },
        { @"\precneqq", 0x2AB5, "rel" },
        { @"\precnsim", 0x22E8, "rel" },
        { @"\precsim", 0x227E, "rel" },
        { @"\restriction", 0x21BE, "rel" },
        { @"\rightarrowtail", 0x21A3, "rel" },
        { @"\rightleftarrows", 0x21C4, "rel" },
        { @"\rightleftharpoons", 0x21CC, "rel" },
        { @"\rightrightarrows", 0x21C9, "rel" },
        { @"\rightsquigarrow", 0x21DD, "rel" },
        { @"\risingdotseq", 0x2253, "rel" },
        { @"\Rrightarrow", 0x21DB, "rel" },
        { @"\Rsh", 0x21B1, "rel" },
        { @"\sqsubset", 0x228F, "rel" },
        { @"\sqsupset", 0x2290, "rel" },
        { @"\Subset", 0x22D0, "rel" },
        { @"\subseteqq", 0x2AC5, "rel" },
        { @"\subsetneq", 0x228A, "rel" },
        { @"\subsetneqq", 0x2ACB, "rel" },
        { @"\succapprox", 0x2AB8, "rel" },
        { @"\succcurlyeq", 0x227D, "rel" },
        { @"\succnapprox", 0x2ABA, "rel" },
        { @"\succneqq", 0x2AB6, "rel" },
        { @"\succnsim", 0x22E9, "rel" },
        { @"\succsim", 0x227F, "rel" },
        { @"\Supset", 0x22D1, "rel" },
        { @"\supseteqq", 0x2AC6, "rel" },
        { @"\supsetneq", 0x228B, "rel" },
        { @"\supsetneqq", 0x2ACC, "rel" },
        { @"\therefore", 0x2234, "rel" },
        { @"\trianglelefteq", 0x22B4, "rel" },
        { @"\triangleq", 0x225C, "rel" },
        { @"\trianglerighteq", 0x22B5, "rel" },
        { @"\twoheadleftarrow", 0x219E, "rel" },
        { @"\twoheadrightarrow", 0x21A0, "rel" },
        { @"\upharpoonleft", 0x21BF, "rel" },
        { @"\upharpoonright", 0x21BE, "rel" },
        { @"\upuparrows", 0x21C8, "rel" },
        { @"\vartriangle", 0x25B5, "rel" },
        { @"\vartriangleleft", 0x22B2, "rel" },
        { @"\vartriangleright", 0x22B3, "rel" },
        { @"\Vdash", 0x22A9, "rel" },
        { @"\vDash", 0x22A8, "rel" },
        { @"\Vvdash", 0x22AA, "rel" },
        { @"\barwedge", 0x22BC, "bin" },
        { @"\boxdot", 0x22A1, "bin" },
        { @"\boxminus", 0x229F, "bin" },
        { @"\boxplus", 0x229E, "bin" },
        { @"\boxtimes", 0x22A0, "bin" },
        { @"\Cap", 0x22D2, "bin" },
        { @"\centerdot", 0x00B7, "bin" },
        { @"\circledast", 0x229B, "bin" },
        { @"\circledcirc", 0x229A, "bin" },
        { @"\circleddash", 0x229D, "bin" },
        { @"\Cup", 0x22D3, "bin" },
        { @"\curlyvee", 0x22CE, "bin" },
        { @"\curlywedge", 0x22CF, "bin" },
        { @"\divideontimes", 0x22C7, "bin" },
        { @"\dotplus", 0x2214, "bin" },
        { @"\doublebarwedge", 0x2A5E, "bin" },
        { @"\doublecap", 0x22D2, "bin" },
        { @"\doublecup", 0x22D3, "bin" },
        { @"\gtrdot", 0x22D7, "bin" },
        { @"\intercal", 0x22BA, "bin" },
        { @"\leftthreetimes", 0x22CB, "bin" },
        { @"\lessdot", 0x22D6, "bin" },
        { @"\ltimes", 0x22C9, "bin" },
        { @"\rightthreetimes", 0x22CC, "bin" },
        { @"\rtimes", 0x22CA, "bin" },
        { @"\veebar", 0x22BB, "bin" },
        { @"\backprime", 0x2035, "ord" },
        { @"\Bbbk", 0x1D55C, "ord" },
        { @"\beth", 0x2136, "ord" },
        { @"\bigstar", 0x2605, "ord" },
        { @"\blacklozenge", 0x29EB, "ord" },
        { @"\blacksquare", 0x25A0, "ord" },
        { @"\blacktriangle", 0x25B4, "ord" },
        { @"\blacktriangledown", 0x25BE, "ord" },
        { @"\checkmark", 0x2713, "ord" },
        { @"\circledR", 0x00AE, "ord" },
        { @"\circledS", 0x24C8, "ord" },
        { @"\complement", 0x2201, "ord" },
        { @"\daleth", 0x2138, "ord" },
        { @"\diagdown", 0x27CD, "ord" },
        { @"\diagup", 0x27CB, "ord" },
        { @"\digamma", 0x03DD, "ord" },
        { @"\eth", 0x00F0, "ord" },
        { @"\Finv", 0x2132, "ord" },
        { @"\Game", 0x2141, "ord" },
        { @"\gimel", 0x2137, "ord" },
        { @"\hslash", 0x210F, "ord" },
        { @"\lozenge", 0x25CA, "ord" },
        { @"\maltese", 0x2720, "ord" },
        { @"\measuredangle", 0x2221, "ord" },
        { @"\mho", 0x2127, "ord" },
        { @"\nexists", 0x2204, "ord" },
        { @"\sphericalangle", 0x2222, "ord" },
        { @"\square", 0x25A1, "ord" },
        { @"\triangledown", 0x25BF, "ord" },
        { @"\varkappa", 0x03F0, "ord" },
        { @"\yen", 0x00A5, "ord" },
        { @"\llcorner", 0x231E, "delim" },
        { @"\lrcorner", 0x231F, "delim" },
        { @"\ulcorner", 0x231C, "delim" },
        { @"\urcorner", 0x231D, "delim" },
    };

    public static TheoryData<string, int> Relations
    {
        get
        {
            var relations = new TheoryData<string, int>();
            foreach (var row in Symbols.Where(row => (string)row[2] == "rel"))
                relations.Add((string)row[0], (int)row[1]);
            return relations;
        }
    }

    [Theory]
    [MemberData(nameof(Symbols))]
    public void CommandProducesOneRun(string command, int codePoint, string symbolClass)
    {
        Assert.Contains(symbolClass, new[] { "rel", "bin", "ord", "delim" });
        var math = Assert.Single(Convert(command).Descendants(M + "oMath"));
        var run = Assert.Single(math.Elements());
        Assert.Equal(M + "r", run.Name);
        Assert.Equal(char.ConvertFromUtf32(codePoint), Assert.Single(run.Elements(M + "t")).Value);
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
    [InlineData(@"\left\ulcorner x \right\urcorner", "⌜", "⌝")]
    [InlineData(@"\left\llcorner x \right\lrcorner", "⌞", "⌟")]
    public void CornerPairsProduceDelimiter(string source, string begin, string end)
    {
        var delimiter = Assert.Single(Convert(source).Descendants(M + "d"));
        Assert.Equal(begin, (string?)Assert.Single(delimiter.Descendants(M + "begChr")).Attribute(M + "val"));
        Assert.Equal(end, (string?)Assert.Single(delimiter.Descendants(M + "endChr")).Attribute(M + "val"));
        Assert.Equal("x", Text(delimiter.Element(M + "e")!));
    }

    [Fact]
    public void SizedCornersProduceRuns()
    {
        var math = Assert.Single(Convert(@"\bigl\ulcorner x \bigr\urcorner").Descendants(M + "oMath"));
        Assert.Equal(["⌜", "x", "⌝"], math.Elements().Select(Text));
        Assert.All(math.Elements(), run => Assert.Equal(M + "r", run.Name));
    }

    [Theory]
    [InlineData(@"\varpropto")]
    [InlineData(@"\smallsmile")]
    [InlineData(@"\smallfrown")]
    [InlineData(@"\shortmid")]
    [InlineData(@"\shortparallel")]
    [InlineData(@"\nshortmid")]
    [InlineData(@"\nshortparallel")]
    [InlineData(@"\thicksim")]
    [InlineData(@"\thickapprox")]
    [InlineData(@"\varsubsetneq")]
    [InlineData(@"\varsupsetneq")]
    [InlineData(@"\varsubsetneqq")]
    [InlineData(@"\varsupsetneqq")]
    [InlineData(@"\lvertneqq")]
    [InlineData(@"\gvertneqq")]
    [InlineData(@"\smallsetminus")]
    [InlineData(@"\nleqslant")]
    [InlineData(@"\ngeqslant")]
    [InlineData(@"\npreceq")]
    [InlineData(@"\nsucceq")]
    [InlineData(@"\nleqq")]
    [InlineData(@"\ngeqq")]
    [InlineData(@"\nsubseteqq")]
    [InlineData(@"\nsupseteqq")]
    [InlineData(@"\lhd")]
    [InlineData(@"\unlhd")]
    [InlineData(@"\rhd")]
    [InlineData(@"\unrhd")]
    public void UnsupportedCommandsRemainUnsupported(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(command));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
    }

    [Fact]
    public void NewCommandRejectsSquare()
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\square}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }

    [Fact]
    public void NewCommandRejectsJoin()
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\Join}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }

    [Fact]
    public void UnsupportedShortmidCanBeDefined()
    {
        var macros = LatexMacros.Parse(@"\newcommand{\shortmid}{\mid}");
        Assert.True(XNode.DeepEquals(Convert(@"\mid"),
            OmmlConverter.Convert(new LatexInput(@"\shortmid", MathMode.Inline), macros)));
    }
}
