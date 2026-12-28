using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Macros;

public sealed class MacroTextCommentTests
{
    private const string Foo = @"\newcommand{\foo}{x}";
    private const string WithY = Foo + @"\newcommand{\y}[1]{(#1)}";
    private const string RedefinedText = Foo + @"\renewcommand{\text}[1]{(#1)}";

    [Theory]
    [InlineData(Foo, MathMode.Inline, @"\text{a%b}\foo", @"\text{a%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\textrm{a%b}\foo", @"\textrm{a%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\mbox{a%b}\foo", @"\mbox{a%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\textbf{a%b}\foo", @"\textbf{a%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\textit{a%b}\foo", @"\textit{a%b}x")]
    [InlineData(Foo, MathMode.Inline, "\\text %c\n{a%b}\\foo", "\\text %c\n{a%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\text{a{%}b}\foo", @"\text{a{%}b}x")]
    [InlineData(Foo, MathMode.Inline, @"\text{a\\%b}\foo", @"\text{a\\%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\text{a\}%b}\foo", @"\text{a\}%b}x")]
    [InlineData(Foo, MathMode.Inline, @"\text{\foo%}\foo", @"\text{x%}x")]
    [InlineData(Foo, MathMode.Display, @"\label{a%b}\foo", @"\label{a%b}x")]
    [InlineData(Foo, MathMode.Display, @"\tag{a%b}\foo", @"\tag{a%b}x")]
    [InlineData(Foo, MathMode.Display, @"\tag*{a%b}\foo", @"\tag*{a%b}x")]
    [InlineData(Foo, MathMode.Display, "\\tag %c\n* %c\n{\\$%b}\\foo", @"\tag*{\$%b}x")]
    [InlineData(Foo, MathMode.Display, @"\tag{$a$%b}\foo", @"\tag{$a$%b}x")]
    [InlineData(Foo, MathMode.Display, @"\tag{{$x{a}$}%b}\foo", @"\tag{{$x{a}$}%b}x")]
    [InlineData(Foo, MathMode.Display, @"\tag{$\text{%}$}\foo", @"\tag{$\text{%}$}x")]
    [InlineData(Foo, MathMode.Display, @"\tag{a{%}b}\foo", @"\tag{a{%}b}x")]
    [InlineData(WithY, MathMode.Inline, @"\y{\text{a%b}}\foo", @"(\text{a%b})x")]
    [InlineData(Foo, MathMode.Inline, "\\text{a%b}%c\n\\foo", @"\text{a%b}x")]
    [InlineData(Foo, MathMode.Display, "\\tag{$a%$\n$}\\foo", "\\tag{$a%$\n$}x")]
    [InlineData(Foo, MathMode.Inline, @"\text{\tag{$a%b$}}\foo", @"\text{\tag{$a%b$}}x")]
    [InlineData(WithY, MathMode.Inline, @"\text{\y%}\foo", @"\text{(%)}x")]
    [InlineData(WithY + @"\newcommand{\z}[1]{#1}", MathMode.Inline, @"\text{\z{\y%}}\foo", @"\text{(%)}x")]
    [InlineData(RedefinedText, MathMode.Inline, "\\text{a%b}\n}\\foo", "(a)x")]
    public void MatchesHandExpansion(string definitions, MathMode mode, string source, string expanded)
    {
        var expected = OmmlConverter.Convert(new LatexInput(expanded, mode), LatexMacros.Empty);
        var actual = OmmlConverter.Convert(new LatexInput(source, mode), LatexMacros.Parse(definitions));
        Assert.Equal(expected.ToString(), actual.ToString());
    }

    [Theory]
    [InlineData(Foo, MathMode.Display, "\\tag{$a%b$}\n\\foo", LatexErrorKind.UnclosedDelimiter, 5, "$")]
    [InlineData(Foo, MathMode.Inline, @"\textcolor{red}{a%b}\foo", LatexErrorKind.UnbalancedGroup, 24, null)]
    [InlineData(@"\newcommand{\t}[1]{\text{#1}}", MathMode.Inline, "\\t{a%b}\n}", LatexErrorKind.UnbalancedGroup, 0, null)]
    [InlineData(Foo, MathMode.Inline, @"\text{a%b}\foo\qq", LatexErrorKind.UnsupportedCommand, 14, @"\qq")]
    [InlineData(WithY, MathMode.Display, @"\tag{{$a%$}}\y", LatexErrorKind.UnclosedDelimiter, 6, "$")]
    [InlineData(RedefinedText, MathMode.Inline, @"\text{a%b}\foo", LatexErrorKind.MissingArgument, 0, @"\text")]
    [InlineData(Foo + @"\renewcommand{\tag}[1]{(#1)}", MathMode.Display, @"\tag{a%b}\foo", LatexErrorKind.MissingArgument, 0, @"\tag")]
    [InlineData(Foo + @"\renewcommand{\label}[1]{(#1)}", MathMode.Inline, @"\label{a%b}\foo", LatexErrorKind.MissingArgument, 0, @"\label")]
    [InlineData(WithY, MathMode.Inline, @"\tag{a%b}\y", LatexErrorKind.MissingArgument, 9, @"\y")]
    public void ReportsErrorAtSourcePosition(string definitions, MathMode mode, string source, LatexErrorKind kind, int position, string? detail)
    {
        var macros = LatexMacros.Parse(definitions);
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(source, mode), macros));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    [Theory]
    [InlineData(MathMode.Inline, @"\text{a%b}\lhd", @"\text{a\%b}\lhd")]
    [InlineData(MathMode.Display, @"\tag{a%b}\lhd", @"\tag{a\%b}\lhd")]
    public void ApproximationMatchesEscapedPercent(MathMode mode, string source, string escaped)
    {
        var expected = OmmlConverter.ConvertApproximately(new LatexInput(escaped, mode), LatexMacros.Empty);
        var actual = OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);
        Assert.Equal(expected.Paragraph.ToString(), actual.Paragraph.ToString());
        var reference = Assert.Single(expected.Approximations);
        var entry = Assert.Single(actual.Approximations);
        Assert.Equal((ApproximationKind.Replacement, @"\lhd", @"\lhd", @"\vartriangleleft"),
            (entry.Kind, entry.Command, entry.Original, entry.Replacement));
        Assert.Equal((reference.Kind, reference.Command, reference.Original, reference.Replacement),
            (entry.Kind, entry.Command, entry.Original, entry.Replacement));
    }

    [Theory]
    [InlineData(Foo, @"\text{a%b}\foo", @"\foo", 10, 4)]
    [InlineData(@"\newcommand{\z}[1]{#1}", @"\text{\z{%}}x", "x", 12, 1)]
    public void StructureFindMatchesAfterText(string definitions, string text, string pattern, int start, int length)
    {
        var options = new LatexFindOptions(LatexFindMode.Structure, true, false, LatexMacros.Parse(definitions));
        var result = LatexFind.Find(text, pattern, options);
        Assert.Equal(LatexFindFailure.None, result.Failure);
        var match = Assert.Single(result.Matches);
        Assert.Equal(start, match.Start);
        Assert.Equal(length, match.Length);
    }
}
