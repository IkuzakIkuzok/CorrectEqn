using System.Collections.Generic;

namespace CorrectEqn.Core.Parsing;

// Ranges are in the parser's input, before mapping macro expansions back to the editor.
internal sealed class StructureRecorder
{
    internal enum Kind { Item, Body, Argument, Optional, Raw }

    internal sealed class Range(Kind kind, int start)
    {
        internal Kind Kind { get; } = kind;
        internal int Start { get; } = start;
        internal int End { get; set; }
        internal List<Range> Children { get; } = [];
    }

    private readonly Stack<Range> parents = new();
    internal Range Root { get; private set; } = new(Kind.Body, 0);

    internal Range Begin(Kind kind, int start)
    {
        var child = new Range(kind, start);
        this.Root.Children.Add(child);
        this.parents.Push(this.Root);
        this.Root = child;
        return child;
    }

    internal void End(int end)
    {
        this.Root.End = end;
        this.Root = this.parents.Pop();
    }

    // A handler can finish its command early, leaving scripts and layout operands as siblings.
    internal void EndPrimary(Range primary, int end)
    {
        if (this.Root == primary) End(end);
    }

    internal void Token(int start, int end) => this.Root.Children.Add(new Range(Kind.Item, start) { End = end });
    internal void Raw(int start, int end) => this.Root.Children.Add(new Range(Kind.Raw, start) { End = end });
}
