# LaTeX kernel and amsmath symbol table

Generated on 2026-12-10. Candidates are the symbol commands of TeX Live 2024's `base/fontmath.ltx` (LaTeX kernel) and
`amsmath/amsmath.sty` that CorrectEqn did not support. Code points follow `unicode-math/unicode-math-table.tex`
(or unicode-math's compatibility definitions, as noted). Where Word stores a mathematical alphanumeric character as
the plain letter (checked in Word on 2026-12-10), the plain letter is used.

Classes: rel = relation, bin = binary operator, ord = ordinary symbol, ord-italic = ordinary letter without the
upright style (unlike `\Gamma`), nary = large operator, delim = delimiter, accent = accent (combining character).

| Command | Code point | Character | Class | Source |
|---|---|---|---|---|
| `\asymp` | U+224D | ≍ | rel | fontmath |
| `\bowtie` | U+22C8 | ⋈ | rel | fontmath |
| `\dashv` | U+22A3 | ⊣ | rel | fontmath |
| `\doteq` | U+2250 | ≐ | rel | fontmath |
| `\frown` | U+2322 | ⌢ | rel | fontmath |
| `\smile` | U+2323 | ⌣ | rel | fontmath |
| `\models` | U+22A7 | ⊧ | rel | fontmath |
| `\prec` | U+227A | ≺ | rel | fontmath |
| `\preceq` | U+2AAF | ⪯ | rel | fontmath |
| `\succ` | U+227B | ≻ | rel | fontmath |
| `\succeq` | U+2AB0 | ⪰ | rel | fontmath |
| `\sqsubseteq` | U+2291 | ⊑ | rel | fontmath |
| `\sqsupseteq` | U+2292 | ⊒ | rel | fontmath |
| `\vdash` | U+22A2 | ⊢ | rel | fontmath |
| `\owns` | U+220B | ∋ | rel | fontmath; alias of \ni |
| `\hookleftarrow` | U+21A9 | ↩ | rel | fontmath |
| `\hookrightarrow` | U+21AA | ↪ | rel | fontmath |
| `\leftharpoondown` | U+21BD | ↽ | rel | fontmath |
| `\leftharpoonup` | U+21BC | ↼ | rel | fontmath |
| `\rightharpoondown` | U+21C1 | ⇁ | rel | fontmath |
| `\rightharpoonup` | U+21C0 | ⇀ | rel | fontmath |
| `\Longleftarrow` | U+27F8 | ⟸ | rel | fontmath |
| `\longleftrightarrow` | U+27F7 | ⟷ | rel | fontmath |
| `\longmapsto` | U+27FC | ⟼ | rel | fontmath |
| `\nearrow` | U+2197 | ↗ | rel | fontmath |
| `\nwarrow` | U+2196 | ↖ | rel | fontmath |
| `\searrow` | U+2198 | ↘ | rel | fontmath |
| `\swarrow` | U+2199 | ↙ | rel | fontmath |
| `\Uparrow` | U+21D1 | ⇑ | rel | fontmath |
| `\Downarrow` | U+21D3 | ⇓ | rel | fontmath |
| `\updownarrow` | U+2195 | ↕ | rel | fontmath |
| `\Updownarrow` | U+21D5 | ⇕ | rel | fontmath |
| `\impliedby` | U+27F8 | ⟸ | rel | amsmath (as \implies: the character only) |
| `\amalg` | U+2A3F | ⨿ | bin | fontmath |
| `\bigtriangledown` | U+25BD | ▽ | bin | fontmath |
| `\bigtriangleup` | U+25B3 | △ | bin | fontmath |
| `\dagger` | U+2020 | † | bin | fontmath |
| `\ddagger` | U+2021 | ‡ | bin | fontmath |
| `\odot` | U+2299 | ⊙ | bin | fontmath |
| `\oslash` | U+2298 | ⊘ | bin | fontmath |
| `\sqcap` | U+2293 | ⊓ | bin | fontmath |
| `\sqcup` | U+2294 | ⊔ | bin | fontmath |
| `\star` | U+22C6 | ⋆ | bin | fontmath |
| `\triangleleft` | U+25C1 | ◁ | bin | fontmath |
| `\triangleright` | U+25B7 | ▷ | bin | fontmath |
| `\uplus` | U+228E | ⊎ | bin | fontmath |
| `\wr` | U+2240 | ≀ | bin | fontmath |
| `\diamond` | U+22C4 | ⋄ | bin | fontmath; unicode-math defines it as \smwhtdiamond |
| `\bigcirc` | U+25EF | ◯ | bin | fontmath; unicode-math defines it as \mdlgwhtcircle |
| `\clubsuit` | U+2663 | ♣ | ord | fontmath |
| `\diamondsuit` | U+2662 | ♢ | ord | fontmath |
| `\heartsuit` | U+2661 | ♡ | ord | fontmath |
| `\spadesuit` | U+2660 | ♠ | ord | fontmath |
| `\flat` | U+266D | ♭ | ord | fontmath |
| `\natural` | U+266E | ♮ | ord | fontmath |
| `\sharp` | U+266F | ♯ | ord | fontmath |
| `\wp` | U+2118 | ℘ | ord | fontmath |
| `\surd` | U+221A | √ | ord | fontmath |
| `\triangle` | U+25B3 | △ | ord | fontmath; unicode-math defines it as \bigtriangleup |
| `\imath` | U+0131 | ı | ord | fontmath; unicode-math U+1D6A4, which Word stores as U+0131 (checked) |
| `\jmath` | U+0237 | ȷ | ord | fontmath; unicode-math U+1D6A5, which Word stores as U+0237 (checked) |
| `\mathdollar` | U+0024 | `$` | ord | fontmath |
| `\mathparagraph` | U+00B6 | ¶ | ord | fontmath |
| `\mathsection` | U+00A7 | § | ord | fontmath |
| `\mathsterling` | U+00A3 | £ | ord | fontmath |
| `\mathellipsis` | U+2026 | … | ord | fontmath |
| `\cdotp` | U+00B7 | · | ord | fontmath (mathpunct) |
| `\colon` | U+003A | `:` | ord | fontmath/amsmath (mathpunct); unicode-math \mathcolon |
| `\dotsb` | U+22EF | ⋯ | ord | amsmath (dots for binary operators = \cdots) |
| `\dotsi` | U+22EF | ⋯ | ord | amsmath (dots with integrals = \cdots) |
| `\dotsm` | U+22EF | ⋯ | ord | amsmath (dots for multiplication = \cdots) |
| `\dotsc` | U+2026 | … | ord | amsmath (dots with commas = \ldots) |
| `\dotso` | U+2026 | … | ord | amsmath (other dots = \ldots) |
| `\varGamma` | U+0393 | Γ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varDelta` | U+0394 | Δ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varTheta` | U+0398 | Θ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varLambda` | U+039B | Λ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varXi` | U+039E | Ξ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varPi` | U+03A0 | Π | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varSigma` | U+03A3 | Σ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varUpsilon` | U+03A5 | Υ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varPhi` | U+03A6 | Φ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varPsi` | U+03A8 | Ψ | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\varOmega` | U+03A9 | Ω | ord-italic | amsmath; unicode-math math italic, which Word stores as the plain letter (checked) |
| `\bigodot` | U+2A00 | ⨀ | nary | fontmath |
| `\bigsqcup` | U+2A06 | ⨆ | nary | fontmath |
| `\biguplus` | U+2A04 | ⨄ | nary | fontmath |
| `\bigvee` | U+22C1 | ⋁ | nary | fontmath |
| `\bigwedge` | U+22C0 | ⋀ | nary | fontmath |
| `\iiiint` | U+2A0C | ⨌ | nary | amsmath |
| `\lbrace` | U+007B | `{` | delim | fontmath; alias of \{ |
| `\rbrace` | U+007D | `}` | delim | fontmath; alias of \} |
| `\backslash` | U+005C | `\` | delim | fontmath |
| `\mathring` | U+030A | ◌̊ | accent | fontmath |
| `\dddot` | U+20DB | ◌⃛ | accent | amsmath |
| `\ddddot` | U+20DC | ◌⃜ | accent | amsmath |
