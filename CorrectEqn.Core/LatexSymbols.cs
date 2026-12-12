using System;
using System.Collections.Generic;

namespace CorrectEqn.Core;

// Lookup tables for the supported LaTeX commands (spec 20261209-latex-to-omml, 3.4).
// Keys are command names without the leading backslash. Characters that cannot be told apart
// by eye (combining marks, look-alikes of other entries or of ASCII) are written as escapes.
internal static class LatexSymbols
{
    internal static readonly IReadOnlyDictionary<string, string> Characters = new Dictionary<string, string>(StringComparer.Ordinal)
    {
        // Greek, lower case.
        ["alpha"] = "α",
        ["beta"] = "β",
        ["gamma"] = "γ",
        ["delta"] = "δ",
        ["epsilon"] = "\u03F5", // GREEK LUNATE EPSILON SYMBOL
        ["zeta"] = "ζ",
        ["eta"] = "η",
        ["theta"] = "\u03B8", // GREEK SMALL LETTER THETA
        ["iota"] = "ι",
        ["kappa"] = "κ",
        ["lambda"] = "λ",
        ["mu"] = "μ",
        ["nu"] = "ν",
        ["xi"] = "ξ",
        ["omicron"] = "ο",
        ["pi"] = "π",
        ["rho"] = "ρ",
        ["sigma"] = "σ",
        ["tau"] = "τ",
        ["upsilon"] = "υ",
        ["phi"] = "\u03D5", // GREEK PHI SYMBOL
        ["chi"] = "χ",
        ["psi"] = "ψ",
        ["omega"] = "ω",

        // Greek, variants.
        ["varepsilon"] = "\u03B5", // GREEK SMALL LETTER EPSILON
        ["vartheta"] = "\u03D1", // GREEK THETA SYMBOL
        ["varpi"] = "ϖ",
        ["varrho"] = "ϱ",
        ["varsigma"] = "ς",
        ["varphi"] = "\u03C6", // GREEK SMALL LETTER PHI

        // Greek, upper case.
        ["Gamma"] = "Γ",
        ["Delta"] = "Δ",
        ["Theta"] = "Θ",
        ["Lambda"] = "Λ",
        ["Xi"] = "Ξ",
        ["Pi"] = "Π",
        ["Sigma"] = "Σ",
        ["Upsilon"] = "Υ",
        ["Phi"] = "Φ",
        ["Psi"] = "Ψ",
        ["Omega"] = "Ω",
        ["varGamma"] = "Γ",
        ["varDelta"] = "Δ",
        ["varTheta"] = "Θ",
        ["varLambda"] = "Λ",
        ["varXi"] = "Ξ",
        ["varPi"] = "Π",
        ["varSigma"] = "Σ",
        ["varUpsilon"] = "Υ",
        ["varPhi"] = "Φ",
        ["varPsi"] = "Ψ",
        ["varOmega"] = "Ω",

        // Binary operators.
        ["pm"] = "±",
        ["mp"] = "∓",
        ["times"] = "×",
        ["div"] = "÷",
        ["cdot"] = "\u22C5", // DOT OPERATOR
        ["ast"] = "\u2217", // ASTERISK OPERATOR
        ["circ"] = "∘",
        ["bullet"] = "•",
        ["oplus"] = "⊕",
        ["ominus"] = "⊖",
        ["otimes"] = "⊗",
        ["cap"] = "∩",
        ["cup"] = "∪",
        ["wedge"] = "∧",
        ["land"] = "∧",
        ["vee"] = "∨",
        ["lor"] = "∨",
        ["neg"] = "¬",
        ["lnot"] = "¬",
        ["setminus"] = "\u2216", // SET MINUS
        ["amalg"] = "⨿",
        ["bigtriangledown"] = "▽",
        ["bigtriangleup"] = "△",
        ["dagger"] = "†",
        ["ddagger"] = "‡",
        ["odot"] = "⊙",
        ["oslash"] = "⊘",
        ["sqcap"] = "⊓",
        ["sqcup"] = "⊔",
        ["star"] = "⋆",
        ["triangleleft"] = "◁",
        ["triangleright"] = "▷",
        ["uplus"] = "⊎",
        ["wr"] = "≀",
        ["diamond"] = "⋄",
        ["bigcirc"] = "◯",

        // AMS binary operators.
        ["barwedge"] = "⊼",
        ["boxdot"] = "⊡",
        ["boxminus"] = "⊟",
        ["boxplus"] = "⊞",
        ["boxtimes"] = "⊠",
        ["Cap"] = "⋒",
        ["centerdot"] = "\u00B7", // MIDDLE DOT
        ["circledast"] = "⊛",
        ["circledcirc"] = "⊚",
        ["circleddash"] = "⊝",
        ["Cup"] = "⋓",
        ["curlyvee"] = "⋎",
        ["curlywedge"] = "⋏",
        ["divideontimes"] = "⋇",
        ["dotplus"] = "∔",
        ["doublebarwedge"] = "⩞",
        ["doublecap"] = "⋒",
        ["doublecup"] = "⋓",
        ["gtrdot"] = "⋗",
        ["intercal"] = "⊺",
        ["leftthreetimes"] = "⋋",
        ["lessdot"] = "⋖",
        ["ltimes"] = "⋉",
        ["rightthreetimes"] = "⋌",
        ["rtimes"] = "⋊",
        ["veebar"] = "⊻",

        // Relations.
        ["leq"] = "≤",
        ["le"] = "≤",
        ["geq"] = "≥",
        ["ge"] = "≥",
        ["neq"] = "≠",
        ["ne"] = "≠",
        ["approx"] = "≈",
        ["equiv"] = "≡",
        ["sim"] = "∼",
        ["simeq"] = "≃",
        ["cong"] = "≅",
        ["propto"] = "∝",
        ["ll"] = "≪",
        ["gg"] = "≫",
        ["subset"] = "⊂",
        ["subseteq"] = "⊆",
        ["supset"] = "⊃",
        ["supseteq"] = "⊇",
        ["in"] = "∈",
        ["notin"] = "∉",
        ["ni"] = "∋",
        ["perp"] = "\u27C2", // PERPENDICULAR
        ["parallel"] = "∥",
        ["mid"] = "\u2223", // DIVIDES
        ["asymp"] = "≍",
        ["bowtie"] = "⋈",
        ["Join"] = "\u22C8", // BOWTIE
        ["dashv"] = "⊣",
        ["doteq"] = "≐",
        ["frown"] = "⌢",
        ["smile"] = "⌣",
        ["models"] = "⊧",
        ["prec"] = "≺",
        ["preceq"] = "⪯",
        ["succ"] = "≻",
        ["succeq"] = "⪰",
        ["sqsubseteq"] = "⊑",
        ["sqsupseteq"] = "⊒",
        ["vdash"] = "⊢",
        ["owns"] = "∋",

        // AMS relations.
        ["approxeq"] = "≊",
        ["backepsilon"] = "϶",
        ["backsim"] = "∽",
        ["backsimeq"] = "⋍",
        ["because"] = "∵",
        ["between"] = "≬",
        ["blacktriangleleft"] = "◀",
        ["blacktriangleright"] = "▶",
        ["Bumpeq"] = "≎",
        ["bumpeq"] = "≏",
        ["circeq"] = "≗",
        ["circlearrowleft"] = "↺",
        ["circlearrowright"] = "↻",
        ["curlyeqprec"] = "⋞",
        ["curlyeqsucc"] = "⋟",
        ["curvearrowleft"] = "↶",
        ["curvearrowright"] = "↷",
        ["dashrightarrow"] = "\u290F", // RIGHTWARDS TRIPLE DASH ARROW
        ["dashleftarrow"] = "\u290E", // LEFTWARDS TRIPLE DASH ARROW
        ["dasharrow"] = "\u290F", // RIGHTWARDS TRIPLE DASH ARROW
        ["Doteq"] = "≑",
        ["doteqdot"] = "≑",
        ["downdownarrows"] = "⇊",
        ["downharpoonleft"] = "⇃",
        ["downharpoonright"] = "⇂",
        ["eqcirc"] = "≖",
        ["eqsim"] = "≂",
        ["eqslantgtr"] = "⪖",
        ["eqslantless"] = "⪕",
        ["fallingdotseq"] = "≒",
        ["geqq"] = "≧",
        ["geqslant"] = "⩾",
        ["ggg"] = "⋙",
        ["gggtr"] = "⋙",
        ["gnapprox"] = "⪊",
        ["gneq"] = "⪈",
        ["gneqq"] = "≩",
        ["gnsim"] = "⋧",
        ["gtrapprox"] = "⪆",
        ["gtreqless"] = "⋛",
        ["gtreqqless"] = "⪌",
        ["gtrless"] = "≷",
        ["gtrsim"] = "≳",
        ["leftarrowtail"] = "↢",
        ["leftleftarrows"] = "⇇",
        ["leftrightarrows"] = "⇆",
        ["leftrightharpoons"] = "⇋",
        ["leftrightsquigarrow"] = "↭",
        ["leqq"] = "≦",
        ["leqslant"] = "⩽",
        ["lessapprox"] = "⪅",
        ["lesseqgtr"] = "⋚",
        ["lesseqqgtr"] = "⪋",
        ["lessgtr"] = "≶",
        ["lesssim"] = "≲",
        ["Lleftarrow"] = "⇚",
        ["lll"] = "⋘",
        ["llless"] = "⋘",
        ["lnapprox"] = "⪉",
        ["lneq"] = "⪇",
        ["lneqq"] = "≨",
        ["lnsim"] = "⋦",
        ["looparrowleft"] = "↫",
        ["looparrowright"] = "↬",
        ["Lsh"] = "↰",
        ["multimap"] = "⊸",
        ["ncong"] = "≇",
        ["ngeq"] = "≱",
        ["ngtr"] = "≯",
        ["nLeftarrow"] = "⇍",
        ["nleftarrow"] = "↚",
        ["nLeftrightarrow"] = "⇎",
        ["nleftrightarrow"] = "↮",
        ["nleq"] = "≰",
        ["nless"] = "≮",
        ["nmid"] = "∤",
        ["nparallel"] = "∦",
        ["nprec"] = "⊀",
        ["nRightarrow"] = "⇏",
        ["nrightarrow"] = "↛",
        ["nsim"] = "≁",
        ["nsubseteq"] = "⊈",
        ["nsucc"] = "⊁",
        ["nsupseteq"] = "⊉",
        ["ntriangleleft"] = "⋪",
        ["ntrianglelefteq"] = "⋬",
        ["ntriangleright"] = "⋫",
        ["ntrianglerighteq"] = "⋭",
        ["nVDash"] = "⊯",
        ["nVdash"] = "⊮",
        ["nvDash"] = "⊭",
        ["nvdash"] = "⊬",
        ["pitchfork"] = "⋔",
        ["precapprox"] = "⪷",
        ["preccurlyeq"] = "≼",
        ["precnapprox"] = "⪹",
        ["precneqq"] = "⪵",
        ["precnsim"] = "⋨",
        ["precsim"] = "≾",
        ["restriction"] = "↾",
        ["rightarrowtail"] = "↣",
        ["rightleftarrows"] = "⇄",
        ["rightleftharpoons"] = "⇌",
        ["rightrightarrows"] = "⇉",
        ["rightsquigarrow"] = "⇝",
        ["leadsto"] = "⇝",
        ["risingdotseq"] = "≓",
        ["Rrightarrow"] = "⇛",
        ["Rsh"] = "↱",
        ["sqsubset"] = "⊏",
        ["sqsupset"] = "⊐",
        ["Subset"] = "⋐",
        ["subseteqq"] = "⫅",
        ["subsetneq"] = "⊊",
        ["subsetneqq"] = "⫋",
        ["succapprox"] = "⪸",
        ["succcurlyeq"] = "≽",
        ["succnapprox"] = "⪺",
        ["succneqq"] = "⪶",
        ["succnsim"] = "⋩",
        ["succsim"] = "≿",
        ["Supset"] = "⋑",
        ["supseteqq"] = "⫆",
        ["supsetneq"] = "⊋",
        ["supsetneqq"] = "⫌",
        ["therefore"] = "∴",
        ["trianglelefteq"] = "⊴",
        ["triangleq"] = "≜",
        ["trianglerighteq"] = "⊵",
        ["twoheadleftarrow"] = "↞",
        ["twoheadrightarrow"] = "↠",
        ["upharpoonleft"] = "↿",
        ["upharpoonright"] = "↾",
        ["upuparrows"] = "⇈",
        ["vartriangle"] = "▵",
        ["vartriangleleft"] = "⊲",
        ["vartriangleright"] = "⊳",
        ["Vdash"] = "⊩",
        ["vDash"] = "⊨",
        ["Vvdash"] = "⊪",

        // Arrows.
        ["to"] = "→",
        ["rightarrow"] = "→",
        ["leftarrow"] = "←",
        ["gets"] = "←",
        ["Rightarrow"] = "⇒",
        ["Leftarrow"] = "⇐",
        ["Leftrightarrow"] = "⇔",
        ["leftrightarrow"] = "↔",
        ["longrightarrow"] = "⟶",
        ["longleftarrow"] = "⟵",
        ["Longrightarrow"] = "⟹",
        ["Longleftrightarrow"] = "⟺",
        ["mapsto"] = "↦",
        ["implies"] = "⟹",
        ["iff"] = "⟺",
        ["uparrow"] = "↑",
        ["downarrow"] = "↓",
        ["hookleftarrow"] = "↩",
        ["hookrightarrow"] = "↪",
        ["leftharpoondown"] = "↽",
        ["leftharpoonup"] = "↼",
        ["rightharpoondown"] = "⇁",
        ["rightharpoonup"] = "⇀",
        ["Longleftarrow"] = "⟸",
        ["longleftrightarrow"] = "⟷",
        ["longmapsto"] = "⟼",
        ["nearrow"] = "↗",
        ["nwarrow"] = "↖",
        ["searrow"] = "↘",
        ["swarrow"] = "↙",
        ["Uparrow"] = "⇑",
        ["Downarrow"] = "⇓",
        ["updownarrow"] = "↕",
        ["Updownarrow"] = "⇕",
        ["impliedby"] = "⟸",

        // Miscellaneous symbols.
        ["infty"] = "∞",
        ["partial"] = "∂",
        ["nabla"] = "∇",
        ["forall"] = "∀",
        ["exists"] = "∃",
        ["emptyset"] = "\u2205", // EMPTY SET
        ["varnothing"] = "\u2205", // EMPTY SET
        ["hbar"] = "ℏ",
        ["ell"] = "ℓ",
        ["Re"] = "ℜ",
        ["Im"] = "ℑ",
        ["aleph"] = "ℵ",
        ["angle"] = "∠",
        ["prime"] = "′",
        ["dots"] = "…",
        ["ldots"] = "…",
        ["cdots"] = "⋯",
        ["vdots"] = "⋮",
        ["ddots"] = "⋱",
        ["clubsuit"] = "♣",
        ["diamondsuit"] = "♢",
        ["heartsuit"] = "♡",
        ["spadesuit"] = "♠",
        ["flat"] = "♭",
        ["natural"] = "♮",
        ["sharp"] = "♯",
        ["wp"] = "℘",
        ["surd"] = "√",
        ["triangle"] = "△",
        ["imath"] = "\u0131", // LATIN SMALL LETTER DOTLESS I
        ["jmath"] = "\u0237", // LATIN SMALL LETTER DOTLESS J
        ["mathdollar"] = "$",
        ["mathparagraph"] = "¶",
        ["mathsection"] = "§",
        ["mathsterling"] = "£",
        ["mathellipsis"] = "…",
        ["cdotp"] = "\u00B7", // MIDDLE DOT
        ["colon"] = ":",
        ["dotsb"] = "⋯",
        ["dotsi"] = "⋯",
        ["dotsm"] = "⋯",
        ["dotsc"] = "…",
        ["dotso"] = "…",

        // AMS miscellaneous symbols.
        ["backprime"] = "\u2035", // REVERSED PRIME
        ["Bbbk"] = "\U0001D55C", // MATHEMATICAL DOUBLE-STRUCK SMALL K
        ["beth"] = "ℶ",
        ["bigstar"] = "★",
        ["blacklozenge"] = "⧫",
        ["blacksquare"] = "■",
        ["blacktriangle"] = "▴",
        ["blacktriangledown"] = "▾",
        ["checkmark"] = "✓",
        ["circledR"] = "®",
        ["circledS"] = "Ⓢ",
        ["complement"] = "\u2201", // COMPLEMENT
        ["daleth"] = "ℸ",
        ["diagdown"] = "\u27CD", // MATHEMATICAL FALLING DIAGONAL
        ["diagup"] = "\u27CB", // MATHEMATICAL RISING DIAGONAL
        ["digamma"] = "ϝ",
        ["eth"] = "ð",
        ["Finv"] = "\u2132", // TURNED CAPITAL F
        ["Game"] = "\u2141", // TURNED SANS-SERIF CAPITAL G
        ["gimel"] = "ℷ",
        ["hslash"] = "ℏ",
        ["lozenge"] = "◊",
        ["Diamond"] = "◊",
        ["maltese"] = "✠",
        ["measuredangle"] = "∡",
        ["mho"] = "℧",
        ["nexists"] = "∄",
        ["sphericalangle"] = "∢",
        ["square"] = "□",
        ["Box"] = "□",
        ["triangledown"] = "▿",
        ["varkappa"] = "ϰ",
        ["yen"] = "¥",

        // Delimiters.
        ["langle"] = "⟨",
        ["rangle"] = "⟩",
        ["lfloor"] = "⌊",
        ["rfloor"] = "⌋",
        ["lceil"] = "⌈",
        ["rceil"] = "⌉",
        ["lvert"] = "\u007C", // VERTICAL LINE
        ["rvert"] = "\u007C", // VERTICAL LINE
        ["lVert"] = "\u2016", // DOUBLE VERTICAL LINE
        ["rVert"] = "\u2016", // DOUBLE VERTICAL LINE
        ["vert"] = "\u007C", // VERTICAL LINE
        ["Vert"] = "\u2016", // DOUBLE VERTICAL LINE
        ["|"] = "\u2016", // DOUBLE VERTICAL LINE (\| is \Vert)
        ["lbrace"] = "{",
        ["rbrace"] = "}",
        ["backslash"] = "\\",

        // AMS delimiters.
        ["llcorner"] = "⌞",
        ["lrcorner"] = "⌟",
        ["ulcorner"] = "⌜",
        ["urcorner"] = "⌝",

        // Escaped ASCII characters.
        ["{"] = "{",
        ["}"] = "}",
        ["#"] = "#",
        ["%"] = "%",
        ["&"] = "&",
        ["_"] = "_",
        ["$"] = "$",
    };

