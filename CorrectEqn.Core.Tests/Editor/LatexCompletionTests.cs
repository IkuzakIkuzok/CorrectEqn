using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Xunit;

namespace CorrectEqn.Core.Tests.Editor;

[Collection(VocabularyCacheCollection.Name)]
public sealed class LatexCompletionTests
{
    private static readonly LatexVocabulary vocabulary = LatexVocabulary.Build(LatexMacros.Empty);
    private static readonly string[] environments =
    [
        "Bmatrix", "Vmatrix", "align", "align*", "alignat", "alignat*", "aligned", "alignedat", "array", "bmatrix",
        "cases", "equation", "equation*", "gather", "gather*", "gathered", "matrix", "pmatrix", "smallmatrix",
        "split", "subarray", "vmatrix", "xalignat", "xalignat*",
    ];

    [Fact] // V1, V5
    public void OffersStrictNamesInOrdinalOrder()
    {
        Assert.Equal(640, vocabulary.Commands.Count);
        foreach (var name in new[] { "hdotsfor", "displaybreak", "raisetag", "shoveleft", "shoveright" })
            Assert.DoesNotContain(name, vocabulary.Commands);
        Assert.Contains("substack", vocabulary.Commands);
        Assert.Contains("mspace", vocabulary.Commands);
        Assert.DoesNotContain("thinmuskip", vocabulary.Commands);
        Assert.DoesNotContain("medmuskip", vocabulary.Commands);
        Assert.DoesNotContain("thickmuskip", vocabulary.Commands);
        foreach (var name in new[] { "above", "abovewithdelims", "atop", "atopwithdelims", "brace", "brack", "choose", "genfrac", "over", "overwithdelims", "root" })
            Assert.Contains(name, vocabulary.Commands);
        Assert.DoesNotContain("of", vocabulary.Commands);
        Assert.All(vocabulary.Commands, name => Assert.Matches("^[A-Za-z]+$", name));
        Assert.Equal(vocabulary.Commands.Distinct().OrderBy(name => name, StringComparer.Ordinal), vocabulary.Commands);
        Assert.Equal(environments, vocabulary.Environments);
        Assert.Contains("begin", vocabulary.Commands);
        Assert.Contains("end", vocabulary.Commands);
        Assert.Contains("And", vocabulary.Commands);
        Assert.Contains("DOTSB", vocabulary.Commands);
        Assert.Contains("DOTSI", vocabulary.Commands);
        Assert.Contains("DOTSX", vocabulary.Commands);
    }

    [Fact] // V2
    public void OffersEveryStrictCommandInTheReference()
    {
        var root = new DirectoryInfo(AppContext.BaseDirectory);
        while (root is not null && !File.Exists(Path.Combine(root.FullName, "CorrectEqn.slnx"))) root = root.Parent;
        Assert.NotNull(root);
        var reference = File.ReadAllText(Path.Combine(root.FullName, "docs", "LATEX-REFERENCE.md"));
        var commands = Regex.Matches(reference, @"\\[A-Za-z]+").Cast<Match>().Select(match => match.Value).Distinct();
        Assert.Contains(@"\alpha", commands);
        foreach (var command in commands)
        {
            var body = command + "{a}{b}";
            if (Accepts(body, MathMode.Inline) || Accepts(body, MathMode.Display)
                || Accepts(@"\begin{array}{c}" + body + @"\end{array}", MathMode.Inline))
                Assert.Contains(command.Substring(1), vocabulary.Commands);

            bool Accepts(string text, MathMode mode)
            {
                try
                {
                    OmmlConverter.Convert(new LatexInput(text, mode));
                    return true;
                }
                catch (LatexConversionException error)
                {
                    return error.Kind != LatexErrorKind.UnsupportedCommand || error.Detail != command;
                }
                catch (Exception)
                {
                    return false;
                }
            }
        }
    }

    [Theory] // V3
    [InlineData("shortmid")]
    [InlineData("hline")]
    [InlineData("texttt")]
    [InlineData("ref")]
    [InlineData("newcommand")]
    public void ExcludesApproximateAndNonMathCommands(string name) => Assert.DoesNotContain(name, vocabulary.Commands);

