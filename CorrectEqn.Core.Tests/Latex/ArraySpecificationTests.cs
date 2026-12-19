using CorrectEqn.Core.Latex;
using System;
using System.Diagnostics;
using System.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Latex;

public sealed class ArraySpecificationTests
{
    private static void Check(ArraySpecification? result, bool left, bool right, string dropped,
        params (int Count, string Alignment)[] groups)
    {
        Assert.NotNull(result);
        Assert.Equal(groups.SelectMany(group => Enumerable.Repeat(group.Alignment, group.Count)), result.Alignments);
        Assert.Equal(left, result.LeftPadding);
        Assert.Equal(right, result.RightPadding);
        Assert.Equal(dropped.ToCharArray(), result.DroppedMarkers);
        Assert.Equal(groups, result.ColumnGroups());
    }

    [Fact]
    public void MixedAlignments()
    {
        Check(ArraySpecification.Parse("lcr"), true, true, "", (1, "left"), (1, "center"), (1, "right"));
        Check(ArraySpecification.Parse("*{2}{c}*{2}{l}"), true, true, "", (2, "center"), (2, "left"));
        Check(ArraySpecification.Parse("lcrl"), true, true, "", (1, "left"), (1, "center"), (1, "right"), (1, "left"));
    }

    [Theory]
    [InlineData("@{}cc@{}", 2, false, false, "")]
    [InlineData("|@{}c", 1, false, true, "|")]
    [InlineData("c@{}|", 1, true, false, "|")]
    [InlineData("c||c", 2, true, true, "|")]
    [InlineData("*{2}{|c|}", 2, true, true, "|||")]
    [InlineData("*{3}{@{}}c", 1, false, true, "")]
    [InlineData("c@{}@{}c", 2, true, true, "@")]
    [InlineData("c|c@{}c", 3, true, true, "|@")]
    [InlineData("c@{}c|c", 3, true, true, "@|")]
    [InlineData(" c @{ } c ", 2, true, true, "@")]
    [InlineData("*{02}{c}", 2, true, true, "")]
    [InlineData("* {2}{c}", 2, true, true, "")]
    [InlineData("@ {}c", 1, false, true, "")]
    [InlineData("*{255}{c}", 255, true, true, "")]
    [InlineData("*{15}{*{17}{c}}", 255, true, true, "")]
    [InlineData("c*{99999999999999999999999}{|@{}}c", 2, true, true, "|@")]
    [InlineData("|*{2} \t{*{1}{|c}}", 2, true, true, "||")]
    public void CenteredColumns(string specification, int count, bool left, bool right, string dropped)
        => Check(ArraySpecification.Parse(specification), left, right, dropped, (count, "center"));

    [Theory]
    [InlineData("")]
    [InlineData("@{}")]
    [InlineData("|")]
    [InlineData("q")]
    [InlineData("*{0}{c}")]
    [InlineData("*{2}")]
    [InlineData("*{ 2}{c}")]
    [InlineData("*{x}{c}")]
    [InlineData("c@{x}c")]
    [InlineData("{c}")]
    [InlineData("c}")]
    [InlineData("*{2}{c")]
    [InlineData("@{")]
    [InlineData("p{2cm}")]
    [InlineData("*{256}{c}")]
    [InlineData("c*{255}{c}")]
    [InlineData("*{16}{*{16}{c}}")]
    [InlineData("*{99999999999999999999999}{c}")]
    [InlineData("*{}{c}")]
    [InlineData("*{２}{c}")]
    [InlineData("*{2}c")]
    [InlineData("c@{{}}")]
    [InlineData("c@{")]
    [InlineData("*{1}{c")]
    public void UnsupportedSpecifications(string specification)
        => Assert.Null(ArraySpecification.Parse(specification));

    [Fact]
    public void TooManyLiteralColumns()
        => Assert.Null(ArraySpecification.Parse(new string('c', 256)));

    [Fact]
    public void OversizedNestedRepetitionIsRejectedWithoutExpansion()
    {
        var timer = Stopwatch.StartNew();
        var result = ArraySpecification.Parse("*{1000000}{*{1000000}{*{1000000}{c}}}");
        timer.Stop();
        Assert.Null(result);
        Assert.True(timer.Elapsed < TimeSpan.FromSeconds(1), timer.Elapsed.ToString());
    }

    [Theory]
    [InlineData(1000, "*{1}{", "}", true, true)]
    [InlineData(4000, "*{1}{", "}", true, true)]
    [InlineData(1000, "*{1}{|@{}", "}", false, true)]
    [InlineData(4000, "*{1}{|@{}", "}", false, true)]
    [InlineData(1000, "*{1}{", "|@{}}", true, false)]
    [InlineData(4000, "*{1}{", "|@{}}", true, false)]
    public void DeepRepetitions(int depth, string prefix, string suffix, bool left, bool right)
    {
        var specification = string.Concat(Enumerable.Repeat(prefix, depth)) + "c" + string.Concat(Enumerable.Repeat(suffix, depth));
        var timer = Stopwatch.StartNew();
        var result = ArraySpecification.Parse(specification);
        timer.Stop();
        Check(result, left, right, left && right ? "" : new string('|', depth), (1, "center"));
        Assert.True(timer.Elapsed < TimeSpan.FromSeconds(2), timer.Elapsed.ToString());
    }
}
