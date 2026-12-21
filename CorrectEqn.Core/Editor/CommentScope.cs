using System;

namespace CorrectEqn.Core.Editor;

public static class CommentScope
{
    // The comment and equation positions must be in the same story.
    public static bool IsCutByReplacing(int scopeStart, int scopeEnd, int equationStart, int equationEnd)
    {
        if (scopeStart < 0) throw new ArgumentOutOfRangeException(nameof(scopeStart));
        if (scopeEnd < scopeStart) throw new ArgumentOutOfRangeException(nameof(scopeEnd));
        if (equationStart < 0) throw new ArgumentOutOfRangeException(nameof(equationStart));
        if (equationEnd < equationStart) throw new ArgumentOutOfRangeException(nameof(equationEnd));

        // A collapsed comment can be lost at either boundary.
        if (scopeStart == scopeEnd)
            return equationStart <= scopeStart && scopeStart <= equationEnd;

        var overlaps = scopeStart < equationEnd && scopeEnd > equationStart;
        var strictlyEncloses = scopeStart < equationStart && scopeEnd > equationEnd;
        return overlaps && !strictlyEncloses;
    }
}
