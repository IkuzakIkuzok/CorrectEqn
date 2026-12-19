using CorrectEqn.Core.Numbering;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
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
        if (token == @"\tag")
        {
            if (row.Tag is not null) throw Error(LatexErrorKind.MisplacedToken, position);
            var star = Peek() == "*";
            if (star) Take();
            var tag = RawGroup(token);
            row.TagStar = star;
            row.Tag = star ? tag : "(" + tag + ")";
        }
        else row.Suppress = true;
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
            if (bookmarkName is null) result.Add(Run(row.Tag));
            else
            {
                if (!row.TagStar) result.Add(Run("("));
                result.Add(new XElement(W + "bookmarkStart", new XAttribute(W + "name", bookmarkName)),
                    Run(row.TagStar ? row.Tag : row.Tag.Substring(1, row.Tag.Length - 2)), new XElement(W + "bookmarkEnd"));
                if (!row.TagStar) result.Add(Run(")"));
            }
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
