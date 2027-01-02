using System.Collections.Generic;

namespace CorrectEqn.Core.Latex;

// In the display strings, \u2026 is HORIZONTAL ELLIPSIS (it stands for an argument that is dropped).
internal static class LatexApproximations
{
    internal static IReadOnlyList<(Approximation Display, string Definition)> Entries { get; } =
    [
        (new Approximation(@"\shortmid", @"\shortmid", @"\mid"), @"{\mid}"),
        (new Approximation(@"\shortparallel", @"\shortparallel", @"\parallel"), @"{\parallel}"),
        (new Approximation(@"\nshortmid", @"\nshortmid", @"\nmid"), @"{\nmid}"),
        (new Approximation(@"\nshortparallel", @"\nshortparallel", @"\nparallel"), @"{\nparallel}"),
        (new Approximation(@"\thicksim", @"\thicksim", @"\sim"), @"{\sim}"),
        (new Approximation(@"\thickapprox", @"\thickapprox", @"\approx"), @"{\approx}"),
        (new Approximation(@"\smallsmile", @"\smallsmile", @"\smile"), @"{\smile}"),
        (new Approximation(@"\smallfrown", @"\smallfrown", @"\frown"), @"{\frown}"),
        (new Approximation(@"\smallsetminus", @"\smallsetminus", @"\setminus"), @"{\setminus}"),
        (new Approximation(@"\varpropto", @"\varpropto", @"\propto"), @"{\propto}"),
        (new Approximation(@"\varsubsetneq", @"\varsubsetneq", @"\subsetneq"), @"{\subsetneq}"),
        (new Approximation(@"\varsupsetneq", @"\varsupsetneq", @"\supsetneq"), @"{\supsetneq}"),
        (new Approximation(@"\varsubsetneqq", @"\varsubsetneqq", @"\subsetneqq"), @"{\subsetneqq}"),
        (new Approximation(@"\varsupsetneqq", @"\varsupsetneqq", @"\supsetneqq"), @"{\supsetneqq}"),
        (new Approximation(@"\lvertneqq", @"\lvertneqq", @"\lneqq"), @"{\lneqq}"),
        (new Approximation(@"\gvertneqq", @"\gvertneqq", @"\gneqq"), @"{\gneqq}"),
        (new Approximation(@"\lhd", @"\lhd", @"\vartriangleleft"), @"{\vartriangleleft}"),
        (new Approximation(@"\rhd", @"\rhd", @"\vartriangleright"), @"{\vartriangleright}"),
        (new Approximation(@"\unlhd", @"\unlhd", @"\trianglelefteq"), @"{\trianglelefteq}"),
        (new Approximation(@"\unrhd", @"\unrhd", @"\trianglerighteq"), @"{\trianglerighteq}"),
        (new Approximation(@"\arrowvert", @"\arrowvert", @"\vert"), @"{\vert}"),
        (new Approximation(@"\Arrowvert", @"\Arrowvert", @"\Vert"), @"{\Vert}"),
        (new Approximation(@"\bracevert", @"\bracevert", @"\vert"), @"{\vert}"),
        (new Approximation(@"\lgroup", @"\lgroup", @"("), @"{(}"),
        (new Approximation(@"\rgroup", @"\rgroup", @")"), @"{)}"),
        (new Approximation(@"\ldotp", @"\ldotp", @"."), @"{.}"),
        (new Approximation(@"\smallint", @"\smallint", @"\int"), @"{\int}"),
        (new Approximation(@"\idotsint", @"\idotsint", @"\int\cdots\int"), @"{\int\cdots\int}"),
        (new Approximation(@"\varlimsup", @"\varlimsup", @"\limsup"), @"{\limsup}"),
        (new Approximation(@"\varliminf", @"\varliminf", @"\liminf"), @"{\liminf}"),
        (new Approximation(@"\varinjlim", @"\varinjlim", @"\injlim"), @"{\injlim}"),
        (new Approximation(@"\varprojlim", @"\varprojlim", @"\projlim"), @"{\projlim}"),
        (new Approximation(@"\pmb", @"\pmb{x}", @"\boldsymbol{x}"), @"[1]{\boldsymbol{#1}}"),
        (new Approximation(@"\mathpunct", @"\mathpunct{x}", @"x\,"), @"[1]{{#1}\,}"),
        (new Approximation(@"\mathord", @"\mathord{x}", @"x"), @"[1]{{#1}}"),
        (new Approximation(@"\mathopen", @"\mathopen{x}", @"x"), @"[1]{{#1}}"),
        (new Approximation(@"\mathclose", @"\mathclose{x}", @"x"), @"[1]{{#1}}"),
        (new Approximation(@"\tcdigitoldstyle", @"\tcdigitoldstyle{x}", @"\mathrm{x}"), @"[1]{\mathrm{#1}}"),
        (new Approximation(@"\mathclap", @"\mathclap{x}", @"x"), @"[2][]{{#1{#2}}}"),
        (new Approximation(@"\mathllap", @"\mathllap{x}", @"x"), @"[2][]{{#1{#2}}}"),
        (new Approximation(@"\vspace", "\\vspace{\u2026}", @""), @"[1]{}"),
        (new Approximation(@"\hfill", @"\hfill", @""), @"{}"),
        (new Approximation(@"\displaybreak", @"\displaybreak", @""), @"[1][]{}"),
        (new Approximation(@"\raisetag", "\\raisetag{\u2026}", @""), @"[1]{}"),
        (new Approximation(@"\shoveleft", @"\shoveleft{x}", @"x"), @"[1]{{#1}}"),
        (new Approximation(@"\shoveright", @"\shoveright{x}", @"x"), @"[1]{{#1}}"),
    ];
}
