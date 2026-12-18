using System;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class BraceCompletionTests
{
    [Theory]
    [InlineData("", 0, 0, '{', 0, 0, "{}", 1, 0)]
    [InlineData("ab", 0, 2, '{', 0, 2, "{ab}", 1, 2)]
    [InlineData("x^", 2, 0, '{', 2, 0, "{}", 3, 0)]
    [InlineData(@"\\", 2, 0, '{', 2, 0, "{}", 3, 0)]
    [InlineData("xabc", 1, 2, '{', 1, 2, "{ab}", 2, 2)]
    [InlineData("{}", 1, 0, '}', 1, 0, "", 2, 0)]
    [InlineData(@"\\}", 2, 0, '}', 2, 0, "", 3, 0)]
    [InlineData("{}", 1, 0, '\b', 0, 2, "", 0, 0)]
    [InlineData(@"\\{}", 3, 0, '\b', 2, 2, "", 2, 0)]
    public void AppliesEdit(string text, int start, int length, char key, int replaceStart, int replaceLength,
        string replacement, int selectionStart, int selectionLength)
    {
        var edit = BraceCompletion.Apply(text, start, length, key);
        Assert.NotNull(edit);
        Assert.Equal(replaceStart, edit.ReplaceStart);
        Assert.Equal(replaceLength, edit.ReplaceLength);
        Assert.Equal(replacement, edit.Replacement);
        Assert.Equal(selectionStart, edit.SelectionStart);
        Assert.Equal(selectionLength, edit.SelectionLength);
    }

    [Theory]
    [InlineData(@"\", 1, 0, '{')]
    [InlineData(@"\\\", 3, 0, '{')]
    [InlineData(@"a\bc", 2, 2, '{')]
    [InlineData(@"\}", 1, 0, '}')]
    [InlineData("{a}", 1, 0, '}')]
    [InlineData("{}", 2, 0, '}')]
    [InlineData("{}", 1, 1, '}')]
    [InlineData(@"\{}", 2, 0, '\b')]
    [InlineData("{a}", 2, 0, '\b')]
    [InlineData("{}", 0, 0, '\b')]
    [InlineData("{}", 1, 1, '\b')]
    [InlineData("ab", 1, 0, 'a')]
    [InlineData("ab", 1, 0, '[')]
    [InlineData("{}", 1, 0, '\uFF5B')]
    public void LeavesKeyToTextBox(string text, int start, int length, char key) =>
        Assert.Null(BraceCompletion.Apply(text, start, length, key));

    [Fact]
    public void RejectsNullText() =>
        Assert.Throws<ArgumentNullException>(() => BraceCompletion.Apply(null!, 0, 0, '{'));

    [Theory]
    [InlineData(-1, 0)]
    [InlineData(0, -1)]
    [InlineData(1, 2)]
    [InlineData(3, 0)]
    [InlineData(1, int.MaxValue)]
    public void RejectsInvalidSelection(int start, int length) =>
        Assert.Throws<ArgumentOutOfRangeException>(() => BraceCompletion.Apply("ab", start, length, '{'));
}
