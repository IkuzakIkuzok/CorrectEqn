using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Environments;

// multline is rejected in strict conversion and approximated as gather (task 20261217-multline-approximation).
public sealed class MultlineApproximationTests
{
    private static ApproximateConversion Approximate(string source, MathMode mode = MathMode.Display) =>
        OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);

    private static string[] Entries(ApproximateConversion conversion) =>
        [.. conversion.Approximations.Select(entry => $"{entry.Original} -> {entry.Replacement} ({entry.Kind})")];

    [Theory] // A1
    [InlineData(@"\begin{multline}a\\b\\c\end{multline}", @"\begin{gather}a\notag\\b\notag\\c\end{gather}", "multline")]
    [InlineData(@"\begin{multline*}a\\b\end{multline*}", @"\begin{gather*}a\\b\end{gather*}", "multline*")]
    [InlineData(@"\begin{multline}a\tag{1}\\b\end{multline}", @"\begin{gather}a\notag\\b\tag{1}\end{gather}", "multline")]
    [InlineData(@"\begin{multline}a\label{eq:x}\\b\end{multline}", @"\begin{gather}a\notag\\b\label{eq:x}\end{gather}", "multline")]
    [InlineData(@"\begin{multline}a\notag\\b\end{multline}", @"\begin{gather}a\notag\\b\notag\end{gather}", "multline")]
    [InlineData(@"\begin{multline*}a\tag{1}\\b\end{multline*}", @"\begin{gather*}a\\b\tag{1}\end{gather*}", "multline*")]
    [InlineData(@"\begin{multline}a\end{multline}", @"\begin{gather}a\end{gather}", "multline")]
    [InlineData(@"\begin{multline*}a\end{multline*}", @"\begin{gather*}a\end{gather*}", "multline*")]
    [InlineData(@"\begin{multline}a\\[2pt]b\end{multline}", @"\begin{gather}a\notag\\[2pt]b\end{gather}", "multline")]
    public void LinesBecomeGatherRowsWithOneNumberOnTheLast(string source, string gather, string name)
    {
        var multline = Approximate(source);
        var expected = Approximate(gather);
        Assert.True(XNode.DeepEquals(expected.Paragraph, multline.Paragraph), multline.Paragraph.ToString());
        var replacement = name == "multline" ? @"\begin{gather}" : @"\begin{gather*}";
        Assert.Equal([$@"\begin{{{name}}} -> {replacement} (Replacement)", .. Entries(expected)], Entries(multline));
    }

    [Theory] // A2
    [InlineData(@"\begin{multline}a\tag{1}\\b\tag{2}\end{multline}", 27)]
    [InlineData(@"\begin{multline}a\label{x}\\b\label{y}\end{multline}", 29)]
    [InlineData(@"\begin{multline}a&b\end{multline}", 17)]
    public void SecondNumberCommandsAndAlignmentAreMisplaced(string source, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Approximate(source));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
        Assert.Equal(position, error.Position);
    }

    [Theory] // A3
    [InlineData(@"\begin{multline}a\\b\end{multline}", "multline")]
    [InlineData(@"\begin{multline*}a\end{multline*}", "multline*")]
    public void StrictConversionAndInlineMathRejectMultline(string source, string name)
    {
        foreach (var mode in new[] { MathMode.Display, MathMode.Inline })
        {
            var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(source, mode)));
            Assert.Equal(LatexErrorKind.UnsupportedEnvironment, error.Kind);
            Assert.Equal(name, error.Detail);
            Assert.Equal(0, error.Position);
        }
        var inline = Assert.Throws<LatexConversionException>(() => Approximate(source, MathMode.Inline));
        Assert.Equal(LatexErrorKind.MisplacedToken, inline.Kind);
        Assert.Equal(0, inline.Position);
    }

    [Theory] // A4
    [InlineData(@"\begin{multline}a\\b\end{multline}")]
    [InlineData(@"\begin{multline*}a\\b\end{multline*}")]
    public void SelectedMultlineIsDisplayMath(string selection)
    {
        Assert.Equal(MathMode.Display, LatexInputReader.Read(selection, coversWholeParagraphs: true).Mode);
        var error = Assert.Throws<LatexConversionException>(() => LatexInputReader.Read(selection, coversWholeParagraphs: false));
        Assert.Equal(LatexErrorKind.DisplayRequiresWholeParagraph, error.Kind);
    }

    [Theory] // C9
    [InlineData(@"x\begin{multline}a\end{multline}", 1)]
    [InlineData(@"\begin{multline}a\end{multline}x", 31)]
    [InlineData(@"\frac{\begin{multline}a\end{multline}}{2}", 6)]
    [InlineData(@"\frac{\begin{multline}a\end{multline}}{\begin{multline}b\end{multline}}", 6)]
    [InlineData(@"\begin{multline*}a\end{multline*}.", 33)]
    public void MultlineMustBeTheWholeEquation(string source, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => Approximate(source));
        Assert.Equal(LatexErrorKind.DisplayEnvironmentNotAlone, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Null(error.Detail);
    }
}
