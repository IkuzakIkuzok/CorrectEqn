#nullable enable
using CorrectEqn.Core;
using CorrectEqn.Core.Latex;
using System;

namespace CorrectEqn.Conversion;

// The conversion conditions of one LaTeX editor session, read once when the editor opens.
internal sealed class EditorConditions
{
    internal EditorConditions(bool coversWholeParagraphs, LatexMacros macros)
    {
        this.CoversWholeParagraphs = coversWholeParagraphs;
        this.Macros = macros ?? throw new ArgumentNullException(nameof(macros));
    }

    internal bool CoversWholeParagraphs { get; }
    internal LatexMacros Macros { get; }
    internal MathMode DefaultMode => this.CoversWholeParagraphs ? MathMode.Display : MathMode.Inline;
}
