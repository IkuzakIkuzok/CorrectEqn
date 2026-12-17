using System;
using System.Collections.Generic;
using System.Xml.Linq;
using static CorrectEqn.Core.LatexSymbols;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core;

internal sealed partial class LatexParser
{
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
        if (this.probeItems) return E("func", E("fName", names), E("e"));
        while (Peek() == @"\color" || StyleCommand(Peek()) == this.style)
        {
            if (Peek() == @"\color") ColorDeclaration();
            else Take();
        }
        return E("func", E("fName", names), E("e", FunctionArgument()));
    }

    private static readonly HashSet<string> FunctionEndingCommands = new(
        ("bmod pmod mod pod operatorname sideset overbrace underbrace overset underset stackrel " +
        "frac dfrac tfrac cfrac sfrac nicefrac binom dbinom tbinom left " +
        ", : ; quad qquad thinspace medspace thickspace nobreakspace enspace text textrm mbox textbf textit").Split(' '),
        StringComparer.Ordinal);

    private bool FunctionEndingItem() => OperandEnd() || ClassOf(Peek()) is MathClass.Bin or MathClass.Rel or MathClass.Punct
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

    private int FunctionBracketEnd(int start, FunctionBracket opening)
    {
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
            probeItems = true,
        };
        try
        {
            probe.Atom();
            var depth = opening == FunctionBracket.Open ? 1 : 0;
            while (true)
            {
                var token = probe.Peek();
                var position = probe.index;
                if (token is "" or "}" or "&" or @"\\" or @"\end" or @"\right" or @"\middle"
                    or @"\tag" or @"\notag" or @"\nonumber") return -1;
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
                if (kind == FunctionBracket.Open) depth++;
                else if (kind == FunctionBracket.Close)
                {
                    if (depth == 0) return -1;
                    if (--depth == 0 && opening == FunctionBracket.Open) return position;
                }
                else if (depth == 0 && kind == opening) return position;
                probe.Atom();
            }
        }
        catch (LatexConversionException exception) when (exception.Kind != LatexErrorKind.NestingLimit)
        {
            return -1;
        }
    }
}
