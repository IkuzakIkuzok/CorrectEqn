using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Parsing;
using System;
using System.Collections.Generic;
using System.Text;
using static CorrectEqn.Core.Parsing.StructureRecorder;

namespace CorrectEqn.Core.Editor;

internal static class StructureReader
{
    internal static LatexStructure? ReadText(string text, LatexFindOptions options, out LatexFindResult? failure)
    {
        var reading = EquationSource.Read(text, () => options.CoversWholeParagraphs, options.Macros);
        failure = reading.Kind switch
        {
            EquationReadingKind.Reference or EquationReadingKind.Logo => new LatexFindResult(LatexFindFailure.NotAnEquation, 0, null),
            EquationReadingKind.Error => new LatexFindResult(LatexFindFailure.TextUnreadable, reading.ErrorPosition, reading.Error),
            _ => null,
        };
        if (failure is not null) return null;

        var normalized = text.Replace('\r', '\n').Replace('\v', '\n').Replace('\t', ' ');
        var input = LatexInputReader.Read(normalized, options.CoversWholeParagraphs, out var offset);
        try
        {
            var body = Record(input, offset, options.Macros, reading.Kind == EquationReadingKind.Approximable);
            return new LatexStructure(body!, input.Mode);
        }
        catch (LatexConversionException error)
        {
            failure = new LatexFindResult(LatexFindFailure.TextUnreadable, offset + error.Position, error);
            return null;
        }
    }

    internal static StructureSequence? ReadFragment(string value, LatexMacros macros, out LatexConversionException? error,
        bool allowEmpty = false, int offset = 0)
    {
        error = null;
        if (allowEmpty && string.IsNullOrWhiteSpace(value)) return new StructureSequence();
        var sequence = TryRead(new LatexInput(value, MathMode.Display), offset, macros, false, out var original);
        if (sequence is null && original?.Kind != LatexErrorKind.NestingLimit)
        {
            var wrapped = Prefix + value + Suffix;
            sequence = TryRead(new LatexInput(wrapped, MathMode.Display), offset - Prefix.Length, macros, true, out _);
        }
        if (sequence is null || (!allowEmpty && sequence.Items.Count == 0))
        {
            error = original ?? new LatexConversionException(LatexErrorKind.Empty, value.Length);
            return null;
        }
        return sequence;
    }

    private const string Prefix = @"\begin{aligned}";
    private const string Suffix = "\n" + @"\end{aligned}";

    private static StructureSequence? TryRead(LatexInput input, int offset, LatexMacros macros, bool wrapped,
        out LatexConversionException? error)
    {
        error = null;
        try
        {
            OmmlConverter.Convert(input, macros);
            return Record(input, offset, macros, false, wrapped);
        }
        catch (LatexConversionException strict)
        {
            error = strict;
            if (strict.Kind == LatexErrorKind.NestingLimit) return null;
        }
        try
        {
            OmmlConverter.ConvertApproximately(input, macros);
            return Record(input, offset, macros, true, wrapped);
        }
        catch (LatexConversionException)
        {
            return null;
        }
    }

    private static StructureSequence? Record(LatexInput input, int offset, LatexMacros macros, bool approximate, bool wrapped = false)
    {
        var calls = new List<LatexMacros.Call>();
        var definitions = approximate ? macros.WithApproximations() : macros;
        var approximations = approximate ? new List<Approximation>() : null;
        var (expanded, positions) = definitions.Expand(input.Body, approximations, calls);
        var recorder = new StructureRecorder();
        try
        {
            new LatexParser(new LatexInput(expanded, input.Mode), approximations, recorder).Parse();
        }
        catch (LatexConversionException error)
        {
            throw new LatexConversionException(error.Kind, positions[error.Position], error.Detail);
        }
        var root = recorder.Root;
        root.End = expanded.Length;
        if (wrapped)
        {
            // Neither a premature end nor an option consumed by the wrapper belongs to its body.
            if (root.Children.Count != 1) return null;
            var parts = root.Children[0].Children;
            if (parts.Count != 3 || parts[0].Kind != Kind.Raw || parts[1].Kind != Kind.Body || parts[2].Kind != Kind.Raw) return null;
            var body = parts[1];
            if (positions[body.Start] < Prefix.Length || positions[body.End] != input.Body.Length - Suffix.Length + 1) return null;
            root = body;
        }
        var builder = new Builder(input.Body, offset, macros, expanded, positions);
        return builder.Build(root, calls);
    }

    private sealed class Builder(string source, int offset, LatexMacros macros, string expanded, int[] positions)
    {
        private readonly List<(LatexMacros.Call Call, int Start, int End)> regions = [];
        private readonly Dictionary<int, int> callEnds = [];

        internal StructureSequence Build(Range root, List<LatexMacros.Call> calls)
        {
            // The position map is monotone. Every token emitted by one expansion points to its call.
            var p = 0;
            foreach (var call in calls)
            {
                this.callEnds.Add(call.Start, call.End);
                while (p < expanded.Length && positions[p] < call.Start) p++;
                var start = p;
                while (p < expanded.Length && positions[p] == call.Start) p++;
                start = LatexLexer.SkipTrivia(expanded, start, p);
                this.regions.Add((call, start, LastTokenEnd(start, p)));
            }
            var sequence = Sequence(root.Children, root.Start, root.End);
            foreach (var (call, _, _) in this.regions)
            {
                // An expansion crossing item boundaries has no independently searchable spelling.
                foreach (var nested in sequence.Descendants())
                    foreach (var item in nested.Items)
                        if (item.Start < offset + call.End && item.End > offset + call.Start) item.Unmatchable = true;
            }
            return sequence;
        }

        private int LastTokenEnd(int start, int end) => FixedTokens(start, end, null);

