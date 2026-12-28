using CorrectEqn.Core.Latex;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Latex;

public sealed class LatexMathLocatorTests
{
    [Theory]
    [InlineData("x $a+|b$ y", 2, "$a+b$")] // A1
    [InlineData("x $a$| y", 2, "$a$")] // A2
    [InlineData("x $|a$ y", 2, "$a$")]
    [InlineData("$a$|$b$", 0, "$a$")] // A4
    [InlineData("$a$$|b$", 3, "$b$")]
    [InlineData("$a$ and $b|$", 8, "$b$")] // A5
    [InlineData(@"\$5 and $x|$", 8, "$x$")] // A6
    [InlineData(@"$\$|$", 0, @"$\$$")]
    [InlineData(@"a\\$x|$", 3, "$x$")]
    [InlineData("$$x|$$", 0, "$$x$$")] // A7
    [InlineData(@"\[x|\]", 0, @"\[x\]")]
    [InlineData(@"\(x|\)", 0, @"\(x\)")]
    [InlineData(@"a \(x\) and \(y|\)", 12, @"\(y\)")]
    [InlineData(@"$x|$ \) $", 0, "$x$")] // A10
    [InlineData("\uFFFC $a|$", 2, "$a$")] // A11
    [InlineData("$a$|", 0, "$a$")] // A13
    [InlineData("$a|$ $unclosed", 0, "$a$")]
    [InlineData("$a$ and $a|$", 8, "$a$")]
    [InlineData("$a|$\uFFFC", 0, "$a$")]
    [InlineData(@"\|(x\)", 0, @"\(x\)")]
    [InlineData("$|$x$$", 0, "$$x$$")]
    [InlineData(@"$$x\tag{$A|$}$$", 0, @"$$x\tag{$A$}$$")]
    [InlineData(@"$$x|\tag{$A$}$$", 0, @"$$x\tag{$A$}$$")]
    [InlineData(@"\[x\tag{$A$}|\]", 0, @"\[x\tag{$A$}\]")]
    [InlineData(@"\[x\tag{$a$}\]|", 0, @"\[x\tag{$a$}\]")]
    [InlineData(@"$$x\tag{a$\alpha$b}|$$", 0, @"$$x\tag{a$\alpha$b}$$")]
    [InlineData(@"$$x\tag{{$A$}}|$$", 0, @"$$x\tag{{$A$}}$$")]
    [InlineData(@"$$x\tag{\}$A$}|$$", 0, @"$$x\tag{\}$A$}$$")]
    [InlineData(@"$$x\tag{$A$$B$}|$$", 0, @"$$x\tag{$A$$B$}$$")]
    [InlineData(@"$$x\tag{$a$}$$ $$y\tag{$b|$}$$", 15, @"$$y\tag{$b$}$$")]
    [InlineData(@"$$x\tag{$A$}$$ and $b|$", 19, @"$b$")]
    [InlineData(@"$$x\\{$a|$}$$", 0, @"$$x\\{$a$}$$")]
    [InlineData(@"$$a{|$$", 0, @"$$a{$$")]
    [InlineData(@"\[a{|\]", 0, @"\[a{\]")]
    [InlineData(@"$$x\tag{$$a$$}|$$", 11, @"$$}$$")]
    [InlineData(@"$x\tag{$A$}|$", 9, @"$}$")]
    public void FindsExactDelimitedRange(string marked, int start, string expected)
    {
        var caret = marked.IndexOf('|');
        var text = marked.Remove(caret, 1);
        var result = LatexMathLocator.Find(text, caret);
        Assert.True(result.HasValue);
        Assert.Equal((start, start + expected.Length), result.Value);
        Assert.Equal(expected, text.Substring(result.Value.Start, result.Value.End - result.Value.Start));
    }

    [Theory]
    [InlineData("x |$a$ y")] // A3
    [InlineData("x $a$ |y")]
    [InlineData("$a$ te|xt $b$")] // A5
    [InlineData("$a+|b")] // A8
    [InlineData("$a$ $b|")]
    [InlineData(@"\(a|")]
    [InlineData(@"\(a|$ b$")] // A9
    [InlineData("$$a|$ b$$")]
    [InlineData(@"$a\(b|$")]
    [InlineData(@"a\)b $x|$")] // A10
    [InlineData("$a \uFFFC b|$")] // A11
    [InlineData("\uFFFC|")]
    [InlineData(@"\begin{equation}x|\end{equation}")] // A12
    [InlineData("|")]
    [InlineData(@"\|")]
    [InlineData(@"a\]b $x|$")]
    [InlineData(@"\[a|\)")]
    [InlineData(@"\(a|\[")]
    [InlineData(@"$$a|\]$$")]
    [InlineData("|$a$")]
    [InlineData(@"\$x|\$")]
    [InlineData(@"$a\$|but no closer")]
    [InlineData(@"$$x\{$a|$\}$$")]
    [InlineData(@"\[x\{$a|$\}\]")]
    [InlineData(@"$$a}{$b|$$")]
    [InlineData(@"$$a{$b|$$")]
    [InlineData(@"$$x\tag{$a}$$|")]
    [InlineData(@"$$x\tag{$A$} y|")]
    [InlineData(@"\[x\tag{$$A$$}|\]")]
    [InlineData(@"\[x\tag{\]$A$}|\]")]
    [InlineData(@"$a{$b|$")]
    [InlineData(@"\(x{$a$}|\)")]
    [InlineData("$$x\\tag{$A\uFFFC$}|$$")]
    public void RejectsMissingOrAmbiguousMath(string marked)
    {
        var caret = marked.IndexOf('|');
        Assert.Null(LatexMathLocator.Find(marked.Remove(caret, 1), caret));
    }

    [Fact] // A13
    public void RejectsNullText() => Assert.Throws<ArgumentNullException>(() => LatexMathLocator.Find(null!, 0));

    [Theory] // A13
    [InlineData(-1)]
    [InlineData(4)]
    public void RejectsCaretOutsideText(int caret) =>
        Assert.Throws<ArgumentOutOfRangeException>(() => LatexMathLocator.Find("$a$", caret));
}
