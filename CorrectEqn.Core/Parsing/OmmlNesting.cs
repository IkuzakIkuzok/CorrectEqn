using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;

namespace CorrectEqn.Core.Parsing;

internal static class OmmlNesting
{
    // Word allows 256 levels including the five enclosing package elements.
    internal const int MaxParagraphDepth = 251;
    // Word's layout cost doubles for each unbroken step on a path.
    internal const int MaxUnbrokenSteps = 6;

    private sealed class SourcePosition(int value)
    {
        internal int Value { get; } = value;
    }

    internal static void MarkSource(List<XElement> content, int position)
    {
        // Groups can return an inner item's elements unchanged. Keep the innermost position.
        foreach (var element in content)
        {
            if (element.Annotation<SourcePosition>() is null) element.AddAnnotation(new SourcePosition(position));
        }
    }

    private static bool IsChainStructure(XElement element) => element.Name.Namespace == Omml.M && element.Name.LocalName is
        "rad" or "sSup" or "sSub" or "sSubSup" or "sPre" or "acc" or "bar" or "borderBox" or "limLow" or "limUpp";

    internal static void BreakLayoutChains(XElement paragraph)
    {
        // Reverse document order visits children first, leaving the innermost steps intact.
        var heights = new Dictionary<XElement, int>();
        foreach (var element in paragraph.DescendantsAndSelf().Reverse())
        {
            heights.TryGetValue(element, out var height);
            if (IsChainStructure(element) && element.Element(Omml.M + "e") is { } argument
                && argument.Elements().FirstOrDefault() is { } inner && IsChainStructure(inner) && !inner.ElementsAfterSelf().Any())
            {
                if (height >= MaxUnbrokenSteps) argument.AddFirst(Omml.ZeroSizePhantom());
                else height++;
            }

            // Steps accumulate even across intervening structures, but only along the same path.
            if (height == 0 || element.Parent is not { } parent) continue;
            heights.TryGetValue(parent, out var siblingHeight);
            heights[parent] = Math.Max(height, siblingHeight);
        }
    }

    internal static void Check(XElement paragraph)
    {
        var path = new Stack<XElement>();
        foreach (var element in paragraph.DescendantsAndSelf())
        {
            // Drop completed branches so the stack counts only this element and its ancestors.
            while (path.Count > 0 && path.Peek() != element.Parent) path.Pop();
            path.Push(element);
            if (path.Count > MaxParagraphDepth)
            {
                var source = path.Select(item => item.Annotation<SourcePosition>()).FirstOrDefault(item => item is not null);
                throw new LatexConversionException(LatexErrorKind.NestingLimit, source?.Value ?? 0);
            }
        }
    }
}
