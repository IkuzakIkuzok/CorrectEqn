using CorrectEqn.Core.Editor;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class CommentScopeTests
{
    [Theory]
    [InlineData(5, 6, true)]
    [InlineData(4, 9, true)]
    [InlineData(4, 4, true)]
    [InlineData(9, 9, true)]
    [InlineData(6, 6, true)]
    [InlineData(0, 9, true)]
    [InlineData(4, 14, true)]
    [InlineData(3, 5, true)]
    [InlineData(8, 10, true)]
    [InlineData(4, 5, true)]
    [InlineData(8, 9, true)]
    [InlineData(0, 14, false)]
    [InlineData(3, 10, false)]
    [InlineData(0, 3, false)]
    [InlineData(3, 4, false)]
    [InlineData(9, 10, false)]
    [InlineData(10, 14, false)]
    [InlineData(3, 3, false)]
    [InlineData(10, 10, false)]
    public void DetectsCommentsLostOrCutByReplacingEquation(int scopeStart, int scopeEnd, bool expected)
    {
        Assert.Equal(expected, CommentScope.IsCutByReplacing(scopeStart, scopeEnd, 4, 9));
    }

    [Theory]
    [InlineData(0, 0, true)]
    [InlineData(0, 1, false)]
    [InlineData(1, 1, false)]
    public void EmptyEquationOnlyCutsACollapsedCommentAtItsPosition(int scopeStart, int scopeEnd, bool expected)
    {
        Assert.Equal(expected, CommentScope.IsCutByReplacing(scopeStart, scopeEnd, 0, 0));
    }

    [Theory]
    [InlineData(6, 5, 4, 9)]
    [InlineData(5, 6, 9, 4)]
    [InlineData(-1, 6, 4, 9)]
    [InlineData(0, -1, 4, 9)]
    [InlineData(5, 6, -1, 9)]
    [InlineData(5, 6, 0, -1)]
    public void RejectsInvalidRanges(int scopeStart, int scopeEnd, int equationStart, int equationEnd)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() =>
            CommentScope.IsCutByReplacing(scopeStart, scopeEnd, equationStart, equationEnd));
    }
}
