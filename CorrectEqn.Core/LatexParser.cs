using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Xml;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core;

internal sealed class LatexParser(LatexInput input, List<Approximation>? approximations = null)
{
    private readonly string source = input.Body;
    private int limit = input.Body.Length;
    private readonly MathMode mode = input.Mode;
    private int index;
    private string? activeColor;
    private enum MathStyle { D, T, S, SS }
    private MathStyle style = input.Mode == MathMode.Display ? MathStyle.D : MathStyle.T;
    private bool reducedContext;
    // Monotonic counters include descendants without inspecting or annotating the output XML.
    // A scope's snapshots let its reproducibility check include every nested construct.
    private int fractions, largeOperators, fixedStyles;
    private readonly List<(int Position, Approximation Entry, LatexErrorKind Error, string Detail)> styleApproximations = [];
    private sealed class StyleScope(MathStyle from, MathStyle to, string command, int position, int fractions, int operators, int fixedStyles, bool reducedContext, bool fullSizeContext)
    {
        internal bool HasContent;
        internal readonly bool ReducedContext = reducedContext, FullSizeContext = fullSizeContext;
        internal readonly MathStyle From = from, To = to;
        internal readonly string Command = command;
        internal readonly int Position = position, Fractions = fractions, Operators = operators, FixedStyles = fixedStyles;
    }
    private static int Level(MathStyle value) => value is MathStyle.D or MathStyle.T ? 0 : value == MathStyle.S ? 1 : 2;
    private MathStyle ScriptStyle => Level(this.style) == 0 ? MathStyle.S : MathStyle.SS;
    private MathStyle FractionStyle => this.style == MathStyle.D ? MathStyle.T : this.ScriptStyle;
    private static MathStyle? StyleCommand(string token) => token switch
    {
        @"\displaystyle" => MathStyle.D,
        @"\textstyle" => MathStyle.T,
        @"\scriptstyle" => MathStyle.S,
        @"\scriptscriptstyle" => MathStyle.SS,
        _ => null,
    };
    private T InStyle<T>(MathStyle target, Func<T> parse)
    {
        var saved = this.style;
        var savedReducedContext = this.reducedContext;
        this.style = target;
        this.reducedContext |= Level(target) > 0;
        var result = parse();
        this.style = saved;
        this.reducedContext = savedReducedContext;
        return result;
    }
    private List<XElement> StyleArgument(string token, MathStyle target) => InStyle(target, () => Argument(token));
    private bool FullSizeContext => this.mode == MathMode.Display && Level(this.style) == 0 && !this.reducedContext;
    private StyleScope StartStyle(MathStyle target, string token, int position)
    {
        var scope = new StyleScope(this.style, target, token, position, this.fractions, this.largeOperators, this.fixedStyles, this.reducedContext,
            this.FullSizeContext);
        this.style = target;
        this.reducedContext |= Level(target) > 0;
        return scope;
    }
    private void FinishStyle(StyleScope scope, bool smallMatrix = false, string? replacement = null)
    {
        if (scope.From == scope.To) return;
        var size = Level(scope.From) - Level(scope.To);
        var fullSizeDisplay = scope.FullSizeContext && Level(scope.To) == 0;
        var fractionScope = scope.Command is @"\dfrac" or @"\dbinom" or @"\cfrac" or @"\tfrac" or @"\tbinom";
        if (!(smallMatrix && scope.From == MathStyle.SS) && (this.fractions == scope.Fractions || fullSizeDisplay)
            && ((scope.From == MathStyle.D) == (scope.To == MathStyle.D) || this.largeOperators == scope.Operators
                || fullSizeDisplay && fractionScope)
            && (size == 0 || this.fixedStyles == scope.FixedStyles) && size != 2) return;
        var kind = smallMatrix && scope.From == MathStyle.SS || size == 0 ? ApproximationKind.StyleNotApplied
            : size == 2 ? ApproximationKind.StyleSizePartly : ApproximationKind.StyleSizeOnly;
        if (replacement is not null && size == 0) kind = ApproximationKind.Replacement;
        if (scope.Command == @"\sideset" && kind is ApproximationKind.StyleNotApplied or ApproximationKind.StyleSizeOnly)
            kind = ApproximationKind.OperatorSizeNotApplied;
        this.styleApproximations.Add((scope.Position,
            new Approximation(scope.Command, scope.Command, kind == ApproximationKind.Replacement ? replacement! : "", kind),
            smallMatrix ? LatexErrorKind.UnsupportedEnvironment : LatexErrorKind.UnsupportedCommand,
            smallMatrix ? "smallmatrix" : scope.Command));
    }
    private static List<XElement> StyleBox(List<XElement> content, StyleScope scope)
    {
        scope.HasContent |= content.Count > 0;
        var size = Level(scope.From) - Level(scope.To);
        return SizeBox(content, size);
    }
    private static List<XElement> SizeBox(List<XElement> content, int size)
    {
        return size == 0 || content.Count == 0 ? content
            : [E("box", E("e", E("argPr", Val("argSz", size.ToString(System.Globalization.CultureInfo.InvariantCulture))), content))];
    }
    private readonly List<(int Position, string Command)> parserApproximations = [];
    private sealed class EquationNumber;
    private Row? numberingRow;
    private readonly List<Row> labelRows = [];

    // The token at peekedIndex, cached so that repeated Peek() calls at one position create no new strings.
    // peekedCommand is the token without its backslash, or null when the token is not a command.
    private int peekedIndex = -1;
    private string peekedToken = "";
    private string? peekedCommand;

    private sealed class Row
    {
        internal readonly List<XElement> Content = [];
        internal string? Tag;
        internal bool TagStar;
        internal string? Label;
        internal int LabelPosition;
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
        this.numberingRow = this.mode == MathMode.Display ? row : null;
        row.Content.AddRange(Sequence(() => this.index == this.source.Length, row));
        // An outer switch is checked after its nested switches, but must be reported first.
        if (approximations is null && this.styleApproximations.Count > 0)
        {
            var first = this.styleApproximations.OrderBy(entry => entry.Position).First();
            throw Error(first.Error, first.Position, first.Detail);
        }
        if (approximations is not null)
        {
            var positioned = new List<(int Position, Approximation Entry)>();
            foreach (var (Position, Command) in this.parserApproximations.OrderBy(entry => entry.Position))
            {
                if (approximations.Any(existing => existing.Command == Command)) continue;
                var suffix = Command switch
                {
                    @"\hline" or @"\begin{array}{c|c}" or @"\begin{array}{c@{}c}" => "",
                    @"\\" => "[\u2026]",
                    @"\sfrac" => "[\u2026]{a}[\u2026]{b}",
                    @"\nicefrac" => "[\u2026]{a}{b}",
                    @"\overbracket" or @"\underbracket" => "[\u2026][\u2026]{x}",
                    @"\mathrlap" => "[\u2026]{x}",
                    _ => "{\u2026}" + (Command == @"\textcolor" ? "{x}" : ""),
                };
                var replacement = Command switch
                {
                    @"\begin{array}{c|c}" or @"\begin{array}{c@{}c}" => @"\begin{array}{cc}",
                    @"\\" => Command,
                    @"\sfrac" or @"\nicefrac" => Command + "{a}{b}",
                    @"\overbracket" or @"\underbracket" or @"\mathrlap" => Command + "{x}",
                    @"\textcolor" => "x",
                    _ => "",
                };
                positioned.Add((Position, new Approximation(Command, Command + suffix, replacement)));
            }
            positioned.AddRange(this.styleApproximations.Select(entry => (entry.Position, entry.Entry)));
            foreach (var (Position, Entry) in positioned.OrderBy(entry => entry.Position))
            {
                if (!approximations.Any(existing => existing.Command == Entry.Command && existing.Kind == Entry.Kind))
                    approximations.Add(Entry);
            }
        }
        var result = Numbered(row) ? [EquationArray([row])] : row.Content;
        var labels = new HashSet<string>(StringComparer.Ordinal);
        foreach (var labeled in this.labelRows.OrderBy(item => item.LabelPosition))
        {
            if (!Numbered(labeled)) continue;
            if (!labels.Add(labeled.Label!)) throw Error(LatexErrorKind.DuplicateLabel, labeled.LabelPosition, labeled.Label);
        }
        var bookmarkId = 0;
        foreach (var start in result.SelectMany(element => element.DescendantsAndSelf(W + "bookmarkStart")))
        {
            var end = start.ElementsAfterSelf(W + "bookmarkEnd").First();
            start.SetAttributeValue(W + "id", bookmarkId);
            end.SetAttributeValue(W + "id", bookmarkId++);
        }
        return result;
    }

