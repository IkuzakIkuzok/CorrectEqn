using CorrectEqn.Core.Numbering;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Writing;

public static partial class OmmlLatexWriter
{
    // Only direct children of a numbered display row can carry a number. Keep the
    // field boundaries and bookmark positions for the final round-trip comparison.
    private static void NormalizeNumbering(XElement row, HashSet<XElement> markup)
    {
        foreach (var item in row.Elements().ToList())
        {
            if (item.Name == W + "bookmarkStart" || item.Name == W + "bookmarkEnd")
            {
                item.Attribute(W + "id")?.Remove();
                markup.Add(item);
                continue;
            }
            if (item.Name != M + "r" || item.Element(W + "fldChar") is not { } field || markup.Contains(field)) continue;

            void Marker(XElement run, string type)
            {
                var marker = run.Element(W + "fldChar");
                if (run.Name != M + "r" || marker is null || (string?)marker.Attribute(W + "fldCharType") != type)
                    throw Unsupported(field);
                run.Elements(M + "rPr").Remove();
                markup.Add(marker);
            }

            Marker(item, "begin");
            if (item.NextNode is not XElement instruction || instruction.Name != M + "r"
                || (instruction.Element(W + "instrText") ?? instruction.Element(M + "t")) is not { } code
                || code.Value != EquationFieldCodes.Sequence || instruction.NextNode is not XElement separate)
                throw Unsupported(field);
            instruction.Elements(M + "rPr").Remove();
            code.Name = M + "t";
            Marker(separate, "separate");
            while (separate.NextNode is XElement result && result.Name == M + "r" && result.Element(M + "t") is { } text)
            {
                if (text.HasElements || result.Elements().Any(e => e != text && e.Name != M + "rPr" && e.Name != W + "rPr"))
                    throw Unsupported(field);
                result.Remove();
            }
            if (separate.NextNode is not XElement end) throw Unsupported(field);
            Marker(end, "end");
        }
    }

    private static bool IsNormalText(XElement item) => item.Element(M + "rPr")?.Element(M + "nor") is not null;

    private static bool IsMarkup(XElement item) =>
        item.Name == W + "bookmarkStart" || item.Name == W + "bookmarkEnd" || item.Element(W + "fldChar") is not null;

    // Word takes the first # in a math run directly in the row as the number separator. After
    // normalization the # and any opening parenthesis share a run with ordinary row text.
    // A bookmark around "(A)" preserves the star in \tag*{(A)}.
    private static string ReadNumber(List<XElement> content, bool automatic, Style style)
    {
        var index = content.FindIndex(item => item.Name == M + "r" && item.Element(M + "t") is { } text
            && !IsNormalText(item) && text.Value.IndexOf('#') >= 0);
        if (index < 0)
        {
            if (content.FirstOrDefault(IsMarkup) is { } mark) throw Unsupported(mark.Element(W + "fldChar") ?? mark);
            return automatic ? @"\notag" : "";
        }

        var separator = content[index];
        var value = separator.Value;
        var hash = value.IndexOf('#');
        var tail = content.GetRange(index + 1, content.Count - index - 1);
        content.RemoveRange(index, content.Count - index);
        // The parts keep the run's properties: Word merges the separator into text with the same font.
        if (hash > 0) content.Add(PartOf(separator, value.Substring(0, hash)));
        if (hash + 1 < value.Length) tail.Insert(0, PartOf(separator, value.Substring(hash + 1)));

        var parenthesized = StripNumberParentheses(tail);

        var label = "";
        if (tail.Count > 0 && tail[0].Name == W + "bookmarkStart")
        {
            var first = tail[0];
            var name = (string?)first.Attribute(W + "name") ?? "";
            if (EquationLabels.LabelOf(name) is not { } decoded || tail.Count < 2 || tail.Last().Name != W + "bookmarkEnd")
                throw Unsupported(first);
            label = @"\label" + Braces(decoded);
            tail.RemoveAt(tail.Count - 1);
            tail.RemoveAt(0);
        }
        if (tail.Count > 0 && tail[0].Element(W + "fldChar") is { } field)
        {
            // begin, instruction, separate, end (the displayed result has gone).
            if (!parenthesized || tail.Count != 4) throw Unsupported(field);
            return label;
        }
        if (tail.FirstOrDefault(IsMarkup) is { } other) throw Unsupported(other.Element(W + "fldChar") ?? other);
        return (parenthesized ? @"\tag" : @"\tag*") + Braces(NumberText(tail, style)) + label;
    }

    private static bool StripNumberParentheses(List<XElement> number)
    {
        if (number.Count == 0) return false;
        var first = number[0];
        var last = number.Last();
        if (first.Name != M + "r" || IsNormalText(first) || !first.Value.StartsWith("(", StringComparison.Ordinal)
            || last.Name != M + "r" || IsNormalText(last) || !last.Value.EndsWith(")", StringComparison.Ordinal))
            return false;

        // Work on copies so the normalized equation remains intact for the reconversion check.
        var open = new XElement(first);
        var close = first == last ? open : new XElement(last);
        Child(open, "t").Value = open.Value.Substring(1);
        Child(close, "t").Value = close.Value.Substring(0, close.Value.Length - 1);
        number[0] = open;
        number[number.Count - 1] = close;
        number.RemoveAll(item => item.Name == M + "r" && item.Element(M + "t")?.Value.Length == 0
            && !IsNormalText(item) && item.Element(W + "rPr") is null);
        return true;
    }

    // Normal text keeps the escapes of \text; math runs are written between $ signs.
    private static string NumberText(List<XElement> items, Style style)
    {
        var result = new StringBuilder();
        var math = new List<XElement>();
        void FlushMath()
        {
            if (math.Count == 0) return;
            result.Append('$').Append(Sequence(math, style)).Append('$');
            math.Clear();
        }
        foreach (var item in items)
        {
            var run = item;
            if (item.Name == M + "box" && item.Element(M + "e")?.Elements().FirstOrDefault() is { } inner
                && !inner.ElementsAfterSelf().Any() && inner.Name == M + "r" && inner.Value is "&" or "#")
                run = new XElement(inner);
            if (run.Name != M + "r") throw Unsupported(item);
            if (IsNormalText(run) && run.Element(W + "rPr") is null)
            {
                FlushMath();
                result.Append(EscapeText(run.Value));
            }
            else math.Add(run);
        }
        FlushMath();
        return result.ToString();
    }
}
