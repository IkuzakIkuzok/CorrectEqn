# Decisions

- [Codex] Used a single-pass scanner with `LatexLexer.IsLetter` and explicit line-ending and surrogate handling to satisfy the lexical contract.
- [Codex] Used a Boolean recolouring flag set on text changes and handle creation to cover identical-text replacements.
- [Codex] Centralized range and font ownership in `SetColors`, with nested `finally` blocks for immediate exception-safe release.
