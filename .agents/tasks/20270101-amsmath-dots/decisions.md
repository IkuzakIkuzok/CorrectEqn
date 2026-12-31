# Decisions

- [Codex] Added `LatexDots.UseCentredDots` as a shared internal predicate to keep parser and writer behaviour consistent.
- [Codex] Passed the bare-argument flag through the primary readers to preserve argument boundaries without mutable parser state.
- [Codex] Applied writer spelling corrections after rendering each candidate so grouping and canonical command names determine the result.
- [Codex] Grouped acceptance tests into theories and facts, with the supplied 280-command list embedded independently in C2.
