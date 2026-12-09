using System.Collections.Generic;

namespace CorrectEqn.Core;

internal static class LatexSymbols
{
    internal static readonly IReadOnlyDictionary<string, string> Characters = Build(
        "alpha=α beta=β gamma=γ delta=δ epsilon=ϵ zeta=ζ eta=η theta=θ iota=ι kappa=κ lambda=λ mu=μ nu=ν xi=ξ omicron=ο pi=π rho=ρ sigma=σ tau=τ upsilon=υ phi=ϕ chi=χ psi=ψ omega=ω " +
        "varepsilon=ε vartheta=ϑ varpi=ϖ varrho=ϱ varsigma=ς varphi=φ Gamma=Γ Delta=Δ Theta=Θ Lambda=Λ Xi=Ξ Pi=Π Sigma=Σ Upsilon=Υ Phi=Φ Psi=Ψ Omega=Ω " +
        "pm=± mp=∓ times=× div=÷ cdot=⋅ ast=∗ circ=∘ bullet=• oplus=⊕ ominus=⊖ otimes=⊗ cap=∩ cup=∪ wedge=∧ land=∧ vee=∨ lor=∨ neg=¬ lnot=¬ setminus=∖ " +
        "leq=≤ le=≤ geq=≥ ge=≥ neq=≠ ne=≠ approx=≈ equiv=≡ sim=∼ simeq=≃ cong=≅ propto=∝ ll=≪ gg=≫ subset=⊂ subseteq=⊆ supset=⊃ supseteq=⊇ in=∈ notin=∉ ni=∋ perp=⟂ parallel=∥ mid=∣ " +
        "to=→ rightarrow=→ leftarrow=← gets=← Rightarrow=⇒ Leftarrow=⇐ Leftrightarrow=⇔ leftrightarrow=↔ longrightarrow=⟶ longleftarrow=⟵ Longrightarrow=⟹ Longleftrightarrow=⟺ mapsto=↦ implies=⟹ iff=⟺ uparrow=↑ downarrow=↓ " +
        "infty=∞ partial=∂ nabla=∇ forall=∀ exists=∃ emptyset=∅ varnothing=∅ hbar=ℏ ell=ℓ Re=ℜ Im=ℑ aleph=ℵ angle=∠ prime=′ dots=… ldots=… cdots=⋯ vdots=⋮ ddots=⋱ " +
        "langle=⟨ rangle=⟩ lfloor=⌊ rfloor=⌋ lceil=⌈ rceil=⌉ lvert=| rvert=| lVert=‖ rVert=‖ vert=| Vert=‖ |=‖ {={ }=} #=# %=% &=& _=_ $=$");
    internal static readonly IReadOnlyDictionary<string, string> Nary = Build(
        "sum=∑ prod=∏ coprod=∐ int=∫ iint=∬ iiint=∭ oint=∮ bigcup=⋃ bigcap=⋂ bigoplus=⨁ bigotimes=⨂");
    internal static readonly IReadOnlyDictionary<string, string> Accents = Build(
        "hat=̂ widehat=̂ bar=̅ tilde=̃ widetilde=̃ vec=⃗ dot=̇ ddot=̈ acute=́ grave=̀ breve=̆ check=̌");
    internal static readonly HashSet<string> UppercaseGreek = [.. "Gamma Delta Theta Lambda Xi Pi Sigma Upsilon Phi Psi Omega".Split(' ')];
    internal static readonly HashSet<string> Functions = [.. "sin cos tan cot sec csc arcsin arccos arctan sinh cosh tanh log ln lg exp det dim ker deg gcd arg hom".Split(' ')];
    internal static readonly HashSet<string> LimitFunctions = [.. "lim max min sup inf liminf limsup Pr".Split(' ')];
    internal static readonly HashSet<string> DisplayEnvironments = [.. "equation equation* align align* gather gather*".Split(' ')];
    internal static readonly HashSet<string> Environments = [.. "matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix cases aligned gathered split equation equation* align align* gather gather*".Split(' ')];
    internal static readonly HashSet<string> Delimiters = [.. "{ } langle rangle lfloor rfloor lceil rceil lvert rvert lVert rVert vert Vert |".Split(' ')];
    internal static readonly HashSet<string> Relations = [.. "leq le geq ge neq ne approx equiv sim simeq cong propto ll gg subset subseteq supset supseteq in notin ni perp parallel mid to rightarrow leftarrow gets Rightarrow Leftarrow Leftrightarrow leftrightarrow longrightarrow longleftarrow Longrightarrow Longleftrightarrow mapsto implies iff uparrow downarrow".Split(' ')];

    private static IReadOnlyDictionary<string, string> Build(string entries)
    {
        var result = new Dictionary<string, string>();
        foreach (var entry in entries.Split(' '))
        {
            var pair = entry.Split('=');
            result.Add(pair[0], pair[1]);
        }
        return result;
    }
}