    internal static readonly IReadOnlyDictionary<string, string> Nary = new Dictionary<string, string>(StringComparer.Ordinal)
    {
        ["sum"] = "∑",
        ["prod"] = "∏",
        ["coprod"] = "∐",
        ["int"] = "∫",
        ["iint"] = "∬",
        ["iiint"] = "∭",
        ["oint"] = "∮",
        ["bigcup"] = "⋃",
        ["bigcap"] = "⋂",
        ["bigoplus"] = "⨁",
        ["bigotimes"] = "⨂",
        ["bigodot"] = "⨀",
        ["bigsqcup"] = "⨆",
        ["biguplus"] = "⨄",
        ["bigvee"] = "⋁",
        ["bigwedge"] = "⋀",
        ["iiiint"] = "⨌",
    };

    // Values are combining marks, so all of them are escapes.
    internal static readonly IReadOnlyDictionary<string, string> Accents = new Dictionary<string, string>(StringComparer.Ordinal)
    {
        ["hat"] = "\u0302", // COMBINING CIRCUMFLEX ACCENT
        ["widehat"] = "\u0302", // COMBINING CIRCUMFLEX ACCENT
        ["bar"] = "\u0305", // COMBINING OVERLINE
        ["tilde"] = "\u0303", // COMBINING TILDE
        ["widetilde"] = "\u0303", // COMBINING TILDE
        ["vec"] = "\u20D7", // COMBINING RIGHT ARROW ABOVE
        ["dot"] = "\u0307", // COMBINING DOT ABOVE
        ["ddot"] = "\u0308", // COMBINING DIAERESIS
        ["acute"] = "\u0301", // COMBINING ACUTE ACCENT
        ["grave"] = "\u0300", // COMBINING GRAVE ACCENT
        ["breve"] = "\u0306", // COMBINING BREVE
        ["check"] = "\u030C", // COMBINING CARON
        ["mathring"] = "\u030A", // COMBINING RING ABOVE
        ["dddot"] = "\u20DB", // COMBINING THREE DOTS ABOVE
        ["ddddot"] = "\u20DC", // COMBINING FOUR DOTS ABOVE
    };

