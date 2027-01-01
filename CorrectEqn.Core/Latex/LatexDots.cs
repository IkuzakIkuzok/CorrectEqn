using static CorrectEqn.Core.Latex.LatexSymbols;

namespace CorrectEqn.Core.Latex;

internal static class LatexDots
{
    // Read raw tokens without advancing the parser or dropping shifts in a root degree.
    internal static bool UseCentredDots(string source, int start, int limit)
    {
        while (true)
        {
            start = LatexLexer.SkipTrivia(source, start, limit);
            if (start == limit) return false;
            if (source[start] != '\\') return ClassOf(source[start].ToString()) is MathClass.Bin or MathClass.Rel;

            var end = LatexLexer.ControlSequenceEnd(source, start, limit);
            var command = source.Substring(start + 1, end - start - 1);
            if (command is "boldsymbol" or "bm")
            {
                start = LatexLexer.SkipTrivia(source, end, limit);
                if (start < limit && source[start] == '{') start++;
                continue;
            }
            if (command is "not" or "And" or "DOTSB" or "DOTSI" || Nary.ContainsKey(command)) return true;
            // amsmath treats these relations as macros or delimiters for \dots.
            if (command is "neq" or "ne" or "cong" or "notin" or "bowtie" or "models"
                or "uparrow" or "downarrow" or "Uparrow" or "Downarrow" or "updownarrow" or "Updownarrow") return false;
            return Characters.ContainsKey(command) && ClassOf(source.Substring(start, end - start)) is MathClass.Bin or MathClass.Rel;
        }
    }
}
