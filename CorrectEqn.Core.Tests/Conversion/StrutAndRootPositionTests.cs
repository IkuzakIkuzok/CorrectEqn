using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class StrutAndRootPositionTests
{
    private const string StrutName = "mathstrut";
    private const string Strut = @"\" + StrutName;
    private const string BothShifts = @"\leftroot{-2}\uproot{2} 3";

    private static LatexInput Root(string degree) => new(@"\sqrt[" + degree + "]{x}", MathMode.Inline);
    private static string Strict(LatexInput input) => OmmlConverter.Convert(input).ToString(SaveOptions.DisableFormatting);

    [Theory] // S1, S2
    [InlineData("x^" + Strut, @"x^{\vphantom{(}}")]
    [InlineData(@"\frac" + Strut + " x", @"\frac{\vphantom{(}}{x}")]
    [InlineData(@"\sqrt" + Strut, @"\sqrt{\vphantom{(}}")]
    [InlineData("a" + Strut + " b", @"a\vphantom{(}b")]
    [InlineData(Strut, @"\vphantom{(}")]
    [InlineData(@"\left(" + Strut + @" x\right)", @"\left(\vphantom{(}x\right)")]
    [InlineData(@"\sum" + Strut + "_i", @"\sum{\vphantom{(}}_i")]
    [InlineData(Strut + "^2", @"{\vphantom{(}}^2")]
    [InlineData(@"\sqrt{" + Strut + @" a}+\sqrt{" + Strut + " b}", @"\sqrt{{\vphantom{(}}a}+\sqrt{{\vphantom{(}}b}")]
    public void StrutMatchesVerticalPhantom(string source, string expected)
    {
        foreach (var mode in new[] { MathMode.Inline, MathMode.Display })
            Assert.Equal(Strict(new LatexInput(expected, mode)), Strict(new LatexInput(source, mode)));
    }

    [Fact] // S3, R1h
    public void ReaderDistinguishesExactAndApproximateCommands()
    {
        Assert.Equal(EquationReadingKind.Equation, EquationSource.Read(Strut + " x", () => false, LatexMacros.Empty).Kind);
        Assert.Equal(EquationReadingKind.Approximable, EquationSource.Read(Root(@"\uproot{2}3").Body, () => false, LatexMacros.Empty).Kind);
    }

    [Theory] // R1a
    [InlineData(BothShifts, @"\leftroot")]
    [InlineData(@"\uproot{2}3", @"\uproot")]
    public void StrictConversionRejectsFirstShift(string degree, string command) =>
        AssertUnsupported(Assert.Throws<LatexConversionException>(() => Strict(Root(degree))), command, 6);

    [Theory] // R1b-R1e, R1i
    [InlineData(BothShifts, "3", @"\leftroot", @"\uproot")]
    [InlineData(@"\uproot2 3", "3", @"\uproot")]
    [InlineData(@"{\uproot{+1}3}", "{3}", @"\uproot")]
    [InlineData(@"\leftroot{1}", "", @"\leftroot")]
    [InlineData(@"\uproot{1}\uproot{2}3", "3", @"\uproot")]
    [InlineData(@"\uproot 3", "", @"\uproot")]
    [InlineData(@"\uproot23", "3", @"\uproot")]
    [InlineData(@"\uproot{ 3 }\leftroot{-12345678901234567890}n", "n", @"\uproot", @"\leftroot")]
    [InlineData(@"n\leftroot{1}^2", "n^2", @"\leftroot")]
    [InlineData(@"\sqrt[2]{x}\uproot{1}n", @"\sqrt[2]{x}n", @"\uproot")]
    [InlineData(@"\sin(a\uproot{1}+b)", @"\sin(a+b)", @"\uproot")]
    [InlineData(@"\frac\leftroot{1}12", @"\frac12", @"\leftroot")]
    public void DropsOnlyShiftsAndListsEachOnceInSourceOrder(string degree, string expected, params string[] commands)
    {
        var result = OmmlConverter.ConvertApproximately(Root(degree), LatexMacros.Empty);
        Assert.Equal(Strict(Root(expected)), result.Paragraph.ToString(SaveOptions.DisableFormatting));
        Assert.Equal(commands.Select(command => (command, command + "{…}", "", ApproximationKind.Replacement)),
            result.Approximations.Select(entry => (entry.Command, entry.Original, entry.Replacement, entry.Kind)));
    }

    [Theory] // R1f
    [InlineData(@"\uproot{a}3")]
    [InlineData(@"\uproot{1.5}3")]
    [InlineData(@"\uproot")]
    [InlineData(@"\uproot{}")]
    [InlineData(@"\uproot{+}")]
    [InlineData(@"\uproot{1 2}")]
    [InlineData(@"\uproot{２}")]
    [InlineData(@"\uproot-2")]
    [InlineData(@"\uproot{1")]
    public void RejectsInvalidShiftArgument(string degree) => RejectInBothModes(Root(degree), @"\uproot", 6);

    [Theory] // R1g
    [InlineData(@"\leftroot{2}", @"\leftroot", 0)]
    [InlineData(@"x\uproot{2}", @"\uproot", 1)]
    [InlineData(@"\sqrt{\uproot{2}x}", @"\uproot", 6)]
    [InlineData(@"\sqrt[3]{\leftroot{2}x}", @"\leftroot", 9)]
    [InlineData(@"\xrightarrow[\uproot{2}3]{x}", @"\uproot", 13)]
    public void RejectsShiftsOutsideDegrees(string source, string command, int position) =>
        RejectInBothModes(new LatexInput(source, MathMode.Inline), command, position);

    private static void RejectInBothModes(LatexInput input, string command, int position)
    {
        AssertUnsupported(Assert.Throws<LatexConversionException>(() => Strict(input)), command, position);
        AssertUnsupported(Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty)), command, position);
    }

    private static void AssertUnsupported(LatexConversionException error, string command, int position)
    {
        Assert.Equal(LatexErrorKind.UnsupportedCommand, error.Kind);
        Assert.Equal(command, error.Detail);
        Assert.Equal(position, error.Position);
    }

    [Fact] // V6
    public void CompletionOffersOnlyTheStrut()
    {
        var commands = LatexVocabulary.Build(LatexMacros.Empty).Commands;
        Assert.Contains(StrutName, commands);
        Assert.DoesNotContain("leftroot", commands);
        Assert.DoesNotContain("uproot", commands);
    }

    [Fact] // D1
    public void OnlyTheStrutRequiresRenewCommand()
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand" + Strut + "{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
        var macros = LatexMacros.Parse(@"\renewcommand" + Strut + "{x}");
        Assert.Equal(Strict(new LatexInput("x", MathMode.Inline)),
            OmmlConverter.Convert(new LatexInput(Strut, MathMode.Inline), macros).ToString(SaveOptions.DisableFormatting));
        LatexMacros.Parse(@"\newcommand\uproot{x}");
        LatexMacros.Parse(@"\newcommand\leftroot{x}");
    }
}
