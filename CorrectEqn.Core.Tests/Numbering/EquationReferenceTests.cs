using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using System;
using System.Linq;
using System.Xml.Linq;
using Xunit;

namespace CorrectEqn.Core.Tests.Numbering;

public sealed class EquationReferenceTests
{
    [Theory]
    [InlineData("eq:a", true)]
    [InlineData("式1", true)]
    [InlineData(" a b ", true)]
    [InlineData("a{b", false)]
    [InlineData("a}b", false)]
    [InlineData("", false)]
    [InlineData("a\uFFFCb", false)]
    public void ChecksWhetherLabelCanBeReferenced(string label, bool expected)
        => Assert.Equal(expected, EquationLabels.IsReferable(label));

    [Fact]
    public void ReferableRejectsNull()
        => Assert.Throws<ArgumentNullException>(() => EquationLabels.IsReferable(null!));

    [Theory]
    [InlineData("eq:a", EquationReferenceStyle.Number, @"\ref{eq:a}")]
    [InlineData("eq:a", EquationReferenceStyle.Page, @"\pageref{eq:a}")]
    [InlineData("", EquationReferenceStyle.Page, @"\pageref{}")]
    [InlineData("式1", EquationReferenceStyle.Parenthesized, @"\eqref{式1}")]
    [InlineData("", EquationReferenceStyle.Number, @"\ref{}")]
    [InlineData(" a{b}\\c ", EquationReferenceStyle.Parenthesized, @"\eqref{ a{b}\c }")]
    public void FormatsReferenceWithoutChangingLabel(string label, EquationReferenceStyle style, string expected)
        => Assert.Equal(expected, EquationReference.Format(label, style));

    [Fact]
    public void FormatRejectsNullLabel()
        => Assert.Throws<ArgumentNullException>(() => EquationReference.Format(null!, EquationReferenceStyle.Number));

    [Theory]
    [InlineData(int.MaxValue)]
    [InlineData(-1)]
    public void FormatRejectsUndefinedStyle(int style)
        => Assert.Throws<ArgumentOutOfRangeException>(() => EquationReference.Format("a", (EquationReferenceStyle)style));

    [Theory]
    [InlineData("eq:a", EquationReferenceStyle.Number)]
    [InlineData("eq:a", EquationReferenceStyle.Parenthesized)]
    [InlineData("式1", EquationReferenceStyle.Number)]
    [InlineData("式1", EquationReferenceStyle.Parenthesized)]
    public void FormattedReferenceRoundTrips(string label, EquationReferenceStyle style)
    {
        var reference = EquationReference.TryRead(EquationReference.Format(label, style));
        Assert.NotNull(reference);
        Assert.Equal(label, reference.Label);
        Assert.Equal(style, reference.Style);
    }

    private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
    private static readonly XNamespace M = "http://schemas.openxmlformats.org/officeDocument/2006/math";
    private static XElement Convert(string source, MathMode mode = MathMode.Display) => OmmlConverter.Convert(new LatexInput(source, mode));
    private static string Name(string label)
    {
        Assert.True(EquationLabels.TryGetBookmarkName(label, out var name));
        return name!;
    }

    [Theory]
    [InlineData("eq:energy", "CEq_eq_cenergy")]
    [InlineData("eq:navier-stokes", "CEq_eq_cnavier_hstokes")]
    [InlineData("eq:E_field", "CEq_eq_c_ke_ufield")]
    [InlineData("a.b", "CEq_a_db")]
    [InlineData("式1", "CEq__x5f0f1")]
    [InlineData("a b", "CEq_a_x0020b")]
    [InlineData("𝑥", "CEq__xd835_xdc65")]
    public void EncodingIsReversibleAndCaseInsensitive(string label, string expected)
    {
        Assert.Equal(expected, Name(label));
        Assert.Equal(label, EquationLabels.LabelOf(expected));
        Assert.Equal(label, EquationLabels.LabelOf(expected.ToUpperInvariant()));
    }

