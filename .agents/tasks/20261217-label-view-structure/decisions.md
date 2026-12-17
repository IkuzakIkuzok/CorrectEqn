# Decisions

- [Codex] The row methods take `Word.OMath`, the type `OMathArgs.Item` returns in the installed interop assembly.
- [Codex] Row, range and label lookups return null when absent; the overlap and narrowing steps return bool.
- [Codex] `AddIfNumbered` kept the indexed row loop of `ReadRows` within the two-level nesting limit of R1. Removed by Claude after R1 was revised: `ReadRows` adds the read row with an `if` in the loop.
- [Codex] The overlap search stops at the first math object found (allowed by 3.2).
