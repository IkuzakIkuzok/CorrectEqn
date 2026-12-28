using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System.Linq;
using Xunit;
using static CorrectEqn.Core.Editor.HighlightKind;

namespace CorrectEqn.Core.Tests.Editor;

public sealed class EditorTextCommentTests
{
    private static readonly LatexMacros RedefinedText = LatexMacros.Parse(@"\renewcommand{\text}[1]{(#1)}");

    private static void CheckHighlight(string text, params (HighlightKind Kind, int Start, int Length)[] expected) =>
        Assert.Equal(expected, LatexHighlight.Scan(text).Select(span => (span.Kind, span.Start, span.Length)));

    [Theory] // A1, A4, A31-A33
    [InlineData(@"\text{a%b}x", 5)]
    [InlineData("\\text{a%b\n%c", 5)]
    [InlineData(@"\tag{a%b}x", 4)]
    [InlineData(@"\tag*{a%b}x", 4)]
    [InlineData(@"\label{a%b}x", 6)]
    public void PercentInTextHasNoHighlight(string text, int length) => CheckHighlight(text, (Command, 0, length));

    [Theory] // A2, A3, A8, A37, A38
    [InlineData(@"\text{a%b}x%c", 0, 5, 11, 2)]
    [InlineData("\\text %c\n{a%b}x", 0, 5, 6, 2)]
    [InlineData(@"\textcolor{red}{a%b}x", 0, 10, 17, 4)]
    [InlineData(@"a\%b%c", 1, 2, 4, 2)]
    [InlineData(@"a\\%c", 1, 2, 3, 2)]
    public void HighlightsOnlyTheCommentOutsideText(string text, int start, int length, int comment, int count) =>
        CheckHighlight(text, (Command, start, length), (Comment, comment, count));

    [Fact] // A5
    public void TagInsideTextDoesNotStartMath() => CheckHighlight(@"\text{\tag{$a%b$}}x",
        (Command, 0, 5), (Command, 6, 4), (Syntax, 11, 1), (Syntax, 15, 1));

    [Theory] // A6, A7
    [InlineData("\\tag{$a%b$}\nx", 5, 7, 4)]
    [InlineData(@"\tag{{$a%$}}x", 6, 8, 5)]
    public void TagMathAllowsCommentsAtAnyDepth(string text, int dollar, int comment, int length) =>
        CheckHighlight(text, (Command, 0, 4), (Syntax, dollar, 1), (Comment, comment, length));

    [Fact] // A9
    public void CommentCannotOpenText() => CheckHighlight("%\\text{a\n%b}", (Comment, 0, 8), (Comment, 9, 3));

    [Fact] // A34
    public void TagTextResumesAfterMath() => CheckHighlight(@"\tag{a$b$%c}x",
        (Command, 0, 4), (Syntax, 6, 1), (Syntax, 8, 1));

    [Fact] // A35
    public void TagMathCanContainText() => CheckHighlight(@"\tag{$\text{%}$}x",
        (Command, 0, 4), (Syntax, 5, 1), (Command, 6, 5), (Syntax, 14, 1));

    [Fact] // A40
    public void CarriageReturnEndsHighlightComment() => CheckHighlight("%a\r%b", (Comment, 0, 2), (Comment, 3, 2));

    [Theory] // A10, A11, A36, A39
    [InlineData(@"\text|{a%b}x", 5, 9)]
    [InlineData(@"\text{a%b|}x", 5, 9)]
    [InlineData(@"\left(\text{%}|\right)", 11, 13)]
    [InlineData("\\text{\\left%\n(x|)}", 13, 15)]
    [InlineData(@"\%(|)", 2, 3)]
    public void MatchesBracketsAroundLiteralPercent(string marked, int open, int close)
    {
        var caret = marked.IndexOf('|');
        var pair = BracketMatch.Find(marked.Remove(caret, 1), caret);
        Assert.NotNull(pair);
        Assert.Equal((open, 1, close, 1), (pair.OpenStart, pair.OpenLength, pair.CloseStart, pair.CloseLength));
    }

    private static void CheckEdit(BraceEdit? edit, int start, string replacement, int caret)
    {
        Assert.NotNull(edit);
        Assert.Equal((start, 0, replacement, caret, 0),
            (edit.ReplaceStart, edit.ReplaceLength, edit.Replacement, edit.SelectionStart, edit.SelectionLength));
    }

    [Fact] // A12
    public void CompletesEnvironmentAfterText() =>
        CheckEdit(BraceCompletion.Apply(@"\text{%}\begin{matrix", 21, 0, '}'), 21, @"}\end{matrix}", 22);

