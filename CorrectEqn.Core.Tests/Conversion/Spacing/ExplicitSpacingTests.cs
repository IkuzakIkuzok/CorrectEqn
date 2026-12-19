using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Conversion.Spacing;

public sealed class ExplicitSpacingTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Math(string source, MathMode mode = MathMode.Inline)
        => Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode)).Descendants(M + "oMath"));
    private static string Shape(IEnumerable<XElement> nodes) => string.Concat(nodes.Select(n =>
        n.Name == M + "r" ? "[" + n.Element(M + "t")!.Value.Replace("\u2004", "THICK").Replace("\u2003", "QUAD").Replace("\u2009", "THIN") + "]"
        : n.Name.LocalName.EndsWith("Pr", System.StringComparison.Ordinal) ? ""
        : n.Name.LocalName + "{" + Shape(n.Elements()) + "}"));

    [Theory]
    [InlineData(@"\iff", "⟺")]
    [InlineData(@"\implies", "⟹")]
    [InlineData(@"\impliedby", "⟸")]
    public void ArrowSpacesAndOperandBoundary(string command, string arrow)
    {
        foreach (var mode in new[] { MathMode.Inline, MathMode.Display })
        {
            var math = Math(command, mode);
            Assert.Equal(3, math.Elements().Count());
            Assert.All(math.Elements(), n => Assert.Equal(M + "r", n.Name));
            Assert.Equal("[THICK][" + arrow + "][THICK]", Shape(math.Elements()));
            Assert.Equal("nary{sub{[i]}sup{}e{sSub{e{[a]}sub{[i]}}}}[THICK][" + arrow + "][THICK][b]",
                Shape(Math(@"\sum_i a_i" + command + " b", mode).Elements()));
        }
    }

    [Theory]
    [InlineData(@"a\iff b", "[a][THICK][⟺][THICK][b]")]
    [InlineData(@"x^{a\iff b}", "sSup{e{[x]}sup{[a][THICK][⟺][THICK][b]}}")]
    [InlineData(@"\scriptscriptstyle a\implies b", "box{e{[a][THICK][⟹][THICK][b]}}")]
    [InlineData(@"\sin x\implies y", "func{fName{[sin]}e{[x]}}[THICK][⟹][THICK][y]")]
    [InlineData(@"\iff^a", "[THICK]sSup{e{[⟺]}sup{[a]}}[THICK]")]
    [InlineData(@"a,\iff b", "[a][,][THIN][THICK][⟺][THICK][b]")]
    [InlineData(@"\Longleftrightarrow", "[⟺]")]
    [InlineData(@"a\Longrightarrow b", "[a][⟹][b]")]
    [InlineData(@"\Longleftarrow", "[⟸]")]
    [InlineData(@"a:\iff b", "[a][THICK]box{e{[:]}}[THICK]box{e{[⟺]}}[THICK][THICK][b]")]
    [InlineData(@"a\xrightarrow{f}\iff b", "[a][THICK]groupChr{e{[QUAD][f][QUAD]}}[THICK]box{e{[⟺]}}[THICK][THICK][b]")]
    [InlineData(@"a\iff -1", "[a][THICK][⟺][THICK][−][1]")]
    [InlineData(@"x:\implies^a y", "[x][THICK]box{e{[:]}}[THICK]box{e{sSup{e{[⟹]}sup{[a]}}}}[THICK][THICK][y]")]
    public void Structure(string source, string expected)
        => Assert.Equal(expected, Shape(Math(source).Elements()));

    [Theory]
    [InlineData(@"\color{red}a\iff b", @"\color{red}a\;b")]
    [InlineData(@"\mathbf{a\iff b}", @"\mathbf{a\;b}")]
    public void SpacesMatchExplicitThickSpaceFormatting(string source, string reference)
    {
        var expected = Assert.Single(Math(reference).Descendants(M + "r"), IsThick);
        var spaces = Math(source).Descendants(M + "r").Where(IsThick).ToArray();
        Assert.Equal(2, spaces.Length);
        Assert.All(spaces, space => Assert.True(XNode.DeepEquals(expected, space)));
    }

    private static bool IsThick(XElement run) => run.Element(M + "t")?.Value == "\u2004";

    [Fact]
    public void AlignedPairs()
        => Assert.Equal("eqArr{e{[a][&][=][b][QUAD][&][c][&][=][d]}}",
            Shape(Math(@"\begin{aligned}a&=b&c&=d\end{aligned}").Elements()));

    [Theory]
    [InlineData("align")]
    [InlineData("align*")]
    public void PairCountRestartsEachRow(string environment)
    {
        var math = Math(@"\begin{" + environment + @"}a&=b&c&=d&e&=f\\g&=h&i&=j\end{" + environment + "}", MathMode.Display);
        var rows = Assert.Single(math.Descendants(M + "eqArr")).Elements(M + "e").ToArray();
        Assert.Equal(2, rows.Length);
        Assert.Equal("[a][&][=][b][QUAD][&][c][&][=][d][QUAD][&][e][&][=][f]", Shape(rows[0].Elements().TakeWhile(n => n.Element(M + "t")?.Value != "#")));
        Assert.Equal("[g][&][=][h][QUAD][&][i][&][=][j]", Shape(rows[1].Elements().TakeWhile(n => n.Element(M + "t")?.Value != "#")));
    }

    [Theory]
    [InlineData(@"\begin{aligned}a&=b\\c&=d\end{aligned}")]
    [InlineData(@"\begin{gathered}a\\b\end{gathered}")]
    [InlineData(@"\begin{cases}a&b\\c&d\end{cases}")]
    [InlineData(@"\begin{matrix}a&b&c\end{matrix}")]
    [InlineData(@"\begin{split}a&=b&c&=d\end{split}")]
    public void OtherRowsHaveNoGap(string source)
        => Assert.DoesNotContain(Math(source, MathMode.Display).Descendants(M + "t"), t => t.Value == "\u2003");

    [Theory]
    [InlineData(@"\color{red}a&=b&c&=d")]
    [InlineData(@"\scriptstyle a&=b&c&=d")]
    [InlineData(@"a&=b\color{red}&c&=d")]
    public void GapIsUnformattedOutsideStyleBoxes(string row)
    {
        var math = Math(@"\begin{aligned}" + row + @"\end{aligned}");
        var gap = Assert.Single(math.Descendants(M + "r"), r => r.Element(M + "t")?.Value == "\u2003");
        Assert.Single(gap.Elements());
        Assert.Equal(M + "eqArr", gap.Parent!.Parent!.Name);
        Assert.Equal("&", gap.ElementsAfterSelf().First().Element(M + "t")!.Value);
        Assert.Equal(1, gap.ElementsBeforeSelf().Count(r => r.Element(M + "t")?.Value == "&"));
    }

    [Theory]
    [InlineData("docs/LATEX-REFERENCE.md", @"`\iff`, `\implies`, and `\impliedby` include the spaces amsmath puts around their arrows, as `\;` does. In `align`, `align*`, and `aligned`, a `\quad` space separates the column pairs (`a &= b & c &= d`). In `align` and `align*`, LaTeX spreads the pairs across the line; Word shows them a `\quad` apart, or spreads them itself when the rows have equation numbers.")]
    [InlineData("docs/LATEX-REFERENCE.ja.md", @"`\iff`、`\implies`、`\impliedby` には、amsmath と同じく矢印の前後に `\;` と同じ空白が入ります。`align`、`align*`、`aligned` では、列の組（`a &= b & c &= d`）の間に `\quad` と同じ空白が入ります。`align` と `align*` では、LaTeX は組を行全体に広げますが、Word では `\quad` 分の間隔になります。式番号の付いた行では、Word も組を行全体に広げます。")]
    public void ReferenceDocumentsSpaces(string file, string paragraph)
    {
        var directory = new DirectoryInfo(System.AppDomain.CurrentDomain.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, "CorrectEqn.slnx"))) directory = directory.Parent;
        Assert.NotNull(directory);
        var readme = File.ReadAllText(Path.Combine(directory.FullName, file)).Replace("\r\n", "\n");
        Assert.Contains(paragraph, readme);
        var preceding = readme.Substring(0, readme.IndexOf(paragraph, System.StringComparison.Ordinal)).TrimEnd();
        Assert.StartsWith(file == "docs/LATEX-REFERENCE.md" ? "Word spaces a few symbols differently" : "Word では一部の記号の空白", preceding.Substring(preceding.LastIndexOf("\n\n", System.StringComparison.Ordinal) + 2));
    }
}
