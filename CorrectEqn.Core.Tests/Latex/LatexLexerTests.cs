using CorrectEqn.Core.Latex;
using Xunit;

namespace CorrectEqn.Core.Tests.Latex;

public sealed class LatexLexerTests
{
    [Theory]
    [InlineData(@"\alpha1", 0, 7, 6)]
    [InlineData(@"\,x", 0, 3, 2)]
    [InlineData(@"\", 0, 1, 1)]
    [InlineData(@"x\alpha", 1, 4, 4)]
    [InlineData(@"\alpha", 0, 1, 1)]
    [InlineData(@"\éx", 0, 3, 2)]
    public void ControlSequenceEndsAtExpectedOffset(string source, int start, int limit, int expected) =>
        Assert.Equal(expected, LatexLexer.ControlSequenceEnd(source, start, limit));

    [Theory]
    [InlineData("%c\nx", 0, 4, 2)]
    [InlineData("x%c", 1, 3, 3)]
    [InlineData("%comment\nx", 0, 4, 4)]
    public void CommentEndsBeforeNewlineOrAtLimit(string source, int start, int limit, int expected) =>
        Assert.Equal(expected, LatexLexer.CommentEnd(source, start, limit));

    [Theory]
    [InlineData("  % c\n  x", 0, 9, 8)]
    [InlineData("x %c\n\t% d\r\n y", 1, 13, 12)]
    [InlineData(" %comment\nx", 0, 4, 4)]
    [InlineData("x", 0, 1, 0)]
    [InlineData("", 0, 0, 0)]
    public void TriviaStopsAtNextTokenOrLimit(string source, int start, int limit, int expected) =>
        Assert.Equal(expected, LatexLexer.SkipTrivia(source, start, limit));

    [Theory]
    [InlineData('a', true)]
    [InlineData('z', true)]
    [InlineData('A', true)]
    [InlineData('Z', true)]
    [InlineData('é', false)]
    [InlineData('α', false)]
    [InlineData('1', false)]
    [InlineData('@', false)]
    [InlineData('[', false)]
    [InlineData('`', false)]
    [InlineData('{', false)]
    public void LettersAreAsciiOnly(char value, bool expected) => Assert.Equal(expected, LatexLexer.IsLetter(value));
}
