using CorrectEqn.Core.Latex;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using static CorrectEqn.Core.Omml;

namespace CorrectEqn.Core.Parsing;

internal sealed partial class LatexParser
{
    private const string MuNumber = @"(?:[0-9]+(?:[.,][0-9]*)?|[.,][0-9]+)";
    private const string MuRegister = @"\\(?:thinmuskip|medmuskip|thickmuskip)";
    private const string MuStretch = @"\s*(?:[+-]\s*)?(?:" + MuNumber + @"\s*(?i:mu|fil{1,3})|(?:" + MuNumber + @"\s*)?" + MuRegister + ")";
    private static readonly Regex MuGlue = new(
        @"\A\s*(?:(?<sign>[+-])\s*)?"
        + @"(?:(?<number>" + MuNumber + @")\s*(?i:mu)|(?:(?<number>" + MuNumber + @")\s*)?(?<register>" + MuRegister + "))"
        + @"(?:\s*(?i:plus)" + MuStretch + @")?(?:\s*(?i:minus)" + MuStretch + @")?\s*\z", RegexOptions.CultureInvariant);

    private static readonly (int Mu, string Command, string Text)[] MuSpaces =
    [
        (0, "", ""),
        (3, @"\,", "\u2009"), // THIN SPACE
        (4, @"\:", "\u205F"), // MEDIUM MATHEMATICAL SPACE
        (5, @"\;", "\u2004"), // THREE-PER-EM SPACE
        (9, @"\enspace", "\u2002"), // EN SPACE
        (18, @"\quad", "\u2003"), // EM SPACE
        (36, @"\qquad", "\u2003\u2003"), // EM SPACE twice
    ];

    private List<(int Position, Approximation Entry)>? muSpaceApproximations;

    // Function lookahead only considers a braced argument. Leave diagnostics to the command handler.
    private bool MuSpaceHasWidth(int index)
    {
        var start = LatexLexer.SkipTrivia(this.source, index, this.limit);
        if (start >= this.limit || this.source[start] != '{') return false;
        var end = LatexLexer.RawGroupEnd(this.source, start + 1, this.limit);
        return end < this.limit && MuWidth(this.source.Substring(start + 1, end - start - 1)) is { } width
            && (width.Halves > 0 || width.Remainder);
    }

    private List<XElement> MuSpace(string token, int position)
    {
        var argument = RawArgument(token);
        var (halves, remainder) = MuWidth(argument.Text) ?? throw Error(LatexErrorKind.MisplacedToken, argument.Position);
        var nearest = MuSpaces[0];
        for (var i = 1; i < MuSpaces.Length; i++)
        {
            // Twice the midpoint is the sum of the two widths. Keep the narrower space at equality.
            var space = MuSpaces[i];
            var midpoint = nearest.Mu + space.Mu;
            if (halves < midpoint || halves == midpoint && !remainder) break;
            nearest = space;
        }
        if (halves != 2 * nearest.Mu || remainder)
        {
            if (approximations is null) throw Error(LatexErrorKind.UnsupportedCommand, position, token);
            var command = token + "{" + argument.Text.Trim() + "}";
            (this.muSpaceApproximations ??= []).Add((position, new Approximation(command, command, nearest.Command)));
        }
        return nearest.Mu == 0 ? [] : [Run(nearest.Text)];
    }

    // All supported widths and midpoints are multiples of half a mu. Multiply the decimal digits from
    // right to left to distinguish an exact tie from any positive remainder, even for long arguments.
    private static (int Halves, bool Remainder)? MuWidth(string text)
    {
        var match = MuGlue.Match(text);
        if (!match.Success) return null;
        if (match.Groups["sign"].Value == "-") return (0, false);
        var factor = 2 * (match.Groups["register"].Value switch
        {
            @"\thinmuskip" => 3,
            @"\medmuskip" => 4,
            @"\thickmuskip" => 5,
            _ => 1,
        });
        var number = match.Groups["number"].Value;
        if (number.Length == 0) return (factor, false);
        var whole = 0;
        var i = 0;
        while (i < number.Length && number[i] is not ('.' or ','))
        {
            whole = whole * 10 + (number[i++] - '0');
            if (whole > 36) return (whole * factor, false);
        }
        var carry = 0;
        var remainder = false;
        for (var j = number.Length - 1; j > i; j--)
        {
            var product = (number[j] - '0') * factor + carry;
            remainder |= product % 10 != 0;
            carry = product / 10;
        }
        return (whole * factor + carry, remainder);
    }
}
