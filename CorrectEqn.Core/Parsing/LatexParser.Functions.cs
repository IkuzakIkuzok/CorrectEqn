using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Text;
using System.Xml.Linq;
using static CorrectEqn.Core.Latex.LatexSymbols;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private XElement Function(string command)
    {
        var starred = command == "operatorname" && Peek() == "*";
        if (starred) Take();
        var limitFunction = starred || command == "operatornamewithlimits" || LatexSymbols.LimitFunctions.Contains(command);
        var name = Run(command is "operatorname" or "operatornamewithlimits"
            ? OperatorName(starred ? @"\operatorname*" : @"\" + command)
            : LimitFunctionName(command));
        Properties(name).Add(Val("sty", "p"));
        recorder?.End(this.index);
        var (sub, sup, location) = ReadScripts(limits: limitFunction);
        List<XElement> names = [name];
        if (limitFunction && (location ?? (this.style == MathStyle.D ? "undOvr" : "subSup")) == "undOvr")
        {
            if (sub is not null) names = [E("limLow", E("e", names), E("lim", sub))];
            if (sup is not null) names = [E("limUpp", E("e", names), E("lim", sup))];
        }
        else names = ApplyScripts(names, sub, sup);
        if (this.probeItems) return E("func", E("fName", names), E("e"));
        while (Peek() == @"\color" || StyleCommand(Peek()) == this.style)
        {
            if (Peek() == @"\color") ColorDeclaration();
            else
            {
                recorder?.Token(this.index, this.index + this.peekedToken.Length);
                Take();
            }
        }
        return E("func", E("fName", names), E("e", FunctionArgument()));
    }

    private string OperatorName(string command)
    {
        if (Peek() != "{") throw Error(LatexErrorKind.MissingArgument, detail: command);
        var start = this.index;
        Take();
        var level = this.nesting;
        var text = new StringBuilder();
        while (true)
        {
            // Read the token itself, even inside a root degree where Peek can consume positioning commands.
            Skip();
            ReadToken();
            var token = this.peekedToken;
            var position = this.index;
            if (IsNonAtom(token) && token != @"\label")
            {
                // Use the ordinary spacing commands, including those that produce no run.
                foreach (var space in PrimaryContent()) text.Append(space.Value);
                continue;
            }
            this.index += token.Length;
            switch (token)
            {
                case "":
                    throw Error(LatexErrorKind.UnbalancedGroup);
                case "{":
                    if (this.nesting == MaxNesting) throw Error(LatexErrorKind.NestingLimit, position);
                    this.nesting++;
                    this.peakNesting = Math.Max(this.peakNesting, this.nesting);
                    continue;
                case "}":
                    if (this.nesting == level)
                    {
                        recorder?.Raw(start, this.index);
                        return text.ToString();
                    }
                    this.nesting--;
                    continue;
                case "^" or "_" or "&" or "#" or "$" or @"\\":
                    throw Error(LatexErrorKind.MisplacedToken, position);
            }

            if (this.peekedCommand is not string name) text.Append(token);
            else if (TryGetSymbol(name, out var symbol))
                text.Append(symbol);
            else if (LatexSuggestions.IsKnown(name, LatexErrorKind.UnsupportedCommand, LatexMacros.Empty, strict: true))
                throw Error(LatexErrorKind.MisplacedToken, position);
            else throw Error(LatexErrorKind.UnsupportedCommand, position, token);
        }
    }

    private static readonly HashSet<string> FunctionEndingCommands = new(
        ("bmod pmod mod pod operatorname operatornamewithlimits sideset overbrace underbrace overset underset stackrel " +
        "frac dfrac tfrac cfrac sfrac nicefrac binom dbinom tbinom left " +
        ", : ; quad qquad thinspace medspace thickspace nobreakspace enspace mspace text textrm mbox textbf textit").Split(' '),
        StringComparer.Ordinal);

    private bool FunctionEndingItem() => OperandEnd() || ParserClass(Peek()) is MathClass.Bin or MathClass.Rel or MathClass.Punct
        || Peek() is "~" or @"\ "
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
            var token = Peek();
            if (token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle") return true;
            if (token is @"\color" or @"\label" or @"\!" or @"\negthinspace" or @"\negmedspace" or @"\negthickspace"
                || token == @"\mspace" && !MuSpaceHasWidth(this.index + token.Length)
                || StyleCommand(token) == this.style) return false;
            var kind = CurrentFunctionBracket();
            if (!first && (FunctionEndingItem() || kind is FunctionBracket.Close or FunctionBracket.SingleBar or FunctionBracket.DoubleBar)) return true;
            if (first && FunctionEndingItem()) single = true;
            else if (kind is FunctionBracket.Open or FunctionBracket.SingleBar or FunctionBracket.DoubleBar)
            {
                through = FunctionBracketEnd(this.index, kind);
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

    private FunctionBracket CurrentFunctionBracket()
    {
        var saved = this.index;
        try
        {
            var token = Take();
            if (token.StartsWith("\\", StringComparison.Ordinal) && LatexSymbols.SizedDelimiterCommands.Contains(token.Substring(1)))
            {
                var delimiter = Take();
                if (token.EndsWith("m", StringComparison.Ordinal)) return FunctionBracket.None;
                token = delimiter;
            }
            return FunctionBracketKind(token);
        }
        finally
        {
            this.index = saved;
        }
    }

    // The end of the bracket opened at an index, as a probe found it: the closing bracket's index or -1. A probe
    // from that index gives the same result if it starts in the same style, context and limit, and does not reach
    // the nesting limit: Depth is how far its items went below its own level.
    private readonly Dictionary<int, (int End, MathStyle Style, bool ReducedContext, int Limit, int Depth)> bracketEnds = [];

    // The deepest nesting at which a probe entered an item.
    private int peakNesting;

    private int FunctionBracketEnd(int start, FunctionBracket opening)
    {
        if (opening == FunctionBracket.Open && this.bracketEnds.TryGetValue(start, out var known) && known.Style == this.style
            && known.ReducedContext == this.reducedContext && known.Limit == this.limit && this.nesting - 1 + known.Depth < MaxNesting)
            return known.End;
        // Read TeX items with the same handlers, without consuming layout operands or
        // sharing numbering, state, or approximations with the real parse.
        var probe = new LatexParser(new LatexInput(this.source, this.mode), approximations is null ? null : [])
        {
            index = start,
            limit = this.limit,
            // After an unmatched opener, the real parse reads the following items as siblings of the function.
            nesting = this.nesting - 1,
            style = this.style,
            reducedContext = this.reducedContext,
            inRootDegree = this.inRootDegree,
            probeItems = true,
        };
        // The open brackets the probe is inside, each with the peak nesting before it.
        var open = new Stack<(int Start, MathStyle Style, bool ReducedContext, int SavedPeak)>();
        var level = probe.nesting;
        void Open(int position)
        {
            open.Push((position, probe.style, probe.reducedContext, probe.peakNesting));
            probe.peakNesting = level;
        }
        void Close(int end)
        {
            var (bracketStart, bracketStyle, bracketContext, savedPeak) = open.Pop();
            this.bracketEnds[bracketStart] = (end, bracketStyle, bracketContext, this.limit, probe.peakNesting - level);
            probe.peakNesting = Math.Max(savedPeak, probe.peakNesting);
        }
        int Unmatched()
        {
            while (open.Count > 0) Close(-1);
            return -1;
        }
        try
        {
            probe.peakNesting = level;
            if (opening == FunctionBracket.Open) Open(start);
            probe.Atom();
            while (true)
            {
                var token = probe.Peek();
                var position = probe.index;
                if (token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle"
                    or @"\tag" or @"\notag" or @"\nonumber") return Unmatched();
                if (StyleCommand(token) is MathStyle target)
                {
                    probe.Take();
                    if (target != probe.style) probe.StartStyle(target, token, position);
                    continue;
                }
                if (token == @"\color")
                {
                    probe.ColorDeclaration();
                    continue;
                }
                var kind = probe.CurrentFunctionBracket();
                if (kind == FunctionBracket.Open) Open(position);
                else if (kind == FunctionBracket.Close)
                {
                    if (open.Count == 0) return -1;
                    Close(position);
                    if (open.Count == 0 && opening == FunctionBracket.Open) return position;
                }
                else if (open.Count == 0 && kind == opening) return position;
                probe.Atom();
            }
        }
        catch (LatexConversionException exception) when (exception.Kind != LatexErrorKind.NestingLimit)
        {
            return Unmatched();
        }
    }
}
