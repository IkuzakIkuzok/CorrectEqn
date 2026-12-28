using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;

namespace CorrectEqn.Core;

/// <summary>A correction of one misspelled command or environment name offered for an error reading.</summary>
public sealed class EquationCorrection
{
    private const int Limit = 20;

    private EquationCorrection(string original, string replacement, List<int> positions, string text, EquationReading reading)
    {
        this.Original = original;
        this.Replacement = replacement;
        this.Positions = positions.AsReadOnly();
        this.Text = text;
        this.Reading = reading;
    }

    public string Original { get; }
    public string Replacement { get; }
    // Starts of the names in the original text, excluding any command backslash.
    public IReadOnlyList<int> Positions { get; }
    public string Text { get; }
    public EquationReading Reading { get; }

    internal static EquationCorrection? TryCreate(EquationReading first, string text, bool covers, LatexMacros macros)
    {
        if (first.Kind != EquationReadingKind.Error || first.Error is not
            { Kind: LatexErrorKind.UnsupportedCommand or LatexErrorKind.UnsupportedEnvironment, Detail: { } original } error
            || first.Suggestions.Count != 1) return null;

        var replacement = first.Suggestions[0];
        var command = error.Kind == LatexErrorKind.UnsupportedCommand;
        var name = command ? original.Substring(1) : original;
        var suggested = command ? replacement.Substring(1) : replacement;
        var expected = command ? original : @"\begin{" + name + "}";
        var delta = suggested.Length - name.Length;
        var positions = new List<int>();
        var reading = first;
        var endCount = 0;
        if (!command)
        {
            // A corrected begin would otherwise fail at its end before we could read the next begin.
            foreach (var (begin, value, position) in EnvironmentNames(text, macros))
            {
                if (begin || value != name) continue;
                if (++endCount > Limit) return null;
                Replace(position + ((endCount - 1) * delta));
            }
            if (endCount != 0) reading = Read(text);
        }

        while (reading.Kind != EquationReadingKind.Equation)
        {
            if (positions.Count - endCount == Limit || reading.Kind != EquationReadingKind.Error
                || reading.Error?.Kind != error.Kind || reading.Error.Detail != original) return null;
            var start = reading.ErrorPosition;
            if (string.CompareOrdinal(text, start, expected, 0, expected.Length) != 0) return null;
            if (command && LatexLexer.ControlSequenceEnd(text, start, text.Length) != start + expected.Length) return null;
            Replace(start + (command ? 1 : @"\begin{".Length));
            reading = Read(text);
        }
        if (reading.Input?.Mode != first.Input?.Mode) return null;
        if (!command && !CheckEnds(text, positions, endCount, name, suggested, macros, Read)) return null;

        positions.Sort();
        for (var i = 0; i < positions.Count; i++) positions[i] -= i * delta;
        return new EquationCorrection(original, replacement, positions, text, reading);

        EquationReading Read(string source) => EquationSource.Read(source, () => covers, macros);

        void Replace(int position)
        {
            // Keep all positions in the current text's coordinates until the last edit.
            for (var i = 0; i < positions.Count; i++)
                if (positions[i] > position) positions[i] += delta;
            positions.Add(position);
            text = text.Remove(position, name.Length).Insert(position, suggested);
        }
    }

    private static bool CheckEnds(string text, List<int> positions, int endCount, string name, string suggested,
        LatexMacros macros, Func<string, EquationReading> read)
    {
        var stack = new Stack<(string Name, int Position)>();
        foreach (var (begin, value, position) in EnvironmentNames(text, macros))
        {
            if (begin)
            {
                stack.Push((value, position));
                continue;
            }
            if (stack.Count == 0) return false;
            var (openName, openPosition) = stack.Pop();
            if (openName != value) return false;
            if (!positions.Contains(position)) continue;
            if (!positions.Contains(openPosition)) return false;

            // A literal end in a raw group can look paired. Require the parser's mismatch at its closing brace.
            var restored = read(text.Remove(position, suggested.Length).Insert(position, name));
            if (restored.Kind != EquationReadingKind.Error || restored.Error?.Kind != LatexErrorKind.UnbalancedGroup
                || restored.ErrorPosition != position + name.Length + 1) return false;
            endCount--;
        }
        return stack.Count == 0 && endCount == 0;
    }

    private static IEnumerable<(bool Begin, string Name, int Position)> EnvironmentNames(string text, LatexMacros macros)
    {
        var source = LatexText.Normalize(text);
        var comments = LatexLexer.CommentStarts(source, macros);
        for (var i = 0; i < source.Length;)
        {
            if (comments.Contains(i))
            {
                i = LatexLexer.CommentEnd(source, i, source.Length);
                continue;
            }
            if (source[i] != '\\')
            {
                i++;
                continue;
            }
            var start = i;
            i = LatexLexer.ControlSequenceEnd(source, i, source.Length);
            if (i == source.Length || source[i] != '{') continue;
            var control = source.Substring(start, i - start);
            if (control is not (@"\begin" or @"\end")) continue;
            var close = source.IndexOf('}', i + 1);
            if (close >= 0) yield return (control == @"\begin", source.Substring(i + 1, close - i - 1), i + 1);
        }
    }
}
