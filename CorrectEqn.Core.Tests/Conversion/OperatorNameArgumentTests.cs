using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class OperatorNameArgumentTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;

    private static XElement Convert(string body, MathMode mode = MathMode.Inline) =>
        OmmlConverter.Convert(new LatexInput(body, mode));

    private static XElement NameText(XElement paragraph)
    {
        var name = Assert.Single(paragraph.Descendants(M + "fName"));
        var item = Assert.Single(name.Elements());
        // A subscript or limit wraps the run and puts its own text outside the base.
        var run = item.Name == M + "r" ? item : Assert.Single(Assert.Single(item.Elements(M + "e")).Elements());
        Assert.Equal(M + "r", run.Name);
        Assert.Equal("p", (string?)Assert.Single(run.Elements(M + "rPr").Elements(M + "sty")).Attribute(M + "val"));
        return Assert.Single(run.Elements(M + "t"));
    }

    [Theory] // P1
    [InlineData(@"\operatorname{tr}A", "tr")]
    [InlineData(@"\operatorname*{arg\,max}_x f", "arg\u2009max")]
    [InlineData(@"\operatornamewithlimits{arg\,max}_x f", "arg\u2009max")]
    [InlineData(@"\operatorname{a\thinspace b}x", "a\u2009b")]
    [InlineData(@"\operatorname{a b}x", "ab")]
    [InlineData("\\operatorname{a\u2009b}x", "ab")]
    [InlineData("\\operatorname{a\u00A0b}x", "ab")]
    [InlineData(@"\operatorname{a\!b}x", "ab")]
    [InlineData(@"\operatorname{a\negthinspace\negmedspace\negthickspace b}x", "ab")]
    [InlineData(@"\operatorname{a{}b}x", "ab")]
    [InlineData(@"\operatorname{a{b}c}x", "abc")]
    [InlineData(@"\operatorname{a\ b}x", "a b")]
    [InlineData(@"\operatorname{a~b}x", "a\u00A0b")]
    [InlineData(@"\operatorname{a\nobreakspace b}x", "a\u00A0b")]
    [InlineData(@"\operatorname{a\:b}x", "a\u205Fb")]
    [InlineData(@"\operatorname{a\medspace b}x", "a\u205Fb")]
    [InlineData(@"\operatorname{a\;b}x", "a\u2004b")]
    [InlineData(@"\operatorname{a\thickspace b}x", "a\u2004b")]
    [InlineData(@"\operatorname{a\enspace b}x", "a\u2002b")]
    [InlineData(@"\operatorname{a\quad b}x", "a\u2003b")]
    [InlineData(@"\operatorname{a\qquad b}x", "a\u2003\u2003b")]
    [InlineData(@"\operatorname{a\,\,b}x", "a\u2009\u2009b")]
    [InlineData(@"\operatorname{a-b*c'd.e/f:g}x", "a-b*c'd.e/f:g")]
    [InlineData(@"\operatorname{a''b}x", "a''b")]
    [InlineData(@"\operatorname{\{x\}\#\%\&\_\$}y", "{x}#%&_$")]
    [InlineData(@"\operatorname{a\$b}x", "a$b")]
    [InlineData(@"\operatorname{\alpha\Delta}x", "\u03B1\u0394")]
    [InlineData(@"\operatorname{\tcohm}x", "\u2126")]
    [InlineData("\\operatorname{a\uD835\uDD38b}x", "a\uD835\uDD38b")]
    [InlineData("\\operatorname{a%c\nb}x", "ab")]
    [InlineData(@"\operatorname{}x", "")]
    public void ReadsOneUprightName(string body, string expected) =>
        Assert.Equal(expected, NameText(Convert(body)).Value);

    [Theory] // P1, P2
    [InlineData(@"\operatorname{a\backslash b}x", "a\\b", 1, MathMode.Inline)]
    [InlineData(@"\operatorname{a\backslash b}x", "a\\b", 1, MathMode.Display)]
    [InlineData(@"\operatorname{\backslash}x", "\\", 0, MathMode.Inline)]
    [InlineData(@"\operatorname{\backslash}x", "\\", 0, MathMode.Display)]
    public void BackslashIsOneLiteralCharacter(string body, string expected, int index, MathMode mode)
    {
        var name = NameText(Convert(body, mode)).Value;
        Assert.Equal(expected, name);
        Assert.Equal(0x5C, (int)name[index]);
    }

    [Theory] // P3
    [InlineData(@"\DeclareMathOperator{\x}{a\,b}", @"\x y", @"\operatorname{a\,b}y", MathMode.Inline)]
    [InlineData(@"\DeclareMathOperator{\x}{a\,b}", @"\x y", @"\operatorname{a\,b}y", MathMode.Display)]
    [InlineData(@"\DeclareMathOperator*{\x}{a\,b}", @"\x_n y", @"\operatorname*{a\,b}_n y", MathMode.Display)]
    public void DeclaredNameMatchesExplicitOperator(string definition, string body, string expected, MathMode mode)
    {
        var paragraph = OmmlConverter.Convert(new LatexInput(body, mode), LatexMacros.Parse(definition));
        Assert.True(XNode.DeepEquals(Convert(expected, mode), paragraph));
        Assert.Equal("a\u2009b", NameText(paragraph).Value);
    }

    [Fact] // P4
    public void ApproximateConversionReadsTheSameName()
    {
        var input = new LatexInput(@"\operatorname{arg\,max}x", MathMode.Inline);
        var paragraph = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty).Paragraph;
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(input), paragraph));
        Assert.Equal("arg\u2009max", NameText(paragraph).Value);
    }

    private static EquationReading ReadError(string text)
    {
        var reading = EquationSource.Read(text, () => true, LatexMacros.Empty);
        Assert.Equal(EquationReadingKind.Error, reading.Kind);
        Assert.Null(reading.Approximation);
        return reading;
    }

    [Theory] // E1
    [InlineData(@"\operatorname{a^b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\operatorname{a_b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\operatorname{a&b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\operatorname{a#b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\operatorname{a$b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\operatorname{a\\b}x", LatexErrorKind.MisplacedToken, 15)]
    [InlineData(@"\operatorname{\mathrm{y}}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{\frac12}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{\sum}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{\text{a}}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{\color{red}a}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{\limits}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{\operatorname{x}}x", LatexErrorKind.MisplacedToken, 14)]
    [InlineData(@"\operatorname{a  ^b}x", LatexErrorKind.MisplacedToken, 17)]
    [InlineData(@"\operatorname{\alhpa}x", LatexErrorKind.UnsupportedCommand, 14, @"\alhpa", @"$\operatorname{\alpha}x$")]
    [InlineData(@"\operatorname{\rm a}x", LatexErrorKind.UnsupportedCommand, 14, @"\rm")]
    [InlineData(@"\operatorname{\@}x", LatexErrorKind.UnsupportedCommand, 14, @"\@")]
    [InlineData(@"\operatorname{\varinjlim}x", LatexErrorKind.UnsupportedCommand, 14, @"\varinjlim", null, LatexErrorKind.MisplacedToken)]
    [InlineData(@"\operatorname{a", LatexErrorKind.UnbalancedGroup, 15)]
    [InlineData(@"\operatorname*{x", LatexErrorKind.UnbalancedGroup, 16)]
    [InlineData(@"\operatorname x", LatexErrorKind.MissingArgument, 14, @"\operatorname")]
    public void ReportsOffendingToken(string body, LatexErrorKind kind, int position, string? detail = null,
        string? correction = null, LatexErrorKind? approximateKind = null)
    {
        var input = new LatexInput(body, MathMode.Inline);
        var strict = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input));
        Assert.Equal(kind, strict.Kind);
        Assert.Equal(position, strict.Position);
        Assert.Equal(detail, strict.Detail);

        var approximate = Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty));
        Assert.Equal(approximateKind ?? kind, approximate.Kind);
        Assert.Equal(position, approximate.Position);
        Assert.Equal(approximateKind is null ? detail : null, approximate.Detail);
        Assert.Equal(correction, ReadError("$" + body + "$").Correction?.Text);
    }

    [Fact] // E2
    public void CorrectsTheNameWithoutDelimiters()
    {
        var reading = ReadError(@"\operatorname{\alhpa}x");
        Assert.Equal(@"\operatorname{\alpha}x", reading.Correction?.Text);
    }

    [Fact]
    public void ReportsTheFirstUnknownCommandInsideTheName()
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(@"\operatorname{\alhpa} + \alhpa"));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(14, error.Position);
        Assert.Equal(@"\alhpa", error.Detail);
    }

    private static string Write(XElement paragraph, MathMode mode) =>
        OmmlLatexWriter.Write(Assert.Single(paragraph.Descendants(M + "oMath")), mode);

    private static XElement AssertRoundTrip(XElement paragraph, string expected, MathMode mode)
    {
        var written = Write(paragraph, mode);
        Assert.Equal(expected, written);
        var converted = Convert(written, mode);
        Assert.True(XNode.DeepEquals(paragraph, converted));
        return converted;
    }

    [Theory] // W1, W2
    [InlineData(@"\operatorname*{arg\,max}_x f", @"\operatorname{arg\,max}_{x}f")]
    [InlineData(@"\operatorname{a b}x", @"\operatorname{ab}x")]
    [InlineData(@"\operatorname{a\ b}x")]
    [InlineData(@"\operatorname{a\ \ b}x")]
    [InlineData(@"\operatorname{a~b}x", @"\operatorname{a\nobreakspace b}x")]
    [InlineData(@"\operatorname{a\nobreakspace b}x")]
    [InlineData(@"\operatorname{a\quad b}x")]
    [InlineData(@"\operatorname{a\quad1}x")]
    [InlineData(@"\operatorname{a\qquad b}x", @"\operatorname{a\quad\quad b}x")]
    [InlineData(@"\operatorname{a\enspace b}x")]
    [InlineData(@"\operatorname{a\:b\;c}x")]
    [InlineData(@"\operatorname{\{x\}\#\%\&\_\$}y")]
    [InlineData(@"\operatorname{a\%b}x")]
    [InlineData(@"\operatorname{a-b*c'd}x")]
    [InlineData(@"\operatorname{a:b|c/d<e\colon f\vert g}x", @"\operatorname{a:b|c/d<e:f|g}x")]
    [InlineData(@"\operatorname{\alpha}x")]
    [InlineData(@"\operatorname{a\alpha}x")]
    [InlineData(@"\operatorname{a\alpha b}x")]
    [InlineData(@"\operatorname{\Delta\ldots}x", @"\operatorname{\Delta\dots}x")]
    [InlineData(@"\operatorname{\tcohm}x", "\\operatorname{\u2126}x")]
    [InlineData("\\operatorname{a\uD835\uDD38b}x")]
    [InlineData("\\operatorname{\u2212\u2217\u2032\u2033}x")]
    [InlineData(@"\operatorname{\backslash}x")]
    [InlineData(@"\operatorname{a\backslash b}x")]
    [InlineData(@"\operatorname{a\backslash,b}x")]
    [InlineData(@"\operatorname{\backslash\ }x")]
    [InlineData(@"\operatorname{\backslash backslash}x")]
    [InlineData(@"\operatorname*{arg\,max}_x f", @"\operatorname*{arg\,max}_{x}f", MathMode.Display)]
    [InlineData(@"\operatorname*{a\backslash b}_x f", @"\operatorname*{a\backslash b}_{x}f", MathMode.Display)]
    public void WritesCanonicalName(string body, string? expected = null, MathMode mode = MathMode.Inline) =>
        AssertRoundTrip(Convert(body, mode), expected ?? body, mode);

    private static XElement LegacyParagraph(string body, string name, MathMode mode = MathMode.Inline)
    {
        var paragraph = Convert(body, mode);
        NameText(paragraph).Value = name;
        return paragraph;
    }

    [Theory] // W3, W4
    [InlineData(@"\operatorname*{z}_x f", @"arg\,max", @"\operatorname{arg\backslash,max}_{x}f")]
    [InlineData(@"\operatorname{z}x", "a b", @"\operatorname{a\ b}x")]
    [InlineData(@"\operatorname{z}x", @"a\ b", @"\operatorname{a\backslash\ b}x")]
    [InlineData(@"\operatorname{z}x", @"a\quad b", @"\operatorname{a\backslash quad\ b}x")]
    [InlineData(@"\operatorname{z}x", @"a\quad1", @"\operatorname{a\backslash quad1}x")]
    [InlineData(@"\operatorname{z}x", @"a\:b\;c", @"\operatorname{a\backslash:b\backslash;c}x")]
    [InlineData(@"\operatorname{z}y", @"\{x\}\#\%\&\_\$", @"\operatorname{\backslash\{x\backslash\}\backslash\#\backslash\%\backslash\&\backslash\_\backslash\$}y")]
    [InlineData(@"\operatorname{z}x", @"\alpha", @"\operatorname{\backslash alpha}x")]
    [InlineData(@"\operatorname{z}x", @"\backslash", @"\operatorname{\backslash backslash}x")]
    [InlineData(@"\operatorname*{z}_n a", @"\mathrm{y}", @"\operatorname{\backslash mathrm\{y\}}_{n}a")]
    [InlineData(@"\operatorname{z}x", @"a:b|c/d<e\colon f\vert g", @"\operatorname{a:b|c/d<e\backslash colon\ f\backslash vert\ g}x")]
    [InlineData(@"\operatorname{z}x", "a-b*c'd", @"\operatorname{a-b*c'd}x")]
    public void PreservesLiteralLegacyName(string body, string name, string expected)
    {
        var converted = AssertRoundTrip(LegacyParagraph(body, name), expected, MathMode.Inline);
        Assert.Equal(name, NameText(converted).Value);
    }

    [Theory] // W5
    [InlineData("a~b")]
    [InlineData("a^b")]
    [InlineData("a\tb")]
    public void RefusesLegacyNameWithoutSpelling(string name)
    {
        var paragraph = LegacyParagraph(@"\operatorname{z}x", name);
        Assert.Throws<OmmlNotWritableException>(() => Write(paragraph, MathMode.Inline));
    }

    [Fact] // W6
    public void RewritingLegacyDisplayNameRestoresIntendedSpacing()
    {
        var paragraph = LegacyParagraph(@"\operatorname*{z}_x f", @"arg\,max", MathMode.Display);
        var written = Write(paragraph, MathMode.Display);
        Assert.Equal(@"\operatorname*{arg\backslash,max}_{x}f", written);
        var edited = written.Replace(@"\backslash,", @"\,");
        Assert.True(XNode.DeepEquals(Convert(@"\operatorname*{arg\,max}_x f", MathMode.Display), Convert(edited, MathMode.Display)));
    }

    private static string Groups(int count, string body) => new string('{', count) + body + new string('}', count);

    public static TheoryData<string, int?> NestingCases()
    {
        static string Name(int count) => @"\operatorname{" + Groups(count, "x") + "}y";
        return new TheoryData<string, int?>
        {
            { Groups(255, "x"), 255 },
            { Name(254), null },
            { Name(255), 268 },
            { Groups(200, Name(54)), null },
            { Groups(200, Name(55)), 268 },
            { Groups(254, Name(0)), 270 },
            { @"\sin(" + Name(253) + ")", null },
            { @"\sin(" + Name(254) + ")", 272 },
        };
    }

    [Theory] // L1
    [MemberData(nameof(NestingCases))]
    public void InnerGroupsShareTheNestingLimit(string body, int? errorPosition)
    {
        if (errorPosition is null)
        {
            Assert.Contains(Convert(body).Descendants(M + "fName"), name => name.Value == "x");
            return;
        }
        var error = Assert.Throws<LatexConversionException>(() => Convert(body));
        Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
        Assert.Equal(errorPosition, error.Position);
        ReadError(body);
    }
}
