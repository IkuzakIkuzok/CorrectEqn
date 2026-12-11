# Decisions

- [Codex] A private DefinitionReader, created per Parse call, owns the definition tokens and the input length.
- [Codex] Tuples carry the result of one definition and of the parameter specification.
- [Codex] An ExpansionOutput class owns the output text, the position map and the previous token.
- [Claude] The expansion count stays in the Expand loop (no ref parameter); ExpandCall only reads arguments and pushes the replacement.
