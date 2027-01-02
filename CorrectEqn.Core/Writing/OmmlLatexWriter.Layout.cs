using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Writing;

public static partial class OmmlLatexWriter
{
    private static bool IsArrow(XElement node) => node.Name == M + "groupChr"
        && Property(node, "pos") == Property(node, "vertJc") && Property(node, "chr") is "→" or "←";

    private static XElement? SingleBaseChild(XElement node) =>
        node.Element(M + "e")?.Elements().ToList() is { Count: 1 } children ? children[0] : null;

    // Only the two-row label of \xrightarrow[below]{above} distinguishes it from an ordinary \underset.
    private static bool IsArrowPart(XElement node) => IsArrow(node)
        || node.Name == M + "limLow" && SingleBaseChild(node) is { } arrow && IsArrow(arrow)
            && arrow.Element(M + "e")?.Element(M + "eqArr") is not null;

    private static bool IsScript(XElement node) => node.Name.LocalName is "sSub" or "sSup" or "sSubSup";

    private static bool IsRelationPart(XElement node)
    {
        if (node.Name == M + "box") return Size(node) is null;
        if (!IsScript(node)) return IsArrowPart(node);

        if (SingleBaseChild(node) is not { } basis || !IsArrowPart(basis)
            || basis.Descendants(M + "r").FirstOrDefault() is not { } run) return false;
        var properties = run.Element(M + "rPr");
        if (properties is null && run.Element(W + "rPr") is null) return true;

        // The relation's color and font reach the scripts. An explicit font protects a script from
        // all but \boldsymbol. A function name's default upright style is not an explicit font.
        var color = Color(run);
        var bold = UsesBoldSymbol(Value(properties, "sty"), Value(properties, "scr"));
        var scripts = node.Elements().Where(e => e.Name.LocalName is "sub" or "sup");
        return scripts.Descendants(M + "r").All(r => Color(r) == color
            && (XNode.DeepEquals(r.Element(M + "rPr"), properties) || IsNormalText(r)
                || !bold && HasFont(r) && !r.Ancestors(M + "fName").Any()));
    }

    private static XElement FirstRelationRun(XElement part) =>
        part.Descendants(M + "r").FirstOrDefault() ?? throw Unsupported(part);

    private static bool HasRelationSpace(XElement[] nodes, int index) =>
        index + 2 < nodes.Length && nodes[index + 1].Name == M + "r" && nodes[index + 1].Value.All(char.IsWhiteSpace)
        && SameRelation(nodes[index], nodes[index + 2]);

    // A color switch cannot end before an uncolored part. Look ahead within this size switch.
    private static bool NeedsColorGroups(XElement[] nodes, int index)
    {
        var colored = false;
        while (true)
        {
            if (Color(FirstRelationRun(nodes[index])) is not null) colored = true;
            else if (colored) return true;
            if (HasRelationSpace(nodes, index)) index += 2;
            else if (index + 1 < nodes.Length && SameRelation(nodes[index], nodes[index + 1])) index++;
            else return false;
        }
    }

    // Factorials, triangles and literal row separators have their own boxes, independent of relation correction.
    private static bool Independent(XElement node) =>
        node.Name == M + "box" && node.Descendants(M + "r").FirstOrDefault()?.Value is "!" or "△" or "&" or "#";

    private static bool SameRelation(XElement first, XElement next) =>
        IsRelationPart(next) && !Independent(first) && !Independent(next)
        && XNode.DeepEquals(first.Descendants(M + "r").FirstOrDefault()?.Element(M + "rPr"),
            next.Descendants(M + "r").FirstOrDefault()?.Element(M + "rPr"));

    private static void AppendRelation(StringBuilder result, XElement[] nodes, ref int index, Style style)
    {
        static string UnstyledText(XElement node) =>
            node.Name == M + "r" && node.Element(M + "rPr") is null ? Child(node, "t").Value : "";

        var start = index;
        var first = nodes[start];
        var font = FirstRelationRun(first);
        var text = Relation(nodes, ref index, style);

        // Normalization may merge an inserted space into the neighboring text.
        // Try removing just one on each side together with the relation's braces.
        var corrected = style.Level == 0 && !Independent(first);
        var left = corrected && start > 0 && UnstyledText(nodes[start - 1]).EndsWith("\u2004", StringComparison.Ordinal);
        var right = corrected && index + 1 < nodes.Length && UnstyledText(nodes[index + 1]).StartsWith("\u2004", StringComparison.Ordinal);
        var spelling = style.Groups.Choose(left && right ? Spelling.GroupedWithBothSpaces
            : left || right ? Spelling.GroupedWithSpace : Spelling.Grouped);
        if (left && spelling is Spelling.Compact or Spelling.KeepRight)
        {
            // The preceding run's \; may be inside an optional color group.
            var end = result.Length;
            if (result[end - 1] == '}') end--;
            result.Remove(end - 2, 2);
        }
        if (right && spelling is Spelling.Compact or Spelling.KeepLeft)
        {
            var next = new XElement(nodes[index + 1]);
            var value = Child(next, "t");
            value.Value = value.Value.Substring(1);
            nodes[index + 1] = next;
        }
        if (spelling is Spelling.Grouped or Spelling.GroupedWithSpace or Spelling.GroupedWithBothSpaces) text = Braces(text);
        // Inside a font command, a relation with no font is written in \mathit, as other runs are.
        if (!HasFont(font) && style.Scope == FontScope.Styled) text = @"\mathit" + Braces(text);
        Append(result, WithFont(text, font));
    }