    [Theory]
    [InlineData(36, "", true)]
    [InlineData(37, "", false)]
    [InlineData(34, ":", true)]
    [InlineData(35, ":", false)]
    [InlineData(0, "", false)]
    public void EncodingLimit(int count, string suffix, bool valid)
    {
        var label = new string('a', count) + suffix;
        Assert.Equal(valid, EquationLabels.TryGetBookmarkName(label, out var name));
        if (!valid) { Assert.Null(name); return; }
        Assert.Equal(40, name!.Length);
        Assert.Equal(label, EquationLabels.LabelOf(name));
        Assert.Equal(label, EquationLabels.LabelOf(name.ToUpperInvariant()));
    }

    [Theory]
    [InlineData("eq_cenergy")]
    [InlineData("CEq_")]
    [InlineData("CEq_a_z")]
    [InlineData("CEq_a_x12")]
    [InlineData("CEq_a_k1")]
    [InlineData("CEq_a_k")]
    [InlineData("CEq_a_x0061")]
    [InlineData("CEq_a_x0041")]
    [InlineData("CEq_a_x0031")]
    [InlineData("CEq_a_x003a")]
    [InlineData("CEq_a_x002d")]
    [InlineData("CEq_a_x002e")]
    [InlineData("CEq_a_x005f")]
    [InlineData("CEq_a-b")]
    [InlineData("CEq_a_")]
    [InlineData("CEq_é")]
    public void RejectsNoncanonicalNames(string name) => Assert.Null(EquationLabels.LabelOf(name));

    [Fact]
    public void NullArgumentsAreRejected()
    {
        Assert.Throws<ArgumentNullException>(() => EquationLabels.TryGetBookmarkName(null!, out _));
        Assert.Throws<ArgumentNullException>(() => EquationLabels.LabelOf(null!));
        Assert.Throws<ArgumentNullException>(() => EquationLabels.Of(null!));
        Assert.Throws<ArgumentNullException>(() => EquationReference.TryRead(null!));
        Assert.Throws<ArgumentNullException>(() => EquationReference.Find(null!, 0));
    }

    private static void Bookmark(XElement paragraph, string label, string id, bool automatic = true)
    {
        var start = Assert.Single(paragraph.Descendants(W + "bookmarkStart"), e => (string?)e.Attribute(W + "name") == Name(label));
        Assert.Equal(id, (string?)start.Attribute(W + "id"));
        var end = start.ElementsAfterSelf(W + "bookmarkEnd").First();
        Assert.Equal(id, (string?)end.Attribute(W + "id"));
        Assert.Equal(M + "e", start.Parent!.Name);
        if (automatic)
        {
            Assert.Equal("begin", (string?)((XElement)start.NextNode!).Element(W + "fldChar")?.Attribute(W + "fldCharType"));
            Assert.Equal("end", (string?)((XElement)end.PreviousNode!).Element(W + "fldChar")?.Attribute(W + "fldCharType"));
        }
        Assert.Empty(start.Descendants());
        Assert.Empty(end.Descendants());
    }

    [Fact]
    public void AutomaticNumberBookmark()
    {
        var xml = Convert(@"\begin{equation}a\label{eq:a}\end{equation}");
        Bookmark(xml, "eq:a", "0");
        Assert.Equal(["eq:a"], EquationLabels.Of(xml));
        var plain = Convert(@"\begin{equation}a\end{equation}");
        xml.Descendants(W + "bookmarkStart").Remove();
        xml.Descendants(W + "bookmarkEnd").Remove();
        Assert.True(XNode.DeepEquals(plain, xml));
    }

    [Fact]
    public void AlignBookmarksSkipSuppressedRows()
    {
        var xml = Convert(@"\begin{align}a\label{x}\\b\notag\label{y}\\c\label{z}\end{align}");
        Bookmark(xml, "x", "0"); Bookmark(xml, "z", "1");
        Assert.Equal(["x", "z"], EquationLabels.Of(xml));
        Assert.Empty(xml.Descendants(M + "eqArr").Single().Elements(M + "e").ElementAt(1).Descendants(W + "bookmarkStart"));
    }

