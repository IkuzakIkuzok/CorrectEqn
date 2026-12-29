using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class EquationSourceTests
{
    private static EquationReading Read(string text, bool covers = false) =>
        EquationSource.Read(text, () => covers, LatexMacros.Empty);

    private static void AssertSuccess(EquationReading reading, EquationReadingKind kind)
    {
        Assert.Equal(kind, reading.Kind);
        Assert.Null(reading.Error);
        Assert.Null(reading.ErrorSource);
        Assert.Equal(0, reading.ErrorPosition);
        Assert.Null(reading.Approximation);
    }

    private static void AssertError(EquationReading reading, LatexErrorKind kind, int position, string source)
    {
        Assert.Equal(EquationReadingKind.Error, reading.Kind);
        Assert.NotNull(reading.Error);
        Assert.Equal(kind, reading.Error.Kind);
        Assert.Equal(position, reading.ErrorPosition);
        Assert.Equal(source, reading.ErrorSource);
        Assert.Null(reading.Reference);
        Assert.Null(reading.Paragraph);
        Assert.Null(reading.Approximation);
    }

    [Theory] // A1, A6
    [InlineData("x^2", false, MathMode.Inline)]
    [InlineData("$$x$$", true, MathMode.Display)]
    public void ConvertsEquations(string text, bool covers, MathMode mode)
    {
        var reading = Read(text, covers);
        AssertSuccess(reading, EquationReadingKind.Equation);
        Assert.Null(reading.Reference);
        Assert.NotNull(reading.Input);
        Assert.Equal(mode, reading.Input.Mode);
        var expected = new LatexInput(covers ? "x" : "x^2", mode);
        Assert.Equal(expected.Body, reading.Input.Body);
        Assert.True(XNode.DeepEquals(OmmlConverter.Convert(expected), reading.Paragraph));
    }

    [Theory] // Empty output A1, A2 and the empty approximation in A4
    [InlineData(@"$\!$", 1, @"\!")]
    [InlineData(@"$\displaystyle$", 1, @"\displaystyle")]
    [InlineData(@"$\textstyle$", 1, @"\textstyle")]
    [InlineData(@"$\label{e}$", 1, @"\label{e}")]
    [InlineData("${}$", 1, "{}")]
    [InlineData("${}{}$", 1, "{}{}")]
    [InlineData(@"$\color{red}$", 1, @"\color{red}")]
    [InlineData(@"$\mathrm{}$", 1, @"\mathrm{}")]
    [InlineData(@"$\text{}$", 1, @"\text{}")]
    [InlineData(@"$\mathrm{\text{}}$", 1, @"\mathrm{\text{}}")]
    [InlineData(@"$\textcolor{red}{}$", 1, @"\textcolor{red}{}")]
    [InlineData(@"\displaystyle", 0, @"\displaystyle")]
    [InlineData("{}", 0, "{}")]
    [InlineData(@"\notag", 0, @"\notag", true)]
    [InlineData(@"\nonumber", 0, @"\nonumber", true)]
    [InlineData(@"\label{e}", 0, @"\label{e}", true)]
    [InlineData(@"\begin{equation*}\end{equation*}", 0, @"\begin{equation*}\end{equation*}", true)]
    [InlineData(@"\[\displaystyle\]", 2, @"\displaystyle", true)]
    [InlineData(@"\[\label{e}\]", 2, @"\label{e}", true)]
    [InlineData(@"\[\notag\]", 2, @"\notag", true)]
    [InlineData(@"\[\text{}\]", 2, @"\text{}", true)]
    [InlineData(@"  $\displaystyle$ ", 3, @"\displaystyle")]
    [InlineData(@"$\color{red}\hfill$", 1, @"\color{red}\hfill")]
    public void RejectsEmptyEquationsAtTheStartOfTheBody(string text, int position, string body, bool covers = false)
    {
        var reading = Read(text, covers);
        AssertError(reading, LatexErrorKind.EmptyEquation, position, body);
        Assert.Equal(0, reading.Error!.Position);
        Assert.NotNull(reading.Input);
        Assert.Equal(body, reading.Input.Body);
        Assert.Equal(covers ? MathMode.Display : MathMode.Inline, reading.Input.Mode);
    }

    [Theory] // Empty output A3
    [InlineData(@"$\,$")]
    [InlineData(@"$\ $")]
    [InlineData("$~$")]
    [InlineData(@"$\quad$")]
    [InlineData(@"$\phantom{x}$")]
    [InlineData(@"$\mathstrut$")]
    [InlineData("${}^{}$")]
    [InlineData(@"$\left.\right.$")]
    [InlineData(@"$\begin{aligned}\end{aligned}$")]
    [InlineData(@"$\sqrt{}$")]
    [InlineData(@"$\frac{}{}$")]
    [InlineData(@"$\text{ }$")]
    [InlineData(@"$\mathrm{x}\!$")]
    [InlineData(@"$\label{e}x$")]
    [InlineData(@"\begin{equation}\end{equation}", true)]
    [InlineData(@"\begin{align*}\end{align*}", true)]
    [InlineData(@"\[{}^{}\]", true)]
    public void KeepsEquationsWithTextSpacesOrStructures(string text, bool covers = false) =>
        AssertSuccess(Read(text, covers), EquationReadingKind.Equation);

    [Fact] // Empty output A4
    public void OffersAnApproximationThatKeepsASpace()
    {
        var reading = Read(@"$\hfill\,$");
        Assert.Equal(EquationReadingKind.Approximable, reading.Kind);
        Assert.NotNull(reading.Error);
        Assert.Equal(LatexErrorKind.UnsupportedCommand, reading.Error.Kind);
        Assert.Equal(@"\hfill", reading.Error.Detail);
        Assert.NotNull(reading.Approximation);
        Assert.Equal(@"\hfill", Assert.Single(reading.Approximation.Approximations).Command);
    }

    [Fact] // Empty output A5
    public void SuggestsTheCommandButOffersNoCorrectionToAnEmptyEquation()
    {
        var reading = Read(@"$\displaystlye$");
        AssertError(reading, LatexErrorKind.UnsupportedCommand, 1, @"\displaystlye");
        Assert.Equal(@"\displaystlye", reading.Error!.Detail);
        Assert.Equal(@"\displaystyle", Assert.Single(reading.Suggestions));
        Assert.Null(reading.Correction);
    }

    [Theory] // Empty output A6
    [InlineData(@"$\hfill$", 7)]
    [InlineData(@"$\vspace{1em}$", 13)]
    [InlineData("$ % c$", 5)]
    [InlineData(@"$\x$", 3, @"\newcommand{\x}{}")]
    public void EmptyExpansionsKeepTheEmptyInputError(string text, int position, string? definition = null)
    {
        var macros = definition is null ? LatexMacros.Empty : LatexMacros.Parse(definition);
        var reading = EquationSource.Read(text, () => false, macros);
        AssertError(reading, LatexErrorKind.Empty, position, text.Substring(1, text.Length - 2));
    }

    [Theory] // Empty output A9
    [InlineData(@"$\!$", false)]
    [InlineData(@"\notag", true)]
    public void ReadAllowingEmptyKeepsEmptyEquations(string text, bool covers)
    {
        var reading = EquationSource.ReadAllowingEmpty(text, () => covers, LatexMacros.Empty);
        AssertSuccess(reading, EquationReadingKind.Equation);
        Assert.NotNull(reading.Paragraph);
    }

    [Fact] // Empty output A9
    public void ReadAllowingEmptyRejectsNullArguments()
    {
        Assert.Throws<ArgumentNullException>(() => EquationSource.ReadAllowingEmpty(null!, () => false, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => EquationSource.ReadAllowingEmpty("x", null!, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => EquationSource.ReadAllowingEmpty("x", () => false, null!));
    }

    [Theory] // A2–A4, A9–A12
    [InlineData("x^2^3", LatexErrorKind.DoubleScript, 3, "x^2^3", 3)]
    [InlineData("  $x^2^3$", LatexErrorKind.DoubleScript, 6, "x^2^3", 3)]
    [InlineData(@"\[ x^2^3 \]", LatexErrorKind.DoubleScript, 6, " x^2^3 ", 4, true)]
    [InlineData(@"\textcolor{blah}{x^2^3}", LatexErrorKind.DoubleScript, 20, @"\textcolor{blah}{x^2^3}", 20)]
    [InlineData(@"\hspace{1cm}x", LatexErrorKind.UnsupportedCommand, 0, @"\hspace{1cm}x", 0)]
    [InlineData("a\r\n}", LatexErrorKind.UnbalancedGroup, 3, "a\n\n}", 3)]
    [InlineData("x\t^2^3", LatexErrorKind.DoubleScript, 4, "x ^2^3", 4)]
    public void ConversionErrorsKeepBodyContextAndOriginalPosition(string text, LatexErrorKind kind,
        int position, string body, int bodyPosition, bool covers = false)
    {
        var reading = Read(text, covers);
        AssertError(reading, kind, position, body);
        Assert.Equal(body, reading.Input?.Body);
        Assert.Equal(bodyPosition, reading.Error!.Position);
    }

    [Theory] // A5, A7, A14
    [InlineData("$$x$$", LatexErrorKind.DisplayRequiresWholeParagraph, 2, "$$x$$")]
    [InlineData(@"\begin{equation}x\end{equation}", LatexErrorKind.DisplayRequiresWholeParagraph, 0, @"\begin{equation}x\end{equation}")]
    [InlineData("$ $", LatexErrorKind.Empty, 1, "$ $")]
    [InlineData("\t$$x\v$$\r", LatexErrorKind.DisplayRequiresWholeParagraph, 3, " $$x\n$$\n")]
    public void ReaderErrorsQuoteNormalisedText(string text, LatexErrorKind kind, int position, string source)
    {
        var reading = Read(text);
        AssertError(reading, kind, position, source);
        Assert.Null(reading.Input);
        Assert.Equal(position, reading.Error!.Position);
    }

    [Theory] // A8
    [InlineData(@"\color{blah}{x}", 0)]
    [InlineData(@"  $\color{blah}{x}$", 3)]
    public void OffersReplacementWithExactError(string text, int position)
    {
        var reading = Read(text);
        Assert.Equal(EquationReadingKind.Approximable, reading.Kind);
        Assert.NotNull(reading.Error);
        Assert.Equal(LatexErrorKind.UnsupportedColor, reading.Error.Kind);
        Assert.Equal("{blah}", reading.Error.Detail);
        Assert.Equal(0, reading.Error.Position);
        Assert.Equal(position, reading.ErrorPosition);
        Assert.Equal(@"\color{blah}{x}", reading.ErrorSource);
        Assert.Equal(reading.ErrorSource, reading.Input?.Body);
        Assert.Null(reading.Reference);
        Assert.Null(reading.Paragraph);
        Assert.NotNull(reading.Approximation);
        Assert.NotEmpty(reading.Approximation.Approximations);
    }

    [Fact] // A13
    public void ReferenceSkipsParagraphCheck()
    {
        var reading = EquationSource.Read(@"\ref{eq:a}", () => throw new InvalidOperationException(), LatexMacros.Empty);
        AssertSuccess(reading, EquationReadingKind.Reference);
        Assert.Equal("eq:a", reading.Reference?.Label);
        Assert.Null(reading.Input);
        Assert.Null(reading.Paragraph);
    }

    [Fact]
    public void ReadsPageReferenceOutsideMath()
    {
        var reading = Read(@"\pageref{eq:a}");
        AssertSuccess(reading, EquationReadingKind.Reference);
        Assert.NotNull(reading.Reference);
        Assert.Equal("eq:a", reading.Reference.Label);
        Assert.Equal(EquationReferenceStyle.Page, reading.Reference.Style);
    }

    [Fact]
    public void RejectsPageReferenceInsideMath()
    {
        var reading = Read(@"$\pageref{a}$");
        Assert.Equal(EquationReadingKind.Error, reading.Kind);
        Assert.NotNull(reading.Error);
        Assert.Equal(LatexErrorKind.UnsupportedCommand, reading.Error.Kind);
        Assert.Equal(@"\pageref", reading.Error.Detail);
    }

    [Theory] // C7
    [InlineData(@"\LaTeX", TexLogoKind.LaTeX)]
    [InlineData(@" \TeX{} ", TexLogoKind.TeX)]
    public void ReadsLogoBeforeCheckingParagraphCoverage(string text, TexLogoKind kind)
    {
        var reading = EquationSource.Read(text, () => throw new InvalidOperationException(), LatexMacros.Empty);
        AssertSuccess(reading, EquationReadingKind.Logo);
        Assert.Equal(kind, reading.Logo?.Kind);
        Assert.Null(reading.Input);
        Assert.Null(reading.Paragraph);
        Assert.Null(reading.Reference);
    }

    [Theory] // C8
    [InlineData(@"$\LaTeX$", @"\LaTeX", 1)]
    [InlineData(@"\LaTeXe", @"\LaTeXe", 0)]
    [InlineData(@"\LaTeX{x}", @"\LaTeX", 0)]
    public void KeepsUnsupportedCommandErrorsForOtherLogoText(string text, string command, int position)
    {
        foreach (var covers in new[] { false, true })
        {
            var reading = Read(text, covers);
            Assert.Equal(EquationReadingKind.Error, reading.Kind);
            Assert.Null(reading.Logo);
            Assert.NotNull(reading.Error);
            Assert.Equal(LatexErrorKind.UnsupportedCommand, reading.Error.Kind);
            Assert.Equal(command, reading.Error.Detail);
            Assert.Equal(position, reading.ErrorPosition);
        }
    }

    [Fact] // A15
    public void MacroErrorsPointToTheCall()
    {
        var macros = LatexMacros.Parse(@"\newcommand{\two}[1]{#1^}");
        var reading = EquationSource.Read(@"\two{a}", () => false, macros);
        AssertError(reading, LatexErrorKind.MissingArgument, 0, @"\two{a}");
    }

    [Fact] // A16
    public void ExcessiveNestingIsAnError()
    {
        var text = string.Concat(Enumerable.Repeat(@"\frac{", 124)) + "x" + string.Concat(Enumerable.Repeat("}{2}", 124));
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(text, MathMode.Inline)));
        AssertError(Read(text), LatexErrorKind.NestingLimit, error.Position, text);
    }

    [Fact] // A17
    public void ChecksParagraphsOnceOnCallingThread()
    {
        var caller = Thread.CurrentThread;
        var calls = 0;
        var reading = EquationSource.Read("x^2", () =>
        {
            Assert.Same(caller, Thread.CurrentThread);
            calls++;
            return false;
        }, LatexMacros.Empty);
        AssertSuccess(reading, EquationReadingKind.Equation);
        Assert.Equal(1, calls);
    }

    [Fact]
    public void ParagraphCheckFailuresPropagate()
    {
        var error = new InvalidOperationException();
        Assert.Same(error, Assert.Throws<InvalidOperationException>(() =>
            EquationSource.Read("x", () => throw error, LatexMacros.Empty)));
    }

    [Fact] // A18
    public void ReadRejectsNullArguments()
    {
        Assert.Throws<ArgumentNullException>(() => EquationSource.Read(null!, () => false, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => EquationSource.Read("x", null!, LatexMacros.Empty));
        Assert.Throws<ArgumentNullException>(() => EquationSource.Read("x", () => false, null!));
    }

    [Theory] // A19
    [InlineData("ab", 0, 1, 1)]
    [InlineData("ab", 2, 1, 3)]
    [InlineData("a\r\nbc", 1, 1, 2)]
    [InlineData("a\r\nbc", 2, 1, 3)]
    [InlineData("a\r\nbc", 3, 2, 1)]
    [InlineData("a\r\nbc", 5, 2, 3)]
    [InlineData("a\n\n\U0001D465", 5, 3, 3)]
    public void CountsLinesAndUtf16Columns(string text, int position, int line, int column) =>
        Assert.Equal((line, column), EquationSource.LineAndColumn(text, position));

    [Fact] // A20
    public void LineAndColumnRejectsInvalidArguments()
    {
        Assert.Throws<ArgumentNullException>(() => EquationSource.LineAndColumn(null!, 0));
        Assert.Throws<ArgumentOutOfRangeException>(() => EquationSource.LineAndColumn("ab", -1));
        Assert.Throws<ArgumentOutOfRangeException>(() => EquationSource.LineAndColumn("ab", 3));
    }

    [Fact] // A21
    public async Task ConcurrentReadsMatchSingleThreadResults()
    {
        const string invalid = "x^2^3";
        const string approximable = @"\color{blah}{x}";
        var error = Read(invalid);
        var offer = Read(approximable);
        using var start = new Barrier(8);
        await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => Task.Factory.StartNew(() =>
        {
            start.SignalAndWait();
            for (var i = 0; i < 200; i++)
            {
                AssertSameReading(error, Read(invalid));
                AssertSameReading(offer, Read(approximable));
            }
        }, CancellationToken.None, TaskCreationOptions.LongRunning, TaskScheduler.Default)));
    }

    private static void AssertSameReading(EquationReading expected, EquationReading actual)
    {
        Assert.Equal(expected.Kind, actual.Kind);
        Assert.Equal(expected.Input?.Body, actual.Input?.Body);
        Assert.Equal(expected.Input?.Mode, actual.Input?.Mode);
        Assert.Equal(expected.Error?.Kind, actual.Error?.Kind);
        Assert.Equal(expected.Error?.Detail, actual.Error?.Detail);
        Assert.Equal(expected.Error?.Position, actual.Error?.Position);
        Assert.Equal(expected.ErrorSource, actual.ErrorSource);
        Assert.Equal(expected.ErrorPosition, actual.ErrorPosition);
        Assert.Null(actual.Reference);
        Assert.Null(actual.Paragraph);
        Assert.True(XNode.DeepEquals(expected.Approximation?.Paragraph, actual.Approximation?.Paragraph));
        Assert.Equivalent(expected.Approximation?.Approximations, actual.Approximation?.Approximations, strict: true);
    }
}
