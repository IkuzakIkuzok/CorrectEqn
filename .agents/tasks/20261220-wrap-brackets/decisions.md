# Decisions: 20261220-wrap-brackets

- [Codex] One switch expression maps `{`, `(` (with a selection) and `[` (with a selection) to their closing character, so the escape check and the wrap edit are shared.
- [Codex] New cases are `InlineData` rows on the existing `AppliesEdit` and `LeavesKeyToTextBox` theories.
