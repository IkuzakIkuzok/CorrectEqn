using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private List<XElement> Text(string token)
    {
        var raw = RawGroup(token);
        var after = this.index;
        var start = after - raw.Length - 1;
        var content = new StringBuilder();
        var escapedRowSeparator = false;
        for (var i = 0; i < raw.Length;)
        {
            if (raw[i] != '\\')
            {
                content.Append(raw[i++]);
                continue;
            }

            var end = LatexLexer.ControlSequenceEnd(raw, i, raw.Length);
            var command = raw.Substring(i, end - i);
            if (command is @"\&" or @"\%" or @"\$" or @"\#" or @"\_" or @"\{" or @"\}")
            {
                content.Append(command[1]);
                if (command is @"\&" or @"\#") escapedRowSeparator = true;
            }
            else if (command == @"\textbackslash")
            {
                content.Append('\\');
                while (end < raw.Length && raw[end] == ' ') end++;
                if (end + 1 < raw.Length && raw[end] == '{' && raw[end + 1] == '}') end += 2;
            }
            else if (command == @"\label")
            {
                this.index = start + end;
                ReadLabel(@"\label", start + i);
                end = this.index - start;
            }
            else content.Append(command);
            i = end;
        }
        this.index = after;
        var text = Run(content.ToString());
        if (escapedRowSeparator && content.Length == 1) text.Add(new XAttribute(LiteralRowSeparator, true));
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

    private static List<XElement> Phantom(string command, List<XElement> content)
    {
        var properties = E("phantPr", Val("show", "0"));
        if (command == "hphantom") properties.Add(Val("zeroAsc", "1"), Val("zeroDesc", "1"));
        if (command == "vphantom") properties.Add(Val("zeroWid", "1"));
        return [E("phant", properties, E("e", content))];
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
        var degree = InStyle(MathStyle.SS, () => OptionalArgument(rootDegree: true));
        return [E("rad", E("radPr", Val("degHide", degree is null ? "1" : "0")), E("deg", degree), E("e", Argument(token)))];
    }

    private static readonly Regex RootPositionArgument = new(@"\G(?:[0-9]|\{\s*[+-]?[0-9]+\s*\})");

    private void DropRootPosition(string token)
    {
        var position = this.index;
        if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
        this.index += token.Length;
        Skip();
        var argument = RootPositionArgument.Match(this.source, this.index, this.limit - this.index);
        if (!argument.Success) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
        this.index += argument.Length;
        recorder?.Token(position, this.index);
        this.parserApproximations.Add((position, token));
    }

    private List<XElement> ExtensibleArrow(string command, string token)
    {
        var lower = InStyle(this.ScriptStyle, () => OptionalArgument(rootDegree: false)) ?? [];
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
}
