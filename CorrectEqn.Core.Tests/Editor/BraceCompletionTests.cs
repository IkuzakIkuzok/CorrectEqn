using CorrectEqn.Core.Editor;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class BraceCompletionTests
{
    [Theory]
    [InlineData("", 0, 0, '{', 0, 0, "{}", 1, 0)]
    [InlineData("ab", 0, 2, '{', 0, 2, "{ab}", 1, 2)]
    [InlineData("x^", 2, 0, '{', 2, 0, "{}", 3, 0)]
    [InlineData(@"\\", 2, 0, '{', 2, 0, "{}", 3, 0)]
    [InlineData("xabc", 1, 2, '{', 1, 2, "{ab}", 2, 2)]
    [InlineData("ab", 0, 2, '(', 0, 2, "(ab)", 1, 2)]
    [InlineData("ab", 0, 2, '[', 0, 2, "[ab]", 1, 2)]
    [InlineData("xabc", 1, 2, '[', 1, 2, "[ab]", 2, 2)]
    [InlineData(@"\\ab", 2, 2, '(', 2, 2, "(ab)", 3, 2)]
    [InlineData("a\nb", 0, 3, '(', 0, 3, "(a\nb)", 1, 3)]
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
    [InlineData(@"\ab", 1, 2, '(')]
    [InlineData(@"\ab", 1, 2, '[')]
    [InlineData("ab", 1, 0, '(')]
    [InlineData("ab", 1, 0, '[')]
    [InlineData("ab", 0, 2, ')')]
    [InlineData("ab", 0, 2, ']')]
    [InlineData("", 0, 0, '[')]
    [InlineData("[0,1", 4, 0, ')')]
    [InlineData("()", 1, 0, ')')]
    [InlineData("[]", 1, 0, ']')]
    [InlineData("()", 1, 0, '\b')]
    [InlineData("[]", 1, 0, '\b')]
    [InlineData("ab", 0, 2, '\uFF08')]
    [InlineData("ab", 0, 2, '\uFF3B')]
    [InlineData("{}", 1, 0, '\uFF5B')]
    public void LeavesKeyToTextBox(string text, int start, int length, char key) =>
        Assert.Null(BraceCompletion.Apply(text, start, length, key));

    [Theory]
    [InlineData(@"\begin{matrix", "}", 1, @"\end{matrix}")]
    [InlineData(@"\begin{matrix", "", 0, @"\end{matrix}")]
    [InlineData(@"\begin{align*", "}", 1, @"\end{align*}")]
    [InlineData(@"x=\begin{pmatrix", "}+y", 1, @"\end{pmatrix}+y")]
    [InlineData(@"\begin{matrix}\begin{matrix", @"}\end{matrix}", 1, @"\end{matrix}\end{matrix}")]
    [InlineData(@"\begin{FooBar", "}", 1, @"\end{FooBar}")]
    [InlineData(@"\begin{matrix", @"}\end{pmatrix}", 1, @"\end{matrix}\end{pmatrix}")]
    [InlineData(@"\begin{matrix", @"}%\end{matrix}", 1, @"\end{matrix}%\end{matrix}")]
    [InlineData(@"\begin{matrix", @"}\\end{matrix}", 1, @"\end{matrix}\\end{matrix}")]
    [InlineData(@"\\\begin{matrix", "}", 1, @"\end{matrix}")]
    [InlineData(@"\% \begin{matrix", "}", 1, @"\end{matrix}")]
    [InlineData("%x\r\n" + @"\begin{matrix", "}", 1, @"\end{matrix}")]
    public void CompletesEnvironment(string before, string after, int replaceLength, string expectedAfter)
    {
        var text = before + after;
        var edit = BraceCompletion.Apply(text, before.Length, 0, '}');
        Assert.NotNull(edit);
        Assert.Equal(before.Length, edit.ReplaceStart);
        Assert.Equal(replaceLength, edit.ReplaceLength);
        var result = text.Remove(edit.ReplaceStart, edit.ReplaceLength).Insert(edit.ReplaceStart, edit.Replacement);
        Assert.Equal(before + "}" + expectedAfter, result);
        Assert.Equal(before.Length + 1, edit.SelectionStart);
        Assert.Equal(0, edit.SelectionLength);
    }

    [Theory]
    [InlineData(@"\begin{matrix", @"}a\end{matrix}")]
    [InlineData(@"\end{matrix}x\begin{matrix", "}")]
    [InlineData(@"\\begin{matrix", "}")]
    [InlineData(@"% \begin{matrix", "}")]
    [InlineData(@"\begin{", "}")]
    [InlineData(@"\begin{mat rix", "}")]
    [InlineData(@"\begin{2", "}")]
    [InlineData(@"\begin{a*b", "}")]
    [InlineData(@"\begin{a**", "}")]
    [InlineData(@"\begin {matrix", "}")]
    [InlineData(@"\xbegin{matrix", "}")]
    [InlineData(@"\end{matrix", "}")]
    [InlineData(@"\begin{*", "}")]
    [InlineData(@"\begin{é", "}")]
    [InlineData(@"\begin{a}% \begin{a", "}")]
    [InlineData(@"\\begin{a}\begin{a", @"}\end{a}")]
    public void SkipsClosingBraceWithoutCompletion(string before, string after)
    {
        var text = before + after;
        var edit = BraceCompletion.Apply(text, before.Length, 0, '}');
        Assert.NotNull(edit);
        Assert.Empty(edit.Replacement);
        Assert.Equal(text, text.Remove(edit.ReplaceStart, edit.ReplaceLength).Insert(edit.ReplaceStart, edit.Replacement));
        Assert.Equal(before.Length + 1, edit.SelectionStart);
        Assert.Equal(0, edit.SelectionLength);
    }

    [Theory]
    [InlineData(@"\begin{matrix", @"a\end{matrix}", 0)]
    [InlineData(@"\begin{matri", "x", 1)]
    public void LeavesClosingBraceToTextBox(string before, string after, int selectionLength) =>
        Assert.Null(BraceCompletion.Apply(before + after, before.Length, selectionLength, '}'));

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