    // Group adjacent corrected relations so that the parser regenerates their boxes
    // without adding another pair of spaces outside them. A boxed sign on either
    // side must stay in the same group, with its automatic space left to the parser.
    private static string Relation(XElement[] nodes, ref int index, Style style)
    {
        var group = new StringBuilder();
        string? color = null;
        var separate = NeedsColorGroups(nodes, index);
        do
        {
            var node = nodes[index];
            var firstRun = FirstRelationRun(node);
            var partColor = Color(firstRun);
            // Right after a closed color group, an uncolored sign would start a new relation with a space before it;
            // a font command that leaves it unchanged keeps it in this one. (With a space between them, the
            // parser's space is the one wanted.)
            var afterColor = separate && color is not null && partColor is null && firstRun.Element(M + "rPr") is null
                && nodes[index - 1].Name != M + "r";
            if (partColor != color)
            {
                if (separate && color is not null) group.Append('}');
                if (partColor is not null)
                {
                    if (separate) group.Append('{');
                    group.Append(@"\color[HTML]" + Braces(partColor));
                }
                color = partColor;
            }
            var binary = false;
            if (node.Name == M + "box")
            {
                var atom = Child(node, "e").Elements().FirstOrDefault() ?? throw Unsupported(node);
                var run = atom.Name == M + "r" ? atom : Child(Child(atom, "e"), "r");
                // Normalize merges the three runs of \And only when their math and Word properties match.
                var token = Child(run, "t").Value == "\u2004&\u2004" && SingleBaseChild(atom == run ? node : atom) == run
                    ? @"\And" : RunText(run, style, boxed: true);
                binary = LatexSymbols.ClassOf(token) == LatexSymbols.MathClass.Bin;
                Append(group, (afterColor ? @"\mathbb" + Braces(token) : token) + Scripts(atom, style));
            }
            else
            {
                var part = IsScript(node) ? Child(node, "e").Elements().Single() : node;
                var arrow = part.Name == M + "limLow" ? Child(Child(part, "e"), "groupChr") : part;
                var content = Child(arrow, "e");
                var command = Property(arrow, "chr") == "→" ? @"\xrightarrow" : @"\xleftarrow";
                if (arrow != part)
                {
                    var upper = Child(Child(content, "eqArr"), "e");
                    group.Append(command + Optional(Sequence(Child(part, "lim"), style.Script), style) + Braces(Sequence(upper, style.Script)));
                }
                else
                {
                    var padded = new XElement(content);
                    var first = Child(Child(padded, "r"), "t");
                    var last = Child(padded.Elements().Last(), "t");
                    if (!first.Value.StartsWith("\u2003", StringComparison.Ordinal) || !last.Value.EndsWith("\u2003", StringComparison.Ordinal))
                        throw Unsupported(arrow);
                    first.Value = first.Value.Substring(1);
                    if (last.Value.Length == 0) throw Unsupported(arrow);
                    last.Value = last.Value.Substring(0, last.Value.Length - 1);
                    padded.Elements(M + "r").Where(r => r.Value.Length == 0).Remove();
                    var label = Sequence(padded, style.Script);
                    group.Append(command + (Property(arrow, "pos") == "top" ? Optional(label, style) + "{}" : Braces(label)));
                }
                if (part != node) group.Append(Scripts(node, style));
            }
            if (HasRelationSpace(nodes, index))
            {
                var space = RunText(nodes[++index], style, includeFont: false);
                var next = nodes[index + 1];
                if (style.Level == 0 && binary && space.EndsWith(@"\;", StringComparison.Ordinal))
                    space = space.Substring(0, space.Length - 2);
                else if (style.Level == 0 && next.Name == M + "box" && space.StartsWith(@"\;", StringComparison.Ordinal)
                    && next.Descendants(M + "r").FirstOrDefault() is { } sign
                    && LatexSymbols.ClassOf(RunText(sign, style, boxed: true)) == LatexSymbols.MathClass.Bin)
                    space = space.Substring(2);
                // The parser inserts its own space between groups of different colors.
                if (!separate || space != @"\;" || Color(FirstRelationRun(next)) == color) group.Append(space);
            }
            // A style switch does not end the parser's relation list. A boxed sign or
            // equals on the other side still needs the colon/arrow in this group.
            if (index + 1 < nodes.Length && Size(nodes[index + 1]) is not null)
            {
                var box = nodes[index + 1];
                var inner = Child(box, "e").Elements().Skip(1).ToArray();
                var start = Array.FindIndex(inner, item => item.Name != M + "r" || !item.Value.All(char.IsWhiteSpace));
                if (start >= 0 && SameRelation(node, inner[start]))
                {
                    var (command, target) = SizeSwitch(box, style);
                    var prefix = Sequence(inner.Take(start), target);
                    if (style.Level == 0 && prefix.StartsWith(@"\;", StringComparison.Ordinal) && inner[start].Name == M + "box"
                        && inner[start].Descendants(M + "r").FirstOrDefault() is { } run
                        && LatexSymbols.ClassOf(RunText(run, target, boxed: true)) == LatexSymbols.MathClass.Bin)
                        prefix = prefix.Substring(2);
                    var next = Relation(inner, ref start, target);
                    group.Append(Join(command, prefix + next));
                    Append(group, Sequence(inner.Skip(start + 1), target));
                    index++;
                    break;
                }
            }
            if (index + 1 == nodes.Length || !SameRelation(node, nodes[index + 1])) break;
            index++;
        } while (true);
        if (separate && color is not null) group.Append('}');
        return group.ToString();
    }

