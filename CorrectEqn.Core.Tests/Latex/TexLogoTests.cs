using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Latex;

public sealed class TexLogoTests
{
    [Theory] // C1
    [InlineData(@"\TeX", TexLogoKind.TeX)]
    [InlineData(@"\LaTeX", TexLogoKind.LaTeX)]
    [InlineData(@" \LaTeX{} ", TexLogoKind.LaTeX)]
    [InlineData(@"\TeX{}", TexLogoKind.TeX)]
    public void ReadsWholeCommand(string text, TexLogoKind expected) =>
        Assert.Equal(expected, TexLogo.TryRead(text)?.Kind);

    [Theory] // C2
    [InlineData(@"\latex")]
    [InlineData(@"\LATEX")]
    [InlineData(@"\Latex")]
    [InlineData(@"\tex")]
    [InlineData(@"\LaTeXe")]
    [InlineData(@"\TeXbook")]
    [InlineData(@"\LaTeX{x}")]
    [InlineData(@"\LaTeX{ }")]
    [InlineData(@"\LaTeX{")]
    [InlineData(@"\LaTeX x")]
    [InlineData(@"\LaTeX*")]
    [InlineData(@"\TeX\TeX")]
    [InlineData(@"\" + @"\LaTeX")]
    [InlineData(@"$\LaTeX$")]
    [InlineData("LaTeX")]
    [InlineData("")]
    public void RejectsOtherSelections(string text) => Assert.Null(TexLogo.TryRead(text));

    private const string Sentence = @"see \LaTeX{} and \TeX here";

    [Theory] // C3, C4
    [InlineData(Sentence, 5, 4, 12)]
    [InlineData(Sentence, 12, 4, 12)]
    [InlineData(Sentence, 18, 17, 21)]
    [InlineData(Sentence, 21, 17, 21)]
    [InlineData(@"\TeX2e", 2, 0, 4)]
    [InlineData(@"\TeX\TeX", 6, 4, 8)]
    [InlineData(@"a\TeX{}b", 7, 1, 7)]
    public void FindsCommandAtCaret(string text, int caret, int start, int end) =>
        Assert.Equal((start, end), TexLogo.Find(text, caret));

    [Theory] // C3, C4
    [InlineData(Sentence, 4)]
    [InlineData(Sentence, 13)]
    [InlineData(Sentence, 17)]
    [InlineData(Sentence, 22)]
    [InlineData(@"\" + @"\LaTeX", 3)]
    [InlineData(@"\LaTeXe", 2)]
    public void FindsNothingOutsideCommand(string text, int caret) => Assert.Null(TexLogo.Find(text, caret));

    [Fact] // C5
    public void ScalesLettersInWordUnits()
    {
        var latex = TexLogo.TryRead(@"\LaTeX")!;
        AssertLetters(latex, 21, ('L', 21, 0, -76), ('A', 15, 2, -32), ('T', 21, 0, -35), ('E', 21, -2, -26), ('X', 21, 0, 0));
        AssertLetters(latex, 24, ('L', 24, 0, -86), ('A', 17, 2, -36), ('T', 24, 0, -40), ('E', 24, -3, -30), ('X', 24, 0, 0));
        AssertLetters(latex, 48, ('L', 48, 0, -173), ('A', 34, 5, -72), ('T', 48, 0, -80), ('E', 48, -5, -60), ('X', 48, 0, 0));
        AssertLetters(latex, 2, ('L', 2, 0, -7), ('A', 2, 0, -3), ('T', 2, 0, -3), ('E', 2, 0, -3), ('X', 2, 0, 0));
        AssertLetters(TexLogo.TryRead(@"\TeX")!, 21, ('T', 21, 0, -35), ('E', 21, -2, -26), ('X', 21, 0, 0));
    }

    private static void AssertLetters(TexLogo logo, int halfPoints, params (char, int, int, int)[] expected) =>
        Assert.Equal(expected, logo.Letters(halfPoints).Select(l => (l.Character, l.HalfPoints, l.Position, l.Spacing)));

    [Fact] // C6
    public void RejectsInvalidArguments()
    {
        Assert.Throws<ArgumentNullException>(() => TexLogo.TryRead(null!));
        Assert.Throws<ArgumentNullException>(() => TexLogo.Find(null!, 0));
        Assert.Throws<ArgumentOutOfRangeException>(() => TexLogo.Find("a", -1));
        Assert.Throws<ArgumentOutOfRangeException>(() => TexLogo.Find("a", 2));
        var logo = TexLogo.TryRead(@"\TeX")!;
        Assert.Throws<ArgumentOutOfRangeException>(() => logo.Letters(1));
        Assert.Throws<ArgumentOutOfRangeException>(() => logo.Letters(0));
    }
}
