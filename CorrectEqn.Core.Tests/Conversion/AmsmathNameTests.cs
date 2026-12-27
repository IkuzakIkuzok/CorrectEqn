using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AmsmathNameTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private static readonly string[] Accents = ["Hat", "Check", "Tilde", "Acute", "Grave", "Dot", "Ddot", "Breve", "Bar", "Vec"];
    private static readonly string[] StrictNames = ["injlim", "projlim", "coth", "operatornamewithlimits", "hdots", .. Accents];
    private static readonly MathMode[] Modes = [MathMode.Inline, MathMode.Display];
    private static readonly string[] FunctionPlaces =
    [
        "X", "X x", "X(x)", "X_n a_n", "X^n a", "X_n^m a", @"X\limits_n a", @"X\nolimits_n a", "X x+y", "a X b",
        @"\frac{X x}{2}", "X{x}", @"X\frac{1}{2}", "2X x", "X X x", "x^{X_n a}", @"\color{red}X_n a",
    ];

    private static string Command(string name) => @"\" + name;

    private static XElement Convert(string body, MathMode mode) => OmmlConverter.Convert(new LatexInput(body, mode));

    public static TheoryData<string, string, MathMode> Spellings()
    {
        string[] accentPlaces =
        [
            "X", "a X b", "X^2", "x_X", "5X", "X5", @"\frac{X}{2}", @"\sqrt{X}", "(X)", "a+X", "X+b", "a=X",
            @"\left(X\right)", "X_i^2", @"\sum X", @"\color{red}X", "{X}", "X X",
        ];
        var data = new TheoryData<string, string, MathMode>();
        void Add(string name, string equivalent, string[] places)
        {
            foreach (var place in places)
                foreach (var mode in Modes)
                    data.Add(place.Replace("X", Command(name)), place.Replace("X", Command(equivalent)), mode);
        }

        Add("injlim", "operatorname*{inj\u2009lim}", FunctionPlaces);
        Add("projlim", "operatorname*{proj\u2009lim}", FunctionPlaces);
        Add("liminf", "operatorname*{lim\u2009inf}", FunctionPlaces);
        Add("limsup", "operatorname*{lim\u2009sup}", FunctionPlaces);
        Add("coth", "operatorname{coth}", FunctionPlaces);
        Add(@"operatornamewithlimits{arg\,max}", @"operatorname*{arg\,max}", FunctionPlaces);
        Add("operatornamewithlimits{Tr}", "operatorname*{Tr}", FunctionPlaces);
        foreach (var accent in Accents) Add(accent + "{x}", accent.ToLowerInvariant() + "{x}", accentPlaces);
        Add("Hat x", "hat x", accentPlaces);
        Add("Hat{" + Command("Vec") + "{AB}}", @"hat{\vec{AB}}", accentPlaces);
        Add("hdots", "ldots", accentPlaces);
        return data;
    }

    [Theory] // N1, N6, N8, N11, N13, S2
    [MemberData(nameof(Spellings))]
    public void StrictSpellingMatchesEquivalent(string input, string equivalent, MathMode mode)
    {
        if (equivalent is @"\operatorname{coth}\limits_n a" or @"\operatorname{coth}\nolimits_n a")
        {
            foreach (var body in new[] { input, equivalent, input.Replace("coth", "cosh") })
                Assert.Equal(LatexErrorKind.MisplacedToken, Assert.Throws<LatexConversionException>(() => Convert(body, mode)).Kind);
            return;
        }
        Assert.Equal(Convert(equivalent, mode).ToString(), Convert(input, mode).ToString());
    }

    [Theory] // N2, S1
    [InlineData("injlim", "inj\u2009lim", MathMode.Display)]
    [InlineData("projlim", "proj\u2009lim", MathMode.Display)]
    [InlineData("liminf", "lim\u2009inf", MathMode.Display)]
    [InlineData("liminf", "lim\u2009inf", MathMode.Inline)]
    [InlineData("limsup", "lim\u2009sup", MathMode.Display)]
    [InlineData("limsup", "lim\u2009sup", MathMode.Inline)]
    public void LimitNameIsOneUprightRun(string name, string expected, MathMode mode)
    {
        var function = Assert.Single(Convert(Command(name), mode).Descendants(M + "func"));
        var run = Assert.Single(Assert.Single(function.Elements(M + "fName")).Elements());
        Assert.Equal(M + "r", run.Name);
        Assert.Equal(expected, Assert.Single(run.Elements(M + "t")).Value);
        Assert.Equal("p", (string?)Assert.Single(run.Elements(M + "rPr").Elements(M + "sty")).Attribute(M + "val"));
    }

    [Theory] // S3
    [InlineData("varliminf", "liminf", "lim\u2009inf")]
    [InlineData("varlimsup", "limsup", "lim\u2009sup")]
    public void ApproximateLimitHasThinSpace(string variant, string name, string expected)
    {
        var input = new LatexInput(Command(variant) + "_n a", MathMode.Display);
        var paragraph = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty).Paragraph;
        Assert.Equal(Convert(Command(name) + "_n a", MathMode.Display).ToString(), paragraph.ToString());
        Assert.Equal(expected, Assert.Single(paragraph.Descendants(M + "fName")).Descendants(M + "t").First().Value);
    }

    [Fact] // N3
    public void DisplaySubscriptGoesBelowName()
    {
        var name = Assert.Single(Convert(Command("injlim") + "_n A_n", MathMode.Display).Descendants(M + "fName"));
        var lower = Assert.Single(name.Elements(M + "limLow"));
        Assert.Equal("n", Assert.Single(lower.Elements(M + "lim")).Value);
    }

    public static TheoryData<string, MathMode, string> ReadBack()
    {
        var inj = Command("injlim");
        var proj = Command("projlim");
        var coth = Command("coth");
        var argMax = Command("operatornamewithlimits") + @"{arg\,max}_x f";
        const MathMode display = MathMode.Display;
        const MathMode inline = MathMode.Inline;
        return new TheoryData<string, MathMode, string>
        {
            // N4
            { inj + "_n A_n", display, inj + "_{n}A_{n}" },
            { inj + "_n A_n", inline, inj + "_{n}A_{n}" },
            { proj + "_{n} A_n", display, proj + "_{n}A_{n}" },
            { inj + @"\nolimits_n A", display, inj + @"\nolimits_{n}A" },
            { inj + @"\nolimits_n A", inline, inj + "_{n}A" },
            { inj + @"\limits_n A", display, inj + "_{n}A" },
            { inj + @"\limits_n A", inline, inj + @"\limits_{n}A" },
            { @"\boldsymbol{" + inj + "}_n A", display, @"\boldsymbol{" + inj + "}_{n}A" },
            // N5
            { "\\operatorname*{inj\u2009lim}_n A", display, inj + "_{n}A" },
            { "\\operatorname*{inj\u2009lim}_n A", inline, inj + "_{n}A" },
            { "\\operatorname{inj\u2009lim}_n A", display, inj + @"\nolimits_{n}A" },
            { "\\operatorname{inj\u2009lim}_n A", inline, inj + "_{n}A" },
            { "\\operatorname{proj\u2009lim}_n A", display, proj + @"\nolimits_{n}A" },
            { "\\operatorname{proj\u2009lim}_n A", inline, proj + "_{n}A" },
            { @"\operatorname*{inj lim}_n A", display, @"\operatorname*{inj lim}_{n}A" },
            { @"\operatorname*{injlim}_n A", display, @"\operatorname*{injlim}_{n}A" },
            { @"\operatorname{projlim}_n A", display, @"\operatorname{projlim}_{n}A" },
            // N7
            { coth + " x", inline, coth + " x" },
            { @"\operatorname{coth}x", inline, coth + " x" },
            { @"\operatorname*{coth}_n A", display, @"\operatorname*{coth}_{n}A" },
            { @"\operatorname*{coth}_n A", inline, coth + "_{n}A" },
            { @"\operatorname{coth}_n A", display, coth + "_{n}A" },
            { @"\operatorname{coth}_n A", inline, coth + "_{n}A" },
            { coth + "_n A", display, coth + "_{n}A" },
            { coth + "_n A", inline, coth + "_{n}A" },
            // N10, N14
            { argMax, display, @"\operatorname*{arg\,max}_{x}f" },
            { argMax, inline, @"\operatorname{arg\,max}_{x}f" },
            { Command("Hat") + "{x}", inline, @"\hat{x}" },
            { Command("Vec") + " x", inline, @"\vec{x}" },
            { "a," + Command("hdots") + ",b", inline, @"a,\dots,b" },
            // S6
            { @"\operatorname*{liminf}_n a", display, @"\operatorname*{liminf}_{n}a" },
            { @"\operatorname*{liminf}_n a", inline, @"\operatorname{liminf}_{n}a" },
            { @"\operatorname{limsup}x", display, @"\operatorname{limsup}x" },
        };
    }

    [Theory]
    [MemberData(nameof(ReadBack))]
    public void WriterUsesCanonicalSpellingAndPreservesOmml(string input, MathMode mode, string expected)
        => AssertReadBack(Convert(input, mode), mode, expected);

    public static TheoryData<string, MathMode, string, string> LimitReadBack()
    {
        var inf = Command("liminf");
        var sup = Command("limsup");
        const MathMode display = MathMode.Display;
        const MathMode inline = MathMode.Inline;
        return new TheoryData<string, MathMode, string, string>
        {
            { inf + "_n a_n", display, inf + "_{n}a_{n}", @"\operatorname*{liminf}_{n}a_{n}" },
            { inf + "_n a_n", inline, inf + "_{n}a_{n}", @"\operatorname{liminf}_{n}a_{n}" },
            { sup + "_{n} a_n", display, sup + "_{n}a_{n}", @"\operatorname*{limsup}_{n}a_{n}" },
            { sup + "_{n} a_n", inline, sup + "_{n}a_{n}", @"\operatorname{limsup}_{n}a_{n}" },
            { inf + @"\nolimits_n a", display, inf + @"\nolimits_{n}a", @"\operatorname{liminf}_{n}a" },
            { inf + @"\nolimits_n a", inline, inf + "_{n}a", @"\operatorname{liminf}_{n}a" },
            { sup + @"\limits_n a", display, sup + "_{n}a", @"\operatorname*{limsup}_{n}a" },
            { sup + @"\limits_n a", inline, sup + @"\limits_{n}a", @"\operatorname*{limsup}\limits_{n}a" },
            { @"\boldsymbol{" + inf + "}_n a", display, @"\boldsymbol{" + inf + "}_{n}a", @"\boldsymbol{\operatorname{liminf}}_{n}a" },
            { @"\boldsymbol{" + inf + "}_n a", inline, @"\boldsymbol{" + inf + "}_{n}a", @"\boldsymbol{\operatorname{liminf}}_{n}a" },
        };
    }

    [Theory] // S4, S5
    [MemberData(nameof(LimitReadBack))]
    public void WriterPreservesSpacedAndLegacyLimitNames(string input, MathMode mode, string expected, string legacy)
    {
        var paragraph = Convert(input, mode);
        AssertReadBack(paragraph, mode, expected);

        var name = Assert.Single(paragraph.Descendants(M + "fName")).Descendants(M + "t").First();
        Assert.Contains("\u2009", name.Value);
        name.Value = name.Value.Replace("\u2009", "");
        AssertReadBack(paragraph, mode, legacy);
    }

    private static void AssertReadBack(XElement paragraph, MathMode mode, string expected)
    {
        var original = paragraph.ToString();
        var written = OmmlLatexWriter.Write(Assert.Single(paragraph.Descendants(M + "oMath")), mode);
        Assert.Equal(expected, written);
        Assert.Equal(original, Convert(written, mode).ToString());
    }

    [Theory] // N9, N12, N15
    [InlineData("", "operatornamewithlimits", " x", LatexErrorKind.MissingArgument, 24)]
    [InlineData("a+", "operatornamewithlimits", "*{x}", LatexErrorKind.MissingArgument, 25)]
    [InlineData("", "operatornamewithlimits", "", LatexErrorKind.MissingArgument, 23)]
    [InlineData("", "Hat", "", LatexErrorKind.MissingArgument, 4)]
    [InlineData("", "Vec", "", LatexErrorKind.MissingArgument, 4)]
    [InlineData("", "varinjlim", "_n A", LatexErrorKind.UnsupportedCommand, 0)]
    [InlineData("x+", "varprojlim", "", LatexErrorKind.UnsupportedCommand, 2)]
    public void StrictErrorIdentifiesTypedCommand(string prefix, string name, string suffix, LatexErrorKind kind, int position)
    {
        var body = prefix + Command(name) + suffix;
        var error = Assert.Throws<LatexConversionException>(() => Convert(body, MathMode.Inline));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(Command(name), error.Detail);
        Assert.Equal(position, error.Position);
    }

    [Theory] // N16
    [InlineData("varinjlim", "injlim")]
    [InlineData("varprojlim", "projlim")]
    public void VariantUsesLimitFunctionAndReportsOneApproximation(string name, string replacement)
    {
        foreach (var place in FunctionPlaces)
        {
            foreach (var mode in Modes)
            {
                var input = new LatexInput(place.Replace("X", Command(name)), mode);
                var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
                var expected = Convert(place.Replace("X", Command(replacement)), mode);
                Assert.Equal(expected.ToString(), result.Paragraph.ToString());
                var entry = Assert.Single(result.Approximations);
                Assert.Equal(Command(name), entry.Command);
                Assert.Equal(Command(name), entry.Original);
                Assert.Equal(Command(replacement), entry.Replacement);
            }
        }
    }

    [Fact] // N17
    public void StrictNamesReadAsEquations()
    {
        foreach (var name in StrictNames)
        {
            var argument = name is "injlim" or "projlim" or "coth" or "hdots" ? "" : "{x}";
            var reading = EquationSource.Read(Command(name) + argument, () => false, LatexMacros.Empty);
            Assert.Equal(EquationReadingKind.Equation, reading.Kind);
        }
    }

    [Theory] // N18
    [InlineData("injlim")]
    [InlineData("Hat")]
    [InlineData("hdots")]
    [InlineData("coth")]
    [InlineData("operatornamewithlimits")]
    public void StrictNamesAreBuiltIn(string name)
    {
        var definition = Command(name) + "{x}";
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand" + definition));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        LatexMacros.Parse(@"\renewcommand" + definition);
    }

    [Fact] // N19
    public void VocabularyOffersOnlyStrictNames()
    {
        var commands = LatexVocabulary.Build(LatexMacros.Empty).Commands;
        foreach (var name in StrictNames) Assert.Contains(name, commands);
        Assert.DoesNotContain("varinjlim", commands);
        Assert.DoesNotContain("varprojlim", commands);
    }
}
