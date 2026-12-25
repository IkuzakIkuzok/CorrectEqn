using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;

namespace CorrectEqn.Core.Editor;

public sealed class CompletionContext
{
    internal CompletionContext(int start, string prefix, bool environment, List<string> names)
    {
        this.Start = start;
        this.Prefix = prefix;
        this.Environment = environment;
        this.Names = names.AsReadOnly();
    }

    public int Start { get; }
    public string Prefix { get; }
    public bool Environment { get; }
    public IReadOnlyList<string> Names { get; }
}

public static class LatexCompletion
{
    public static CompletionContext? Find(string text, int selectionStart, int selectionLength, LatexVocabulary vocabulary)
    {
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(vocabulary);
        if (selectionStart < 0 || selectionStart > text.Length)
            throw new ArgumentOutOfRangeException(nameof(selectionStart));
        if (selectionLength < 0 || selectionLength > text.Length - selectionStart)
            throw new ArgumentOutOfRangeException(nameof(selectionLength));
        if (selectionLength != 0 || (selectionStart < text.Length && LatexLexer.IsLetter(text[selectionStart]))) return null;

        var start = selectionStart;
        while (start > 0 && LatexLexer.IsLetter(text[start - 1])) start--;
        const string begin = @"\begin{";
        var environment = start >= begin.Length && string.CompareOrdinal(text, start - begin.Length, begin, 0, begin.Length) == 0;
        if (!environment && (start == selectionStart || start == 0 || text[start - 1] != '\\')) return null;
        if (IsEscaped(text, start - (environment ? begin.Length : 1))) return null;
        for (var i = start - 1; i >= 0 && text[i] != '\n'; i--)
            if (text[i] == '%' && !IsEscaped(text, i)) return null;

        var prefix = text.Substring(start, selectionStart - start);
        var names = new List<string>();
        foreach (var name in environment ? vocabulary.Environments : vocabulary.Commands)
        {
            if (name == prefix) return null;
            if (name.StartsWith(prefix, StringComparison.Ordinal)) names.Add(name);
        }
        return names.Count == 0 ? null : new CompletionContext(start, prefix, environment, names);
    }

    private static bool IsEscaped(string text, int position)
    {
        var escaped = false;
        while (position > 0 && text[--position] == '\\') escaped = !escaped;
        return escaped;
    }

    public static BraceEdit Accept(string text, int caret, CompletionContext context, string name)
    {
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(name);
        if (caret < 0 || caret > text.Length) throw new ArgumentOutOfRangeException(nameof(caret));
        if (!context.Names.Contains(name, StringComparer.Ordinal))
            throw new ArgumentException("The name is not offered in this context.", nameof(name));

        var start = context.Start;
        var length = context.Prefix.Length;
        var afterName = start + name.Length;
        if (!context.Environment) return new BraceEdit(start, length, name, afterName, 0);

        var completed = text.Remove(start, length).Insert(start, name);
        var brace = BraceCompletion.Apply(completed, afterName, 0, '}');
        // The closing-brace edit begins immediately after the name, including when it skips an existing brace.
        return new BraceEdit(start, length + (brace?.ReplaceLength ?? 0), name + (brace?.Replacement ?? "}"),
            brace?.SelectionStart ?? (afterName + 1), 0);
    }
}
