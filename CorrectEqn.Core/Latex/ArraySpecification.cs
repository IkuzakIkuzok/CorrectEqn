using System;
using System.Collections.Generic;

namespace CorrectEqn.Core.Latex;

internal sealed class ArraySpecification
{
    internal const int MaxColumns = 255;

    internal IReadOnlyList<string> Alignments { get; }
    internal bool LeftPadding { get; } = true;
    internal bool RightPadding { get; } = true;
    internal IReadOnlyList<char> DroppedMarkers { get; }

    private ArraySpecification(Sequence sequence)
    {
        var alignments = new List<string>(sequence.ColumnCount);
        var dropped = new List<char>();
        foreach (var item in sequence.Items)
        {
            if (IsColumn(item)) alignments.Add(item == 'l' ? "left" : item == 'r' ? "right" : "center");
            else if (item == '@' && alignments.Count == 0) this.LeftPadding = false;
            else if (item == '@' && alignments.Count == sequence.ColumnCount) this.RightPadding = false;
            else dropped.Add(item);
        }
        this.Alignments = alignments;
        this.DroppedMarkers = dropped;
    }

    internal IReadOnlyList<(int Count, string Alignment)> ColumnGroups()
    {
        var groups = new List<(int Count, string Alignment)>();
        for (var i = 0; i < this.Alignments.Count;)
        {
            var start = i++;
            while (i < this.Alignments.Count && this.Alignments[i] == this.Alignments[start]) i++;
            groups.Add((i - start, this.Alignments[start]));
        }
        return groups;
    }

    internal static ArraySpecification? Parse(string specification) => new Reader(specification).Read();

    private static bool IsColumn(char item) => item is 'l' or 'c' or 'r';

    private sealed class Sequence
    {
        internal List<char> Items { get; } = [];
        internal int ColumnCount { get; private set; }

        internal void Append(char item)
        {
            if (IsColumn(item)) this.ColumnCount++;
            else if (this.Items.Count > 0 && this.Items[this.Items.Count - 1] == item) return;
            this.Items.Add(item);
        }

        internal bool TryAppendRepeated(Sequence part, int repeat)
        {
            if (this.ColumnCount + (part.ColumnCount * repeat) > MaxColumns) return false;
            if (part.ColumnCount == 0) repeat = 1;
            for (var i = 0; i < repeat; i++)
                foreach (var item in part.Items) Append(item);
            return true;
        }
    }

    private sealed class Reader(string source)
    {
        private int offset;

        internal ArraySpecification? Read()
        {
            var sequence = new Sequence();
            var parents = new Stack<(Sequence Parent, int Repeat)>();
            while (true)
            {
                SkipWhitespace();
                if (this.offset == source.Length) break;
                var item = source[this.offset++];
                if (IsColumn(item) || item == '|')
                {
                    sequence.Append(item);
                    if (sequence.ColumnCount > MaxColumns) return null;
                }
                else if (item == '@')
                {
                    var content = ReadGroup();
                    if (content is null || !string.IsNullOrWhiteSpace(content)) return null;
                    sequence.Append(item);
                }
                else if (item == '*')
                {
                    var repeat = ReadCount();
                    if (repeat == 0 || !OpenGroup()) return null;
                    parents.Push((sequence, repeat));
                    // A single copy can go straight into its parent, even at great depth.
                    if (repeat > 1) sequence = new Sequence();
                }
                else if (item == '}' && parents.Count > 0)
                {
                    var (parent, repeat) = parents.Pop();
                    if (repeat > 1 && !parent.TryAppendRepeated(sequence, repeat)) return null;
                    sequence = parent;
                }
                else return null;
            }
            return parents.Count == 0 && sequence.ColumnCount > 0 ? new ArraySpecification(sequence) : null;
        }

        private int ReadCount()
        {
            var number = ReadGroup();
            if (number is null) return 0;
            var count = 0;
            foreach (var digit in number)
            {
                if (digit is < '0' or > '9') return 0;
                count = Math.Min(MaxColumns + 1, (count * 10) + digit - '0');
            }
            return count;
        }

        private void SkipWhitespace()
        {
            while (this.offset < source.Length && char.IsWhiteSpace(source[this.offset])) this.offset++;
        }

        private bool OpenGroup()
        {
            SkipWhitespace();
            return this.offset < source.Length && source[this.offset++] == '{';
        }

        private string? ReadGroup()
        {
            if (!OpenGroup()) return null;
            var start = this.offset;
            var depth = 1;
            while (this.offset < source.Length)
            {
                var c = source[this.offset++];
                if (c == '{') depth++;
                if (c == '}' && --depth == 0) return source.Substring(start, this.offset - start - 1);
            }
            return null;
        }
    }
}
