using CorrectEqn.Core.Latex;
using System.Collections.Generic;
using System.Xml.Linq;
using static CorrectEqn.Core.Latex.LatexSymbols;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private List<XElement> Prescript(string token)
    {
        var superscript = StyleArgument(token, this.ScriptStyle);
        var subscript = StyleArgument(token, this.ScriptStyle);
        return [E("sPre", E("sub", subscript), E("sup", superscript), E("e", Argument(token)))];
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
                recorder?.Token(position, this.index);
                location = token == @"\limits" ? "undOvr" : "subSup";
                continue;
            }
            if (token is not ("_" or "^")) break;
            recorder?.Begin(StructureRecorder.Kind.Item, position);
            Take();
            if ((token == "_" ? sub : sup) is not null) throw Error(LatexErrorKind.DoubleScript, position);
            var value = StyleArgument(token, this.ScriptStyle);
            recorder?.End(this.index);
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
            or "+" or "-" or "\u2212" or "]"
            || ParserClass(token) == MathClass.Rel;
    }

    private (List<XElement>? Sub, List<XElement>? Sup) CornerScripts(string command)
    {
        if (Peek() != "{") throw Error(LatexErrorKind.MissingArgument, detail: command);
        Take();
        recorder?.Begin(StructureRecorder.Kind.Body, this.index);
        List<XElement>? sub = null, sup = null;
        var explicitSup = false;
        while (Peek() != "}")
        {
            var token = Peek();
            var position = this.index;
            if (token is not ("_" or "^" or "'")) throw Error(LatexErrorKind.MisplacedToken, position);
            recorder?.Begin(StructureRecorder.Kind.Item, position);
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
            recorder?.End(this.index);
        }
        recorder?.End(this.index);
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
        this.largeOperators[(int)this.style]++;
        var block = E("nary", E("naryPr", Val("chr", character), Val("limLoc", "subSup"),
            Val("subHide", rightSub is null ? "1" : "0"), Val("supHide", rightSup is null ? "1" : "0")),
            E("sub", rightSub), E("sup", rightSup),
            E("e", ZeroSizePhantom()));
        if (leftSub is not null || leftSup is not null)
            block = E("sPre", E("sub", leftSub), E("sup", leftSup), E("e", block));
        FinishStyle(scope);
        var content = StyleBox([block], scope);
        this.style = scope.From;
        this.reducedContext = scope.ReducedContext;
        recorder?.End(this.index);
        var (sub, sup, location) = ReadScripts(true);
        if ((location ?? (this.style == MathStyle.D ? "undOvr" : "subSup")) == "subSup")
            return ApplyScripts(content, sub, sup);
        if (sub is not null) content = [E("limLow", E("e", content), E("lim", sub))];
        if (sup is not null) content = [E("limUpp", E("e", content), E("lim", sup))];
        return content;
    }

    private XElement Nary(string command, string character)
    {
        this.largeOperators[(int)this.style]++;
        recorder?.End(this.index);
        var (sub, sup, location) = ReadScripts(true);
        location ??= command.Contains("int") ? "subSup" : "undOvr";
        return E("nary", E("naryPr", Val("chr", character), Val("limLoc", location),
            Val("subHide", sub is null ? "1" : "0"), Val("supHide", sup is null ? "1" : "0")),
            E("sub", sub), E("sup", sup), E("e", this.probeItems ? [] : NaryOperand()));
    }

    private List<XElement> NaryOperand()
    {
        var through = -1;
        return SequenceContent(() =>
        {
            if (this.index <= through) return false;
            if (OperandEnd()) return true;
            var kind = CurrentFunctionBracket();
            if (kind is FunctionBracket.Open or FunctionBracket.SingleBar or FunctionBracket.DoubleBar)
                through = FunctionBracketEnd(this.index, kind);
            return false;
        });
    }
}
