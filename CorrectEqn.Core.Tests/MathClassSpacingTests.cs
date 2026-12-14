using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests;

public sealed class MathClassSpacingTests
{
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static XElement Math(string source, MathMode mode = MathMode.Inline)
        => Assert.Single(OmmlConverter.Convert(new LatexInput(source, mode)).Descendants(M + "oMath"));

    // Spaces are shown by name so that expectations stay readable.
    private static string Visible(string text) => text.Replace("\u2004", "THICK").Replace("\u2009", "THIN").Replace("\u2003", "QUAD");

    // Include every content element and run, omitting only formatting properties.
    private static string Shape(IEnumerable<XElement> elements) => string.Concat(elements.Select(element =>
        element.Name == M + "r" ? "[" + Visible(element.Element(M + "t")!.Value) + "]"
        : element.Name.LocalName.EndsWith("Pr", System.StringComparison.Ordinal) ? ""
        : element.Name.LocalName + "{" + Shape(element.Elements()) + "}"));

    [Theory]
    [InlineData("a:b", "[a][THICK]box{e{[:]}}[THICK][b]")]
    [InlineData("x:=y", "[x][THICK]box{e{[:]}}box{e{[=]}}[THICK][y]")]
    [InlineData("a=:b", "[a][THICK]box{e{[=]}}box{e{[:]}}[THICK][b]")]
    [InlineData("x::y", "[x][THICK]box{e{[:]}}box{e{[:]}}[THICK][y]")]
    [InlineData("x:=-1", "[x][THICK]box{e{[:]}}box{e{[=]}}[THICK]box{e{[−]}}[1]")]
    [InlineData("a:-1", "[a][THICK]box{e{[:]}}[THICK]box{e{[−]}}[1]")]
    [InlineData(@"a\xrightarrow{f}-b", "[a][THICK]groupChr{e{[QUAD][f][QUAD]}}[THICK]box{e{[−]}}[b]")]
    [InlineData(@"\{x:x>0\}", "[{][x][THICK]box{e{[:]}}[THICK][x][>][0][}]")]
    [InlineData("(:)", "[(]box{e{[:]}}[)]")]
    [InlineData("x_{a:b}", "sSub{e{[x]}sub{[a]box{e{[:]}}[b]}}")]
    [InlineData("n!=m", "[n]box{e{[!]}}[=][m]")]
    [InlineData(@"\triangle ABC", "box{e{[△]}}[A][B][C]")]
    [InlineData(@"a\xrightarrow{f}b", "[a][THICK]groupChr{e{[QUAD][f][QUAD]}}[THICK][b]")]
    [InlineData(@"\sum_i a_i:b", "nary{sub{[i]}sup{}e{sSub{e{[a]}sub{[i]}}}}[THICK]box{e{[:]}}[THICK][b]")]
    [InlineData(@"x\colon y", "[x][:][y]")]
    [InlineData("a,:b", "[a][,][THIN]box{e{[:]}}[THICK][b]")]
    [InlineData("a:,b", "[a][THICK]box{e{[:]}}[,][THIN][b]")]
    [InlineData("[:]", "[[]box{e{[:]}}[]]")]
    [InlineData(@"a\xrightarrow{f}=b", "[a][THICK]groupChr{e{[QUAD][f][QUAD]}}box{e{[=]}}[THICK][b]")]
    [InlineData(@"x:\pm 1", "[x][THICK]box{e{[:]}}[THICK]box{e{[±]}}[1]")]
    [InlineData("a+:b", "[a]box{e{[+]}}[THICK]box{e{[:]}}[THICK][b]")]
    [InlineData("a=-1", "[a][=][−][1]")]
    [InlineData(@"a\le -1", "[a][≤][−][1]")]
    [InlineData("n!-1", "[n]box{e{[!]}}[−][1]")]
    [InlineData(@"a\le b", "[a][≤][b]")]
    [InlineData("a=b", "[a][=][b]")]
    [InlineData(@"\sum_i a_i=b", "nary{sub{[i]}sup{}e{sSub{e{[a]}sub{[i]}}}}[=][b]")]
    [InlineData(@"a\mid b", "[a][∣][b]")]
    [InlineData(@"\sin x\colon y", "func{fName{[sin]}e{[x]}}[:][y]")]
    [InlineData("a:^2b", "[a][THICK]box{e{sSup{e{[:]}sup{[2]}}}}[THICK][b]")]
    [InlineData("n!^2", "[n]box{e{sSup{e{[!]}sup{[2]}}}}")]
    [InlineData(@"\triangle_i", "box{e{sSub{e{[△]}sub{[i]}}}}")]
    [InlineData(@"a\,=\color{red}:\!b", "[a][THIN][THICK]box{e{[=]}}box{e{[:]}}[THICK][b]")]
    [InlineData(@"a:+^2b", "[a][THICK]box{e{[:]}}[THICK]box{e{sSup{e{[+]}sup{[2]}}}}[b]")]
    [InlineData(@"a\xleftarrow{f}b", "[a][THICK]groupChr{e{[QUAD][f][QUAD]}}[THICK][b]")]
    [InlineData(":", "box{e{[:]}}")]
    [InlineData(@"a\not=:b", "[a][THICK]box{e{[≠]}}box{e{[:]}}[THICK][b]")]
    [InlineData("a:{}", "[a][THICK]box{e{[:]}}[THICK]")]
    [InlineData("{}:b", "[THICK]box{e{[:]}}[THICK][b]")]
    [InlineData("a:()", "[a][THICK]box{e{[:]}}[THICK][(][)]")]
    [InlineData("():b", "[(][)][THICK]box{e{[:]}}[THICK][b]")]
    [InlineData(@"a+\,:\!b", "[a]box{e{[+]}}[THIN][THICK]box{e{[:]}}[THICK][b]")]
    public void InlineStructure(string source, string expected)
    {
        var math = Math(source);
        Assert.Equal(expected, Shape(math.Elements()));
        Assert.All(math.Descendants(M + "box"), box => Assert.Null(box.Element(M + "boxPr")));
    }