    [Fact] // A13
    public void IgnoresEnvironmentInComment() => Assert.Null(BraceCompletion.Apply(@"%\begin{matrix", 14, 0, '}'));

    [Theory] // A14, A15
    [InlineData(@"\text{%}\begin{matrix}\end{matrix}", 22, "\n  \n", 25)]
    [InlineData(@"%\begin{matrix}\end{matrix}", 15, "\n", 16)]
    public void IndentsOnlyOutsideComments(string text, int start, string replacement, int caret) =>
        CheckEdit(EditorIndent.Enter(text, start, 0), start, replacement, caret);

    [Fact] // A16
    public void OffersCompletionAfterText()
    {
        var context = LatexCompletion.Find(@"\text{%}\alp", 12, 0, LatexVocabulary.Build(LatexMacros.Empty));
        Assert.NotNull(context);
        Assert.Equal(9, context.Start);
        Assert.Equal("alp", context.Prefix);
        Assert.Contains("alpha", context.Names);
    }

    [Fact] // A17
    public void RefusesCompletionInsideComment() =>
        Assert.Null(LatexCompletion.Find(@"%\alp", 5, 0, LatexVocabulary.Build(LatexMacros.Empty)));

    private static LatexFindOptions Structure(LatexMacros macros) => new(LatexFindMode.Structure, true, false, macros);

    [Theory] // A18-A20
    [InlineData(@"\text{%}x", @"\text{%}", 8)]
    [InlineData(@"\text{a%b}x", @"\text{a%b}", 10)]
    [InlineData(@"x^{\text{%}}+y", @"x^{\text{%}}", 12)]
    public void StructureMatchIncludesClosingBraces(string text, string find, int length)
    {
        var result = LatexFind.Find(text, find, Structure(LatexMacros.Empty));
        Assert.Equal(LatexFindFailure.None, result.Failure);
        var match = Assert.Single(result.Matches);
        Assert.Equal((0, length), (match.Start, match.Length));
    }

    [Theory] // A21, A26
    [InlineData("x%c\n+y", "x+y", false)]
    [InlineData("\\text{a%b}\n}", "\\text{a%b}\n}", true)]
    public void StructureMatchCannotCrossComment(string text, string find, bool redefined)
    {
        var result = LatexFind.Find(text, find, Structure(redefined ? RedefinedText : LatexMacros.Empty));
        Assert.Equal(LatexFindFailure.None, result.Failure);
        Assert.Empty(result.Matches);
    }

    [Theory] // A22, A23, A28
    [InlineData(@"\text{%}", false, @"{\text{%}}")]
    [InlineData(@"{\text{%}}", false, @"{\text{%}}")]
    [InlineData("{\\text{%}\n}}", true, "{\\text{%}\n}}")]
    public void ScriptReplacementHasOneGroup(string replacement, bool redefined, string expected)
    {
        var result = LatexFind.ReplaceAll("x^a", "a", replacement, Structure(redefined ? RedefinedText : LatexMacros.Empty));
        Assert.Equal(LatexFindFailure.None, result.Failure);
        Assert.Equal((1, 0), (result.Replaced, result.Skipped));
        Assert.Equal((2, 1), (result.Edit.Start, result.Edit.Length));
        Assert.Equal(expected, result.EditText);
    }

    [Theory] // A24, A27
    [InlineData(@"\begin{matrx}\text{%}a\end{matrx}", false, 27, @"\begin{matrix}\text{%}a\end{matrix}")]
    [InlineData("\\begin{matrx}a\\end{matrx}\\text{%\\end{matrx}\n}", true, 19,
        "\\begin{matrix}a\\end{matrix}\\text{%\\end{matrx}\n}")]
    public void CorrectsEnvironmentNamesOutsideComments(string text, bool redefined, int end, string expected)
    {
        var correction = EquationSource.Read(text, () => false, redefined ? RedefinedText : LatexMacros.Empty).Correction;
        Assert.NotNull(correction);
        Assert.Equal("matrx", correction.Original);
        Assert.Equal("matrix", correction.Replacement);
        Assert.Equal([7, end], correction.Positions);
        Assert.Equal(expected, correction.Text);
    }

    [Fact] // A25
    public void ExtraEndAfterLiteralPercentPreventsCorrection() =>
        Assert.Null(EquationSource.Read("\\begin{matrx}a\\end{matrx}\\text{%\\end{matrx}\n}", () => false, LatexMacros.Empty).Correction);
}
