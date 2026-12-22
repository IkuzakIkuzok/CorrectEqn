using CorrectEqn.Core.Editor;
using System;
using System.Linq;
using Xunit;
using static CorrectEqn.Core.Editor.HighlightKind;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class LatexHighlightTests
{
    private static void Check(string text, params (HighlightKind Kind, int Start, int Length)[] expected) =>
        Assert.Equal(expected, LatexHighlight.Scan(text).Select(span => (span.Kind, span.Start, span.Length)));

    [Fact]
    public void CommandEndsBeforeDigit() => Check(@"\alpha2", (Command, 0, 6));

    [Fact]
    public void EscapedSymbolsAreCommands() => Check(@"\$\&\_\^\%\\",
        (Command, 0, 2), (Command, 2, 2), (Command, 4, 2), (Command, 6, 2), (Command, 8, 2), (Command, 10, 2));

    [Fact]
    public void MarksEachSyntaxSymbol() => Check("a^b_c&d$e$",
        (Syntax, 1, 1), (Syntax, 3, 1), (Syntax, 5, 1), (Syntax, 7, 1), (Syntax, 9, 1));

    [Fact]
    public void CommentHidesCommandsAndSymbols() => Check(@"% x \alpha $", (Comment, 0, 12));

    [Fact]
    public void CommentEndsBeforeLineBreak()
    {
        Check("a%b\nc^", (Comment, 1, 2), (Syntax, 5, 1));
        Check("%a\rb^", (Comment, 0, 2), (Syntax, 4, 1));
    }

    [Fact]
    public void MarksStarredEnvironmentAtBothEnds() => Check(@"\begin{align*}x\end{align*}",
        (Command, 0, 6), (HighlightKind.Environment, 7, 6), (Command, 15, 4), (HighlightKind.Environment, 20, 6));

    [Theory]
    [InlineData(@"\begin {pmatrix}", 8, 7)]
    [InlineData("\\begin\t{A*}", 8, 2)]
    [InlineData(@"\begin{ali", 7, 3)]
    public void ReadsEnvironmentNameWhileTyping(string text, int start, int length) =>
        Check(text, (Command, 0, 6), (HighlightKind.Environment, start, length));

    [Theory]
    [InlineData(@"\begin{")]
    [InlineData(@"\begin")]
    [InlineData(@"\begin{1}")]
    [InlineData("\\begin\n{a}")]
    public void RequiresNameOnSameLine(string text) => Check(text, (Command, 0, 6));

    [Fact]
    public void RequiresExactCommandName() => Check(@"\beginx{a}", (Command, 0, 7));

    [Fact]
    public void EnvironmentNameStopsAtSpace() => Check(@"\end{x y}", (Command, 0, 4), (HighlightKind.Environment, 5, 1));

    [Theory]
    [InlineData(@"\", 0, 1)]
    [InlineData("a\\", 1, 1)]
    [InlineData("\\\nx", 0, 1)]
    [InlineData("\\\rx", 0, 1)]
    [InlineData("\\\U0001D465", 0, 3)]
    [InlineData(@"\ x", 0, 2)]
    public void BackslashConsumesAtMostOneNonLetterBeforeLineEnd(string text, int start, int length) =>
        Check(text, (Command, start, length));

    [Fact]
    public void AdjacentSymbolsStaySeparate() => Check("$$", (Syntax, 0, 1), (Syntax, 1, 1));

    [Theory]
    [InlineData("{}[]()#~")]
    [InlineData("")]
    public void ReturnsNoSpansForPlainText(string text) => Check(text);

    [Fact]
    public void MixedSpansAreInTextOrder() => Check(@"\begin{align*} a_1 & b^2 \\ $x$ \% % c",
        (Command, 0, 6), (HighlightKind.Environment, 7, 6), (Syntax, 16, 1), (Syntax, 19, 1), (Syntax, 22, 1),
        (Command, 25, 2), (Syntax, 28, 1), (Syntax, 30, 1), (Command, 32, 2), (Comment, 35, 3));

    [Fact]
    public void RejectsNullText() => Assert.Throws<ArgumentNullException>(() => LatexHighlight.Scan(null!));
}
