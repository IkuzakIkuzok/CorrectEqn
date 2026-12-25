using CorrectEqn.Core.Latex;
using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Reflection.Emit;
using System.Text.RegularExpressions;

namespace CorrectEqn.Core.Editor;

/// <summary>Names the editor offers while typing.</summary>
public sealed class LatexVocabulary
{
    private static readonly object cacheLock = new();
    private static IReadOnlyList<string>? candidates;
    private static (LatexMacros Macros, LatexVocabulary Vocabulary)? last;

    private LatexVocabulary(List<string> commands, List<string> environments)
    {
        this.Commands = commands.AsReadOnly();
        this.Environments = environments.AsReadOnly();
    }

    public IReadOnlyList<string> Commands { get; }
    public IReadOnlyList<string> Environments { get; }

    internal static IReadOnlyList<string> Candidates
    {
        get
        {
            lock (cacheLock) return candidates ??= GatherCandidates();
        }
    }

    /// <summary>
    /// Builds the completion vocabulary. Calls with equivalent macro definitions
    /// (<see cref="LatexMacros.DefinesSameAs"/>) may return the same instance.
    /// </summary>
    public static LatexVocabulary Build(LatexMacros macros)
    {
        ArgumentNullException.ThrowIfNull(macros);
        lock (cacheLock)
        {
            if (last is { } cached && (ReferenceEquals(macros, cached.Macros) || macros.DefinesSameAs(cached.Macros)))
                return cached.Vocabulary;

            var result = Create(macros);
            last = (macros, result);
            return result;
        }
    }

    private static IReadOnlyList<string> GatherCandidates()
    {
        var names = FilterNames(SymbolNames().Concat(StringLiterals()));
        return new SortedSet<string>(names, StringComparer.Ordinal).ToList().AsReadOnly();
    }

    private static IEnumerable<string> FilterNames(IEnumerable<string> values)
    {
        foreach (var value in values)
        {
            var name = value.StartsWith(@"\", StringComparison.Ordinal) ? value.Substring(1) : value;
            if (Regex.IsMatch(name, @"^[A-Za-z]+\*?\z")) yield return name;
        }
    }

    private static LatexVocabulary Create(LatexMacros macros)
    {
        IEnumerable<string> names = Candidates;
        if (!ReferenceEquals(macros, LatexMacros.Empty))
            names = new SortedSet<string>(names.Concat(FilterNames(macros.Names)), StringComparer.Ordinal);
        var commands = new List<string>();
        var environments = new List<string>();
        foreach (var name in names)
        {
            if (!name.EndsWith("*", StringComparison.Ordinal)
                && LatexSuggestions.IsKnown(name, LatexErrorKind.UnsupportedCommand, macros, strict: true))
                commands.Add(name);
            if (LatexSuggestions.IsKnown(name, LatexErrorKind.UnsupportedEnvironment, macros, strict: true))
                environments.Add(name);
        }
        return new LatexVocabulary(commands, environments);
    }

    private const BindingFlags StaticFields = BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static;

    private static IEnumerable<string> SymbolNames()
    {
        foreach (var field in typeof(LatexSymbols).GetFields(StaticFields))
        {
            var names = field.GetValue(null) switch
            {
                IDictionary dictionary => dictionary.Keys.OfType<string>(),
                IEnumerable<string> items => items,
                _ => [],
            };
            foreach (var name in names) yield return name;
        }
    }

    private static IEnumerable<string> StringLiterals()
    {
        const BindingFlags members = StaticFields | BindingFlags.Instance | BindingFlags.DeclaredOnly;
        var opCodes = typeof(OpCodes).GetFields(BindingFlags.Public | BindingFlags.Static)
            .Select(field => (OpCode)field.GetValue(null)!).ToDictionary(code => code.Value);
        foreach (var type in typeof(LatexVocabulary).Assembly.GetTypes())
        {
            foreach (var method in type.GetMethods(members).Cast<MethodBase>().Concat(type.GetConstructors(members)))
            {
                if (method.GetMethodBody()?.GetILAsByteArray() is not { } il) continue;
                // Walk instruction boundaries so an operand byte cannot be mistaken for ldstr.
                for (var i = 0; i < il.Length;)
                {
                    short value = il[i++];
                    if (value == 0xfe) value = (short)(0xfe00 | il[i++]);
                    var code = opCodes[value];
                    if (code == OpCodes.Ldstr) yield return method.Module.ResolveString(BitConverter.ToInt32(il, i));
                    i += OperandSize(code.OperandType, il, i);
                }
            }
        }
    }

    private static int OperandSize(OperandType type, byte[] il, int offset) => type switch
    {
        OperandType.InlineNone => 0,
        OperandType.ShortInlineBrTarget or OperandType.ShortInlineI or OperandType.ShortInlineVar => 1,
        OperandType.InlineVar => 2,
        OperandType.InlineI8 or OperandType.InlineR => 8,
        OperandType.InlineSwitch => 4 + (4 * BitConverter.ToInt32(il, offset)),
        _ => 4, // Metadata tokens, 32-bit values and long branches.
    };
}
