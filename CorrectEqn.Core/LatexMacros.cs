using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

namespace CorrectEqn.Core;

/// <summary>An immutable set of user-defined LaTeX macros.</summary>
public sealed class LatexMacros
{
    private readonly Dictionary<string, Definition> definitions;
    private sealed class Definition(int arguments, List<Token> body, Approximation? approximation = null, List<Token>? defaultArgument = null)
    {
        internal Approximation? Approximation { get; } = approximation;
        internal int Arguments { get; } = arguments;
        internal List<Token> Body { get; } = body;
        internal List<Token>? DefaultArgument { get; } = defaultArgument;
    }

    private sealed class Token(string text, int position, bool expanded = false)
    {
        internal string Text { get; } = text;
        internal int Position { get; } = position;
        internal bool Expanded { get; } = expanded;
        internal bool Trivia => char.IsWhiteSpace(this.Text[0]) || this.Text[0] == '%';
        internal bool ControlWord => this.Text.Length > 1 && this.Text[0] == '\\' && IsLetter(this.Text[1]);
    }

    private LatexMacros(Dictionary<string, Definition> definitions) => this.definitions = definitions;

    public static LatexMacros Empty { get; } = new(new Dictionary<string, Definition>(StringComparer.Ordinal));

    public static LatexMacros Parse(string definitions)
    {
        if (definitions is null) throw new ArgumentNullException(nameof(definitions));
        var remaining = new LinkedList<Token>(Tokenize(definitions));
        var result = new Dictionary<string, Definition>(StringComparer.Ordinal);
        LatexConversionException Invalid(int position) => new(LatexErrorKind.InvalidMacroDefinition, position);
        Token Required()
        {
            Skip(remaining);
            if (remaining.First is null) throw Invalid(definitions.Length);
            return Take(remaining);
        }
        while (true)
        {
            Skip(remaining);
            if (remaining.First is null) break;
            var declaration = Take(remaining);
            var op = declaration.Text == @"\DeclareMathOperator";
            if (!op && declaration.Text is not (@"\newcommand" or @"\renewcommand")) throw Invalid(declaration.Position);
            var name = Required();
            if (name.Text == "*" && !op) name = Required();
            var braced = name.Text == "{";
            if (op && !braced) throw Invalid(name.Position);
            if (braced) name = Required();
            if (!name.ControlWord) throw Invalid(name.Position);
            if (braced)
            {
                var close = Required();
                if (close.Text != "}") throw Invalid(close.Position);
            }
            if (declaration.Text != @"\renewcommand" && (result.ContainsKey(name.Text) || IsBuiltIn(name.Text)))
                throw Invalid(declaration.Position);
            var next = Required();
            var count = 0;
            List<Token>? defaultArgument = null;
            if (next.Text == "[" && !op)
            {
                var number = Required();
                if (number.Text.Length != 1 || number.Text[0] is < '1' or > '9') throw Invalid(number.Position);
                count = number.Text[0] - '0';
                var close = Required();
                if (close.Text != "]") throw Invalid(close.Position);
                next = Required();
                if (next.Text == "[")
                {
                    defaultArgument = ReadOptionalArgument(remaining, definitions.Length, Invalid, true);
                    next = Required();
                }
            }
            if (next.Text != "{") throw Invalid(next.Position);
            var body = new List<Token>();
            var depth = 1;
            while (depth > 0)
            {
                if (remaining.First is null) throw Invalid(definitions.Length);
                var token = Take(remaining);
                if (token.Text == "{") depth++;
                if (token.Text == "}") depth--;
                if (depth == 0) break;
                if (token.Text == "#")
                {
                    if (remaining.First is null) throw Invalid(token.Position);
                    var number = Take(remaining);
                    if (number.Text.Length != 1 || number.Text[0] < '1' || number.Text[0] > '0' + count)
                        throw Invalid(token.Position);
                    token = new Token("#" + number.Text, token.Position);
                }
                body.Add(token);
            }
            if (op)
            {
                body.InsertRange(0, Tokenize(@"\operatorname{"));
                body.Add(new Token("}", declaration.Position));
            }
            result[name.Text] = new Definition(count, body, defaultArgument: defaultArgument);
        }
        return result.Count == 0 ? Empty : new LatexMacros(result);
    }

    // Ask the parser itself, so newly supported commands automatically become known names.
    private static bool IsBuiltIn(string command)
    {
        try
        {
            new LatexParser(new LatexInput(command, MathMode.Display)).Parse();
            return true;
        }
        catch (LatexConversionException exception)
        {
            return exception.Kind != LatexErrorKind.UnsupportedCommand;
        }
    }

    internal LatexMacros WithApproximations()
    {
        var merged = new Dictionary<string, Definition>(this.definitions, StringComparer.Ordinal);
        foreach (var entry in LatexApproximations.Entries)
        {
            if (merged.ContainsKey(entry.Display.Command)) continue;
            var definition = Parse(@"\newcommand{" + entry.Display.Command + "}" + entry.Definition)
                .definitions[entry.Display.Command];
            merged.Add(entry.Display.Command, new Definition(definition.Arguments, definition.Body, entry.Display));
        }
        return new LatexMacros(merged);
    }

