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

    private static XElement AssertConverts(string source, MathMode mode = MathMode.Display, LatexMacros? macros = null)
    {
        var input = new LatexInput(source, mode);
        macros ??= LatexMacros.Empty;
        var strict = OmmlConverter.Convert(input, macros);
        var approximate = OmmlConverter.ConvertApproximately(input, macros);
        Assert.Contains(strict.Descendants(M + "t"), text => text.Value == "x");
        Assert.Empty(approximate.Approximations);
        Assert.True(XNode.DeepEquals(strict, approximate.Paragraph));
        return strict;
    }

    private static void AssertNestingLimit(string source, int position, MathMode mode = MathMode.Display, LatexMacros? macros = null)
    {
        var input = new LatexInput(source, mode);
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
    [InlineData(@"\frac{", "}{2}", 123, MathMode.Inline)]
    [InlineData(@"\frac{\sqrt{", "}}{2}", 18)]
    [InlineData("x^{", "}", 123)]
    [InlineData(@"\left(", @"\right)", 123)]
    [InlineData(@"\mathbf{", "}", 127)]
    public void DeepestAcceptedInputsConvert(string opening, string closing, int count, MathMode mode = MathMode.Display)
        => AssertConverts(Nested(opening, closing, count), mode);

    [Fact] // A2
    public void AdjacentRadicalsDoNotAccumulate()
    {
        var paragraph = AssertConverts(string.Concat(Enumerable.Repeat(@"\sqrt{x}", 30)));
        Assert.Equal(30, paragraph.Descendants(M + "rad").Count());
    }

    [Theory] // A2, A3, A3a
    [InlineData(@"\frac{", "}{2}", 122, 251, 738)]
    [InlineData(@"\sum_{", "}", 123, 251, 738)]
    [InlineData(@"\sin(", ")", 122, 250, 610)]
    [InlineData(@"\begin{matrix}", @"\end{matrix}", 82, 251, 1148)]
    public void ParagraphDepthBoundary(string opening, string closing, int count, int depth, int position)
    {
        var paragraph = AssertConverts(Nested(opening, closing, count));
        Assert.Equal(depth, paragraph.DescendantsAndSelf().Max(element => element.AncestorsAndSelf().Count()));
        AssertNestingLimit(Nested(opening, closing, count + 1), position);
    }

    [Theory] // A2, A3, A3a
    [InlineData(MathMode.Display)]
    [InlineData(MathMode.Inline)]
    public void RadicalNestingBoundary(MathMode mode)
    {
        var paragraph = AssertConverts(Nested(@"\sqrt{", "}", 18), mode);
        Assert.Equal(18, paragraph.Descendants(M + "rad").Max(rad => rad.AncestorsAndSelf(M + "rad").Count()));
        AssertNestingLimit(Nested(@"\sqrt{", "}", 19), 108, mode);
    }

    [Theory] // A3
    [InlineData("{", "}", 255, 255)]
    [InlineData(@"\frac{", "}{2}", 128, 767)]
    [InlineData(@"\sqrt ", "", 255, 1530)]
    [InlineData("x^{", "}", 255, 765)]
    [InlineData(@"\sin(", ")", 255, 1274)]
    [InlineData(@"\mathbf{", "}", 128, 1023)]
    [InlineData(@"\sqrt ", "", 19, 108)]
    [InlineData(@"\sqrt[3]{", "}", 19, 162)]
    [InlineData(@"\sqrt[", "]{x}", 19, 108)]
    [InlineData(@"\frac{\sqrt{", "}}{2}", 19, 222)]
    [InlineData("x^{", "}", 124, 369)]
    [InlineData("x^{", "}", 124, 369, MathMode.Inline)]
    [InlineData(@"\left(", @"\right)", 124, 738)]
    public void ReportsFirstItemBeyondLimit(string opening, string closing, int count, int position, MathMode mode = MathMode.Display)
        => AssertNestingLimit(Nested(opening, closing, count), position, mode);

    [Fact] // A3
    public void RadicalInsideSuperscriptCountsTowardNesting()
        => AssertNestingLimit(Nested(@"\sqrt{", "}", 18, @"x^{\sqrt{y}}"), 111);

    [Fact] // R7
    public void FirstOutputViolationInDocumentOrderWins()
    {
        var radicals = Nested(@"\sqrt{", "}", 19);
        var fractions = Nested(@"\frac{", "}{2}", 123);
        AssertNestingLimit(radicals + "+" + fractions, 108);
        AssertNestingLimit(fractions + "+" + radicals, 738);
    }

    [Fact] // R7
    public void LaterParseErrorTakesPrecedenceOverOutputLimit()
    {
        var radicals = Nested(@"\sqrt{", "}", 19);
        var input = new LatexInput(radicals + "}", MathMode.Display);
        var strict = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input));
        var approximate = Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty));
        foreach (var error in new[] { strict, approximate })
        {
            Assert.Equal(LatexErrorKind.UnbalancedGroup, error.Kind);
            Assert.Equal(radicals.Length, error.Position);
        }
    }

    [Fact] // A2, A3
    public void NestedMacroReportsOutermostCall()
    {
        var macros = LatexMacros.Parse(@"\newcommand{\f}[1]{\frac{#1}{2}}");
        AssertConverts(Nested(@"\f{", "}", 122), macros: macros);
        AssertNestingLimit(Nested(@"\f{", "}", 123), 0, macros: macros);
        AssertNestingLimit(Nested(@"\f{", "}", 128), 0, macros: macros);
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
    public void GroupsWithinLimitRequireSufficientThreadStack()
    {
        var input = new LatexInput(Nested("{", "}", 254), MathMode.Display);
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
        var result = AssertConverts(Nested(@"\sin(\frac{", "}{2})", 61));
        Assert.Equal(61, result.Descendants(M + "func").Count());
        AssertNestingLimit(Nested(@"\sin(\frac{", "}{2})", 62), 671);
    }
}
