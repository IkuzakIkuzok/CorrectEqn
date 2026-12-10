using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class ApproximateConversionTests
{
    private static ApproximateConversion Convert(string body, string definitions = "") =>
        OmmlConverter.ConvertApproximately(new LatexInput(body, MathMode.Inline), LatexMacros.Parse(definitions));

    private static void Matches(string expected, XElement actual) =>
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(new LatexInput(expected, MathMode.Inline)), actual));

    [Theory]
    [InlineData(@"\shortmid", @"\mid")]
    [InlineData(@"\shortparallel", @"\parallel")]
    [InlineData(@"\nshortmid", @"\nmid")]
    [InlineData(@"\nshortparallel", @"\nparallel")]
    [InlineData(@"\thicksim", @"\sim")]
    [InlineData(@"\thickapprox", @"\approx")]
    [InlineData(@"\smallsmile", @"\smile")]
    [InlineData(@"\smallfrown", @"\frown")]
    [InlineData(@"\smallsetminus", @"\setminus")]
    [InlineData(@"\varpropto", @"\propto")]
    [InlineData(@"\varsubsetneq", @"\subsetneq")]
    [InlineData(@"\varsupsetneq", @"\supsetneq")]
    [InlineData(@"\varsubsetneqq", @"\subsetneqq")]
    [InlineData(@"\varsupsetneqq", @"\supsetneqq")]
    [InlineData(@"\lvertneqq", @"\lneqq")]
    [InlineData(@"\gvertneqq", @"\gneqq")]
    [InlineData(@"\lhd", @"\vartriangleleft")]
    [InlineData(@"\rhd", @"\vartriangleright")]
    [InlineData(@"\unlhd", @"\trianglelefteq")]
    [InlineData(@"\unrhd", @"\trianglerighteq")]
    [InlineData(@"\arrowvert", @"\vert")]
    [InlineData(@"\Arrowvert", @"\Vert")]
    [InlineData(@"\bracevert", @"\vert")]
    [InlineData(@"\lgroup", @"(")]
    [InlineData(@"\rgroup", @")")]
    [InlineData(@"\ldotp", @".")]
    [InlineData(@"\smallint", @"\int")]
    [InlineData(@"\idotsint", @"\int\cdots\int")]
    [InlineData(@"\varlimsup", @"\limsup")]
    [InlineData(@"\varliminf", @"\liminf")]
    public void SymbolRowsMatchStrictReplacement(string command, string replacement)
    {
        var result = Convert(command);
        Matches(replacement, result.Paragraph);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(command, entry.Original);
        Assert.Equal(replacement, entry.Replacement);
    }

    [Theory]
    [InlineData(@"\pmb{x}", @"\boldsymbol{x}", @"\pmb", @"\pmb{x}", @"\boldsymbol{x}")]
    [InlineData(@"\textcolor{red}{x}^2", "{x}^2", @"\textcolor", @"\textcolor{…}{x}", "x")]
    [InlineData(@"\color{red}x", "x", @"\color", @"\color{…}", "")]
    [InlineData(@"\mathpunct{;}", @"{;}\,", @"\mathpunct", @"\mathpunct{x}", @"x\,")]
    [InlineData(@"\mathord{x}", "{x}", @"\mathord", @"\mathord{x}", "x")]
    [InlineData(@"\mathopen{(}", "{(}", @"\mathopen", @"\mathopen{x}", "x")]
    [InlineData(@"\mathclose{)}", "{)}", @"\mathclose", @"\mathclose{x}", "x")]
    [InlineData(@"\mathclap{x}", "{x}", @"\mathclap", @"\mathclap{x}", "x")]
    [InlineData(@"\mathllap{x}", "{x}", @"\mathllap", @"\mathllap{x}", "x")]
    [InlineData(@"\mathrlap{x}", "{x}", @"\mathrlap", @"\mathrlap{x}", "x")]
    [InlineData(@"\vspace{1em}a", "a", @"\vspace", @"\vspace{…}", "")]
    [InlineData(@"\hfill a", "a", @"\hfill", @"\hfill", "")]
    public void FormattingRowsMatchStrictReplacement(string body, string expected, string command, string original, string replacement)
    {
        var result = Convert(body);
        Matches(expected, result.Paragraph);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal(command, entry.Command);
        Assert.Equal(original, entry.Original);
        Assert.Equal(replacement, entry.Replacement);
    }

    [Theory]
    [InlineData(@"\color[rgb]{1,0,0}x", @"\color", 0)]
    [InlineData(@"\textcolor[rgb]{1,0,0}{x}", @"\textcolor", 0)]
    [InlineData(@"\vspace*{1em}", @"\vspace", 0)]
    [InlineData(@"a\pmb*", @"\pmb", 1)]
    [InlineData(@"a\pmb  *", @"\pmb", 1)]
    [InlineData(@"\color  [rgb]{1,0,0}x", @"\color", 0)]
    [InlineData(@"a\shortmid \mathscr{A}", @"\mathscr", 11)]
    public void UnsupportedFormsKeepOriginalPosition(string body, string command, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(body));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(position, error.Position);
    }

    [Theory]
    [InlineData(@"\nleqslant")]
    [InlineData(@"\ngeqslant")]
    [InlineData(@"\nleqq")]
    [InlineData(@"\ngeqq")]
    [InlineData(@"\nsubseteqq")]
    [InlineData(@"\nsupseteqq")]
    [InlineData(@"\npreceq")]
    [InlineData(@"\nsucceq")]
    [InlineData(@"\mathscr")]
    [InlineData(@"\mathrel")]
    [InlineData(@"\mathbin")]
    [InlineData(@"\mathop")]
    [InlineData(@"\lmoustache")]
    [InlineData(@"\rmoustache")]
    [InlineData(@"\hspace")]
    [InlineData(@"\kern")]
    [InlineData(@"\mkern")]
    [InlineData(@"\eqref")]
    [InlineData(@"\ref")]
    public void ExcludedCommandsStayUnsupported(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(command + "{x}"));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
    }

    [Fact]
    public void UserDefinitionsWin()
    {
        var result = Convert(@"a\shortmid b", @"\newcommand{\shortmid}{|}");
        Matches("a|b", result.Paragraph);
        Assert.Empty(result.Approximations);
    }

    [Fact]
    public void UserBodiesCanUseApproximations()
    {
        var result = Convert(@"a\sm b", @"\newcommand{\sm}{\shortmid}");
        Matches(@"a\mid b", result.Paragraph);
        Assert.Equal(@"\shortmid", Assert.Single(result.Approximations).Command);
    }

    [Fact]
    public void EntriesAreUniqueInFirstExpansionOrder()
    {
        var result = Convert(@"\shortmid a \thicksim b \shortmid c");
        Assert.Equal([@"\shortmid", @"\thicksim"], result.Approximations.Select(entry => entry.Command));
    }

    [Fact]
    public void RelationEndsNaryOperand()
    {
        XNamespace m = "http://schemas.openxmlformats.org/officeDocument/2006/math";
        var result = Convert(@"\sum_i a_i \shortmid b");
        var operand = Assert.Single(result.Paragraph.Descendants(m + "nary")).Element(m + "e")!;
        var expected = OmmlConverter.Convert(new LatexInput("a_i", MathMode.Inline)).Element(m + "oMath")!;
        Assert.True(XNode.DeepEquals(new XElement(m + "e", expected.Nodes()), operand));
    }

    [Fact]
    public void StrictConversionAndMacroParsingAreUnchanged()
    {
        var error = Assert.Throws<LatexConversionException>(() =>
            OmmlConverter.Convert(new LatexInput(@"\shortmid", MathMode.Inline)));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        var macros = LatexMacros.Parse(@"\newcommand{\shortmid}{x}");
        Matches("x", OmmlConverter.Convert(new LatexInput(@"\shortmid", MathMode.Inline), macros));
    }

    [Fact]
    public void NullArgumentsAreRejected()
    {
        Assert.Throws<ArgumentNullException>(() => OmmlConverter.ConvertApproximately(null!, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => OmmlConverter.ConvertApproximately(new LatexInput("x", MathMode.Inline), null!));
    }

    [Theory]
    [InlineData(MathMode.Inline)]
    [InlineData(MathMode.Display)]
    public void StrictInputNeedsNoApproximations(MathMode mode)
    {
        var input = new LatexInput("a+b", mode);
        var result = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(input), result.Paragraph));
        Assert.Empty(result.Approximations);
    }

    [Fact]
    public void ApproximationAndUserCallsShareExpansionBudget()
    {
        var body = string.Concat(Enumerable.Repeat(@"\sm ", 500));
        Assert.Single(Convert(body, @"\newcommand{\sm}{\shortmid}").Approximations);
        var error = Assert.Throws<LatexConversionException>(() =>
            Convert(body + @"\shortmid", @"\newcommand{\sm}{\shortmid}"));
        Assert.Equal(LatexErrorKind.MacroExpansionLimit, error.Kind);
        Assert.Equal(body.Length, error.Position);
        Assert.Single(Convert(@"\shortmid").Approximations);
    }
}
