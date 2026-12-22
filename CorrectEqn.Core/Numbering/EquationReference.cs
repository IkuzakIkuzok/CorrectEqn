using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;

namespace CorrectEqn.Core.Numbering;

public enum EquationReferenceStyle { Number, Parenthesized, Page }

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
            EquationReferenceStyle.Page => @"\pageref{" + label + "}",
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
        int length;
        EquationReferenceStyle style;
        if (tail.StartsWith(@"\ref{", StringComparison.Ordinal)) (length, style) = (5, EquationReferenceStyle.Number);
        else if (tail.StartsWith(@"\eqref{", StringComparison.Ordinal)) (length, style) = (7, EquationReferenceStyle.Parenthesized);
        else if (tail.StartsWith(@"\pageref{", StringComparison.Ordinal)) (length, style) = (9, EquationReferenceStyle.Page);
        else return null;
        for (var i = start + length; i < text.Length; i++)
        {
            if (text[i] is '{' or LatexMathLocator.Obstacle) return null;
            if (text[i] != '}') continue;
            if (i == start + length) return null;
            end = i + 1;
            return new EquationReference(text.Substring(start + length, i - start - length), style);
        }
        return null;
    }

    public static (int Start, int End)? Find(string text, int caret)
    {
        ArgumentNullException.ThrowIfNull(text);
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
        ArgumentNullException.ThrowIfNull(label);
        return EquationReference.TryRead(EquationReference.Format(label, EquationReferenceStyle.Number))?.Label == label;
    }

    public static bool TryGetBookmarkName(string label, out string? name)
    {
        ArgumentNullException.ThrowIfNull(label);
        name = null;
        // Every character encodes to at least one character.
        if (label.Length is 0 or > MaxEncodedLength) return false;
        var plain = 0;
        while (plain < label.Length && IsPlain(label[plain])) plain++;
        if (plain == label.Length)
        {
            name = Prefix + label;
            return true;
        }
        var encoded = new StringBuilder(Prefix.Length + MaxEncodedLength);
        encoded.Append(Prefix).Append(label, 0, plain);
        for (var i = plain; i < label.Length; i++)
            if (!TryAppendEncoded(encoded, label[i])) return false;
        name = encoded.ToString();
        return true;
    }

    public static string? LabelOf(string bookmarkName)
    {
        if (bookmarkName is null) throw new ArgumentNullException(nameof(bookmarkName));
        if (bookmarkName.Length > Prefix.Length + MaxEncodedLength
            || !bookmarkName.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase)) return null;
        foreach (var c in bookmarkName)
            if (c > 127) return null;
        var plain = Prefix.Length;
        while (plain < bookmarkName.Length && IsPlain(bookmarkName[plain])) plain++;
        if (plain == bookmarkName.Length) return plain == Prefix.Length ? null : bookmarkName.Substring(Prefix.Length);
        var label = new StringBuilder(MaxEncodedLength);
        label.Append(bookmarkName, Prefix.Length, plain - Prefix.Length);
        for (var i = plain; i < bookmarkName.Length; i++)
        {
            var c = ToLower(bookmarkName[i]);
            if (IsPlain(c)) { label.Append(c); continue; }
            if (c != '_' || ++i == bookmarkName.Length) return null;
            switch (ToLower(bookmarkName[i]))
            {
                case 'c': label.Append(':'); break;
                case 'h': label.Append('-'); break;
                case 'd': label.Append('.'); break;
                case 'u': label.Append('_'); break;
                case 'k':
                    if (++i == bookmarkName.Length) return null;
                    var letter = ToLower(bookmarkName[i]);
                    if (!IsLower(letter)) return null;
                    label.Append(ToUpper(letter)); break;
                case 'x':
                    // A character with a shorter form is not canonical.
                    if (i + 4 >= bookmarkName.Length || !TryReadHex(bookmarkName, i + 1, out var value) || HasShorterForm(value)) return null;
                    label.Append(value); i += 4; break;
                default: return null;
            }
        }
        return label.ToString();
    }

    private const int MaxEncodedLength = 36;
    private const string HexDigits = "0123456789abcdef";

    private static bool IsLower(char c) => c is >= 'a' and <= 'z';

    private static bool IsUpper(char c) => c is >= 'A' and <= 'Z';

    // Characters written as themselves in a bookmark name.
    private static bool IsPlain(char c) => IsLower(c) || c is >= '0' and <= '9';

    private static bool HasShorterForm(char c) => IsPlain(c) || IsUpper(c) || c is ':' or '-' or '.' or '_';

    // On ASCII letters these are ToLowerInvariant and ToUpperInvariant; bookmark names are ASCII here.
    private static char ToLower(char c) => IsUpper(c) ? (char)(c + ('a' - 'A')) : c;

    private static char ToUpper(char c) => IsLower(c) ? (char)(c - ('a' - 'A')) : c;

    // Appends the encoding of c, unless it would make the encoded part longer than MaxEncodedLength.
    private static bool TryAppendEncoded(StringBuilder encoded, char c)
    {
        var room = Prefix.Length + MaxEncodedLength - encoded.Length;
        if (IsPlain(c))
        {
            if (room < 1) return false;
            encoded.Append(c);
            return true;
        }
        if (IsUpper(c))
        {
            if (room < 3) return false;
            encoded.Append('_').Append('k').Append(ToLower(c));
            return true;
        }
        switch (c)
        {
            case ':': return TryAppendEscape(encoded, room, 'c');
            case '-': return TryAppendEscape(encoded, room, 'h');
            case '.': return TryAppendEscape(encoded, room, 'd');
            case '_': return TryAppendEscape(encoded, room, 'u');
            default:
                if (room < 6) return false;
                encoded.Append('_').Append('x');
                for (var shift = 12; shift >= 0; shift -= 4) encoded.Append(HexDigits[(c >> shift) & 0xF]);
                return true;
        }
    }

    private static bool TryAppendEscape(StringBuilder encoded, int room, char letter)
    {
        if (room < 2) return false;
        encoded.Append('_').Append(letter);
        return true;
    }

    private static bool TryReadHex(string text, int start, out char value)
    {
        value = '\0';
        var result = 0;
        for (var i = start; i < start + 4; i++)
        {
            var c = ToLower(text[i]);
            var digit = HexDigits.IndexOf(c);
            if (digit < 0) return false;
            result = (result << 4) | digit;
        }
        value = (char)result;
        return true;
    }

    public static IReadOnlyList<string> Of(XElement paragraph)
    {
        if (paragraph is null) throw new ArgumentNullException(nameof(paragraph));
        return paragraph.DescendantsAndSelf(Omml.W + "bookmarkStart")
            .Select(element => LabelOf((string?)element.Attribute(Omml.W + "name") ?? ""))
            .Where(label => label is not null).Select(label => label!).ToList().AsReadOnly();
    }
}