    private static string DelimiterToken(string text) => text.Length == 0 ? "." : Character(text);

    private static string Delimiters(XElement node, Style style)
    {
        var entries = node.Elements(M + "e").ToArray();
        var left = Property(node, "begChr") ?? "(";
        var right = Property(node, "endChr") ?? ")";
        if (entries.Length == 1 && entries[0].Elements().Count() == 1 && entries[0].Element(M + "f") is { } fraction
            && Property(fraction, "type") == "noBar" && Property(node, "sepChr") is null)
            return Fraction(fraction, style, (left, right));
        if (entries.Length == 1 && entries[0].Elements().Count() == 1 && entries[0].Element(M + "m") is { } matrix)
        {
            if (matrix.Element(M + "mPr") is null)
            {
                var name = (left, right) switch
                {
                    ("(", ")") => "pmatrix",
                    ("[", "]") => "bmatrix",
                    ("{", "}") => "Bmatrix",
                    ("|", "|") => "vmatrix",
                    ("‖", "‖") => "Vmatrix",
                    _ => null,
                };
                if (name is not null) return Matrix(matrix, style, name);
            }
            else if (left == "{" && right == "")
            {
                var width = Child(matrix, "mr").Elements(M + "e").Count();
                var properties = E("mPr", E("mcs", E("mc", E("mcPr",
                    Val("count", width.ToString(System.Globalization.CultureInfo.InvariantCulture)), Val("mcJc", "left")))));
                if (XNode.DeepEquals(matrix.Element(M + "mPr"), properties)) return Matrix(matrix, style, "cases");
            }
        }
        var begin = DelimiterToken(left);
        var end = DelimiterToken(right);
        var middle = DelimiterToken(Property(node, "sepChr") ?? "|");
        var result = new StringBuilder(@"\left" + begin);
        for (var i = 0; i < entries.Length; i++)
        {
            if (i > 0) result.Append(@"\middle" + middle);
            Append(result, Sequence(entries[i], style));
        }
        return result + @"\right" + end;
    }

    private static string VerticalPosition(XElement node) => Property(node, "baseJc") switch
    {
        "top" => "[t]",
        "bottom" => "[b]",
        _ => "",
    };

