using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Parsing;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Writing;

public sealed class OmmlNotWritableException : Exception
{
    internal OmmlNotWritableException(string construct) : base(construct)
    {
        this.Construct = construct;
    }

    public string Construct { get; }
}

public static partial class OmmlLatexWriter
{
    public static string Write(XElement oMath, MathMode mode) => Write(oMath, mode, LatexMacros.Empty);

    public static string Write(XElement oMath, MathMode mode, LatexMacros macros)
    {
        ArgumentNullException.ThrowIfNull(oMath);
        ArgumentNullException.ThrowIfNull(macros);
        if (oMath.Name != M + "oMath") throw Unsupported(oMath);
        var math = Normalize(oMath, mode);
        // Word drops the italic style from every math run, function names and digits included,
        // so the comparison ignores it.
        var expected = ItalicStyles(math).Any() ? Normalize(oMath, mode, keepItalic: false) : math;
        var groups = new Grouping();
        var style = new Style(groups, mode == MathMode.Display, mode == MathMode.Display);
        string Render()
        {
            groups.Reset();
            var text = SpellLowDots(Sequence(math, style));
            return text.Length == 0 || text.EndsWith(@"\ ", StringComparison.Ordinal) ? text + "{}" : text;
        }

        // Check the entire tree, including properties and extra children that have no LaTeX
        // spelling. Never offer a replacement that would silently discard part of an equation.
        bool Matches(string text, bool required = false)
        {
            try
            {
                var paragraph = OmmlConverter.Convert(new LatexInput(text, mode), macros);
                var actual = Normalize(paragraph.Descendants(M + "oMath").First(), mode, keepItalic: false);
                if (XNode.DeepEquals(expected, actual)) return true;
                if (required) throw Unsupported(Difference(expected, actual));
            }
            catch (LatexConversionException error)
            {
                if (required) throw new OmmlNotWritableException(error.Detail ?? "m:oMath");
            }
            return false;
        }

        var compact = Render();
        var choices = groups.Choices;
        if (Matches(compact, required: choices.Count == 0)) return compact;

        // Start from explicit scopes, then remove each redundant group in context.
        // Re-rendering also restores token separators, e.g. \sin{x} becomes \sin x.
        var result = Render();
        Matches(result, required: true);
        bool TrySpelling(int index, Spelling spelling)
        {
            choices[index] = spelling;
            var candidate = Render();
            if (!Matches(candidate)) return false;
            result = candidate;
            return true;
        }

        for (var i = 0; i < choices.Count; i++)
        {
            var original = choices[i];
            if (TrySpelling(i, Spelling.Compact)) continue;
            // Either edge of a relation, or a thin space after punctuation, may be explicit.
            if (original == Spelling.GroupedWithBothSpaces
                && (TrySpelling(i, Spelling.KeepLeft) || TrySpelling(i, Spelling.KeepRight))) continue;
            if (original is Spelling.GroupedWithSpace or Spelling.GroupedWithBothSpaces
                && TrySpelling(i, Spelling.ExplicitSpace)) continue;
            choices[i] = original;
        }
        return result;
    }

    // Grouping and canonical command names determine which token follows each low ellipsis.
    private static string SpellLowDots(string text)
    {
        if (text.IndexOf(@"\dots", StringComparison.Ordinal) < 0) return text;
        StringBuilder? result = null;
        var copied = 0;
        for (var start = 0; start < text.Length;)
        {
            start = text.IndexOf('\\', start);
            if (start < 0) break;
            var end = LatexLexer.ControlSequenceEnd(text, start, text.Length);
            var token = text.Substring(start, end - start);
            if (token == @"\dots" && LatexDots.UseCentredDots(text, end, text.Length))
            {
                result ??= new StringBuilder();
                result.Append(text, copied, start - copied).Append(@"\ldots");
                copied = end;
            }
            // Raw arguments such as labels can contain a literal \dots.
            if (LatexParser.HasTextArgument(token) && end < text.Length && text[end] == '{')
                end = LatexLexer.RawGroupEnd(text, end + 1, text.Length) + 1;
            start = end;
        }
        return result is null ? text : result.Append(text, copied, text.Length - copied).ToString();
    }

    private enum Spelling { Compact, Grouped, GroupedWithSpace, GroupedWithBothSpaces, ExplicitSpace, KeepLeft, KeepRight }

