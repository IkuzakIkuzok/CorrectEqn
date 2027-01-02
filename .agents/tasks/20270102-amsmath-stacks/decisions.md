# Decisions for 20270102-amsmath-stacks

- [Codex] Reused the existing matrix style and row formatting logic to keep stack behavior consistent.
- [Codex] Parsed braced stacks as math groups and bounded unbraced arguments to one token, preserving comment handling and argument boundaries.
- [Codex] Added `LatexParser.Spaces.cs` with a culture-invariant regex and exact decimal-width comparisons to avoid rounding errors at ties.
- [Codex] Added `AmsmathStackTests` and extended existing writer and editor test classes to reuse their established assertions.