    internal static readonly HashSet<string> UppercaseGreek = new(StringComparer.Ordinal)
    {
        "Gamma", "Delta", "Theta", "Lambda", "Xi", "Pi", "Sigma", "Upsilon", "Phi", "Psi", "Omega",
    };

    internal static readonly HashSet<string> Functions = new(StringComparer.Ordinal)
    {
        "sin", "cos", "tan", "cot", "sec", "csc",
        "arcsin", "arccos", "arctan",
        "sinh", "cosh", "tanh",
        "log", "ln", "lg", "exp",
        "det", "dim", "ker", "deg", "gcd", "arg", "hom",
    };

    internal static readonly HashSet<string> LimitFunctions = new(StringComparer.Ordinal)
    {
        "lim", "max", "min", "sup", "inf", "liminf", "limsup", "Pr",
    };

    internal static readonly HashSet<string> DisplayEnvironments = new(StringComparer.Ordinal)
    {
        "equation", "equation*", "align", "align*", "gather", "gather*",
    };

    internal static readonly HashSet<string> Environments = new(StringComparer.Ordinal)
    {
        "array", "smallmatrix", "matrix", "pmatrix", "bmatrix", "Bmatrix", "vmatrix", "Vmatrix",
        "cases", "aligned", "gathered", "split",
        "equation", "equation*", "align", "align*", "gather", "gather*",
    };