    // Only optional groups participate. Their order follows the OMML traversal,
    // independent of the spelling chosen on any particular pass.
    private sealed class Grouping
    {
        private int index;
        internal List<Spelling> Choices { get; } = [];

        internal void Reset() => this.index = 0;

        internal Spelling Choose(Spelling fallback)
        {
            var position = this.index++;
            if (position < this.Choices.Count) return this.Choices[position];
            // First pass: try the shortest spelling and record its fallback.
            this.Choices.Add(fallback);
            return Spelling.Compact;
        }

        internal string Group(string text, bool thinSpace = false) =>
            Choose(thinSpace ? Spelling.GroupedWithSpace : Spelling.Grouped) switch
            {
                Spelling.Grouped => Braces(text),
                Spelling.GroupedWithSpace => Braces(text) + @"\,",
                Spelling.ExplicitSpace => text + @"\,",
                _ => text,
            };
    }

    private static XElement Difference(XElement expected, XElement actual)
    {
        if (expected.Name != actual.Name) return expected;
        using var children = actual.Elements().GetEnumerator();
        foreach (var child in expected.Elements())
        {
            if (!children.MoveNext()) return child;
            if (!XNode.DeepEquals(child, children.Current)) return Difference(child, children.Current);
        }
        return expected;
    }

    private static OmmlNotWritableException Unsupported(XElement node) =>
        new(node.Name.Namespace == M ? "m:" + node.Name.LocalName
            : node.Name.Namespace == W ? "w:" + node.Name.LocalName : node.Name.ToString());

    private static XElement Child(XElement node, string name) => node.Element(M + name) ?? throw Unsupported(node);

    private static string? Value(XElement? parent, string name) => (string?)parent?.Element(M + name)?.Attribute(M + "val");

    private static string? Property(XElement node, string name) => Value(node.Element(M + (node.Name.LocalName + "Pr")), name);

    private static bool IsOperatorName(XElement run)
    {
        foreach (var ancestor in run.Ancestors())
        {
            if (ancestor.Name.Namespace != M) continue;
            if (ancestor.Name.LocalName == "fName") return true;
            if (ancestor.Name.LocalName is "sub" or "sup" or "lim") return false;
        }
        return false;
    }

    private static IEnumerable<XElement> ItalicStyles(XElement math) =>
        math.Descendants(M + "r").Elements(M + "rPr").Elements(M + "sty").Where(s => (string?)s.Attribute(M + "val") == "i");

