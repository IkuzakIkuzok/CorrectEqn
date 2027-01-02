using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private List<XElement> Environment(int position)
    {
        var name = RawGroup(@"\begin");
        // multline is approximated by gather: its lines are centred, and its one number goes on the last line.
        var multline = name is "multline" or "multline*";
        if (multline && approximations is null) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
        if (!multline && !LatexSymbols.Environments.Contains(name)) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
        var display = multline || LatexSymbols.DisplayEnvironments.Contains(name);
        if (display && this.mode == MathMode.Inline) throw Error(LatexErrorKind.MisplacedToken, position);
        if (display && position != this.firstNonColorPosition) throw Error(LatexErrorKind.DisplayEnvironmentNotAlone, position);
        if (multline) this.parserApproximations.Add((position, @"\begin{" + name + "}"));
        string? baseJc = null;
        if (name is "aligned" or "gathered" or "array")
        {
            var option = RawOptionalArgument(@"\begin")?.Trim();
            baseJc = option switch
            {
                null or "c" => null,
                "t" => "top",
                "b" => "bottom",
                _ => throw Error(LatexErrorKind.UnsupportedEnvironment, position, name + "[" + option + "]"),
            };
        }
        // subarray has one column of script-style lines, centred or flush left.
        var subarrayLeft = false;
        if (name == "subarray")
        {
            var raw = RawGroup(@"\begin");
            subarrayLeft = raw.Trim() switch
            {
                "c" => false,
                "l" => true,
                _ => throw Error(LatexErrorKind.UnsupportedEnvironment, position, "subarray{" + raw + "}"),
            };
        }
        ArraySpecification? columns = null;
        if (name == "array")
        {
            var raw = RawGroup(@"\begin");
            columns = ArraySpecification.Parse(raw);
            if (columns is null || (columns.DroppedMarkers.Count > 0 && approximations is null))
                throw Error(LatexErrorKind.UnsupportedEnvironment, position, "array{" + raw + "}");
            foreach (var marker in columns.DroppedMarkers)
                this.parserApproximations.Add((position, marker == '|' ? @"\begin{array}{c|c}" : @"\begin{array}{c@{}c}"));
        }
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var small = name is "smallmatrix" or "subarray";
        var smallScope = small ? StartStyle(MathStyle.S, @"\begin{" + name + "}", position) : null;
        if (smallScope is null) this.fixedStyles++;
        var matrix = name is "cases" or "array" or "subarray" || name.EndsWith("matrix", StringComparison.Ordinal);
        var equation = name is "equation" or "equation*";
        var alignment = name is "align" or "align*" or "aligned" or "split";
        var automatic = name is "equation" or "align" or "gather";
        var savedRow = this.numberingRow;
        // The number commands and the label of every line of multline go to one row, which becomes the last line.
        var shared = multline ? new Row { Automatic = name == "multline" } : null;
        var rows = new List<Row>();
        var matrixRows = new List<XElement>();
        recorder?.Begin(StructureRecorder.Kind.Body, this.index);
        while (true)
        {
            if (name == "array")
            {
                ArrayRules();
                if (Peek() == @"\end" && matrixRows.Count > 0) break;
            }
            var row = new Row { Automatic = automatic };
            if (display) this.numberingRow = shared ?? row;
            var cells = new List<XElement>();
            while (true)
            {
                var content = InStyle(matrix ? (small ? MathStyle.S : MathStyle.T) : MathStyle.D,
                    () => Sequence(() => EnvironmentEntryEnd(equation, matrix), matrix ? null : shared ?? row, alignment, name is "align" or "align*" or "aligned",
                        allowInfix: true));
                if (matrix) cells.Add(E("e", content));
                else row.Content.AddRange(content);
                if (!matrix || Peek() != "&") break;
                if (name == "subarray" || columns is not null && cells.Count >= columns.Alignments.Count)
                    throw Error(LatexErrorKind.MisplacedToken);
                recorder?.Token(this.index, this.index + 1);
                Take();
            }
            rows.Add(row);
            if (matrix) matrixRows.Add(E("mr", cells));
            if (Peek() == @"\end") break;
            RowBreak();
            if (Peek() == @"\end") break;
        }
        this.numberingRow = savedRow;
        if (shared is not null)
        {
            shared.Content.AddRange(rows[rows.Count - 1].Content);
            rows[rows.Count - 1] = shared;
        }
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        recorder?.End(this.index);
        Take();
        if (RawGroup(@"\end") != name) throw Error(LatexErrorKind.UnbalancedGroup);
        if (matrix)
        {
            if (name == "cases") return [Cases(matrixRows)];
            if (columns is not null) return ArrayMatrix(matrixRows, columns, baseJc);
            var width = matrixRows.Max(row => row.Elements(M + "e").Count());
            foreach (var row in matrixRows)
                while (row.Elements(M + "e").Count() < width) row.Add(E("e"));
            var result = E("m", subarrayLeft ? LeftColumn(1) : null, matrixRows);
            if (smallScope is not null) return SmallMatrix(result, smallScope, name);
            return name switch
            {
                "pmatrix" => [Delimiter("(", ")", result)],
                "bmatrix" => [Delimiter("[", "]", result)],
                "Bmatrix" => [Delimiter("{", "}", result)],
                "vmatrix" => [Delimiter("|", "|", result)],
                "Vmatrix" => [Delimiter("‖", "‖", result)],
                _ => [result],
            };
        }
        var elements = equation && !rows.Any(Numbered) ? rows[0].Content : [EquationArray(rows, baseJc)];
        if (!display && rows.FirstOrDefault(row => row.Tag is not null) is { } tagged)
            this.innerTags.Add((elements[0], tagged.TagPosition));
        if (display)
        {
            var next = LatexLexer.SkipTrivia(this.source, this.index, this.limit);
            if (next < this.limit) throw Error(LatexErrorKind.DisplayEnvironmentNotAlone, next);
        }
        return elements;
    }

    private static List<XElement> ArrayMatrix(List<XElement> rows, ArraySpecification columns, string? baseJc)
    {
        foreach (var row in rows)
        {
            var missing = columns.Alignments.Count - row.Elements(M + "e").Count();
            for (var i = 0; i < missing; i++) row.Add(E("e"));
        }
        var groups = E("mcs");
        foreach (var (count, alignment) in columns.ColumnGroups())
            groups.Add(E("mc", E("mcPr", Val("count", count.ToString(System.Globalization.CultureInfo.InvariantCulture)),
                Val("mcJc", alignment))));
        var properties = E("mPr", baseJc is null ? null : Val("baseJc", baseJc), groups);
        var content = new List<XElement>();
        if (columns.LeftPadding) content.Add(Run("\u2002")); // EN SPACE
        content.Add(E("m", properties, rows));
        if (columns.RightPadding) content.Add(Run("\u2002")); // EN SPACE
        return content;
    }

    private void ArrayRules()
    {
        while (Peek() is @"\hline" or @"\cline")
        {
            var position = this.index;
            recorder?.Begin(StructureRecorder.Kind.Item, position);
            var token = Take();
            if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
            if (token == @"\cline") RawGroup(token);
            recorder?.End(this.index);
            this.parserApproximations.Add((position, token));
        }
    }

    private void RowBreak()
    {
        var position = this.index;
        recorder?.Begin(StructureRecorder.Kind.Item, position);
        Take();
        if (Peek() == "*") Take();
        var option = RawOptionalArgument(@"\\");
        recorder?.End(this.index);
        if (option is null) return;
        if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, @"\\[" + option + "]");
        this.parserApproximations.Add((position, @"\\"));
    }

    // Read a braced stack like a math group, so braces in comments cannot end it. For a single
    // token, limit the reader so a command cannot take arguments from outside the stack.
    private List<XElement> Substack(string token, int position)
    {
        var next = Peek();
        if (next is "" or "}") throw Error(LatexErrorKind.MissingArgument, detail: token);
        var braced = next == "{";
        var savedLimit = this.limit;
        if (braced) Take();
        else SetLimit(this.index + next.Length);
        var start = this.index;
        var scope = StartStyle(MathStyle.S, token, position);
        var rows = new List<XElement>();
        recorder?.Begin(StructureRecorder.Kind.Body, start);
        try
        {
            while (true)
            {
                var line = Sequence(() => Peek() is "" or "}" or @"\\", allowInfix: true);
                rows.Add(E("mr", E("e", line)));
                if (Peek() != @"\\") break;
                RowBreak();
                if (Peek() is "" or "}") break;
            }
            if (braced && Peek() != "}") throw Error(LatexErrorKind.UnbalancedGroup, start);
            recorder?.End(this.index);
            if (braced) Take();
        }
        finally { if (!braced) SetLimit(savedLimit); }
        this.style = scope.From;
        this.reducedContext = scope.ReducedContext;
        return SmallMatrix(E("m", rows), scope);
    }

    private List<XElement> SmallMatrix(XElement matrix, StyleScope scope, string? environment = null)
    {
        FinishStyle(scope, smallMatrix: true, environment: environment);
        return scope.From == MathStyle.SS ? [matrix] : StyleBox([matrix], scope);
    }

    private static XElement LeftColumn(int columns) => E("mPr", E("mcs", E("mc", E("mcPr",
        Val("count", columns.ToString(System.Globalization.CultureInfo.InvariantCulture)), Val("mcJc", "left")))));

    private static XElement Cases(List<XElement> rows)
    {
        var columns = rows.Max(row => row.Elements(M + "e").Count());
        foreach (var row in rows)
        {
            var missing = columns - row.Elements(M + "e").Count();
            for (var i = 0; i < missing; i++) row.Add(E("e"));
        }
        return Delimiter("{", "", E("m", LeftColumn(columns), rows));
    }

    private bool EnvironmentEntryEnd(bool equation, bool matrix)
    {
        var token = Peek();
        return token == @"\end" || (!equation && token == @"\\") || (matrix && token == "&");
    }
}