    [Theory]
    [InlineData("a:b", "[a][THICK]box{e{[:]}}[THICK][b]")]
    [InlineData("x:=y", "[x][THICK]box{e{[:]}}box{e{[=]}}[THICK][y]")]
    public void DisplayStructure(string source, string expected)
        => Assert.Equal(expected, Shape(Math(source, MathMode.Display).Elements()));

    [Theory]
    [InlineData("x^{a:b}", "sSup{e{[x]}sup{[a]box{e{[:]}}[b]}}")]
    [InlineData("x_{n!}", "sSub{e{[x]}sub{[n]box{e{[!]}}}}")]
    [InlineData(@"x^{\triangle}", "sSup{e{[x]}sup{box{e{[△]}}}}")]
    [InlineData(@"\scriptstyle a:b", "box{e{[a]box{e{[:]}}[b]}}")]
    [InlineData(@"\scriptscriptstyle a:b", "box{e{[a]box{e{[:]}}[b]}}")]
    [InlineData(@"\scriptstyle x:=-1", "box{e{[x]box{e{[:]}}box{e{[=]}}box{e{[−]}}[1]}}")]
    [InlineData(@"\scriptstyle a:b\textstyle a:b", "box{e{[a]box{e{[:]}}[b]box{e{[a][THICK]box{e{[:]}}[THICK][b]}}}}")]
    [InlineData(@"a:\scriptstyle b", "[a][THICK]box{e{[:]}}box{e{[THICK][b]}}")]
    [InlineData(@"a:\scriptstyle {}", "[a][THICK]box{e{[:]}}box{e{[THICK]}}")]
    [InlineData(@"a\scriptstyle :\textstyle b", "[a]box{e{box{e{[:]}}box{e{[b]}}}}")]
    [InlineData(@"\scriptstyle a\textstyle :b", "box{e{[a][THICK]box{e{box{e{[:]}}[THICK][b]}}}}")]
    [InlineData(@"\overset{!}{=}", "limUpp{e{[=]}lim{box{e{[!]}}}}")]
    [InlineData(@"\overset!{=}", "limUpp{e{[=]}lim{box{e{[!]}}}}")]
    public void ScriptsAndStyleBoundaries(string source, string expected)
        => Assert.Equal(expected, Shape(Math(source).Elements()));

    [Theory]
    [InlineData("aligned")]
    [InlineData("align")]
    [InlineData("align*")]
    [InlineData("split")]
    public void AlignmentRightHandCellsHaveImplicitOther(string environment)
    {
        var math = Math(@"\begin{" + environment + @"}f&:A\to B\notag\end{" + environment + "}", MathMode.Display);
        var row = Assert.Single(math.Descendants(M + "eqArr")).Element(M + "e")!;
        Assert.Equal("[f][&][THICK]box{e{[:]}}[THICK][A][→][B]", Shape(row.Elements()));
    }

