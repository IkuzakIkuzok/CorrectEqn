using CorrectEqn.Core.Numbering;
using System;
using Xunit;

namespace CorrectEqn.Core.Tests.Numbering;

public sealed class EquationFieldCodesTests
{
    [Theory]
    [InlineData(@" REF CEq_eq_ca \h \* CHARFORMAT ", true)]
    [InlineData(@" REF CEq_eq_ca \h ", true)]
    [InlineData(@" PAGEREF CEq_eq_ca \h ", true)]
    [InlineData(@" HYPERLINK \l ""CEq_eq_ca"" ", true)]
    [InlineData("CEq_eq_ca", true)]
    [InlineData(" REF ceq_EQ_CA ", true)]
    [InlineData("REF\tCEq_eq_ca\u3000\\h", true)]
    [InlineData(@" REF CEq_eq_cab \h ", false)]
    [InlineData(" REF XCEq_eq_ca ", false)]
    [InlineData(" REF CEq_eq_ca, ", false)]
    [InlineData("", false)]
    public void MatchesWholeBookmarkTokens(string code, bool expected)
        => Assert.Equal(expected, EquationFieldCodes.MentionsBookmark(code, "CEq_eq_ca"));

    [Fact]
    public void MatchesTheRequestedBookmarkAmongMultipleTokens()
    {
        const string code = @" IF CEq_eq_ca = CEq_eq_cb ""yes"" ""no"" ";
        Assert.True(EquationFieldCodes.MentionsBookmark(code, "CEq_eq_cb"));
        Assert.False(EquationFieldCodes.MentionsBookmark(code, "CEq_eq_cc"));
    }

    [Fact]
    public void RejectsNullArguments()
    {
        Assert.Throws<ArgumentNullException>(() => EquationFieldCodes.MentionsBookmark(null!, "CEq_eq_ca"));
        Assert.Throws<ArgumentNullException>(() => EquationFieldCodes.MentionsBookmark("", null!));
    }
}
