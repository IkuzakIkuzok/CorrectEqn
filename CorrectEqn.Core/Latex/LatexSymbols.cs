using System;
using System.Collections.Generic;

namespace CorrectEqn.Core.Latex;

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
        ["hdots"] = "…",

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

    // Keep these out of Characters so OmmlLatexWriter emits the characters without requiring mathcomp.
    internal static readonly IReadOnlyDictionary<string, string> MathComp = new Dictionary<string, string>(StringComparer.Ordinal)
    {
        ["tcohm"] = "\u2126", // OHM SIGN
        ["tcmu"] = "\u00B5", // MICRO SIGN
        ["tcperthousand"] = "\u2030", // PER MILLE SIGN
        ["tcpertenthousand"] = "\u2031", // PER TEN THOUSAND SIGN
        ["tccelsius"] = "\u2103", // DEGREE CELSIUS
        ["tccentigrade"] = "\u2103",
        ["tcdegree"] = "\u00B0", // DEGREE SIGN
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
        ["Hat"] = "\u0302", // COMBINING CIRCUMFLEX ACCENT
        ["Check"] = "\u030C", // COMBINING CARON
        ["Tilde"] = "\u0303", // COMBINING TILDE
        ["Acute"] = "\u0301", // COMBINING ACUTE ACCENT
        ["Grave"] = "\u0300", // COMBINING GRAVE ACCENT
        ["Dot"] = "\u0307", // COMBINING DOT ABOVE
        ["Ddot"] = "\u0308", // COMBINING DIAERESIS
        ["Breve"] = "\u0306", // COMBINING BREVE
        ["Bar"] = "\u0305", // COMBINING OVERLINE
        ["Vec"] = "\u20D7", // COMBINING RIGHT ARROW ABOVE
    };

    internal static readonly HashSet<string> UppercaseGreek = new(StringComparer.Ordinal)
    {
        "Gamma", "Delta", "Theta", "Lambda", "Xi", "Pi", "Sigma", "Upsilon", "Phi", "Psi", "Omega",
    };

    internal static readonly HashSet<string> Functions = new(StringComparer.Ordinal)
    {
        "sin", "cos", "tan", "cot", "sec", "csc",
        "arcsin", "arccos", "arctan",
        "sinh", "cosh", "tanh", "coth",
        "log", "ln", "lg", "exp",
        "dim", "ker", "deg", "arg", "hom",
    };

    internal static readonly HashSet<string> LimitFunctions = new(StringComparer.Ordinal)
    {
        "lim", "max", "min", "sup", "inf", "liminf", "limsup", "Pr", "det", "gcd", "injlim", "projlim",
    };

    internal static string LimitFunctionName(string command) => command switch
    {
        "liminf" => "lim\u2009inf",
        "limsup" => "lim\u2009sup",
        "injlim" => "inj\u2009lim",
        "projlim" => "proj\u2009lim",
        _ => command,
    };

    internal static readonly HashSet<string> DisplayEnvironments = new(StringComparer.Ordinal)
    {
        "equation", "equation*", "align", "align*", "gather", "gather*", "alignat", "alignat*", "xalignat", "xalignat*",
    };

    internal static readonly HashSet<string> Environments = new(StringComparer.Ordinal)
    {
        "array", "smallmatrix", "subarray", "matrix", "pmatrix", "bmatrix", "Bmatrix", "vmatrix", "Vmatrix",
        "cases", "aligned", "gathered", "split", "alignedat",
        "equation", "equation*", "align", "align*", "gather", "gather*", "alignat", "alignat*", "xalignat", "xalignat*",
    };

    internal static readonly HashSet<string> Delimiters = new(StringComparer.Ordinal)
    {
        "{", "}", "langle", "rangle", "lfloor", "rfloor", "lceil", "rceil",
        "lvert", "rvert", "lVert", "rVert", "vert", "Vert", "|",
        "lbrace", "rbrace", "backslash",

        // AMS delimiters.
        "llcorner", "lrcorner", "ulcorner", "urcorner",
    };

    internal enum MathClass { Other, Bin, Rel, Open, Close, Punct }

    // Command classes are copied from the TeX math codes, not inferred from Unicode.
    internal static readonly Dictionary<string, MathClass> Classes = new(StringComparer.Ordinal)
    {
        ["amalg"] = MathClass.Bin,
        ["ast"] = MathClass.Bin,
        ["barwedge"] = MathClass.Bin,
        ["bigcirc"] = MathClass.Bin,
        ["bigtriangledown"] = MathClass.Bin,
        ["bigtriangleup"] = MathClass.Bin,
        ["boxdot"] = MathClass.Bin,
        ["boxminus"] = MathClass.Bin,
        ["boxplus"] = MathClass.Bin,
        ["boxtimes"] = MathClass.Bin,
        ["bullet"] = MathClass.Bin,
        ["Cap"] = MathClass.Bin,
        ["cap"] = MathClass.Bin,
        ["cdot"] = MathClass.Bin,
        ["centerdot"] = MathClass.Bin,
        ["circ"] = MathClass.Bin,
        ["circledast"] = MathClass.Bin,
        ["circledcirc"] = MathClass.Bin,
        ["circleddash"] = MathClass.Bin,
        ["Cup"] = MathClass.Bin,
        ["cup"] = MathClass.Bin,
        ["curlyvee"] = MathClass.Bin,
        ["curlywedge"] = MathClass.Bin,
        ["dagger"] = MathClass.Bin,
        ["ddagger"] = MathClass.Bin,
        ["diamond"] = MathClass.Bin,
        ["div"] = MathClass.Bin,
        ["divideontimes"] = MathClass.Bin,
        ["dotplus"] = MathClass.Bin,
        ["doublebarwedge"] = MathClass.Bin,
        ["doublecap"] = MathClass.Bin,
        ["doublecup"] = MathClass.Bin,
        ["gtrdot"] = MathClass.Bin,
        ["intercal"] = MathClass.Bin,
        ["land"] = MathClass.Bin,
        ["leftthreetimes"] = MathClass.Bin,
        ["lessdot"] = MathClass.Bin,
        ["lor"] = MathClass.Bin,
        ["ltimes"] = MathClass.Bin,
        ["mp"] = MathClass.Bin,
        ["odot"] = MathClass.Bin,
        ["ominus"] = MathClass.Bin,
        ["oplus"] = MathClass.Bin,
        ["oslash"] = MathClass.Bin,
        ["otimes"] = MathClass.Bin,
        ["pm"] = MathClass.Bin,
        ["rightthreetimes"] = MathClass.Bin,
        ["rtimes"] = MathClass.Bin,
        ["setminus"] = MathClass.Bin,
        ["sqcap"] = MathClass.Bin,
        ["sqcup"] = MathClass.Bin,
        ["star"] = MathClass.Bin,
        ["times"] = MathClass.Bin,
        ["triangleleft"] = MathClass.Bin,
        ["triangleright"] = MathClass.Bin,
        ["uplus"] = MathClass.Bin,
        ["vee"] = MathClass.Bin,
        ["veebar"] = MathClass.Bin,
        ["wedge"] = MathClass.Bin,
        ["wr"] = MathClass.Bin,
        ["approx"] = MathClass.Rel,
        ["approxeq"] = MathClass.Rel,
        ["asymp"] = MathClass.Rel,
        ["backepsilon"] = MathClass.Rel,
        ["backsim"] = MathClass.Rel,
        ["backsimeq"] = MathClass.Rel,
        ["because"] = MathClass.Rel,
        ["between"] = MathClass.Rel,
        ["blacktriangleleft"] = MathClass.Rel,
        ["blacktriangleright"] = MathClass.Rel,
        ["bowtie"] = MathClass.Rel,
        ["Bumpeq"] = MathClass.Rel,
        ["bumpeq"] = MathClass.Rel,
        ["circeq"] = MathClass.Rel,
        ["circlearrowleft"] = MathClass.Rel,
        ["circlearrowright"] = MathClass.Rel,
        ["cong"] = MathClass.Rel,
        ["curlyeqprec"] = MathClass.Rel,
        ["curlyeqsucc"] = MathClass.Rel,
        ["curvearrowleft"] = MathClass.Rel,
        ["curvearrowright"] = MathClass.Rel,
        ["dasharrow"] = MathClass.Rel,
        ["dashleftarrow"] = MathClass.Rel,
        ["dashrightarrow"] = MathClass.Rel,
        ["dashv"] = MathClass.Rel,
        ["Doteq"] = MathClass.Rel,
        ["doteq"] = MathClass.Rel,
        ["doteqdot"] = MathClass.Rel,
        ["Downarrow"] = MathClass.Rel,
        ["downarrow"] = MathClass.Rel,
        ["downdownarrows"] = MathClass.Rel,
        ["downharpoonleft"] = MathClass.Rel,
        ["downharpoonright"] = MathClass.Rel,
        ["eqcirc"] = MathClass.Rel,
        ["eqsim"] = MathClass.Rel,
        ["eqslantgtr"] = MathClass.Rel,
        ["eqslantless"] = MathClass.Rel,
        ["equiv"] = MathClass.Rel,
        ["fallingdotseq"] = MathClass.Rel,
        ["frown"] = MathClass.Rel,
        ["ge"] = MathClass.Rel,
        ["geq"] = MathClass.Rel,
        ["geqq"] = MathClass.Rel,
        ["geqslant"] = MathClass.Rel,
        ["gets"] = MathClass.Rel,
        ["gg"] = MathClass.Rel,
        ["ggg"] = MathClass.Rel,
        ["gggtr"] = MathClass.Rel,
        ["gnapprox"] = MathClass.Rel,
        ["gneq"] = MathClass.Rel,
        ["gneqq"] = MathClass.Rel,
        ["gnsim"] = MathClass.Rel,
        ["gtrapprox"] = MathClass.Rel,
        ["gtreqless"] = MathClass.Rel,
        ["gtreqqless"] = MathClass.Rel,
        ["gtrless"] = MathClass.Rel,
        ["gtrsim"] = MathClass.Rel,
        ["hookleftarrow"] = MathClass.Rel,
        ["hookrightarrow"] = MathClass.Rel,
        ["iff"] = MathClass.Rel,
        ["impliedby"] = MathClass.Rel,
        ["implies"] = MathClass.Rel,
        ["in"] = MathClass.Rel,
        ["Join"] = MathClass.Rel,
        ["le"] = MathClass.Rel,
        ["leadsto"] = MathClass.Rel,
        ["Leftarrow"] = MathClass.Rel,
        ["leftarrow"] = MathClass.Rel,
        ["leftarrowtail"] = MathClass.Rel,
        ["leftharpoondown"] = MathClass.Rel,
        ["leftharpoonup"] = MathClass.Rel,
        ["leftleftarrows"] = MathClass.Rel,
        ["Leftrightarrow"] = MathClass.Rel,
        ["leftrightarrow"] = MathClass.Rel,
        ["leftrightarrows"] = MathClass.Rel,
        ["leftrightharpoons"] = MathClass.Rel,
        ["leftrightsquigarrow"] = MathClass.Rel,
        ["leq"] = MathClass.Rel,
        ["leqq"] = MathClass.Rel,
        ["leqslant"] = MathClass.Rel,
        ["lessapprox"] = MathClass.Rel,
        ["lesseqgtr"] = MathClass.Rel,
        ["lesseqqgtr"] = MathClass.Rel,
        ["lessgtr"] = MathClass.Rel,
        ["lesssim"] = MathClass.Rel,
        ["ll"] = MathClass.Rel,
        ["Lleftarrow"] = MathClass.Rel,
        ["lll"] = MathClass.Rel,
        ["llless"] = MathClass.Rel,
        ["lnapprox"] = MathClass.Rel,
        ["lneq"] = MathClass.Rel,
        ["lneqq"] = MathClass.Rel,
        ["lnsim"] = MathClass.Rel,
        ["Longleftarrow"] = MathClass.Rel,
        ["longleftarrow"] = MathClass.Rel,
        ["Longleftrightarrow"] = MathClass.Rel,
        ["longleftrightarrow"] = MathClass.Rel,
        ["longmapsto"] = MathClass.Rel,
        ["Longrightarrow"] = MathClass.Rel,
        ["longrightarrow"] = MathClass.Rel,
        ["looparrowleft"] = MathClass.Rel,
        ["looparrowright"] = MathClass.Rel,
        ["Lsh"] = MathClass.Rel,
        ["mapsto"] = MathClass.Rel,
        ["mid"] = MathClass.Rel,
        ["models"] = MathClass.Rel,
        ["multimap"] = MathClass.Rel,
        ["ncong"] = MathClass.Rel,
        ["ne"] = MathClass.Rel,
        ["nearrow"] = MathClass.Rel,
        ["neq"] = MathClass.Rel,
        ["ngeq"] = MathClass.Rel,
        ["ngtr"] = MathClass.Rel,
        ["ni"] = MathClass.Rel,
        ["nLeftarrow"] = MathClass.Rel,
        ["nleftarrow"] = MathClass.Rel,
        ["nLeftrightarrow"] = MathClass.Rel,
        ["nleftrightarrow"] = MathClass.Rel,
        ["nleq"] = MathClass.Rel,
        ["nless"] = MathClass.Rel,
        ["nmid"] = MathClass.Rel,
        ["notin"] = MathClass.Rel,
        ["nparallel"] = MathClass.Rel,
        ["nprec"] = MathClass.Rel,
        ["nRightarrow"] = MathClass.Rel,
        ["nrightarrow"] = MathClass.Rel,
        ["nsim"] = MathClass.Rel,
        ["nsubseteq"] = MathClass.Rel,
        ["nsucc"] = MathClass.Rel,
        ["nsupseteq"] = MathClass.Rel,
        ["ntriangleleft"] = MathClass.Rel,
        ["ntrianglelefteq"] = MathClass.Rel,
        ["ntriangleright"] = MathClass.Rel,
        ["ntrianglerighteq"] = MathClass.Rel,
        ["nVDash"] = MathClass.Rel,
        ["nVdash"] = MathClass.Rel,
        ["nvDash"] = MathClass.Rel,
        ["nvdash"] = MathClass.Rel,
        ["nwarrow"] = MathClass.Rel,
        ["owns"] = MathClass.Rel,
        ["parallel"] = MathClass.Rel,
        ["perp"] = MathClass.Rel,
        ["pitchfork"] = MathClass.Rel,
        ["prec"] = MathClass.Rel,
        ["precapprox"] = MathClass.Rel,
        ["preccurlyeq"] = MathClass.Rel,
        ["preceq"] = MathClass.Rel,
        ["precnapprox"] = MathClass.Rel,
        ["precneqq"] = MathClass.Rel,
        ["precnsim"] = MathClass.Rel,
        ["precsim"] = MathClass.Rel,
        ["propto"] = MathClass.Rel,
        ["restriction"] = MathClass.Rel,
        ["Rightarrow"] = MathClass.Rel,
        ["rightarrow"] = MathClass.Rel,
        ["rightarrowtail"] = MathClass.Rel,
        ["rightharpoondown"] = MathClass.Rel,
        ["rightharpoonup"] = MathClass.Rel,
        ["rightleftarrows"] = MathClass.Rel,
        ["rightleftharpoons"] = MathClass.Rel,
        ["rightrightarrows"] = MathClass.Rel,
        ["rightsquigarrow"] = MathClass.Rel,
        ["risingdotseq"] = MathClass.Rel,
        ["Rrightarrow"] = MathClass.Rel,
        ["Rsh"] = MathClass.Rel,
        ["searrow"] = MathClass.Rel,
        ["sim"] = MathClass.Rel,
        ["simeq"] = MathClass.Rel,
        ["smile"] = MathClass.Rel,
        ["sqsubset"] = MathClass.Rel,
        ["sqsubseteq"] = MathClass.Rel,
        ["sqsupset"] = MathClass.Rel,
        ["sqsupseteq"] = MathClass.Rel,
        ["Subset"] = MathClass.Rel,
        ["subset"] = MathClass.Rel,
        ["subseteq"] = MathClass.Rel,
        ["subseteqq"] = MathClass.Rel,
        ["subsetneq"] = MathClass.Rel,
        ["subsetneqq"] = MathClass.Rel,
        ["succ"] = MathClass.Rel,
        ["succapprox"] = MathClass.Rel,
        ["succcurlyeq"] = MathClass.Rel,
        ["succeq"] = MathClass.Rel,
        ["succnapprox"] = MathClass.Rel,
        ["succneqq"] = MathClass.Rel,
        ["succnsim"] = MathClass.Rel,
        ["succsim"] = MathClass.Rel,
        ["Supset"] = MathClass.Rel,
        ["supset"] = MathClass.Rel,
        ["supseteq"] = MathClass.Rel,
        ["supseteqq"] = MathClass.Rel,
        ["supsetneq"] = MathClass.Rel,
        ["supsetneqq"] = MathClass.Rel,
        ["swarrow"] = MathClass.Rel,
        ["therefore"] = MathClass.Rel,
        ["to"] = MathClass.Rel,
        ["trianglelefteq"] = MathClass.Rel,
        ["triangleq"] = MathClass.Rel,
        ["trianglerighteq"] = MathClass.Rel,
        ["twoheadleftarrow"] = MathClass.Rel,
        ["twoheadrightarrow"] = MathClass.Rel,
        ["Uparrow"] = MathClass.Rel,
        ["uparrow"] = MathClass.Rel,
        ["Updownarrow"] = MathClass.Rel,
        ["updownarrow"] = MathClass.Rel,
        ["upharpoonleft"] = MathClass.Rel,
        ["upharpoonright"] = MathClass.Rel,
        ["upuparrows"] = MathClass.Rel,
        ["vartriangle"] = MathClass.Rel,
        ["vartriangleleft"] = MathClass.Rel,
        ["vartriangleright"] = MathClass.Rel,
        ["Vdash"] = MathClass.Rel,
        ["vDash"] = MathClass.Rel,
        ["vdash"] = MathClass.Rel,
        ["Vvdash"] = MathClass.Rel,
        ["langle"] = MathClass.Open,
        ["lbrace"] = MathClass.Open,
        ["lceil"] = MathClass.Open,
        ["lfloor"] = MathClass.Open,
        ["llcorner"] = MathClass.Open,
        ["lVert"] = MathClass.Open,
        ["lvert"] = MathClass.Open,
        ["ulcorner"] = MathClass.Open,
        ["lrcorner"] = MathClass.Close,
        ["rangle"] = MathClass.Close,
        ["rbrace"] = MathClass.Close,
        ["rceil"] = MathClass.Close,
        ["rfloor"] = MathClass.Close,
        ["rVert"] = MathClass.Close,
        ["rvert"] = MathClass.Close,
        ["urcorner"] = MathClass.Close,
        ["cdotp"] = MathClass.Punct,
        ["colon"] = MathClass.Punct,
        ["not"] = MathClass.Rel,
        ["xrightarrow"] = MathClass.Rel,
        ["xleftarrow"] = MathClass.Rel,
        ["bigm"] = MathClass.Rel,
        ["Bigm"] = MathClass.Rel,
        ["biggm"] = MathClass.Rel,
        ["Biggm"] = MathClass.Rel,
        ["bigl"] = MathClass.Open,
        ["Bigl"] = MathClass.Open,
        ["biggl"] = MathClass.Open,
        ["Biggl"] = MathClass.Open,
        ["{"] = MathClass.Open,
        ["bigr"] = MathClass.Close,
        ["Bigr"] = MathClass.Close,
        ["biggr"] = MathClass.Close,
        ["Biggr"] = MathClass.Close,
        ["}"] = MathClass.Close,
    };

    internal static MathClass ClassOf(string token)
    {
        if (token.StartsWith("\\", StringComparison.Ordinal))
            return Classes.TryGetValue(token.Substring(1), out var value) ? value : MathClass.Other;
        return token switch
        {
            "+" or "-" or "\u2212" or "*" => MathClass.Bin,
            "=" or "<" or ">" or ":" => MathClass.Rel,
            "," or ";" => MathClass.Punct,
            "(" or "[" => MathClass.Open,
            ")" or "]" or "!" or "?" => MathClass.Close,
            _ => token.Length == 1 && RelationCharacters.Contains(token[0]) ? MathClass.Rel : MathClass.Other,
        };
    }

    // Relation characters typed directly instead of as commands.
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