    [Theory]
    [InlineData(@"a\tag{1.2}\label{t}", "t", "1.2", false)]
    [InlineData(@"a\tag*{★}\label{s}", "s", "★", true)]
    public void TagsBookmarkOnlyTheirText(string source, string label, string tag, bool star)
    {
        var xml = Convert(source);
        Bookmark(xml, label, "0", false);
        var start = xml.Descendants(W + "bookmarkStart").Single();
        var run = (XElement)start.NextNode!;
        Assert.Equal(tag, run.Element(M + "t")!.Value);
        Assert.Equal(W + "bookmarkEnd", ((XElement)run.NextNode!).Name);
        Assert.Equal(star ? new[] { "a", "#", tag } : ["a", "#", "(", tag, ")"], xml.Descendants(M + "t").Select(t => t.Value));
    }

    [Theory]
    [InlineData(@"\begin{aligned}a&=b\label{n}\\&=c\end{aligned}")]
    [InlineData(@"\begin{cases}a\label{n}&b\end{cases}")]
    [InlineData(@"\begin{matrix}a\label{n}\end{matrix}")]
    [InlineData(@"{a\label{n}}")]
    [InlineData(@"\text{a\label{n}}")]
    public void NestedLabelsBelongToNumberingRow(string content)
    {
        var xml = Convert(@"\begin{equation}" + content + @"\end{equation}");
        Bookmark(xml, "n", "0");
        Assert.Single(xml.Descendants(W + "bookmarkStart"));
    }

    [Fact]
    public void EveryReturnedLabelHasItsBookmarkName()
    {
        var longest = new string('a', 36);
        var xml = Convert(@"\begin{align}a\label{eq:a}\\b\label{X.y-z_1}\\c\label{" + longest + @"}\end{align}");
        var names = xml.Descendants(W + "bookmarkStart").Select(start => (string)start.Attribute(W + "name")!).ToList();
        var labels = EquationLabels.Of(xml);
        Assert.Equal(["eq:a", "X.y-z_1", longest], labels);
        for (var i = 0; i < labels.Count; i++)
        {
            Assert.True(EquationLabels.TryGetBookmarkName(labels[i], out var name));
            Assert.Equal(names[i], name, StringComparer.OrdinalIgnoreCase);
        }
    }

    [Theory]
    [InlineData(@"\begin{equation*}a\label{x}\end{equation*}", MathMode.Display)]
    [InlineData(@"a\label{x}", MathMode.Display)]
    [InlineData(@"a\label{x}", MathMode.Inline)]
    [InlineData(@"\begin{equation*}a\label{aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}\end{equation*}", MathMode.Display)]
    public void UnnumberedLabelsAreIgnored(string source, MathMode mode)
    {
        var xml = Convert(source, mode);
        Assert.Empty(xml.Descendants(W + "bookmarkStart"));
        Assert.Empty(EquationLabels.Of(xml));
    }

