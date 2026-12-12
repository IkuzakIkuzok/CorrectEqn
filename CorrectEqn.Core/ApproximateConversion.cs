using System.Collections.Generic;
using System.Xml.Linq;

namespace CorrectEqn.Core;

public sealed class ApproximateConversion
{
    internal ApproximateConversion(XElement paragraph, IReadOnlyList<Approximation> approximations)
    {
        this.Paragraph = paragraph;
        this.Approximations = approximations;
    }

    public XElement Paragraph { get; }
    public IReadOnlyList<Approximation> Approximations { get; }
}

public enum ApproximationKind
{
    Replacement,
    StyleSizeOnly,
    StyleSizePartly,
    StyleNotApplied,
    OperatorSizeNotApplied,
}

public sealed class Approximation
{
    internal Approximation(string command, string original, string replacement, ApproximationKind kind = ApproximationKind.Replacement)
    {
        this.Kind = kind;
        this.Command = command;
        this.Original = original;
        this.Replacement = replacement;
    }

    public ApproximationKind Kind { get; }
    public string Command { get; }
    public string Original { get; }
    public string Replacement { get; }
}
