using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Xml;
using System.Xml.Linq;
using static CorrectEqn.Core.Latex.LatexSymbols;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser(LatexInput input, List<Approximation>? approximations = null,
    StructureRecorder? recorder = null)
{
    internal const int MaxNesting = 255;

    private readonly string source = input.Body;
    private int limit = input.Body.Length;
    private readonly MathMode mode = input.Mode;
    private int index;
    private int nesting;
    private int? firstNonColorPosition;
    // Record tagged arrays in closing order so a nested environment's error is reported first.
    private readonly List<(XElement Array, int TagPosition)> innerTags = [];
    private string? activeColor;
    private MathStyle style = input.Mode == MathMode.Display ? MathStyle.D : MathStyle.T;
    private bool reducedContext;
    private bool inRootDegree;
    private bool probeItems;
    // Monotonic counters include descendants without inspecting or annotating the output XML.
    // A scope's snapshots let its reproducibility check include every nested construct.
    private int fractions, fixedStyles;
    // Large operators by the style they are set in (indexed by MathStyle): a switch counts only those in its target style.
    private readonly int[] largeOperators = new int[4];
    private readonly List<(int Position, Approximation Entry, LatexErrorKind Error, string Detail)> styleApproximations = [];
    private readonly List<(int Position, string Command)> parserApproximations = [];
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
        internal int? CellLimit;
        internal List<int>? PairStarts;
        internal bool RejectTag;
        internal List<XElement>? Tag;
        internal int TagPosition;
        internal int? TagBoxPosition;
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
        if (HasInfixCommand()) ProbeFractions();
        row.Content.AddRange(Sequence(() => this.index == this.source.Length, row, allowInfix: true));
        // An outer switch is checked after its nested switches, but must be reported first.
        if (approximations is null && this.styleApproximations.Count > 0)
        {
            var first = this.styleApproximations.OrderBy(entry => entry.Position).First();
            throw Error(first.Error, first.Position, first.Detail);
        }
        if (approximations is not null)
        {
            var positioned = new List<(int Position, Approximation Entry)>();
            if (this.muSpaceApproximations is not null) positioned.AddRange(this.muSpaceApproximations);
            if (this.dotsApproximations is not null) positioned.AddRange(this.dotsApproximations);
            foreach (var (Position, Command) in this.parserApproximations.OrderBy(entry => entry.Position))
            {
                if (approximations.Any(existing => existing.Command == Command)) continue;
                var suffix = Command switch
                {
                    @"\hline" or @"\begin{array}{c|c}" or @"\begin{array}{c@{}c}" or @"\begin{multline}" or @"\begin{multline*}"
                        or @"\begin{flalign}" or @"\begin{flalign*}" => "",
                    @"\begin{alignat}" or @"\begin{alignat*}" or @"\begin{alignedat}" or @"\begin{xxalignat}" => "{\u2026}",
                    @"\cfrac" => "[\u2026]{a}{b}",
                    @"\\" => "[\u2026]",
                    @"\sfrac" => "[\u2026]{a}[\u2026]{b}",
                    @"\nicefrac" => "[\u2026]{a}{b}",
                    @"\overbracket" or @"\underbracket" => "[\u2026][\u2026]{x}",
                    @"\mathrlap" => "[\u2026]{x}",
                    @"\genfrac" => "{\u2026}{\u2026}{\u2026}{\u2026}{a}{b}",
                    @"\above" or @"\abovewithdelims" => "\u2026",
                    _ => "{\u2026}" + (Command == @"\textcolor" ? "{x}" : ""),
                };
                var replacement = Command switch
                {
                    @"\begin{array}{c|c}" or @"\begin{array}{c@{}c}" => @"\begin{array}{cc}",
                    @"\begin{multline}" => @"\begin{gather}",
                    @"\begin{multline*}" => @"\begin{gather*}",
                    @"\begin{flalign}" or @"\begin{alignat}" => @"\begin{align}",
                    @"\begin{flalign*}" or @"\begin{alignat*}" or @"\begin{xxalignat}" => @"\begin{align*}",
                    @"\begin{alignedat}" => @"\begin{aligned}",
                    @"\cfrac" => @"\cfrac{a}{b}",
                    @"\\" => Command,
                    @"\sfrac" or @"\nicefrac" => Command + "{a}{b}",
                    @"\overbracket" or @"\underbracket" or @"\mathrlap" => Command + "{x}",
                    @"\textcolor" => "x",
                    @"\genfrac" => @"\genfrac" + "{\u2026}{\u2026}{}{\u2026}{a}{b}",
                    @"\above" => @"\over",
                    @"\abovewithdelims" => @"\overwithdelims" + "\u2026",
                    _ => "",
                };
                // The option entry of \cfrac is its own entry, apart from \cfrac's style entry.
                var listed = Command == @"\cfrac" ? Command + suffix : Command;
                positioned.Add((Position, new Approximation(listed, Command + suffix, replacement)));
            }
            positioned.AddRange(this.styleApproximations.Select(entry => (entry.Position, entry.Entry)));
            foreach (var (Position, Entry) in positioned.OrderBy(entry => entry.Position))
            {
                if (!approximations.Any(existing => existing.Command == Entry.Command && existing.Kind == Entry.Kind))
                    approximations.Add(Entry);
            }
        }
        var result = Numbered(row) ? [EquationArray([row])] : row.Content;
        // A tagged inner environment must produce the entire equation, including its number.
        foreach (var (array, position) in this.innerTags)
            if (result.Count != 1 || result[0] != array) throw Error(LatexErrorKind.MisplacedToken, position);
        BoxLiteralRowSeparators(result);
        FinishLabels(result);
        return result;
    }

    private LatexConversionException Error(LatexErrorKind kind, int? position = null, string? detail = null)
        => new(kind, position ?? this.index, detail);

    private void Skip() => this.index = LatexLexer.SkipTrivia(this.source, this.index, this.limit);

    private string Peek()
    {
        while (true)
        {
            Skip();
            if (this.index != this.peekedIndex) ReadToken();
            // Removing a shift before parsing atoms keeps scripts and command arguments attached.
            if (!this.inRootDegree || this.peekedCommand is not ("leftroot" or "uproot")) return this.peekedToken;
            DropRootPosition(this.peekedToken);
        }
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
        var end = LatexLexer.ControlSequenceEnd(this.source, this.index, this.limit);
        this.peekedToken = this.source.Substring(this.index, end - this.index);
        this.peekedCommand = end == this.index + 1 ? "" : this.source.Substring(this.index + 1, end - this.index - 1);
    }

    private string Take()
    {
        var token = Peek();
        this.index += token.Length;
        return token;
    }

    private static bool IsInfix(string? command) => command is "over" or "atop" or "above" or "overwithdelims"
        or "atopwithdelims" or "abovewithdelims" or "choose" or "brace" or "brack";

    // A text match only enables the probe. Only the item handlers can tell which sequence owns a command.
    private bool HasInfixCommand()
    {
        var i = this.source.IndexOf('\\');
        while (i >= 0)
        {
            var end = LatexLexer.ControlSequenceEnd(this.source, i, this.limit);
            if (IsInfix(this.source.Substring(i + 1, end - i - 1))) return true;
            i = this.source.IndexOf('\\', end);
        }
        return false;
    }

    // Key each cell or sequence by its first token. A single pass visits nested sequences through the
    // ordinary handlers, without consuming layout operands or recording editor ranges.
    private Dictionary<int, (int Position, int? Color)>? infixPositions;

    private void ProbeFractions()
    {
        this.infixPositions = [];
        var probe = new LatexParser(new LatexInput(this.source, this.mode), approximations is null ? null : [])
        {
            probeItems = true,
            infixPositions = this.infixPositions,
        };
        try
        {
            probe.Sequence(() => probe.index == probe.limit, new Row(), allowInfix: true);
        }
        catch (LatexConversionException)
        {
            // The real parse reports errors in input order, including any earlier fraction already found.
        }
    }

    private List<XElement> Sequence(Func<bool> stop, Row? row = null, bool alignment = false, bool pairGaps = false, bool allowInfix = false)
    {
        var savedStyle = this.style;
        var savedReducedContext = this.reducedContext;
        var savedColor = this.activeColor;
        var result = SequenceContent(stop, row, alignment, savedColor, pairGaps: pairGaps, allowInfix: allowInfix);
        this.activeColor = savedColor;
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        return result;
    }

    private List<XElement> SequenceContent(Func<bool> stop, Row? row = null, bool alignment = false, string? entryColor = null,
        List<StyleScope>? continued = null, bool pairGaps = false, bool allowInfix = false)
    {
        var cellStart = -1;
        int? colorPosition = null;
        // Each prefix is the content before one nested switch. Delimiter segments share
        // scopes, but build separate boxes because a box cannot span two m:e arguments.
        var scopes = continued ?? [];
        var prefixes = new List<List<XElement>>();
        var result = new List<XElement>();
        (List<XElement> Content, int Index, XElement Space)? pendingPunctuation = null;
        var items = new List<SequenceItem>();
        var cell = 0;
        foreach (var scope in scopes) { prefixes.Add(result); result = []; }
        while (true)
        {
            var token = Peek();
            if (stop()) break;
            if (allowInfix && cellStart < 0)
            {
                cellStart = this.index;
                if (!this.probeItems && this.infixPositions is not null && this.infixPositions.TryGetValue(cellStart, out var infix))
                {
                    if (infix.Color is int invalid) throw Error(LatexErrorKind.MisplacedToken, invalid);
                    var fraction = InfixFraction(infix.Position, stop, alignment, row);
                    ApplyColor(fraction, this.activeColor);
                    AppendSequence(result, fraction);
                    continue;
                }
            }
            if (allowInfix && this.probeItems && IsInfix(this.peekedCommand))
            {
                // Function bracket probes also need to consume the command's delimiters and thickness.
                if (this.infixPositions is not null)
                {
                    if (this.infixPositions.ContainsKey(cellStart)) throw Error(LatexErrorKind.MisplacedToken);
                    this.infixPositions.Add(cellStart, (this.index, colorPosition));
                }
                ReadInfix();
                continue;
            }
            if (token == @"\color")
            {
                // A layout operand can consume this declaration in the real parse.
                colorPosition ??= this.index;
                ColorDeclaration();
                continue;
            }
            // The first non-color item starts at the top level, before any nested sequence can start.
            this.firstNonColorPosition ??= this.index;
            if (StyleCommand(token) is MathStyle target)
            {
                var position = this.index;
                Take();
                recorder?.Token(position, this.index);
                if (target == this.style) continue;
                scopes.Add(StartStyle(target, token, position));
                prefixes.Add(result);
                result = [];
                continue;
            }
            if (token.Length == 0) throw Error(LatexErrorKind.UnbalancedGroup);
            if (token == "&" && alignment)
            {
                if (row?.CellLimit is int limit && cell + 1 >= limit) throw Error(LatexErrorKind.MisplacedToken);
                pendingPunctuation = null;
                CorrectRelations(items, cell % 2 == 1);
                items.Clear();
                cell++;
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
                recorder?.Token(this.index, this.index + token.Length);
                Take();
                this.activeColor = entryColor;
                if (cell % 2 == 0)
                {
                    if (pairGaps) result.Add(Run("\u2003"));
                    else if (row?.CellLimit is not null) (row.PairStarts ??= []).Add(result.Count);
                }
                result.Add(Run("&"));
                cellStart = -1;
                colorPosition = null;
                continue;
            }
            if (token is TagCommand or @"\notag" or @"\nonumber")
            {
                recorder?.Begin(StructureRecorder.Kind.Item, this.index);
                ReadNumberCommand(token, row);
                recorder?.End(this.index);
                continue;
            }
            if (!IsNonAtom(token))
            {
                if (pendingPunctuation is { } pending) pending.Content.Insert(pending.Index, pending.Space);
                pendingPunctuation = null;
            }
            var punctuation = token is "," or ";" && Level(this.style) == 0;
            var color = this.activeColor;
            var itemStyle = this.style;
            var nodes = Atom();
            if (AlwaysBoxed(token)) nodes = [E("box", E("e", nodes))];
            var itemIndex = result.Count;
            AppendSequence(result, nodes);
            if (!IsNonAtom(token)) items.Add(new SequenceItem(token, result, nodes, itemIndex, itemStyle, color));
            if (punctuation)
            {
                var space = Run("\u2009"); // THIN SPACE
                ApplyColor([space], color);
                // Keep the original list and formatting across intervening style/color switches.
                pendingPunctuation = (result, result.Count, space);
            }
        }
        CorrectRelations(items, alignment && cell % 2 == 1);
        for (var i = scopes.Count - 1; i >= 0; i--)
        {
            if (continued is null && result.Count > 0) FinishStyle(scopes[i]);
            AppendSequence(prefixes[i], StyleBox(result, scopes[i]));
            result = prefixes[i];
        }
        return result;
    }

    // amsmath makes \And a relation even though Word treats the ampersand as an ordinary symbol.
    private static MathClass ParserClass(string token) => token == @"\And" ? MathClass.Rel : ClassOf(token);

    private static bool ExplicitArrowSpaces(string token) => token is @"\iff" or @"\implies" or @"\impliedby";

    // Symbols Word spaces unlike their TeX class; in a box Word spaces them as ordinary symbols.
    private static bool AlwaysBoxed(string token) => token is "!" or ":" or @"\triangle" or @"\And";

    // Keep output-list references until the style scopes are folded into size boxes.
    // This permits a later corrected relation to box earlier relations and adjacent signs.
    private sealed class SequenceItem(string token, List<XElement> content, List<XElement> nodes, int index, MathStyle style, string? color)
    {
        internal readonly string Token = token;
        internal readonly MathClass Class = ParserClass(token);
        internal readonly List<XElement> Content = content;
        internal List<XElement> Nodes = nodes;
        internal readonly int Index = index;
        internal readonly MathStyle Style = style;
        internal readonly string? Color = color;
        internal bool Boxed = AlwaysBoxed(token);
        internal bool Arrow => this.Token is @"\xrightarrow" or @"\xleftarrow";

        internal void Box()
        {
            if (this.Boxed || this.Nodes.Count == 0) return;
            if (ExplicitArrowSpaces(this.Token))
            {
                var arrow = this.Nodes[1];
                var arrowIndex = this.Content.IndexOf(arrow);
                this.Content.RemoveAt(arrowIndex);
                var arrowBox = E("box", E("e", arrow));
                this.Content.Insert(arrowIndex, arrowBox);
                this.Nodes[1] = arrowBox;
                this.Boxed = true;
                return;
            }
            var index = this.Content.IndexOf(this.Nodes[0]);
            foreach (var node in this.Nodes) this.Content.Remove(node);
            var box = E("box", E("e", this.Nodes));
            this.Content.Insert(index, box);
            this.Nodes = [box];
            this.Boxed = true;
        }
    }

    private static void CorrectRelations(List<SequenceItem> items, bool implicitOther)
    {
        for (var start = 0; start < items.Count; start++)
        {
            if (items[start].Class != MathClass.Rel) continue;
            var end = start;
            while (end + 1 < items.Count && items[end + 1].Class == MathClass.Rel) end++;
            var corrected = false;
            for (var i = start; i <= end; i++) corrected |= items[i].Token is ":" or @"\And" || items[i].Arrow;
            if (corrected)
            {
                var first = items[start];
                var last = items[end];
                var before = start == 0 ? null : items[start - 1];
                var after = end + 1 == items.Count ? null : items[end + 1];
                for (var i = start; i <= end; i++)
                    if (!items[i].Arrow) items[i].Box();
                if (before?.Class == MathClass.Bin) before.Box();
                if (after?.Class == MathClass.Bin) after.Box();
                if (Level(first.Style) == 0 && (before?.Class is MathClass.Other or MathClass.Bin or MathClass.Close
                    || before is null && implicitOther))
                {
                    var content = before?.Content ?? first.Content;
                    var index = content == first.Content ? content.IndexOf(first.Nodes[0]) : content.Count;
                    var space = Run("\u2004");
                    ApplyColor([space], first.Color);
                    content.Insert(index, space);
                }
                if (Level(last.Style) == 0 && after?.Class is MathClass.Other or MathClass.Bin or MathClass.Open)
                {
                    var content = after.Content;
                    var index = content == last.Content ? content.IndexOf(last.Nodes.Last()) + 1
                        : after.Nodes.Count == 0 ? after.Index : content.IndexOf(after.Nodes[0]);
                    var space = Run("\u2004");
                    ApplyColor([space], last.Color);
                    content.Insert(index, space);
                }
            }
            start = end;
        }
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
        @"\negmedspace" or @"\negthickspace" or @"\nobreakspace" or @"\enspace" or @"\mspace" or @"\ " or "~" or @"\label" or
        @"\DOTSB" or @"\DOTSI" or @"\DOTSX";

    private static bool IsNumberRun(XElement? node) => node?.Name == M + "r" && node.Element(M + "rPr") is null
        && node.Element(M + "t") is XElement text && text.Value.Length > 0 && text.Value.All(c => c is >= '0' and <= '9' or '.');

    private List<XElement> Argument(string command)
    {
        var token = Peek();
        if (token is "" or "}" or @"\end" or @"\right" or "&" or @"\\" or "^" or "_")
            throw Error(LatexErrorKind.MissingArgument, detail: command);
        recorder?.Begin(StructureRecorder.Kind.Argument, this.index);
        var content = Primary(bareArgument: token != "{");
        recorder?.End(this.index);
        return AlwaysBoxed(token) ? [E("box", E("e", content))] : content;
    }

    private List<XElement> Atom()
    {
        var color = this.activeColor;
        var spaced = ExplicitArrowSpaces(Peek());
        var content = Primary();
        content = spaced ? [content[0], .. Scripts([content[1]]), content[2]] : Scripts(content);
        ApplyColor(content, color);
        return content;
    }

    private List<XElement> Primary(bool bareArgument = false)
    {
        var position = this.index;
        if (this.nesting == MaxNesting) throw Error(LatexErrorKind.NestingLimit, position);
        if (this.nesting > this.peakNesting) this.peakNesting = this.nesting;
        try
        {
            RuntimeHelpers.EnsureSufficientExecutionStack();
        }
        catch (InsufficientExecutionStackException)
        {
            throw Error(LatexErrorKind.NestingLimit, position);
        }

        this.nesting++;
        try
        {
            var color = this.activeColor;
            var primary = recorder?.Begin(StructureRecorder.Kind.Item, position);
            var content = PrimaryContent(bareArgument);
            recorder?.EndPrimary(primary!, this.index);
            ApplyColor(content, color);
            OmmlNesting.MarkSource(content, position);
            return content;
        }
        finally
        {
            this.nesting--;
        }
    }

    internal static bool HasTextArgument(string token) =>
        token is @"\text" or @"\textrm" or @"\mbox" or @"\textbf" or @"\textit" or @"\label";

    private bool TryGetSymbol(string command, out string character, bool bareArgument = false)
    {
        if (command == "dots" && !bareArgument && LatexDots.UseCentredDots(this.source, this.index, this.limit))
            command = "cdots";
        return LatexSymbols.Characters.TryGetValue(command, out character) || LatexSymbols.MathComp.TryGetValue(command, out character);
    }

    private List<XElement> PrimaryContent(bool bareArgument = false)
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
        if (TryGetSymbol(command, out var character, bareArgument))
        {
            var symbol = Symbol(command, character);
            if (command is "&" or "#") symbol.AddAnnotation(new SymbolEscape(position));
            return ExplicitArrowSpaces(token) ? [Run("\u2004"), symbol, Run("\u2004")] : [symbol];
        }
        if (LatexSymbols.Nary.TryGetValue(command, out character)) return [Nary(command, character)];
        if (LatexSymbols.Functions.Contains(command) || LatexSymbols.LimitFunctions.Contains(command)
            || command is "operatorname" or "operatornamewithlimits")
            return [Function(command)];
        if (LatexSymbols.Accents.TryGetValue(command, out character))
            return [E("acc", E("accPr", Val("chr", character)), E("e", Argument(token)))];
        return command switch
        {
            "And" => [Run("\u2004"), Run("&"), Run("\u2004")],
            "," or "thinspace" => [Run("\u2009")],
            ":" or "medspace" => [Run("\u205f")],
            ";" or "thickspace" => [Run("\u2004")],
            "!" or "negthinspace" or "negmedspace" or "negthickspace" => [],
            "DOTSB" or "DOTSI" or "DOTSX" => bareArgument ? throw Error(LatexErrorKind.MisplacedToken, position) : [],
            "enspace" => [Run("\u2002")], // EN SPACE
            "nobreakspace" => [Run("\u00a0")],
            "quad" => [Run("\u2003")],
            "qquad" => [Run("\u2003\u2003")],
            " " => [Run(" ")],
            "color" => throw Error(LatexErrorKind.MisplacedToken, position, token),
            "textcolor" => TextColor(token, position),
            _ when HasTextArgument(token) => command == "label" ? ReadLabel(token, position) : Text(token),
            "frac" or "dfrac" or "tfrac" or "binom" or "dbinom" or "tbinom" or "cfrac" => Fraction(command, token, position),
            "genfrac" => GeneralizedFraction(token, position),
            "substack" => Substack(token, position),
            "mspace" => MuSpace(token, position),
            "hdotsfor" when approximations is not null => throw Error(LatexErrorKind.MisplacedToken, position),
            "root" => RootOf(token, position),
            _ when IsInfix(command) => throw Error(LatexErrorKind.MisplacedToken, position),
            "ensuremath" => Argument(token),
            "bmod" or "pmod" or "mod" or "pod" => Modulo(command, token),
            "sfrac" or "nicefrac" => SkewedFraction(command, token, position),
            "smash" or "mathrlap" => ShownPhantom(command, token, position),
            "prescript" => Prescript(token),
            "sideset" => Sideset(token, position),
            "phantom" or "hphantom" or "vphantom" => Phantom(command, Argument(token)),
            "mathstrut" => Phantom("vphantom", [Run("(")]),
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

    private List<XElement> Group()
    {
        recorder?.Begin(StructureRecorder.Kind.Body, this.index);
        var content = Sequence(() => Peek() == "}", allowInfix: true);
        recorder?.End(this.index);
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

    // Unlike annotations, a temporary attribute survives copies of an arrow's lower label.
    private static readonly XName LiteralRowSeparator = "literalRowSeparator";

    private static void BoxLiteralRowSeparators(List<XElement> result)
    {
        // Directly in a row, Word can treat & as an alignment point and # as the number separator.
        foreach (var mark in result.DescendantsAndSelf(M + "r").Attributes(LiteralRowSeparator).ToList())
        {
            var run = mark.Parent!;
            mark.Remove();
            if (run.Parent?.Name == M + "e" && run.Parent.Parent?.Name == M + "eqArr")
                run.ReplaceWith(E("box", E("e", new XElement(run))));
        }
    }

    private static XElement Symbol(string command, string character)
    {
        var run = Run(character);
        if (command is "&" or "#") run.Add(new XAttribute(LiteralRowSeparator, true));
        if (LatexSymbols.UppercaseGreek.Contains(command) || command is "tcohm" or "tcmu") Properties(run).Add(Val("sty", "p"));
        return run;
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
                recorder?.Raw(position, this.index);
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

    private List<XElement>? OptionalArgument(bool rootDegree)
    {
        if (Peek() != "[") return null;
        recorder?.Begin(StructureRecorder.Kind.Optional, this.index);
        Take();
        var saved = this.inRootDegree;
        this.inRootDegree |= rootDegree;
        var content = Sequence(() => Peek() == "]", allowInfix: true);
        this.inRootDegree = saved;
        Take();
        recorder?.End(this.index);
        return content;
    }

    private string RawGroup(string command)
    {
        if (Peek() != "{") throw Error(LatexErrorKind.MissingArgument, detail: command);
        Take();
        var start = this.index;
        this.index = LatexLexer.RawGroupEnd(this.source, start, this.limit);
        if (this.index == this.limit) throw Error(LatexErrorKind.UnbalancedGroup);
        this.index++;
        recorder?.Raw(start - 1, this.index);
        return this.source.Substring(start, this.index - start - 1);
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
