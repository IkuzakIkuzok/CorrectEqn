using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Writing;

public static partial class OmmlLatexWriter
{
    // How an enclosing font command affects a run without its own font.
    private enum FontScope { None, Italic, Alphabet, Styled }

    private readonly struct Style(Grouping groups, bool display, bool fullSize, int level = 0, string indent = "",
        FontScope scope = FontScope.None, bool switched = false)
    {
        internal Grouping Groups { get; } = groups;
        internal bool Display { get; } = display;
        internal bool FullSize { get; } = fullSize;
        internal int Level { get; } = level;
        internal string Indent { get; } = indent;
        internal FontScope Scope { get; } = scope;
        // Inside a size switch or smallmatrix, where the parser accepts no other matrix environment.
        internal bool Switched { get; } = switched;
        internal Style Script => WithSize(false, false, Math.Min(2, this.Level + 1));
        internal Style Fraction => this.Display ? WithSize(false, this.FullSize) : this.Script;
        internal Style Indented =>
            new(this.Groups, this.Display, this.FullSize, this.Level, this.Indent + EditorIndent.Unit, this.Scope, this.Switched);
        internal Style InScope(FontScope font) =>
            new(this.Groups, this.Display, this.FullSize, this.Level, this.Indent, font, this.Switched);
        internal Style InSwitch => new(this.Groups, this.Display, this.FullSize, this.Level, this.Indent, this.Scope, true);

        internal Style WithSize(bool display, bool fullSize, int level = 0) =>
            new(this.Groups, display, fullSize, level, this.Indent, this.Scope, this.Switched);
    }

    private static string Sequence(XElement parent, Style style) => Sequence(parent.Elements(), style);

    private static string Sequence(IEnumerable<XElement> elements, Style style)
    {
        var nodes = elements.Where(e => e.Name != M + "argPr" && !IsBreaker(e)).ToArray();
        var result = new StringBuilder();
        for (var i = 0; i < nodes.Length; i++)
        {
            var node = nodes[i];
            if (node.Name == M + "r")
            {
                var properties = node.Element(M + "rPr");
                if (properties is not null && properties.Element(M + "nor") is null && i + 1 < nodes.Length
                    && XNode.DeepEquals(properties, nodes[i + 1].Element(M + "rPr")))
                {
                    // The same font can span several colors after Word merges like runs.
                    var styled = new StringBuilder();
                    do
                    {
                        var run = nodes[i];
                        Append(styled, Colored(RunText(run, style, includeFont: false), Color(run), style));
                        i++;
                    } while (i < nodes.Length && XNode.DeepEquals(properties, nodes[i].Element(M + "rPr")));
                    i--;
                    Append(result, WithFont(styled.ToString(), node));
                    continue;
                }
                var color = Color(node);
                var runs = new StringBuilder(RunText(node, style));
                while (i + 1 < nodes.Length && nodes[i + 1].Name == M + "r" && Color(nodes[i + 1]) == color)
                    Append(runs, RunText(nodes[++i], style));
                Append(result, Colored(runs.ToString(), color, style));
            }
            else if (IsRelationPart(node))
            {
                AppendRelation(result, nodes, ref i, style);
            }
            else
            {
                var text = Colored(Structure(node, style), ControlColor(node), style);
                // Functions and large operators consume following items. End their scope explicitly.
                if (i + 1 < nodes.Length && node.Name.LocalName is "func" or "nary") text = style.Groups.Group(text);
                Append(result, text);
            }
        }
        return result.ToString();
    }

    private static string Colored(string text, string? color, Style style) =>
        color is null ? text : style.Groups.Group(@"\color[HTML]" + Braces(color) + text);

    private static bool IsBreaker(XElement node) => node.Name == M + "phant" && XNode.DeepEquals(node, ZeroSizePhantom());

    private static string Argument(XElement node, Style style, string name = "e") => Braces(Sequence(Child(node, name), style));

    private static string Optional(string text, Style style) => "[" + (text.Contains("]") ? style.Groups.Group(text) : text) + "]";