    private LatexConversionException Error(LatexErrorKind kind, int? position = null, string? detail = null)
        => new(kind, position ?? this.index, detail);

    private void Skip()
    {
        while (this.index < this.limit)
        {
            if (char.IsWhiteSpace(this.source[this.index]))
            {
                this.index++;
                continue;
            }
            if (this.source[this.index] != '%') break;
            while (this.index < this.limit && this.source[this.index] != '\n') this.index++;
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
        if (this.index == this.limit)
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
        if (end < this.limit && IsLetter(this.source[end]))
        {
            while (end < this.limit && IsLetter(this.source[end])) end++;
        }
        else if (end < this.limit) end++;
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
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var savedColor = this.activeColor;
        var result = SequenceContent(stop, row, alignment, savedColor);
        this.activeColor = savedColor;
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        return result;
    }

    private List<XElement> SequenceContent(Func<bool> stop, Row? row = null, bool alignment = false, string? entryColor = null, List<StyleScope>? continued = null)
    {
        // Each prefix is the content before one nested switch. Delimiter segments share
        // scopes, but build separate boxes because a box cannot span two m:e arguments.
        var scopes = continued ?? [];
        var prefixes = new List<List<XElement>>();
        var result = new List<XElement>();
        (List<XElement> Content, int Index, XElement Space)? pendingPunctuation = null;
        foreach (var scope in scopes) { prefixes.Add(result); result = []; }
        while (true)
        {
            var token = Peek();
            if (stop()) break;
            if (StyleCommand(token) is MathStyle target)
            {
                var position = this.index;
                Take();
                if (target == this.style) continue;
                scopes.Add(StartStyle(target, token, position));
                prefixes.Add(result);
                result = [];
                continue;
            }
            if (token.Length == 0) throw Error(LatexErrorKind.UnbalancedGroup);
            if (token == @"\color")
            {
                ColorDeclaration();
                continue;
            }
            if (token == "&" && alignment)
            {
                pendingPunctuation = null;
                for (var i = scopes.Count - 1; i >= 0; i--)
                {
                    if (result.Count > 0) FinishStyle(scopes[i]);
                    AppendSequence(prefixes[i], StyleBox(result, scopes[i]));
                    result = prefixes[i];
                    this.style = scopes[i].From;
                    this.reducedContext = scopes[i].ReducedContext;
                }
                scopes.Clear();
                prefixes.Clear();
                Take();
                this.activeColor = entryColor;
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
                    row.TagStar = star;
                    row.Tag = star ? tag : "(" + tag + ")";
                }
                else row.Suppress = true;
                continue;
            }
            if (!IsNonAtom(token))
            {
                if (pendingPunctuation is { } pending) pending.Content.Insert(pending.Index, pending.Space);
                pendingPunctuation = null;
            }
            var punctuation = token is "," or ";" && Level(this.style) == 0;
            var color = this.activeColor;
            AppendSequence(result, Atom());
            if (punctuation)
            {
                var space = Run("\u2009"); // THIN SPACE
                ApplyColor([space], color);
                // Keep the original list and formatting across intervening style/color switches.
                pendingPunctuation = (result, result.Count, space);
            }
        }
        for (var i = scopes.Count - 1; i >= 0; i--)
        {
            if (continued is null && result.Count > 0) FinishStyle(scopes[i]);
            AppendSequence(prefixes[i], StyleBox(result, scopes[i]));
            result = prefixes[i];
        }
        return result;
    }

    private static void AppendSequence(List<XElement> result, IEnumerable<XElement> nodes)
    {
        // A size box separates number runs; switches that emit no box do not.
        // Numeric atoms themselves remain single-token command arguments.
        foreach (var node in nodes)
        {
            var previous = result.LastOrDefault();
            if (IsNumberRun(previous) && IsNumberRun(node) && XNode.DeepEquals(previous!.Element(W + "rPr"), node.Element(W + "rPr"))) previous!.Element(M + "t")!.Value += node.Element(M + "t")!.Value;
            else result.Add(node);
        }
    }

    private static bool IsNonAtom(string token) => token is
        @"\," or @"\:" or @"\;" or @"\!" or @"\quad" or @"\qquad" or
        @"\thinspace" or @"\medspace" or @"\thickspace" or @"\negthinspace" or
        @"\negmedspace" or @"\negthickspace" or @"\nobreakspace" or @"\enspace" or @"\ " or "~" or @"\label";

    private static bool IsNumberRun(XElement? node) => node?.Name == M + "r" && node.Element(M + "rPr") is null
        && node.Element(M + "t") is XElement text && text.Value.Length > 0 && text.Value.All(c => c is >= '0' and <= '9' or '.');

    private List<XElement> Argument(string command)
    {
        var token = Peek();
        if (token is "" or "}" or @"\end" or @"\right" or "&" or @"\\" or "^" or "_")
            throw Error(LatexErrorKind.MissingArgument, detail: command);
        return Primary();
    }

    private List<XElement> Atom()
    {
        var color = this.activeColor;
        var content = Scripts(Primary());
        ApplyColor(content, color);
        return content;
    }

    private List<XElement> Primary()
    {
        var color = this.activeColor;
        var content = PrimaryContent();
        ApplyColor(content, color);
        return content;
    }