    [Theory]
    [InlineData(@"\begin{equation}a\label{}\end{equation}", MathMode.Display, LatexErrorKind.MissingArgument, @"\label")]
    [InlineData(@"a\label{}", MathMode.Inline, LatexErrorKind.MissingArgument, @"\label")]
    [InlineData(@"\begin{equation}a\label{x}\label{y}\end{equation}", MathMode.Display, LatexErrorKind.MisplacedToken, null)]
    [InlineData(@"\begin{align}a\label{x}\\b\label{x}\end{align}", MathMode.Display, LatexErrorKind.DuplicateLabel, "x")]
    [InlineData(@"\begin{equation}a\label{aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}\end{equation}", MathMode.Display, LatexErrorKind.LabelTooLong, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")]
    public void LabelErrors(string source, MathMode mode, LatexErrorKind kind, string? detail)
    {
        var error = Assert.Throws<LatexConversionException>(() => Convert(source, mode));
        Assert.Equal(kind, error.Kind);
        Assert.Equal(detail, error.Detail);
        Assert.Equal(source.LastIndexOf(@"\label", StringComparison.Ordinal), error.Position);
    }

    [Fact]
    public void ExpandedApproximateAndColoredLabels()
    {
        var macros = LatexMacros.Parse(@"\newcommand\lbl[1]{\label{eq:#1}}");
        var expanded = OmmlConverter.Convert(new LatexInput(@"\begin{equation}a\lbl{b}\end{equation}", MathMode.Display), macros);
        Bookmark(expanded, "eq:b", "0");
        var colored = Convert(@"\color{red}\begin{equation}a\label{x}\end{equation}");
        Bookmark(colored, "x", "0");
        var approximate = OmmlConverter.ConvertApproximately(new LatexInput(@"\begin{equation}a\lhd b\label{x}\end{equation}", MathMode.Display), LatexMacros.Empty).Paragraph;
        Bookmark(approximate, "x", "0");
        Assert.Equal(["x"], EquationLabels.Of(approximate));
    }

    [Fact]
    public void OnlyRecognizedBookmarksAreListed()
    {
        var xml = new XElement(W + "p", new[] { "CEq_eq_ca", "UserMark", "CEq_a_z" }.Select(name => new XElement(W + "bookmarkStart", new XAttribute(W + "name", name))));
        Assert.Equal(["eq:a"], EquationLabels.Of(xml));
    }

    [Theory]
    [InlineData(@"\ref{eq:a}", "eq:a", EquationReferenceStyle.Number)]
    [InlineData(@" \eqref{式1} ", "式1", EquationReferenceStyle.Parenthesized)]
    [InlineData(@"\ref{ a }", " a ", EquationReferenceStyle.Number)]
    [InlineData(@"\pageref{eq:a}", "eq:a", EquationReferenceStyle.Page)]
    [InlineData(@" \pageref{ a } ", " a ", EquationReferenceStyle.Page)]
    public void ReadsReference(string text, string label, EquationReferenceStyle style)
    {
        var reference = EquationReference.TryRead(text);
        Assert.NotNull(reference);
        Assert.Equal(label, reference.Label);
        Assert.Equal(style, reference.Style);
    }

    [Theory]
    [InlineData(@"\ref{}")]
    [InlineData(@"\ref{a}b")]
    [InlineData(@"$\ref{a}$")]
    [InlineData(@"\ref a")]
    [InlineData(@"\refx{a}")]
    [InlineData(@"\ref{a{b}}")]
    [InlineData(@"\eqref{a")]
    [InlineData(@"\pageref{}")]
    [InlineData(@"\pageref{a}b")]
    [InlineData(@"$\pageref{a}$")]
    [InlineData(@"\pageref a")]
    [InlineData(@"\pagerefx{a}")]
    [InlineData(@"\Pageref{a}")]
    [InlineData(@"\pageref{a{b}}")]
    [InlineData(@"\pageref{a" + "\uFFFC" + "b}")]
    [InlineData("\\ref{a\ufffcb}")]
    public void RejectsInvalidReference(string text) => Assert.Null(EquationReference.TryRead(text));

    [Fact]
    public void FindsPageReferenceAtEveryCaretBoundary()
    {
        var text = @"see \pageref{eq:a} here";
        for (var caret = 0; caret <= text.Length; caret++)
            Assert.Equal(caret is >= 5 and <= 18 ? ((int, int)?)(4, 18) : null, EquationReference.Find(text, caret));
    }

    [Fact]
    public void FindsReferenceAtEveryCaretBoundary()
    {
        var text = @"式\eqref{a}より";
        for (var caret = 0; caret <= text.Length; caret++)
            Assert.Equal(caret is >= 2 and <= 10 ? ((int, int)?)(1, 10) : null, EquationReference.Find(text, caret));
        Assert.Null(EquationReference.Find(@"\\ref{a}", 5));
        Assert.Null(EquationReference.Find("\\ref{a\ufffcb}", 3));
        Assert.Throws<ArgumentOutOfRangeException>(() => EquationReference.Find(text, -1));
        Assert.Throws<ArgumentOutOfRangeException>(() => EquationReference.Find(text, text.Length + 1));
    }
}