    private static string Structure(XElement node, Style style)
    {
        switch (node.Name.LocalName)
        {
            case "sSub":
            case "sSup":
            case "sSubSup":
                var basis = Sequence(Child(node, "e"), style);
                if (basis.Length != 1 || !char.IsLetterOrDigit(basis[0])) basis = style.Groups.Group(basis);
                return basis + Scripts(node, style);
            case "sPre":
                if (Child(node, "e").Element(M + "nary") is { } nary && IsSideset(nary))
                {
                    // The operator's switch before \sideset must also cover the left corners.
                    var control = nary.Element(M + "naryPr")?.Element(M + "ctrlPr");
                    if (control is not null && !TakesColor(node)) throw Unsupported(control);
                    return Colored(Sideset(nary, node, style), Color(control), style);
                }
                return @"\prescript" + Argument(node, style.Script, "sup") + Argument(node, style.Script, "sub") + Argument(node, style);
            case "f":
                return Fraction(node, style);
            case "rad":
                var degree = Property(node, "degHide") == "1" ? "" : Optional(Sequence(Child(node, "deg"), style.Script.Script), style);
                return @"\sqrt" + degree + Argument(node, style);
            case "acc":
                var accent = Property(node, "chr") ?? "\u0302";
                if (!Accents.TryGetValue(accent, out var command)) throw Unsupported(node);
                return command + Argument(node, style);
            case "bar":
                return (Property(node, "pos") == "top" ? @"\overline" : @"\underline") + Argument(node, style);
            case "borderBox":
                var box = (Property(node, "strikeBLTR"), Property(node, "strikeTLBR")) switch
                {
                    ("1", "1") => @"\xcancel",
                    ("1", _) => @"\cancel",
                    (_, "1") => @"\bcancel",
                    _ => @"\boxed",
                };
                return box + Argument(node, box == @"\boxed" ? style.WithSize(true, style.FullSize) : style);
            case "phant":
                var phantom = (Property(node, "show"), Property(node, "zeroWid"), Property(node, "zeroAsc"), Property(node, "zeroDesc")) switch
                {
                    ("0", "1", _, _) => @"\vphantom",
                    ("0", _, "1", _) => @"\hphantom",
                    ("0", _, _, _) => @"\phantom",
                    (_, "1", _, _) => @"\mathrlap",
                    (_, _, "1", "1") => @"\smash",
                    (_, _, "1", _) => @"\smash[t]",
                    (_, _, _, "1") => @"\smash[b]",
                    _ => throw Unsupported(node),
                };
                return phantom + Argument(node, style);
            case "box":
                return SizeBox(node, style);
            case "groupChr":
                return GroupCharacter(node, style);
            case "limLow":
            case "limUpp":
                var lower = node.Name == M + "limLow";
                var basisNodes = Child(node, "e").Elements().Where(e => !IsBreaker(e)).ToArray();
                if (basisNodes.Length == 1 && basisNodes[0].Name == M + "groupChr"
                    && Property(basisNodes[0], "chr") == (lower ? "⏟" : "⏞"))
                {
                    // Fall back to a separate limit if the brace's switch would recolor it.
                    var color = ControlColor(basisNodes[0]);
                    if (color is null || TakesColor(Child(node, "lim")))
                        return Colored(GroupCharacter(basisNodes[0], style) + (lower ? "_" : "^") + Argument(node, style.Script, "lim"),
                            color, style);
                }
                return (lower ? @"\underset" : @"\overset") + Argument(node, style.Script, "lim") + Argument(node, style);
            case "func":
                return Function(node, style);
            case "nary":
                return Operator(node, style);
            case "d":
                return Delimiters(node, style);
            case "m":
                return Matrix(node, style);
            case "eqArr":
                return EquationArray(node, style);
            default:
                throw Unsupported(node);
        }
    }

    private static string Scripts(XElement node, Style style)
    {
        var sub = node.Element(M + "sub") is null || Property(node, "subHide") == "1" ? "" : "_" + Argument(node, style.Script, "sub");
        var sup = node.Element(M + "sup") is null || Property(node, "supHide") == "1" ? "" : "^" + Argument(node, style.Script, "sup");
        return sub + sup;
    }

