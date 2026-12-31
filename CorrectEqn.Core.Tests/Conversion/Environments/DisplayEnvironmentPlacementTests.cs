using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Environments;

public sealed class DisplayEnvironmentPlacementTests
{
    private const string EquationMacro = @"\newcommand\eq[1]{\begin{equation}#1\end{equation}}";

    private static XElement Convert(string text) => OmmlConverter.Convert(LatexInputReader.Read(text, true), LatexMacros.Empty);

    private static void AssertPlacementError(LatexConversionException error, int position)
    {
        Assert.Equal(LatexErrorKind.DisplayEnvironmentNotAlone, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Null(error.Detail);
    }

    [Theory] // C1-C7
    [InlineData(@"\begin{equation}x=1\end{equation}.", 33)]
    [InlineData(@"\begin{equation}x=1\end{equation} .", 34)]
    [InlineData(@"\begin{equation}x=1\end{equation},\quad", 33)]
    [InlineData(@"\begin{equation*}x=1\end{equation*}.", 35)]
    [InlineData(@"\begin{align}a\\b\end{align}.", 28)]
    [InlineData(@"\begin{align*}a\\b\end{align*}.", 30)]
    [InlineData(@"\begin{gather}a\end{gather}.", 27)]
    [InlineData(@"\begin{gather*}a\end{gather*}.", 29)]
    [InlineData(@"a\begin{equation}x=1\end{equation}", 1)]
    [InlineData(@"\color{red}x\begin{equation}a\end{equation}", 12)]
    [InlineData(@"\displaystyle\begin{equation}a\end{equation}", 13)]
    [InlineData(@"\!\begin{equation}a\end{equation}", 2)]
    [InlineData(@"\begin{equation}a\end{equation}\begin{equation}b\end{equation}", 31)]
    [InlineData(@"\begin{equation}a\end{equation}\label{x}", 31)]
    [InlineData(@"\begin{equation}a\end{equation}\,", 31)]
    [InlineData(@"\begin{equation}a\end{equation}\\", 31)]
    [InlineData(@"\begin{equation}a\tag{A}\end{equation}.", 38)]
    [InlineData(@"\begin{equation}a\end{equation}\foo", 31)]
    [InlineData(@"\begin{equation}a\end{equation}x", 31)]
    [InlineData(@"\begin{equation}a\end{equation}^2", 31)]
    [InlineData(@"\frac{\begin{equation}a\end{equation}}{2}", 6)]
    [InlineData(@"\frac{\begin{align*}a\end{align*}}{2}", 6)]
    [InlineData(@"{\begin{equation}a\end{equation}}", 1)]
    [InlineData(@"\textcolor{red}{\begin{equation}a\end{equation}}", 16)]
    [InlineData(@"\left(\begin{equation}a\end{equation}\right)", 6)]
    [InlineData(@"\begin{equation}\begin{align}a\end{align}\end{equation}", 16)]
    [InlineData(@"\[\begin{equation}a\end{equation}.\]", 31)]
    [InlineData(@"\begin{equation}\textstyle\sum_i a\end{equation}.", 48)]
    [InlineData(@"\textstyle\sum_i a\begin{equation}b\end{equation}", 18)]
    public void ReportsMisplacedBeginOrFirstTrailingCharacter(string text, int position) =>
        AssertPlacementError(Assert.Throws<LatexConversionException>(() => Convert(text)), position);

    [Fact] // C7
    public void ErrorInsideEnvironmentPrecedesTrailingText()
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(@"\begin{equation}a\foo\end{equation}."));
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(17, error.Position);
    }

    [Theory] // C8
    [InlineData(@"\begin{equation}a\end{equation}%c" + "\n.", 34)]
    [InlineData(@"\eq{a}.", 6, EquationMacro)]
    [InlineData(@"x\eq{a}", 1, EquationMacro)]
    public void ReportsPositionInOriginalBody(string body, int position, string? definition = null)
    {
        var macros = definition is null ? LatexMacros.Empty : LatexMacros.Parse(definition);
        var input = new LatexInput(body, MathMode.Display);
        AssertPlacementError(Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input, macros)), position);
    }

    [Theory] // C8
    [InlineData("%c\n" + @"\begin{equation}a\end{equation}")]
    [InlineData(@"\eq{a}", EquationMacro)]
    [InlineData(@"\red\begin{equation}a\end{equation}", @"\newcommand\red{\color{red}}")]
    [InlineData(@"\begin{equation}a\end{equation}\empty", @"\newcommand\empty{}")]
    public void AcceptsEnvironmentAloneAfterExpansion(string body, string? definition = null)
    {
        var macros = definition is null ? LatexMacros.Empty : LatexMacros.Parse(definition);
        Assert.NotNull(OmmlConverter.Convert(new LatexInput(body, MathMode.Display), macros));
    }

    [Theory] // C10
    [InlineData(@"x\begin{multline}a\end{multline}", MathMode.Display, LatexErrorKind.UnsupportedEnvironment)]
    [InlineData(@"x\begin{equation}a\end{equation}", MathMode.Inline, LatexErrorKind.MisplacedToken)]
    public void EnvironmentAndModeChecksPrecedePlacement(string body, MathMode mode, LatexErrorKind kind)
    {
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(body, mode)));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(1, error.Position);
    }

    [Theory] // C11
    [InlineData(@"\begin{equation}x=1\end{equation}")]
    [InlineData(@"\begin{equation}x=1.\end{equation}")]
    [InlineData(@"\color{red}\begin{align}a\tag{1}\\b\end{align}")]
    [InlineData(@"\color[HTML]{FF0000} \color{blue}\begin{equation}a\end{equation}")]
    [InlineData(@"\begin{aligned}a\\b\end{aligned}.")]
    [InlineData(@"\begin{equation}\begin{aligned}a\\b\end{aligned}\end{equation}")]
    public void ValidPlacementsConvert(string text) => Assert.NotNull(Convert(text));

    [Theory] // C11
    [InlineData(@"\begin{equation}a\end{equation}%c", @"\begin{equation}a\end{equation}")]
    [InlineData(@"  \begin{equation}a\end{equation}  ", @"\begin{equation}a\end{equation}")]
    [InlineData(@"$$\begin{equation}a\end{equation}$$", @"\begin{equation}a\end{equation}")]
    [InlineData(@"\[\begin{align}a\\b\end{align}\]", @"\begin{align}a\\b\end{align}")]
    public void TriviaAndDisplayDelimitersPreserveOmml(string text, string bare) =>
        Assert.Equal(Convert(bare).ToString(SaveOptions.DisableFormatting), Convert(text).ToString(SaveOptions.DisableFormatting));

    [Theory] // C14
    [InlineData(@"\begin{multline}a\end{multline}.", EquationReadingKind.Error, LatexErrorKind.DisplayEnvironmentNotAlone, 31)]
    [InlineData(@"\begin{equation}a\end{equation}\hfill", EquationReadingKind.Approximable, LatexErrorKind.DisplayEnvironmentNotAlone, 31)]
    [InlineData(@"\vspace{1pt}\begin{equation}a\end{equation}", EquationReadingKind.Approximable, LatexErrorKind.UnsupportedCommand, 0)]
    [InlineData(@"\begin{equation}x=1\end{equation}.", EquationReadingKind.Error, LatexErrorKind.DisplayEnvironmentNotAlone, 33)]
    [InlineData(@"\begin{multline}a\\b\end{multline}", EquationReadingKind.Approximable, LatexErrorKind.UnsupportedEnvironment, 0)]
    public void ReadingOffersOnlyValidApproximations(string text, EquationReadingKind kind, LatexErrorKind error, int position)
    {
        var reading = EquationSource.Read(text, () => true, LatexMacros.Empty);
        Assert.Equal(kind, reading.Kind);
        Assert.Equal(error, reading.Error?.Kind);
        Assert.Equal(position, reading.Error?.Position);
    }

    [Theory] // C16
    [InlineData(@"\begin{equation}\alhpa\end{equation}.")]
    [InlineData(@"\begin{equaton}x\end{equaton}.")]
    public void CorrectionCannotLeaveTrailingText(string text) =>
        Assert.Null(EquationSource.Read(text, () => true, LatexMacros.Empty).Correction);

    [Theory] // C16
    [InlineData(@"\begin{equation}x=1\end{equation}.", "x", LatexFindFailure.TextUnreadable)]
    [InlineData("x", @"\begin{equation}x=1\end{equation}.", LatexFindFailure.FindUnreadable)]
    public void StructureFindReportsTrailingText(string text, string find, LatexFindFailure failure)
    {
        var result = LatexFind.Find(text, find, new LatexFindOptions(LatexFindMode.Structure, true, true, LatexMacros.Empty));
        Assert.Equal(failure, result.Failure);
        Assert.Equal(33, result.FailurePosition);
        Assert.Equal(LatexErrorKind.DisplayEnvironmentNotAlone, result.Error?.Kind);
    }
}
