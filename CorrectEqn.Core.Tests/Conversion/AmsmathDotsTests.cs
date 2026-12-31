using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion;

public sealed class AmsmathDotsTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;
    private const string Low = "\u2026"; // HORIZONTAL ELLIPSIS
    private const string Centred = "\u22EF"; // MIDLINE HORIZONTAL ELLIPSIS

    private static XElement Convert(string source, MathMode mode = MathMode.Inline) =>
        OmmlConverter.Convert(new LatexInput(source, mode));

    private static string Dots(XElement paragraph) =>
        string.Concat(paragraph.Descendants(M + "t").SelectMany(t => t.Value).Where(c => c == Low[0] || c == Centred[0]));

    [Theory] // C1
    [InlineData(@"a_1+\dots+a_n", Centred)]
    [InlineData(@"a\dots=b", Centred)]
    [InlineData(@"a\dots-b", Centred)]
    [InlineData(@"a\dots*b", Centred)]
    [InlineData(@"a\dots<b", Centred)]
    [InlineData(@"a\dots>b", Centred)]
    [InlineData(@"a\dots:b", Centred)]
    [InlineData(@"a\dots\implies b", Centred)]
    [InlineData(@"\int\dots\int", Centred)]
    [InlineData(@"x_1,\dots,x_n", Low)]
    [InlineData(@"a\dots b", Low)]
    [InlineData(@"a\dots +b", Centred)]
    [InlineData("a\\dots%c\n+b", Centred)]
    [InlineData(@"a\dots{}+b", Low)]
    [InlineData(@"a\dots~+b", Low)]
    [InlineData(@"a\dots\ +b", Low)]
    [InlineData(@"a\dots\,+b", Low)]
    [InlineData(@"{a\dots}+b", Low)]
    [InlineData(@"a\dots", Low)]
    [InlineData(@"\dots+b", Centred)]
    [InlineData(@"a\dots\dots+b", Low + Centred)]
    [InlineData(@"a\dots\not=b", Centred)]
    [InlineData(@"a\dots\neq b", Low)]
    [InlineData(@"a\dots\ne b", Low)]
    [InlineData(@"a\dots\cong b", Low)]
    [InlineData(@"a\dots\notin b", Low)]
    [InlineData(@"a\dots\uparrow b", Low)]
    [InlineData(@"a\dots\mid b", Centred)]
    [InlineData(@"a\dots\le b", Centred)]
    [InlineData(@"a\dots\times b", Centred)]
    [InlineData(@"a\dots\sum b", Centred)]
    [InlineData(@"a\dots\iiiint b", Centred)]
    [InlineData(@"a\dots\boldsymbol{+}b", Centred)]
    [InlineData(@"a\dots\boldsymbol +b", Centred)]
    [InlineData(@"a\dots\boldsymbol{\sum}b", Centred)]
    [InlineData(@"a\dots\bm{+}b", Centred)]
    [InlineData(@"a\dots\boldsymbol{\boldsymbol{+}}b", Centred)]
    [InlineData(@"a\dots\boldsymbol{{+}}b", Low)]
    [InlineData(@"a\dots\boldsymbol{a}b", Low)]
    [InlineData(@"a\dots\mathbf{+}b", Low)]
    [InlineData(@"a\dots\left(b\right)", Low)]
    [InlineData(@"a\dots\big(b", Low)]
    [InlineData(@"a\dots\bigm|b", Low)]
    [InlineData(@"a\dots\xrightarrow{x}b", Low)]
    [InlineData(@"a\dots\xleftarrow{x}b", Low)]
    [InlineData(@"a\dots\overset{x}{=}b", Low)]
    [InlineData(@"a\dots\stackrel{x}{=}b", Low)]
    [InlineData(@"a\dots\lim b", Low)]
    [InlineData(@"a\dots\frac12", Low)]
    [InlineData(@"a\dots\color{red}+b", Low)]
    [InlineData(@"a\dots\text{a}", Low)]
    [InlineData(@"a\dots\ldots", Low + Low)]
    [InlineData(@"a\dots\cdots", Low + Centred)]
    [InlineData(@"a\dots(b", Low)]
    [InlineData(@"a\dots|b", Low)]
    [InlineData(@"a\dots;b", Low)]
    [InlineData(@"\dots^2+b", Low)]
    [InlineData(@"\hat\dots+b", Low)]
    [InlineData(@"\frac\dots2+b", Low)]
    [InlineData(@"\mathrm\dots+b", Low)]
    [InlineData(@"x^\dots+b", Low)]
    [InlineData(@"x^{\dots+}b", Centred)]
    [InlineData(@"\mathrm{a\dots+b}", Centred)]
    [InlineData(@"\boldsymbol{a\dots+b}", Centred)]
    [InlineData(@"\begin{aligned}a\dots&=b\\c\dots\\d\end{aligned}", Low + Low, MathMode.Display)]
    [InlineData(@"a\dots" + "\u2212b", Centred)] // MINUS SIGN
    [InlineData(@"a\dots≤b", Centred)]
    [InlineData(@"a\dots→b", Centred)]
    [InlineData(@"a\dots≠b", Centred)]
    [InlineData(@"a\dots↑b", Centred)]
    [InlineData(@"a\dots×b", Low)]
    [InlineData(@"a\dots±b", Low)]
    [InlineData(@"a\dots·b", Low)]
    [InlineData(@"a\dots\tag{$a\dots+b$}", Low + Centred, MathMode.Display)]
    [InlineData(@"a\ldots+b", Low)]
    [InlineData(@"a\hdots+b", Low)]
    [InlineData(@"a\mathellipsis+b", Low)]
    [InlineData(@"a\dotso+b", Low)]
    [InlineData(@"a\dotsc+b", Low)]
    [InlineData(@"a\cdots,b", Centred)]
    [InlineData(@"a\dotsb,b", Centred)]
    [InlineData(@"a\dotsm b", Centred)]
    [InlineData(@"a\dotsi b", Centred)]
    public void ConvertsDotsInMath(string source, string expected, MathMode mode = MathMode.Inline) =>
        Assert.Equal(expected, Dots(Convert(source, mode)));

    [Theory] // C1
    [InlineData(@"\operatorname{a\dots+b}x", "a" + Centred + "+b")]
    [InlineData(@"\operatorname{a\dots,b}x", "a" + Low + ",b")]
    [InlineData(@"\operatorname*{a\dots+b}x", "a" + Centred + "+b")]
    [InlineData(@"\operatornamewithlimits{a\dots+b}x", "a" + Centred + "+b")]
    public void ConvertsDotsInOperatorName(string source, string expected) =>
        Assert.Equal(expected, Assert.Single(Convert(source).Descendants(M + "fName").Descendants(M + "t")).Value);

    [Fact] // C1
    public void KeepsDotsLiteralInText() =>
        Assert.Equal(@"a\dots+b", Assert.Single(Convert(@"\text{a\dots+b}").Descendants(M + "t")).Value);

    [Theory] // C1
    [InlineData(@"a\dots\plus b", @"\newcommand{\plus}{+}", Centred)]
    [InlineData(@"a\dots\lee b", @"\newcommand{\lee}{\le}", Centred)]
    [InlineData(@"a\dots\cm b", @"\newcommand{\cm}{,}", Low)]
    public void LooksAheadAfterMacroExpansion(string source, string definition, string expected)
    {
        var paragraph = OmmlConverter.Convert(new LatexInput(source, MathMode.Inline), LatexMacros.Parse(definition));
        Assert.Equal(expected, Dots(paragraph));
    }

    [Theory] // C1
    [InlineData(@"a\dots\smallsetminus b", Centred)]
    [InlineData(@"a\dots\lhd b", Centred)]
    [InlineData(@"a\dots\idotsint b", Centred + Centred)]
    [InlineData(@"a\dots\hfill+b", Centred)]
    [InlineData(@"a\dots\vspace{1em}+b", Centred)]
    [InlineData(@"a\dots\smallint b", Centred)]
    [InlineData(@"a\dots\pmb{+}b", Centred)]
    public void LooksAheadAfterApproximation(string source, string expected)
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Inline), LatexMacros.Empty);
        Assert.Equal(expected, Dots(result.Paragraph));
    }

    [Fact] // C2
    public void EverySymbolCommandMatchesAmsmath()
    {
        // The 280 commands measured with pdfLaTeX, amsmath and amssymb (TeX Live 2024).
        var centred = new HashSet<string>((
            "Bumpeq Cap Cup Doteq Join Leftarrow Leftrightarrow Lleftarrow Longleftarrow Longleftrightarrow " +
            "Longrightarrow Lsh Rightarrow Rrightarrow Rsh Subset Supset Vdash Vvdash amalg approx approxeq ast " +
            "asymp backepsilon backsim backsimeq barwedge because between bigcap bigcirc bigcup bigodot bigoplus " +
            "bigotimes bigsqcup bigtriangledown bigtriangleup biguplus bigvee bigwedge blacktriangleleft " +
            "blacktriangleright boxdot boxminus boxplus boxtimes bullet bumpeq cap cdot centerdot circ circeq " +
            "circlearrowleft circlearrowright circledast circledcirc circleddash coprod cup curlyeqprec curlyeqsucc " +
            "curlyvee curlywedge curvearrowleft curvearrowright dagger dasharrow dashleftarrow dashrightarrow dashv " +
            "ddagger diamond div divideontimes doteq doteqdot dotplus doublebarwedge doublecap doublecup " +
            "downdownarrows downharpoonleft downharpoonright eqcirc eqsim eqslantgtr eqslantless equiv " +
            "fallingdotseq frown ge geq geqq geqslant gets gg ggg gggtr gnapprox gneq gneqq gnsim gtrapprox gtrdot " +
            "gtreqless gtreqqless gtrless gtrsim hookleftarrow hookrightarrow iff iiiint iiint iint impliedby " +
            "implies in int intercal land le leadsto leftarrow leftarrowtail leftharpoondown leftharpoonup " +
            "leftleftarrows leftrightarrow leftrightarrows leftrightharpoons leftrightsquigarrow leftthreetimes leq " +
            "leqq leqslant lessapprox lessdot lesseqgtr lesseqqgtr lessgtr lesssim ll lll llless lnapprox lneq " +
            "lneqq lnsim longleftarrow longleftrightarrow longmapsto longrightarrow looparrowleft looparrowright " +
            "lor ltimes mapsto mid mp multimap nLeftarrow nLeftrightarrow nRightarrow nVDash nVdash ncong nearrow " +
            "ngeq ngtr ni nleftarrow nleftrightarrow nleq nless nmid nparallel nprec nrightarrow nsim nsubseteq " +
            "nsucc nsupseteq ntriangleleft ntrianglelefteq ntriangleright ntrianglerighteq nvDash nvdash nwarrow " +
            "odot oint ominus oplus oslash otimes owns parallel perp pitchfork pm prec precapprox preccurlyeq " +
            "preceq precnapprox precneqq precnsim precsim prod propto restriction rightarrow rightarrowtail " +
            "rightharpoondown rightharpoonup rightleftarrows rightleftharpoons rightrightarrows rightsquigarrow " +
            "rightthreetimes risingdotseq rtimes searrow setminus sim simeq smile sqcap sqcup sqsubset sqsubseteq " +
            "sqsupset sqsupseteq star subset subseteq subseteqq subsetneq subsetneqq succ succapprox succcurlyeq " +
            "succeq succnapprox succneqq succnsim succsim sum supset supseteq supseteqq supsetneq supsetneqq " +
            "swarrow therefore times to triangleleft trianglelefteq triangleq triangleright trianglerighteq " +
            "twoheadleftarrow twoheadrightarrow upharpoonleft upharpoonright uplus upuparrows vDash vartriangle " +
            "vartriangleleft vartriangleright vdash vee veebar wedge wr").Split(' '), StringComparer.Ordinal);
        foreach (var command in LatexSymbols.Characters.Keys.Concat(LatexSymbols.MathComp.Keys).Concat(LatexSymbols.Nary.Keys))
        {
            var source = @"a\dots\" + command + " b";
            var expected = centred.Contains(command) ? Centred : Low;
            var dots = Dots(Convert(source));
            Assert.True(dots.StartsWith(expected, StringComparison.Ordinal), $"{source} expected {expected}, got {dots}");
        }
    }

    [Fact] // C3
    public void RootShiftsAreVisibleToLookaheadAndRecordedOnce()
    {
        static void Check(string source, string expected, params string[] commands)
        {
            var result = OmmlConverter.ConvertApproximately(new LatexInput(source, MathMode.Inline), LatexMacros.Empty);
            Assert.Equal(expected, Dots(result.Paragraph));
            Assert.Equal(commands, result.Approximations.Select(entry => entry.Command));
        }

        Check(@"\sqrt[\dots\leftroot{2}+]{x}", Low, @"\leftroot");
        Check(@"\sqrt[\dots\uproot{2}\leftroot{1}=]{x}", Low, @"\uproot", @"\leftroot");
        Check(@"\sqrt[\leftroot{2}\dots+]{x}", Centred, @"\leftroot");
    }

    [Theory] // C4
    [InlineData(@"a\dots\boldsymbol", LatexErrorKind.MissingArgument, 17, @"\boldsymbol")]
    [InlineData(@"a\dots\boldsymbol{", LatexErrorKind.UnbalancedGroup, 18)]
    [InlineData(@"a\dots\boldsymbol{+", LatexErrorKind.UnbalancedGroup, 19)]
    [InlineData(@"a\dots\bm", LatexErrorKind.MissingArgument, 9, @"\bm")]
    [InlineData(@"a\dots}", LatexErrorKind.UnbalancedGroup, 6)]
    public void LookaheadPreservesErrors(string source, LatexErrorKind kind, int position, string? detail = null)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }
}
