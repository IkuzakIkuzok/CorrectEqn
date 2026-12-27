using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class MathCompTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private const string DegreeName = "tcdegree";
    private const string OldStyleName = "tcdigitoldstyle";
    private const string OldStyleCommand = @"\" + OldStyleName;

    private static readonly (string Name, string Character, bool Upright)[] Symbols =
    [
        ("tcohm", "\u2126", true),
        ("tcmu", "\u00B5", true),
        ("tcperthousand", "\u2030", false),
        ("tcpertenthousand", "\u2031", false),
        ("tccelsius", "\u2103", false),
        ("tccentigrade", "\u2103", false),
        (DegreeName, "\u00B0", false),
    ];

    private static XElement Convert(string body, MathMode mode = MathMode.Inline) =>
        OmmlConverter.Convert(new LatexInput(body, mode));

    public static TheoryData<string, string, MathMode> Spellings()
    {
        string[] contexts =
        [
            "X", "5X", "X5", "5X3", "5.2X", "-5X", "aX", "X^2", "x^X", "5X^2",
            @"\frac{5X}{2}", @"\sqrt{X}", @"5\,X", "(5X)", "X_i", @"\sum X", "5X+1", @"\left(5X\right)", @"5\times X",
        ];
        var data = new TheoryData<string, string, MathMode>();
        foreach (var (name, character, upright) in Symbols)
        {
            var spelling = upright ? @"\mathrm{" + character + "}" : character;
            foreach (var context in contexts)
            {
                var input = context.Replace("X", @"\" + name + " ");
                var expected = context.Replace("X", spelling);
                data.Add(input, expected, MathMode.Inline);
                data.Add(input, expected, MathMode.Display);
            }
        }
        return data;
    }

    [Theory] // T1
    [MemberData(nameof(Spellings))]
    public void SymbolMatchesSpelling(string input, string expected, MathMode mode) =>
        Assert.Equal(Convert(expected, mode).ToString(), Convert(input, mode).ToString());

    [Fact] // T2, T3
    public void SymbolProducesOneRunWithExpectedStyle()
    {
        foreach (var (name, character, upright) in Symbols)
        {
            var math = Assert.Single(Convert(@"\" + name).Descendants(M + "oMath"));
            var run = Assert.Single(math.Elements());
            Assert.Equal(M + "r", run.Name);
            Assert.Equal(character, Assert.Single(run.Elements(M + "t")).Value);
            if (upright)
                Assert.Equal("p", (string?)Assert.Single(run.Elements(M + "rPr").Elements(M + "sty")).Attribute(M + "val"));
            else
                Assert.Empty(run.Descendants(M + "sty"));
        }
    }

    [Fact] // T4
    public void DegreeSkipsFollowingSpace() =>
        Assert.Equal(Convert("5\u00B0C").ToString(), Convert($@"5\{DegreeName} C").ToString());

    [Fact] // T5
    public void StrictSymbolsReadAsEquations()
    {
        foreach (var (name, _, _) in Symbols)
            Assert.Equal(EquationReadingKind.Equation, EquationSource.Read(@"\" + name, () => false, LatexMacros.Empty).Kind);
    }

    [Theory] // T6
    [InlineData(OldStyleCommand + "{12}", 0)]
    [InlineData("x+" + OldStyleCommand + "{3}", 2)]
    public void StrictConversionRejectsOldStyleDigits(string body, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(body));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(OldStyleCommand, error.Detail);
        Assert.Equal(position, error.Position);
    }

    [Theory] // T7
    [InlineData(OldStyleCommand + "{12}", @"\mathrm{12}")]
    [InlineData("x+" + OldStyleCommand + " 3", @"x+\mathrm{3}")]
    public void OldStyleDigitsAreApproximatedAsRoman(string body, string expected)
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(body, MathMode.Inline), LatexMacros.Empty);
        Assert.Equal(Convert(expected).ToString(), result.Paragraph.ToString());
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(OldStyleCommand, entry.Command);
        Assert.Equal(OldStyleCommand + "{x}", entry.Original);
        Assert.Equal(@"\mathrm{x}", entry.Replacement);
    }

    [Theory] // T8
    [InlineData("", "tcohm", "\\mathrm{\u2126}")]
    [InlineData("", "tcmu", "\\mathrm{\u00B5}")]
    [InlineData("5", "tcperthousand", "5\u2030")]
    [InlineData("5", "tcpertenthousand", "5\u2031")]
    [InlineData("20", "tccelsius", "20\u2103")]
    [InlineData("20", "tccentigrade", "20\u2103")]
    [InlineData("90", DegreeName, "90\u00B0")]
    public void WriterUsesReconvertibleCharacters(string prefix, string name, string expected) =>
        AssertRoundTrip(prefix + @"\" + name, expected);

    [Theory]
    [InlineData("\u2126")]
    [InlineData("\u00B5")]
    public void WriterPreservesPlainSigns(string character) => AssertRoundTrip(character, character);

    private static void AssertRoundTrip(string input, string expected)
    {
        var paragraph = Convert(input);
        var written = OmmlLatexWriter.Write(Assert.Single(paragraph.Descendants(M + "oMath")), MathMode.Inline);
        Assert.Equal(expected, written);
        Assert.Equal(paragraph.ToString(), Convert(written).ToString());
    }

    [Fact] // T9
    public void SymbolsAreBuiltInMacroNames()
    {
        foreach (var (name, _, _) in Symbols)
        {
            var definition = @"\" + name + "{x}";
            var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand" + definition));
            Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
            LatexMacros.Parse(@"\renewcommand" + definition);
        }
    }

    [Fact] // T10
    public void CompletionIncludesOnlyStrictSymbols()
    {
        var commands = LatexVocabulary.Build(LatexMacros.Empty).Commands;
        foreach (var (name, _, _) in Symbols) Assert.Contains(name, commands);
        Assert.DoesNotContain(OldStyleName, commands);
    }
}