    private static string Row(IEnumerable<string> cells)
    {
        var result = new StringBuilder();
        var first = true;
        foreach (var cell in cells)
        {
            if (first)
            {
                result.Append(cell);
                first = false;
                continue;
            }
            if (result.Length > 0) result.Append(' ');
            result.Append('&');

            // Keep the leading relation tokens attached to the alignment point.
            // A control word may already have a separator before the next letter.
            var i = 0;
            while (i < cell.Length)
            {
                var end = cell[i] == '\\' ? LatexLexer.ControlSequenceEnd(cell, i, cell.Length) : i + 1;
                if (LatexSymbols.ClassOf(cell.Substring(i, end - i)) != LatexSymbols.MathClass.Rel) break;
                i = end;
            }
            result.Append(cell, 0, i);
            if (i < cell.Length && cell[i] != ' ') result.Append(' ');
            result.Append(cell, i, cell.Length - i);
        }
        return result.ToString();
    }

    private static string Environment(string name, string options, IEnumerable<string> rows, string? indent)
    {
        var lines = rows.ToArray();
        var substack = name == "substack";
        var result = new StringBuilder(substack ? @"\substack{" : @"\begin" + Braces(name) + options);
        for (var i = 0; i < lines.Length; i++)
        {
            if (i > 0) result.Append(@"\\");
            if (indent is not null) result.Append(EditorIndent.NewLine).Append(indent).Append(EditorIndent.Unit);

            // Protect row-break options, an initial aligned option and a final empty row.
            var row = lines[i];
            var option = i == 0 && name == "aligned" && options.Length == 0 && row.StartsWith("[", StringComparison.Ordinal);
            var afterBreak = i > 0 && row.Length > 0 && row[0] is '[' or '*';
            if (option || afterBreak) result.Append("{}");
            result.Append(row);
            if (i == lines.Length - 1 && (substack && row.Length == 0
                || indent is not null && (row.Length == 0 || row.EndsWith(@"\ ", StringComparison.Ordinal))))
                result.Append("{}");
        }
        if (substack) return result.Append('}').ToString();
        if (indent is not null) result.Append(EditorIndent.NewLine).Append(indent);
        return result + @"\end" + Braces(name);
    }

    private static string Matrix(XElement node, Style style, string name = "matrix")
    {
        // A matrix inside a script-style switch or stack needs no further size switch.
        if (name == "matrix" && style.Switched) name = "smallmatrix";
        var small = name == "smallmatrix";
        var options = VerticalPosition(node);
        var groups = node.Element(M + "mPr")?.Element(M + "mcs");
        var rows = node.Elements(M + "mr").ToArray();
        // Only a plain matrix can be a stack. Keep delimiter environments and cases intact.
        if (name is "matrix" or "smallmatrix" && Property(node, "baseJc") is null
            && (style.Level == 1 && rows.Length > 1 || small && style.Level == 0 && groups is not null)
            && rows.All(row => row.Elements(M + "e").Count() == 1) && (groups is null || SingleLeftColumn(groups)))
        {
            name = groups is null ? "substack" : "subarray";
            options = groups is null ? "" : "{l}";
            small = true;
        }
        else if (name != "cases" && (groups is not null || options.Length != 0))
        {
            name = "array";
            // Padding, if present, is already written as EN SPACE runs on the outside.
            var spec = new StringBuilder("@{}");
            var width = Child(node, "mr").Elements(M + "e").Count();
            if (groups is null) spec.Append('c', width);
            else
            {
                foreach (var column in groups.Elements(M + "mc"))
                {
                    var alignment = Property(column, "mcJc") switch
                    {
                        "left" => 'l',
                        "right" => 'r',
                        "center" => 'c',
                        _ => throw Unsupported(column),
                    };
                    if (!int.TryParse(Property(column, "count"), out var count) || count <= 0 || count > width)
                        throw Unsupported(column);
                    spec.Append(alignment, count);
                }
            }
            options += Braces(spec.Append("@{}").ToString());
        }
        var indent = rows.Length > 1 && name != "substack" ? style.Indent : null;
        var cellStyle = small ? style.WithSize(false, false, Math.Max(1, style.Level)).InSwitch
            : style.WithSize(false, style.FullSize);
        if (indent is not null) cellStyle = cellStyle.Indented;
        return Environment(name, options, rows.Select(row =>
            Row(row.Elements(M + "e").Select(cell => Sequence(cell, cellStyle)))), indent);
    }

    private static bool SingleLeftColumn(XElement groups)
    {
        var columns = groups.Elements(M + "mc").ToArray();
        return columns.Length == 1 && Property(columns[0], "count") == "1" && Property(columns[0], "mcJc") == "left";
    }

    // Alignment markers inside a font or color command carry its properties.
    private static bool IsAlignmentRun(XElement item) =>
        item.Name == M + "r" && !IsNormalText(item) && item.Element(M + "t") is { } text && text.Value.Contains('&');

