using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Threading.Tasks;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Macros;

public sealed class MacroTests
{
    private const string Vector = @"\newcommand{\vect}[1]{\mathbf{#1}}";
    private const string OptionalVector = @"\newcommand{\vect}[1][a]{\mathbf{#1}}";
    private const string Extra = @"\newcommand{\R}{\mathbb{R}}";

    [Theory]
    [InlineData(Vector, "% c\n" + Vector + "\n")]
    [InlineData(OptionalVector + Extra, Extra + "  " + OptionalVector)]
    public void EquivalentDefinitionsMatchInBothDirections(string first, string second)
    {
        var left = LatexMacros.Parse(first);
        var right = LatexMacros.Parse(second);
        Assert.True(left.DefinesSameAs(right));
        Assert.True(right.DefinesSameAs(left));
    }

    [Theory]
    [InlineData(Vector, @"\newcommand{\vect}[1]{\boldsymbol{#1}}")]
    [InlineData(Vector, @"\newcommand{\vect}[2]{\mathbf{#1}}")]
    [InlineData(OptionalVector, @"\newcommand{\vect}[1][b]{\mathbf{#1}}")]
    [InlineData(OptionalVector, Vector)]
    [InlineData(Vector, Vector + Extra)]
    [InlineData(Vector, @"\newcommand{\Vect}[1]{\mathbf{#1}}")]
    public void DifferentDefinitionsDoNotMatchInEitherDirection(string first, string second)
    {
        var left = LatexMacros.Parse(first);
        var right = LatexMacros.Parse(second);
        Assert.False(left.DefinesSameAs(right));
        Assert.False(right.DefinesSameAs(left));
    }

    [Fact]
    public void EmptyDefinitionsMatch()
    {
        var sets = new[] { LatexMacros.Empty, LatexMacros.Parse(""), LatexMacros.Parse("% only a comment") };
        foreach (var left in sets)
            foreach (var right in sets)
                Assert.True(left.DefinesSameAs(right));
    }

    [Fact]
    public void ComparingWithNullThrows() =>
        Assert.Throws<ArgumentNullException>(() => LatexMacros.Empty.DefinesSameAs(null!));