    [Fact]
    public void CellsEndRunsAndOnlyOddAlignmentCellsHaveImplicitOther()
    {
        var row = Assert.Single(Math(@"\begin{aligned}f:&A&:b&:c\end{aligned}").Descendants(M + "eqArr")).Element(M + "e")!;
        Assert.Equal("[f][THICK]box{e{[:]}}[&][A][QUAD][&]box{e{[:]}}[THICK][b][&][THICK]box{e{[:]}}[THICK][c]", Shape(row.Elements()));
        var cells = Assert.Single(Math(@"\begin{cases}a&:b\end{cases}").Descendants(M + "mr")).Elements(M + "e").ToArray();
        Assert.Equal("[a]", Shape(cells[0].Elements()));
        Assert.Equal("box{e{[:]}}[THICK][b]", Shape(cells[1].Elements()));
    }

    [Fact]
    public void CorrectionPreservesColor()
    {
        var math = Math(@"\color{red}a:b");
        Assert.Equal("[a][THICK]box{e{[:]}}[THICK][b]", Shape(math.Elements()));
        Assert.All(math.Descendants(M + "r"), run =>
            Assert.Equal("FF0000", (string?)run.Element(W + "rPr")!.Element(W + "color")!.Attribute(W + "val")));
    }

    [Theory]
    [InlineData("bigm")]
    [InlineData("Bigm")]
    [InlineData("biggm")]
    [InlineData("Biggm")]
    public void MiddleDelimiterEndsLargeOperand(string command)
    {
        var math = Math(@"\sum_i a_i\" + command + "| b");
        var nary = Assert.Single(math.Elements(M + "nary"));
        Assert.Equal("sSub{e{[a]}sub{[i]}}", Shape(nary.Element(M + "e")!.Elements()));
        Assert.Equal("[|][b]", Shape(nary.ElementsAfterSelf()));
    }

    [Theory]
    [InlineData("lessdot", "⋖")]
    [InlineData("gtrdot", "⋗")]
    public void BinaryDotRelationsEndFunctionOperand(string command, string symbol)
    {
        var math = Math(@"\sin x\" + command + " y");
        Assert.Equal("func{fName{[sin]}e{[x]}}[" + symbol + "][y]", Shape(math.Elements()));
    }

    [Fact]
    public void ListsDoNotShareRelationNeighbors()
    {
        Assert.Equal("[a]box{e{[:]}}[b]", Shape(Math("a{:}b").Elements()));
        var delimiter = Assert.Single(Math(@"\left(a:\middle|:b\right)").Descendants(M + "d"));
        Assert.Equal(["[a][THICK]box{e{[:]}}", "box{e{[:]}}[THICK][b]"], delimiter.Elements(M + "e").Select(e => Shape(e.Elements())));
    }
    [Theory]
    [InlineData("README.md", @"Word spaces a few symbols differently from LaTeX, so the add-in corrects them: `:` is spaced as a relation as in LaTeX (`f : A \to B`, `x := y`; `\colon` stays a punctuation colon), `!` and `\triangle` are spaced as ordinary symbols, and `\xrightarrow` / `\xleftarrow` are spaced as relations. For this, `:`, `!`, `\triangle`, relations written next to `:`, `\xrightarrow`, or `\xleftarrow` (as in `x := y`), and a sign written right after or before them (as in `x := -1`) are placed in a box (`m:box`). The spaces around `:` and the arrows are inserted as space characters, which you can see and delete in Word. No space is added in script or scriptscript style.")]
    [InlineData("README.ja.md", @"Word では一部の記号の空白が LaTeX と異なるため、アドインで補正します。`:` は LaTeX と同じく関係記号として空白が入り（`f : A \to B`、`x := y`。`\colon` は句読点のコロンのまま）、`!` と `\triangle` は通常の記号として、`\xrightarrow` と `\xleftarrow` は関係記号として空白が入ります。このため、`:`、`!`、`\triangle`、`:` や `\xrightarrow`、`\xleftarrow` に隣接する関係記号（`x := y` など）、それらの直前・直後の符号（`x := -1` など）はボックス（`m:box`）に入り、`:` と矢印の前後の空白は空白文字として挿入されます。Word 上で見えるので削除もできます。スクリプトスタイルとスクリプトスクリプトスタイルでは空白を入れません。")]
    public void ReadmeDocumentsCorrections(string file, string paragraph)
    {
        var directory = new DirectoryInfo(System.AppDomain.CurrentDomain.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, "CorrectEqn.slnx"))) directory = directory.Parent;
        Assert.NotNull(directory);
        var readme = File.ReadAllText(Path.Combine(directory.FullName, file));
        Assert.Contains(paragraph, readme);
        var preceding = readme.Substring(0, readme.IndexOf(paragraph, System.StringComparison.Ordinal)).TrimEnd();
        Assert.EndsWith(file == "README.md"
            ? "Other spacing between math items is left to Word, except as described in the next two paragraphs."
            : "それ以外の数式要素間の空白は、次の2つの段落で説明するものを除いて Word に任せます。", preceding);
    }

}
