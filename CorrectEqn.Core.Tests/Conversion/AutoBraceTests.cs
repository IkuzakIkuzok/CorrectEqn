using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AutoBraceTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static XElement Convert(string source, MathMode mode = MathMode.Inline)
        => OmmlConverter.Convert(new LatexInput(source, mode));

    public static TheoryData<string, string, string, string> Pairs => new()
    {
        { "(", ")", "(", ")" },
        { "[", "]", "[", "]" },
        { @"\{", @"\}", @"\{", @"\}" },
        { @"\lbrace", @"\rbrace", @"\lbrace", @"\rbrace" },
        { "<", ">", @"\langle", @"\rangle" },
        { @"\langle", @"\rangle", @"\langle", @"\rangle" },
        { @"\|", @"\|", @"\|", @"\|" },
        { @"\Vert", @"\Vert", @"\Vert", @"\Vert" },
        { "|", "|", "|", "|" },
        { @"\vert", @"\vert", @"\vert", @"\vert" },
    };

    [Theory] // A1, A7
    [MemberData(nameof(Pairs))]
    public void DelimiterPairs(string opening, string closing, string left, string right)
    {
        Equal(@"\ab" + opening + " x " + closing, @"\left" + left + " x " + @"\right" + right);
        Equal(@"\ab*" + opening + " x " + closing, left + " x " + right);
    }

    private static void Equal(string source, string expected, MathMode mode = MathMode.Inline)
        => Assert.True(XNode.DeepEquals(Convert(expected, mode), Convert(source, mode)), source);

    [Theory] // A2-A5, A7
    [InlineData(@"\ab (x)", @"\left(x\right)")]
    [InlineData("\\ab % c\n(x)", @"\left(x\right)")]
    [InlineData(@"\ab( x )", @"\left(x\right)")]
    [InlineData(@"\ab(f(x))", @"\left(f(x)\right)")]
    [InlineData(@"\ab[a[b]c]", @"\left[a[b]c\right]")]
    [InlineData(@"\ab(a{)}b)", @"\left(a{)}b\right)")]
    [InlineData(@"\ab<a<b>>", @"\left\langle a<b>\right\rangle")]
    [InlineData(@"\ab(\ab(x))", @"\left(\left(x\right)\right)")]
    [InlineData(@"\ab|a|b|", @"\left|a\right|b|")]
    [InlineData(@"\ab(a\middle|b)", @"\left(a\middle|b\right)")]
    [InlineData(@"\ab(\frac{a}{b})^2", @"\left(\frac{a}{b}\right)^2")]
    [InlineData(@"\ab(x)_i^2", @"\left(x\right)_i^2")]
    [InlineData(@"\color{red}\ab(x)y", @"\color{red}\left(x\right)y")]
    [InlineData(@"\ab(\color{red}x)y", @"\left(\color{red}x\right)y")]
    [InlineData(@"\textcolor{red}{\ab(x)}", @"\textcolor{red}{\left(x\right)}")]
    [InlineData(@"\mathbf{\ab(x)}", @"\mathbf{\left(x\right)}")]
    [InlineData(@"\boldsymbol{\ab(\alpha)}", @"\boldsymbol{\left(\alpha\right)}")]
    [InlineData(@"\sum_i \ab(a+b)=c", @"\sum_i \left(a+b\right)=c")]
    [InlineData(@"\frac{\ab(x)}{2}", @"\frac{\left(x\right)}{2}")]
    [InlineData(@"\ab*(f(x))", "(f(x))")]
    [InlineData(@"\ab*(x)^2", "(x)^2")]
    [InlineData(@"\ab\Big[x]^2", @"\bigl[x\bigr]^2")]
    [InlineData(@"{\ab*(x)}^2", @"{(x)}^2")]
    [InlineData(@"\pab*{\sum x}y", @"({\sum x})y")]
    [InlineData(@"\pab[big]{\sum x}y", @"\bigl({\sum x}\bigr)y")]
    [InlineData(@"\pab*{x}^2", @"(x)^2")]
    [InlineData(@"\pab{a{b}c}", @"\left(a{b}c\right)")]
    [InlineData("\\ab(x % comment\n)", @"\left(x\right)")]
    [InlineData(@"\ab*(\sum x)y", @"({\sum x})y")]
    [InlineData(@"\ab\big(\sin x)y", @"\bigl({\sin x}\bigr)y")]
    [InlineData(@"\pab{a\middle|b}", @"\left(a\middle|b\right)")]
    [InlineData(@"\ab(\pab*{\sum x}y)z", @"\left(({\sum x})y\right)z")]
    [InlineData(@"\ab*(\color{red}x)^2y", @"(\textcolor{red}{x}\textcolor{red}{)}^2y")]
    [InlineData(@"\pab*{\color{red}x}^2y", @"(\color{red}x)^2y")]
    [InlineData(@"\ab(\left[x\right])y", @"\left(\left[x\right]\right)y")]
    public void EquivalentSpellings(string source, string expected) => Equal(source, expected);

    [Fact] // A6
    public void DisplayTag() => Equal(@"\ab(x) \tag{1}", @"\left(x\right) \tag{1}", MathMode.Display);

    [Theory] // A8
    [InlineData("big")]
    [InlineData("Big")]
    [InlineData("bigg")]
    [InlineData("Bigg")]
    [InlineData("biggg")]
    [InlineData("Biggg")]
    public void Sizes(string size) => Equal(@"\ab\" + size + "(x)", @"\bigl(x\bigr)");

    [Theory] // A9
    [InlineData(@"\ab*(\color{red}x)y")]
    [InlineData(@"\ab\big(\color{red}x)y")]
    public void PlainDelimitedColorScope(string source)
    {
        var runs = Convert(source).Descendants(M + "r").ToArray();
        Assert.Equal(["(", "x", ")", "y"], runs.Select(run => run.Element(M + "t")!.Value));
        Assert.Equal([null, "FF0000", "FF0000", null], runs.Select(run => (string?)run.Element(W + "rPr")?.Element(W + "color")?.Attribute(W + "val")));
    }

    [Theory] // A10-A12
    [InlineData("pab", "(", ")")]
    [InlineData("bab", "[", "]")]
    [InlineData("Bab", @"\lbrace", @"\rbrace")]
    [InlineData("vab", @"\vert", @"\vert")]
    [InlineData("aab", @"\langle", @"\rangle")]
    [InlineData("Vab", @"\Vert", @"\Vert")]
    public void NamedCommands(string command, string opening, string closing)
    {
        var name = @"\" + command;
        var growing = @"\left" + opening + " x " + @"\right" + closing;
        var plain = opening + " x " + closing;
        Equal(name + "{x}", growing);
        Equal(name + " x", growing);
        foreach (var modifier in new[] { "*", "[big]", " [Big] ", "*[big]", "[bigg]", "[Bigg]", "[biggg]", "[Biggg]", "*[huge]" })
            Equal(name + modifier + "{x}", plain);
        Equal(name + @"*{\color{red}x}y", opening + @" \color{red}x " + closing + " y");
        Equal(name + @"[big]{\color{red}x}y", @"\bigl" + opening + @" \color{red}x \bigr" + closing + " y");
        Equal(name + @"{\color{red}x}y", @"\left" + opening + @" \color{red}x \right" + closing + " y");
    }

    [Fact] // A13
    public void MacroAndApproximation()
    {
        var macros = LatexMacros.Parse(@"\newcommand\p[1]{\ab(#1)}");
        Assert.True(XNode.DeepEquals(Convert(@"\left(x\right)"), OmmlConverter.Convert(new LatexInput(@"\p{x}", MathMode.Inline), macros)));
        var result = OmmlConverter.ConvertApproximately(new LatexInput(@"\ab(x)", MathMode.Inline), LatexMacros.Parse(""));
        Assert.True(XNode.DeepEquals(Convert(@"\ab(x)"), result.Paragraph));
        Assert.Empty(result.Approximations);
    }

    [Theory] // A14-A16
    [InlineData(@"\ab(x", 3, ")")]
    [InlineData(@"a+\ab<x", 5, ">")]
    [InlineData(@"\ab\{x", 3, @"\}")]
    [InlineData(@"\ab\langle x", 3, @"\rangle")]
    [InlineData(@"\ab|x", 3, "|")]
    [InlineData(@"{\ab(x})", 4, ")")]
    [InlineData(@"\ab(f(x)", 3, ")")]
    [InlineData(@"\ab*(x", 4, ")")]
    [InlineData(@"\ab\big(x", 7, ")")]
    public void Unclosed(string source, int position, string detail)
        => Error(source, LatexErrorKind.UnclosedDelimiter, position, detail);

    [Fact] // A17
    public void MacroErrorPosition()
    {
        var macros = LatexMacros.Parse(@"\newcommand\p{\ab(x}");
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(@"a+\p", MathMode.Inline), macros));
        Assert.Equal(LatexErrorKind.UnclosedDelimiter, error.Kind);
        Assert.Equal(2, error.Position);
    }

    [Theory] // A18
    [InlineData(@"\ab x)", 4)]
    [InlineData(@"\ab*x", 4)]
    [InlineData(@"\ab\big x", 8)]
    [InlineData(@"\ab\foo(x)", 3)]
    public void Invalid(string source, int position) => Error(source, LatexErrorKind.InvalidDelimiter, position, null);

    [Theory] // A19-A20
    [InlineData(@"\ab", LatexErrorKind.MissingArgument, 3, @"\ab")]
    [InlineData(@"{\ab}", LatexErrorKind.MissingArgument, 4, @"\ab")]
    [InlineData(@"\pab", LatexErrorKind.MissingArgument, 4, @"\pab")]
    [InlineData(@"\pab[huge]{x}", LatexErrorKind.UnsupportedCommand, 0, @"\pab[huge]")]
    [InlineData(@"\pab[big", LatexErrorKind.UnclosedOptionalArgument, 4, @"\pab")]
    [InlineData(@"\pab[ big ]{x}", LatexErrorKind.UnsupportedCommand, 0, @"\pab[ big ]")]
    [InlineData(@"\pab*{x}\ab(z", LatexErrorKind.UnclosedDelimiter, 11, ")")]
    [InlineData(@"\pab*{\ab[z}", LatexErrorKind.UnclosedDelimiter, 9, "]")]
    [InlineData(@"\ab(\frac{a})", LatexErrorKind.MissingArgument, 12, @"\frac")]
    [InlineData(@"\ab*(\frac{a})", LatexErrorKind.MissingArgument, 13, @"\frac")]
    [InlineData(@"\pab*{\frac{a}}", LatexErrorKind.MissingArgument, 14, @"\frac")]
    [InlineData(@"\pab*{x}\frac{a}", LatexErrorKind.MissingArgument, 16, @"\frac")]
    public void ArgumentErrors(string source, LatexErrorKind kind, int position, string detail) => Error(source, kind, position, detail);

    private static void Error(string source, LatexErrorKind kind, int position, string? detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    [Theory] // A21-A22
    [InlineData("ab")]
    [InlineData("pab")]
    [InlineData("bab")]
    [InlineData("Bab")]
    [InlineData("vab")]
    [InlineData("aab")]
    [InlineData("Vab")]
    public void BuiltInNames(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\" + command + "}{y}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        Assert.Equal(0, error.Position);
        var macros = LatexMacros.Parse(@"\renewcommand{\" + command + "}{y}");
        Assert.True(XNode.DeepEquals(Convert("y"), OmmlConverter.Convert(new LatexInput(@"\" + command, MathMode.Inline), macros)));
    }
}