    internal static readonly HashSet<string> Delimiters = new(StringComparer.Ordinal)
    {
        "{", "}", "langle", "rangle", "lfloor", "rfloor", "lceil", "rceil",
        "lvert", "rvert", "lVert", "rVert", "vert", "Vert", "|",
        "lbrace", "rbrace", "backslash",

        // AMS delimiters.
        "llcorner", "lrcorner", "ulcorner", "urcorner",
    };

    internal static readonly HashSet<string> Relations = new(StringComparer.Ordinal)
    {
        "xrightarrow", "xleftarrow",
        "leadsto", "dashrightarrow", "dashleftarrow", "dasharrow", "Join",
        "not",
        "leq", "le", "geq", "ge", "neq", "ne", "approx", "equiv", "sim", "simeq", "cong", "propto", "ll", "gg",
        "subset", "subseteq", "supset", "supseteq", "in", "notin", "ni", "perp", "parallel", "mid",
        "to", "rightarrow", "leftarrow", "gets", "Rightarrow", "Leftarrow", "Leftrightarrow", "leftrightarrow",
        "longrightarrow", "longleftarrow", "Longrightarrow", "Longleftrightarrow", "mapsto", "implies", "iff",
        "uparrow", "downarrow",
        "asymp", "bowtie", "dashv", "doteq", "frown", "smile",
        "models", "prec", "preceq", "succ", "succeq", "sqsubseteq",
        "sqsupseteq", "vdash", "owns", "hookleftarrow", "hookrightarrow", "leftharpoondown",
        "leftharpoonup", "rightharpoondown", "rightharpoonup", "Longleftarrow", "longleftrightarrow", "longmapsto",
        "nearrow", "nwarrow", "searrow", "swarrow", "Uparrow", "Downarrow",
        "updownarrow", "Updownarrow", "impliedby",

        // AMS relations.
        "approxeq", "backepsilon", "backsim", "backsimeq", "because", "between",
        "blacktriangleleft", "blacktriangleright", "Bumpeq", "bumpeq", "circeq", "circlearrowleft",
        "circlearrowright", "curlyeqprec", "curlyeqsucc", "curvearrowleft", "curvearrowright", "Doteq",
        "doteqdot", "downdownarrows", "downharpoonleft", "downharpoonright", "eqcirc", "eqsim",
        "eqslantgtr", "eqslantless", "fallingdotseq", "geqq", "geqslant", "ggg",
        "gggtr", "gnapprox", "gneq", "gneqq", "gnsim", "gtrapprox",
        "gtreqless", "gtreqqless", "gtrless", "gtrsim", "leftarrowtail", "leftleftarrows",
        "leftrightarrows", "leftrightharpoons", "leftrightsquigarrow", "leqq", "leqslant", "lessapprox",
        "lesseqgtr", "lesseqqgtr", "lessgtr", "lesssim", "Lleftarrow", "lll",
        "llless", "lnapprox", "lneq", "lneqq", "lnsim", "looparrowleft",
        "looparrowright", "Lsh", "multimap", "ncong", "ngeq", "ngtr",
        "nLeftarrow", "nleftarrow", "nLeftrightarrow", "nleftrightarrow", "nleq", "nless",
        "nmid", "nparallel", "nprec", "nRightarrow", "nrightarrow", "nsim",
        "nsubseteq", "nsucc", "nsupseteq", "ntriangleleft", "ntrianglelefteq", "ntriangleright",
        "ntrianglerighteq", "nVDash", "nVdash", "nvDash", "nvdash", "pitchfork",
        "precapprox", "preccurlyeq", "precnapprox", "precneqq", "precnsim", "precsim",
        "restriction", "rightarrowtail", "rightleftarrows", "rightleftharpoons", "rightrightarrows", "rightsquigarrow",
        "risingdotseq", "Rrightarrow", "Rsh", "sqsubset", "sqsupset", "Subset",
        "subseteqq", "subsetneq", "subsetneqq", "succapprox", "succcurlyeq", "succnapprox",
        "succneqq", "succnsim", "succsim", "Supset", "supseteqq", "supsetneq",
        "supsetneqq", "therefore", "trianglelefteq", "triangleq", "trianglerighteq", "twoheadleftarrow",
        "twoheadrightarrow", "upharpoonleft", "upharpoonright", "upuparrows", "vartriangle", "vartriangleleft",
        "vartriangleright", "Vdash", "vDash", "Vvdash",
    };

