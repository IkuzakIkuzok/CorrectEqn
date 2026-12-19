using CorrectEqn.Core.Latex;
using System;
using System.Diagnostics;
using System.Linq;
using System.Threading;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class NestingLimitTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";

    private static string Nested(string opening, string closing, int count, string content = "x")
        => string.Concat(Enumerable.Repeat(opening, count)) + content + string.Concat(Enumerable.Repeat(closing, count));

    private static XElement AssertConverts(string source, MathMode mode = MathMode.Display, LatexMacros? macros = null, string expectedText = "x")
    {
        var input = new LatexInput(source, mode);
        macros ??= LatexMacros.Empty;
        var strict = OmmlConverter.Convert(input, macros);
        var approximate = OmmlConverter.ConvertApproximately(input, macros);
        Assert.Contains(strict.Descendants(M + "t"), text => text.Value == expectedText);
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

    private static bool IsChainStructure(XElement element) => element.Name.Namespace == M && element.Name.LocalName is
        "rad" or "sSup" or "sSub" or "sSubSup" or "sPre" or "acc" or "bar" or "borderBox" or "limLow" or "limUpp";

    private static XElement[] BreakerOwners(XElement paragraph)
    {
        var expected = new XElement(M + "phant",
            new XElement(M + "phantPr",
                new XElement(M + "show", new XAttribute(M + "val", "0")),
                new XElement(M + "zeroWid", new XAttribute(M + "val", "1")),
                new XElement(M + "zeroAsc", new XAttribute(M + "val", "1")),
                new XElement(M + "zeroDesc", new XAttribute(M + "val", "1"))),
            new XElement(M + "e"));
        XElement Owner(XElement phantom)
        {
            Assert.True(XNode.DeepEquals(expected, phantom), phantom.ToString());
            var argument = phantom.Parent!;
            Assert.Equal(M + "e", argument.Name);
            Assert.Same(phantom, argument.FirstNode);
            var owner = argument.Parent!;
            Assert.True(IsChainStructure(owner));
            Assert.True(IsChainStructure(Assert.Single(phantom.ElementsAfterSelf())));
            return owner;
        }
        return [.. paragraph.Descendants(M + "phant").Select(Owner)];
    }

    [Theory] // Layout chains A2
    [InlineData(@"\sqrt{", "}", 7)]
    [InlineData(@"\sqrt{", "}", 8, "rad")]
    [InlineData(@"\sqrt{", "}", 9, "rad", "rad")]
    [InlineData(@"\sqrt[3]{", "}", 8, "rad")]
    [InlineData(@"\hat{", "}", 8, "acc")]
    [InlineData(@"\overline{", "}", 8, "bar")]
    [InlineData(@"\boxed{", "}", 8, "borderBox")]
    [InlineData(@"\underset{2}{", "}", 8, "limLow")]
    [InlineData(@"\overset{2}{", "}", 8, "limUpp")]
    [InlineData(@"\prescript{1}{2}{", "}", 8, "sPre")]
    [InlineData("{", "}_2", 8, "sSub")]
    [InlineData("{", "}_2^3", 8, "sSubSup")]
    [InlineData(@"\sqrt{", "^2}", 3)]
    [InlineData(@"\sqrt{", "^2}", 4, "rad")]
    [InlineData(@"\sqrt{", "^2}", 5, "rad", "sSup", "rad")]
    [InlineData(@"\underline{", "}_2", 5, "sSub", "bar", "sSub")]
    [InlineData(@"\sqrt{\textcolor{red}{", "}}", 8, "rad")]
    public void BreaksOutermostSteps(string opening, string closing, int count, params string[] expected)
    {
        foreach (var mode in new[] { MathMode.Display, MathMode.Inline })
        {
            var paragraph = AssertConverts(Nested(opening, closing, count), mode);
            var owners = BreakerOwners(paragraph);
            Assert.Equal(expected, owners.Select(owner => owner.Name.LocalName));
            Assert.Equal(paragraph.Descendants().Where(IsChainStructure).Take(expected.Length), owners);
        }
    }

    [Fact] // Layout chains A2
    public void StepsCountAcrossFractionsButFractionsAreNotSteps()
    {
        var fraction = @"\frac{" + Nested(@"\sqrt{", "}", 4) + "}{2}";
        var paragraph = AssertConverts(Nested(@"\sqrt{", "}", 5, fraction));
        Assert.Same(paragraph.Descendants(M + "rad").First(), Assert.Single(BreakerOwners(paragraph)));
        Assert.Empty(BreakerOwners(AssertConverts(Nested(@"\sqrt{", "}", 4, fraction))));
    }

    [Fact] // Layout chains A2
    public void OnlyTheSecondTermNeedsABreaker()
    {
        var sum = Nested(@"\sqrt{", "}", 4) + "+" + Nested(@"\sqrt{", "}", 8, "y");
        var paragraph = AssertConverts(@"\sqrt{" + sum + "}");
        var outer = paragraph.Descendants(M + "rad").First();
        var second = outer.Element(M + "e")!.Elements(M + "rad").Last();
        Assert.Equal("y", second.Value);
        Assert.Same(second, Assert.Single(BreakerOwners(paragraph)));
    }

    [Fact] // Layout chains A2
    public void ScriptUsesTheLongerOfItsBaseAndSuperscriptPaths()
    {
        const string Prefix = @"\sqrt{\sqrt{x}}^{";
        var shorter = AssertConverts(Prefix + Nested(@"\sqrt{", "}", 6, "y") + "}");
        Assert.Empty(BreakerOwners(shorter));
        var longer = AssertConverts(Prefix + Nested(@"\sqrt{", "}", 7, "y") + "}");
        Assert.Same(Assert.Single(longer.Descendants(M + "sSup")), Assert.Single(BreakerOwners(longer)));
    }

    [Theory] // Layout chains A4, A5
    [InlineData(@"\sqrt{", "}", 123, 116, 251)]
    [InlineData(@"\sqrt{", "}", 123, 116, 250, MathMode.Inline)]
    [InlineData(@"\sqrt ", "", 123, 116)]
    [InlineData(@"\sqrt{", "^2}", 61, 115)]
    [InlineData(@"\hat{", "}", 123, 116)]
    public void DeepChainsKeepSixSteps(string opening, string closing, int count, int breakers, int? depth = null, MathMode mode = MathMode.Display)
    {
        var paragraph = AssertConverts(Nested(opening, closing, count), mode);
        Assert.Equal(breakers, BreakerOwners(paragraph).Length);
        if (depth is not null)
            Assert.Equal(depth, paragraph.DescendantsAndSelf().Max(element => element.AncestorsAndSelf().Count()));

        var steps = paragraph.Descendants().Where(IsChainStructure).Where(element =>
        {
            var children = element.Element(M + "e")!.Elements().ToArray();
            return children.Length == 1 && IsChainStructure(children[0]);
        }).ToHashSet();
        Assert.Equal(6, paragraph.Descendants().Max(element => element.AncestorsAndSelf().Count(steps.Contains)));
    }

    [Theory] // Layout chains A5
    [InlineData(@"\sqrt{", "}", 19, 12)]
    [InlineData(@"\sqrt{", "}", 19, 12, MathMode.Inline)]
    [InlineData(@"\sqrt ", "", 19, 12)]
    [InlineData(@"\sqrt[3]{", "}", 19, 12)]
    [InlineData(@"\sqrt[", "]{x}", 19, 0)]
    [InlineData(@"\sqrt[", "]{x}", 123, 0)]
    [InlineData(@"\frac{\sqrt{", "}}{2}", 19, 0)]
    public void RadicalsCanExceedEighteenLevels(string opening, string closing, int count, int breakers, MathMode mode = MathMode.Display)
    {
        var paragraph = AssertConverts(Nested(opening, closing, count), mode);
        Assert.Equal(count, paragraph.Descendants(M + "rad").Count());
        Assert.Equal(breakers, BreakerOwners(paragraph).Length);
    }

    [Fact] // Layout chains A5
    public void RadicalsSeparatedByAdditionNeedNoBreakers()
    {
        var source = string.Concat(Enumerable.Range(1, 23).Select(i => i + @"+\sqrt{")) + "24" + new string('}', 23);
        var paragraph = AssertConverts(source, expectedText: "24");
        Assert.Equal(23, paragraph.Descendants(M + "rad").Count());
        Assert.Empty(BreakerOwners(paragraph));
    }

    [Theory] // A3, layout chains A6
    [InlineData("{", "}", 255, 255)]
    [InlineData(@"\frac{", "}{2}", 128, 767)]
    [InlineData(@"\sqrt ", "", 255, 1530)]
    [InlineData("x^{", "}", 255, 765)]
    [InlineData(@"\sin(", ")", 255, 1274)]
    [InlineData(@"\mathbf{", "}", 128, 1023)]
    [InlineData(@"\sqrt{", "}", 124, 738)]
    [InlineData(@"\sqrt{", "}", 124, 744, MathMode.Inline)]
    [InlineData(@"\sqrt ", "", 124, 738)]
    [InlineData(@"\sqrt[", "]{x}", 124, 738)]
    [InlineData(@"\sqrt{", "^2}", 62, 372)]
    [InlineData(@"\hat{", "}", 124, 615)]
    [InlineData("x^{", "}", 124, 369)]
    [InlineData("x^{", "}", 124, 369, MathMode.Inline)]
    [InlineData(@"\left(", @"\right)", 124, 738)]
    public void ReportsFirstItemBeyondLimit(string opening, string closing, int count, int position, MathMode mode = MathMode.Display)
        => AssertNestingLimit(Nested(opening, closing, count), position, mode);

    [Fact] // Layout chains A5
    public void RadicalInsideSuperscriptDoesNotMakeAStep()
    {
        var paragraph = AssertConverts(Nested(@"\sqrt{", "}", 18, @"x^{\sqrt{y}}"));
        Assert.Equal(19, paragraph.Descendants(M + "rad").Count());
        Assert.Equal(12, BreakerOwners(paragraph).Length);
    }

    [Fact] // Layout chains A6
    public void FirstOutputViolationInDocumentOrderWins()
    {
        var scripts = Nested("x^{", "}", 124);
        var radicals = Nested(@"\sqrt{", "}", 19);
        var fractions = Nested(@"\frac{", "}{2}", 123);
        AssertNestingLimit(scripts + "+" + fractions, 369);
        AssertNestingLimit(fractions + "+" + scripts, 738);
        AssertNestingLimit(radicals + "+" + fractions, 873);
    }

    [Fact] // Layout chains A6
    public void LaterParseErrorTakesPrecedenceOverOutputLimit()
    {
        var fractions = Nested(@"\frac{", "}{2}", 123);
        var input = new LatexInput(fractions + "}", MathMode.Display);
        var strict = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input));
        var approximate = Assert.Throws<LatexConversionException>(() => OmmlConverter.ConvertApproximately(input, LatexMacros.Empty));
        foreach (var error in new[] { strict, approximate })
        {
            Assert.Equal(LatexErrorKind.UnbalancedGroup, error.Kind);
            Assert.Equal(1231, error.Position);
            Assert.Null(error.Detail);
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

    // Task 20261217-function-bracket-cache, A2: each function looked ahead to the end of the input, so these took
    // 82 s and about 16 s.
    [Theory]
    [InlineData(@"\sin(", "", 10_000, -1)]
    [InlineData(@"\sin(", ")", 30_000, 1274)]
    [InlineData(@"\sum(", "", 30_000, 1274)]
    public void FunctionBracketLookaheadIsLinear(string opening, string closing, int count, int limitPosition)
    {
        var input = new LatexInput(Nested(opening, closing, count), MathMode.Display);
        var watch = Stopwatch.StartNew();
        if (limitPosition < 0) OmmlConverter.Convert(input);
        else Assert.Equal(limitPosition, Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(input)).Position);
        watch.Stop();
        Assert.True(watch.Elapsed < TimeSpan.FromSeconds(3), $"Conversion took {watch.Elapsed}.");
    }

    // A recorded bracket end is not reused where the probe would reach the limit inside the bracket: here the probes
    // of the deeper functions reach it in the inner braces first (with reuse, the error moved to 743).
    [Fact]
    public void RecordedBracketEndsKeepTheLimitOfDeeperProbes() => AssertNestingLimit(
        new string('{', 100) + Nested(@"\sin(", ")", 122, Nested("{", "}", 54)) + new string('}', 100), 764);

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
