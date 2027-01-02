using CorrectEqn.Core.Latex;
using System.Linq;
using System.Text;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class EquationCorrectionTests
{
    private static EquationReading Read(string text, bool covers = false) =>
        EquationSource.Read(text, () => covers, LatexMacros.Empty);

    [Theory] // C10
    [InlineData("Alignat", "alignat")]
    [InlineData("lignat", "alignat")]
    [InlineData("flalig", "flalign")]
    [InlineData("alignats", "alignat*", "alignat")]
    [InlineData("flalignn", "flalign*", "flalign")]
    [InlineData("salignat", "xalignat", "alignat")]
    [InlineData("aligna", "align*", "align", "alignat")]
    [InlineData("alignt", "align*", "align", "alignat")]
    [InlineData("falign", "align", "flalign")]
    [InlineData("lalign", "align", "flalign")]
    [InlineData("alignad", "alignat", "aligned")]
    [InlineData("alignet", "alignat", "aligned")]
    [InlineData("aligneda", "aligned", "alignedat")]
    [InlineData("alignedt", "aligned", "alignedat")]
    [InlineData("alignat")]
    [InlineData("xalignat")]
    [InlineData("xxalignat")]
    public void AlignmentCandidatesGiveNoCorrection(string name, params string[] expected)
    {
        var reading = Read(@"$\begin{" + name + @"}{c}a\end{" + name + "}$");
        Assert.Equal(EquationReadingKind.Error, reading.Kind);
        Assert.Equal(expected, reading.Suggestions);
        Assert.Null(reading.Correction);
    }

    [Theory] // C9
    [InlineData("Subarray")]
    [InlineData("subarry")]
    [InlineData("suarray")]
    [InlineData("subarrays")]
    public void CorrectsSubarrayAtBothEnds(string name)
    {
        var reading = Read(@"$\begin{" + name + @"}{c}a\end{" + name + "}$");
        Assert.Equal(["subarray"], reading.Suggestions);
        Assert.Equal(@"$\begin{subarray}{c}a\end{subarray}$", reading.Correction?.Text);
    }

    [Theory] // C9
    [InlineData(@"$\ovver$", @"$\over$")]
    [InlineData(@"$\Over$", @"$\over$")]
    [InlineData(@"$\atpo$", @"$\atop$")]
    [InlineData(@"$\chose$", @"$\choose$")]
    [InlineData(@"$\Aabove$")]
    [InlineData(@"$\genfarc$")]
    [InlineData(@"$\rooot$")]
    [InlineData(@"$\overwithdelim$")]
    [InlineData(@"$\brac$")]
    [InlineData(@"$\frace$")]
    [InlineData(@"$\Abrace$")]
    [InlineData(@"$\brave$")]
    [InlineData(@"$\overt$")]
    [InlineData(@"$\top$")]
    [InlineData(@"$\lbrack$")]
    [InlineData(@"$\rhot$")]
    [InlineData(@"$\ovee$")]
    [InlineData(@"$\Of$")]
    [InlineData(@"$\ofx$")]
    public void FractionAndRootCorrections(string text, string? expected = null) =>
        Assert.Equal(expected, Read(text).Correction?.Text);

    [Theory] // C9
    [InlineData(@"$\brace$")]
    [InlineData(@"$\brack$")]
    [InlineData(@"$\choose$")]
    [InlineData(@"$\over$")]
    public void EmptyFractionsNeedNoCorrection(string text)
    {
        var reading = Read(text);
        Assert.Equal(EquationReadingKind.Equation, reading.Kind);
        Assert.Null(reading.Correction);
        Assert.Empty(reading.Suggestions);
    }

    [Theory] // K1, K2, K9
    [InlineData(@"\alhpa", @"\alpha", 1, @"\alhpa", @"\alpha")]
    [InlineData(@"\alhpa + \alhpa^2 % \alhpa", @"\alpha + \alpha^2 % \alhpa", 2, @"\alhpa", @"\alpha")]
    [InlineData(@"\text{\alhpa} + \alhpa", @"\text{\alhpa} + \alpha", 1, @"\alhpa", @"\alpha")]
    [InlineData(@"\operatorname{\alhpa} + \alhpa", @"\operatorname{\alpha} + \alpha", 2, @"\alhpa", @"\alpha")]
    [InlineData(@"\begin{equation}\alhpa\label{\alhpa}\end{equation}",
        @"\begin{equation}\alpha\label{\alhpa}\end{equation}", 1, @"\alhpa", @"\alpha", true)]
    [InlineData(@"\begin{matrx}a\end{matrx} % \end{matrx}", @"\begin{matrix}a\end{matrix} % \end{matrx}", 2, "matrx", "matrix")]
    [InlineData(@"\begin{matrx}\begin{matrx}a\end{matrx}\end{matrx}",
        @"\begin{matrix}\begin{matrix}a\end{matrix}\end{matrix}", 4, "matrx", "matrix")]
    [InlineData(@"\begin{matrx}a\end{matrix}", @"\begin{matrix}a\end{matrix}", 1, "matrx", "matrix")]
    [InlineData(@"$\alhpa$", @"$\alpha$", 1, @"\alhpa", @"\alpha")]
    [InlineData(@"$\alhpa$", @"$\alpha$", 1, @"\alhpa", @"\alpha", true)]
    [InlineData(@"$$\alhpa$$", @"$$\alpha$$", 1, @"\alhpa", @"\alpha", true)]
    [InlineData(@"\fracc12 + \fracc34", @"\frac12 + \frac34", 2, @"\fracc", @"\frac")]
    [InlineData(@"$\begin{matrrix}a\end{matrrix}$ ", @"$\begin{matrix}a\end{matrix}$ ", 2, "matrrix", "matrix")]
    [InlineData("\t% \\end{matrx}\r\\begin{matrx}\\%\\end{matrx}\v", "\t% \\end{matrx}\r\\begin{matrix}\\%\\end{matrix}\v",
        2, "matrx", "matrix")]
    [InlineData(@"\text{\\end{matrx}}\begin{matrx}a\end{matrx}", @"\text{\\end{matrx}}\begin{matrix}a\end{matrix}",
        2, "matrx", "matrix")]
    public void CorrectsOnlyReportedNames(string text, string expected, int count, string original, string replacement,
        bool covers = false)
    {
        var reading = Read(text, covers);
        var correction = reading.Correction;
        Assert.NotNull(correction);
        Assert.Same(correction, reading.Correction);
        Assert.Equal(original, correction.Original);
        Assert.Equal(replacement, correction.Replacement);
        Assert.Equal(count, correction.Positions.Count);
        Assert.Equal(expected, correction.Text);
        Assert.Equal(EquationReadingKind.Equation, correction.Reading.Kind);
        Assert.Equal(reading.Input!.Mode, correction.Reading.Input!.Mode);
        Assert.Equal(Read(expected, covers).Input!.Body, correction.Reading.Input.Body);

        var name = original.TrimStart('\\');
        var rebuilt = new StringBuilder();
        var start = 0;
        foreach (var position in correction.Positions)
        {
            Assert.InRange(position, start, text.Length - name.Length);
            Assert.Equal(name, text.Substring(position, name.Length));
            rebuilt.Append(text, start, position - start).Append(replacement.TrimStart('\\'));
            start = position + name.Length;
        }
        Assert.Equal(correction.Text, rebuilt.Append(text.Substring(start)).ToString());
    }

    [Theory] // K3, K9
    [InlineData(@"\sinn x")]
    [InlineData(@"\alhpa + \bteta")]
    [InlineData(@"\alhpa \shortmid")]
    [InlineData(@"\begin {matrx}a\end{matrx}")]
    [InlineData(@"\text{\end{matrx}} \begin{matrx}a\end{matrx}")]
    [InlineData(@"\begin{matrx}a\end{matrx} + \begin{matrix}b\end{matrx}")]
    [InlineData(@"\begin{matrx}\text{\end{matrx}}\text{\begin{matrix}}\end{matrix}")]
    [InlineData(@"\begin{matrx}a\end {matrx}")]
    public void RefusesUncertainOrNonStrictCorrections(string text) => Assert.Null(Read(text).Correction);

    [Fact] // K3
    public void DoesNotCorrectAnExpansion()
    {
        var macros = LatexMacros.Parse(@"\newcommand\foo{\alhpa}");
        var reading = EquationSource.Read(@"\foo", () => false, macros);
        Assert.Equal([@"\alpha"], reading.Suggestions);
        Assert.Null(reading.Correction);
    }

    [Fact]
    public void ReusesTheOriginalMacrosForTheCorrectedReading()
    {
        var macros = LatexMacros.Parse(@"\newcommand\alphabeta{x}");
        var reading = EquationSource.Read(@"\alhpabeta", () => false, macros);
        Assert.Equal(@"\alphabeta", reading.Correction?.Text);
        Assert.Equal(EquationReadingKind.Equation, reading.Correction?.Reading.Kind);
    }

    [Fact] // K4
    public void PositionsStartAfterBackslashes() =>
        Assert.Equal([1, 10], Read(@"\alhpa + \alhpa^2 % \alhpa").Correction!.Positions);

    [Fact] // K7
    public void ReusesParagraphCoverage()
    {
        var calls = 0;
        var reading = EquationSource.Read(@"\alhpa", () => ++calls == 1, LatexMacros.Empty);
        Assert.NotNull(reading.Correction);
        Assert.Equal(1, calls);
    }

    [Theory] // K8 and the separate limit on ends
    [InlineData(@"\alhpa", @"\alpha", 20)]
    [InlineData(@"\begin{matrx}a\end{matrx}", @"\begin{matrix}a\end{matrix}", 40)]
    public void CorrectsTwentyButNotTwentyOne(string source, string expected, int positions)
    {
        var twenty = string.Join(" + ", Enumerable.Repeat(source, 20));
        var correction = Read(twenty).Correction;
        Assert.NotNull(correction);
        Assert.Equal(positions, correction.Positions.Count);
        Assert.Equal(string.Join(" + ", Enumerable.Repeat(expected, 20)), correction.Text);
        Assert.Null(Read(twenty + " + " + source).Correction);
    }
}
