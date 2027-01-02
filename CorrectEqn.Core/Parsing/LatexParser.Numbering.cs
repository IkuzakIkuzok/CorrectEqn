using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Numbering;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    internal const string TagCommand = @"\tag";

    private sealed class EquationNumber;

    private List<XElement> ReadLabel(string token, int position)
    {
        var label = RawGroup(token);
        if (label.Length == 0) throw Error(LatexErrorKind.MissingArgument, position, token);
        if (this.numberingRow is { } row)
        {
            if (row.Label is not null) throw Error(LatexErrorKind.MisplacedToken, position);
            row.Label = label;
            row.LabelPosition = position;
            this.labelRows.Add(row);
        }
        return [];
    }

    private void ReadNumberCommand(string token, Row? row)
    {
        var position = this.index;
        Take();
        if (this.mode != MathMode.Display || row is null) throw Error(LatexErrorKind.MisplacedToken, position);
        if (token == TagCommand)
        {
            if (row.Tag is not null || row.RejectTag) throw Error(LatexErrorKind.MisplacedToken, position);
            row.TagPosition = position;
            Peek(); // Process any root-position commands before looking for the star.
            this.index = LatexLexer.TagArgumentStart(this.source, this.index, this.limit, out row.TagStar);
            row.Tag = TagContent(token, row);
        }
        else row.Suppress = true;
    }

    private sealed class SymbolEscape(int position)
    {
        internal int Position { get; } = position;
    }

    // The whole argument is a single raw range for the editor, including its math.
    private List<XElement> TagContent(string token, Row row)
    {
        if (Peek() != "{") throw Error(LatexErrorKind.MissingArgument, detail: token);
        var start = this.index;
        Take();
        var content = new List<XElement>();
        var depth = 1;
        var text = new StringBuilder();

        void AddRun(XElement run, int position)
        {
            // Reuse the row boxing pass for both characters that Word hides on their own.
            if (run.Value is "&" or "#")
            {
                run.SetAttributeValue(LiteralRowSeparator, true);
                row.TagBoxPosition ??= position;
            }
            content.Add(run);
        }

        while (this.index < this.limit)
        {
            var textStart = this.index;
            var end = LatexLexer.TagTextEnd(this.source, textStart, this.limit, ref depth);
            ReadTagText(text, end);
            if (this.index == this.limit) break;
            if (text.Length > 0)
            {
                var run = Run(text.ToString());
                Properties(run).Add(E("nor"));
                AddRun(run, textStart);
                text.Clear();
            }
            if (this.source[this.index] == '}')
            {
                this.index++;
                recorder?.Raw(start, this.index);
                return content;
            }
            var open = this.index++;
            foreach (var run in TagMath(open))
                AddRun(run, run.Annotation<SymbolEscape>()?.Position ?? open);
        }
        throw Error(LatexErrorKind.UnbalancedGroup);
    }

    private void ReadTagText(StringBuilder text, int limit)
    {
        while (this.index < limit)
        {
            var c = this.source[this.index];
            if (c == '\\')
            {
                var end = LatexLexer.ControlSequenceEnd(this.source, this.index, limit);
                var command = this.source.Substring(this.index, end - this.index);
                if (command is @"\&" or @"\%" or @"\$" or @"\#" or @"\_" or @"\{" or @"\}")
                    text.Append(command[1]);
                else if (command == @"\textbackslash")
                {
                    text.Append('\\');
                    while (end < limit && this.source[end] == ' ') end++;
                    if (end + 1 < limit && this.source[end] == '{' && this.source[end + 1] == '}') end += 2;
                }
                else text.Append(command);
                this.index = end;
                continue;
            }
            this.index++;
            text.Append(c);
        }
    }

    private List<XElement> TagMath(int open)
    {
        var savedRecorder = recorder;
        var color = this.activeColor;
        recorder = null;
        this.activeColor = null;
        var math = Sequence(() => LatexLexer.EndsTagMath(Peek()));
        this.activeColor = color;
        recorder = savedRecorder;
        if (Peek() != "$") throw Error(LatexErrorKind.UnclosedDelimiter, open, "$");
        Take();
        if (math.Any(node => node.Name != M + "r" || node.Element(M + "t") is null))
            throw Error(LatexErrorKind.MisplacedToken, open);
        return math;
    }

    private XElement EquationArray(List<Row> rows, string? baseJc = null)
        => E("eqArr", baseJc is not null || rows.Any(Numbered)
            ? E("eqArrPr", baseJc is null ? null : Val("baseJc", baseJc), rows.Any(Numbered) ? Val("maxDist", "1") : null)
            : null, rows.Select(FinishRow));

    private static bool Numbered(Row row) => row.Tag is not null || (row.Automatic && !row.Suppress);

    private XElement FinishRow(Row row)
    {
        var result = E("e", row.Content);
        if (!Numbered(row)) return result;
        string? bookmarkName = null;
        if (row.Label is not null && !EquationLabels.TryGetBookmarkName(row.Label, out bookmarkName))
            throw Error(LatexErrorKind.LabelTooLong, row.LabelPosition, row.Label);
        var numberStart = result.Elements().Count();
        result.Add(Run("#"));
        if (row.Tag is not null)
        {
            // A REF field to a bookmark holding a box draws a math zone in the body text.
            if (bookmarkName is not null && row.TagBoxPosition is { } boxed) throw Error(LatexErrorKind.MisplacedToken, boxed);
            var number = row.Tag.Count == 0 && row.TagStar ? [Run("")] : row.Tag;
            if (!row.TagStar) result.Add(Run("("));
            if (bookmarkName is null) result.Add(number);
            else
                result.Add(new XElement(W + "bookmarkStart", new XAttribute(W + "name", bookmarkName)),
                    number, new XElement(W + "bookmarkEnd"));
            if (!row.TagStar) result.Add(Run(")"));
        }
        else
        {
            result.Add(
                Run("("),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "begin"))),
                E("r", new XElement(W + "instrText",
                    new XAttribute(XNamespace.Xml + "space", "preserve"), EquationFieldCodes.Sequence)),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "separate"))),
                Run("1"),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "end"))),
                Run(")"));
        }
        if (bookmarkName is not null && row.Tag is null)
        {
            result.Elements().First(element => (string?)element.Element(W + "fldChar")?.Attribute(W + "fldCharType") == "begin")
                .AddBeforeSelf(new XElement(W + "bookmarkStart", new XAttribute(W + "name", bookmarkName)));
            result.Elements().First(element => (string?)element.Element(W + "fldChar")?.Attribute(W + "fldCharType") == "end")
                .AddAfterSelf(new XElement(W + "bookmarkEnd"));
        }
        foreach (var number in result.Elements().Skip(numberStart)) number.AddAnnotation(new EquationNumber());
        return result;
    }

    private void FinishLabels(List<XElement> result)
    {
        var labels = new HashSet<string>(StringComparer.Ordinal);
        foreach (var labeled in this.labelRows.OrderBy(item => item.LabelPosition))
        {
            if (!Numbered(labeled)) continue;
            if (!labels.Add(labeled.Label!)) throw Error(LatexErrorKind.DuplicateLabel, labeled.LabelPosition, labeled.Label);
        }
        var bookmarkId = 0;
        foreach (var start in result.SelectMany(element => element.DescendantsAndSelf(W + "bookmarkStart")))
        {
            var end = start.ElementsAfterSelf(W + "bookmarkEnd").First();
            start.SetAttributeValue(W + "id", bookmarkId);
            end.SetAttributeValue(W + "id", bookmarkId++);
        }
    }
}
