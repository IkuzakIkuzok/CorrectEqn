using System;
using System.Collections.Generic;

namespace CorrectEqn.Core.Latex;

public enum TexLogoKind { TeX, LaTeX }

public sealed class TexLogo
{
    private TexLogo(TexLogoKind kind) => this.Kind = kind;

    public TexLogoKind Kind { get; }

    public static TexLogo? TryRead(string selectedText)
    {
        ArgumentNullException.ThrowIfNull(selectedText);
        var text = selectedText.Trim();
        if (text.Length == 0 || text[0] != '\\') return null;
        var logo = ReadAt(text, 0, out var end);
        return end == text.Length ? logo : null;
    }

    private static TexLogo? ReadAt(string text, int start, out int end)
    {
        end = LatexLexer.ControlSequenceEnd(text, start, text.Length);
        var logo = text.Substring(start, end - start) switch
        {
            @"\TeX" => new TexLogo(TexLogoKind.TeX),
            @"\LaTeX" => new TexLogo(TexLogoKind.LaTeX),
            _ => null,
        };
        if (logo is not null && end + 1 < text.Length && text[end] == '{' && text[end + 1] == '}') end += 2;
        return logo;
    }

    public static (int Start, int End)? Find(string text, int caret)
    {
        ArgumentNullException.ThrowIfNull(text);
        if (caret < 0 || caret > text.Length) throw new ArgumentOutOfRangeException(nameof(caret));
        for (var i = 0; i < caret; i++)
        {
            if (text[i] != '\\') continue;
            if (ReadAt(text, i, out var end) is not null && caret <= end) return (i, end);
            i = end - 1;
        }
        return null;
    }

    public IReadOnlyList<TexLogoLetter> Letters(int fontHalfPoints)
    {
        if (fontHalfPoints < 2) throw new ArgumentOutOfRangeException(nameof(fontHalfPoints));

        // Sizes, raises and kerns in thousandths of an em, from latex.ltx (1 ex = 0.43 em).
        var letters = new List<TexLogoLetter>(5);
        if (this.Kind == TexLogoKind.LaTeX)
        {
            letters.Add(Letter('L', 1000, 0, -360));
            letters.Add(Letter('A', 700, 200, -150));
        }
        letters.Add(Letter('T', 1000, 0, -167));
        letters.Add(Letter('E', 1000, -215, -125));
        letters.Add(Letter('X', 1000, 0, 0));
        return letters.AsReadOnly();

        TexLogoLetter Letter(char character, int size, int raise, int spacing) =>
            new(character, Math.Max(2, Scale(size, 1000)), Scale(raise, 2000), Scale(spacing, 100));

        int Scale(int coefficient, int divisor)
        {
            var product = (long)coefficient * fontHalfPoints;
            return (int)((product + (Math.Sign(product) * divisor / 2)) / divisor);
        }
    }
}

public sealed class TexLogoLetter
{
    internal TexLogoLetter(char character, int halfPoints, int position, int spacing)
    {
        this.Character = character;
        this.HalfPoints = halfPoints;
        this.Position = position;
        this.Spacing = spacing;
    }

    public char Character { get; }
    public int HalfPoints { get; }
    public int Position { get; }
    public int Spacing { get; }
}
