using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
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
        recorder?.Raw(position, this.index);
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
        recorder?.End(this.index);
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
        recorder?.Begin(StructureRecorder.Kind.Body, this.index);
        content.AddRange(SequenceContent(() => this.index == this.limit, allowInfix: true));
        recorder?.End(this.index);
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
        recorder?.Begin(StructureRecorder.Kind.Body, this.index);
        while (true)
        {
            entries.Add(E("e", SequenceContent(() => Peek() == @"\middle" || (end is null ? Peek() == @"\right" : this.index == this.limit), continued: scopes,
                allowInfix: true)));
            if (end is not null && this.index == this.limit) break;
            if (Take() == @"\right")
            {
                recorder?.End(this.index - @"\right".Length);
                break;
            }
            recorder?.Begin(StructureRecorder.Kind.Item, this.index - @"\middle".Length);
            separator = ReadDelimiter();
            recorder?.End(this.index);
        }
        if (end is not null) recorder?.End(this.index);
        end ??= ReadDelimiter();
        foreach (var scope in scopes)
            if (scope.HasContent) FinishStyle(scope);
        this.style = savedStyle;
        this.reducedContext = savedReducedContext;
        this.activeColor = savedColor;
        return E("d", E("dPr", Val("begChr", begin), separator is null ? null : Val("sepChr", separator), Val("endChr", end)), entries);
    }
}
