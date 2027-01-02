using CorrectEqn.Core.Latex;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Environments;

public sealed class AmsmathAlignmentTests
{
    private static readonly XNamespace M = OpenXmlNamespaces.Math;

    private static XElement Convert(string source, MathMode mode) =>
        OmmlConverter.Convert(new LatexInput(source, mode));

    private static ApproximateConversion Approximate(string source, MathMode mode) =>
        OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);

    private static void EqualMath(XElement expected, XElement actual)
    {
        var math = Assert.Single(actual.Descendants(M + "oMath"));
        Assert.True(XNode.DeepEquals(Assert.Single(expected.Descendants(M + "oMath")), math), math.ToString());
    }

    private static void Error(Action action, LatexErrorKind kind, int position, string? detail = null)
    {
        var error = Assert.Throws<LatexConversionException>(action);
        Assert.Equal(kind, error.Kind);
        Assert.Equal(position, error.Position);
        Assert.Equal(detail, error.Detail);
    }

    private static void Replacement(Approximation entry, string original, string replacement, string? command = null)
    {
        Assert.Equal(ApproximationKind.Replacement, entry.Kind);
        Assert.Equal(command ?? original, entry.Command);
        Assert.Equal(original, entry.Original);
        Assert.Equal(replacement, entry.Replacement);
    }

    [Theory] // C1, C2
    [InlineData(@"\begin{alignat*}{2}a&=b\\c&=d\end{alignat*}", @"\begin{align*}a&=b\\c&=d\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{alignat}{1}a&=b\\c&=d\end{alignat}", @"\begin{align}a&=b\\c&=d\end{align}", MathMode.Display)]
    [InlineData(@"\begin{alignat}{2}a&=b&c&=d\notag\end{alignat}", @"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Display)]
    [InlineData(@"\begin{alignat*}{ 2 }a&=b&c&=d\end{alignat*}", @"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Display)]
    [InlineData(@"\begin{alignat*}{02}a&=b&c&=d\end{alignat*}", @"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Display)]
    [InlineData(@"\begin{alignat*}{2}a&=b\quad&c&=d\end{alignat*}", @"\begin{align*}a&=b&c&=d\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{alignedat}[b]{2}a&=b\\e&=f\end{alignedat}", @"\begin{aligned}[b]a&=b\\e&=f\end{aligned}", MathMode.Inline)]
    [InlineData(@"\begin{alignedat}[c]{1}a&=b\\e&=f\end{alignedat}", @"\begin{aligned}a&=b\\e&=f\end{aligned}", MathMode.Inline)]
    [InlineData(@"\begin{xalignat}{2}a&=b&c&=d\end{xalignat}", @"\begin{align}a&=b&c&=d\end{align}", MathMode.Display)]
    [InlineData(@"\begin{xalignat*}{2}a&=b&c&=d\end{xalignat*}", @"\begin{align*}a&=b&c&=d\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{alignat*}{999}a&=b\end{alignat*}", @"\begin{align*}a&=b\end{align*}", MathMode.Display)]
    [InlineData(@"\begin{alignat}{1}a\&b&=c\end{alignat}", @"\begin{align}a\&b&=c\end{align}", MathMode.Display)]
    [InlineData(@"\begin{alignat}{1}a&=\begin{alignedat}{2}x&=y&z&=w\end{alignedat}\end{alignat}",
        @"\begin{align}a&=\begin{alignedat}{2}x&=y&z&=w\end{alignedat}\end{align}", MathMode.Display)]
    public void ExactAlignments(string source, string expected, MathMode mode)
    {
        var math = Convert(expected, mode);
        EqualMath(math, Convert(source, mode));
        var result = Approximate(source, mode);
        Assert.Empty(result.Approximations);
        EqualMath(math, result.Paragraph);
    }

    [Fact] // C1
    public void AlignatOmitsTheGapThatXalignatAdds()
    {
        var array = Assert.Single(Convert(@"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Display).Descendants(M + "eqArr"));
        var row = Assert.Single(array.Elements());
        Assert.Equal(M + "e", row.Name);
        Assert.All(row.Elements(), run => Assert.Equal(M + "r", run.Name));
        Assert.Equal("a&=b&c&=d", string.Concat(row.Elements().Elements(M + "t").Select(t => t.Value)));
        var inline = Convert(@"\begin{alignedat}{2}a&=b&c&=d\end{alignedat}", MathMode.Inline);
        Assert.True(XNode.DeepEquals(array, Assert.Single(inline.Descendants(M + "eqArr"))));
        var spaced = Convert(@"\begin{xalignat*}{2}a&=b&c&=d\end{xalignat*}", MathMode.Display);
        Assert.Equal("a&=b\u2003&c&=d", Assert.Single(spaced.Descendants(M + "eqArr")).Value);
    }

    [Theory] // C2
    [InlineData(@"\begin{alignat*}{2}a&=b&c&=d&e&=f\end{alignat*}", MathMode.Display, LatexErrorKind.MisplacedToken, 28)]
    [InlineData(@"\begin{alignat*}{0}a\end{alignat*}", MathMode.Display, LatexErrorKind.UnsupportedEnvironment, 0, @"alignat*{0}")]
    [InlineData(@"\begin{alignat*}{x}a\end{alignat*}", MathMode.Display, LatexErrorKind.UnsupportedEnvironment, 0, @"alignat*{x}")]
    [InlineData(@"\begin{alignat*}{}a\end{alignat*}", MathMode.Display, LatexErrorKind.UnsupportedEnvironment, 0, @"alignat*{}")]
    [InlineData(@"\begin{alignat*}{1000}a\end{alignat*}", MathMode.Display, LatexErrorKind.UnsupportedEnvironment, 0, @"alignat*{1000}")]
    [InlineData(@"\begin{alignat*}2a&=b\end{alignat*}", MathMode.Display, LatexErrorKind.MissingArgument, 16, @"\begin")]
    [InlineData(@"\begin{alignat*}[t]{2}a&=b\end{alignat*}", MathMode.Display, LatexErrorKind.MissingArgument, 16, @"\begin")]
    [InlineData(@"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}", MathMode.Inline, LatexErrorKind.MisplacedToken, 0)]
    [InlineData(@"x\begin{alignat*}{2}a&=b\end{alignat*}", MathMode.Display, LatexErrorKind.DisplayEnvironmentNotAlone, 1)]
    [InlineData(@"\begin{alignat*}{2}a&=b\end{alignat*}x", MathMode.Display, LatexErrorKind.DisplayEnvironmentNotAlone, 37)]
    [InlineData(@"\begin{alignat*}{2}a&=b\end{alignat}", MathMode.Display, LatexErrorKind.UnbalancedGroup, 36)]
    [InlineData(@"\begin{alignedat}[x]{1}a&=b\end{alignedat}", MathMode.Inline, LatexErrorKind.UnsupportedEnvironment, 0, @"alignedat[x]")]
    [InlineData(@"\begin{alignedat}{1}a&=b&c&=d\end{alignedat}", MathMode.Inline, LatexErrorKind.MisplacedToken, 24)]
    [InlineData(@"\begin{xalignat*}{1}a&=b&c&=d\end{xalignat*}", MathMode.Display, LatexErrorKind.MisplacedToken, 24)]
    [InlineData(@"\begin{xalignat}{2}a&=b\end{xalignat}", MathMode.Inline, LatexErrorKind.MisplacedToken, 0)]
    [InlineData(@"\begin{alignat}{2}a&=b&c&=d&e\end{alignat}", MathMode.Display, LatexErrorKind.MisplacedToken, 27)]
    public void AlignmentErrorsInBothModes(string source, MathMode mode, LatexErrorKind kind, int position, string? detail = null)
    {
        Error(() => Convert(source, mode), kind, position, detail);
        Error(() => Approximate(source, mode), kind, position, detail);
    }

    [Theory] // C3
    [InlineData("alignat", "{2}", "align", "a&=b&c&=d")]
    [InlineData("alignat", "{2}", "align", @"a&=b&c&=d\notag\\e&=f")]
    [InlineData("alignat", "{3}", "align", @"a&=b&c&=d&e&=f\\g&=h&i&=j")]
    [InlineData("alignat*", "{2}", "align*", @"a&=b&c&=d\tag{1}")]
    [InlineData("alignat*", "{2}", "align*", @"a&=b\tag{1}\\c&=d&e&=f")]
    [InlineData("alignedat", "{2}", "aligned", @"a&=b&c&=d\tag{1}")]
    [InlineData("alignedat", "{2}", "aligned", @"a&=b\tag{1}\\c&=d&e&=f")]
    [InlineData("xxalignat", "{2}", "align*", "a&=b&c&=d")]
    [InlineData("xxalignat", "{2}", "align*", @"a&=b&c&=d\notag")]
    [InlineData("flalign", "", "align", "a&=b&c&=d")]
    [InlineData("flalign*", "", "align*", "a&=b&c&=d")]
    [InlineData("flalign", "", "align", @"a&=b\\c&=d\notag")]
    public void ApproximatedAlignments(string name, string count, string replacement, string rows)
    {
        var begin = @"\begin{" + name + "}";
        var source = begin + count + rows + @"\end{" + name + "}";
        Error(() => Convert(source, MathMode.Display), LatexErrorKind.UnsupportedEnvironment, 0, name);
        var result = Approximate(source, MathMode.Display);
        var target = @"\begin{" + replacement + "}";
        Replacement(Assert.Single(result.Approximations), begin + (count == "" ? "" : "{\u2026}"), target, begin);
        EqualMath(Convert(target + rows + @"\end{" + replacement + "}", MathMode.Display), result.Paragraph);
    }

    [Fact] // C3
    public void NumberedAlignmentIsListedBeforeItsContents()
    {
        const string source = @"\begin{alignat}{2}a&=\cfrac[l]{1}{x}&b&=c\end{alignat}";
        Error(() => Convert(source, MathMode.Display), LatexErrorKind.UnsupportedCommand, 27, @"\cfrac");
        var result = Approximate(source, MathMode.Display);
        EqualMath(Convert(@"\begin{align}a&=\cfrac{1}{x}&b&=c\end{align}", MathMode.Display), result.Paragraph);
        Assert.Collection(result.Approximations,
            entry => Replacement(entry, @"\begin{alignat}" + "{\u2026}", @"\begin{align}", @"\begin{alignat}"),
            entry => Replacement(entry, @"\cfrac" + "[\u2026]{a}{b}", @"\cfrac{a}{b}"));
    }

    [Theory] // C3
    [InlineData(@"\begin{alignat}{2}a&=b&c&=d\end{align}", "alignat", LatexErrorKind.UnbalancedGroup, 38)]
    [InlineData(@"\begin{alignat}{2}a&=b&c&=d\end{alignat}x", "alignat", LatexErrorKind.DisplayEnvironmentNotAlone, 40)]
    [InlineData(@"\begin{xxalignat}{2}a&=b&c&=d\tag{1}\end{xxalignat}", "xxalignat", LatexErrorKind.MisplacedToken, 29)]
    [InlineData(@"\begin{xxalignat}{1}a&=b&c&=d\end{xxalignat}", "xxalignat", LatexErrorKind.MisplacedToken, 24)]
    [InlineData(@"\begin{flalign*}a&=b\end{flalign*}", "flalign*", LatexErrorKind.MisplacedToken, 0, MathMode.Inline)]
    [InlineData(@"\begin{flalign*}a&=b\end{flalign*}x", "flalign*", LatexErrorKind.DisplayEnvironmentNotAlone, 34)]
    public void ApproximationRevealsOtherErrors(string source, string name, LatexErrorKind kind, int position, MathMode mode = MathMode.Display)
    {
        Error(() => Convert(source, mode), LatexErrorKind.UnsupportedEnvironment, 0, name);
        Error(() => Approximate(source, mode), kind, position);
    }

    [Theory] // C5
    [InlineData(@"\begin{matrix}a&b&c\\d&\hdotsfor{2}\end{matrix}", 23, "2", MathMode.Display,
        @"\begin{matrix}a&b&c\\d&\ldots&\ldots\end{matrix}")]
    [InlineData(@"\begin{pmatrix}a&b&c\\\hdotsfor{3}\\d&e&f\end{pmatrix}", 22, "3", MathMode.Display,
        @"\begin{pmatrix}a&b&c\\\ldots&\ldots&\ldots\\d&e&f\end{pmatrix}")]
    [InlineData(@"\begin{matrix}\hdotsfor{2}&c\end{matrix}", 14, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots&c\end{matrix}")]
    [InlineData(@"\begin{matrix}\hdotsfor[2]{2}&c\end{matrix}", 14, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots&c\end{matrix}")]
    [InlineData(@"\begin{matrix}\hdotsfor[1.5]{2}\end{matrix}", 14, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots\end{matrix}")]
    [InlineData(@"\begin{matrix}\hdotsfor 2\end{matrix}", 14, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots\end{matrix}")]
    [InlineData(@"\begin{matrix}\hdotsfor{ 2 }\end{matrix}", 14, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots\end{matrix}")]
    [InlineData(@"\begin{matrix} \hdotsfor{2} \end{matrix}", 15, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots\end{matrix}")]
    [InlineData(@"\begin{array}{ccc}a&\hdotsfor{2}\end{array}", 20, "2", MathMode.Inline,
        @"\begin{array}{ccc}a&\ldots&\ldots\end{array}")]
    [InlineData(@"\begin{smallmatrix}a&\hdotsfor{2}\end{smallmatrix}", 21, "2", MathMode.Inline,
        @"\begin{smallmatrix}a&\ldots&\ldots\end{smallmatrix}")]
    [InlineData(@"\begin{cases}a&\hdotsfor{1}\end{cases}", 15, "1", MathMode.Inline,
        @"\begin{cases}a&\ldots\end{cases}")]
    [InlineData(@"\color{red}\begin{matrix}a&\hdotsfor{1}\end{matrix}", 27, "1", MathMode.Inline,
        @"\color{red}\begin{matrix}a&\ldots\end{matrix}")]
    [InlineData(@"\textcolor{red}{\begin{matrix}a&\hdotsfor{2}\end{matrix}}", 32, "2", MathMode.Inline,
        @"\textcolor{red}{\begin{matrix}a&\ldots&\ldots\end{matrix}}")]
    [InlineData(@"\mathbf{\begin{matrix}a&\hdotsfor{1}\end{matrix}}", 24, "1", MathMode.Inline,
        @"\mathbf{\begin{matrix}a&\ldots\end{matrix}}")]
    [InlineData(@"\begin{matrix}\color{red}a&\hdotsfor{1}\end{matrix}", 27, "1", MathMode.Inline,
        @"\begin{matrix}\color{red}a&\ldots\end{matrix}")]
    [InlineData(@"x_{\begin{matrix}a&\hdotsfor{1}\end{matrix}}", 19, "1", MathMode.Inline,
        @"x_{\begin{matrix}a&\ldots\end{matrix}}")]
    [InlineData(@"\begin{matrix}a&b\\\hdotsfor{2}\end{matrix}", 19, "2", MathMode.Display,
        @"\begin{matrix}a&b\\\ldots&\ldots\end{matrix}")]
    [InlineData(@"\begin{vmatrix}a&b\\\hdotsfor{2}\\\end{vmatrix}", 20, "2", MathMode.Inline,
        @"\begin{vmatrix}a&b\\\ldots&\ldots\\\end{vmatrix}")]
    [InlineData(@"\begin{matrix}\hdotsfor{2}\\a\end{matrix}", 14, "2", MathMode.Inline,
        @"\begin{matrix}\ldots&\ldots\\a\end{matrix}")]
    public void DotsFillMatrixCells(string source, int position, string count, MathMode mode, string expected)
    {
        Error(() => Convert(source, mode), LatexErrorKind.UnsupportedCommand, position, @"\hdotsfor");
        var result = Approximate(source, mode);
        EqualMath(Approximate(expected, mode).Paragraph, result.Paragraph);
        DotsEntry(Assert.Single(result.Approximations), count);
    }

    [Theory] // C5
    [InlineData(@"\begin{matrix}\hdotsfor[x]{2}\end{matrix}", 14, 24)]
    [InlineData(@"\begin{matrix}\hdotsfor{0}\end{matrix}", 14, 24)]
    [InlineData(@"\begin{matrix}\hdotsfor{x}\end{matrix}", 14, 24)]
    [InlineData(@"\begin{matrix}\hdotsfor\end{matrix}", 14, 23)]
    [InlineData(@"\begin{matrix}\hdotsfor{2}x\end{matrix}", 14, 26)]
    [InlineData(@"\begin{matrix}x\hdotsfor{2}\end{matrix}", 15, 15)]
    [InlineData(@"\begin{array}{cc}a&\hdotsfor{2}\end{array}", 19, 19)]
    [InlineData(@"\begin{subarray}{c}\hdotsfor{1}\end{subarray}", 19, 19)]
    [InlineData(@"x_{\substack{\hdotsfor{1}}}", 13, 13)]
    [InlineData(@"\hdotsfor{2}", 0, 0)]
    [InlineData(@"\begin{aligned}a&\hdotsfor{2}\end{aligned}", 17, 17)]
    [InlineData(@"\begin{matrix}{\hdotsfor{2}}\end{matrix}", 15, 15)]
    [InlineData(@"\begin{matrix}a&\color{red}\hdotsfor{1}\end{matrix}", 27, 27)]
    [InlineData(@"\begin{matrix}\hdotsfor{1000}\end{matrix}", 14, 24)]
    public void InvalidDots(string source, int strict, int approximate)
    {
        Error(() => Convert(source, MathMode.Inline), LatexErrorKind.UnsupportedCommand, strict, @"\hdotsfor");
        Error(() => Approximate(source, MathMode.Inline), LatexErrorKind.MisplacedToken, approximate);
    }

    [Theory] // C5
    [InlineData(@"\begin{matrix}a&b\\\hdotsfor{2}\\c&\hdotsfor{1}\\\hdotsfor{3}\end{matrix}", 19, "2", "1", "3")]
    [InlineData(@"\begin{matrix}a&\hdotsfor{02}\\b&\hdotsfor{2}\end{matrix}", 16, "02", "2")]
    [InlineData(@"\begin{matrix}\hdotsfor{ 2 }\\\hdotsfor[2]{2}\end{matrix}", 14, "2")]
    public void DotsListedOncePerTrimmedArgument(string source, int position, params string[] counts)
    {
        Error(() => Convert(source, MathMode.Inline), LatexErrorKind.UnsupportedCommand, position, @"\hdotsfor");
        var entries = Approximate(source, MathMode.Inline).Approximations;
        Assert.Equal(counts.Length, entries.Count);
        for (var i = 0; i < counts.Length; i++)
            DotsEntry(entries[i], counts[i]);
    }

    private static void DotsEntry(Approximation entry, string count) =>
        Replacement(entry, @"\hdotsfor{" + count + "}", count switch
        {
            "1" => @"\ldots",
            "2" or "02" => @"\ldots & \ldots",
            "3" => @"\ldots & \ldots & \ldots",
            _ => throw new ArgumentOutOfRangeException(nameof(count)),
        });

    [Theory] // C6
    [InlineData(@"\begin{align}a&=b\displaybreak\\c&=d\end{align}", 17, @"\begin{align}a&=b\\c&=d\end{align}")]
    [InlineData(@"\begin{align}a&=b\displaybreak[2]\\c&=d\end{align}", 17, @"\begin{align}a&=b\\c&=d\end{align}")]
    [InlineData(@"\begin{align}a&=b\displaybreak[9]\\c&=d\end{align}", 17, @"\begin{align}a&=b\\c&=d\end{align}")]
    [InlineData(@"\begin{equation}a=b\displaybreak\end{equation}", 19, @"\begin{equation}a=b\end{equation}")]
    [InlineData(@"a\displaybreak b", 1, "ab", MathMode.Inline)]
    [InlineData(@"\begin{alignat*}{2}a&=b\\\displaybreak c&=d\end{alignat*}", 25, @"\begin{alignat*}{2}a&=b\\c&=d\end{alignat*}")]
    [InlineData(@"\begin{align}a&=b\tag{1}\raisetag{2pt}\\c&=d\end{align}", 24, @"\begin{align}a&=b\tag{1}\\c&=d\end{align}")]
    [InlineData(@"a\raisetag{1ex}b", 1, "ab", MathMode.Inline)]
    [InlineData(@"\begin{align}a&=b\displaybreak\\c&=d\raisetag{2pt}\end{align}", 17, @"\begin{align}a&=b\\c&=d\end{align}")]
    public void RemovesLayoutHints(string source, int position, string expected, MathMode mode = MathMode.Display)
    {
        var displayBreak = source.Contains(@"\displaybreak");
        var raiseTag = source.Contains(@"\raisetag");
        Error(() => Convert(source, mode), LatexErrorKind.UnsupportedCommand, position, displayBreak ? @"\displaybreak" : @"\raisetag");
        var result = Approximate(source, mode);
        EqualMath(Convert(expected, mode), result.Paragraph);
        Assert.Equal(displayBreak && raiseTag ? 2 : 1, result.Approximations.Count);
        if (displayBreak) Replacement(result.Approximations[0], @"\displaybreak", "");
        if (raiseTag) Replacement(result.Approximations.Last(), @"\raisetag" + "{\u2026}", "", @"\raisetag");
    }

    [Theory] // C6
    [InlineData("multline", @"\shoveleft", "b", "gather")]
    [InlineData("multline*", @"\shoveright", "b+c", "gather*")]
    public void ShoveKeepsTheGroupAndPrecedesMultline(string name, string command, string argument, string target)
    {
        var begin = @"\begin{" + name + "}";
        var source = begin + @"a\\" + command + "{" + argument + @"}\\c\end{" + name + "}";
        Error(() => Convert(source, MathMode.Display), LatexErrorKind.UnsupportedEnvironment, 0, name);
        var result = Approximate(source, MathMode.Display);
        EqualMath(Approximate(source.Replace(command, ""), MathMode.Display).Paragraph, result.Paragraph);
        Assert.Collection(result.Approximations,
            entry => Replacement(entry, command + "{x}", "x", command),
            entry => Replacement(entry, begin, @"\begin{" + target + "}"));
    }

    [Theory] // C6
    [InlineData(@"\shoveleft")]
    [InlineData(@"\shoveright")]
    public void ShoveAlsoWorksInline(string command)
    {
        var source = command + "{x}";
        Error(() => Convert(source, MathMode.Inline), LatexErrorKind.UnsupportedCommand, 0, command);
        var result = Approximate(source, MathMode.Inline);
        EqualMath(Convert("{x}", MathMode.Inline), result.Paragraph);
        Replacement(Assert.Single(result.Approximations), source, "x", command);
    }

    [Fact] // C6
    public void MacroApproximationsPrecedeParserAndStyleEntries()
    {
        const string option = @"\cfrac" + "[\u2026]{a}{b}";
        const string display = @"\begin{flalign}a&=b\displaybreak\\\cfrac[l]{1}{x}&=d\end{flalign}";
        Error(() => Convert(display, MathMode.Display), LatexErrorKind.UnsupportedEnvironment, 0, "flalign");
        Assert.Collection(Approximate(display, MathMode.Display).Approximations,
            entry => Replacement(entry, @"\displaybreak", ""),
            entry => Replacement(entry, @"\begin{flalign}", @"\begin{align}"),
            entry => Replacement(entry, option, @"\cfrac{a}{b}"));

        const string inline = @"\begin{matrix}\hdotsfor{2}\\\cfrac[r]{1}{x}&\vspace{1pt}\hdotsfor{1}\end{matrix}";
        Error(() => Convert(inline, MathMode.Inline), LatexErrorKind.UnsupportedCommand, 14, @"\hdotsfor");
        Assert.Collection(Approximate(inline, MathMode.Inline).Approximations,
            entry => Replacement(entry, @"\vspace" + "{\u2026}", "", @"\vspace"),
            entry => DotsEntry(entry, "2"),
            entry => Replacement(entry, option, @"\cfrac{a}{b}"),
            entry => Replacement(entry, @"\cfrac", @"\frac"),
            entry => DotsEntry(entry, "1"));
    }
}