    private static bool HasUnsupportedForm(LinkedList<Token> pending, Definition definition)
    {
        if (definition.Approximation is null || definition.Arguments == 0) return false;
        var next = pending.First;
        while (next is not null && next.Value.Trivia) next = next.Next;
        return next?.Value.Text is "[" or "*";
    }

    internal (string Text, int[] Positions) Expand(string source, List<Approximation>? approximations = null)
    {
        if (this.definitions.Count == 0) return (source, Enumerable.Range(0, source.Length + 1).ToArray());
        var pending = new LinkedList<Token>(Tokenize(source));
        var output = new StringBuilder();
        var positions = new List<int>();
        Token? previous = null;
        var expansions = 0;
        while (pending.First is not null)
        {
            var token = Take(pending);
            if (token.ControlWord && this.definitions.TryGetValue(token.Text, out var definition)
                && !HasUnsupportedForm(pending, definition))
            {
                if (++expansions > 1000) throw new LatexConversionException(LatexErrorKind.MacroExpansionLimit, token.Position);
                if (definition.Approximation is not null && approximations is not null
                    && !approximations.Contains(definition.Approximation))
                    approximations.Add(definition.Approximation);
                Skip(pending);
                var arguments = new List<List<Token>>();
                if (definition.DefaultArgument is not null)
                {
                    if (pending.First?.Value.Text == "[")
                    {
                        var opening = Take(pending);
                        arguments.Add(ReadOptionalArgument(pending, source.Length,
                            _ => new LatexConversionException(LatexErrorKind.UnclosedOptionalArgument, opening.Position, token.Text)));
                    }
                    else arguments.Add(definition.DefaultArgument);
                }
                for (var i = arguments.Count; i < definition.Arguments; i++) arguments.Add(ReadArgument(pending, token));
                var replacement = new List<Token>();
                foreach (var part in definition.Body)
                {
                    if (part.Text.Length == 2 && part.Text[0] == '#') replacement.AddRange(arguments[part.Text[1] - '1']);
                    else replacement.Add(part);
                }
                for (var i = replacement.Count - 1; i >= 0; i--)
                    pending.AddFirst(new Token(replacement[i].Text, token.Position, true));
                continue;
            }
            if (previous is not null && previous.ControlWord && IsLetter(token.Text[0]))
            {
                output.Append(' ');
                positions.Add(previous.Position);
            }
            output.Append(token.Text);
            for (var i = 0; i < token.Text.Length; i++) positions.Add(token.Position + (token.Expanded ? 0 : i));
            previous = token;
        }
        positions.Add(previous is { Expanded: true } ? previous.Position : source.Length);
        return (output.ToString(), positions.ToArray());
    }

    private static List<Token> ReadOptionalArgument(LinkedList<Token> pending, int endPosition,
        Func<int, LatexConversionException> invalid, bool rejectParameters = false)
    {
        var result = new List<Token>();
        var depth = 0;
        var firstGroupEnd = -1;
        while (true)
        {
            if (pending.First is null) throw invalid(endPosition);
            var token = Take(pending);
            if (token.Text == "]" && depth == 0) break;
            if (rejectParameters && token.Text == "#") throw invalid(token.Position);
            if (token.Text == "{") depth++;
            if (token.Text == "}")
            {
                if (depth == 0) throw invalid(token.Position);
                depth--;
                if (depth == 0 && firstGroupEnd < 0) firstGroupEnd = result.Count;
            }
            result.Add(token);
        }
        // TeX removes braces only when the entire delimited argument is one group.
        if (result.Count >= 2 && result[0].Text == "{" && firstGroupEnd == result.Count - 1)
            return result.GetRange(1, result.Count - 2);
        return result;
    }

    private static List<Token> ReadArgument(LinkedList<Token> pending, Token call)
    {
        Skip(pending);
        LatexConversionException Missing() => new(LatexErrorKind.MissingArgument, call.Position, call.Text);
        if (pending.First is null || pending.First.Value.Text == "}") throw Missing();
        var first = Take(pending);
        if (first.Text != "{") return [first];
        var result = new List<Token>();
        var depth = 1;
        while (depth > 0)
        {
            if (pending.First is null) throw Missing();
            var token = Take(pending);
            if (token.Text == "{") depth++;
            if (token.Text == "}") depth--;
            if (depth > 0) result.Add(token);
        }
        return result;
    }

    private static Token Take(LinkedList<Token> tokens)
    {
        var token = tokens.First!.Value;
        tokens.RemoveFirst();
        return token;
    }

    private static void Skip(LinkedList<Token> tokens)
    {
        while (tokens.First is not null && tokens.First.Value.Trivia) tokens.RemoveFirst();
    }

    private static bool IsLetter(char value) => value is >= 'a' and <= 'z' or >= 'A' and <= 'Z';

    private static IEnumerable<Token> Tokenize(string source)
    {
        for (var index = 0; index < source.Length;)
        {
            var start = index++;
            var c = source[start];
            if (c == '\\' && index < source.Length)
            {
                if (IsLetter(source[index]))
                    while (index < source.Length && IsLetter(source[index])) index++;
                else index++;
            }
            else if (c == '%')
            {
                while (index < source.Length && source[index] != '\n') index++;
            }
            else if (char.IsHighSurrogate(c) && index < source.Length && char.IsLowSurrogate(source[index])) index++;
            yield return new Token(source.Substring(start, index - start), start);
        }
    }
}
