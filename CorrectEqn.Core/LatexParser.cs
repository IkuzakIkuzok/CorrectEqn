using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core;

internal sealed class LatexParser(LatexInput input)
{
    private readonly string source = input.Body;
    private readonly MathMode mode = input.Mode;
    private int index;

    private sealed class Row
    {
        internal readonly List<XElement> Content = [];
        internal string? Tag;
        internal bool Suppress;
        internal bool Automatic;
    }

    internal List<XElement> Parse()
    {
        // Validate before constructing XML so invalid UTF-16 and XML control characters
        // produce the same domain exception as other misplaced input.
        for (var i = 0; i < this.source.Length; i++)
        {
            var c = this.source[i];
            if (char.IsHighSurrogate(c) && i + 1 < this.source.Length && char.IsLowSurrogate(this.source[i + 1])) { i++; continue; }
            if (!XmlConvert.IsXmlChar(c)) throw Error(LatexErrorKind.MisplacedToken, i);
        }
        Skip();
        if (this.index == this.source.Length) throw Error(LatexErrorKind.Empty);
        var row = new Row();
        row.Content.AddRange(Sequence(() => this.index == this.source.Length, row));
        return Numbered(row) ? [E("eqArr", FinishRow(row))] : row.Content;
    }

    private LatexConversionException Error(LatexErrorKind kind, int? position = null, string? detail = null)
        => new(kind, position ?? this.index, detail);

    private void Skip()
    {
        while (this.index < this.source.Length)
        {
            if (char.IsWhiteSpace(this.source[this.index])) { this.index++; continue; }
            if (this.source[this.index] != '%') break;
            while (this.index < this.source.Length && this.source[this.index] != '\n') this.index++;
        }
    }

    private string Peek()
    {
        Skip();
        if (this.index == this.source.Length) return "";
        if (this.source[this.index] != '\\') return this.source[this.index].ToString();
        var end = this.index + 1;
        if (end == this.source.Length) return @"\";
        if (IsLetter(this.source[end])) while (end < this.source.Length && IsLetter(this.source[end])) end++;
        else end++;
        return this.source.Substring(this.index, end - this.index);
    }

    private static bool IsLetter(char c) => c is >= 'a' and <= 'z' or >= 'A' and <= 'Z';
    private string Take() { var token = Peek(); this.index += token.Length; return token; }

    private List<XElement> Sequence(Func<bool> stop, Row? row = null, bool alignment = false)
    {
        var result = new List<XElement>();
        var alignNext = false;
        while (true)
        {
            var token = Peek();
            if (stop()) break;
            if (token.Length == 0) throw Error(LatexErrorKind.UnbalancedGroup);
            if (token == "&" && alignment) { Take(); alignNext = true; continue; }
            if (token is @"\tag" or @"\notag" or @"\nonumber")
            {
                var position = this.index;
                Take();
                if (this.mode != MathMode.Display || row is null) throw Error(LatexErrorKind.MisplacedToken, position);
                if (token == @"\tag")
                {
                    if (row.Tag is not null) throw Error(LatexErrorKind.MisplacedToken, position);
                    var star = Peek() == "*";
                    if (star) Take();
                    var tag = RawGroup(token);
                    row.Tag = star ? tag : "(" + tag + ")";
                }
                else row.Suppress = true;
                continue;
            }
            var nodes = Atom();
            if (alignNext)
            {
                var run = nodes.SelectMany(n => n.DescendantsAndSelf(M + "r")).FirstOrDefault();
                if (run is not null) { Properties(run).Add(E("aln")); alignNext = false; }
            }
            // Numeric atoms remain single-token command arguments, but adjacent numeric
            // runs in a sequence are combined for Word's number editing behavior.
            foreach (var node in nodes)
            {
                var previous = result.LastOrDefault();
                if (IsNumberRun(previous) && IsNumberRun(node)) previous!.Element(M + "t")!.Value += node.Element(M + "t")!.Value;
                else result.Add(node);
            }
        }
        return result;
    }

    private static bool IsNumberRun(XElement? node) => node?.Name == M + "r" && node.Element(M + "rPr") is null
        && node.Element(M + "t") is XElement text && text.Value.Length > 0 && text.Value.All(c => c is >= '0' and <= '9' or '.');