    private static XElement Normalize(XElement source, MathMode mode, bool keepItalic = true)
    {
        var math = new XElement(source);
        math.DescendantsAndSelf().Attributes().Where(a => a.IsNamespaceDeclaration || a.Name == XNamespace.Xml + "space").Remove();
        math.DescendantNodes().OfType<XText>().Where(t => t.Parent?.Name != M + "t" && string.IsNullOrWhiteSpace(t.Value)).Remove();
        if (!keepItalic) ItalicStyles(math).Remove();
        foreach (var properties in math.Descendants(W + "rPr").ToList())
        {
            var text = properties.Parent is { } run && IsNormalText(run);
            foreach (var property in properties.Elements().ToList())
            {
                if (property.Name == W + "color") continue;
                if (text && (property.Name == W + "b" || property.Name == W + "i")
                    && (string?)property.Attribute(W + "val") is null or "1" or "true" or "on")
                    property.SetAttributeValue(W + "val", null);
                else property.Remove();
            }
            if (!properties.HasElements) properties.Remove();
        }
        var numberMarkup = new HashSet<XElement>();
        if (mode == MathMode.Display && math.Element(M + "eqArr") is { } array
            && !math.Elements().Skip(1).Any() && Property(array, "maxDist") == "1")
        {
            foreach (var row in array.Elements(M + "e")) NormalizeNumbering(row, numberMarkup);
        }
        foreach (var node in math.Descendants().ToList())
        {
            if (numberMarkup.Contains(node)) continue;
            if (node.Name.Namespace == W && (node.Name == W + "rPr"
                || node.Parent?.Name == W + "rPr" && node.Name.LocalName is "color" or "b" or "i"))
                continue;
            if (node.Name.Namespace != M) throw Unsupported(node);
            if (node.Name == M + "ctrlPr")
            {
                // Only a structure's own characters have a visible control color. Word also
                // writes control properties on boxes and at the end of filled arguments.
                var properties = node.Parent!;
                node.Remove();
                if (properties.Parent is { } structure && DrawsCharacters(structure)
                    && properties.Name == M + (structure.Name.LocalName + "Pr")
                    && node.Element(W + "rPr")?.Element(W + "color") is { } color)
                {
                    // The parent has already had its omitted defaults restored. Keep ctrlPr last.
                    properties.Add(E("ctrlPr", new XElement(W + "rPr", color)));
                    if (!TakesColor(structure)) throw Unsupported(node);
                }
                continue;
            }
            // Word omits defaults that determine which bar or group command to write.
            if (node.Name == M + "bar" && node.Element(M + "barPr") is null)
                node.AddFirst(E("barPr", Val("pos", "bot")));
            if (node.Name == M + "barPr" && node.Element(M + "pos") is null)
                node.AddFirst(Val("pos", "bot"));
            const string bottomCurlyBracket = "\u23DF"; // BOTTOM CURLY BRACKET
            if (node.Name == M + "groupChr" && node.Element(M + "groupChrPr") is null)
                node.AddFirst(E("groupChrPr", Val("chr", bottomCurlyBracket), Val("pos", "bot"), Val("vertJc", "top")));
            if (node.Name == M + "groupChrPr")
            {
                if (node.Element(M + "chr") is null) node.AddFirst(Val("chr", bottomCurlyBracket));
                if (node.Element(M + "vertJc") is null) node.Add(Val("vertJc", "top"));
                if (node.Element(M + "pos") is null) Child(node, "vertJc").AddBeforeSelf(Val("pos", "bot"));
            }
            var defaultValue = (node.Parent?.Name.LocalName, node.Name.LocalName) switch
            {
                ("radPr", "degHide") or ("naryPr", "subHide" or "supHide") => "0",
                ("dPr", "begChr") => "(",
                ("dPr", "sepChr") => "|",
                ("dPr", "endChr") => ")",
                ("naryPr", "chr") => "∫",
                ("accPr", "chr") => "\u0302",
                _ => null,
            };
            if (defaultValue is not null && XNode.DeepEquals(node, Val(node.Name.LocalName, defaultValue))) node.Remove();
        }
        foreach (var matrix in math.Descendants(M + "m"))
        {
            var columns = matrix.Element(M + "mr")?.Elements(M + "e").Count() ?? 0;
            var groups = matrix.Element(M + "mPr")?.Element(M + "mcs");
            if (groups is not null && XNode.DeepEquals(groups, E("mcs", E("mc", E("mcPr",
                Val("count", columns.ToString(System.Globalization.CultureInfo.InvariantCulture)), Val("mcJc", "center"))))))
                groups.Remove();
        }
        math.Descendants().Where(e => e.Name.LocalName.EndsWith("Pr", StringComparison.Ordinal)
            && !e.HasAttributes && !e.Nodes().Any() && e.Parent?.Name.LocalName + "Pr" == e.Name.LocalName).Remove();
        foreach (var run in math.Descendants(M + "r").Where(r => r.Element(M + "rPr")?.Element(M + "scr") is not null).ToList())
            SplitMathAlphabetRun(run);
        XElement? first = null;
        var merged = new StringBuilder();
        foreach (var run in math.Descendants(M + "r").ToList())
        {
            if (run.Element(W + "fldChar") is not null) continue;
            var text = Child(run, "t");
            if (run.Elements().Any(e => e != text && e.Name != W + "rPr" && e.Name != M + "rPr") || text.HasElements)
                throw Unsupported(run);
            if (text.Value.Length == 0)
            {
                run.Remove();
                continue;
            }
            if (run.Element(M + "rPr")?.Element(M + "nor") is null && !IsOperatorName(run))
            {
                text.Value = text.Value
                    .Replace('-', '\u2212') // MINUS SIGN
                    .Replace('*', '\u2217') // ASTERISK OPERATOR
                    .Replace('\'', '\u2032'); // PRIME
            }
            if (first is not null && run.PreviousNode == first
                && XNode.DeepEquals(first.Element(M + "rPr"), run.Element(M + "rPr"))
                && XNode.DeepEquals(first.Element(W + "rPr"), run.Element(W + "rPr")))
            {
                merged.Append(text.Value);
                run.Remove();
            }
            else
            {
                if (first is not null && merged.Length > 0) Child(first, "t").Value += merged.ToString();
                first = run;
                merged.Clear();
            }
        }
        if (first is not null && merged.Length > 0) Child(first, "t").Value += merged.ToString();
        return math;
    }

