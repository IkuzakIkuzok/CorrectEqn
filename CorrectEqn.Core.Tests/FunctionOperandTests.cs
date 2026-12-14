using System;
using System.IO;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class FunctionOperandTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static string Text(XElement element) => string.Concat(element.Descendants(M + "t").Select(t => t.Value));
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));

    [Theory] // A1, A4, A6–A11, A14–A22, A24–A26
    [InlineData(@"\sin(-x)", "(−x)", "")]
    [InlineData(@"\lim_{x\to0}f(x)=1", "f(x)", "=1", MathMode.Inline)]
    [InlineData(@"\sin 2x", "2x", "")]
    [InlineData(@"\sin xy", "xy", "")]
    [InlineData(@"\sin x!", "x!", "")]
    [InlineData(@"\sin x/y", "x/y", "")]
    [InlineData(@"\sin{x}y", "xy", "")]
    [InlineData(@"\sin x'", "x′", "")]
    [InlineData(@"\max(a,b)", "(a,\u2009b)", "")]
    [InlineData(@"\sin x+1", "x", "+1")]
    [InlineData(@"\sin x-1", "x", "−1")]
    [InlineData(@"\sin x=1", "x", "=1")]
    [InlineData(@"\sin x<1", "x", "<1")]
    [InlineData(@"\sin x\le 1", "x", "≤1")]
    [InlineData(@"\sin x:y", "x", ":y")]
    [InlineData(@"\sin x,y", "x", ",\u2009y")]
    [InlineData(@"\sin x;y", "x", ";\u2009y")]
    [InlineData(@"\sin x\colon y", "x", ":y")]
    [InlineData(@"\sin x\times y", "x", "×y")]
    [InlineData(@"\sin x\cdot y", "x", "⋅y")]
    [InlineData(@"\sin x*y", "x", "∗y")]
    [InlineData(@"\sin x\pm y", "x", "±y")]
    [InlineData(@"\sin x\setminus y", "x", "∖y")]
    [InlineData(@"\sin x\triangle y", "x△y", "")]
    [InlineData(@"\sin x\neg y", "x¬y", "")]
    [InlineData(@"\sin x\,dx", "x", "\u2009dx")]
    [InlineData(@"\sin x\quad y", "x", "\u2003y")]
    [InlineData(@"\sin x~y", "x", "\u00a0y")]
    [InlineData(@"\sin x\ y", "x", " y")]
    [InlineData(@"\sin x\!y", "xy", "")]
    [InlineData(@"\sin\color{red}x y", "xy", "")]
    [InlineData(@"\begin{equation}\sin x\label{a}y\end{equation}", "xy", "#(1)")]
    [InlineData(@"\sin x\scriptstyle y", "x", "y")]
    [InlineData(@"\sin x\overset{!}{=}y", "x", "=!y")]
    [InlineData(@"\sin x\xrightarrow{f}y", "x", "\u2003f\u2003y")]
    [InlineData(@"\sin x\mid y", "x", "∣y")]
    [InlineData(@"\sin x\bigm| y", "x", "|y")]
    [InlineData(@"\max[0,1)", "[0,\u20091)", "")]
    [InlineData(@"\sin\bigl(x-1\bigr)", "(x−1)", "")]
    [InlineData(@"\sin\langle x,y\rangle", "⟨x,\u2009y⟩", "")]
    [InlineData(@"\sin\{x\}", "{x}", "")]
    [InlineData(@"\log|x-1|", "|x−1|", "")]
    [InlineData(@"\log\Vert x-y\Vert", "‖x−y‖", "")]
    [InlineData(@"\log\lvert x\rvert", "|x|", "")]
    [InlineData(@"\log\bigl|x\bigr|", "|x|", "")]
    [InlineData(@"\log|x\|y\||", "|x‖y‖|", "")]
    [InlineData(@"\log\|x|y|\|", "‖x|y|‖", "")]
    [InlineData(@"\sin x|y|", "x", "|y|")]
    [InlineData(@"\sin(x)|y|", "(x)", "|y|")]
    [InlineData(@"\sin x\|y\|", "x", "‖y‖")]
    [InlineData(@"\sin(x", "(", "x")]
    [InlineData(@"\sin|x", "|", "x")]
    [InlineData(@"\log|x\|", "|", "x‖")]
    [InlineData(@"\log\lvert x\rVert", "|", "x‖")]
    [InlineData(@"\sin x\text{ for all }y", "x", " for all y")]
    [InlineData(@"\sin(x)\mbox{ if }y", "(x)", " if y")]
    [InlineData(@"\sin x(y", "x", "(y")]
    [InlineData(@"\sin,x", ",", "x")]
    [InlineData(@"\sin+x", "", "+x")]
    [InlineData(@"\sin\cdot x", "⋅", "x")]
    [InlineData(@"e^{\sin(-x)}", "(−x)", "")]
    [InlineData(@"\frac{\sin(-x)}{2}", "(−x)", "")]
    [InlineData(@"\begin{pmatrix}\sin(-x)&1\end{pmatrix}", "(−x)", "")]
    [InlineData(@"\operatorname{tr}(-A)", "(−A)", "")]
    [InlineData(@"\operatorname*{argmax}_x f(x)", "f(x)", "")]
    public void ArgumentAndFollowingText(string source, string argument, string after, MathMode mode = MathMode.Display)
    {
        var function = Assert.Single(Convert(source, mode).Descendants(M + "func"));
        Assert.Equal(argument, Text(function.Element(M + "e")!));
        Assert.Equal(after, string.Concat(function.ElementsAfterSelf().Select(Text)));
    }

    [Theory] // A2, A12, A23
    [InlineData(@"\exp(-x)+\Pr[X]", "(−x)", "[X]", "+")]
    [InlineData(@"\sin x\cos x", "x", "x", "")]
    [InlineData(@"\sin x\log y", "x", "y", "")]
    [InlineData(@"\sin x\operatorname{tr}A", "x", "A", "")]
    [InlineData(@"\sin(x)\sin(y)", "(x)", "(y)", "")]
    public void SeparateFunctions(string source, string first, string second, string between)
    {
        var functions = Convert(source).Descendants(M + "func").ToArray();
        Assert.Equal(2, functions.Length);
        Assert.Same(functions[0].Parent, functions[1].Parent);
        Assert.Equal(first, Text(functions[0].Element(M + "e")!));
        Assert.Equal(second, Text(functions[1].Element(M + "e")!));
        Assert.Equal(between, string.Concat(functions[0].ElementsAfterSelf().TakeWhile(e => e != functions[1]).Select(Text)));
    }

    [Theory] // A10, A12, A13
    [InlineData(@"\sin x\bmod y", "x", "r")]
    [InlineData(@"\sin x\pmod{n}", "x", "r")]
    [InlineData(@"\sin x\sum_i a_i", "x", "nary")]
    [InlineData(@"\sin x\int f", "x", "nary")]
    [InlineData(@"\sin x\frac12", "x", "f")]
    [InlineData(@"\sin x\binom{n}{k}", "x", "d")]
    [InlineData(@"\lim f\left(x\right)", "f", "d")]
    public void EndingConstructIsSibling(string source, string argument, string sibling)
    {
        var function = Assert.Single(Convert(source).Descendants(M + "func"));
        Assert.Equal(argument, Text(function.Element(M + "e")!));
        Assert.Equal(M + sibling, function.ElementsAfterSelf().First().Name);
    }

    [Fact] // A5
    public void ScriptedOrdinaryItemContinues()
    {
        var argument = Assert.Single(Convert(@"\det A^{-1}B").Descendants(M + "func")).Element(M + "e")!;
        var script = argument.Elements().First();
        Assert.Equal(M + "sSup", script.Name);
        Assert.Equal("A", Text(script.Element(M + "e")!));
        Assert.Equal("−1", Text(script.Element(M + "sup")!));
        Assert.Equal("B", Text(Assert.Single(script.ElementsAfterSelf())));
    }

    [Theory] // A23
    [InlineData(@"(\sin x)^2")]
    [InlineData(@"\left(\sin x\right)")]
    [InlineData(@"\sqrt{\sin x}y")]
    public void EnclosingListEndsArgument(string source) =>
        Assert.Equal("x", Text(Assert.Single(Convert(source).Descendants(M + "func")).Element(M + "e")!));

    [Theory] // A24
    [InlineData(@"\sin\left(x\right)y", "d", "x", "y")]
    [InlineData(@"\sin\frac{\pi}{2}x", "f", "π2", "x")]
    public void FirstEndingConstructStaysAlone(string source, string kind, string text, string after)
    {
        var function = Assert.Single(Convert(source).Descendants(M + "func"));
        var item = Assert.Single(function.Element(M + "e")!.Elements());
        Assert.Equal(M + kind, item.Name);
        Assert.Equal(text, Text(item));
        Assert.Equal(after, string.Concat(function.ElementsAfterSelf().Select(Text)));
    }

    [Fact] // A15
    public void ColorAppliesWhereWritten()
    {
        var argument = Assert.Single(Convert(@"\sin\color{red}x y").Descendants(M + "func")).Element(M + "e")!;
        Assert.All(argument.Descendants(M + "r"), r => Assert.Equal("FF0000", (string?)r.Element(W + "rPr")?.Element(W + "color")?.Attribute(W + "val")));
        var mixed = Assert.Single(Convert(@"\sin x\color{red}y").Descendants(M + "func")).Element(M + "e")!;
        Assert.Empty(mixed.Elements().First().Descendants(W + "color"));
        Assert.Equal("FF0000", (string?)Assert.Single(mixed.Elements().Last().Descendants(W + "color")).Attribute(W + "val"));
    }

    [Fact] // A26
    public void DeclaredOperatorUsesExpandedTokens()
    {
        var macros = LatexMacros.Parse(@"\DeclareMathOperator{\tr}{tr}");
        Assert.True(XNode.DeepEquals(Convert(@"\operatorname{tr}(-A)"), OmmlConverter.Convert(new LatexInput(@"\tr(-A)", MathMode.Display), macros)));
    }

    [Fact] // A27
    public void ApproximateConversionIsExact()
    {
        var result = OmmlConverter.ConvertApproximately(new LatexInput(@"\exp(-x)", MathMode.Display), LatexMacros.Empty);
        Assert.Empty(result.Approximations);
        Assert.True(XNode.DeepEquals(Convert(@"\exp(-x)"), result.Paragraph));
    }

    [Theory] // Lookahead stays within the source list, excluding arguments and scripts.
    [InlineData(@"\sin(x{)}", "(")]
    [InlineData(@"\sin(x\text{)}", "(")]
    [InlineData(@"\sin(x\sqrt)", "(")]
    [InlineData(@"\sin(x^{)}", "(")]
    [InlineData(@"\sin(^{)}x", "()")] // The closer is a script, not a matching item.
    [InlineData(@"\sin(x^\big)", "(")]
    [InlineData(@"\sin(x\left(y\right)", "(")]
    [InlineData(@"\sin(x\begin{matrix})\end{matrix}", "(")]
    [InlineData(@"\sin(x [y] )z", "(x[y])z")]
    [InlineData(@"\log|x(|y|)|z", "|x(|y|)|z")]
    [InlineData(@"\log|x\ab|y|", "|")]
    [InlineData(@"\sin x\displaystyle y", "xy")]
    [InlineData(@"\sin 12.3x", "12.3x")]
    public void SyntacticLookahead(string source, string expected) =>
        Assert.Equal(expected, Text(Convert(source).Descendants(M + "func").First().Element(M + "e")!));

    [Theory] // A29
    [InlineData("README.md", "Brackets, letters, and digits written right after a function name such as `\\sin` or `\\lim` are spaced as in LaTeX: `\\sin(-x)`, `\\lim_{x\\to0} f(x)`, and `\\sin 2x` show no extra gap. In Word they become the function's argument; this only sets the spacing and does not say what the function applies to. In `\\sin x, y`, Word still leaves a small gap before the comma.")]
    [InlineData("README.ja.md", "`\\sin` や `\\lim` などの関数名の直後に書いた括弧・文字・数字は、LaTeX と同じ間隔で表示されます。たとえば `\\sin(-x)`、`\\lim_{x\\to0} f(x)`、`\\sin 2x` に余分な隙間は入りません。Word ではこれらが関数の引数になりますが、間隔を合わせるためのもので、関数が何に作用するかを表すものではありません。`\\sin x, y` では、カンマの前に Word によって小さな隙間が入ります。")]
    public void ReadmeContainsVerbatimParagraph(string name, string paragraph)
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, name))) directory = directory.Parent;
        Assert.NotNull(directory);
        Assert.Contains(paragraph, File.ReadAllText(Path.Combine(directory!.FullName, name)));
    }

    [Theory] // A21, A28: XML captured from the pre-change Release build.
    [InlineData(@"\sin(x", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><func><fName><r><rPr><sty p8:val=""p"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">(</t></r></e></func><r><t xml:space=""preserve"">x</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\sin|x", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><func><fName><r><rPr><sty p8:val=""p"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">sin</t></r></fName><e><r><t xml:space=""preserve"">|</t></r></e></func><r><t xml:space=""preserve"">x</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\log|x\|", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><func><fName><r><rPr><sty p8:val=""p"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">log</t></r></fName><e><r><t xml:space=""preserve"">|</t></r></e></func><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">‖</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\log\lvert x\rVert", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><func><fName><r><rPr><sty p8:val=""p"" xmlns:p8=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></rPr><t xml:space=""preserve"">log</t></r></fName><e><r><t xml:space=""preserve"">|</t></r></e></func><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">‖</t></r></oMath></oMathPara></p>")]
    [InlineData(@"\sum_i a_i,b_i", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∑"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""undOvr"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""0"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub><r><t xml:space=""preserve"">i</t></r></sub><sup /><e><sSub><e><r><t xml:space=""preserve"">a</t></r></e><sub><r><t xml:space=""preserve"">i</t></r></sub></sSub><r><t xml:space=""preserve"">,</t></r><r><t xml:space=""preserve""> </t></r><sSub><e><r><t xml:space=""preserve"">b</t></r></e><sub><r><t xml:space=""preserve"">i</t></r></sub></sSub></e></nary></oMath></oMathPara></p>")]
    [InlineData(@"\int(-x)", @"<p xmlns=""http://schemas.openxmlformats.org/wordprocessingml/2006/main""><oMathPara xmlns=""http://schemas.openxmlformats.org/officeDocument/2006/math""><oMath><nary><naryPr><chr p6:val=""∫"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><limLoc p6:val=""subSup"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><subHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /><supHide p6:val=""1"" xmlns:p6=""http://schemas.openxmlformats.org/officeDocument/2006/math"" /></naryPr><sub /><sup /><e><r><t xml:space=""preserve"">(</t></r></e></nary><r><t xml:space=""preserve"">−</t></r><r><t xml:space=""preserve"">x</t></r><r><t xml:space=""preserve"">)</t></r></oMath></oMathPara></p>")]
    public void ExistingOutputIsUnchanged(string source, string expected)
    {
        var snapshot = XElement.Parse(expected);
        // Serialization adds namespace declarations that the in-memory tree does not carry.
        snapshot.DescendantsAndSelf().Attributes().Where(a => a.IsNamespaceDeclaration).Remove();
        Assert.True(XNode.DeepEquals(snapshot, Convert(source)));
    }
}
