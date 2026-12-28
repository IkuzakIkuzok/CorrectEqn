using CorrectEqn.Core.Latex;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Spacing;

public sealed class NaryOperandTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static string Text(XElement element) => string.Concat(element.Descendants(M + "t").Select(t => t.Value));
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));

    [Theory] // A1, A3, A4, A7; the former function regression row is covered here too.
    [InlineData(@"\int(-x)", "(−x)")]
    [InlineData(@"\int(-x)\,dx", "(−x)\u2009dx")]
    [InlineData(@"\sum_i (a_i+b_i)", "(ai+bi)")]
    [InlineData(@"\sum_i [a-b]", "[a−b]")]
    [InlineData(@"\sum_i |a_i-b|", "|ai−b|")]
    [InlineData(@"\sum_i \|x-y\|", "‖x−y‖")]
    [InlineData(@"\sum_i \bigl(a-b\bigr)", "(a−b)")]
    [InlineData(@"\sum_i (\displaystyle a-b)", "(a−b)", MathMode.Inline)]
    public void MatchedPairStaysInOperand(string source, string expected, MathMode mode = MathMode.Display)
    {
        var nary = Assert.Single(Assert.Single(Convert(source, mode).Descendants(M + "oMath")).Elements());
        Assert.Equal(M + "nary", nary.Name);
        Assert.Equal(expected, Text(nary.Element(M + "e")!));
    }

    [Theory] // A2
    [InlineData(MathMode.Display)]
    [InlineData(MathMode.Inline)]
    public void ClosingBracketScriptsStayInOperand(MathMode mode)
    {
        var nary = Assert.Single(Assert.Single(Convert(@"\sum_{i}(-1)^i a_i", mode).Descendants(M + "oMath")).Elements());
        Assert.Equal(M + "nary", nary.Name);
        var operand = nary.Element(M + "e")!;
        Assert.Equal("(−1)iai", Text(operand));
        Assert.Contains(operand.Elements(M + "r"), r => Text(r) == "−");
        var sup = Assert.Single(operand.Elements(M + "sSup"));
        Assert.Equal(")", Text(sup.Element(M + "e")!));
        Assert.Equal("i", Text(sup.Element(M + "sup")!));
        var sub = Assert.Single(operand.Elements(M + "sSub"));
        Assert.Equal("a", Text(sub.Element(M + "e")!));
        Assert.Equal("i", Text(sub.Element(M + "sub")!));
    }

    [Theory] // A5
    [InlineData(@"\int_0^1 (x-1)\,dx+C", "(x−1)\u2009dx", "+C")]
    [InlineData(@"\sum_i(a-b)=c", "(a−b)", "=c")]
    public void OperandEndsNormallyAfterPair(string source, string expected, string after)
    {
        var math = Assert.Single(Convert(source).Descendants(M + "oMath"));
        var nary = Assert.Single(math.Elements(M + "nary"));
        Assert.Same(nary, math.Elements().First());
        Assert.Equal(expected, Text(nary.Element(M + "e")!));
        Assert.Equal(after, string.Concat(nary.ElementsAfterSelf().Select(Text)));
    }

    [Fact] // A6
    public void NestedOperatorsKeepBothPairs()
    {
        var outer = Assert.Single(Assert.Single(Convert(@"\sum_i(\sum_j(-1)^j)").Descendants(M + "oMath")).Elements());
        Assert.Equal(M + "nary", outer.Name);
        var operand = outer.Element(M + "e")!;
        var inner = Assert.Single(operand.Elements(M + "nary"));
        Assert.Equal("(", Text(Assert.Single(inner.ElementsBeforeSelf())));
        Assert.Equal("(j(−1)j)", Text(operand));
        var innerOperand = inner.Element(M + "e")!;
        // A depth-zero closer still continues the inner operand under the existing rule.
        Assert.Equal("(−1)j)", Text(innerOperand));
        var sup = Assert.Single(innerOperand.Elements(M + "sSup"));
        Assert.Equal(")", Text(sup.Element(M + "e")!));
        Assert.Equal("j", Text(sup.Element(M + "sup")!));
    }

    [Fact] // A9
    public void TagBeforeCloserIsPreserved()
    {
        var math = Assert.Single(Convert(@"\begin{equation}\sum_i(a-b\tag{1})\end{equation}").Descendants(M + "oMath"));
        var row = Assert.Single(Assert.Single(math.Elements(M + "eqArr")).Elements(M + "e"));
        Assert.Equal("(a", Text(Assert.Single(row.Elements(M + "nary")).Element(M + "e")!));
        var number = row.Elements().Reverse().Take(3).Reverse().ToArray();
        Assert.Equal(["(", "1", ")"], number.Select(Text));
        Assert.Single(number[1].Elements(M + "rPr").Elements(M + "nor"));
    }

    [Fact] // A10
    public void LookaheadDoesNotDuplicateApproximations()
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(@"\sum_i(\textcolor{bad}{a}-b)", MathMode.Display), LatexMacros.Empty);
        Assert.Equal(@"\textcolor", Assert.Single(result.Approximations).Command);
        var nary = Assert.Single(Assert.Single(result.Paragraph.Descendants(M + "oMath")).Elements());
        Assert.Equal(M + "nary", nary.Name);
        Assert.Equal("(a−b)", Text(nary.Element(M + "e")!));
    }

    [Theory] // A8: XML captured from the unchanged Core build (source identical to 45537be).
    [InlineData(@"\sum_i (a-b", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><r><t xml:space=""preserve"">(</t></r><r><t xml:space=""preserve"">a</t></r></e></nary><r><t xml:space=""preserve"">−</t></r><r><t xml:space=""preserve"">b</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\sum_i |a-b", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><r><t xml:space=""preserve"">|</t></r><r><t xml:space=""preserve"">a</t></r></e></nary><r><t xml:space=""preserve"">−</t></r><r><t xml:space=""preserve"">b</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\sum_i |a-b\|", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><r><t xml:space=""preserve"">|</t></r><r><t xml:space=""preserve"">a</t></r></e></nary><r><t xml:space=""preserve"">−</t></r><r><t xml:space=""preserve"">b</t></r><r><t xml:space=""preserve"">‖</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\sum_i (a_i) b_i - c", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><r><t xml:space=""preserve"">(</t></r><sSub><e><r><t xml:space=""preserve"">a</t></r></e><sub><r><t xml:space=""preserve"">i</t></r></sub></sSub><r><t xml:space=""preserve"">)</t></r><sSub><e><r><t xml:space=""preserve"">b</t></r></e><sub><r><t xml:space=""preserve"">i</t></r></sub></sSub></e></nary><r><t xml:space=""preserve"">−</t></r><r><t xml:space=""preserve"">c</t></r></oMath></oMathPara></p>")]
    [InlineData(@"(\sum_i a_i)^2", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><r><t xml:space=""preserve"">(</t></r><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><sSub><e><r><t xml:space=""preserve"">a</t></r></e><sub><r><t xml:space=""preserve"">i</t></r></sub></sSub><sSup><e><r><t xml:space=""preserve"">)</t></r></e><sup><r><t xml:space=""preserve"">2</t></r></sup></sSup></e></nary></oMath></oMathPara></p>")]
    [InlineData(@"\begin{equation}\sum_i(a-b\tag{1})\end{equation}", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><eqArr><eqArrPr><maxDist p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></eqArrPr><e><nary><naryPr><chr p8:val=""∑"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p8:val=""undOvr"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p8:val=""0"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p8:val=""1"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><r><t xml:space=""preserve"">(</t></r><r><t xml:space=""preserve"">a</t></r></e></nary><r><t xml:space=""preserve"">−</t></r><r><t xml:space=""preserve"">b</t></r><r><t xml:space=""preserve"">)</t></r><r><t xml:space=""preserve"">#</t></r><r><t xml:space=""preserve"">(</t></r><r><rPr><nor /></rPr><t xml:space=""preserve"">1</t></r><r><t xml:space=""preserve"">)</t></r></e></eqArr></oMath></oMathPara></p>")]
    [InlineData(@"\sum_i \sin(-x_i)", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><func><fName><r><rPr><sty p10:val=""p"" xmlns:p10=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">(</t></r><r><t xml:space=""preserve"">−</t></r><sSub><e><r><t xml:space=""preserve"">x</t></r></e><sub><r><t xml:space=""preserve"">i</t></r></sub></sSub><r><t xml:space=""preserve"">)</t></r></e></func></e></nary></oMath></oMathPara></p>")]
    public void ExistingOutputIsUnchanged(string source, string expected)
    {
        var snapshot = XElement.Parse(expected);
        snapshot.DescendantsAndSelf().Attributes().Where(a => a.IsNamespaceDeclaration).Remove();
        Assert.True(XNode.DeepEquals(snapshot, Convert(source)));
    }
}
