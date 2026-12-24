using CorrectEqn.Core.Latex;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

namespace CorrectEqn.Core.Editor;

public enum LatexFindMode { Text, Structure }
public enum LatexFindFailure { None, NotAnEquation, TextUnreadable, FindUnreadable, ReplacementUnreadable }

public sealed class LatexFindOptions(LatexFindMode mode, bool matchCase, bool coversWholeParagraphs, LatexMacros macros)
{
    public LatexFindMode Mode { get; } = mode;
    public bool MatchCase { get; } = matchCase;
    public bool CoversWholeParagraphs { get; } = coversWholeParagraphs;
    public LatexMacros Macros { get; } = macros ?? throw new ArgumentNullException(nameof(macros));
}

public readonly struct TextSpan(int start, int length)
{
    public int Start { get; } = start;
    public int Length { get; } = length;
}

public sealed class LatexFindResult
{
    internal LatexFindResult(IReadOnlyList<TextSpan> matches) => this.Matches = matches;

    internal LatexFindResult(LatexFindFailure failure, int position, LatexConversionException? error)
    {
        this.Failure = failure;
        this.FailurePosition = position;
        this.Error = error;
        this.Matches = [];
    }

    public LatexFindFailure Failure { get; }
    public int FailurePosition { get; }
    public LatexConversionException? Error { get; }
    public IReadOnlyList<TextSpan> Matches { get; }
}

public sealed class LatexReplaceResult
{
    internal LatexReplaceResult(LatexFindResult failure)
    {
        this.Failure = failure.Failure;
        this.FailurePosition = failure.FailurePosition;
        this.Error = failure.Error;
    }

    internal LatexReplaceResult(TextSpan edit, string editText, int replaced, int skipped)
    {
        this.Edit = edit;
        this.EditText = editText;
        this.Replaced = replaced;
        this.Skipped = skipped;
    }

    public LatexFindFailure Failure { get; }
    public int FailurePosition { get; }
    public LatexConversionException? Error { get; }
    public TextSpan Edit { get; }
    public string EditText { get; } = "";
    public int Replaced { get; }
    public int Skipped { get; }
    public int End => this.Replaced == 0 ? -1 : this.Edit.Start + this.EditText.Length;
}

public static class LatexFind
{
    public static LatexFindResult Find(string text, string find, LatexFindOptions options)
        => Search(text, find, options, out _);

    public static LatexReplaceResult ReplaceOne(string text, string find, string replacement, TextSpan match, LatexFindOptions options)
        => Replace(text, find, replacement, match, options);

    public static LatexReplaceResult ReplaceAll(string text, string find, string replacement, LatexFindOptions options)
        => Replace(text, find, replacement, null, options);

    private static LatexFindResult Search(string text, string find, LatexFindOptions options, out LatexStructure? structure)
    {
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(find);
        ArgumentNullException.ThrowIfNull(options);
        if (find.Length == 0) throw new ArgumentException("The find string is empty.", nameof(find));

        structure = null;
        if (options.Mode == LatexFindMode.Structure)
        {
            structure = StructureReader.ReadText(text, options, out var failure);
            if (failure is not null) return failure;
            var pattern = StructureReader.ReadFragment(find, options.Macros, out var error);
            if (error is not null) return new LatexFindResult(LatexFindFailure.FindUnreadable, error.Position, error);
            return new LatexFindResult(structure!.Matches(text, pattern!));
        }

        var comparison = options.MatchCase ? StringComparison.Ordinal : StringComparison.OrdinalIgnoreCase;
        var matches = new List<TextSpan>();
        for (var start = text.IndexOf(find, comparison); start >= 0; start = text.IndexOf(find, start + find.Length, comparison))
            matches.Add(new TextSpan(start, find.Length));
        return new LatexFindResult(matches.AsReadOnly());
    }

    private static LatexReplaceResult Replace(string text, string find, string replacement, TextSpan? match, LatexFindOptions options)
    {
        ArgumentNullException.ThrowIfNull(replacement);
        var result = Search(text, find, options, out var structure);
        if (result.Failure != LatexFindFailure.None) return new LatexReplaceResult(result);
        var matches = result.Matches;
        if (match is { } single)
        {
            if (!matches.Contains(single)) throw new ArgumentException("The span is not a match.", nameof(match));
            matches = [single];
        }

        if (structure is null)
        {
            if (matches.Count == 0) return new LatexReplaceResult(default, "", 0, 0);
            var edit = new StringBuilder();
            var start = matches[0].Start;
            var end = start;
            foreach (var span in matches)
            {
                edit.Append(text, end, span.Start - end).Append(replacement);
                end = span.Start + span.Length;
            }
            return new LatexReplaceResult(new TextSpan(start, end - start), edit.ToString(), matches.Count, 0);
        }

        StructureReader.ReadFragment(replacement, options.Macros, out var error, allowEmpty: true);
        if (error is not null)
            return new LatexReplaceResult(new LatexFindResult(LatexFindFailure.ReplacementUnreadable, error.Position, error));
        return structure.Replace(text, matches, replacement, options);
    }
}