    private static string Fraction(XElement node, Style style, (string Left, string Right)? delimiters = null)
    {
        var numerator = Child(node, "num");
        var denominator = Child(node, "den");
        if (Property(node, "type") == "skw")
            return @"\sfrac" + Braces(Sequence(numerator, style.Fraction)) + Braces(Sequence(denominator, style.Fraction));

        // In a full-size display context the parser puts each nonempty text-style part
        // inside a size -1 box. Recreate these with the fraction command itself.
        var name = Property(node, "type") == "noBar" ? "binom" : "frac";
        var partStyle = style.Fraction;
        if (style.FullSize)
        {
            static bool Reduced(XElement part) => !part.HasElements ||
                part.Elements().Count() == 1 && Size(part.Elements().First()) == "-1";
            if (Reduced(numerator) && Reduced(denominator))
            {
                numerator = numerator.Element(M + "box")?.Element(M + "e") ?? numerator;
                denominator = denominator.Element(M + "box")?.Element(M + "e") ?? denominator;
                if (style.Display) name = "t" + name;
                partStyle = style.Script;
            }
            else if (!style.Display)
            {
                name = "d" + name;
                partStyle = style.WithSize(false, true);
            }
        }
        // A stack without a rule is \binom only between parentheses; otherwise \genfrac spells its delimiters.
        if (name.EndsWith("binom", StringComparison.Ordinal) && delimiters != ("(", ")"))
        {
            var (left, right) = delimiters ?? ("", "");
            var level = name[0] switch { 'd' => "0", 't' => "1", _ => "" };
            return @"\genfrac" + Braces(delimiters is null ? "" : DelimiterToken(left)) + Braces(delimiters is null ? "" : DelimiterToken(right))
                + "{0pt}" + Braces(level) + Braces(Sequence(numerator, partStyle)) + Braces(Sequence(denominator, partStyle));
        }
        return @"\" + name + Braces(Sequence(numerator, partStyle)) + Braces(Sequence(denominator, partStyle));
    }

    private static string? Size(XElement node) => Value(node.Element(M + "e")?.Element(M + "argPr"), "argSz");

    private static string SizeBox(XElement node, Style style)
    {
        var content = Child(node, "e");
        var (command, target) = SizeSwitch(node, style);
        if (target.Level == 1 && content.Element(M + "m") is { } matrix && content.Elements().Count() == 2)
            return Matrix(matrix, style, "smallmatrix");
        return style.Groups.Group(Join(command, Sequence(content, target)));
    }

    private static (string Command, Style Target) SizeSwitch(XElement node, Style style)
    {
        var level = style.Level - (Size(node) switch
        {
            "-2" => -2,
            "-1" => -1,
            "1" => 1,
            _ => throw Unsupported(node),
        });
        var command = level switch
        {
            0 => @"\textstyle",
            1 => @"\scriptstyle",
            2 => @"\scriptscriptstyle",
            _ => throw Unsupported(node),
        };
        return (command, style.WithSize(false, false, level).InSwitch);
    }

    private static string GroupCharacter(XElement node, Style style)
    {
        var name = Property(node, "chr") switch
        {
            "⏞" or "⏟" => "brace",
            "⎴" or "⎵" => "bracket",
            "⏜" or "⏝" => "paren",
            "→" => "rightarrow",
            "←" => "leftarrow",
            "↔" => "leftrightarrow",
            _ => throw Unsupported(node),
        };
        return (Property(node, "pos") == "top" ? @"\over" : @"\under") + name + Argument(node, style);
    }

    private static string OperatorName(XElement node) =>
        Operators.TryGetValue(Property(node, "chr") ?? "∫", out var name) ? name : throw Unsupported(node);

    private static bool IsSideset(XElement node) => Child(node, "e").Elements().Any(IsBreaker);

    private static string Sideset(XElement node, XElement? left, Style style)
    {
        var corners = left is null ? "" : Scripts(left, style);
        if (left is not null && corners == "_{}^{}") corners = "_{}";
        return @"\sideset" + Braces(corners) + Braces(Scripts(node, style)) + OperatorName(node);
    }

    private static string Operator(XElement node, Style style)
    {
        if (IsSideset(node)) return Sideset(node, null, style);
        var name = OperatorName(node);
        var limits = Property(node, "limLoc") == "undOvr";
        if (limits == name.Contains("int")) name += limits ? @"\limits" : @"\nolimits";
        var operand = Sequence(Child(node, "e"), style);
        if (operand.Length != 0) operand = style.Groups.Group(operand);
        return Join(name + Scripts(node, style), operand);
    }

