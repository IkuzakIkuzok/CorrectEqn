# Decisions

- [Codex] Used a parser-specific class lookup for `\And` to reuse relation correction and operand termination without changing `LatexSymbols`.
- [Codex] Recognized `\And` through the writer’s existing run normalization, which merges runs with matching formatting.
- [Codex] Grouped conversion cases into data-driven theories with source-string keys and exact XML expectations, preserving individual test discovery.
- Updated the wording assertion of `MathClassSpacingTests.ReferenceDocumentsCorrections` to "the next three paragraphs", which Q3 B changes in both references; the spec's section 4 had not listed it (reported to the human).