    // Relation and arrow characters typed directly instead of as commands; like the commands in Relations,
    // they end the operand of an n-ary operator.
    internal static readonly HashSet<char> RelationCharacters =
    [
        '\u290E', // LEFTWARDS TRIPLE DASH ARROW
        '\u290F', // RIGHTWARDS TRIPLE DASH ARROW
        '≤', '≥', '≠', '≈', '≡',
        '\u223C', // TILDE OPERATOR
        '≃', '≅', '∝', '≪', '≫',
        '⊂', '⊆', '⊃', '⊇', '∈', '∉', '∋',
        '\u27C2', // PERPENDICULAR
        '∥',
        '\u2223', // DIVIDES
        '→', '←', '⇒', '⇐', '⇔', '↔', '⟶', '⟵', '⟹', '⟺', '↦', '↑', '↓',
        '≍', '⋈', '⊣', '≐', '⌢', '⌣', '⊧', '≺', '⪯', '≻',
        '⪰', '⊑', '⊒', '⊢', '↩', '↪', '↽', '↼', '⇁', '⇀',
        '⟸', '⟷', '⟼', '↗', '↖', '↘', '↙', '⇑', '⇓', '↕',
        '⇕',

        // AMS relations.
        '≊', '϶', '∽', '⋍', '∵', '≬', '◀', '▶', '≎', '≏', '≗', '↺',
        '↻', '⋞', '⋟', '↶', '↷', '≑', '⇊', '⇃', '⇂', '≖', '≂', '⪖',
        '⪕', '≒', '≧', '⩾', '⋙', '⪊', '⪈', '≩', '⋧', '⪆', '⋛', '⪌',
        '≷', '≳', '↢', '⇇', '⇆', '⇋', '↭', '≦', '⩽', '⪅', '⋚', '⪋',
        '≶', '≲', '⇚', '⋘', '⪉', '⪇', '≨', '⋦', '↫', '↬', '↰', '⊸',
        '≇', '≱', '≯', '⇍', '↚', '⇎', '↮', '≰', '≮', '∤', '∦', '⊀',
        '⇏', '↛', '≁', '⊈', '⊁', '⊉', '⋪', '⋬', '⋫', '⋭', '⊯', '⊮',
        '⊭', '⊬', '⋔', '⪷', '≼', '⪹', '⪵', '⋨', '≾', '↾', '↣', '⇄',
        '⇌', '⇉', '⇝', '≓', '⇛', '↱', '⊏', '⊐', '⋐', '⫅', '⊊', '⫋',
        '⪸', '≽', '⪺', '⪶', '⋩', '≿', '⋑', '⫆', '⊋', '⫌', '∴', '⊴',
        '≜', '⊵', '↞', '↠', '↿', '⇈', '▵', '⊲', '⊳', '⊩', '⊨', '⊪',
    ];