    private List<XElement> Argument(string command)
    {
        var token = Peek();
        if (token is "" or "}" or @"\end" or @"\right" or "&" or @"\\" or "^" or "_")
            throw Error(LatexErrorKind.MissingArgument, detail: command);
        return Primary();
    }

    private List<XElement> Atom() => Scripts(Primary());

    private List<XElement> Primary()
    {
        var token = Peek();
        var position = this.index;
        if (token is "^" or "_") return [];
        Take();
        if (token == "{")
        {
            var content = Sequence(() => Peek() == "}");
            Take();
            return content;
        }
        if (token is "}" or @"\end" or @"\right" or @"\middle") throw Error(LatexErrorKind.UnbalancedGroup, position);
        if (token is "&" or @"\\" or "$" or "#" or "") throw Error(LatexErrorKind.MisplacedToken, position);
        if (!token.StartsWith(@"\", StringComparison.Ordinal))
        {
            if (char.IsHighSurrogate(token[0])) { token += this.source[this.index++]; }
            if (token == "'" && Peek() == "'") { Take(); token = "″"; }
            return [Run(token switch { "-" => "−", "*" => "∗", "'" => "′", "~" => "\u00a0", _ => token })];
        }
        var command = token.Substring(1);
        if (LatexSymbols.Characters.TryGetValue(command, out var character))
        {
            var run = Run(character);
            if ("Gamma Delta Theta Lambda Xi Pi Sigma Upsilon Phi Psi Omega".Split(' ').Contains(command)) Properties(run).Add(Val("sty", "p"));
            return [run];
        }
        if (LatexSymbols.Nary.TryGetValue(command, out character)) return [Nary(command, character)];
        if (LatexSymbols.Functions.Contains(command) || LatexSymbols.LimitFunctions.Contains(command) || command == "operatorname")
            return [Function(command)];
        if (LatexSymbols.Accents.TryGetValue(command, out character))
            return [E("acc", E("accPr", Val("chr", character)), E("e", Argument(token)))];
        switch (command)
        {
            case ",": return [Run("\u2009")];
            case ":": return [Run("\u205f")];
            case ";": return [Run("\u2004")];
            case "!": case "displaystyle": case "textstyle": return [];
            case "quad": return [Run("\u2003")];
            case "qquad": return [Run("\u2003\u2003")];
            case " ": return [Run(" ")];
            case "label": RawGroup(token); return [];
            case "text": case "textrm": case "mbox":
                var text = Run(RawGroup(token));
                Properties(text).Add(E("nor"));
                return [text];
            case "frac": case "dfrac": case "tfrac": case "binom":
                var fraction = E("f", command == "binom" ? E("fPr", Val("type", "noBar")) : null,
                    E("num", Argument(token)), E("den", Argument(token)));
                return [command == "binom" ? Delimiter("(", ")", fraction) : fraction];
            case "sqrt":
                List<XElement>? degree = null;
                if (Peek() == "[") { Take(); degree = Sequence(() => Peek() == "]"); Take(); }
                return [E("rad", E("radPr", Val("degHide", degree is null ? "1" : "0")), E("deg", degree), E("e", Argument(token)))];
            case "left": return [LeftRight()];
            case "begin": return Environment(position);
            case "overline": case "underline":
                return [E("bar", E("barPr", Val("pos", command == "overline" ? "top" : "bot")), E("e", Argument(token)))];
            case "overbrace": case "underbrace":
                var upper = command == "overbrace";
                var group = E("groupChr", E("groupChrPr", Val("chr", upper ? "⏞" : "⏟"), Val("pos", upper ? "top" : "bot"), Val("vertJc", upper ? "bot" : "top")), E("e", Argument(token)));
                if (Peek() == (upper ? "^" : "_")) { Take(); group = E(upper ? "limUpp" : "limLow", E("e", group), E("lim", Argument(token))); }
                return [group];
            case "overset": case "stackrel": case "underset":
                var label = Argument(token);
                return [E(command == "underset" ? "limLow" : "limUpp", E("e", Argument(token)), E("lim", label))];
            case "mathrm": case "mathit": case "mathbf": case "mathsf": case "mathtt": case "mathbb": case "mathcal": case "mathfrak": case "boldsymbol":
                var styled = Argument(token);
                var script = command switch { "mathsf" => "sans-serif", "mathtt" => "monospace", "mathbb" => "double-struck", "mathcal" => "script", "mathfrak" => "fraktur", _ => null };
                var style = command switch { "mathrm" => "p", "mathit" => "i", "mathbf" => "b", "boldsymbol" => "bi", _ => null };
                foreach (var run in styled.SelectMany(n => n.DescendantsAndSelf(M + "r")))
                {
                    var properties = Properties(run);
                    if (script is not null && properties.Element(M + "scr") is null) properties.AddFirst(Val("scr", script));
                    if (style is not null && properties.Element(M + "sty") is null) properties.Add(Val("sty", style));
                }
                return styled;
            case "tag": case "notag": case "nonumber": case "limits": case "nolimits":
                throw Error(LatexErrorKind.MisplacedToken, position);
            default:
                var size = command.Length > 0 && command[command.Length - 1] is 'l' or 'r' or 'm'
                    ? command.Substring(0, command.Length - 1) : command;
                if (size is "big" or "Big" or "bigg" or "Bigg") return [Run(ReadDelimiter())];
                throw Error(LatexErrorKind.UnsupportedCommand, position, token);
        }
    }

    private string RawGroup(string command)
    {
        if (Peek() != "{") throw Error(LatexErrorKind.MissingArgument, detail: command);
        Take();
        var start = this.index;
        var depth = 1;
        while (this.index < this.source.Length)
        {
            var c = this.source[this.index++];
            if (c == '\\' && this.index < this.source.Length) { this.index++; continue; }
            if (c == '{') depth++;
            if (c == '}') depth--;
            if (depth == 0) return this.source.Substring(start, this.index - start - 1);
        }
        throw Error(LatexErrorKind.UnbalancedGroup);
    }

    private (List<XElement>? Sub, List<XElement>? Sup, string? Location) ReadScripts(bool limits = false)
    {
        List<XElement>? sub = null;
        List<XElement>? sup = null;
        string? location = null;
        while (true)
        {
            var token = Peek();
            var position = this.index;
            if (limits && token is @"\limits" or @"\nolimits") { Take(); location = token == @"\limits" ? "undOvr" : "subSup"; continue; }
            if (token is not ("_" or "^")) break;
            Take();
            if ((token == "_" ? sub : sup) is not null) throw Error(LatexErrorKind.DoubleScript, position);
            var value = Argument(token);
            if (token == "_") sub = value; else sup = value;
        }
        return (sub, sup, location);
    }

    private List<XElement> Scripts(List<XElement> content)
    {
        var (sub, sup, _) = ReadScripts();
        return ApplyScripts(content, sub, sup);
    }

    private static List<XElement> ApplyScripts(List<XElement> content, List<XElement>? sub, List<XElement>? sup)
    {
        if (sub is null && sup is null) return content;
        return [E(sub is null ? "sSup" : sup is null ? "sSub" : "sSubSup", E("e", content),
            sub is null ? null : E("sub", sub), sup is null ? null : E("sup", sup))];
    }

    private bool OperandEnd()
    {
        var token = Peek();
        return token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle" or @"\tag" or @"\notag" or @"\nonumber"
            or "+" or "-" or "−" or "=" or "<" or ">" or "]"
            || (token.StartsWith(@"\", StringComparison.Ordinal) && LatexSymbols.Relations.Contains(token.Substring(1)))
            || (token.Length == 1 && "≤≥≠≈≡∼≃≅∝≪≫⊂⊆⊃⊇∈∉∋⟂∥∣→←⇒⇐⇔↔⟶⟵⟹⟺↦↑↓".Contains(token));
    }

    private XElement Nary(string command, string character)
    {
        var (sub, sup, location) = ReadScripts(true);
        location ??= command.Contains("int") ? "subSup" : "undOvr";
        return E("nary", E("naryPr", Val("chr", character), Val("limLoc", location),
            Val("subHide", sub is null ? "1" : "0"), Val("supHide", sup is null ? "1" : "0")),
            E("sub", sub), E("sup", sup), E("e", Sequence(OperandEnd)));
    }

    private XElement Function(string command)
    {
        var name = Run(command == "operatorname" ? RawGroup(@"\operatorname") : command);
        Properties(name).Add(Val("sty", "p"));
        var (sub, sup, _) = ReadScripts();
        List<XElement> names = [name];
        if (LatexSymbols.LimitFunctions.Contains(command) && sub is not null)
        {
            names = [E("limLow", E("e", names), E("lim", sub))];
            sub = null;
        }
        names = ApplyScripts(names, sub, sup);
        return E("func", E("fName", names), E("e", OperandEnd() ? [] : Atom()));
    }

    private string ReadDelimiter()
    {
        var token = Peek();
        var position = this.index;
        Take();
        if (token == ".") return "";
        if (token.Length == 1 && "()[]/|".Contains(token)) return token;
        if (token.StartsWith(@"\", StringComparison.Ordinal) && LatexSymbols.Delimiters.Contains(token.Substring(1))) return LatexSymbols.Characters[token.Substring(1)];
        throw Error(LatexErrorKind.InvalidDelimiter, position);
    }

    private XElement LeftRight()
    {
        var begin = ReadDelimiter();
        var entries = new List<XElement>();
        string? separator = null;
        while (true)
        {
            entries.Add(E("e", Sequence(() => Peek() is @"\right" or @"\middle")));
            if (Take() == @"\right") break;
            separator = ReadDelimiter();
        }
        var end = ReadDelimiter();
        return E("d", E("dPr", Val("begChr", begin), separator is null ? null : Val("sepChr", separator), Val("endChr", end)), entries);
    }

    private List<XElement> Environment(int position)
    {
        var name = RawGroup(@"\begin");
        if (!LatexSymbols.Environments.Contains(name)) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
        if (this.mode == MathMode.Inline && LatexSymbols.DisplayEnvironments.Contains(name)) throw Error(LatexErrorKind.MisplacedToken, position);
        var matrix = name.EndsWith("matrix", StringComparison.Ordinal);
        var equation = name is "equation" or "equation*";
        var alignment = name is "align" or "align*" or "aligned" or "split" or "cases";
        var automatic = name is "equation" or "align" or "gather";
        var rows = new List<Row>();
        var matrixRows = new List<XElement>();
        while (true)
        {
            var row = new Row { Automatic = automatic };
            var cells = new List<XElement>();
            while (true)
            {
                var content = Sequence(() => Peek() == @"\end" || (!equation && Peek() == @"\\") || (matrix && Peek() == "&"), matrix ? null : row, alignment);
                if (matrix) cells.Add(E("e", content)); else row.Content.AddRange(content);
                if (!matrix || Peek() != "&") break;
                Take();
            }
            rows.Add(row);
            if (matrix) matrixRows.Add(E("mr", cells));
            if (Peek() == @"\end") break;
            Take();
            if (Peek() == @"\end") break;
        }
        Take();
        if (RawGroup(@"\end") != name) throw Error(LatexErrorKind.UnbalancedGroup);
        if (matrix)
        {
            var result = E("m", matrixRows);
            return name switch
            {
                "pmatrix" => [Delimiter("(", ")", result)], "bmatrix" => [Delimiter("[", "]", result)],
                "Bmatrix" => [Delimiter("{", "}", result)], "vmatrix" => [Delimiter("|", "|", result)],
                "Vmatrix" => [Delimiter("‖", "‖", result)], _ => [result],
            };
        }
        if (equation && !rows.Any(Numbered)) return rows[0].Content;
        var array = E("eqArr", rows.Select(FinishRow));
        return [name == "cases" ? Delimiter("{", "", array) : array];
    }

    private static bool Numbered(Row row) => row.Tag is not null || (row.Automatic && !row.Suppress);
    private static XElement FinishRow(Row row)
    {
        var result = E("e", row.Content);
        if (!Numbered(row)) return result;
        result.Add(Run("#"));
        if (row.Tag is not null) result.Add(Run(row.Tag));
        else
        {
            result.Add(Run("("), E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "begin"))),
                E("r", new XElement(W + "instrText", new XAttribute(XNamespace.Xml + "space", "preserve"), @" SEQ Equation \* ARABIC ")),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "separate"))), Run("1"),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "end"))), Run(")"));
        }
        return result;
    }

    private static XElement Properties(XElement run)
    {
        var properties = run.Element(M + "rPr");
        if (properties is null) { properties = E("rPr"); run.AddFirst(properties); }
        return properties;
    }
}
