# Decisions

- [Codex] The colour in effect is parser state saved and restored by each braced sequence; `&` resets it to the cell's entry colour, `\right` restores the colour saved at `\left`, and implicit operands (`\sum`, `\sin`) do not end the scope.
- [Codex] Colour specifications are parsed in a separate internal `LatexColor` (names, models, invariant-culture rounding).
- [Codex] Colour tests compare against the colourless conversion after removing colour and joining runs, rather than inspecting internals.
- [Codex] In approximate conversion an unsupported `\color` leaves the colour already in effect unchanged (the declaration is dropped), and an unsupported `\textcolor` leaves its content in the surrounding colour.
- [Codex] For `\textcolor` in strict conversion the argument is converted before the specification is judged, so an error inside the argument is reported before `UnsupportedColor`.
- [Claude] A19: `before $\textcolor{red}{\frac{a}{b}}\ \color{blue}\sqrt{x}+\left(y\right)$ after` in a paragraph with a user-defined style, converted by the built Core and inserted by the add-in's steps: Word keeps every run colour and the `m:ctrlPr` colours of the fraction, radical and delimiters; the PDF shows the fraction bar red and the radical sign and parentheses blue; the style and the italic " after" are kept.
