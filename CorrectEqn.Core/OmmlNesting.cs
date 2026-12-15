using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;

namespace CorrectEqn.Core;

internal static class OmmlNesting
{
    // Word allows 256 levels including the five enclosing package elements.
    internal const int MaxParagraphDepth = 251;
    // Each additional nested radical doubles Word's insertion time.
    internal const int MaxRadicalNesting = 18;
    private static readonly XName Radical = Omml.M + "rad";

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

    internal static void Check(XElement paragraph)
    {
        var path = new Stack<XElement>();
        var radicals = 0;
        foreach (var element in paragraph.DescendantsAndSelf())
        {
            // Drop completed branches so the stack counts only this element and its ancestors.
            while (path.Count > 0 && path.Peek() != element.Parent)
            {
                if (path.Pop().Name == Radical) radicals--;
            }
            path.Push(element);
            if (element.Name == Radical) radicals++;
            if (path.Count > MaxParagraphDepth || radicals > MaxRadicalNesting)
            {
                var source = path.Select(item => item.Annotation<SourcePosition>()).FirstOrDefault(item => item is not null);
                throw new LatexConversionException(LatexErrorKind.NestingLimit, source?.Value ?? 0);
            }
        }
    }
}
