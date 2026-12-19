using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Symbols;

public sealed class SidesetTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static XElement E(string name, params object?[] content) => new(M + name, content);
    private static XElement V(string name, string value) => E(name, new XAttribute(M + "val", value));
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static ApproximateConversion Approximate(string source, MathMode mode = MathMode.Display) => OmmlConverter.ConvertApproximately(new LatexInput(source, mode), LatexMacros.Empty);
    private static XElement Math(XElement xml) => xml.Descendants(M + "oMath").Single();
    private static object? Script(string? text, string name) => text is null ? null : Convert("y" + (name == "sub" ? "_" : "^") + "{" + text + "}").Descendants(M + name).Single().Elements();
    private static XElement Block(string op = "sum", string? ls = null, string? lu = null, string? rs = null, string? ru = null)
    {
        var character = Convert(@"\" + op).Descendants(M + "chr").Single().Attribute(M + "val")!.Value;
        var core = E("nary", E("naryPr", V("chr", character), V("limLoc", "subSup"), V("subHide", rs is null ? "1" : "0"), V("supHide", ru is null ? "1" : "0")),
            E("sub", Script(rs, "sub")), E("sup", Script(ru, "sup")),
            E("e", E("phant", E("phantPr", V("show", "0"), V("zeroWid", "1"), V("zeroAsc", "1"), V("zeroDesc", "1")), E("e"))));
        return ls is null && lu is null ? core : E("sPre", E("sub", Script(ls, "sub")), E("sup", Script(lu, "sup")), E("e", core));
    }
    private static XElement Limits(XElement block, string? lo, string? hi, bool beside = false)
    {
        if (beside)
            return E(lo is null ? "sSup" : hi is null ? "sSub" : "sSubSup", E("e", block),
                lo is null ? null : E("sub", Script(lo, "sub")), hi is null ? null : E("sup", Script(hi, "sup")));
        if (lo is not null) block = E("limLow", E("e", block), E("lim", Script(lo, "sub")));
        if (hi is not null) block = E("limUpp", E("e", block), E("lim", Script(hi, "sup")));
        return block;
    }
    private static void Equal(XElement expected, XElement actual) => Assert.True(XNode.DeepEquals(expected, actual), actual.ToString());
    private static void Sequence(string source, XElement block, string tail = "", MathMode mode = MathMode.Display)
    {
        var expected = E("oMath", block, tail == "" ? null : Math(Convert(tail, mode)).Elements());
        var approximate = Approximate(source, mode);
        Equal(expected, Math(approximate.Paragraph));
        if (mode == MathMode.Display)
        {
            Equal(expected, Math(Convert(source, mode)));
            Assert.Empty(approximate.Approximations);
        }
    }

    [Fact]
    public void DisplayStructures()
    {
        Sequence(@"\sideset{_1^2}{_3^4}\sum_{i=1}^{n} x", Limits(Block(ls: "1", lu: "2", rs: "3", ru: "4"), "i=1", "n"), "x");
        Sequence(@"\sideset{}{'}\sum_{n<k} a_n", Limits(Block(ru: "'"), "n<k", null), "a_n");
        Sequence(@"\sideset{^b}{}\prod x", Block("prod", lu: "b"), "x");
        Sequence(@"\sideset{_a}{}\sum", Block(ls: "a"));
        Sequence(@"\sideset{}{}\sum", Block());
        Sequence(@"\sideset{}{}\int_a^b f", Limits(Block("int"), "a", "b"), "f");
        Sequence(@"\sideset{}{'}\sum_i a + b = c", Limits(Block(ru: "'"), "i", null), "a + b = c");
        Sequence(@"\sideset{}{'}\sum\nolimits_i a", Limits(Block(ru: "'"), "i", null, true), "a");
    }

    [Theory]
    [InlineData("''", "''")]
    [InlineData("'^x", "'x")]
    [InlineData(" ' ^ x ", "'x")]
    public void Primes(string corner, string sup) => Sequence(@"\sideset{}{" + corner + @"}\sum", Block(ru: sup));

    [Fact]
    public void InlineStructures()
    {
        Sequence(@"\sideset{_a}{_b}\sum_{i=1}^{n} x", Limits(Block(ls: "a", rs: "b"), "i=1", "n", true), "x", MathMode.Inline);
        foreach (var suffix in new[] { @"\limits_i a", @"_i\limits a" })
            Sequence(@"\sideset{}{'}\sum" + suffix, Limits(Block(ru: "'"), "i", null), "a", MathMode.Inline);
    }

    [Fact]
    public void OuterStyleControlsLimits()
    {
        var block = Block(ru: "'");
        var fraction = Approximate(@"\frac{\sideset{}{'}\sum_i a}{2}").Paragraph;
        Equal(E("num", Limits(block, "i", null, true), Math(Convert("a")).Elements()), fraction.Descendants(M + "num").Single());
        var script = Approximate(@"x^{\sideset{}{'}\sum_i a}").Paragraph;
        Equal(E("sup", Limits(E("box", E("e", E("argPr", V("argSz", "1")), block)), "i", null, true), Math(Convert("a")).Elements()),
            script.Descendants(M + "sSup").Single().Element(M + "sup")!);
    }

    [Theory]
    [InlineData("sum")]
    [InlineData("prod")]
    [InlineData("coprod")]
    [InlineData("int")]
    [InlineData("iint")]
    [InlineData("iiint")]
    [InlineData("oint")]
    [InlineData("bigcup")]
    [InlineData("bigcap")]
    [InlineData("bigoplus")]
    [InlineData("bigotimes")]
    [InlineData("bigodot")]
    [InlineData("bigsqcup")]
    [InlineData("biguplus")]
    [InlineData("bigvee")]
    [InlineData("bigwedge")]
    [InlineData("iiiint")]
    public void AllOperators(string op) => Sequence(@"\sideset{_a}{_b}\" + op, Block(op, ls: "a", rs: "b"));

    [Fact]
    public void ColorAndOuterSwitch()
    {
        var math = Math(Convert(@"\textcolor{red}{\sideset{_a}{_b}\sum_i} x"));
        Assert.All(math.Elements().First().Descendants(M + "r"), run => Assert.Equal("FF0000", run.Element(W + "rPr")!.Element(W + "color")!.Attribute(W + "val")!.Value));
        Assert.Empty(math.Elements().Last().Descendants(W + "color"));
        var expected = Assert.Throws<LatexConversionException>(() => Convert(@"\displaystyle\sum_i a", MathMode.Inline));
        var actual = Assert.Throws<LatexConversionException>(() => Convert(@"\displaystyle\sideset{}{'}\sum_i a", MathMode.Inline));
        Assert.Equal((expected.Kind, expected.Position, expected.Detail), (actual.Kind, actual.Position, actual.Detail));
    }

    [Theory]
    [InlineData(@"x+\sideset{}{'}\sum_i a", MathMode.Inline, 2, ApproximationKind.OperatorSizeNotApplied)]
    [InlineData(@"\frac{\sideset{}{'}\sum_i a}{2}", MathMode.Display, 6, ApproximationKind.OperatorSizeNotApplied)]
    [InlineData(@"x^{\sideset{}{'}\sum_i a}", MathMode.Display, 3, ApproximationKind.OperatorSizeNotApplied)]
    [InlineData(@"x_{y_{\sideset{}{'}\sum_i a}}", MathMode.Display, 6, ApproximationKind.StyleSizePartly)]
    [InlineData(@"\sideset{}{'}\sum_i a", MathMode.Inline, 0, ApproximationKind.OperatorSizeNotApplied)]
    public void UnsupportedSize(string source, MathMode mode, int position, ApproximationKind kind)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal((LatexErrorKind.UnsupportedCommand, position, @"\sideset"), (error.Kind, error.Position, error.Detail));
        var result = Approximate(source, mode);
        var entry = Assert.Single(result.Approximations);
        Assert.Equal((@"\sideset", @"\sideset", "", kind), (entry.Command, entry.Original, entry.Replacement, entry.Kind));
        if (kind == ApproximationKind.StyleSizePartly)
            Assert.Equal("2", Assert.Single(result.Paragraph.Descendants(M + "argSz")).Attribute(M + "val")!.Value);
    }

    [Fact]
    public void InsideInlineDfracTheEarlierErrorWins()
    {
        // The parts of \dfrac are text style, so \sideset is not reproducible there; strict conversion reports the
        // earliest style error, which belongs to the enclosing \dfrac (existing precedence).
        const string source = @"\dfrac{\sideset{}{'}\sum_i a}{2}";
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, MathMode.Inline));
        Assert.Equal((LatexErrorKind.UnsupportedCommand, 0, @"\dfrac"), (error.Kind, error.Position, error.Detail));
        Assert.Contains(Approximate(source, MathMode.Inline).Approximations, entry =>
            (entry.Command, entry.Original, entry.Replacement, entry.Kind) == (@"\sideset", @"\sideset", "", ApproximationKind.OperatorSizeNotApplied));
    }

    [Fact]
    public void EntriesAreDeduplicatedByCommandAndKind()
    {
        var entries = Approximate(@"\sideset{}{}\sum + \sideset{}{}\prod", MathMode.Inline).Approximations;
        Assert.Single(entries);
        Assert.All(entries, entry => Assert.Equal((@"\sideset", @"\sideset", "", ApproximationKind.OperatorSizeNotApplied), (entry.Command, entry.Original, entry.Replacement, entry.Kind)));
    }

    [Theory]
    [InlineData(@"\sideset{}{'}\sum_i a")]
    [InlineData(@"\sqrt{\sideset{}{'}\sum_i a}")]
    [InlineData(@"\left(\sideset{}{'}\sum_i a\right)")]
    public void ExactDisplay(string source)
    {
        var result = Approximate(source);
        Equal(Convert(source), result.Paragraph);
        Assert.Empty(result.Approximations);
        Assert.Empty(result.Paragraph.Descendants(M + "box"));
    }

    public static TheoryData<string, LatexErrorKind, int, string?> Errors
    {
        get
        {
            var data = new TheoryData<string, LatexErrorKind, int, string?>();
            foreach (var source in new[] { @"\sideset", @"\sideset{}", @"\sideset{}{}" })
                data.Add(source, LatexErrorKind.MissingArgument, source.Length, @"\sideset");
            data.Add(@"\sideset_a{}\sum", LatexErrorKind.MissingArgument, 8, @"\sideset");
            data.Add(@"\sideset{} x\sum", LatexErrorKind.MissingArgument, 11, @"\sideset");
            foreach (var (source, position) in new[] {
                (@"\sideset{a}{}\sum", 9), (@"\sideset{}{\color{red}'}\sum", 11), (@"\sideset{}{{_a}}\sum", 11),
                (@"\sideset{}{}x", 12), (@"\sideset{}{}{\sum}", 12), (@"\sideset{}{}\lim", 12), (@"\sideset{}{}\sin", 12) })
                data.Add(source, LatexErrorKind.MisplacedToken, position, null);
            foreach (var (source, position) in new[] {
                (@"\sideset{_a_b}{}\sum", 11), (@"\sideset{}{^2'}\sum", 13), (@"\sideset{}{^a^b}\sum", 13), (@"\sideset{}{}\sum_i_j", 18) })
                data.Add(source, LatexErrorKind.DoubleScript, position, null);
            return data;
        }
    }

    [Theory]
    [MemberData(nameof(Errors))]
    public void InvalidSyntaxInBothModes(string source, LatexErrorKind kind, int position, string? detail)
    {
        foreach (var mode in new[] { MathMode.Display, MathMode.Inline })
        {
            var strict = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
            var approximate = Assert.Throws<LatexConversionException>(() => Approximate(source, mode));
            Assert.Equal((kind, position, detail), (strict.Kind, strict.Position, strict.Detail));
            Assert.Equal((kind, position, detail), (approximate.Kind, approximate.Position, approximate.Detail));
        }
    }
}
