using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core;

internal sealed class LatexParser(LatexInput input)
{
    private readonly string source = input.Body;
    private readonly MathMode mode = input.Mode;
    private int index;

    // The token at peekedIndex, cached so that repeated Peek() calls at one position create no new strings.
    // peekedCommand is the token without its backslash, or null when the token is not a command.
    private int peekedIndex = -1;
    private string peekedToken = "";
    private string? peekedCommand;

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
            if (char.IsHighSurrogate(c) && i + 1 < this.source.Length && char.IsLowSurrogate(this.source[i + 1]))
            {
                i++;
                continue;
            }
            if (!XmlConvert.IsXmlChar(c)) throw Error(LatexErrorKind.MisplacedToken, i);
        }
        Skip();
        if (this.index == this.source.Length) throw Error(LatexErrorKind.Empty);
        var row = new Row();
        row.Content.AddRange(Sequence(() => this.index == this.source.Length, row));
        return Numbered(row) ? [EquationArray([row])] : row.Content;
    }

    private LatexConversionException Error(LatexErrorKind kind, int? position = null, string? detail = null)
        => new(kind, position ?? this.index, detail);

    private void Skip()
    {
        while (this.index < this.source.Length)
        {
            if (char.IsWhiteSpace(this.source[this.index]))
            {
                this.index++;
                continue;
            }
            if (this.source[this.index] != '%') break;
            while (this.index < this.source.Length && this.source[this.index] != '\n') this.index++;
        }
    }

    private string Peek()
    {
        Skip();
        if (this.index != this.peekedIndex) ReadToken();
        return this.peekedToken;
    }

    // The command name of the next token (without the backslash), or null when it is not a command.
    private string? PeekCommand()
    {
        Peek();
        return this.peekedCommand;
    }

    private void ReadToken()
    {
        this.peekedIndex = this.index;
        this.peekedCommand = null;
        if (this.index == this.source.Length)
        {
            this.peekedToken = "";
            return;
        }
        if (this.source[this.index] != '\\')
        {
            this.peekedToken = this.source[this.index].ToString();
            return;
        }
        var end = this.index + 1;
        if (end < this.source.Length && IsLetter(this.source[end]))
        {
            while (end < this.source.Length && IsLetter(this.source[end])) end++;
        }
        else if (end < this.source.Length) end++;
        this.peekedToken = this.source.Substring(this.index, end - this.index);
        this.peekedCommand = end == this.index + 1 ? "" : this.source.Substring(this.index + 1, end - this.index - 1);
    }

    private static bool IsLetter(char c) => c is >= 'a' and <= 'z' or >= 'A' and <= 'Z';
    private string Take()
    {
        var token = Peek();
        this.index += token.Length;
        return token;
    }

    private List<XElement> Sequence(Func<bool> stop, Row? row = null, bool alignment = false)
    {
        var result = new List<XElement>();
        while (true)
        {
            var token = Peek();
            if (stop()) break;
            if (token.Length == 0) throw Error(LatexErrorKind.UnbalancedGroup);
            if (token == "&" && alignment)
            {
                Take();
                result.Add(Run("&"));
                continue;
            }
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
        var command = PeekCommand();
        var position = this.index;
        if (token is "^" or "_") return [];
        Take();
        if (token == "{") return Group();
        if (token is "}" or @"\end" or @"\right" or @"\middle") throw Error(LatexErrorKind.UnbalancedGroup, position);
        if (token is "&" or @"\\" or "$" or "#" or "") throw Error(LatexErrorKind.MisplacedToken, position);
        if (command is null) return [Character(token)];
        if (LatexSymbols.Characters.TryGetValue(command, out var character)) return [Symbol(command, character)];
        if (LatexSymbols.Nary.TryGetValue(command, out character)) return [Nary(command, character)];
        if (LatexSymbols.Functions.Contains(command) || LatexSymbols.LimitFunctions.Contains(command) || command == "operatorname")
            return [Function(command)];
        if (LatexSymbols.Accents.TryGetValue(command, out character))
            return [E("acc", E("accPr", Val("chr", character)), E("e", Argument(token)))];
        return command switch
        {
            "," or "thinspace" => [Run("\u2009")],
            ":" or "medspace" => [Run("\u205f")],
            ";" or "thickspace" => [Run("\u2004")],
            "!" or "negthinspace" or "negmedspace" or "negthickspace" or "displaystyle" or "textstyle" => [],
            "enspace" => [Run("\u2002")], // EN SPACE
            "nobreakspace" => [Run("\u00a0")],
            "quad" => [Run("\u2003")],
            "qquad" => [Run("\u2003\u2003")],
            " " => [Run(" ")],
            "label" => IgnoreLabel(token),
            "text" or "textrm" or "mbox" or "textbf" or "textit" => Text(token),
            "frac" or "dfrac" or "tfrac" or "binom" or "dbinom" or "tbinom" or "cfrac" => Fraction(command, token),
            "ensuremath" => Argument(token),
            "bmod" or "pmod" or "mod" or "pod" => Modulo(command, token),
            "phantom" or "hphantom" or "vphantom" => Phantom(command, token),
            "overrightarrow" or "overleftarrow" or "overleftrightarrow" or
                "underrightarrow" or "underleftarrow" or "underleftrightarrow" => GroupArrow(command, token),
            "sqrt" => Radical(token),
            "xrightarrow" or "xleftarrow" => ExtensibleArrow(command, token),
            "boxed" or "cancel" or "bcancel" or "xcancel" => BorderBox(command, token),
            "not" => Negation(position),
            "left" => [LeftRight()],
            "begin" => Environment(position),
            "overline" or "underline" => [E("bar", E("barPr", Val("pos", command == "overline" ? "top" : "bot")), E("e", Argument(token)))],
            "overbrace" or "underbrace" => Brace(command, token),
            "overset" or "stackrel" or "underset" => Overset(command, token),
            "mathrm" or "mathit" or "mathbf" or "mathsf" or "mathtt" or "mathbb" or "mathcal" or "mathfrak" or
                "boldsymbol" or "bm" or "mathnormal" => Font(command, token),
            "tag" or "notag" or "nonumber" or "limits" or "nolimits" => throw Error(LatexErrorKind.MisplacedToken, position),
            _ => SizedDelimiter(command, token, position),
        };
    }

    private List<XElement> IgnoreLabel(string token)
    {
        RawGroup(token);
        return [];
    }

    private List<XElement> Group()
    {
        var content = Sequence(() => Peek() == "}");
        Take();
        return content;
    }

    private XElement Character(string token)
    {
        if (char.IsHighSurrogate(token[0])) token += this.source[this.index++];
        if (token == "'" && Peek() == "'")
        {
            Take();
            token = "\u2033";
        }
        return Run(token switch { "-" => "\u2212", "*" => "\u2217", "'" => "\u2032", "~" => "\u00a0", _ => token });
    }

    private static XElement Symbol(string command, string character)
    {
        var run = Run(character);
        if (LatexSymbols.UppercaseGreek.Contains(command)) Properties(run).Add(Val("sty", "p"));
        return run;
    }

    private List<XElement> Text(string token)
    {
        var text = Run(RawGroup(token));
        Properties(text).Add(E("nor"));
        if (token is @"\textbf" or @"\textit")
            text.Element(M + "rPr")!.AddAfterSelf(new XElement(W + "rPr", new XElement(W + (token == @"\textbf" ? "b" : "i"))));
        return [text];
    }

    private List<XElement> Fraction(string command, string token)
    {
        if (command == "cfrac" && Peek() == "[") throw Error(LatexErrorKind.UnsupportedCommand, detail: token);
        var binomial = command is "binom" or "dbinom" or "tbinom";
        var fraction = E("f", binomial ? E("fPr", Val("type", "noBar")) : null,
            E("num", Argument(token)), E("den", Argument(token)));
        return [binomial ? Delimiter("(", ")", fraction) : fraction];
    }

    private List<XElement> Modulo(string command, string token)
    {
        var result = new List<XElement> { Run(command == "bmod" ? "\u205f" : "\u2003") };
        if (command is "pmod" or "pod") result.Add(Run("("));
        if (command != "pod")
        {
            foreach (var letter in "mod")
            {
                var run = Run(letter.ToString());
                SetFamily(run, null, "p");
                result.Add(run);
            }
            result.Add(Run(command == "bmod" ? "\u205f" : "\u2009"));
            if (command != "bmod") result.Add(Run("\u2009"));
        }
        if (command != "bmod") result.AddRange(Argument(token));
        if (command is "pmod" or "pod") result.Add(Run(")"));
        return result;
    }

    private List<XElement> Phantom(string command, string token)
    {
        var properties = E("phantPr", Val("show", "0"));
        if (command == "hphantom") properties.Add(Val("zeroAsc", "1"), Val("zeroDesc", "1"));
        if (command == "vphantom") properties.Add(Val("zeroWid", "1"));
        return [E("phant", properties, E("e", Argument(token)))];
    }

    private List<XElement> GroupArrow(string command, string token)
    {
        var upper = command.StartsWith("over", StringComparison.Ordinal);
        var character = command.EndsWith("leftrightarrow", StringComparison.Ordinal) ? "↔"
            : command.EndsWith("leftarrow", StringComparison.Ordinal) ? "←" : "→";
        return [E("groupChr", E("groupChrPr", Val("chr", character), Val("pos", upper ? "top" : "bot"),
            Val("vertJc", upper ? "bot" : "top")), E("e", Argument(token)))];
    }

    private List<XElement> Radical(string token)
    {
        var degree = OptionalArgument();
        return [E("rad", E("radPr", Val("degHide", degree is null ? "1" : "0")), E("deg", degree), E("e", Argument(token)))];
    }

    private List<XElement>? OptionalArgument()
    {
        if (Peek() != "[") return null;
        Take();
        var content = Sequence(() => Peek() == "]");
        Take();
        return content;
    }

    private List<XElement> ExtensibleArrow(string command, string token)
    {
        var lower = OptionalArgument() ?? [];
        var upper = Argument(token);
        var both = upper.Count > 0 && lower.Count > 0;
        var position = upper.Count == 0 && lower.Count > 0 ? "top" : "bot";
        var content = both
            ? [E("eqArr", E("e", upper), E("e", E("phant",
                E("phantPr", Val("show", "0"), Val("zeroAsc", "1"), Val("zeroDesc", "1")), E("e", lower))))]
            : upper.Count > 0 ? upper : lower;
        // EM SPACE padding makes the arrow extend beyond its labels, even for a short or empty label.
        var arrow = E("groupChr", E("groupChrPr", Val("chr", command == "xrightarrow" ? "→" : "←"),
            Val("pos", position), Val("vertJc", position)), E("e", Run("\u2003"), content, Run("\u2003")));
        return [both ? E("limLow", E("e", arrow), E("lim", lower.Select(CloneWithFontDecision))) : arrow];
    }

    private static XElement CloneWithFontDecision(XElement element)
    {
        // LINQ to XML's implicit copy drops annotations when the lower label is reused.
        var copy = new XElement(element);
        foreach (var pair in element.DescendantsAndSelf(M + "r").Zip(copy.DescendantsAndSelf(M + "r"), (original, cloned) => (original, cloned)))
        {
            if (pair.original.Annotation<FontDecision>() is not null) pair.cloned.AddAnnotation(new FontDecision());
        }
        return copy;
    }

    private List<XElement> BorderBox(string command, string token)
    {
        var properties = E("borderBoxPr");
        if (command != "boxed")
        {
            properties.Add(Val("hideTop", "1"), Val("hideBot", "1"), Val("hideLeft", "1"), Val("hideRight", "1"));
            if (command is "cancel" or "xcancel") properties.Add(Val("strikeBLTR", "1"));
            if (command is "bcancel" or "xcancel") properties.Add(Val("strikeTLBR", "1"));
        }
        return [E("borderBox", properties, E("e", Argument(token)))];
    }

    private List<XElement> Negation(int position)
    {
        var token = Peek();
        if (token is "" or "}") throw Error(LatexErrorKind.MissingArgument, detail: @"\not");
        // The operand as written: a typed character (both halves of a surrogate pair) or one command token.
        var operand = char.IsHighSurrogate(token[0]) && this.index + 1 < this.source.Length
            ? this.source.Substring(this.index, 2) : token;
        var command = PeekCommand();
        var character = command is null ? operand : LatexSymbols.Characters.TryGetValue(command, out var symbol) ? symbol : null;
        // U+0338 COMBINING LONG SOLIDUS OVERLAY. Word does not overlay it, so only a precomposed character is accepted.
        var negated = character is null ? "" : (character + "\u0338").Normalize(NormalizationForm.FormC);
        if (negated.Length != 1)
            throw Error(LatexErrorKind.UnsupportedCommand, position, this.source.Substring(position, this.index + operand.Length - position));
        this.index += operand.Length;
        return [Run(negated)];
    }

    private List<XElement> Brace(string command, string token)
    {
        var upper = command == "overbrace";
        var group = E("groupChr", E("groupChrPr", Val("chr", upper ? "⏞" : "⏟"),
            Val("pos", upper ? "top" : "bot"), Val("vertJc", upper ? "bot" : "top")), E("e", Argument(token)));
        if (Peek() == (upper ? "^" : "_"))
        {
            Take();
            group = E(upper ? "limUpp" : "limLow", E("e", group), E("lim", Argument(token)));
        }
        return [group];
    }

    private List<XElement> Overset(string command, string token)
    {
        var label = Argument(token);
        return [E(command == "underset" ? "limLow" : "limUpp", E("e", Argument(token)), E("lim", label))];
    }

    private List<XElement> Font(string command, string token)
    {
        var styled = Argument(token);
        var script = command switch
        {
            "mathsf" => "sans-serif",
            "mathtt" => "monospace",
            "mathbb" => "double-struck",
            "mathcal" => "script",
            "mathfrak" => "fraktur",
            _ => null,
        };
        var style = command switch { "mathrm" or "mathsf" => "p", "mathit" or "mathnormal" => "i", "mathbf" => "b", _ => null };
        foreach (var run in styled.SelectMany(n => n.DescendantsAndSelf(M + "r")))
        {
            if (run.Element(M + "rPr")?.Element(M + "nor") is not null) continue;
            if (command is "boldsymbol" or "bm") MakeBold(run);
            else if (run.Annotation<FontDecision>() is null) SetFamily(run, script, style);
        }
        return styled;
    }

    private sealed class FontDecision;

    private static void SetFamily(XElement run, string? script, string? style)
    {
        var properties = Properties(run);
        properties.Elements(M + "scr").Remove();
        properties.Elements(M + "sty").Remove();
        if (script is not null) properties.AddFirst(Val("scr", script));
        if (style is not null) properties.Add(Val("sty", style));
        run.AddAnnotation(new FontDecision());
    }

    private static void MakeBold(XElement run)
    {
        var properties = Properties(run);
        var style = (string?)properties.Element(M + "sty")?.Attribute(M + "val");
        properties.Elements(M + "sty").Remove();
        properties.Add(Val("sty", style is "p" or "b" ? "b" : "bi"));
        run.AddAnnotation(new FontDecision());
    }

    private List<XElement> SizedDelimiter(string command, string token, int position)
    {
        if (LatexSymbols.SizedDelimiterCommands.Contains(command)) return [Run(ReadDelimiter())];
        throw Error(LatexErrorKind.UnsupportedCommand, position, token);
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
            if (c == '\\' && this.index < this.source.Length)
            {
                this.index++;
                continue;
            }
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
            if (limits && token is @"\limits" or @"\nolimits")
            {
                Take();
                location = token == @"\limits" ? "undOvr" : "subSup";
                continue;
            }
            if (token is not ("_" or "^")) break;
            Take();
            if ((token == "_" ? sub : sup) is not null) throw Error(LatexErrorKind.DoubleScript, position);
            var value = Argument(token);
            if (token == "_") sub = value;
            else sup = value;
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
            || (PeekCommand() is string command && LatexSymbols.Relations.Contains(command))
            || (token.Length == 1 && LatexSymbols.RelationCharacters.Contains(token[0]));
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
        var command = PeekCommand();
        var position = this.index;
        Take();
        if (token == ".") return "";
        if (token.Length == 1 && LatexSymbols.SimpleDelimiters.Contains(token[0])) return token;
        if (command is not null && LatexSymbols.Delimiters.Contains(command)) return LatexSymbols.Characters[command];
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
        var matrix = name == "cases" || name.EndsWith("matrix", StringComparison.Ordinal);
        var equation = name is "equation" or "equation*";
        var alignment = name is "align" or "align*" or "aligned" or "split";
        var automatic = name is "equation" or "align" or "gather";
        var rows = new List<Row>();
        var matrixRows = new List<XElement>();
        while (true)
        {
            var row = new Row { Automatic = automatic };
            var cells = new List<XElement>();
            while (true)
            {
                var content = Sequence(() => EnvironmentEntryEnd(equation, matrix), matrix ? null : row, alignment);
                if (matrix) cells.Add(E("e", content));
                else row.Content.AddRange(content);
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
            if (name == "cases") return [Cases(matrixRows)];
            var result = E("m", matrixRows);
            return name switch
            {
                "pmatrix" => [Delimiter("(", ")", result)],
                "bmatrix" => [Delimiter("[", "]", result)],
                "Bmatrix" => [Delimiter("{", "}", result)],
                "vmatrix" => [Delimiter("|", "|", result)],
                "Vmatrix" => [Delimiter("‖", "‖", result)],
                _ => [result],
            };
        }
        if (equation && !rows.Any(Numbered)) return rows[0].Content;
        return [EquationArray(rows)];
    }

    private static XElement Cases(List<XElement> rows)
    {
        var columns = rows.Max(row => row.Elements(M + "e").Count());
        foreach (var row in rows)
        {
            var missing = columns - row.Elements(M + "e").Count();
            for (var i = 0; i < missing; i++) row.Add(E("e"));
        }
        var properties = E("mPr", E("mcs", E("mc", E("mcPr", Val("count", columns.ToString(System.Globalization.CultureInfo.InvariantCulture)),
            Val("mcJc", "left")))));
        return Delimiter("{", "", E("m", properties, rows));
    }

    private bool EnvironmentEntryEnd(bool equation, bool matrix)
    {
        var token = Peek();
        return token == @"\end" || (!equation && token == @"\\") || (matrix && token == "&");
    }

    private static XElement EquationArray(List<Row> rows)
        => E("eqArr", rows.Any(Numbered) ? E("eqArrPr", Val("maxDist", "1")) : null, rows.Select(FinishRow));

    private static bool Numbered(Row row) => row.Tag is not null || (row.Automatic && !row.Suppress);
    private static XElement FinishRow(Row row)
    {
        var result = E("e", row.Content);
        if (!Numbered(row)) return result;
        result.Add(Run("#"));
        if (row.Tag is not null) result.Add(Run(row.Tag));
        else
        {
            result.Add(
                Run("("),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "begin"))),
                E("r", new XElement(W + "instrText",
                    new XAttribute(XNamespace.Xml + "space", "preserve"), @" SEQ Equation \* ARABIC ")),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "separate"))),
                Run("1"),
                E("r", new XElement(W + "fldChar", new XAttribute(W + "fldCharType", "end"))),
                Run(")"));
        }
        return result;
    }

    private static XElement Properties(XElement run)
    {
        var properties = run.Element(M + "rPr");
        if (properties is null)
        {
            properties = E("rPr");
            run.AddFirst(properties);
        }
        return properties;
    }
}