    // Delimiters written as a single ASCII character (after \left, \right, \middle or \big...).
    internal static readonly HashSet<char> SimpleDelimiters =
    [
        '(', ')', '[', ']', '/',
        '\u007C', // VERTICAL LINE
    ];

    internal static readonly Dictionary<string, string> AutoBracePairs = new(StringComparer.Ordinal)
    {
        ["("] = ")", ["["] = "]", [@"\{"] = @"\}", [@"\lbrace"] = @"\rbrace",
        ["<"] = ">", [@"\langle"] = @"\rangle", [@"\|"] = @"\|", [@"\Vert"] = @"\Vert",
        ["|"] = "|", [@"\vert"] = @"\vert",
    };

    internal static readonly Dictionary<string, string> NamedAutoBraces = new(StringComparer.Ordinal)
    {
        ["pab"] = "(", ["bab"] = "[", ["Bab"] = @"\lbrace",
        ["vab"] = @"\vert", ["aab"] = @"\langle", ["Vab"] = @"\Vert",
    };

    internal static readonly HashSet<string> AutoBraceSizes = new(StringComparer.Ordinal)
    {
        "big", "Big", "bigg", "Bigg", "biggg", "Biggg",
    };

    internal static readonly HashSet<string> SizedDelimiterCommands = new(StringComparer.Ordinal)
    {
        "big", "bigl", "bigr", "bigm",
        "Big", "Bigl", "Bigr", "Bigm",
        "bigg", "biggl", "biggr", "biggm",
        "Bigg", "Biggl", "Biggr", "Biggm",
    };
}
