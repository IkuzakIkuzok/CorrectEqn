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
        "matrix", "pmatrix", "bmatrix", "Bmatrix", "vmatrix", "Vmatrix",
        "cases", "aligned", "gathered", "split",
        "equation", "equation*", "align", "align*", "gather", "gather*",
    };

    internal static readonly HashSet<string> Delimiters = new(StringComparer.Ordinal)
    {
        "{", "}", "langle", "rangle", "lfloor", "rfloor", "lceil", "rceil",
        "lvert", "rvert", "lVert", "rVert", "vert", "Vert", "|",
    };

    internal static readonly HashSet<string> Relations = new(StringComparer.Ordinal)
    {
        "leq", "le", "geq", "ge", "neq", "ne", "approx", "equiv", "sim", "simeq", "cong", "propto", "ll", "gg",
        "subset", "subseteq", "supset", "supseteq", "in", "notin", "ni", "perp", "parallel", "mid",
        "to", "rightarrow", "leftarrow", "gets", "Rightarrow", "Leftarrow", "Leftrightarrow", "leftrightarrow",
        "longrightarrow", "longleftarrow", "Longrightarrow", "Longleftrightarrow", "mapsto", "implies", "iff",
        "uparrow", "downarrow",
    };

    // Relation and arrow characters typed directly instead of as commands; like the commands in Relations,
    // they end the operand of an n-ary operator.
    internal static readonly HashSet<char> RelationCharacters =
    [
        '≤', '≥', '≠', '≈', '≡',
        '\u223C', // TILDE OPERATOR
        '≃', '≅', '∝', '≪', '≫',
        '⊂', '⊆', '⊃', '⊇', '∈', '∉', '∋',
        '\u27C2', // PERPENDICULAR
        '∥',
        '\u2223', // DIVIDES
        '→', '←', '⇒', '⇐', '⇔', '↔', '⟶', '⟵', '⟹', '⟺', '↦', '↑', '↓',
    ];

    // Delimiters written as a single ASCII character (after \left, \right, \middle or \big...).
    internal static readonly HashSet<char> SimpleDelimiters =
    [
        '(', ')', '[', ']', '/',
        '\u007C', // VERTICAL LINE
    ];

    internal static readonly HashSet<string> SizedDelimiterCommands = new(StringComparer.Ordinal)
    {
        "big", "bigl", "bigr", "bigm",
        "Big", "Bigl", "Bigr", "Bigm",
        "bigg", "biggl", "biggr", "biggm",
        "Bigg", "Biggl", "Biggr", "Biggm",
    };
}
