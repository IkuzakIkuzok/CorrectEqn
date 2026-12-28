using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Styles;

public sealed class ColorConversionTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private const string Structures = "acc bar borderBox box d eqArr f func groupChr limLow limUpp m nary phant rad sPre sSub sSubSup sSup";

    private static XElement Convert(string body) => OmmlConverter.Convert(new LatexInput(body, MathMode.Display));
    private static ApproximateConversion Approximate(string body) =>
        OmmlConverter.ConvertApproximately(new LatexInput(body, MathMode.Display), LatexMacros.Empty);
    private static string? Color(XElement run) => (string?)run.Element(W + "rPr")?.Element(W + "color")?.Attribute(W + "val");
    private static IEnumerable<XElement> Runs(XElement xml) => xml.Descendants(M + "r");
    private static string Text(XElement run) => (string?)run.Element(M + "t") ?? "";
    private static string ColoredText(XElement xml) => string.Concat(Runs(xml).Where(run => Color(run) is not null).Select(Text));

    [Theory]
    [InlineData("red", "FF0000")]
    [InlineData("green", "00FF00")]
    [InlineData("blue", "0000FF")]
    [InlineData("brown", "BF8040")]
    [InlineData("lime", "BFFF00")]
    [InlineData("orange", "FF8000")]
    [InlineData("pink", "FFBFBF")]
    [InlineData("purple", "BF0040")]
    [InlineData("teal", "008080")]
    [InlineData("violet", "800080")]
    [InlineData("cyan", "00FFFF")]
    [InlineData("magenta", "FF00FF")]
    [InlineData("yellow", "FFFF00")]
    [InlineData("olive", "808000")]
    [InlineData("black", "000000")]
    [InlineData("darkgray", "404040")]
    [InlineData("gray", "808080")]
    [InlineData("lightgray", "BFBFBF")]
    [InlineData("white", "FFFFFF")]
    public void BaseNames(string name, string expected)
    {
        var run = Assert.Single(Runs(Convert(@"\textcolor{" + name + "}{x}")));
        Assert.Equal("x", Text(run));
        Assert.Equal(expected, Color(run));
    }

    [Theory]
    [InlineData("[rgb]{1,0.5,0}", "FF8000")]
    [InlineData("[rgb]{ .25 , .75 , 1 }", "40BFFF")]
    [InlineData("[RGB]{128,0,255}", "8000FF")]
    [InlineData("[HTML]{00b050}", "00B050")]
    [InlineData("[gray]{0.5}", "808080")]
    public void Models(string spec, string expected)
    {
        Assert.Equal(expected, Color(Assert.Single(Runs(Convert(@"\color" + spec + "x")))));
        Assert.Equal(expected, Color(Assert.Single(Runs(Convert(@"\textcolor" + spec + "{x}")))));
    }

    [Theory]
    [InlineData(@"a\color{red}b+c", "b+c")]
    [InlineData(@"a{\color{red}b}c", "b")]
    [InlineData(@"\frac{\color{red}a}{b}", "a")]
    [InlineData(@"\sqrt{\color{red}x}y", "x")]
    [InlineData(@"\begin{pmatrix}\color{red}a&b\\c&d\end{pmatrix}", "a")]
    [InlineData(@"\begin{align}\color{red}a&=b\\c&=d\end{align}", "a")]
    [InlineData(@"\sqrt[\color{red}n]{x}y", "n")]
    [InlineData(@"\left(\color{red}x\right)y", "x")]
    [InlineData(@"\left(x\color{red}\middle|y\right)z", "y")]
    [InlineData(@"\left(\color{red}x\middle|y\right)z", "xy")]
    public void DeclarationStopsAtGroupBoundary(string body, string colored)
    {
        var xml = Convert(body);
        Assert.Equal(colored, ColoredText(xml));
        Assert.All(Runs(xml).Where(run => Color(run) is not null), run => Assert.Equal("FF0000", Color(run)));
        Assert.Empty(xml.Descendants(M + "ctrlPr"));
    }

    [Theory]
    [InlineData(@"\frac{a}{b}")]
    [InlineData(@"\sqrt{x}")]
    [InlineData(@"\left(x\right)")]
    [InlineData(@"\sum_{i}^{n}a_i")]
    [InlineData(@"\hat{x}")]
    [InlineData(@"\overline{x}")]
    [InlineData(@"\boxed{x}")]
    [InlineData(@"\begin{pmatrix}1&2\end{pmatrix}")]
    [InlineData(@"\phantom{x}")]
    [InlineData(@"\overbrace{x}^{y}")]
    [InlineData(@"\prescript{14}{6}{C}")]
    [InlineData(@"\overbracket{a}^{n}")]
    [InlineData(@"\sfrac{1}{2}")]
    [InlineData(@"\smash{x}")]
    [InlineData(@"\mathrlap{x}")]
    [InlineData(@"\underset{y}{x}")]
    [InlineData(@"\lim_{x}y")]
    [InlineData(@"\max_{i}^{n}a")]
    [InlineData(@"\xrightarrow[a]{b}")]
    [InlineData(@"x_i^j")]
    public void WholeStructuresAreColored(string body)
    {
        var xml = Convert(@"\textcolor{red}{" + body + "}");
        Assert.All(Runs(xml), run => Assert.Equal("FF0000", Color(run)));
        var structures = xml.Descendants().Where(node => node.Name.Namespace == M && Structures.Split(' ').Contains(node.Name.LocalName)).ToArray();
        Assert.NotEmpty(structures);
        Assert.All(structures, structure =>
        {
            var properties = structure.Element(M + (structure.Name.LocalName + "Pr"));
            Assert.Same(properties, structure.Elements().First());
            var control = properties!.Element(M + "ctrlPr");
            Assert.Same(control, properties.Elements().Last());
            Assert.Equal("FF0000", Color(control!));
        });
        AssertEquivalentWithoutColor(body, xml);
    }

    [Theory]
    [InlineData(@"\textcolor{red}{a\textcolor{blue}{b}c}", "FF0000,0000FF,FF0000")]
    [InlineData(@"\color{red}a\color{blue}b", "FF0000,0000FF")]
    [InlineData(@"\color{red}\textcolor{blue}{a}b", "0000FF,FF0000")]
    public void InnerAndLaterColorsWin(string body, string expected)
        => Assert.Equal(expected.Split(','), Runs(Convert(body)).Select(Color));

    [Theory]
    [InlineData(@"\textbf{T}", "b,color")]
    [InlineData(@"\text{t}", "color")]
    [InlineData(@"\textit{i}", "i,color")]
    public void TextPropertiesKeepOrder(string body, string expected)
    {
        var run = Assert.Single(Runs(Convert(@"\textcolor{red}{" + body + "}")));
        Assert.NotNull(run.Element(M + "rPr")!.Element(M + "nor"));
        Assert.Equal([M + "rPr", W + "rPr", M + "t"], run.Elements().Select(element => element.Name));
        Assert.Equal(expected.Split(','), run.Element(W + "rPr")!.Elements().Select(element => element.Name.LocalName));
        Assert.Equal("FF0000", Color(run));
    }

    [Fact]
    public void DelimitersUseLeftColor()
    {
        var xml = Convert(@"\color{blue}\left(\color{red}x\right)");
        Assert.Equal("FF0000", Color(Assert.Single(Runs(xml))));
        Assert.Equal("0000FF", Color(Assert.Single(xml.Descendants(M + "ctrlPr"))));
    }

    [Theory]
    [InlineData(@"\sin\color{red}x+y", @"\sin x+y", "x+y")]
    [InlineData(@"\sum_i\color{red}x+y", @"\sum_i x+y", "x+y")]
    public void ImplicitOperandsDoNotEndColorScope(string body, string plain, string colored)
    {
        var xml = Convert(body);
        Assert.Equal(colored, ColoredText(xml));
        Assert.Empty(xml.Descendants(M + "ctrlPr"));
        AssertEquivalentWithoutColor(plain, xml);
    }

    [Fact]
    public void InnerStructureColorWins()
    {
        var xml = Convert(@"\color{red}\textcolor{blue}{\frac{a}{b}}c");
        Assert.Equal(["0000FF", "0000FF", "FF0000"], Runs(xml).Select(Color));
        Assert.Equal("0000FF", Color(Assert.Single(xml.Descendants(M + "ctrlPr"))));
    }

    [Fact]
    public void ComponentsUseInvariantCulture()
    {
        var saved = System.Globalization.CultureInfo.CurrentCulture;
        try
        {
            System.Globalization.CultureInfo.CurrentCulture = new System.Globalization.CultureInfo("fr-FR");
            Assert.Equal("FF8000", Color(Assert.Single(Runs(Convert(@"\color[rgb]{1,.5,0}x")))));
        }
        finally
        {
            System.Globalization.CultureInfo.CurrentCulture = saved;
        }
    }

    [Theory]
    [InlineData("{red!50}")]
    [InlineData("{-red}")]
    [InlineData("{Dandelion}")]
    [InlineData("[cmyk]{0,1,1,0}")]
    [InlineData("[rgb]{1,0}")]
    [InlineData("[rgb]{2,0,0}")]
    [InlineData("[RGB]{256,0,0}")]
    [InlineData("[HTML]{FF00}")]
    [InlineData("[gray]{x}")]
    [InlineData("[rgb]{-1,0,0}")]
    [InlineData("[rgb]{1e0,0,0}")]
    [InlineData("[rgb]{+1,0,0}")]
    [InlineData("[RGB]{1.0,0,0}")]
    [InlineData("[Gray]{.5}")]
    [InlineData("[hsb]{0,0,0}")]
    [InlineData("[rgb/cmyk]{0,0,0}")]
    [InlineData("{red!30!blue}")]
    [InlineData("{Red}")]
    public void UnsupportedSpecifications(string spec)
    {
        foreach (var command in new[] { @"\color", @"\textcolor" })
        {
            var body = "a" + command + spec + "{x}";
            var error = Assert.Throws<LatexConversionException>(() => Convert(body));
            Assert.Equal(LatexErrorKind.UnsupportedColor, error.Kind);
            Assert.Equal(1, error.Position);
            Assert.Equal(spec, error.Detail);
            var approximate = Approximate(body);
            Assert.True(XNode.DeepEquals(Convert("a{x}"), approximate.Paragraph));
            Assert.Equal(command, Assert.Single(approximate.Approximations).Command);
        }
    }

    [Theory]
    [InlineData(@"\color", LatexErrorKind.MissingArgument, @"\color")]
    [InlineData(@"\textcolor{red}", LatexErrorKind.MissingArgument, @"\textcolor")]
    [InlineData(@"\textcolor{red!50}", LatexErrorKind.MissingArgument, @"\textcolor")]
    [InlineData(@"\color[rgb]", LatexErrorKind.MissingArgument, @"\color")]
    [InlineData(@"\color[rgb]{1,0,0", LatexErrorKind.UnbalancedGroup, null)]
    [InlineData(@"\color[rgb{1,0,0}x", LatexErrorKind.UnbalancedGroup, null)]
    [InlineData(@"x^\color{red}2", LatexErrorKind.MisplacedToken, @"\color")]
    [InlineData(@"x^\color{red!50}2", LatexErrorKind.MisplacedToken, @"\color")]
    [InlineData(@"\frac\color{red}{a}{b}", LatexErrorKind.MisplacedToken, @"\color")]
    [InlineData(@"\textcolor{red!50}{\frac{a}}", LatexErrorKind.MissingArgument, @"\frac")]
    public void FormErrorsAreNeverApproximated(string body, LatexErrorKind kind, string? detail)
    {
        var strict = Assert.Throws<LatexConversionException>(() => Convert(body));
        var approximate = Assert.Throws<LatexConversionException>(() => Approximate(body));
        Assert.Equal(kind, strict.Kind);
        Assert.Equal(detail, strict.Detail);
        Assert.Equal(strict.Kind, approximate.Kind);
        Assert.Equal(strict.Detail, approximate.Detail);
        Assert.Equal(strict.Position, approximate.Position);
    }

    [Fact]
    public void ApproximationStillRejectsUnbalancedContent()
    {
        var expected = Assert.Throws<LatexConversionException>(() => Convert(@"\left(x"));
        var actual = Assert.Throws<LatexConversionException>(() => Approximate(@"\color{red!50}\left(x"));
        Assert.Equal(expected.Kind, actual.Kind);
        Assert.Equal(expected.Detail, actual.Detail);
    }

    [Fact]
    public void EquationNumbersAreNotColored()
    {
        var xml = Convert(@"\color{red}\begin{align}a\tag{1}\\b\end{align}");
        Assert.Equal("ab", ColoredText(xml));
        Assert.All(Runs(xml), run => Assert.Equal(Text(run) is "a" or "b" ? "FF0000" : null, Color(run)));
        var row = xml.Descendants(M + "eqArr").Elements(M + "e").First();
        Assert.Equal(["a", "#", "(", "1", ")"], Runs(row).Select(Text));
        Assert.Single(Runs(row).ElementAt(3).Elements(M + "rPr").Elements(M + "nor"));
        Assert.NotEmpty(xml.Descendants(W + "instrText"));
    }

    [Fact]
    public void ApproximationDisplaysAndOrder()
    {
        var result = Approximate(@"\color{red!50}x+\textcolor{Dandelion}{y}");
        Assert.True(XNode.DeepEquals(Convert("x+{y}"), result.Paragraph));
        Assert.Equal([@"\color", @"\textcolor"], result.Approximations.Select(entry => entry.Command));
        Assert.Equal(["\\color{\u2026}", "\\textcolor{\u2026}{x}"], result.Approximations.Select(entry => entry.Original));
        Assert.Equal(["", "x"], result.Approximations.Select(entry => entry.Replacement));
        var ordered = Approximate(@"\textcolor{bad}{\color{bad}x}\shortmid\textcolor{bad}{y}\color{bad}z");
        Assert.Equal([@"\shortmid", @"\textcolor", @"\color"], ordered.Approximations.Select(entry => entry.Command));
        Assert.Equal([@"\shortmid", @"\color"], Approximate(@"\shortmid\color{red!50}x").Approximations.Select(entry => entry.Command));
    }

    [Theory]
    [InlineData(@"\color{red}x")]
    [InlineData(@"\color[rgb]{1,0,0}x")]
    [InlineData(@"\textcolor[rgb]{1,0,0}{x}")]
    [InlineData(@"\color  [rgb]{1,0,0}x")]
    public void SupportedColorsNeedNoApproximation(string body)
    {
        var result = Approximate(body);
        Assert.Empty(result.Approximations);
        Assert.True(XNode.DeepEquals(Convert(body), result.Paragraph));
        Assert.Equal("FF0000", Color(Assert.Single(Runs(result.Paragraph))));
    }

    [Theory]
    [InlineData(@"\color")]
    [InlineData(@"\textcolor")]
    public void ColorNamesAreBuiltIn(string command)
    {
        var error = Assert.Throws<LatexConversionException>(() => LatexMacros.Parse(@"\newcommand{" + command + "}{x}"));
        Assert.Equal(LatexErrorKind.InvalidMacroDefinition, error.Kind);
    }

    [Theory]
    [InlineData(@"\mathbf{\color{red}x}", @"\mathbf{x}", "x")]
    [InlineData(@"{\color{red}\mathbf{x}}y", @"{\mathbf{x}}y", "x")]
    [InlineData(@"\mathbf{a\color{red}b}c", @"\mathbf{ab}c", "b")]
    [InlineData(@"\textcolor{red}{\mathbb{R}}", @"{\mathbb{R}}", "R")]
    [InlineData(@"\mathbb{\textcolor{red}{R}}", @"\mathbb{{R}}", "R")]
    [InlineData(@"\mathbf{\textcolor{red}{\mathrm{x}}}", @"\mathbf{{\mathrm{x}}}", "x")]
    [InlineData(@"\boldsymbol{\textcolor{red}{\alpha}}", @"\boldsymbol{{\alpha}}", "\u03b1")]
    [InlineData(@"\textcolor{red}{\boldsymbol{\alpha}}", @"{\boldsymbol{\alpha}}", "\u03b1")]
    [InlineData(@"\mathcal{\color{red}A}", @"\mathcal{A}", "A")]
    [InlineData(@"\textcolor{red}{\mathsf{x}}", @"{\mathsf{x}}", "x")]
    [InlineData(@"\textcolor{red}{\textbf{T}\textit{i}}", @"{\textbf{T}\textit{i}}", "Ti")]
    [InlineData(@"\textcolor{red}{\operatorname{sin}x}", @"{\operatorname{sin}x}", "sinx")]
    public void FontsAreUnaffected(string body, string plain, string colored)
    {
        var xml = Convert(body);
        Assert.Equal(colored, ColoredText(xml));
        Assert.All(Runs(xml).Where(run => Color(run) is not null), run => Assert.Equal("FF0000", Color(run)));
        AssertEquivalentWithoutColor(plain, xml);
    }

    [Theory]
    [InlineData(@"1\color{red}2", "12", "1,2", ",FF0000")]
    [InlineData(@"\color{red}12", "12", "12", "FF0000")]
    [InlineData(@"\color{red}1\color{red}2", "12", "12", "FF0000")]
    [InlineData(@"1{\color{red}2}3", "1{2}3", "1,2,3", ",FF0000,")]
    public void NumericRunsSplitOnlyAtColorChanges(string body, string plain, string texts, string colors)
    {
        var xml = Convert(body);
        Assert.Equal(texts.Split(','), Runs(xml).Select(Text));
        Assert.Equal(colors.Split(','), Runs(xml).Select(run => Color(run) ?? ""));
        AssertEquivalentWithoutColor(plain, xml);
    }

    private static void AssertEquivalentWithoutColor(string plain, XElement colored)
    {
        var actual = new XElement(colored);
        actual.Descendants(W + "color").Remove();
        actual.Descendants(W + "rPr").Where(node => !node.HasElements && !node.HasAttributes).Remove();
        actual.Descendants(M + "ctrlPr").Where(node => !node.HasElements).Remove();
        var expected = Convert(plain);
        // Empty structure properties may be created solely to hold ctrlPr.
        foreach (var xml in new[] { actual, expected })
            xml.Descendants().Where(node => node.Name.Namespace == M && node.Name.LocalName.EndsWith("Pr", StringComparison.Ordinal)
                && !node.HasElements && !node.HasAttributes).Remove();
        JoinRuns(actual);
        JoinRuns(expected);
        Assert.True(XNode.DeepEquals(expected, actual), "Expected: " + expected + "\nActual: " + actual);
    }

    private static void JoinRuns(XElement xml)
    {
        foreach (var parent in xml.DescendantsAndSelf().ToArray())
        {
            XElement? previous = null;
            foreach (var node in parent.Elements().ToArray())
            {
                if (node.Name == M + "r" && previous?.Name == M + "r"
                    && node.Element(M + "t") is not null && previous.Element(M + "t") is not null
                    && XNode.DeepEquals(node.Element(M + "rPr"), previous.Element(M + "rPr"))
                    && XNode.DeepEquals(node.Element(W + "rPr"), previous.Element(W + "rPr")))
                {
                    previous.Element(M + "t")!.Value += Text(node);
                    node.Remove();
                }
                else previous = node;
            }
        }
    }
}
