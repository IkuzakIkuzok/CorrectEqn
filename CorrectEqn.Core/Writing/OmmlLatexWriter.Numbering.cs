using CorrectEqn.Core.Numbering;
using System.Collections.Generic;
using System.Linq;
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

    // After normalization the # and any opening parenthesis share a run with
    // ordinary row text. A bookmark around "(A)" preserves the star in \tag*{(A)}.
    private static string ReadNumber(List<XElement> content, bool automatic)
    {
        var mark = content.FindIndex(item => item.Name == W + "bookmarkStart" || item.Name == W + "bookmarkEnd"
            || item.Element(W + "fldChar") is not null);
        var index = (mark < 0 ? content.Count : mark) - 1;
        var run = index >= 0 ? content[index] : null;
        var hash = run?.Name == M + "r" && run.Elements().Count() == 1 ? run.Value.LastIndexOf('#') : -1;
        if (hash < 0)
        {
            if (mark >= 0) throw Unsupported(content[mark].Element(W + "fldChar") ?? content[mark]);
            return automatic ? @"\notag" : "";
        }

        var value = run!.Value;
        var tag = value.Substring(hash + 1);
        var tail = content.GetRange(index + 1, content.Count - index - 1);
        content.RemoveRange(index, content.Count - index);
        if (hash > 0) content.Add(Run(value.Substring(0, hash)));

        if (tail.Count == 0)
        {
            return tag.Length >= 2 && tag[0] == '(' && tag[tag.Length - 1] == ')'
                ? @"\tag" + Braces(tag.Substring(1, tag.Length - 2)) : @"\tag*" + Braces(tag);
        }

        var first = tail[0];
        var last = tail.Last();
        var parenthesized = tag == "(" && last.Name == M + "r" && last.Value == ")";
        if (parenthesized) tail.RemoveAt(tail.Count - 1);
        else if (tag.Length != 0) throw Unsupported(first.Element(W + "fldChar") ?? first);

        var label = "";
        if (first.Name == W + "bookmarkStart")
        {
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
        if (label.Length == 0 || tail.Count > 1 || tail.Count == 1 && tail[0].Name != M + "r")
            throw Unsupported(first);
        return (parenthesized ? @"\tag" : @"\tag*") + Braces(tail.Count == 0 ? "" : tail[0].Value) + label;
    }
}