    // Whether every second alignment marker of the row follows an EM SPACE in its run, as align writes it.
    private static bool PairsPadded(XElement row)
    {
        var markers = 0;
        foreach (var run in row.Elements().Where(IsAlignmentRun))
        {
            var value = run.Value;
            for (var i = 0; i < value.Length; i++)
            {
                if (value[i] != '&' || ++markers % 2 == 1) continue;
                if (i == 0 || value[i - 1] != '\u2003') return false;
            }
        }
        return true;
    }

    private static XElement PartOf(XElement run, string text) =>
        new(M + "r", run.Element(M + "rPr"), run.Element(W + "rPr"), new XElement(M + "t", text));

    private static string EquationArray(XElement node, Style style)
    {
        var options = VerticalPosition(node);
        var display = node.Parent?.Name == M + "oMath" && style.Display && options.Length == 0
            && !node.Parent.Elements().Skip(1).Any();
        var numbered = Property(node, "maxDist") == "1";
        if (numbered && !display) throw Unsupported(node);
        var source = node.Elements(M + "e").ToArray();
        // A single unpadded pair makes every gap in the array explicit in the LaTeX.
        var gapless = source.Any(row => !PairsPadded(row));
        if (gapless && numbered) throw Unsupported(node);
        // Markers written inside a font or color command: the command goes around the environment.
        var markers = source.Elements(M + "r").Where(IsAlignmentRun).ToList();
        var marker = markers.FirstOrDefault(r => HasFont(r) || Color(r) is not null);
        var colorSwitch = "";
        if (marker is not null)
        {
            var color = Color(marker);
            if (markers.Any(r => !XNode.DeepEquals(r.Element(M + "rPr"), marker.Element(M + "rPr")) || Color(r) != color))
                throw Unsupported(marker);
            // A display environment can follow a color switch. Inside a font command use aligned instead.
            if (display && !HasFont(marker) && color is not null) colorSwitch = @"\color[HTML]" + Braces(color);
            else display = false;
        }
        var automatic = numbered && source.Any(row => row.Elements(M + "r").Elements(W + "fldChar").Any());
        if (automatic && !display) throw Unsupported(node);
        var singleTag = numbered && !automatic && source.Length == 1;
        var indent = display || source.Length > 1 ? style.Indent : null;
        var rowStyle = style.WithSize(true, style.FullSize);
        if (indent is not null) rowStyle = rowStyle.Indented;
        if (marker is not null) rowStyle = rowStyle.InScope(ScopeOf(marker));
        var pairs = 0;
        var aligned = false;
        var rows = new List<string>();
        foreach (var row in source)
        {
            var content = row.Elements().ToList();
            var suffix = numbered ? ReadNumber(content, automatic, rowStyle) : "";
            // A lone tagged row needs no environment unless it has alignment markers.
            if (singleTag && !content.Any(IsAlignmentRun)) return Sequence(content, style) + suffix;
            // Word merges alignment markers with ordinary text. Each second &
            // in aligned/align/align* regenerates the preceding EM SPACE automatically.
            var cell = new List<XElement>();
            var cells = new List<string>();
            foreach (var item in content)
            {
                if (!IsAlignmentRun(item))
                {
                    cell.Add(item);
                    continue;
                }
                var value = item.Value;
                var start = 0;
                for (var i = 0; i < value.Length; i++)
                {
                    if (value[i] != '&') continue;
                    var gap = !gapless && cells.Count % 2 == 1;
                    var length = i - start - (gap ? 1 : 0);
                    if (length != 0) cell.Add(PartOf(item, value.Substring(start, length)));
                    cells.Add(Sequence(cell, rowStyle));
                    cell.Clear();
                    start = i + 1;
                }
                if (start < value.Length) cell.Add(PartOf(item, value.Substring(start)));
            }
            aligned |= cells.Count > 0;
            pairs = Math.Max(pairs, cells.Count / 2 + 1);
            cells.Add(Sequence(cell, rowStyle) + suffix);
            rows.Add(Row(cells));
        }
        var count = gapless ? Braces(pairs.ToString(System.Globalization.CultureInfo.InvariantCulture)) : "";
        if (!display)
        {
            var environment = gapless ? Environment("alignedat", options + count, rows, indent) : Environment("aligned", options, rows, indent);
            return marker is null ? environment : Colored(WithFont(environment, marker), Color(marker), style);
        }
        if (gapless) return colorSwitch + Environment("alignat*", count, rows, indent);
        if (automatic && !aligned && rows.Count == 1) return colorSwitch + Environment("equation", "", rows, indent);
        var name = aligned ? "align" : "gather";
        return colorSwitch + Environment(automatic ? name : name + "*", "", rows, indent);
    }
}
