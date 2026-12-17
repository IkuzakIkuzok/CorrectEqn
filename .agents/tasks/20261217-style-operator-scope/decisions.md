# Decisions

- [Claude] The per-style count is an `int[4]` indexed by `MathStyle`, next to the other monotonic counters in `LatexParser`.
- [Claude] The output comparison also changed inline `\frac{\displaystyle x^{\sum_i a}}{2}` (not in the spec table): it follows R1 and matches the exact `\frac{\displaystyle x^{2}}{2}` (+1 box on the numerator); covered by `InlineNumeratorKeepsItsBox`.
