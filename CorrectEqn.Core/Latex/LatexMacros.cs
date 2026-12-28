using CorrectEqn.Core.Parsing;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

namespace CorrectEqn.Core.Latex;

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

    private sealed class Token(string text, int position, bool trivia = false, bool expanded = false)
    {
        internal string Text { get; } = text;
        internal int Position { get; } = position;
        internal bool Expanded { get; } = expanded;
        internal bool Trivia { get; } = trivia;
        internal bool ControlWord => this.Text.Length > 1 && this.Text[0] == '\\' && LatexLexer.IsLetter(this.Text[1]);
    }

    private LatexMacros(Dictionary<string, Definition> definitions) => this.definitions = definitions;

    public static LatexMacros Empty { get; } = new(new Dictionary<string, Definition>(StringComparer.Ordinal));

    internal IEnumerable<string> Names => this.definitions.Keys;

    /// <summary>Compares the definitions by name and token text, independent of declaration order and source positions.</summary>
    public bool DefinesSameAs(LatexMacros other)
    {
        if (other is null) throw new ArgumentNullException(nameof(other));
        if (this.definitions.Count != other.definitions.Count) return false;
        foreach (var entry in this.definitions)
        {
            if (!other.definitions.TryGetValue(entry.Key, out var right)) return false;
            var left = entry.Value;
            if (left.Arguments != right.Arguments || !SameTokens(left.Body, right.Body)
                || !SameTokens(left.DefaultArgument, right.DefaultArgument)
                || !SameApproximation(left.Approximation, right.Approximation)) return false;
        }
        return true;
    }

    private static bool SameTokens(List<Token>? left, List<Token>? right)
    {
        if (left is null || right is null) return left == right;
        return left.Select(token => token.Text).SequenceEqual(right.Select(token => token.Text), StringComparer.Ordinal);
    }

    private static bool SameApproximation(Approximation? left, Approximation? right)
    {
        if (left is null || right is null) return left == right;
        return left.Kind == right.Kind && left.Command == right.Command
            && left.Original == right.Original && left.Replacement == right.Replacement;
    }

    public static LatexMacros Parse(string definitions)
    {
        if (definitions is null) throw new ArgumentNullException(nameof(definitions));
        var reader = new DefinitionReader(definitions);
        var result = new Dictionary<string, Definition>(StringComparer.Ordinal);
        while (reader.HasDefinition())
        {
            var (name, definition) = reader.ReadDefinition(result);
            result[name] = definition;
        }
        return result.Count == 0 ? Empty : new LatexMacros(result);
    }

    private sealed class DefinitionReader(string source)
    {
        private readonly LinkedList<Token> remaining = new(Tokenize(source));
        private readonly int length = source.Length;

        private static LatexConversionException Invalid(int position) => new(LatexErrorKind.InvalidMacroDefinition, position);

        internal bool HasDefinition()
        {
            Skip(this.remaining);
            return this.remaining.First is not null;
        }

        private Token Required()
        {
            Skip(this.remaining);
            if (this.remaining.First is null) throw Invalid(this.length);
            return Take(this.remaining);
        }

        internal (string Name, Definition Definition) ReadDefinition(Dictionary<string, Definition> definitions)
        {
            var declaration = ReadDeclaration();
            var op = declaration.Text == @"\DeclareMathOperator";
            var name = ReadName(op, out var starred);
            CheckName(declaration, name, definitions);
            var (count, defaultArgument, opening) = ReadParameters(op);
            var body = ReadBody(opening, count);
            if (op) WrapOperator(body, declaration.Position, starred);
            return (name.Text, new Definition(count, body, defaultArgument: defaultArgument));
        }

        private Token ReadDeclaration()
        {
            var declaration = Required();
            if (declaration.Text is not (@"\DeclareMathOperator" or @"\newcommand" or @"\renewcommand"))
                throw Invalid(declaration.Position);
            return declaration;
        }

        private Token ReadName(bool op, out bool starred)
        {
            var name = Required();
            starred = name.Text == "*";
            if (starred) name = Required();
            var braced = name.Text == "{";
            if (op && !braced) throw Invalid(name.Position);
            if (braced) name = Required();
            if (!name.ControlWord) throw Invalid(name.Position);
            if (braced) Expect("}");
            return name;
        }

        private void Expect(string text)
        {
            var token = Required();
            if (token.Text != text) throw Invalid(token.Position);
        }

        private static void CheckName(Token declaration, Token name, Dictionary<string, Definition> definitions)
        {
            if (declaration.Text != @"\renewcommand" && (definitions.ContainsKey(name.Text) || IsBuiltIn(name.Text)))
                throw Invalid(declaration.Position);
        }

        private (int Count, List<Token>? DefaultArgument, Token Opening) ReadParameters(bool op)
        {
            var next = Required();
            if (next.Text != "[" || op) return (0, null, next);
            var count = ReadParameterCount();
            next = Required();
            List<Token>? defaultArgument = null;
            if (next.Text == "[")
            {
                defaultArgument = ReadOptionalArgument(this.remaining, this.length, Invalid, true);
                next = Required();
            }
            return (count, defaultArgument, next);
        }

        private int ReadParameterCount()
        {
            var number = Required();
            if (number.Text.Length != 1 || number.Text[0] is < '1' or > '9') throw Invalid(number.Position);
            Expect("]");
            return number.Text[0] - '0';
        }

        private List<Token> ReadBody(Token opening, int count)
        {
            if (opening.Text != "{") throw Invalid(opening.Position);
            var body = new List<Token>();
            var depth = 1;
            while (depth > 0)
            {
                if (this.remaining.First is null) throw Invalid(this.length);
                var token = Take(this.remaining);
                if (token.Text == "{") depth++;
                if (token.Text == "}") depth--;
                if (depth == 0) break;
                body.Add(token.Text == "#" ? ReadParameter(token, count) : token);
            }
            return body;
        }

        private Token ReadParameter(Token marker, int count)
        {
            if (this.remaining.First is null) throw Invalid(marker.Position);
            var number = Take(this.remaining);
            if (number.Text.Length != 1 || number.Text[0] < '1' || number.Text[0] > '0' + count)
                throw Invalid(marker.Position);
            return new Token("#" + number.Text, marker.Position);
        }

        private static void WrapOperator(List<Token> body, int position, bool starred)
        {
            body.InsertRange(0, Tokenize(starred ? @"\operatorname*{" : @"\operatorname{"));
            body.Add(new Token("}", position));
        }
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
            merged.Add(entry.Display.Command, new Definition(definition.Arguments, definition.Body, entry.Display, definition.DefaultArgument));
        }
        return new LatexMacros(merged);
    }

    private static bool HasUnsupportedForm(LinkedList<Token> pending, Definition definition)
    {
        if (definition.Approximation is null || definition.Arguments == 0) return false;
        var next = pending.First;
        while (next is not null && next.Value.Trivia) next = next.Next;
        return next?.Value.Text == "*" || (next?.Value.Text == "[" && definition.DefaultArgument is null);
    }

    internal sealed class Call(int start, string name)
    {
        internal int Start { get; } = start;
        internal string Name { get; } = name;
        internal List<(int Start, int End, bool Optional)> Arguments { get; } = [];
        internal int End => this.Arguments.Count == 0 ? this.Start + this.Name.Length : this.Arguments.Last().End;
    }

    internal (string Text, int[] Positions) Expand(string source, List<Approximation>? approximations = null,
        List<Call>? recorder = null)
    {
        if (this.definitions.Count == 0) return (source, Enumerable.Range(0, source.Length + 1).ToArray());
        var pending = new LinkedList<Token>(TokenizeInput(source));
        var output = new ExpansionOutput();
        var expansions = 0;
        while (pending.First is not null)
        {
            var token = Take(pending);
            if (!token.ControlWord || !this.definitions.TryGetValue(token.Text, out var definition)
                || HasUnsupportedForm(pending, definition))
            {
                output.Append(token);
                continue;
            }
            if (++expansions > 1000) throw new LatexConversionException(LatexErrorKind.MacroExpansionLimit, token.Position);
            ExpandCall(pending, token, definition, source.Length, approximations, recorder);
        }
        return output.Complete(source.Length);
    }

    private static void ExpandCall(LinkedList<Token> pending, Token call, Definition definition, int sourceLength,
        List<Approximation>? approximations, List<Call>? recorder)
    {
        if (definition.Approximation is not null && approximations is not null
            && !approximations.Contains(definition.Approximation))
            approximations.Add(definition.Approximation);
        // Expanded tokens all point to the original call. Its arguments are read separately by the editor.
        Call? written = null;
        if (recorder is not null && !call.Expanded)
        {
            written = new Call(call.Position, call.Text);
            recorder.Add(written);
        }
        var arguments = ReadCallArguments(pending, call, definition, sourceLength, written);
        var replacement = SubstituteParameters(definition.Body, arguments);
        for (var i = replacement.Count - 1; i >= 0; i--)
            pending.AddFirst(new Token(replacement[i].Text, call.Position, replacement[i].Trivia, expanded: true));
    }

    private static List<List<Token>> ReadCallArguments(LinkedList<Token> pending, Token call, Definition definition, int sourceLength,
        Call? written)
    {
        Skip(pending);
        var arguments = new List<List<Token>>();
        if (definition.DefaultArgument is not null)
            arguments.Add(ReadCallOptionalArgument(pending, call, definition.DefaultArgument, sourceLength, written));
        for (var i = arguments.Count; i < definition.Arguments; i++)
            arguments.Add(ReadArgument(pending, call, written));
        return arguments;
    }

    private static List<Token> ReadCallOptionalArgument(LinkedList<Token> pending, Token call, List<Token> defaultArgument, int sourceLength,
        Call? written)
    {
        if (pending.First?.Value.Text != "[") return defaultArgument;
        var opening = Take(pending);
        var argument = ReadOptionalArgument(pending, sourceLength,
            _ => new LatexConversionException(LatexErrorKind.UnclosedOptionalArgument, opening.Position, call.Text));
        written?.Arguments.Add((opening.Position, pending.First?.Value.Position ?? sourceLength, true));
        return argument;
    }

    private static List<Token> SubstituteParameters(List<Token> body, List<List<Token>> arguments)
    {
        var replacement = new List<Token>();
        foreach (var part in body)
        {
            if (part.Text.Length == 2 && part.Text[0] == '#') replacement.AddRange(arguments[part.Text[1] - '1']);
            else replacement.Add(part);
        }
        return replacement;
    }

    private sealed class ExpansionOutput
    {
        private readonly StringBuilder text = new();
        private readonly List<int> positions = [];
        private Token? previous;

        internal void Append(Token token)
        {
            if (this.previous is not null && this.previous.ControlWord && LatexLexer.IsLetter(token.Text[0]))
            {
                this.text.Append(' ');
                this.positions.Add(this.previous.Position);
            }
            this.text.Append(token.Text);
            for (var i = 0; i < token.Text.Length; i++) this.positions.Add(token.Position + (token.Expanded ? 0 : i));
            this.previous = token;
        }

        internal (string Text, int[] Positions) Complete(int sourceLength)
        {
            this.positions.Add(this.previous is { Expanded: true } ? this.previous.Position : sourceLength);
            return (this.text.ToString(), this.positions.ToArray());
        }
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

    private static List<Token> ReadArgument(LinkedList<Token> pending, Token call, Call? written)
    {
        Skip(pending);
        LatexConversionException Missing() => new(LatexErrorKind.MissingArgument, call.Position, call.Text);
        if (pending.First is null || pending.First.Value.Text == "}") throw Missing();
        var first = Take(pending);
        if (first.Text != "{")
        {
            written?.Arguments.Add((first.Position, first.Position + first.Text.Length, false));
            return [first];
        }
        var result = new List<Token>();
        var depth = 1;
        while (depth > 0)
        {
            if (pending.First is null) throw Missing();
            var token = Take(pending);
            if (token.Text == "{") depth++;
            if (token.Text == "}") depth--;
            if (depth > 0) result.Add(token);
            else written?.Arguments.Add((first.Position, token.Position + token.Text.Length, false));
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

    private static IEnumerable<Token> Tokenize(string source)
    {
        var index = 0;
        while (index < source.Length) yield return ReadToken(source, ref index);
    }

    // Only commands written in the input can introduce text. Keep tokenizing the
    // contents so macro calls there still expand, including inside other calls.
    private IEnumerable<Token> TokenizeInput(string source)
    {
        var index = 0;
        var depth = 0;
        var tagMath = new Stack<(int MathDepth, int TextDepth)>();
        while (index < source.Length)
        {
            var token = ReadToken(source, ref index);
            yield return token;
            // A math part suspends the tag's text scan until its matching dollar.
            int textDepth;
            if (tagMath.Count > 0 && depth == tagMath.Peek().MathDepth && LatexLexer.EndsTagMath(token.Text))
            {
                textDepth = tagMath.Pop().TextDepth;
                if (token.Text != "$") continue;
            }
            else
            {
                if (token.Text == "{") depth++;
                if (token.Text == "}") depth--;
                if (!token.ControlWord) continue;
                var tag = token.Text == LatexParser.TagCommand;
                if (!tag && !LatexParser.HasTextArgument(token.Text)) continue;
                if (this.definitions.ContainsKey(token.Text)) continue;
                var opening = tag ? LatexLexer.TagArgumentStart(source, index, source.Length, out _)
                    : LatexLexer.SkipTrivia(source, index, source.Length);
                if (opening == source.Length || source[opening] != '{') continue;
                while (index <= opening) yield return ReadToken(source, ref index);
                textDepth = tag ? 1 : 0;
            }

            var delimiter = textDepth == 0 ? LatexLexer.RawGroupEnd(source, index, source.Length)
                : LatexLexer.TagTextEnd(source, index, source.Length, ref textDepth);
            while (index < delimiter) yield return ReadToken(source, ref index, text: true);
            if (index == source.Length) break;
            if (source[index] == '$') tagMath.Push((depth, textDepth));
            yield return ReadToken(source, ref index);
        }
    }

    private static Token ReadToken(string source, ref int index, bool text = false)
    {
        var start = index++;
        var c = source[start];
        var comment = c == '%' && !text;
        if (c == '\\') index = LatexLexer.ControlSequenceEnd(source, start, source.Length);
        else if (comment) index = LatexLexer.CommentEnd(source, start, source.Length);
        else if (char.IsHighSurrogate(c) && index < source.Length && char.IsLowSurrogate(source[index])) index++;
        return new Token(source.Substring(start, index - start), start, comment || char.IsWhiteSpace(c));
    }
}
