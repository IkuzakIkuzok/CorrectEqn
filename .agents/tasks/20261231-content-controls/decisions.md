# Decisions

- [Codex] Shared the three insertion methods’ COM exception mapping through `HandleWordRefusals` (keeps the error-code filter in one place).
- [Codex] Centralized covered-control detection, refusal precedence and range narrowing in `NarrowToCoveredControl` (keeps insertion paths consistent).
- [Codex] Used a set of control-mark positions in `ContainsOnlyControlMarks` (checks every position in the text function).
- [Codex] Organized Word checks as ordered script blocks with shared assertions and separate documents for each variant (isolates document state and undo history).
