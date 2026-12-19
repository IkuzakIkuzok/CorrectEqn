using CorrectEqn.Core.Editor;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class EditorIndentTests
{
    // One | marks the caret. Two mark the start and end of a selection.
    [Theory]
    [InlineData("a|b", "a  |b")]
    [InlineData("a|bc|d", "|  abcd|")]
    [InlineData("|a\r\nb|", "|  a\r\n  b|")]
    [InlineData("x|a\r\nb|c", "|  xa\r\n  bc|")]
    [InlineData("|a\r\n\r\nb|", "|  a\r\n\r\n  b|")]
    [InlineData("|a\r\n|b", "|  a|\r\nb")]
    [InlineData("|", "  |")]
    [InlineData("a|", "a  |")]
    [InlineData("a|b|", "|  ab|")]
    [InlineData("x\n|a\nb\n|c", "x\n|  a\n  b|\nc")]
    [InlineData("x\r\n|\n \r\nb|\ny", "x\r\n|\n   \r\n  b|\ny")]
    public void Tab(string input, string expected) => AssertEdit(EditorIndent.Tab, input, expected);

    [Fact]
    public void TabLeavesEmptyLinesAlone() => Assert.Null(EditorIndent.Tab("\r\n\nb", 0, 3));

    [Theory]
    [InlineData("    a|b", "  a|b")]
    [InlineData("  a|b", "a|b")]
    [InlineData(" |ab", "|ab")]
    [InlineData("\t\ta|", "\ta|")]
    [InlineData("|  a\r\n    b|", "|a\r\n  b|")]
    [InlineData("| a\r\nb|", "|a\r\nb|")]
    [InlineData("  a|b|c", "|abc|")]
    [InlineData("    a|", "  a|")]
    [InlineData("x\n | ab", "x\n|ab")]
    [InlineData("x\r\n|  a", "x\r\n|a")]
    [InlineData("\t  a|", "  a|")]
    [InlineData(" \ta|", "\ta|")]
    [InlineData("x\n|a\n  b\r\n\r\n\tc\nd\n|  e", "x\n|a\nb\r\n\r\nc\nd|\n  e")]
    [InlineData("|  |", "|")]
    public void ShiftTab(string input, string expected) => AssertEdit(EditorIndent.ShiftTab, input, expected);

    [Theory]
    [InlineData("a|b")]
    [InlineData("|a\r\nb\r\n|  c")]
    [InlineData("a\n|")]
    public void ShiftTabWithoutIndentationDoesNothing(string input)
    {
        var (text, start, length) = Parse(input);
        Assert.Null(EditorIndent.ShiftTab(text, start, length));
    }

    [Theory]
    [InlineData("  ab|", "  ab\r\n  |")]
    [InlineData("  a|b", "  a\r\n  |b")]
    [InlineData(" | a", " \r\n | a")]
    [InlineData("ab|", "ab\r\n|")]
    [InlineData("  a|b\r\n  c|d", "  a\r\n  |d")]
    [InlineData("  a|", "  a\r\n  |")]
    [InlineData("x\n\t a|b", "x\n\t a\r\n\t |b")]
    [InlineData("|", "\r\n|")]
    public void Enter(string input, string expected) => AssertEdit(EditorIndent.Enter, input, expected);

    [Theory]
    [InlineData(@"\begin{align}|\end{align}", "\\begin{align}\r\n  |\r\n\\end{align}")]
    [InlineData(@"  \begin{pmatrix}|\end{pmatrix}", "  \\begin{pmatrix}\r\n    |\r\n  \\end{pmatrix}")]
    [InlineData(@"\begin{array}{cc}|\end{array}", "\\begin{array}{cc}\r\n  |\r\n\\end{array}")]
    [InlineData(@"\begin{array}[t]{cc}|\end{array}", "\\begin{array}[t]{cc}\r\n  |\r\n\\end{array}")]
    [InlineData(@"\begin{align*}|\end{align*}", "\\begin{align*}\r\n  |\r\n\\end{align*}")]
    [InlineData(@"\begin{align}|x|\end{align}", "\\begin{align}\r\n  |\r\n\\end{align}")]
    [InlineData("%\n\t\\begin{X}|a\r\nb|\\end{X}+y", "%\n\t\\begin{X}\r\n\t  |\r\n\t\\end{X}+y")]
    [InlineData(@"\% \begin{X}[{a}]{[b]}|\end{X}", "\\% \\begin{X}[{a}]{[b]}\r\n  |\r\n\\end{X}")]
    [InlineData(@"\\\begin{X}|\end{X}", @"\\\begin{X}" + "\r\n  |\r\n" + @"\end{X}")]
    public void EnterSplitsEnvironment(string input, string expected) => AssertEdit(EditorIndent.Enter, input, expected);

    [Theory]
    [InlineData(@"\begin{matrix}a|\end{matrix}")]
    [InlineData(@"\begin{matrix}| \end{matrix}")]
    [InlineData(@"\begin{matrix}|\end{pmatrix}")]
    [InlineData(@"\\begin{matrix}|\end{matrix}")]
    [InlineData(@"% \begin{matrix}|\end{matrix}")]
    [InlineData(@"\\% \begin{matrix}|\end{matrix}")]
    [InlineData(@"\begin{X}|\end{x}")]
    [InlineData(@"\begin{X*}|\end{X}")]
    [InlineData(@"\begin{}|\end{}")]
    [InlineData(@"\begin{a1}|\end{a1}")]
    [InlineData(@"\begin{X**}|\end{X**}")]
    [InlineData(@"\begin{X}{a{b}}|\end{X}")]
    [InlineData(@"\begin{X}[[a]]|\end{X}")]
    [InlineData("\\begin{X}{a\nb}|\\end{X}")]
    public void EnterFallsBackToOneLineBreak(string input) =>
        AssertEdit(EditorIndent.Enter, input, input.Replace("|", "\r\n|"));

    [Fact]
    public void EnterAfterEndCompletionPlacesTypedTextInTheBody()
    {
        const string text = @"\begin{align}";
        var (completed, start, length) = Apply(text, BraceCompletion.Apply(text, text.Length - 1, 0, '}'));
        var (body, caret, selected) = Apply(completed, EditorIndent.Enter(completed, start, length));
        Assert.Equal("\\begin{align}\r\n  x=1\r\n\\end{align}", body.Remove(caret, selected).Insert(caret, "x=1"));
    }

    [Fact]
    public void RejectsNullText()
    {
        Assert.Throws<ArgumentNullException>("text", () => EditorIndent.Tab(null!, 0, 0));
        Assert.Throws<ArgumentNullException>("text", () => EditorIndent.ShiftTab(null!, 0, 0));
        Assert.Throws<ArgumentNullException>("text", () => EditorIndent.Enter(null!, 0, 0));
    }

    [Theory]
    [InlineData(-1, 0, "selectionStart")]
    [InlineData(3, 0, "selectionStart")]
    [InlineData(0, -1, "selectionLength")]
    [InlineData(1, 2, "selectionLength")]
    [InlineData(1, int.MaxValue, "selectionLength")]
    public void RejectsInvalidSelection(int start, int length, string parameter)
    {
        Assert.Throws<ArgumentOutOfRangeException>(parameter, () => EditorIndent.Tab("ab", start, length));
        Assert.Throws<ArgumentOutOfRangeException>(parameter, () => EditorIndent.ShiftTab("ab", start, length));
        Assert.Throws<ArgumentOutOfRangeException>(parameter, () => EditorIndent.Enter("ab", start, length));
    }

    private static (string Text, int Start, int Length) Parse(string marked)
    {
        var start = marked.IndexOf('|');
        var end = marked.LastIndexOf('|');
        return (marked.Replace("|", ""), start, end == start ? 0 : end - start - 1);
    }

    private static (string Text, int Start, int Length) Apply(string text, BraceEdit? edit)
    {
        Assert.NotNull(edit);
        var result = text.Remove(edit.ReplaceStart, edit.ReplaceLength).Insert(edit.ReplaceStart, edit.Replacement);
        return (result, edit.SelectionStart, edit.SelectionLength);
    }

    private static void AssertEdit(Func<string, int, int, BraceEdit?> key, string input, string expected)
    {
        var (text, start, length) = Parse(input);
        Assert.Equal(Parse(expected), Apply(text, key(text, start, length)));
    }
}