    [Fact] // V4
    public void IncludesOnlyThisSessionsMacros()
    {
        var custom = LatexVocabulary.Build(LatexMacros.Parse(@"\newcommand\myop{x}"));
        Assert.Contains("myop", custom.Commands);
        Assert.DoesNotContain("myop", vocabulary.Commands);
    }

    [Fact] // K1
    public void ReusesVocabularyForEmptyMacros()
    {
        var first = LatexVocabulary.Build(LatexMacros.Empty);
        Assert.Same(first, LatexVocabulary.Build(LatexMacros.Empty));
    }

    [Fact] // K2
    public void ReusesVocabularyForEquivalentMacroDefinitions()
    {
        const string definition = @"\newcommand\myop{x}";
        var macros = LatexMacros.Parse(definition);
        var first = LatexVocabulary.Build(macros);
        var reparsed = LatexMacros.Parse(definition);
        Assert.NotSame(macros, reparsed);
        Assert.True(reparsed.DefinesSameAs(macros));

        var second = LatexVocabulary.Build(reparsed);
        Assert.Same(first, second);
        Assert.Contains("myop", second.Commands);
    }

    [Fact] // K3
    public void KeepsOnlyTheLastVocabulary()
    {
        var first = LatexVocabulary.Build(LatexMacros.Empty);
        var custom = LatexVocabulary.Build(LatexMacros.Parse(@"\newcommand\myop{x}"));
        var rebuilt = LatexVocabulary.Build(LatexMacros.Empty);

        Assert.NotSame(first, rebuilt);
        Assert.Equal(first.Commands, rebuilt.Commands);
        Assert.Equal(first.Environments, rebuilt.Environments);
        Assert.Contains("myop", custom.Commands);
        Assert.DoesNotContain("myop", rebuilt.Commands);
    }

    [Fact] // K4
    public void ReusesCoreCandidates()
    {
        var first = LatexVocabulary.Candidates;
        Assert.Same(first, LatexVocabulary.Candidates);
    }

    [Theory] // C1, C7
    [InlineData(@"\al", 1)]
    [InlineData(@"\text{\al", 7)]
    [InlineData(@"\% \al", 4)]
    [InlineData("%\n" + @"\al", 3)]
    [InlineData(@"\\\al", 3)]
    public void FindsCommands(string text, int start)
    {
        var context = LatexCompletion.Find(text, text.Length, 0, vocabulary);
        Assert.NotNull(context);
        Assert.False(context.Environment);
        Assert.Equal(start, context.Start);
        Assert.Equal("al", context.Prefix);
        Assert.Equal(["aleph", "alpha"], context.Names);
    }

