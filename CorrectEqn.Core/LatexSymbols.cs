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
        ["epsilon"] = "ϵ", // GREEK LUNATE EPSILON SYMBOL
        ["zeta"] = "ζ",
        ["eta"] = "η",
        ["theta"] = "θ", // GREEK SMALL LETTER THETA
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
        ["phi"] = "ϕ", // GREEK PHI SYMBOL
        ["chi"] = "χ",
        ["psi"] = "ψ",
        ["omega"] = "ω",

        // Greek, variants.
        ["varepsilon"] = "ε", // GREEK SMALL LETTER EPSILON
        ["vartheta"] = "ϑ", // GREEK THETA SYMBOL
        ["varpi"] = "ϖ",
        ["varrho"] = "ϱ",
        ["varsigma"] = "ς",
        ["varphi"] = "φ", // GREEK SMALL LETTER PHI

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
        ["cdot"] = "⋅", // DOT OPERATOR
        ["ast"] = "∗", // ASTERISK OPERATOR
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
        ["setminus"] = "∖", // SET MINUS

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
        ["perp"] = "⟂", // PERPENDICULAR
        ["parallel"] = "∥",
        ["mid"] = "∣", // DIVIDES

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
        ["emptyset"] = "∅", // EMPTY SET
        ["varnothing"] = "∅", // EMPTY SET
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
        ["lvert"] = "|", // VERTICAL LINE
        ["rvert"] = "|", // VERTICAL LINE
        ["lVert"] = "‖", // DOUBLE VERTICAL LINE
        ["rVert"] = "‖", // DOUBLE VERTICAL LINE
        ["vert"] = "|", // VERTICAL LINE
        ["Vert"] = "‖", // DOUBLE VERTICAL LINE
        ["|"] = "‖", // DOUBLE VERTICAL LINE (\| is \Vert)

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
        ["hat"] = "̂", // COMBINING CIRCUMFLEX ACCENT
        ["widehat"] = "̂", // COMBINING CIRCUMFLEX ACCENT
        ["bar"] = "̅", // COMBINING OVERLINE
        ["tilde"] = "̃", // COMBINING TILDE
        ["widetilde"] = "̃", // COMBINING TILDE
        ["vec"] = "⃗", // COMBINING RIGHT ARROW ABOVE
        ["dot"] = "̇", // COMBINING DOT ABOVE
        ["ddot"] = "̈", // COMBINING DIAERESIS
        ["acute"] = "́", // COMBINING ACUTE ACCENT
        ["grave"] = "̀", // COMBINING GRAVE ACCENT
        ["breve"] = "̆", // COMBINING BREVE
        ["check"] = "̌", // COMBINING CARON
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
}