    [Theory]
    [InlineData(@"\newcommand{\R}{\mathbb{R}}", @"x\in\R", @"x\in\mathbb{R}")]
    [InlineData(@"\newcommand\abs[1]{\left|#1\right|}", @"\abs{x+1}", @"\left|x+1\right|")]
    [InlineData(@"\newcommand{\pair}[2]{(#1,#2)}", @"\pair a{bc}", "(a,bc)")]
    [InlineData(@"\newcommand{\pair}[2]{(#1,#2)}", @"\pair{a} {bc}", "(a,bc)")]
    [InlineData(@"\DeclareMathOperator{\tr}{tr}", @"\tr A", @"\operatorname{tr}A")]
    [InlineData(@"\DeclareMathOperator{\tr}{tr}", @"\tr_n A", @"\operatorname{tr}_n A")]
    [InlineData(@"\DeclareMathOperator *{\x}{y}", @"\x_n a", @"\operatorname*{y}_n a")]
    [InlineData("\\DeclareMathOperator % comment\n *{\\x}{y}", @"\x_n a", @"\operatorname*{y}_n a")]
    [InlineData(@"\DeclareMathOperator*{\x}{\mathrm{y}}", @"\x_n a", @"\operatorname*{\mathrm{y}}_n a")]
    [InlineData(@"\DeclareMathOperator*{\x}{y}\renewcommand{\x}{z}", @"\x", "z")]
    [InlineData(@"\renewcommand{\vec}[1]{\mathbf{#1}}", @"\vec{v}", @"\mathbf{v}")]
    [InlineData(@"\newcommand\a{\alpha}", @"\a b", @"\alpha b")]
    [InlineData(@"\newcommand\R{\mathbb{R}}\newcommand\Rn{\R^n}", @"\Rn", @"\mathbb{R}^n")]
    [InlineData(@"\newcommand\R{\mathbb{R}}", @"\text{\R}", @"\text{\mathbb{R}}")]
    [InlineData(@"\newcommand\R{\mathbb{R}}", @"a % \R", "a")]
    [InlineData(@"\newcommand\x{X}", @"\xi", @"\xi")]
    [InlineData("% comment\n\n\\newcommand*{\\R}{\\mathbb{R}} % end", @"x\in\R", @"x\in\mathbb{R}")]
    [InlineData("", @"\frac12+x", @"\frac12+x")]
    [InlineData("% comment\n % more", @"\sqrt{x}", @"\sqrt{x}")]
    [InlineData(@"\renewcommand{\R}{\mathbb{R}}", @"\R", @"\mathbb{R}")]
    [InlineData(@"\newcommand\x{a}\renewcommand\x{b}", @"\x", "b")]
    [InlineData(@"\DeclareMathOperator{\Tr}{Tr}\renewcommand{\Tr}{T}", @"\Tr", "T")]
    [InlineData(@"\newcommand{\lb}{\{}", @"\lb a\}", @"\{a\}")]
    [InlineData(@"\newcommand\id[1]{#1}", @"\id\alpha b", @"\alpha b")]
    [InlineData(@"\newcommand\id[1]{#1}", "\\id𝑥", "𝑥")]
    [InlineData(@"\newcommand\id[1]{#1}\newcommand\x{a}", @"\id{\x}", "a")]
    [InlineData(@"\newcommand\id[1]{#1}\newcommand\alias{\id}", @"\alias{x}", "x")]
    [InlineData(@"\newcommand\x{X}", @"\operatorname{\x}", @"\operatorname{X}")]
    [InlineData(@"\newcommand\x{X}", @"a\tag{\x}", @"a\tag{X}")]
    [InlineData(@"\newcommand\x{\#\%\{\}}", @"\x", @"\#\%\{\}")]
    public void ExpansionMatchesExplicitBody(string definitions, string body, string expected)
    {
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(new LatexInput(expected, MathMode.Display)),
            OmmlConverter.Convert(new LatexInput(body, MathMode.Display), LatexMacros.Parse(definitions))));
    }

    [Theory]
    [InlineData(@"\def\x{y}")]
    [InlineData(@"\usepackage{amsmath}")]
    [InlineData("x")]
    [InlineData(@"\newcommand{x}{y}")]
    [InlineData(@"\newcommand{\x}[0]{y}")]
    [InlineData(@"\newcommand{\x}[10]{y}")]
    [InlineData(@"\newcommand{\x}{{y}")]
    [InlineData(@"\newcommand{\x}[1]{#2}")]
    [InlineData(@"\newcommand{\x}{#}")]
    [InlineData(@"\DeclareMathOperator*{\x}[1]{y}")]
    [InlineData(@"\newcommand\x{a}\newcommand\x{b}")]
    [InlineData(@"\newcommand\x{a}\DeclareMathOperator{\x}{b}")]
    [InlineData(@"\newcommand{\x}")]
    public void RejectsInvalidDefinitions(string definitions)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(definitions));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        Assert.InRange(error.Position, 0, definitions.Length);
        if (definitions == "x") Assert.Equal(0, error.Position);
        if (definitions.StartsWith(@"\newcommand\x{a}", StringComparison.Ordinal))
            Assert.Equal(@"\newcommand\x{a}".Length, error.Position);
    }

    [Theory]
    [InlineData(MathMode.Display, "limLow")]
    [InlineData(MathMode.Inline, "sSub")]
    public void StarredOperatorMatchesExplicitBodyAndLimitPlacement(MathMode mode, string scriptName)
    {
        var macros = LatexMacros.Parse(@"\DeclareMathOperator*{\argmax}{arg\,max}");
        var input = new LatexInput(@"\argmax_x f", mode);
        var expected = OmmlConverter.Convert(new LatexInput(@"\operatorname*{arg\,max}_x f", mode));
        var actual = OmmlConverter.Convert(input, macros);
        Assert.True(XNode.DeepEquals(expected, actual));

        XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
        var name = Assert.Single(actual.Descendants(m + "fName"));
        Assert.Equal(m + scriptName, Assert.Single(name.Elements()).Name);

        var approximate = OmmlConverter.ConvertApproximately(input, macros);
        Assert.True(XNode.DeepEquals(expected, approximate.Paragraph));
        Assert.Empty(approximate.Approximations);
    }

    [Fact]
    public void RejectsKnownCommands()
    {
        foreach (var name in "alpha frac sum sin lim vec mathbb begin end left right middle tag notag text quad overbrace langle big sqrt operatorname label limits".Split(' '))
        {
            var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{\" + name + "}{x}"));
            Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        }
    }

    [Theory]
    [InlineData(@"\newcommand\abs[1]{|#1|}", @"a+\abs", LatexErrorKind.MissingArgument, 2, @"\abs")]
    [InlineData(@"\newcommand\abs[1]{|#1|}", @"a+\abs}", LatexErrorKind.MissingArgument, 2, @"\abs")]
    [InlineData(@"\newcommand\x{\foo}", @"ab\x", LatexErrorKind.UnsupportedCommand, 2, @"\foo")]
    [InlineData(@"\newcommand\x{\x}", @"a\x", LatexErrorKind.MacroExpansionLimit, 1, null)]
    [InlineData(@"\newcommand\x{\y}\newcommand\y{\x}", @"a\x", LatexErrorKind.MacroExpansionLimit, 1, null)]
    [InlineData(@"\newcommand\x{a}", @"\x+\foo", LatexErrorKind.UnsupportedCommand, 3, @"\foo")]
    [InlineData(@"\newcommand\x{\y}\newcommand\y{\foo}", @"ab\x", LatexErrorKind.UnsupportedCommand, 2, @"\foo")]
    public void ErrorsUseOriginalPositions(string definitions, string body, LatexErrorKind kind, int position, string? detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(body, MathMode.Inline), LatexMacros.Parse(definitions)));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        if (detail is not null) Assert.Equal(detail, error.Detail);
    }

    [Fact]
    public void NullArgumentsAreRejected()
    {
        Assert.Throws<ArgumentNullException>(() => LatexMacros.Parse(null!));
        Assert.Throws<ArgumentNullException>(() => OmmlConverter.Convert(new LatexInput("x", MathMode.Inline), null!));
    }

    [Fact]
    public void ExpansionBudgetIsPerConversionAndMacrosAreShareable()
    {
        var macros = LatexMacros.Parse(@"\newcommand\x{a}");
        var body = string.Concat(Enumerable.Repeat(@"\x", 1000));
        Parallel.For(0, 4, _ => Assert.True(XNode.DeepEquals(
            OmmlConverter.Convert(new LatexInput(new string('a', 1000), MathMode.Inline)),
            OmmlConverter.Convert(new LatexInput(body, MathMode.Inline), macros))));
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(body + @"\x", MathMode.Inline), macros));
        Assert.Equal(LatexErrorKind.MacroExpansionLimit, error.Kind);
        Assert.Equal(2000, error.Position);
    }
}