    private static readonly Dictionary<string, string> LimitCommands =
        LatexSymbols.LimitFunctions.ToDictionary(LatexSymbols.LimitFunctionName, command => @"\" + command);

    private static string OperatorNameSpelling(string value)
    {
        var text = new StringBuilder();
        for (var i = 0; i < value.Length; i++)
        {
            var c = value[i].ToString();
            if (char.IsSurrogatePair(value, i)) c += value[++i];
            var token = c switch
            {
                @"\" => @"\backslash",
                "~" or "^" => throw new OmmlNotWritableException($"U+{(int)c[0]:X4} in an operator name"),
                "{" or "}" or "#" or "%" or "&" or "_" or "$" or " " => Character(c),
                _ when c[0] is > ' ' and < '\u007f' => c,
                "\u2212" or "\u2217" or "\u2032" or "\u2033" => c,
                _ => Character(c, upright: true),
            };
            Append(text, token);
        }
        return text.ToString();
    }

    private static string Function(XElement node, Style style)
    {
        var name = Child(node, "fName");
        // The font command written around the function applies to its limits, scripts and operand.
        var enclosingFont = style.Scope != FontScope.None;
        if (name.Descendants(M + "r").FirstOrDefault() is { } nameRun)
        {
            var properties = nameRun.Element(M + "rPr");
            var upright = Value(properties, "scr") is null && Value(properties, "sty") == "p";
            // Upright is the default. A missing style means Word dropped the name's italic style.
            if (!upright || enclosingFont)
            {
                var scope = ScopeOf(nameRun);
                style = style.InScope(scope == FontScope.None ? FontScope.Italic : scope);
            }
        }
        var scripts = "";
        var limits = false;
        while (name.Elements().FirstOrDefault() is { } wrapper && wrapper.Name != M + "r")
        {
            if (wrapper.Name.LocalName is "limLow" or "limUpp")
            {
                limits = true;
                scripts = (wrapper.Name == M + "limLow" ? "_" : "^") + Argument(wrapper, style.Script, "lim") + scripts;
            }
            else if (wrapper.Name.LocalName is "sSub" or "sSup" or "sSubSup") scripts = Scripts(wrapper, style);
            else throw Unsupported(wrapper);
            name = Child(wrapper, "e");
        }
        var run = name.Element(M + "r");
        var value = run?.Value ?? "";
        var standard = LimitCommands.TryGetValue(value, out var command);
        if (!standard)
            command = !limits && LatexSymbols.Functions.Contains(value)
                ? @"\" + value : (limits ? @"\operatorname*" : @"\operatorname") + Braces(OperatorNameSpelling(value));
        if (scripts.Length > 0 && (standard || limits) && style.Display != limits)
            command += limits ? @"\limits" : @"\nolimits";
        var operand = Sequence(Child(node, "e"), style);
        var function = Join(command + scripts, style.Groups.Group(operand));
        if (run is null) return function;
        return Colored(WithFunctionFont(function, node, run, enclosingFont), Color(run), style);
    }

    private static FontScope ScopeOf(XElement run)
    {
        var properties = run.Element(M + "rPr");
        return Value(properties, "sty") switch
        {
            "i" => FontScope.Italic,
            null => Value(properties, "scr") is null ? FontScope.None : FontScope.Alphabet,
            _ => FontScope.Styled,
        };
    }

    private static bool HasFont(XElement run) => ScopeOf(run) != FontScope.None;

    private static string WithFunctionFont(string function, XElement node, XElement name, bool enclosingFont)
    {
        var properties = name.Element(M + "rPr");
        if (Value(properties, "scr") is not null) return WithFont(function, name);

        // Names are upright by default. Prefer \boldsymbol for a bold name only when it
        // can also cover the limits, scripts and operand without adding bold to them.
        return Value(properties, "sty") switch
        {
            null => @"\mathit" + Braces(function),
            "p" => enclosingFont ? @"\mathrm" + Braces(function) : function,
            "bi" => @"\boldsymbol" + Braces(@"\mathit" + Braces(function)),
            "b" when node.Descendants(M + "r").All(r => r == name || IsNormalText(r)
                || Value(r.Element(M + "rPr"), "sty") is "b" or "bi") => @"\boldsymbol" + Braces(function),
            _ => WithFont(function, name),
        };
    }
}
