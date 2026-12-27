using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using Xunit;
using static CorrectEqn.Core.EquationReadingKind;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class LatexErrorMarkTests
{
    [Theory]
    [InlineData(@"\alhpa + x", Error, 0, 6)]
    [InlineData(@"x \alhpa*", Error, 2, 6)]
    [InlineData(@"\,\alhpa", Error, 2, 6)]
    [InlineData("a}b", Error, 1, 1)]
    [InlineData("x^2^3", Error, 3, 1)]
    [InlineData(@"\\x", Error, 0, 2)]
    [InlineData("$x$ $y", Error, 0, 1)]
    [InlineData("a & b", Error, 2, 1)]
    [InlineData(@"\begin{foo}x\end{foo}", Error, 0, 6)]
    [InlineData("\U0001D465}", Error, 2, 1)]
    [InlineData("x^", Error, 2, null)]
    [InlineData("x^\n", Error, 2, null)]
    [InlineData(@"\frac{a}", Error, 8, null)]
    [InlineData(@"\color{blah}{x}", Approximable, 0, 6)]
    [InlineData(@"\sqrt[\uproot{2}3]{x}", Approximable, 6, 7)]
    public void MarksTokenAtReadingPosition(string text, EquationReadingKind kind, int position, int? length)
    {
        var reading = EquationSource.Read(text, () => false, LatexMacros.Empty);
        Assert.Equal(kind, reading.Kind);
        Assert.Equal(position, reading.ErrorPosition);
        (int, int)? expected = length is { } size ? (position, size) : null;
        Assert.Equal(expected, LatexErrorMark.Find(text, reading.ErrorPosition));
    }

    [Theory]
    [InlineData("ab", -1)]
    [InlineData("ab", 2)]
    [InlineData("a\r\nb", 1)]
    [InlineData("a\r\nb", 2)]
    public void SkipsMissingCharactersAndLineBreaks(string text, int position) =>
        Assert.Null(LatexErrorMark.Find(text, position));

    [Theory]
    [InlineData(@"x\", 1, 1)]
    [InlineData("\\\n", 0, 1)]
    [InlineData("\\\r", 0, 1)]
    [InlineData("\\" + "\U0001D465", 0, 3)]
    [InlineData("\U0001D465", 0, 2)]
    [InlineData("\U0001D465", 1, 1)]
    [InlineData(@"\AlphA漢", 0, 6)]
    [InlineData(@"\漢x", 0, 2)]
    public void CountsUtf16UnitsFromPosition(string text, int position, int length) =>
        Assert.Equal((position, length), LatexErrorMark.Find(text, position));

    [Fact]
    public void RejectsNullText() =>
        Assert.Throws<ArgumentNullException>("text", () => LatexErrorMark.Find(null!, 0));
}
