using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class LatexFindTests
{
    private static LatexFindOptions Structure(bool display = false, string macros = "") =>
        new(LatexFindMode.Structure, false, display, LatexMacros.Parse(macros));

    private static LatexFindOptions Text(bool matchCase = true) => new(LatexFindMode.Text, matchCase, false, LatexMacros.Empty);

    private static void CheckMatches(string text, string find, LatexFindOptions options, params int[] spans)
    {
        var result = LatexFind.Find(text, find, options);
        Assert.Equal(LatexFindFailure.None, result.Failure);
        Assert.Null(result.Error);
        Assert.Equal(0, result.FailurePosition);
        Assert.Equal(spans, result.Matches.SelectMany(m => new[] { m.Start, m.Length }));
    }

    [Fact]
    public void TextSearchUsesOrdinalNonOverlappingOccurrences()
    {
        CheckMatches("aaaa", "aa", Text(), 0, 2, 2, 2);
        CheckMatches("Ab ab", "AB", Text(false), 0, 2, 3, 2);
        CheckMatches("Ab ab", "AB", Text());
        CheckMatches("a % x\nx", "x", Text(), 4, 1, 6, 1);
        CheckMatches("", "x", Text());
        var result = LatexFind.ReplaceAll(@"\exp x", "x", "y", Text());
        Assert.Equal(@"\eyp y", Apply(@"\exp x", result, 2));
    }

    [Theory]
    [InlineData(@"\exp x", "x", 5, 1)]
    [InlineData(@"\leq x", @"\le")]
    [InlineData("x_{i}+x_i", "x_i", 0, 5, 6, 3)]
    [InlineData(@"\frac{1}{2}", @"\frac12", 0, 11)]
    [InlineData(@"\sqrt[3]{x}", @"\sqrt[3]x", 0, 11)]
    [InlineData("{x}+x", "x", 1, 1, 4, 1)]
    [InlineData("{x}+x", "{x}", 0, 3)]
    [InlineData("a{+}b", "a+b")]
    [InlineData("{a+}b", "a+b")]
    [InlineData("12+1", "1", 3, 1)]
    [InlineData("x_12", "1", 2, 1)]
    [InlineData("x_{12}", "12", 3, 2)]
    [InlineData(@"\alpha x+\alpha  x", @"\alpha x", 0, 8, 9, 9)]
    [InlineData(@"\alpha{}x", @"\alpha x")]
    [InlineData("X+x", "x", 2, 1)]
    [InlineData(@"\sin a+b", "a+b", 5, 3)]
    [InlineData(@"\text{x}+x", "x", 9, 1)]
    [InlineData(@"\begin{pmatrix}p\end{pmatrix}", "p", 15, 1)]
    [InlineData(@"\text{a b}+\text{a  b}", @"\text{a b}", 0, 10)]
    [InlineData("x_%c\ni", "x_i")]
    [InlineData("x_i^2", "x_i", 0, 3)]
    [InlineData("x^2_i", "x_i")]
    [InlineData("{{x}}", "{x}", 1, 3)]
    [InlineData(@"\left( x \right)+x", "x", 7, 1, 17, 1)]
    [InlineData("$x_i$", "x_i", 1, 3)]
    [InlineData("x_i", "i", 2, 1)]
    [InlineData("x_{i}", "i", 3, 1)]
    [InlineData("x_{i}+{i}", "{i}", 6, 3)]
    [InlineData("x_{{i}}", "{i}", 3, 3)]
    [InlineData("x_i", "{i}")]
    [InlineData(@"\frac{1}{2}", "{1}")]
    [InlineData(@"\overbrace{x}^{n}", "^n")]
    [InlineData(@"\pab x", @"\pab{x}")]
    [InlineData(@"\mathclap{x}+x", "x", 10, 1, 13, 1)]
    [InlineData(@"\mathclap{x}+x", @"\mathclap{x}", 0, 12)]
    [InlineData(@"\sqrt[3]{x}", "3", 6, 1)]
    [InlineData("  $𝑥\t+\vx$ ", "𝑥+x", 3, 6)]
    [InlineData("a%b\nb", "ab")]
    [InlineData(@"x_{\alpha}", @"x_\alpha", 0, 10)]
    [InlineData("1.23", "2")]
    [InlineData("x''", "'", 1, 1, 2, 1)]
    [InlineData(@"\left(x\middle|y\right)", @"\left( x \middle| y \right)", 0, 23)]
    [InlineData(@"\ab(x+y)", "x+y", 4, 3)]
    [InlineData(@"\pab{x+y}", "x+y", 5, 3)]
    [InlineData(@"\sum_i a_i", "a_i", 7, 3)]
    [InlineData(@"\sin(x)+x", "x", 5, 1, 8, 1)]
    [InlineData(@"\color{red}x+x", "red")]
    [InlineData(@"\operatorname*{lim} x", "lim")]
    [InlineData(@"\overbrace{x}^{n}", "n", 15, 1)]
    [InlineData(@"\text{x}+x", @"\text{x}", 0, 8)]
    [InlineData("a%c\nb+a b", "ab", 6, 3)]
    [InlineData("aaaa", "aa", 0, 2, 2, 2)]
    [InlineData(@"\%+x", @"\%+x", 0, 4)]
    [InlineData(@"\begin{matrix}a&\hdotsfor{2}\end{matrix}", "a", 14, 1)]
    [InlineData(@"\cfrac[l]{1}{x}", "l")]
    [InlineData(@"a\displaybreak b", "b", 15, 1)]
    public void StructureSearch(string text, string find, params int[] spans) =>
        CheckMatches(text, find, Structure(), spans);

    [Theory] // C8
    [InlineData(@"x+\begin{alignedat}[t]{2}a&=b&c&=d\end{alignedat}", "d", 33, "e", @"x+\begin{alignedat}[t]{2}a&=b&c&=e\end{alignedat}")]
    [InlineData(@"\cfrac[l]{1}{x}", "x", 13, "y", @"\cfrac[l]{1}{y}")]
    public void AlignmentReplacements(string text, string find, int start, string replacement, string expected)
    {
        CheckMatches(text, find, Structure(), start, 1);
        Assert.Equal(expected, Apply(text, LatexFind.ReplaceAll(text, find, replacement, Structure()), 1));
    }

    [Fact] // C8
    public void DotsRequireAMatrixCellInThePattern()
    {
        var result = LatexFind.Find(@"\begin{matrix}a&\hdotsfor{2}\end{matrix}", @"\hdotsfor{2}", Structure());
        Assert.Equal(LatexFindFailure.FindUnreadable, result.Failure);
        Assert.Equal(0, result.FailurePosition);
        Assert.Empty(result.Matches);
    }

    [Theory] // C8
    [InlineData("c", "x")]
    [InlineData("c", "x&y")]
    [InlineData("=b", "x")]
    [InlineData("2", "x")]
    public void DisplayAlignmentRequiresWholeParagraphs(string find, string replacement)
    {
        const string text = @"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}";
        var result = LatexFind.Find(text, find, Structure());
        Assert.Equal(LatexFindFailure.TextUnreadable, result.Failure);
        Assert.Equal(0, result.FailurePosition);
        Assert.Equal(LatexErrorKind.DisplayRequiresWholeParagraph, result.Error?.Kind);
        Assert.Empty(result.Matches);
        var edit = LatexFind.ReplaceAll(text, find, replacement, Structure());
        Assert.Equal(LatexFindFailure.TextUnreadable, edit.Failure);
        Assert.Equal(0, edit.FailurePosition);
        Assert.Equal(LatexErrorKind.DisplayRequiresWholeParagraph, edit.Error?.Kind);
        AssertNoEdit(edit);
    }

    [Theory] // C10
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", "i<n", 16, 3)]
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", @"\substack{i<n\\j>0}", 6, 19)]
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", @"n\\j", 18, 4)]
    [InlineData(@"x_{\begin{subarray}{l}i\\j\end{subarray}}", "l")]
    [InlineData(@"x_{\begin{subarray}{l}i\\j\end{subarray}}", @"\begin{subarray}{l}i\\j\end{subarray}", 3, 37)]
    [InlineData(@"a\mspace{3mu}b", "3")]
    [InlineData(@"a\mspace{3mu}b", "mu")]
    [InlineData(@"a\mspace{3mu}b", @"\mspace{3mu}", 1, 12)]
    [InlineData(@"a\mspace{3mu}b", @"\,")]
    public void StackAndSpaceMatches(string text, string find, params int[] spans) =>
        CheckMatches(text, find, Structure(), spans);

    [Theory] // C10
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", "j", 21, "k", @"\sum_{\substack{i<n\\k>0}}a")]
    [InlineData(@"\sum_{\substack{i<n\\j>0}}a", "a", 26, @"\substack{a\\b}", @"\sum_{\substack{i<n\\j>0}}\substack{a\\b}")]
    [InlineData(@"\sum_{\substack{i\\j}}a", "i", 16, @"\frac ab", @"\sum_{\substack{\frac ab\\j}}a")]
    [InlineData(@"\sum_{\substack{i\\j}}a", "j", 19, @"k\over l", @"\sum_{\substack{i\\k\over l}}a")]
    [InlineData(@"\sum_{\substack{i\\j}}a", "j", 19, @"k\\l", @"\sum_{\substack{i\\k\\l}}a")]
    [InlineData(@"\sum_{\substack{i\\j}}a", "j", 19, "k&l")]
    [InlineData(@"x_{\begin{subarray}{l}i\\j\end{subarray}}", "j", 25, "k", @"x_{\begin{subarray}{l}i\\k\end{subarray}}")]
    [InlineData(@"a\mspace{3mu}b", "b", 13, "c", @"a\mspace{3mu}c")]
    [InlineData(@"a\,b", @"\,", 1, @"\mspace{4mu}", @"a\mspace{4mu}b")]
    [InlineData(@"a\,b", @"\,", 1, @"\mspace{2mu}", @"a\mspace{2mu}b")]
    [InlineData(@"a\mspace{3mu}b", "a", 0, @"\mspace{2mu}", @"\mspace{2mu}\mspace{3mu}b")]
    [InlineData(@"a\mspace{2mu}b", "b", 13, "c", @"a\mspace{2mu}c")]
    public void StackAndSpaceReplacements(string text, string find, int start, string replacement, string? expected = null)
    {
        var options = Structure();
        CheckMatches(text, find, options, start, find.Length);
        var result = LatexFind.ReplaceAll(text, find, replacement, options);
        if (expected is null) Assert.Equal(text, Apply(text, result, 0, 1));
        else Assert.Equal(expected, Apply(text, result, 1));
    }

    [Fact] // C10
    public void SubstackFindRequiresAnArgument()
    {
        var result = LatexFind.Find(@"\sum_{\substack{i<n\\j>0}}a", @"\substack", Structure());
        Assert.Equal(LatexFindFailure.FindUnreadable, result.Failure);
        Assert.Equal(9, result.FailurePosition);
        Assert.Empty(result.Matches);
    }

    [Theory] // C7
    [InlineData(@"a\over b", "b", 7, "c", @"a\over c")]
    [InlineData(@"a\over b", @"a\over b", 0)]
    [InlineData(@"a\over b", @"\over", 1)]
    [InlineData(@"{a\over b}+c", "b", 8, @"c\over d")]
    [InlineData(@"x\over y", "x", 0, "xy", @"xy\over y")]
    [InlineData(@"a\choose b", "b", 9, "c", @"a\choose c")]
    [InlineData(@"\genfrac{[}{]}{0pt}{}{a}{b}", "a", 22, "c", @"\genfrac{[}{]}{0pt}{}{c}{b}")]
    [InlineData(@"\genfrac[]{0pt}{}{a}{b}", "b", 21, "cd", @"\genfrac[]{0pt}{}{a}{cd}")]
    [InlineData(@"\root 3\of x", "x", 11, "yz", @"\root 3\of {yz}")]
    [InlineData(@"\root 3\of x", "x", 11, "y", @"\root 3\of y")]
    [InlineData(@"\root 3\of x", "3", 6, "n+1", @"\root n+1\of x")]
    [InlineData(@"\root3\of x", "3", 5, "n", @"\root n\of x")]
    [InlineData(@"\root {3}\of x", "3", 7, "n+1", @"\root {n+1}\of x")]
    [InlineData(@"\root 3\of x", @"\root 3\of x", 0)]
    [InlineData(@"\genfrac{}{}{}1{a}{b}", "b", 19, "cd", @"\genfrac{}{}{}1{a}{cd}")]
    [InlineData(@"\genfrac{}{}{}1{a}{b}", "a", 16)]
    [InlineData(@"\frac{a}{b}", "b", 9, @"c\over d", @"\frac{a}{c\over d}")]
    public void FractionAndRootStructure(string text, string find, int start, string? replacement = null, string? expected = null)
    {
        var options = Structure();
        CheckMatches(text, find, options, start, find.Length);
        if (replacement is null) return;
        var result = LatexFind.ReplaceAll(text, find, replacement, options);
        if (expected is null) Assert.Equal(text, Apply(text, result, 0, 1));
        else Assert.Equal(expected, Apply(text, result, 1));
    }

    [Theory] // Empty output A7
    [InlineData(@"\displaystyle", @"\displaystyle", 0, 13)]
    [InlineData("{}", "{}", 0, 2)]
    [InlineData(@"\label{e}", "e")]
    public void StructureSearchAcceptsEmptyEquations(string text, string find, params int[] spans)
    {
        var options = new LatexFindOptions(LatexFindMode.Structure, matchCase: true, coversWholeParagraphs: false, LatexMacros.Empty);
        CheckMatches(text, find, options, spans);
    }

    [Theory] // Empty output A8
    [InlineData(@"\displaystyle x", 14)]
    [InlineData("{x}", 1)]
    public void StructureReplacementCanLeaveAnEmptyEquation(string text, int start)
    {
        var options = new LatexFindOptions(LatexFindMode.Structure, matchCase: true, coversWholeParagraphs: false, LatexMacros.Empty);
        var result = LatexFind.ReplaceAll(text, "x", "", options);
        Assert.Equal(LatexFindFailure.None, result.Failure);
        Assert.Equal(1, result.Replaced);
        Assert.Equal(0, result.Skipped);
        Assert.Equal(start, result.Edit.Start);
        Assert.Equal(1, result.Edit.Length);
        Assert.Equal("", result.EditText);
    }

    [Theory]
    [InlineData(@"\label{x}x", "x", 9, 1)]
    [InlineData(@"\begin{aligned}a&b\end{aligned}", "a&b", 15, 3)]
    [InlineData(@"\begin{aligned}a&b\\c\end{aligned}", @"\\", 18, 2)]
    [InlineData(@"\begin{aligned}a&b\\c\end{aligned}", "&", 16, 1)]
    [InlineData(@"\begin{aligned}a\\ [1pt] b\end{aligned}", "a", 15, 1)]
    [InlineData(@"\begin{aligned}a\\ [1pt] b\end{aligned}", "1")]
    [InlineData(@"\begin{pmatrix}a&b\\c\end{pmatrix}", @"a&b\\c", 15, 6)]
    public void DisplaySearch(string text, string find, params int[] spans) =>
        CheckMatches(text, find, Structure(true), spans);

    [Fact]
    public void MacroCallsKeepTheirSpellingAndHaveSearchableArguments()
    {
        var options = Structure(macros: @"\newcommand{\vect}[1]{\mathbf{#1}}");
        CheckMatches(@"\vect x+\vect{x}+\mathbf{x}", @"\vect{x}", options, 0, 7, 8, 8);
        CheckMatches(@"\vect{ab}", "b", options, 7, 1);
        CheckMatches(@"\vect{x}", @"\mathbf{x}", options);
        Assert.Equal(@"\vect {ij}", Apply(@"\vect x", LatexFind.ReplaceAll(@"\vect x", "x", "ij", options), 1));
    }

    [Fact]
    public void MacroExpansionMustCoverWholeItems()
    {
        var options = Structure(macros: @"\newcommand{\openpair}{\left(}\newcommand{\closepair}{\right)}");
        const string text = @"\openpair x\closepair";
        CheckMatches(text, text, options);
        CheckMatches(text, @"\left(x\right)", options);
        CheckMatches(text, "x", options, 10, 1);
    }

    [Fact]
    public void UnreadableMacroArgumentsAreOpaque()
    {
        var options = Structure(macros: @"\newcommand{\ignorearg}[1]{q}");
        CheckMatches(@"\ignorearg{x^}+x", "x", options, 15, 1);
        CheckMatches(@"\ignorearg{x^}+x", @"\ignorearg{x^}", options, 0, 14);
    }

    [Fact]
    public void NestingErrorsAreReported()
    {
        var deep = new string('{', 300) + "x" + new string('}', 300);
        var result = LatexFind.Find(deep, "x", Structure());
        Assert.Equal(LatexFindFailure.TextUnreadable, result.Failure);
        Assert.Equal(LatexErrorKind.NestingLimit, result.Error?.Kind);
        var replacement = LatexFind.ReplaceAll("x", "x", deep, Structure());
        Assert.Equal(LatexFindFailure.ReplacementUnreadable, replacement.Failure);
        Assert.Equal(LatexErrorKind.NestingLimit, replacement.Error?.Kind);
    }

    [Theory]
    [InlineData("x^", 2, LatexErrorKind.MissingArgument, "^")]
    [InlineData(@"\alphax", 0, LatexErrorKind.UnsupportedCommand, @"\alphax")]
    [InlineData(@"\TeX x", 0, LatexErrorKind.UnsupportedCommand, @"\TeX")]
    [InlineData(@"$\TeX$", 1, LatexErrorKind.UnsupportedCommand, @"\TeX")]
    public void TextErrors(string text, int position, LatexErrorKind kind, string detail)
    {
        var result = LatexFind.Find(text, "x", Structure());
        Assert.Equal(LatexFindFailure.TextUnreadable, result.Failure);
        Assert.Equal(position, result.FailurePosition);
        Assert.Equal(kind, result.Error?.Kind);
        Assert.Equal(detail, result.Error?.Detail);
        Assert.Empty(result.Matches);
    }

    [Theory]
    [InlineData(@"\ref{a}", "a")]
    [InlineData(@" \TeX ", "x")]
    [InlineData(@"\LaTeX{}", "x")]
    public void NonEquations(string text, string find)
    {
        var result = LatexFind.Find(text, find, Structure());
        Assert.Equal(LatexFindFailure.NotAnEquation, result.Failure);
        Assert.Equal(0, result.FailurePosition);
        Assert.Null(result.Error);
        Assert.Empty(result.Matches);
    }

    [Theory]
    [InlineData(@"\left(", 6, LatexErrorKind.UnbalancedGroup)]
    [InlineData(@"\frac{a}", 8, LatexErrorKind.MissingArgument)]
    [InlineData("{a", 2, LatexErrorKind.UnbalancedGroup)]
    [InlineData(@"\end{aligned}\begin{aligned}", 0, LatexErrorKind.UnbalancedGroup)]
    [InlineData(" % c", 4, LatexErrorKind.Empty)]
    [InlineData(@"\middle|", 0, LatexErrorKind.UnbalancedGroup)]
    public void FindErrors(string find, int position, LatexErrorKind kind)
    {
        var result = LatexFind.Find("x", find, Structure());
        Assert.Equal(LatexFindFailure.FindUnreadable, result.Failure);
        Assert.Equal(position, result.FailurePosition);
        Assert.Equal(kind, result.Error?.Kind);
        Assert.Empty(result.Matches);
    }

    [Fact]
    public void ReplacementErrorsAndFailureOrder()
    {
        var options = Structure();
        var result = LatexFind.ReplaceAll("x", "x", @"\frac{a}", options);
        Assert.Equal(LatexFindFailure.ReplacementUnreadable, result.Failure);
        Assert.Equal(8, result.FailurePosition);
        Assert.Equal(LatexErrorKind.MissingArgument, result.Error?.Kind);
        AssertNoEdit(result);
        Assert.Equal(LatexFindFailure.TextUnreadable, LatexFind.ReplaceAll("x^", "{", "{", options).Failure);
        Assert.Equal(LatexFindFailure.FindUnreadable, LatexFind.ReplaceAll("x", "{", "{", options).Failure);
        Assert.Equal(LatexFindFailure.ReplacementUnreadable, LatexFind.ReplaceAll("x", "y", "{", options).Failure);
    }

    private static void AssertNoEdit(LatexReplaceResult result)
    {
        Assert.Equal(0, result.Replaced);
        Assert.Equal(0, result.Edit.Length);
        Assert.Equal("", result.EditText);
        Assert.Equal(-1, result.End);
    }

    private static string Apply(string text, LatexReplaceResult result, int replaced, int skipped = 0)
    {
        Assert.Equal(LatexFindFailure.None, result.Failure);
        Assert.Null(result.Error);
        Assert.Equal(replaced, result.Replaced);
        Assert.Equal(skipped, result.Skipped);
        if (replaced == 0) AssertNoEdit(result);
        else Assert.Equal(result.Edit.Start + result.EditText.Length, result.End);
        return text.Remove(result.Edit.Start, result.Edit.Length).Insert(result.Edit.Start, result.EditText);
    }

    [Theory]
    [InlineData("x_i", "i", "ij", "x_{ij}")]
    [InlineData(@"\frac12", "1", "10", @"\frac{10}2")]
    [InlineData("x_i", "i", "", "x_{}")]
    [InlineData(@"\frac12", "1", @"\alpha", @"\frac\alpha2")]
    [InlineData("x_i", "i", "{jk}", "x_{jk}")]
    [InlineData("x_i", "i", "{j}", "x_{j}")]
    [InlineData("x_i", "i", "{a}{b}", "x_{{a}{b}}")]
    [InlineData("x_{i}", "i", "j", "x_{j}")]
    [InlineData("x_{i}", "i", "jk", "x_{jk}")]
    [InlineData("x_{i}", "i", "", "x_{}")]
    [InlineData("x_{ij}", "i", "k", "x_{kj}")]
    [InlineData("x_{i}", "x_i", "y", "y")]
    [InlineData("x_{i}", "_i", "_j", "x_j")]
    [InlineData("ab", "a", @"\alpha", @"\alpha b")]
    [InlineData(@"\alpha\beta", @"\beta", "x", @"\alpha x")]
    [InlineData(@"\alpha+x", "+", "", @"\alpha x")]
    [InlineData(@"\alpha{}x", "{}", "", @"\alpha x")]
    [InlineData("x^2", "x", "a+b", "a+b^2")]
    [InlineData("x_ib", "i", @"\alpha", @"x_\alpha b")]
    [InlineData("x_i", "i", " j ", "x_ j ")]
    [InlineData("x_i", "i", "𝑗", "x_𝑗")]
    [InlineData(@"\sqrt[3]{x}", "3", "12", @"\sqrt[12]{x}")]
    [InlineData(@"\left(x\right)", "x", "y", @"\left(y\right)")]
    public void Corrections(string text, string find, string replacement, string expected)
    {
        Assert.Equal(expected, Apply(text, LatexFind.ReplaceAll(text, find, replacement, Structure()), 1));
    }

    [Fact]
    public void FortyRows()
    {
        var rows = Enumerable.Range(1, 40).Select(n =>
            @"x_{N}^2 + \frac{a_N}{b_N} &= \sqrt{c_N} + \sum_{k=1}^{n} k^2 \\".Replace("N", n.ToString()));
        var text = @"\begin{aligned}" + "\n" + string.Join("\n", rows) + "\n" + @"\end{aligned}";
        Assert.Equal(2713, text.Length);
        Assert.Equal(text.Replace('k', 'j'), Apply(text, LatexFind.ReplaceAll(text, "k", "j", Structure(true)), 80));
    }

    [Theory]
    [InlineData("x_1 y_2", "y", "", false)]
    [InlineData("x_1", "x", "a_1", false)]
    [InlineData(@"\begin{aligned}a\\ x[1pt] b\end{aligned}", "x", "", true)]
    [InlineData(@"\begin{aligned}a\\ x*b\end{aligned}", "x", "", true)]
    [InlineData("1+2", "+", "", false)]
    public void UnsafeReplacements(string text, string find, string replacement, bool display)
    {
        var options = Structure(display);
        var match = Assert.Single(LatexFind.Find(text, find, options).Matches);
        Assert.Equal(text, Apply(text, LatexFind.ReplaceOne(text, find, replacement, match, options), 0, 1));
        Assert.Equal(text, Apply(text, LatexFind.ReplaceAll(text, find, replacement, options), 0, 1));
    }

    [Fact]
    public void ReplaceAllChecksSafetyAgainstPreviousEdits()
    {
        const string text = "x_1 yy_2";
        var result = LatexFind.ReplaceAll(text, "y", "", Structure());
        Assert.Equal("x_1 y_2", Apply(text, result, 1, 1));
        Assert.Equal(4, result.End);
        Assert.Equal(new TextSpan(4, 1), result.Edit);
        Assert.Equal("", result.EditText);
    }

    [Fact]
    public void OneContiguousEdit()
    {
        const string text = "a+a+a";
        var result = LatexFind.ReplaceAll(text, "a", "b", Structure());
        Assert.Equal("b+b+b", Apply(text, result, 3));
        Assert.Equal(new TextSpan(0, 5), result.Edit);
        Assert.Equal("b+b+b", result.EditText);
        Assert.Equal(5, result.End);
        Assert.Equal("a+b+a", Apply(text, LatexFind.ReplaceOne(text, "a", "b", new TextSpan(2, 1), Structure()), 1));
    }

    [Fact]
    public void InvalidArguments()
    {
        var options = Structure();
        Assert.Throws<ArgumentException>(() => LatexFind.ReplaceOne("x", "x", "a", new TextSpan(0, 2), options));
        Assert.Throws<ArgumentException>(() => LatexFind.ReplaceOne("aaaa", "aa", "a", new TextSpan(1, 2), Text()));
        Assert.Throws<ArgumentNullException>(() => new LatexFindOptions(LatexFindMode.Text, false, false, null!));
        Assert.Throws<ArgumentNullException>(() => LatexFind.Find(null!, "x", options));
        Assert.Throws<ArgumentNullException>(() => LatexFind.Find("x", null!, options));
        Assert.Throws<ArgumentNullException>(() => LatexFind.Find("x", "x", null!));
        Assert.Throws<ArgumentNullException>(() => LatexFind.ReplaceAll("x", "x", null!, options));
        Assert.Throws<ArgumentNullException>(() => LatexFind.ReplaceOne("x", "x", null!, default, options));
        Assert.Throws<ArgumentException>(() => LatexFind.Find("x", "", options));
        Assert.Throws<ArgumentException>(() => LatexFind.ReplaceAll("x", "", "y", options));
    }
}
