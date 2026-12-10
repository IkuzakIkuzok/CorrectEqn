# Decisions

- [Codex] A definition stores its default as a nullable token list, so "no optional argument" and an empty default (`[]`) differ.
- [Codex] Definitions and calls share one bracket-reading routine (same `]` and brace-stripping rules); only the error differs.
- [Codex] New tests are in `OptionalMacroArgumentTests.cs`.
