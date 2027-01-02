using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private List<(int Position, Approximation Entry)>? dotsApproximations;

    private static int? ColumnCount(string text)
    {
        if (text.Length is < 1 or > 3 || text.Any(c => c is < '0' or > '9')) return null;
        var count = int.Parse(text, CultureInfo.InvariantCulture);
        return count == 0 ? null : count;
    }

    private List<XElement> Environment(int position)
    {
        var name = RawGroup(@"\begin");
        // multline is approximated by gather: its lines are centred, and its one number goes on the last line.
        var multline = name is "multline" or "multline*";
        // flalign and xxalignat are approximated by align and align*.
        var approximated = multline || name is "flalign" or "flalign*" or "xxalignat";
        if (approximated && approximations is null) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
        if (!approximated && !LatexSymbols.Environments.Contains(name)) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
        var display = approximated || LatexSymbols.DisplayEnvironments.Contains(name);
        if (display && this.mode == MathMode.Inline) throw Error(LatexErrorKind.MisplacedToken, position);
        if (display && position != this.firstNonColorPosition) throw Error(LatexErrorKind.DisplayEnvironmentNotAlone, position);
        if (approximated) this.parserApproximations.Add((position, @"\begin{" + name + "}"));
        string? baseJc = null;
        if (name is "aligned" or "gathered" or "array" or "alignedat")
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
        // alignat and its relatives take the number of column pairs; a row has at most twice as many cells.
        int? pairs = null;
        if (name is "alignat" or "alignat*" or "alignedat" or "xalignat" or "xalignat*" or "xxalignat")
        {
            var raw = RawGroup(@"\begin");
            pairs = ColumnCount(raw.Trim()) ?? throw Error(LatexErrorKind.UnsupportedEnvironment, position, name + "{" + raw + "}");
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
        var alignment = pairs is not null || name is "align" or "align*" or "aligned" or "split" or "flalign" or "flalign*";
        var pairGaps = alignment && name is not ("split" or "alignat" or "alignat*" or "alignedat");
        var automatic = name is "equation" or "align" or "gather" or "alignat" or "xalignat" or "flalign";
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
            var row = new Row { Automatic = automatic, CellLimit = pairs * 2, RejectTag = name == "xxalignat" };
            if (display) this.numberingRow = shared ?? row;
            var cells = new List<XElement>();
            while (true)
            {
                if (matrix && name != "subarray" && approximations is not null && Peek() == @"\hdotsfor")
                {
                    DotsCells(cells, columns?.Alignments.Count);
                }
                else
                {
                    var content = InStyle(matrix ? (small ? MathStyle.S : MathStyle.T) : MathStyle.D,
                        () => Sequence(() => EnvironmentEntryEnd(equation, matrix), matrix ? null : shared ?? row, alignment, pairGaps,
                            allowInfix: true));
                    if (matrix) cells.Add(E("e", content));
                    else row.Content.AddRange(content);
                }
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
        // Word spreads numbered arrays. A number on any row requires align's gaps on every row.
        if (rows.Any(row => row.PairStarts is not null) && rows.Any(Numbered))
        {
            if (approximations is null) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
            this.parserApproximations.Add((position, @"\begin{" + name + "}"));
            foreach (var row in rows)
            {
                if (row.PairStarts is not { } starts) continue;
                for (var i = starts.Count - 1; i >= 0; i--) row.Content.Insert(starts[i], Run("\u2003"));
            }
        }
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

    // \hdotsfor spans cells with dots; Word has no spanning cells, so each cell gets low dots.
    private void DotsCells(List<XElement> cells, int? columns)
    {
        var position = this.index;
        recorder?.Begin(StructureRecorder.Kind.Item, position);
        var token = Take();
        if (Peek() == "[")
        {
            var optionStart = this.index + 1;
            var option = RawOptionalArgument(token)!;
            if (!Regex.IsMatch(option, @"\A\s*(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)\s*\z", RegexOptions.CultureInvariant))
                throw Error(LatexErrorKind.MisplacedToken, optionStart);
        }
        var argument = RawArgument(token);
        var text = argument.Text.Trim();
        var count = ColumnCount(text) ?? throw Error(LatexErrorKind.MisplacedToken, argument.Position);
        recorder?.End(this.index);
        if (cells.Count + count > columns) throw Error(LatexErrorKind.MisplacedToken, position);
        if (!EnvironmentEntryEnd(equation: false, matrix: true)) throw Error(LatexErrorKind.MisplacedToken);
        var command = token + "{" + text + "}";
        var replacement = string.Join(" & ", Enumerable.Repeat(@"\ldots", count));
        (this.dotsApproximations ??= []).Add((position, new Approximation(command, command, replacement)));
        for (var i = 0; i < count; i++) cells.Add(E("e", Run("\u2026")));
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
