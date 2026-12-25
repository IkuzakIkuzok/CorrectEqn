using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

namespace CorrectEqn.Core.Latex;

internal static class LatexSuggestions
{
    private enum Edit { Case, Swap, Replace, InsertOrRemove }

    private static readonly object cacheLock = new();
    private static (LatexMacros Macros, LatexErrorKind Kind, string Name, IReadOnlyList<string> Result)? last;

    internal static IReadOnlyList<string> For(LatexConversionException error, LatexMacros macros)
    {
        ArgumentNullException.ThrowIfNull(error);
        ArgumentNullException.ThrowIfNull(macros);
        if (error.Detail is not { } detail) return [];
        var name = error.Kind switch
        {
            LatexErrorKind.UnsupportedCommand when Regex.IsMatch(detail, @"^\\[A-Za-z]{3,20}\z") => detail.Substring(1),
            LatexErrorKind.UnsupportedEnvironment when Regex.IsMatch(detail, @"^[A-Za-z]{3,20}\*?\z") => detail,
            _ => null,
        };
        if (name is null) return [];

        lock (cacheLock)
        {
            if (last is { } cached && ReferenceEquals(cached.Macros, macros) && cached.Kind == error.Kind && cached.Name == name)
                return cached.Result;

            var result = Find(name, error.Kind, macros.WithApproximations());
            last = (macros, error.Kind, name, result);
            return result;
        }
    }

    private static IReadOnlyList<string> Find(string name, LatexErrorKind kind, LatexMacros macros)
    {
        if (IsKnown(name, kind, macros, strict: false)) return [];
        var command = kind == LatexErrorKind.UnsupportedCommand;
        return Variants(name, command)
            .Where(candidate => command || Regex.IsMatch(candidate.Name, @"^[A-Za-z]+\*?\z"))
            .Distinct()
            .OrderBy(candidate => candidate.Edit)
            .ThenBy(candidate => candidate.Name, StringComparer.Ordinal)
            .Where(candidate => IsKnown(candidate.Name, kind, macros, strict: false))
            .Take(3)
            .Select(candidate => command ? @"\" + candidate.Name : candidate.Name)
            .ToList().AsReadOnly();
    }

    private static IEnumerable<(string Name, Edit Edit)> Variants(string name, bool command)
    {
        const string letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
        var alphabet = command ? letters : letters + "*";
        for (var i = 0; i <= name.Length; i++)
        {
            var before = name.Substring(0, i);
            var after = name.Substring(i);
            foreach (var c in alphabet)
                yield return (before + c + after, Edit.InsertOrRemove);
            if (i == name.Length) break;

            var rest = name.Substring(i + 1);
            yield return (before + rest, Edit.InsertOrRemove);
            if (i + 1 < name.Length && name[i] != name[i + 1])
                yield return (before + name[i + 1] + name[i] + name.Substring(i + 2), Edit.Swap);

            foreach (var c in alphabet)
            {
                if (c == name[i]) continue;
                var edit = char.ToUpperInvariant(c) == char.ToUpperInvariant(name[i]) ? Edit.Case : Edit.Replace;
                yield return (before + c + rest, edit);
            }
        }
    }

    internal static bool IsKnown(string name, LatexErrorKind kind, LatexMacros macros, bool strict)
    {
        var command = kind == LatexErrorKind.UnsupportedCommand;
        var detail = command ? @"\" + name : name;
        var body = command ? detail + "{a}{b}" : @"\begin{" + name + @"}a\end{" + name + "}";
        return Probe(body, MathMode.Inline) || Probe(body, MathMode.Display)
            || (command && Probe(@"\begin{array}{c}" + body + @"\end{array}", MathMode.Inline));

        bool Probe(string text, MathMode mode)
        {
            try
            {
                var input = new LatexInput(text, mode);
                if (strict) OmmlConverter.Convert(input, macros);
                else OmmlConverter.ConvertApproximately(input, macros);
                return true;
            }
            catch (LatexConversionException error)
            {
                return error.Kind != kind || error.Detail != detail;
            }
            catch (Exception)
            {
                // An unexpected failure is not evidence that this probe knows the name.
                return false;
            }
        }
    }
}
