using System;
using System.Diagnostics;
using System.Linq;
using System.Threading;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class NestingLimitTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";

    private static string Nested(string opening, string closing, int count, string content = "x")
        => string.Concat(Enumerable.Repeat(opening, count)) + content + string.Concat(Enumerable.Repeat(closing, count));

    private static XElement AssertConverts(string source)
    {
        var input = new LatexInput(source, MathMode.Display);
        var strict = OmmlConverter.Convert(input);
        var approximate = OmmlConverter.ConvertApproximately(input, LatexMacros.Empty);
        Assert.Contains(strict.Descendants(M + "t"), text => text.Value == "x");
        Assert.Empty(approximate.Approximations);
        Assert.True(XNode.DeepEquals(strict, approximate.Paragraph));
        return strict;
    }

    private static void AssertNestingLimit(string source, int position, LatexMacros? macros = null)
    {
        var input = new LatexInput(source, MathMode.Display);
        macros ??= LatexMacros.Empty;
        var strict = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input, macros));
        var approximate = Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, macros));
        foreach (var error in new[] { strict, approximate })
        {
            Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
            Assert.Equal(position, error.Position);
            Assert.Null(error.Detail);
        }
    }

    [Theory] // A2
    [InlineData("{", "}", 254)]
    [InlineData(@"\frac{", "}{2}", 127)]
    [InlineData(@"\sqrt ", "", 254)]
    [InlineData(@"\sin(", ")", 254)]
    [InlineData("x^{", "}", 254)]
    [InlineData(@"\sqrt{", "}", 127)]
    [InlineData(@"\left(", @"\right)", 254)]
    [InlineData(@"\begin{matrix}", @"\end{matrix}", 254)]
    [InlineData(@"\sum_{", "}", 127)]
    public void DeepestAcceptedInputsConvert(string opening, string closing, int count)
        => AssertConverts(Nested(opening, closing, count));

    [Theory] // A3
    [InlineData("{", "}", 255, 255)]
    [InlineData(@"\frac{", "}{2}", 128, 767)]
    [InlineData(@"\sqrt ", "", 255, 1530)]
    [InlineData("x^{", "}", 255, 765)]
    [InlineData(@"\sin(", ")", 255, 1274)]
    public void ReportsFirstItemBeyondLimit(string opening, string closing, int count, int position)
        => AssertNestingLimit(Nested(opening, closing, count), position);

    [Fact] // A3
    public void NestedMacroReportsOutermostCall()
    {
        var macros = LatexMacros.Parse(@"\newcommand{\f}[1]{\frac{#1}{2}}");
        AssertNestingLimit(Nested(@"\f{", "}", 128), 0, macros);
    }

    [Theory] // A4
    [InlineData("{", "}")]
    [InlineData(@"\frac{", "}{2}")]
    [InlineData(@"\sqrt ", "")]
    [InlineData(@"\left(", @"\right)")]
    [InlineData(@"\begin{matrix}", @"\end{matrix}")]
    public void ExcessiveNestingIsRejectedPromptly(string opening, string closing)
    {
        var input = new LatexInput(Nested(opening, closing, 100_000), MathMode.Display);
        foreach (var approximate in new[] { false, true })
        {
            var watch = Stopwatch.StartNew();
            var error = Assert.Throws<LatexConversionException>(() => approximate
                ? OmmlConverter.ConvertApproximately(input, LatexMacros.Empty).Paragraph
                : OmmlConverter.Convert(input));
            watch.Stop();
            Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
            Assert.True(watch.Elapsed < TimeSpan.FromSeconds(2), $"Conversion took {watch.Elapsed}.");
        }
    }

    [Fact] // A5
    public void MatrixWithinLimitRequiresSufficientThreadStack()
    {
        var input = new LatexInput(Nested(@"\begin{matrix}", @"\end{matrix}", 254), MathMode.Display);
        Exception? ConvertOnThread(int stackSize)
        {
            Exception? error = null;
            var thread = new Thread(() => error = Record.Exception(() => OmmlConverter.Convert(input)), stackSize);
            thread.Start();
            thread.Join();
            return error;
        }

        var error = Assert.IsType<LatexConversionException>(ConvertOnThread(256 * 1024));
        Assert.Equal(LatexErrorKind.NestingLimit, error.Kind);
        Assert.Null(error.Detail);
        Assert.Null(ConvertOnThread(4 * 1024 * 1024));
    }

    [Theory] // A6
    [InlineData(54, 259)]
    [InlineData(300, 260)]
    public void MatchedArgumentRespectsEnclosingDepth(int groups, int position)
    {
        var argument = Nested("{", "}", groups);
        AssertNestingLimit(Nested("{", "}", 200, @"\sin(" + argument + ")"), position);
    }

    [Theory] // A6a
    [InlineData(@"\sin(")]
    [InlineData(@"\sin^2(")]
    [InlineData(@"\operatorname{f}(")]
    [InlineData(@"\lim_{x}(")]
    [InlineData(@"\sin|")]
    [InlineData(@"\sin\|")]
    [InlineData(@"\log[")]
    public void ItemsAfterUnmatchedOpenerAreSiblingsOfFunction(string head)
    {
        AssertConverts(Nested("{", "}", 200, head + Nested("{", "}", 54)));
        AssertNestingLimit(Nested("{", "}", 200, head + Nested("{", "}", 55)), 200 + head.Length + 55);
    }

    [Fact] // A6b
    public void NestedFunctionsWithFractionsKeepEveryFunctionUpToLimit()
    {
        var result = AssertConverts(Nested(@"\sin(\frac{", "}{2})", 84));
        Assert.Equal(84, result.Descendants(M + "func").Count());
        AssertNestingLimit(Nested(@"\sin(\frac{", "}{2})", 85), 935);
    }
}
