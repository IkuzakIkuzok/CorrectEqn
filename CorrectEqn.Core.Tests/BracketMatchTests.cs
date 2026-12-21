using CorrectEqn.Core.Editor;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class BracketMatchTests
{
    [Theory]
    [InlineData(@"\frac{a}{b}", 5, 5, 1, 7, 1)]
    [InlineData(@"\frac{a}{b}", 6, 5, 1, 7, 1)]
    [InlineData(@"\frac{a}{b}", 7, 5, 1, 7, 1)]
    [InlineData(@"\frac{a}{b}", 8, 5, 1, 7, 1)]
    [InlineData(@"\frac{a}{b}", 11, 8, 1, 10, 1)]
    [InlineData("(a)(b)", 3, 0, 1, 2, 1)]
    [InlineData("((a))", 1, 0, 1, 4, 1)]
    [InlineData("((a))", 5, 0, 1, 4, 1)]
    [InlineData("(a[b)c]", 0, 0, 1, 4, 1)]
    [InlineData("(a[b)c]", 3, 2, 1, 6, 1)]
    [InlineData("{(}a)", 1, 0, 1, 2, 1)]
    [InlineData("(a{)}b)", 0, 0, 1, 6, 1)]
    [InlineData("(a{)}b)", 7, 0, 1, 6, 1)]
    [InlineData(@"\\(a)", 2, 2, 1, 4, 1)]
    [InlineData(@"\\(a)", 5, 2, 1, 4, 1)]
    [InlineData("a%(b\n(c)", 5, 5, 1, 7, 1)]
    [InlineData("a%(b\n(c)", 8, 5, 1, 7, 1)]
    [InlineData(@"\%(a)", 2, 2, 1, 4, 1)]
    [InlineData(@"\left(a\right)", 0, 0, 6, 7, 7)]
    [InlineData(@"\left(a\right)", 3, 0, 6, 7, 7)]
    [InlineData(@"\left(a\right)", 6, 0, 6, 7, 7)]
    [InlineData(@"\left(a\right)", 7, 0, 6, 7, 7)]
    [InlineData(@"\left(a\right)", 9, 0, 6, 7, 7)]
    [InlineData(@"\left(a\right)", 14, 0, 6, 7, 7)]
    [InlineData(@"\left( a \right]", 0, 0, 6, 9, 7)]
    [InlineData(@"\left.a\right|", 0, 0, 6, 7, 7)]
    [InlineData(@"\left\{a\right\}", 0, 0, 7, 8, 8)]
    [InlineData(@"\left\langle a\right\rangle", 0, 0, 12, 14, 13)]
    [InlineData(@"\left\| a \right\|", 16, 0, 7, 10, 8)]
    [InlineData(@"\left(a\middle|b\right)", 0, 0, 6, 16, 7)]
    [InlineData(@"\left(\left[a\right]\right)", 0, 0, 6, 20, 7)]
    [InlineData(@"\left(\left[a\right]\right)", 6, 0, 6, 20, 7)]
    [InlineData(@"\left{a}", 5, 5, 1, 7, 1)]
    [InlineData(@"\leftarrow(a)", 10, 10, 1, 12, 1)]
    [InlineData(@"\left (a\right )", 0, 0, 7, 8, 8)]
    [InlineData("\\left%c\n(a\\right)", 0, 0, 9, 10, 7)]
    [InlineData(@"\bigl(a\bigr)", 5, 5, 1, 12, 1)]
    [InlineData(@"\bigl(a\bigr)", 13, 5, 1, 12, 1)]
    [InlineData("{a\n}", 0, 0, 1, 3, 1)]
    [InlineData("{a\n}", 4, 0, 1, 3, 1)]
    [InlineData(@"\left(\frac{a}{b}\right)", 0, 0, 6, 17, 7)]
    [InlineData(@"{\left(a}\right)", 1, 0, 1, 8, 1)]
    [InlineData(@"\left(\left[a\right]\right)", 27, 0, 6, 20, 7)]
    [InlineData("\\left%c\n(a\\right)", 7, 0, 9, 10, 7)]
    [InlineData(@"(\middle)a)", 0, 0, 1, 10, 1)]
    [InlineData(@"([a\]b])", 2, 1, 1, 6, 1)]
    public void FindsPair(string text, int caret, int openStart, int openLength, int closeStart, int closeLength)
    {
        var pair = BracketMatch.Find(text, caret);
        Assert.NotNull(pair);
        Assert.Equal(openStart, pair.OpenStart);
        Assert.Equal(openLength, pair.OpenLength);
        Assert.Equal(closeStart, pair.CloseStart);
        Assert.Equal(closeLength, pair.CloseLength);
    }

    [Theory]
    [InlineData(@"\frac{a}{b}", 4)]
    [InlineData("[0,1)", 0)]
    [InlineData("[0,1)", 5)]
    [InlineData("{a(b}c)", 2)]
    [InlineData(@"\{a\}", 0)]
    [InlineData(@"\{a\}", 2)]
    [InlineData("a%(b\n(c)", 2)]
    [InlineData(@"\left(a\middle(b\right)", 14)]
    [InlineData(@"\left(a)", 0)]
    [InlineData(@"\left(a)", 8)]
    [InlineData(@"(\right)", 0)]
    [InlineData(@"\left{a}", 0)]
    [InlineData(@"\right)(", 7)]
    [InlineData("", 0)]
    [InlineData("a", 1)]
    [InlineData(")()", 1)]
    [InlineData("({a)", 0)]
    [InlineData("(a})", 4)]
    [InlineData("(a{b)}", 5)]
    [InlineData(@"{\left(a}\right)", 3)]
    [InlineData(@"{\left(a}\right)", 16)]
    [InlineData(@"\(a\)", 2)]
    [InlineData(@"\[a\]", 2)]
    public void FindsNoPair(string text, int caret) => Assert.Null(BracketMatch.Find(text, caret));

    [Fact]
    public void RejectsNullText() =>
        Assert.Throws<ArgumentNullException>("text", () => BracketMatch.Find(null!, 0));

    [Theory]
    [InlineData(-1)]
    [InlineData(3)]
    public void RejectsCaretOutsideText(int caret) =>
        Assert.Throws<ArgumentOutOfRangeException>("caret", () => BracketMatch.Find("()", caret));
}