    [Theory] // C2, C3
    [InlineData(@"\in", 3)]
    [InlineData(@"\sin", 4)]
    [InlineData(@"\\al", 4)]
    [InlineData(@"% \al", 5)]
    [InlineData(@"\alx", 3)]
    [InlineData(@"\al", 1, 2)]
    [InlineData(@"\", 1)]
    [InlineData(@"\end{ma", 7)]
    [InlineData(@"\\begin{ma", 10)]
    [InlineData(@"\begin{align", 12)]
    [InlineData(@"\\% \al", 7)]
    [InlineData(@"\zzzz", 5)]
    public void HidesList(string text, int start, int length = 0) =>
        Assert.Null(LatexCompletion.Find(text, start, length, vocabulary));

    [Theory] // C4, C5
    [InlineData(@"\begin{", 7, "")]
    [InlineData(@"\begin{ma}", 9, "ma")]
    public void FindsEnvironments(string text, int caret, string prefix)
    {
        var context = LatexCompletion.Find(text, caret, 0, vocabulary);
        Assert.NotNull(context);
        Assert.True(context.Environment);
        Assert.Equal(7, context.Start);
        Assert.Equal(prefix, context.Prefix);
        Assert.Equal(prefix.Length == 0 ? environments : ["matrix"], context.Names);
    }

    [Fact] // C6
    public void OffersAllMatchesInOrder()
    {
        var context = LatexCompletion.Find(@"\math", 5, 0, vocabulary);
        Assert.NotNull(context);
        Assert.Equal(17, context.Names.Count);
        Assert.Equal(["mathbb", "mathbf", "mathcal", "mathdollar", "mathellipsis", "mathfrak", "mathit", "mathnormal"],
            context.Names.Take(8));
        Assert.All(context.Names, name => Assert.StartsWith("math", name, StringComparison.Ordinal));
    }

    [Theory] // A1, A2
    [InlineData(@"\al", 3, "alpha", @"\alpha", 6)]
    [InlineData(@"\begin{ma}", 9, "matrix", @"\begin{matrix}\end{matrix}", 14)]
    [InlineData(@"\begin{ma", 9, "matrix", @"\begin{matrix}\end{matrix}", 14)]
    [InlineData(@"\begin{ma}x\end{matrix}", 9, "matrix", @"\begin{matrix}x\end{matrix}", 14)]
    [InlineData(@"\begin{}", 7, "align*", @"\begin{align*}\end{align*}", 14)]
    [InlineData(@"a \begin{pm}b", 11, "pmatrix", @"a \begin{pmatrix}\end{pmatrix}b", 17)]
    [InlineData(@"\begin{ma\end{matrix}", 9, "matrix", @"\begin{matrix}\end{matrix}", 14)]
    public void AcceptsInOneEdit(string text, int caret, string name, string expected, int expectedCaret)
    {
        var context = LatexCompletion.Find(text, caret, 0, vocabulary);
        Assert.NotNull(context);
        var edit = LatexCompletion.Accept(text, caret, context, name);
        Assert.Equal(context.Start, edit.ReplaceStart);
        Assert.Equal(expected, text.Remove(edit.ReplaceStart, edit.ReplaceLength).Insert(edit.ReplaceStart, edit.Replacement));
        Assert.Equal(expectedCaret, edit.SelectionStart);
        Assert.Equal(0, edit.SelectionLength);
    }

    [Fact] // A3
    public void RejectsUnofferedName()
    {
        var context = LatexCompletion.Find(@"\al", 3, 0, vocabulary);
        Assert.NotNull(context);
        Assert.Throws<ArgumentException>("name", () => LatexCompletion.Accept(@"\al", 3, context, "beta"));
    }

    [Fact]
    public void ValidatesArguments()
    {
        const string text = @"\al";
        var context = LatexCompletion.Find(text, 3, 0, vocabulary);
        Assert.NotNull(context);
        Assert.Throws<ArgumentNullException>("macros", () => LatexVocabulary.Build(null!));
        Assert.Throws<ArgumentNullException>("text", () => LatexCompletion.Find(null!, 0, 0, vocabulary));
        Assert.Throws<ArgumentNullException>("vocabulary", () => LatexCompletion.Find(text, 3, 0, null!));
        Assert.Throws<ArgumentOutOfRangeException>("selectionStart", () => LatexCompletion.Find(text, -1, 0, vocabulary));
        Assert.Throws<ArgumentOutOfRangeException>("selectionStart", () => LatexCompletion.Find(text, 4, 0, vocabulary));
        Assert.Throws<ArgumentOutOfRangeException>("selectionLength", () => LatexCompletion.Find(text, 3, -1, vocabulary));
        Assert.Throws<ArgumentOutOfRangeException>("selectionLength", () => LatexCompletion.Find(text, 3, int.MaxValue, vocabulary));
        Assert.Throws<ArgumentNullException>("text", () => LatexCompletion.Accept(null!, 3, context, "alpha"));
        Assert.Throws<ArgumentNullException>("context", () => LatexCompletion.Accept(text, 3, null!, "alpha"));
        Assert.Throws<ArgumentNullException>("name", () => LatexCompletion.Accept(text, 3, context, null!));
        Assert.Throws<ArgumentOutOfRangeException>("caret", () => LatexCompletion.Accept(text, -1, context, "alpha"));
        Assert.Throws<ArgumentOutOfRangeException>("caret", () => LatexCompletion.Accept(text, 4, context, "alpha"));
    }

    [Fact] // A16 of 20261229-editor-text-comment
    public void OffersCompletionAfterPercentInText()
    {
        var context = LatexCompletion.Find(@"\text{%}\alp", 12, 0, vocabulary);
        Assert.NotNull(context);
        Assert.Equal(9, context.Start);
        Assert.Equal("alp", context.Prefix);
        Assert.Contains("alpha", context.Names);
    }

    [Fact] // A17 of 20261229-editor-text-comment
    public void RefusesCompletionAfterComment() => Assert.Null(LatexCompletion.Find(@"%\alp", 5, 0, vocabulary));
}