    // Word merges neighbouring punctuation and even the number separator into a math
    // alphabet run. Restore them before merging runs with matching properties.
    private static void SplitMathAlphabetRun(XElement run)
    {
        var properties = Child(run, "rPr");
        // Word keeps the function name in one run, even when it contains spaces or punctuation.
        if (properties.Element(M + "nor") is not null || properties.Element(M + "sty") is not null || IsOperatorName(run)
            || run.Element(M + "t") is not { } text || text.HasElements
            || run.Elements().Any(e => e != text && e.Name != M + "rPr" && e.Name != W + "rPr")) return;

        var value = text.Value;
        bool KeepsAlphabet(int i) => char.IsLetterOrDigit(value, i)
            || (value[i] == '.' && i > 0 && i + 1 < value.Length
                && value[i - 1] is >= '0' and <= '9' && value[i + 1] is >= '0' and <= '9');

        if (value.Length == 0) return;
        var pieces = new List<XElement>();
        var start = 0;
        while (start < value.Length)
        {
            var keep = KeepsAlphabet(start);
            var end = start;
            do
            {
                end += char.IsSurrogatePair(value, end) ? 2 : 1;
            } while (end < value.Length && KeepsAlphabet(end) == keep);
            if (keep && start == 0 && end == value.Length) return;

            var piece = new XElement(run);
            Child(piece, "t").Value = value.Substring(start, end - start);
            if (!keep)
            {
                var pieceProperties = Child(piece, "rPr");
                pieceProperties.Elements(M + "scr").Remove();
                if (!pieceProperties.HasAttributes && !pieceProperties.Nodes().Any()) pieceProperties.Remove();
            }
            pieces.Add(piece);
            start = end;
        }
        run.ReplaceWith(pieces);
    }

