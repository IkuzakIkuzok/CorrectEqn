using CorrectEqn.Core.Latex;
using System;
using System.Diagnostics;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class ParserGrammarTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static string Text(XElement element) => string.Concat(element.Descendants(M + "t").Select(t => t.Value));

    [Theory] // A2: 26c82af; A4b: 739265d. Snapshots captured from separate historical builds.
    [InlineData(@"\begin{equation}\sin(x\tag{1})\end{equation}", MathMode.Display, false, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><eqArr><eqArrPr><maxDist p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></eqArrPr><e><func><fName><r><rPr><sty p10:val=""p"" xmlns:p10=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">(</t></r></e></func><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r><r><t xml:space=""preserve"">#</t></r><r><t xml:space=""preserve"">(</t></r><r><rPr><nor /></rPr><t xml:space=""preserve"">1</t></r><r><t xml:space=""preserve"">)</t></r></e></eqArr></oMath></oMathPara></p>")]
    [InlineData(@"\begin{align}\sin(x\notag)\\y\end{align}", MathMode.Display, false, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><eqArr><eqArrPr><maxDist p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></eqArrPr><e><func><fName><r><rPr><sty p10:val=""p"" xmlns:p10=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">(</t></r></e></func><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r></e><e><r><t xml:space=""preserve"">y</t></r><r><t xml:space=""preserve"">#</t></r><r><t xml:space=""preserve"">(</t></r><r><fldChar p7:fldCharType=""begin"" xmlns:p7=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" /></r><r><instrText xml:space=""preserve"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""> SEQ Equation \* ARABIC </instrText></r><r><fldChar p7:fldCharType=""separate"" xmlns:p7=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" /></r><r><t xml:space=""preserve"">1</t></r><r><fldChar p7:fldCharType=""end"" xmlns:p7=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" /></r><r><t xml:space=""preserve"">)</t></r></e></eqArr></oMath></oMathPara></p>")]
    [InlineData(@"\begin{align}\sin|x\nonumber|\\y\end{align}", MathMode.Display, false, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><eqArr><eqArrPr><maxDist p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></eqArrPr><e><func><fName><r><rPr><sty p10:val=""p"" xmlns:p10=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">|</t></r></e></func><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">|</t></r></e><e><r><t xml:space=""preserve"">y</t></r><r><t xml:space=""preserve"">#</t></r><r><t xml:space=""preserve"">(</t></r><r><fldChar p7:fldCharType=""begin"" xmlns:p7=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" /></r><r><instrText xml:space=""preserve"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""> SEQ Equation \* ARABIC </instrText></r><r><fldChar p7:fldCharType=""separate"" xmlns:p7=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" /></r><r><t xml:space=""preserve"">1</t></r><r><fldChar p7:fldCharType=""end"" xmlns:p7=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main"" /></r><r><t xml:space=""preserve"">)</t></r></e></eqArr></oMath></oMathPara></p>")]
    [InlineData(@"\cos(\sum x)y", MathMode.Inline, false, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMath xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><func><fName><r><rPr><sty p7:val=""p"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">cos</t></r></fName><e><r><t xml:space=""preserve"">(</t></r><nary><naryPr><chr p7:val=""∑"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p7:val=""undOvr"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p7:val=""1"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p7:val=""1"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub /><sup /><e><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r><r><t xml:space=""preserve"">y</t></r></e></nary></e></func></oMath></p>")]
    [InlineData(@"\cos(\sum x)y", MathMode.Inline, true, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMath xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><func><fName><r><rPr><sty p7:val=""p"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">cos</t></r></fName><e><r><t xml:space=""preserve"">(</t></r><nary><naryPr><chr p7:val=""∑"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p7:val=""undOvr"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p7:val=""1"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p7:val=""1"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub /><sup /><e><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r><r><t xml:space=""preserve"">y</t></r></e></nary></e></func></oMath></p>")]
    [InlineData(@"\sin(\displaystyle\cos(\sum x\displaystyle)y)", MathMode.Inline, true, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMath xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><func><fName><r><rPr><sty p7:val=""p"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">(</t></r><func><fName><r><rPr><sty p9:val=""p"" xmlns:p9=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">cos</t></r></fName><e><r><t xml:space=""preserve"">(</t></r><nary><naryPr><chr p9:val=""∑"" xmlns:p9=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p9:val=""undOvr"" xmlns:p9=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p9:val=""1"" xmlns:p9=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p9:val=""1"" xmlns:p9=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub /><sup /><e><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r><r><t xml:space=""preserve"">y</t></r><r><t xml:space=""preserve"">)</t></r></e></nary></e></func></e></func></oMath></p>")]
    [InlineData(@"\displaystyle\cos(\sum x\displaystyle)y", MathMode.Inline, true, @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMath xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><func><fName><r><rPr><sty p7:val=""p"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">cos</t></r></fName><e><r><t xml:space=""preserve"">(</t></r><nary><naryPr><chr p7:val=""∑"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p7:val=""undOvr"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p7:val=""1"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p7:val=""1"" xmlns:p7=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub /><sup /><e><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r><r><t xml:space=""preserve"">y</t></r></e></nary></e></func></oMath></p>")]
    public void HistoricalOutputIsPreserved(string source, MathMode mode, bool approximate, string expected)
    {
        var input = new LatexInput(source, mode);
        var actual = approximate ? OmmlConverter.ConvertApproximately(input, LatexMacros.Empty).Paragraph : OmmlConverter.Convert(input);
        var snapshot = XElement.Parse(expected);
        snapshot.DescendantsAndSelf().Attributes().Where(a => a.IsNamespaceDeclaration).Remove();
        Assert.True(XNode.DeepEquals(snapshot, actual));
    }

    [Theory] // A2
    [InlineData(@"\begin{equation}\sin(x\tag{1})\end{equation}", "(")]
    [InlineData(@"\begin{align}\sin(x\notag)\\y\end{align}", "(")]
    [InlineData(@"\begin{align}\sin|x\nonumber|\\y\end{align}", "|")]
    public void NumberingInsidePairLeavesOnlyOpener(string source, string opener)
    {
        var result = OmmlConverter.Convert(new LatexInput(source, MathMode.Display));
        Assert.Equal(opener, Text(Assert.Single(result.Descendants(M + "func")).Element(M + "e")!));
    }

    [Fact] // A3: error captured from 739265d.
    public void InlineTagKeepsOriginalError()
    {
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(@"\sin(x\tag{1})", MathMode.Inline)));
        Assert.Equal(LatexErrorKind.MisplacedToken, error.Kind);
        Assert.Equal(6, error.Position);
    }

    [Theory] // A4
    [InlineData(@"\sin(", ")", 120, true)]
    [InlineData(@"\sin(", ")", 400, false)]
    [InlineData(@"\sin(\frac{", "}{2})", 60, true)]
    public void LookaheadDoesNotGrowExponentially(string opening, string closing, int count, bool nested)
    {
        var source = nested ? string.Concat(Enumerable.Repeat(opening, count)) + "x" + string.Concat(Enumerable.Repeat(closing, count))
            : string.Concat(Enumerable.Repeat(opening + "x" + closing, count));
        var watch = Stopwatch.StartNew();
        var result = OmmlConverter.Convert(new LatexInput(source, MathMode.Display));
        watch.Stop();
        Assert.Equal(count, result.Descendants(M + "func").Count());
        Assert.True(watch.Elapsed < TimeSpan.FromSeconds(5), $"Conversion took {watch.Elapsed}.");
    }

    [Theory] // A5
    [InlineData(@"\sin(\textcolor{bad}{x})")]
    [InlineData(@"\sin(x\textcolor{bad}{y})")]
    public void ProbeDoesNotDuplicateApproximations(string source)
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Display), LatexMacros.Empty);
        Assert.Equal(@"\textcolor", Assert.Single(result.Approximations).Command);
    }

    [Theory] // A6
    [InlineData(@"\sin(\textcolor{bad}{x})", 5)]
    [InlineData(@"\sin(x\textcolor{bad}{y})", 6)]
    public void ProbeDoesNotChangeErrors(string source, int position)
    {
        var error = Assert.Throws<LatexConversionException>(() => OmmlConverter.Convert(new LatexInput(source, MathMode.Display)));
        Assert.Equal(LatexErrorKind.UnsupportedColor, error.Kind);
        Assert.Equal(position, error.Position);
    }

    [Fact] // A6b
    public void StyleSwitchWithinPairKeepsWholeArgument()
    {
        var result = OmmlConverter.Convert(new LatexInput(@"\frac{\sin(\displaystyle x)}{2}", MathMode.Display));
        Assert.Equal("(x)", Text(Assert.Single(result.Descendants(M + "func")).Element(M + "e")!));
    }
}
