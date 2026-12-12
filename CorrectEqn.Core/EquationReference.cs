using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Xml.Linq;

namespace CorrectEqn.Core;

public enum EquationReferenceStyle { Number, Parenthesized }

public sealed class EquationReference
{
    private EquationReference(string label, EquationReferenceStyle style) { this.Label = label; this.Style = style; }
    public string Label { get; }
    public EquationReferenceStyle Style { get; }

    public static string Format(string label, EquationReferenceStyle style)
    {
        if (label is null) throw new ArgumentNullException(nameof(label));
        return style switch
        {
            EquationReferenceStyle.Number => @"\ref{" + label + "}",
            EquationReferenceStyle.Parenthesized => @"\eqref{" + label + "}",
            _ => throw new ArgumentOutOfRangeException(nameof(style)),
        };
    }

    public static EquationReference? TryRead(string selectedText)
    {
        if (selectedText is null) throw new ArgumentNullException(nameof(selectedText));
        var text = selectedText.Trim();
        var reference = ReadAt(text, 0, out var end);
        return end == text.Length ? reference : null;
    }

    private static EquationReference? ReadAt(string text, int start, out int end)
    {
        end = start;
        var tail = text.Substring(start);
        var length = tail.StartsWith(@"\ref{", StringComparison.Ordinal) ? 5
            : tail.StartsWith(@"\eqref{", StringComparison.Ordinal) ? 7 : 0;
        if (length == 0) return null;
        for (var i = start + length; i < text.Length; i++)
        {
            if (text[i] is '{' or LatexMathLocator.Obstacle) return null;
            if (text[i] != '}') continue;
            if (i == start + length) return null;
            end = i + 1;
            return new EquationReference(text.Substring(start + length, i - start - length),
                length == 5 ? EquationReferenceStyle.Number : EquationReferenceStyle.Parenthesized);
        }
        return null;
    }

    public static (int Start, int End)? Find(string text, int caret)
    {
        if (text is null) throw new ArgumentNullException(nameof(text));
        if (caret < 0 || caret > text.Length) throw new ArgumentOutOfRangeException(nameof(caret));
        for (var i = 0; i < text.Length; i++)
        {
            if (text[i] != '\\') continue;
            if (ReadAt(text, i, out var end) is not null)
            {
                if (i < caret && caret <= end) return (i, end);
                i = end - 1;
            }
            else if (i + 1 < text.Length) i++;
        }
        return null;
    }
}

public static class EquationLabels
{
    public const string Prefix = "CEq_";

    public static bool IsReferable(string label)
    {
        if (label is null) throw new ArgumentNullException(nameof(label));
        return EquationReference.TryRead(EquationReference.Format(label, EquationReferenceStyle.Number))?.Label == label;
    }

    public static bool TryGetBookmarkName(string label, out string? name)
    {
        if (label is null) throw new ArgumentNullException(nameof(label));
        name = null;
        if (label.Length == 0) return false;
        var encoded = new StringBuilder();
        foreach (var c in label)
        {
            encoded.Append(c switch
            {
                >= 'a' and <= 'z' or >= '0' and <= '9' => c.ToString(),
                ':' => "_c",
                '-' => "_h",
                '.' => "_d",
                '_' => "_u",
                >= 'A' and <= 'Z' => "_k" + char.ToLowerInvariant(c),
                _ => "_x" + ((int)c).ToString("x4", CultureInfo.InvariantCulture),
            });
            if (encoded.Length > 36) return false;
        }
        name = Prefix + encoded;
        return true;
    }

    public static string? LabelOf(string bookmarkName)
    {
        if (bookmarkName is null) throw new ArgumentNullException(nameof(bookmarkName));
        if (!bookmarkName.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase) || bookmarkName.Length > 40
            || bookmarkName.Any(c => c > 127)) return null;
        var text = bookmarkName.Substring(Prefix.Length).ToLowerInvariant();
        var label = new StringBuilder();
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            if (c is >= 'a' and <= 'z' or >= '0' and <= '9') { label.Append(c); continue; }
            if (c != '_' || ++i == text.Length) return null;
            switch (text[i])
            {
                case 'c': label.Append(':'); break;
                case 'h': label.Append('-'); break;
                case 'd': label.Append('.'); break;
                case 'u': label.Append('_'); break;
                case 'k':
                    if (++i == text.Length || text[i] is < 'a' or > 'z') return null;
                    label.Append(char.ToUpperInvariant(text[i])); break;
                case 'x':
                    if (i + 4 >= text.Length || !ushort.TryParse(text.Substring(i + 1, 4), NumberStyles.AllowHexSpecifier,
                        CultureInfo.InvariantCulture, out var value)) return null;
                    label.Append((char)value); i += 4; break;
                default: return null;
            }
        }
        var result = label.ToString();
        return TryGetBookmarkName(result, out var canonical) && string.Equals(canonical, bookmarkName, StringComparison.OrdinalIgnoreCase)
            ? result : null;
    }

    public static IReadOnlyList<string> Of(XElement paragraph)
    {
        if (paragraph is null) throw new ArgumentNullException(nameof(paragraph));
        return paragraph.DescendantsAndSelf(Omml.W + "bookmarkStart")
            .Select(element => LabelOf((string?)element.Attribute(Omml.W + "name") ?? ""))
            .Where(label => label is not null).Select(label => label!).ToList().AsReadOnly();
    }
}