    private static Dictionary<string, string> Reverse(IReadOnlyDictionary<string, string> commands) =>
        commands.GroupBy(pair => pair.Value).ToDictionary(group => group.Key, group => @"\" + group.First().Key);

    private static readonly Dictionary<string, string> Characters = Reverse(LatexSymbols.Characters);
    private static readonly Dictionary<string, string> Accents = Reverse(LatexSymbols.Accents);
    private static readonly Dictionary<string, string> Operators = Reverse(LatexSymbols.Nary);

    private static string Braces(string text) => "{" + text + "}";

    // A control word only needs a separator when the next token starts with an ASCII letter.
    private static void Append(StringBuilder result, string text)
    {
        if (result.Length > 0 && text.Length > 0 && LatexLexer.IsLetter(text[0]))
        {
            var i = result.Length - 1;
            while (i >= 0 && LatexLexer.IsLetter(result[i])) i--;
            if (i >= 0 && i < result.Length - 1 && result[i] == '\\') result.Append(' ');
        }
        result.Append(text);
    }

    private static string Join(string first, string second)
    {
        var result = new StringBuilder(first);
        Append(result, second);
        return result.ToString();
    }

    private static string Character(string value, bool upright = false) => value switch
    {
        "{" or "}" or "#" or "%" or "&" or "_" or "$" => @"\" + value,
        "|" => "|",
        "\u2212" => "-", // MINUS SIGN
        "\u2217" => "*", // ASTERISK OPERATOR
        "\u2032" => "'", // PRIME
        "\u2033" => "''", // DOUBLE PRIME
        " " => @"\ ",
        "\u2009" => @"\,",
        "\u205f" => @"\:",
        "\u2004" => @"\;",
        "\u2002" => @"\enspace",
        "\u2003" => @"\quad",
        "\u00a0" => @"\nobreakspace",
        _ when Characters.TryGetValue(value, out var command) =>
            !upright && LatexSymbols.UppercaseGreek.Contains(command.Substring(1)) ? @"\var" + command.Substring(1) : command,
        _ when value is "-" or "*" or "'" or "~" or "^" || char.IsWhiteSpace(value[0]) =>
            throw new OmmlNotWritableException($"U+{(int)value[0]:X4} in m:t"),
        _ => value,
    };

    private static bool DrawsCharacters(XElement node) => node.Name.Namespace == M
        && node.Name.LocalName is "acc" or "bar" or "borderBox" or "d" or "f" or "groupChr" or "nary" or "rad";

    // A switch colors every run and every structure with characters that lacks its own color.
    private static bool TakesColor(XElement element) =>
        element.Descendants(M + "r").All(run => Color(run) is not null)
        && element.Descendants().Where(DrawsCharacters).All(node => ControlColor(node) is not null);

    private static string? ControlColor(XElement node) => Color(node.Element(M + (node.Name.LocalName + "Pr"))?.Element(M + "ctrlPr"));

    private static string? Color(XElement? node) => (string?)node?.Element(W + "rPr")?.Element(W + "color")?.Attribute(W + "val");

    private static string NormalText(XElement run, string value)
    {
        var properties = run.Element(W + "rPr");
        var bold = properties?.Element(W + "b") is not null;
        var italic = properties?.Element(W + "i");
        if (bold && italic is not null) throw Unsupported(italic);
        var command = bold ? @"\textbf" : italic is not null ? @"\textit" : @"\text";

        // Escaping a legacy unboxed ampersand or hash here would add a box on reconversion.
        var unboxed = value is "&" or "#" && run.Parent?.Name == M + "e" && run.Parent.Parent?.Name == M + "eqArr";
        return command + Braces(unboxed ? value : EscapeText(value));
    }

    private static string EscapeText(string value)
    {
        var result = new StringBuilder();
        for (var i = 0; i < value.Length; i++)
        {
            var c = value[i];
            if (c == '\\')
            {
                result.Append(@"\textbackslash");
                if (i + 1 < value.Length && (LatexLexer.IsLetter(value[i + 1]) || value[i + 1] == ' '))
                    result.Append("{}");
            }
            else
            {
                if (c is '&' or '%' or '$' or '#' or '_' or '{' or '}') result.Append('\\');
                result.Append(c);
            }
        }
        return result.ToString();
    }

    private static string RunText(XElement run, Style styleContext, bool boxed = false, bool includeFont = true)
    {
        var properties = run.Element(M + "rPr");
        var value = Child(run, "t").Value;
        if (properties?.Element(M + "nor") is not null) return NormalText(run, value);
        var style = Value(properties, "sty");
        var script = Value(properties, "scr");
        var result = new StringBuilder();
        for (var i = 0; i < value.Length; i++)
        {
            var c = value[i].ToString();
            if (char.IsSurrogatePair(value, i)) c += value[++i];
            var thinSpace = c is "," or ";" && i + 1 < value.Length && value[i + 1] == '\u2009';
            var token = c switch
            {
                ":" when boxed => ":",
                "△" when boxed => @"\triangle",
                "," or ";" => styleContext.Groups.Group(c, thinSpace),
                "\u2032" when i + 1 < value.Length && value[i + 1] is '\u2032' or '\u2033' => styleContext.Groups.Group("'"), // PRIME, DOUBLE PRIME
                _ => Character(c, style is not null || script is not null),
            };
            if (i > 0 && LatexLexer.IsLetter(c[0]) && LatexLexer.IsLetter(value[i - 1])) result.Append(token);
            else Append(result, token);
            if (thinSpace) i++;
        }
        if (boxed || !includeFont) return result.ToString();
        // Restore an unstyled run only if the enclosing command would change it. Math alphabets leave signs alone.
        if (style is null && script is null && (styleContext.Scope == FontScope.Styled
            || styleContext.Scope == FontScope.Alphabet && value.Any(char.IsLetterOrDigit)))
            return @"\mathit" + Braces(result.ToString());
        return WithFont(result.ToString(), run);
    }

    private static bool UsesBoldSymbol(string? style, string? script) => style == "bi" || script is not null && style == "b";

    private static string WithFont(string text, XElement run)
    {
        var properties = run.Element(M + "rPr");
        var style = Value(properties, "sty");
        var script = Value(properties, "scr");
        var font = script switch
        {
            "sans-serif" => "mathsf",
            "monospace" => "mathtt",
            "double-struck" => "mathbb",
            "script" => "mathcal",
            "fraktur" => "mathfrak",
            null => style switch { "p" => "mathrm", "i" => "mathit", "b" => "mathbf", _ => null },
            _ => throw Unsupported(run),
        };
        if (font is not null) text = @"\" + font + Braces(text);
        if (UsesBoldSymbol(style, script)) text = @"\boldsymbol" + Braces(text);
        return text;
    }
}
