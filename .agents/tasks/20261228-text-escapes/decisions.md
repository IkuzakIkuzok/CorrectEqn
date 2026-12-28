# Decisions

- [Codex] Reused `LiteralAmpersand` and the existing boxing pass unchanged (preserves established boxing and nesting behavior).
- [Codex] Used `LatexLexer.ControlSequenceEnd` in `Text` (preserves ASCII command boundaries).
- [Codex] Extracted `NormalText` in the writer (isolates escaping and the legacy ampersand exception).
- [Codex] Used exact XML comparisons and independently constructed Word and legacy fixtures (checks observable behavior and compatibility).