        private int TokenEnd(int i, int end) => expanded[i] == '\\' ? LatexLexer.ControlSequenceEnd(expanded, i, end)
            : i + (char.IsSurrogatePair(expanded, i) ? 2 : 1);

        private int MapEnd(int end)
        {
            var last = positions[end - 1];
            return offset + (this.callEnds.TryGetValue(last, out var endPosition) ? endPosition : last + 1);
        }

        private StructureSequence Sequence(List<Range> nodes, int start, int end)
        {
            var sequence = new StructureSequence();
            var items = new List<(int Start, int End, StructureItem Item)>();
            for (var i = 0; i < nodes.Count; i++)
            {
                var node = nodes[i];
                if (node.Start == node.End) continue; // a script without a base
                if (Number(node))
                {
                    var stop = node.End;
                    while (i + 1 < nodes.Count && nodes[i + 1].Start == stop && Number(nodes[i + 1])) stop = nodes[++i].End;
                    items.Add((node.Start, stop, new StructureItem(offset + positions[node.Start], MapEnd(stop),
                        expanded.Substring(node.Start, stop - node.Start))));
                }
                else if (expanded[node.Start] == '\'')
                {
                    // The converter can combine two primes into one glyph.
                    for (var p = node.Start; p < node.End; p = LatexLexer.SkipTrivia(expanded, p + 1, node.End))
                        items.Add((p, p + 1, new StructureItem(offset + positions[p], MapEnd(p + 1), "'")));
                }
                else
                {
                    var item = Item(node, out var stop);
                    items.Add((node.Start, stop, item));
                }
            }

            for (var i = this.regions.Count - 1; i >= 0; i--)
            {
                var (call, from, to) = this.regions[i];
                if (from < start || to > end) continue;
                var first = items.FindIndex(x => x.End > from);
                if (first < 0) first = items.Count;
                var last = first;
                while (last < items.Count && items[last].Start < to) last++;
                if (from != to && (last == first || items[first].Start != from || items[last - 1].End != to)) continue;
                if (from == to && first < items.Count && items[first].Start < from) continue;
                items.RemoveRange(first, last - first);
                items.Insert(first, (from, to, Macro(call)));
                this.regions.RemoveAt(i);
            }
            foreach (var (_, _, item) in items) sequence.Items.Add(item);
            return sequence;
        }

        private bool Number(Range node) => node.End == node.Start + 1 && expanded[node.Start] is >= '0' and <= '9' or '.';

        private StructureItem Item(Range node, out int stop)
        {
            var children = new List<StructureSequence>();
            var syntax = new StringBuilder();
            var p = node.Start;
            stop = p;
            foreach (var part in node.Children)
            {
                if (part.Start < p) continue; // a label inside a raw text argument
                FixedTokens(p, part.Start, syntax);
                switch (part.Kind)
                {
                    case Kind.Raw:
                        syntax.Append('\u0001').Append(expanded, part.Start, part.End - part.Start).Append('\0');
                        break;
                    case Kind.Argument:
                        syntax.Append('\u0002');
                        children.Add(Argument(part));
                        break;
                    case Kind.Optional:
                        syntax.Append('\u0003');
                        children.Add(Sequence(part.Children, part.Start + 1, part.End - 1));
                        break;
                    case Kind.Body:
                        syntax.Append('\u0004');
                        children.Add(Sequence(part.Children, part.Start, part.End));
                        break;
                }
                p = part.End;
                stop = part.Kind == Kind.Argument ? LastTokenEnd(part.Start, part.End) : p;
            }
            var tail = FixedTokens(p, node.End, syntax);
            if (tail > p) stop = tail;
            var item = new StructureItem(offset + positions[node.Start], MapEnd(stop), syntax.ToString());
            item.Children.AddRange(children);
            return item;
        }

        // Only syntax outside child ranges is fixed. XML validation excludes the separators used here.
        private int FixedTokens(int start, int end, StringBuilder? syntax)
        {
            var last = start;
            for (var i = LatexLexer.SkipTrivia(expanded, start, end); i < end; i = LatexLexer.SkipTrivia(expanded, last, end))
            {
                last = TokenEnd(i, end);
                syntax?.Append(expanded, i, last - i).Append('\0');
            }
            return last;
        }

        private StructureSequence Argument(Range part)
        {
            var braced = expanded[part.Start] == '{';
            // The outer group supplies the argument's braces, so only its body is searchable.
            var content = braced ? part.Children[0].Children[0] : part;
            var sequence = Sequence(content.Children, content.Start, content.End);
            sequence.Unbraced = !braced;
            if (sequence.Items.Count == 1)
            {
                var item = sequence.Items[0];
                sequence.SingleToken = LatexStructure.IsToken(source.Substring(item.Start - offset, item.End - item.Start));
            }
            return sequence;
        }

        private StructureItem Macro(LatexMacros.Call call)
        {
            var syntax = new StringBuilder(call.Name);
            var children = new List<StructureSequence>();
            foreach (var (start, end, optional) in call.Arguments)
            {
                var delimited = optional || source[start] == '{';
                var content = delimited ? start + 1 : start;
                var value = source.Substring(content, end - content - (delimited ? 1 : 0));
                var sequence = ReadFragment(value, macros, out _, allowEmpty: true, offset + content);
                syntax.Append(optional ? '\u0003' : '\u0002');
                if (sequence is null)
                {
                    syntax.Append('\u0001').Append(value).Append('\0');
                    continue;
                }
                sequence.Unbraced = !delimited;
                sequence.SingleToken = LatexStructure.IsToken(value.Trim());
                children.Add(sequence);
            }
            var item = new StructureItem(offset + call.Start, offset + call.End, syntax.ToString());
            item.Children.AddRange(children);
            return item;
        }
    }
}