    private List<XElement> PrimaryContent()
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
            "!" or "negthinspace" or "negmedspace" or "negthickspace" => [],
            "enspace" => [Run("\u2002")], // EN SPACE
            "nobreakspace" => [Run("\u00a0")],
            "quad" => [Run("\u2003")],
            "qquad" => [Run("\u2003\u2003")],
            " " => [Run(" ")],
            "color" => throw Error(LatexErrorKind.MisplacedToken, position, token),
            "textcolor" => TextColor(token, position),
            "label" => ReadLabel(token, position),
            "text" or "textrm" or "mbox" or "textbf" or "textit" => Text(token),
            "frac" or "dfrac" or "tfrac" or "binom" or "dbinom" or "tbinom" or "cfrac" => Fraction(command, token, position),
            "ensuremath" => Argument(token),
            "bmod" or "pmod" or "mod" or "pod" => Modulo(command, token),
            "sfrac" or "nicefrac" => SkewedFraction(command, token, position),
            "smash" or "mathrlap" => ShownPhantom(command, token, position),
            "prescript" => Prescript(token),
            "sideset" => Sideset(token, position),
            "phantom" or "hphantom" or "vphantom" => Phantom(command, token),
            "overrightarrow" or "overleftarrow" or "overleftrightarrow" or
                "underrightarrow" or "underleftarrow" or "underleftrightarrow" => GroupArrow(command, token),
            "sqrt" => Radical(token),
            "xrightarrow" or "xleftarrow" => ExtensibleArrow(command, token),
            "boxed" or "cancel" or "bcancel" or "xcancel" => BorderBox(command, token),
            "not" => Negation(position),
            "left" => [LeftRight()],
            "ab" => AutoBrace(),
            "pab" or "bab" or "Bab" or "vab" or "aab" or "Vab" => NamedAutoBrace(command, token, position),
            "begin" => Environment(position),
            "overline" or "underline" => [E("bar", E("barPr", Val("pos", command == "overline" ? "top" : "bot")), E("e", Argument(token)))],
            "overbrace" or "underbrace" or "overbracket" or "underbracket" or "overparen" or "underparen" => Brace(command, token, position),
            "overset" or "stackrel" or "underset" => Overset(command, token),
            "mathrm" or "mathit" or "mathbf" or "mathsf" or "mathtt" or "mathbb" or "mathcal" or "mathfrak" or
                "boldsymbol" or "bm" or "mathnormal" => Font(command, token),
            "tag" or "notag" or "nonumber" or "limits" or "nolimits" => throw Error(LatexErrorKind.MisplacedToken, position),
            _ => SizedDelimiter(command, token, position),
        };
    }

    private void ColorDeclaration()
    {
        var position = this.index;
        var token = Take();
        var (model, values, detail) = ColorSpecification(token);
        this.activeColor = ResolveColor(model, values, detail, token, position) ?? this.activeColor;
    }

    private (string? Model, string Values, string Detail) ColorSpecification(string token)
    {
        Skip();
        var start = this.index;
        string? model = null;
        if (Peek() == "[")
        {
            Take();
            var modelStart = this.index;
            while (this.index < this.limit && this.source[this.index] != ']') this.index++;
            if (this.index == this.limit) throw Error(LatexErrorKind.UnbalancedGroup);
            model = this.source.Substring(modelStart, this.index - modelStart);
            this.index++;
        }
        var values = RawGroup(token);
        return (model, values, this.source.Substring(start, this.index - start));
    }

    private string? ResolveColor(string? model, string values, string detail, string token, int position)
    {
        var color = LatexColor.Parse(model, values);
        if (color is not null) return color;
        if (approximations is null) throw Error(LatexErrorKind.UnsupportedColor, position, detail);
        this.parserApproximations.Add((position, token));
        return null;
    }

    private List<XElement> TextColor(string token, int position)
    {
        var (model, values, detail) = ColorSpecification(token);
        var savedColor = this.activeColor;
        this.activeColor = null;
        var content = Argument(token);
        this.activeColor = savedColor;
        ApplyColor(content, ResolveColor(model, values, detail, token, position));
        return content;
    }

    private static void ApplyColor(IEnumerable<XElement> content, string? color)
    {
        if (color is null) return;
        foreach (var element in content.SelectMany(node => node.DescendantsAndSelf()))
        {
            if (element.Annotation<EquationNumber>() is not null) continue;
            if (element.Name == M + "r") SetRunColor(element, color);
            else if (element.Name.Namespace == M && element.Name.LocalName is
                "acc" or "bar" or "borderBox" or "box" or "d" or "eqArr" or "f" or "func" or "groupChr" or
                "limLow" or "limUpp" or "m" or "nary" or "phant" or "rad" or "sPre" or "sSub" or "sSubSup" or "sSup")
            {
                var name = M + (element.Name.LocalName + "Pr");
                var properties = element.Element(name);
                if (properties is null)
                {
                    properties = new XElement(name);
                    element.AddFirst(properties);
                }
                var control = properties.Element(M + "ctrlPr");
                if (control is null)
                {
                    control = E("ctrlPr");
                    properties.Add(control);
                }
                SetRunColor(control, color);
            }
        }
    }

    private static void SetRunColor(XElement element, string color)
    {
        var properties = element.Element(W + "rPr");
        if (properties is null)
        {
            properties = new XElement(W + "rPr");
            var mathProperties = element.Element(M + "rPr");
            if (mathProperties is null) element.AddFirst(properties);
            else mathProperties.AddAfterSelf(properties);
        }
        if (properties.Element(W + "color") is null)
            properties.Add(new XElement(W + "color", new XAttribute(W + "val", color)));
    }

    private List<XElement> ReadLabel(string token, int position)
    {
        var label = RawGroup(token);
        if (label.Length == 0) throw Error(LatexErrorKind.MissingArgument, position, token);
        if (this.numberingRow is { } row)
        {
            if (row.Label is not null) throw Error(LatexErrorKind.MisplacedToken, position);
            row.Label = label;
            row.LabelPosition = position;
            this.labelRows.Add(row);
        }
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
        if (char.IsHighSurrogate(token[0]) && this.index < this.limit) token += this.source[this.index++];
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
        var raw = RawGroup(token);
        var after = this.index;
        var start = after - raw.Length - 1;
        var content = new StringBuilder();
        for (var i = 0; i < raw.Length; i++)
        {
            if (raw[i] == '\\' && raw.Substring(i).StartsWith(@"\label", StringComparison.Ordinal)
                && (i + 6 == raw.Length || !IsLetter(raw[i + 6])))
            {
                this.index = start + i + 6;
                ReadLabel(@"\label", start + i);
                i = this.index - start - 1;
            }
            else
            {
                content.Append(raw[i]);
                if (raw[i] == '\\' && i + 1 < raw.Length) content.Append(raw[++i]);
            }
        }
        this.index = after;
        var text = Run(content.ToString());
        Properties(text).Add(E("nor"));
        if (token is @"\textbf" or @"\textit")
            text.Element(M + "rPr")!.AddAfterSelf(new XElement(W + "rPr", new XElement(W + (token == @"\textbf" ? "b" : "i"))));
        return [text];
    }

    private List<XElement> Fraction(string command, string token, int position)
    {
        if (command == "cfrac" && Peek() == "[") throw Error(LatexErrorKind.UnsupportedCommand, detail: token);
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var scope = command is "dfrac" or "dbinom" or "cfrac" or "tfrac" or "tbinom"
            ? StartStyle(command[0] is 'd' or 'c' ? MathStyle.D : MathStyle.T, token, position) : null;
        this.fractions++;
        var partStyle = this.FractionStyle;
        var partSize = this.style == MathStyle.T && this.FullSizeContext ? -1 : 0;
        var binomial = command is "binom" or "dbinom" or "tbinom";
        var fraction = E("f", binomial ? E("fPr", Val("type", "noBar")) : null,
            E("num", SizeBox(StyleArgument(token, partStyle), partSize)), E("den", SizeBox(StyleArgument(token, partStyle), partSize)));
        List<XElement> result = [binomial ? Delimiter("(", ")", fraction) : fraction];
        if (scope is not null)
        {
            FinishStyle(scope, replacement: binomial ? @"\binom" : @"\frac");
            result = StyleBox(result, scope);
        }
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        return result;
    }

    private string? RawOptionalArgument(string token)
    {
        if (Peek() != "[") return null;
        var position = this.index;
        Take();
        var start = this.index;
        var depth = 0;
        while (true)
        {
            var next = Peek();
            if (next == "" || (next == "}" && depth == 0))
                throw Error(LatexErrorKind.UnclosedOptionalArgument, position, token);
            if (next == "]" && depth == 0)
            {
                var value = this.source.Substring(start, this.index - start);
                Take();
                return value;
            }
            if (next == "{") depth++;
            if (next == "}") depth--;
            Take();
        }
    }

    private void DropOption(string token, int position, int count = 1)
    {
        if (RawOptionalArgument(token) is null) return;
        for (var i = 1; i < count; i++)
            if (RawOptionalArgument(token) is null) break;
        if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
        this.parserApproximations.Add((position, token));
    }

    private List<XElement> SkewedFraction(string command, string token, int position)
    {
        this.fractions++;
        DropOption(token, position);
        var numerator = StyleArgument(token, this.FractionStyle);
        if (command == "sfrac") DropOption(token, position);
        return [E("f", E("fPr", Val("type", "skw")), E("num", numerator), E("den", StyleArgument(token, this.FractionStyle)))];
    }

    private List<XElement> ShownPhantom(string command, string token, int position)
    {
        var properties = E("phantPr");
        StyleScope? scope = null;
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        if (command == "mathrlap")
        {
            Skip();
            var optionPosition = this.index + 1;
            var rawOption = RawOptionalArgument(token);
            var option = rawOption?.Trim();
            if (rawOption is not null) optionPosition += rawOption.Length - rawOption.TrimStart().Length;
            if (option is not null && StyleCommand(option) is MathStyle target)
                scope = StartStyle(target, option, optionPosition);
            else if (!string.IsNullOrEmpty(option))
            {
                if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
                this.parserApproximations.Add((position, token));
            }
            properties.Add(Val("zeroWid", "1"));
        }
        else
        {
            var option = RawOptionalArgument(token)?.Trim() ?? "tb";
            if (option is not ("t" or "b" or "tb"))
                throw Error(LatexErrorKind.UnsupportedCommand, position, token + "[" + option + "]");
            if (option is "t" or "tb") properties.Add(Val("zeroAsc", "1"));
            if (option is "b" or "tb") properties.Add(Val("zeroDesc", "1"));
        }
        var content = Argument(token);
        if (scope is not null && content.Count > 0) { FinishStyle(scope); content = StyleBox(content, scope); }
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        return [E("phant", properties, E("e", content))];
    }

    private List<XElement> Prescript(string token)
    {
        var superscript = StyleArgument(token, this.ScriptStyle);
        var subscript = StyleArgument(token, this.ScriptStyle);
        return [E("sPre", E("sub", subscript), E("sup", superscript), E("e", Argument(token)))];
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
        var degree = InStyle(MathStyle.SS, OptionalArgument);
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
        var lower = InStyle(this.ScriptStyle, OptionalArgument) ?? [];
        var upper = StyleArgument(token, this.ScriptStyle);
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
        if (command == "boxed") this.fixedStyles++;
        var properties = E("borderBoxPr");
        if (command != "boxed")
        {
            properties.Add(Val("hideTop", "1"), Val("hideBot", "1"), Val("hideLeft", "1"), Val("hideRight", "1"));
            if (command is "cancel" or "xcancel") properties.Add(Val("strikeBLTR", "1"));
            if (command is "bcancel" or "xcancel") properties.Add(Val("strikeTLBR", "1"));
        }
        return [E("borderBox", properties, E("e", StyleArgument(token, command == "boxed" ? MathStyle.D : this.style)))];
    }

    private List<XElement> Negation(int position)
    {
        var token = Peek();
        if (token is "" or "}") throw Error(LatexErrorKind.MissingArgument, detail: @"\not");
        // The operand as written: a typed character (both halves of a surrogate pair) or one command token.
        var operand = char.IsHighSurrogate(token[0]) && this.index + 1 < this.limit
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

    private List<XElement> Brace(string command, string token, int position)
    {
        if (command is "overbracket" or "underbracket")
        {
            DropOption(token, position, 2);
        }
        var upper = command.StartsWith("over", StringComparison.Ordinal);
        var character = command switch
        {
            "overbracket" => "\u23B4", // TOP SQUARE BRACKET
            "underbracket" => "\u23B5", // BOTTOM SQUARE BRACKET
            "overparen" => "\u23DC", // TOP PARENTHESIS
            "underparen" => "\u23DD", // BOTTOM PARENTHESIS
            _ => upper ? "⏞" : "⏟",
        };
        var group = E("groupChr", E("groupChrPr", Val("chr", character),
            Val("pos", upper ? "top" : "bot"), Val("vertJc", upper ? "bot" : "top")), E("e", Argument(token)));
        if (Peek() == (upper ? "^" : "_"))
        {
            Take();
            group = E(upper ? "limUpp" : "limLow", E("e", group), E("lim", StyleArgument(token, this.ScriptStyle)));
        }
        return [group];
    }

    private List<XElement> Overset(string command, string token)
    {
        var label = StyleArgument(token, this.ScriptStyle);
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

    private List<XElement> AutoBrace()
    {
        var plain = Peek() == "*" || (PeekCommand() is string size && LatexSymbols.AutoBraceSizes.Contains(size));
        if (plain) Take();
        var opening = Peek();
        var position = this.index;
        if (opening is "" or "}") throw Error(LatexErrorKind.MissingArgument, detail: @"\ab");
        if (!LatexSymbols.AutoBracePairs.TryGetValue(opening, out var closing))
            throw Error(LatexErrorKind.InvalidDelimiter, position);
        Take();
        var start = this.index;
        var end = FindAutoBraceEnd(opening, closing, position);
        return ParseAutoBrace(opening, closing, start, end, plain, true);
    }

    private int FindAutoBraceEnd(string opening, string closing, int position)
    {
        var depth = 0;
        while (true)
        {
            var token = Peek();
            var end = this.index;
            if (token == "" || (token == "}" && closing != "}")) throw Error(LatexErrorKind.UnclosedDelimiter, position, closing);
            Take();
            if (token == "{") { SkipAutoBraceGroup(position, closing); continue; }
            if (token == closing && depth-- == 0) return end;
            if (token == opening && opening != closing) depth++;
        }
    }

    private void SkipAutoBraceGroup(int position, string closing)
    {
        var depth = 1;
        while (depth > 0)
        {
            var token = Take();
            if (token == "") throw Error(LatexErrorKind.UnclosedDelimiter, position, closing);
            if (token == "{") depth++;
            if (token == "}") depth--;
        }
    }

    private List<XElement> NamedAutoBrace(string command, string token, int position)
    {
        var star = Peek() == "*";
        if (star) Take();
        var size = AutoBraceSize(token);
        if (!star && size is not null && !LatexSymbols.AutoBraceSizes.Contains(size))
            throw Error(LatexErrorKind.UnsupportedCommand, position, token + "[" + size + "]");
        var argument = Peek();
        if (argument is "" or "}" or @"\end" or @"\right" or "&" or @"\\" or "^" or "_")
            throw Error(LatexErrorKind.MissingArgument, detail: token);
        var start = this.index;
        Take();
        var end = this.index;
        if (argument == "{") { start = this.index; end = FindAutoBraceEnd("{", "}", start - 1); }
        var opening = LatexSymbols.NamedAutoBraces[command];
        var closing = LatexSymbols.AutoBracePairs[opening];
        return ParseAutoBrace(opening, closing, start, end, star || size is not null, false);
    }

    private string? AutoBraceSize(string command)
    {
        if (Peek() != "[") return null;
        var position = this.index;
        Take();
        var start = this.index;
        while (Peek() != "]")
        {
            if (Peek() is "" or "}") throw Error(LatexErrorKind.UnclosedOptionalArgument, position, command);
            Take();
        }
        var text = this.source.Substring(start, this.index - start);
        Take();
        return text;
    }

    private List<XElement> ParseAutoBrace(string opening, string closing, int start, int end, bool plain, bool scoped)
    {
        // The pre-scan left the index after the closing token; the content is parsed again from start to end.
        var afterClosing = this.index;
        var savedColor = this.activeColor;
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var openingCharacter = AutoBraceCharacter(opening);
        var closingCharacter = AutoBraceCharacter(closing);
        var content = BoundedAutoBrace(openingCharacter, closingCharacter, start, end, plain);
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        if (this.index < afterClosing) Take(); // the closing token (absent for a single-token argument)
        if (!plain) return content;
        var last = Run(closingCharacter);
        ApplyColor([last], this.activeColor);
        if (scoped) this.activeColor = savedColor;
        var (sub, sup, _) = ReadScripts();
        var scripted = ApplyScripts([last], sub, sup);
        ApplyColor(scripted, this.activeColor);
        content.AddRange(scripted);
        return content;
    }

    private List<XElement> BoundedAutoBrace(string openingCharacter, string closingCharacter, int start, int end, bool plain)
    {
        var savedLimit = this.limit;
        this.index = start;
        SetLimit(end);
        try
        {
            var content = plain ? PlainAutoBrace(openingCharacter) : [LeftRight(openingCharacter, closingCharacter)];
            if (this.index != end) throw Error(LatexErrorKind.UnbalancedGroup);
            return content;
        }
        finally { SetLimit(savedLimit); }
    }

    private void SetLimit(int value)
    {
        this.limit = value;
        this.peekedIndex = -1;
    }

    private List<XElement> PlainAutoBrace(string begin)
    {
        List<XElement> content = [Run(begin)];
        ApplyColor(content, this.activeColor);
        content.AddRange(SequenceContent(() => this.index == this.limit));
        return content;
    }

    private static string AutoBraceCharacter(string token) => token switch
    {
        "<" => LatexSymbols.Characters["langle"],
        ">" => LatexSymbols.Characters["rangle"],
        _ => token.StartsWith("\\", StringComparison.Ordinal) ? LatexSymbols.Characters[token.Substring(1)] : token,
    };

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
        while (this.index < this.limit)
        {
            var c = this.source[this.index++];
            if (c == '\\' && this.index < this.limit)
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
            var value = StyleArgument(token, this.ScriptStyle);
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
        // A switch that changes the style ends the operand; a no-op switch stays inside it.
        if (StyleCommand(token) is MathStyle target) return target != this.style;
        return token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle" or @"\tag" or @"\notag" or @"\nonumber"
            or "+" or "-" or "−" or "=" or "<" or ">" or "]"
            || (PeekCommand() is string command && LatexSymbols.Relations.Contains(command))
            || (token.Length == 1 && LatexSymbols.RelationCharacters.Contains(token[0]));
    }

    private (List<XElement>? Sub, List<XElement>? Sup) CornerScripts(string command)
    {
        if (Peek() != "{") throw Error(LatexErrorKind.MissingArgument, detail: command);
        Take();
        List<XElement>? sub = null, sup = null;
        var explicitSup = false;
        while (Peek() != "}")
        {
            var token = Peek();
            var position = this.index;
            if (token is not ("_" or "^" or "'")) throw Error(LatexErrorKind.MisplacedToken, position);
            Take();
            if (token == "'")
            {
                if (explicitSup) throw Error(LatexErrorKind.DoubleScript, position);
                (sup ??= []).Add(Character(token));
            }
            else
            {
                if (token == "_" ? sub is not null : explicitSup) throw Error(LatexErrorKind.DoubleScript, position);
                var value = StyleArgument(token, this.ScriptStyle);
                if (token == "_") sub = value;
                else
                {
                    explicitSup = true;
                    (sup ??= []).AddRange(value);
                }
            }
        }
        Take();
        return (sub, sup);
    }

    private List<XElement> Sideset(string token, int position)
    {
        var scope = StartStyle(MathStyle.D, token, position);
        var (leftSub, leftSup) = CornerScripts(token);
        var (rightSub, rightSup) = CornerScripts(token);
        if (Peek() == "") throw Error(LatexErrorKind.MissingArgument, detail: token);
        if (PeekCommand() is not string command || !LatexSymbols.Nary.TryGetValue(command, out var character))
            throw Error(LatexErrorKind.MisplacedToken);
        Take();
        this.largeOperators++;
        var block = E("nary", E("naryPr", Val("chr", character), Val("limLoc", "subSup"),
            Val("subHide", rightSub is null ? "1" : "0"), Val("supHide", rightSup is null ? "1" : "0")),
            E("sub", rightSub), E("sup", rightSup),
            E("e", E("phant", E("phantPr", Val("show", "0"), Val("zeroWid", "1"), Val("zeroAsc", "1"), Val("zeroDesc", "1")), E("e"))));
        if (leftSub is not null || leftSup is not null)
            block = E("sPre", E("sub", leftSub), E("sup", leftSup), E("e", block));
        FinishStyle(scope);
        var content = StyleBox([block], scope);
        this.style = scope.From;
        this.reducedContext = scope.ReducedContext;
        var (sub, sup, location) = ReadScripts(true);
        if ((location ?? (this.style == MathStyle.D ? "undOvr" : "subSup")) == "subSup")
            return ApplyScripts(content, sub, sup);
        if (sub is not null) content = [E("limLow", E("e", content), E("lim", sub))];
        if (sup is not null) content = [E("limUpp", E("e", content), E("lim", sup))];
        return content;
    }

    private XElement Nary(string command, string character)
    {
        this.largeOperators++;
        var (sub, sup, location) = ReadScripts(true);
        location ??= command.Contains("int") ? "subSup" : "undOvr";
        return E("nary", E("naryPr", Val("chr", character), Val("limLoc", location),
            Val("subHide", sub is null ? "1" : "0"), Val("supHide", sup is null ? "1" : "0")),
            E("sub", sub), E("sup", sup), E("e", SequenceContent(OperandEnd)));
    }

    private XElement Function(string command)
    {
        var starred = command == "operatorname" && Peek() == "*";
        if (starred) Take();
        var limitFunction = starred || LatexSymbols.LimitFunctions.Contains(command);
        var name = Run(command == "operatorname" ? RawGroup(starred ? @"\operatorname*" : @"\operatorname") : command);
        Properties(name).Add(Val("sty", "p"));
        var (sub, sup, location) = ReadScripts(limits: limitFunction);
        List<XElement> names = [name];
        if (limitFunction && (location ?? (this.style == MathStyle.D ? "undOvr" : "subSup")) == "undOvr")
        {
            if (sub is not null) names = [E("limLow", E("e", names), E("lim", sub))];
            if (sup is not null) names = [E("limUpp", E("e", names), E("lim", sup))];
        }
        else names = ApplyScripts(names, sub, sup);
        while (Peek() == @"\color" || StyleCommand(Peek()) == this.style)
        {
            if (Peek() == @"\color") ColorDeclaration();
            else Take();
        }
        return E("func", E("fName", names), E("e", FunctionArgument()));
    }

    private static readonly HashSet<string> FunctionEndingCommands = new(
        ("colon cdotp pm mp times div cdot ast circ bullet oplus ominus otimes oslash odot cap cup wedge land vee lor " +
        "setminus smallsetminus amalg bigtriangledown bigtriangleup dagger ddagger diamond star triangleleft triangleright " +
        "uplus wr bigcirc sqcap sqcup Cap Cup doublecap doublecup barwedge veebar doublebarwedge boxdot boxminus boxplus " +
        "boxtimes centerdot circledast circledcirc circleddash curlyvee curlywedge divideontimes dotplus intercal " +
        "leftthreetimes rightthreetimes ltimes rtimes bmod pmod mod pod operatorname sideset overbrace underbrace " +
        "overset underset stackrel xrightarrow xleftarrow bigm Bigm biggm Biggm " +
        "frac dfrac tfrac cfrac sfrac nicefrac binom dbinom tbinom left " +
        ", : ; quad qquad thinspace medspace thickspace nobreakspace enspace text textrm mbox textbf textit").Split(' '),
        StringComparer.Ordinal);

    private bool FunctionEndingItem() => OperandEnd() || Peek() is ":" or "," or ";" or "*" or "~" or @"\ "
        || PeekCommand() is string command && (FunctionEndingCommands.Contains(command)
            || LatexSymbols.Functions.Contains(command) || LatexSymbols.LimitFunctions.Contains(command)
            || LatexSymbols.Nary.ContainsKey(command));

    private enum FunctionBracket { None, Open, Close, SingleBar, DoubleBar }

    private static FunctionBracket FunctionBracketKind(string token) => token switch
    {
        "(" or "[" or @"\{" or @"\lbrace" or @"\langle" or @"\lfloor" or @"\lceil" => FunctionBracket.Open,
        ")" or "]" or @"\}" or @"\rbrace" or @"\rangle" or @"\rfloor" or @"\rceil" => FunctionBracket.Close,
        "|" or @"\vert" or @"\lvert" or @"\rvert" => FunctionBracket.SingleBar,
        @"\|" or @"\Vert" or @"\lVert" or @"\rVert" => FunctionBracket.DoubleBar,
        _ => FunctionBracket.None,
    };

    private List<XElement> FunctionArgument()
    {
        if (OperandEnd()) return [];
        var first = true;
        var single = false;
        var through = -1;
        return SequenceContent(() =>
        {
            if (this.index <= through) return false;
            if (single) return true;
            var cursor = this.index;
            var token = FunctionLookaheadToken(ref cursor);
            if (token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle") return true;
            if (token is @"\color" or @"\label" or @"\!" or @"\negthinspace" or @"\negmedspace" or @"\negthickspace"
                || StyleCommand(token) == this.style) return false;
            var kind = FunctionLookaheadBracket(token, ref cursor);
            if (!first && (FunctionEndingItem() || kind is FunctionBracket.Close or FunctionBracket.SingleBar or FunctionBracket.DoubleBar)) return true;
            if (first && FunctionEndingItem()) single = true;
            else if (kind is FunctionBracket.Open or FunctionBracket.SingleBar or FunctionBracket.DoubleBar)
            {
                through = FunctionBracketEnd(cursor, kind);
                if (through < 0)
                {
                    if (!first) return true;
                    single = true;
                }
            }
            first = false;
            return false;
        });
    }

    // Lookahead uses only local source offsets. Groups, command arguments and scripts
    // are skipped as units; their delimiters cannot match a delimiter in this list.
    private string FunctionLookaheadToken(ref int cursor)
    {
        while (cursor < this.limit)
        {
            if (char.IsWhiteSpace(this.source[cursor])) { cursor++; continue; }
            if (this.source[cursor] != '%') break;
            while (cursor < this.limit && this.source[cursor] != '\n') cursor++;
        }
        if (cursor == this.limit) return "";
        var start = cursor++;
        if (this.source[start] == '\\' && cursor < this.limit)
        {
            if (IsLetter(this.source[cursor]))
                while (cursor < this.limit && IsLetter(this.source[cursor])) cursor++;
            else cursor++;
        }
        return this.source.Substring(start, cursor - start);
    }

    private FunctionBracket FunctionLookaheadBracket(string token, ref int cursor)
    {
        if (token.StartsWith("\\", StringComparison.Ordinal) && LatexSymbols.SizedDelimiterCommands.Contains(token.Substring(1)))
        {
            var delimiter = FunctionLookaheadToken(ref cursor);
            if (token.EndsWith("m", StringComparison.Ordinal)) return FunctionBracket.None;
            token = delimiter;
        }
        return FunctionBracketKind(token);
    }

    private int FunctionBracketEnd(int cursor, FunctionBracket opening)
    {
        var depth = opening == FunctionBracket.Open ? 1 : 0;
        while (cursor < this.limit)
        {
            while (true)
            {
                var next = cursor;
                var script = FunctionLookaheadToken(ref next);
                if (script is not ("^" or "_")) break;
                cursor = next;
                FunctionLookaheadArgument(FunctionLookaheadToken(ref cursor), ref cursor);
            }
            var token = FunctionLookaheadToken(ref cursor);
            var start = cursor - token.Length;
            if (token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle") return -1;
            var kind = FunctionLookaheadBracket(token, ref cursor);
            if (kind == FunctionBracket.Open) depth++;
            else if (kind == FunctionBracket.Close)
            {
                if (depth == 0) return -1;
                if (--depth == 0 && opening == FunctionBracket.Open) return start;
            }
            else if (depth == 0 && kind == opening) return start;
            if (kind == FunctionBracket.None && !(token.StartsWith("\\", StringComparison.Ordinal)
                && LatexSymbols.SizedDelimiterCommands.Contains(token.Substring(1)))) FunctionLookaheadArgument(token, ref cursor);
        }
        return -1;
    }

    private void FunctionLookaheadArgument(string token, ref int cursor)
    {
        if (token == "{")
        {
            var depth = 1;
            while (depth > 0 && cursor < this.limit)
            {
                var next = FunctionLookaheadToken(ref cursor);
                if (next == "{") depth++;
                if (next == "}") depth--;
            }
            return;
        }
        if (!token.StartsWith("\\", StringComparison.Ordinal)) return;
        var command = token.Substring(1);
        if (LatexSymbols.SizedDelimiterCommands.Contains(command) || command == "not")
        {
            FunctionLookaheadToken(ref cursor);
            return;
        }
        if (command == "ab")
        {
            var delimiter = FunctionLookaheadToken(ref cursor);
            if (delimiter == "*" || delimiter.StartsWith("\\", StringComparison.Ordinal)
                && LatexSymbols.AutoBraceSizes.Contains(delimiter.Substring(1))) delimiter = FunctionLookaheadToken(ref cursor);
            if (!LatexSymbols.AutoBracePairs.TryGetValue(delimiter, out var closing)) return;
            var depth = 1;
            while (depth > 0 && cursor < this.limit)
            {
                var next = FunctionLookaheadToken(ref cursor);
                if (next == closing) depth--;
                else if (next == delimiter) depth++;
                if (next == "{") FunctionLookaheadArgument(next, ref cursor);
            }
            return;
        }
        if (command is "left" or "begin")
        {
            var depth = 1;
            var end = command == "left" ? @"\right" : @"\end";
            while (depth > 0 && cursor < this.limit)
            {
                var next = FunctionLookaheadToken(ref cursor);
                if (next == token) depth++;
                if (next == end) depth--;
                if (next == "{") FunctionLookaheadArgument(next, ref cursor);
            }
            FunctionLookaheadArgument(FunctionLookaheadToken(ref cursor), ref cursor);
            return;
        }
        var count = command switch
        {
            "frac" or "dfrac" or "tfrac" or "cfrac" or "sfrac" or "nicefrac" or "binom" or "dbinom" or "tbinom"
                or "overset" or "underset" or "stackrel" or "textcolor" => 2,
            "prescript" or "sideset" => 3,
            "color" or "label" or "text" or "textrm" or "mbox" or "textbf" or "textit" or "operatorname"
                or "sqrt" or "phantom" or "hphantom" or "vphantom" or "smash" or "mathrlap" or "ensuremath"
                or "overline" or "underline" or "overbrace" or "underbrace" or "overbracket" or "underbracket"
                or "overparen" or "underparen" or "overrightarrow" or "overleftarrow" or "overleftrightarrow"
                or "underrightarrow" or "underleftarrow" or "underleftrightarrow" or "boxed" or "cancel" or "bcancel" or "xcancel"
                or "mathrm" or "mathit" or "mathbf" or "mathsf" or "mathtt" or "mathbb" or "mathcal" or "mathfrak"
                or "boldsymbol" or "bm" or "mathnormal" or "pmod" or "pod" or "mod" or "xrightarrow" or "xleftarrow"
                or "pab" or "bab" or "Bab" or "vab" or "aab" or "Vab" => 1,
            _ => LatexSymbols.Accents.ContainsKey(command) ? 1 : 0,
        };
        if (count == 0) return;
        var option = cursor;
        var optionToken = FunctionLookaheadToken(ref option);
        if ((command == "operatorname" || LatexSymbols.NamedAutoBraces.ContainsKey(command)) && optionToken == "*")
        {
            cursor = option;
            optionToken = FunctionLookaheadToken(ref option);
        }
        if (command is "sqrt" or "color" or "textcolor" or "smash" or "mathrlap" or "sfrac" or "nicefrac"
            or "overbracket" or "underbracket" or "xrightarrow" or "xleftarrow" or "pab" or "bab" or "Bab" or "vab" or "aab" or "Vab")
        {
            if (optionToken == "[")
            {
                cursor = option;
                while (cursor < this.limit)
                {
                    var next = FunctionLookaheadToken(ref cursor);
                    if (next == "]") break;
                    if (next == "{") FunctionLookaheadArgument(next, ref cursor);
                }
            }
        }
        for (var i = 0; i < count; i++) FunctionLookaheadArgument(FunctionLookaheadToken(ref cursor), ref cursor);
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

    private XElement LeftRight() => LeftRight(ReadDelimiter());

    private XElement LeftRight(string begin, string? end = null)
    {
        var savedColor = this.activeColor;
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var scopes = new List<StyleScope>();
        var entries = new List<XElement>();
        string? separator = null;
        while (true)
        {
            entries.Add(E("e", SequenceContent(() => Peek() == @"\middle" || (end is null ? Peek() == @"\right" : this.index == this.limit), continued: scopes)));
            if (end is not null && this.index == this.limit) break;
            if (Take() == @"\right") break;
            separator = ReadDelimiter();
        }
        end ??= ReadDelimiter();
        foreach (var scope in scopes)
            if (scope.HasContent) FinishStyle(scope);
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        this.activeColor = savedColor;
        return E("d", E("dPr", Val("begChr", begin), separator is null ? null : Val("sepChr", separator), Val("endChr", end)), entries);
    }

    private List<XElement> Environment(int position)
    {
        var name = RawGroup(@"\begin");
        if (!LatexSymbols.Environments.Contains(name)) throw Error(LatexErrorKind.UnsupportedEnvironment, position, name);
        if (this.mode == MathMode.Inline && LatexSymbols.DisplayEnvironments.Contains(name)) throw Error(LatexErrorKind.MisplacedToken, position);
        string? baseJc = null;
        if (name is "aligned" or "gathered" or "array")
        {
            var option = RawOptionalArgument(@"\begin")?.Trim();
            baseJc = option switch
            {
                null or "c" => null,
                "t" => "top",
                "b" => "bottom",
                _ => throw Error(LatexErrorKind.UnsupportedEnvironment, position, name + "[" + option + "]"),
            };
        }
        var columns = name == "array" ? ArrayColumns(position) : null;
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var smallScope = name == "smallmatrix" ? StartStyle(MathStyle.S, @"\begin{smallmatrix}", position) : null;
        if (smallScope is null) this.fixedStyles++;
        var matrix = name is "cases" or "array" || name.EndsWith("matrix", StringComparison.Ordinal);
        var equation = name is "equation" or "equation*";
        var alignment = name is "align" or "align*" or "aligned" or "split";
        var automatic = name is "equation" or "align" or "gather";
        var savedRow = this.numberingRow;
        var ownsRow = equation || name is "align" or "align*" or "gather" or "gather*";
        var rows = new List<Row>();
        var matrixRows = new List<XElement>();
        while (true)
        {
            if (name == "array")
            {
                ArrayRules();
                if (Peek() == @"\end" && matrixRows.Count > 0) break;
            }
            var row = new Row { Automatic = automatic };
            if (ownsRow) this.numberingRow = row;
            var cells = new List<XElement>();
            while (true)
            {
                var content = InStyle(matrix ? (name == "smallmatrix" ? MathStyle.S : MathStyle.T) : MathStyle.D,
                    () => Sequence(() => EnvironmentEntryEnd(equation, matrix), matrix ? null : row, alignment));
                if (matrix) cells.Add(E("e", content));
                else row.Content.AddRange(content);
                if (!matrix || Peek() != "&") break;
                if (columns is not null && cells.Count >= columns.Alignments.Count)
                    throw Error(LatexErrorKind.MisplacedToken);
                Take();
            }
            rows.Add(row);
            if (matrix) matrixRows.Add(E("mr", cells));
            if (Peek() == @"\end") break;
            RowBreak();
            if (Peek() == @"\end") break;
        }
        this.numberingRow = savedRow;
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        Take();
        if (RawGroup(@"\end") != name) throw Error(LatexErrorKind.UnbalancedGroup);
        if (matrix)
        {
            if (name == "cases") return [Cases(matrixRows)];
            var width = columns?.Alignments.Count ?? matrixRows.Max(row => row.Elements(M + "e").Count());
            foreach (var row in matrixRows)
                while (row.Elements(M + "e").Count() < width) row.Add(E("e"));
            var result = E("m", matrixRows);
            if (columns is not null)
            {
                var groups = E("mcs");
                for (var i = 0; i < width;)
                {
                    var start = i++;
                    while (i < width && columns.Alignments[i] == columns.Alignments[start]) i++;
                    groups.Add(E("mc", E("mcPr", Val("count", (i - start).ToString(System.Globalization.CultureInfo.InvariantCulture)),
                        Val("mcJc", columns.Alignments[start]))));
                }
                result.AddFirst(E("mPr", baseJc is null ? null : Val("baseJc", baseJc), groups));
                var content = new List<XElement>();
                if (!columns.Left) content.Add(Run("\u2002")); // EN SPACE
                content.Add(result);
                if (!columns.Right) content.Add(Run("\u2002")); // EN SPACE
                return content;
            }
            if (smallScope is not null)
            {
                FinishStyle(smallScope, smallMatrix: true);
                return smallScope.From == MathStyle.SS ? [result] : StyleBox([result], smallScope);
            }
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
        return [EquationArray(rows, baseJc)];
    }

    private sealed class ArraySpecification
    {
        internal readonly List<string> Alignments = [];
        internal bool Left, Right;
    }

    private ArraySpecification ArrayColumns(int position)
    {
        var raw = RawGroup(@"\begin");
        var offset = 0;
        LatexConversionException Invalid() => Error(LatexErrorKind.UnsupportedEnvironment, position, "array{" + raw + "}");
        void Space() { while (offset < raw.Length && char.IsWhiteSpace(raw[offset])) offset++; }
        string Group()
        {
            Space();
            if (offset == raw.Length || raw[offset++] != '{') throw Invalid();
            var start = offset;
            var depth = 1;
            while (offset < raw.Length)
            {
                var c = raw[offset++];
                if (c == '{') depth++;
                if (c == '}' && --depth == 0) return raw.Substring(start, offset - start - 1);
            }
            throw Invalid();
        }
        // Each sequence is bounded by 255 columns; repeated non-column markers are collapsed.
        List<char> Read(bool nested)
        {
            var items = new List<char>();
            var count = 0;
            void Append(char item)
            {
                if (item is 'l' or 'c' or 'r')
                {
                    if (++count > 255) throw Invalid();
                }
                else if (items.Count > 0 && items[items.Count - 1] == item) return;
                items.Add(item);
            }
            while (true)
            {
                Space();
                if (offset == raw.Length) { if (nested) throw Invalid(); return items; }
                var item = raw[offset++];
                if (item == '}' && nested) return items;
                if (item is 'l' or 'c' or 'r' or '|') Append(item);
                else if (item == '@')
                {
                    if (!string.IsNullOrWhiteSpace(Group())) throw Invalid();
                    Append('@');
                }
                else if (item == '*')
                {
                    var number = Group();
                    var repeat = 0;
                    if (number.Length == 0) throw Invalid();
                    foreach (var digit in number)
                    {
                        if (digit is < '0' or > '9') throw Invalid();
                        repeat = Math.Min(256, (repeat * 10) + digit - '0');
                    }
                    if (repeat == 0) throw Invalid();
                    Space();
                    if (offset == raw.Length || raw[offset++] != '{') throw Invalid();
                    var part = Read(true);
                    var partColumns = part.Count(c => c is 'l' or 'c' or 'r');
                    if (count + (partColumns * repeat) > 255) throw Invalid();
                    for (var i = 0; i < (partColumns == 0 ? 1 : repeat); i++)
                        foreach (var c in part) Append(c);
                }
                else throw Invalid();
            }
        }
        var tokens = Read(false);
        var result = new ArraySpecification();
        var lastColumn = tokens.FindLastIndex(c => c is 'l' or 'c' or 'r');
        if (lastColumn < 0) throw Invalid();
        for (var i = 0; i < tokens.Count; i++)
        {
            var token = tokens[i];
            if (token is 'l' or 'c' or 'r') result.Alignments.Add(token == 'l' ? "left" : token == 'r' ? "right" : "center");
            else if (token == '@' && result.Alignments.Count == 0) result.Left = true;
            else if (token == '@' && i > lastColumn) result.Right = true;
            else
            {
                if (approximations is null) throw Invalid();
                this.parserApproximations.Add((position, token == '|' ? @"\begin{array}{c|c}" : @"\begin{array}{c@{}c}"));
            }
        }
        return result;
    }

    private void ArrayRules()
    {
        while (Peek() is @"\hline" or @"\cline")
        {
            var position = this.index;
            var token = Take();
            if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
            if (token == @"\cline") RawGroup(token);
            this.parserApproximations.Add((position, token));
        }
    }

    private void RowBreak()
    {
        var position = this.index;
        Take();
        if (Peek() == "*") Take();
        var option = RawOptionalArgument(@"\\");
        if (option is null) return;
        if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, @"\\[" + option + "]");
        this.parserApproximations.Add((position, @"\\"));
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

    private XElement EquationArray(List<Row> rows, string? baseJc = null)
        => E("eqArr", baseJc is not null || rows.Any(Numbered)
            ? E("eqArrPr", baseJc is null ? null : Val("baseJc", baseJc), rows.Any(Numbered) ? Val("maxDist", "1") : null)
            : null, rows.Select(FinishRow));

    private static bool Numbered(Row row) => row.Tag is not null || (row.Automatic && !row.Suppress);
    private XElement FinishRow(Row row)
    {
        var result = E("e", row.Content);
        if (!Numbered(row)) return result;
        string? bookmarkName = null;
        if (row.Label is not null && !EquationLabels.TryGetBookmarkName(row.Label, out bookmarkName))
            throw Error(LatexErrorKind.LabelTooLong, row.LabelPosition, row.Label);
        var numberStart = result.Elements().Count();
        result.Add(Run("#"));
        if (row.Tag is not null)
        {
            if (bookmarkName is null) result.Add(Run(row.Tag));
            else
            {
                if (!row.TagStar) result.Add(Run("("));
                result.Add(new XElement(W + "bookmarkStart", new XAttribute(W + "name", bookmarkName)),
                    Run(row.TagStar ? row.Tag : row.Tag.Substring(1, row.Tag.Length - 2)), new XElement(W + "bookmarkEnd"));
                if (!row.TagStar) result.Add(Run(")"));
            }
        }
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
        if (bookmarkName is not null && row.Tag is null)
        {
            result.Elements().First(element => (string?)element.Element(W + "fldChar")?.Attribute(W + "fldCharType") == "begin")
                .AddBeforeSelf(new XElement(W + "bookmarkStart", new XAttribute(W + "name", bookmarkName)));
            result.Elements().First(element => (string?)element.Element(W + "fldChar")?.Attribute(W + "fldCharType") == "end")
                .AddAfterSelf(new XElement(W + "bookmarkEnd"));
        }
        foreach (var number in result.Elements().Skip(numberStart)) number.AddAnnotation(new EquationNumber());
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
