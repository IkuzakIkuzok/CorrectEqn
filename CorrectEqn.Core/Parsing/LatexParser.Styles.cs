using System;
using System.Collections.Generic;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private enum MathStyle { D, T, S, SS }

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
        var scope = new StyleScope(this.style, target, token, position, this.fractions, this.largeOperators[(int)target], this.fixedStyles, this.reducedContext,
            this.FullSizeContext);
        this.style = target;
        this.reducedContext |= Level(target) > 0;
        return scope;
    }

    private void FinishStyle(StyleScope scope, bool smallMatrix = false, string? replacement = null, string? environment = null)
    {
        if (scope.From == scope.To) return;
        var size = Level(scope.From) - Level(scope.To);
        var fullSizeDisplay = scope.FullSizeContext && Level(scope.To) == 0;
        var fractionScope = scope.Command is @"\dfrac" or @"\dbinom" or @"\cfrac" or @"\tfrac" or @"\tbinom" or @"\genfrac";
        if (!(smallMatrix && scope.From == MathStyle.SS) && (this.fractions == scope.Fractions || fullSizeDisplay)
            && ((scope.From == MathStyle.D) == (scope.To == MathStyle.D) || this.largeOperators[(int)scope.To] == scope.Operators
                || fullSizeDisplay && fractionScope)
            && (size == 0 || this.fixedStyles == scope.FixedStyles) && size != 2) return;
        var kind = smallMatrix && scope.From == MathStyle.SS || size == 0 ? ApproximationKind.StyleNotApplied
            : size == 2 ? ApproximationKind.StyleSizePartly : ApproximationKind.StyleSizeOnly;
        if (replacement is not null && size == 0) kind = ApproximationKind.Replacement;
        if (scope.Command == @"\sideset" && kind is ApproximationKind.StyleNotApplied or ApproximationKind.StyleSizeOnly)
            kind = ApproximationKind.OperatorSizeNotApplied;
        this.styleApproximations.Add((scope.Position,
            new Approximation(scope.Command, scope.Command, kind == ApproximationKind.Replacement ? replacement! : "", kind),
            environment is not null ? LatexErrorKind.UnsupportedEnvironment : LatexErrorKind.UnsupportedCommand,
            environment ?? scope.Command));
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
}
