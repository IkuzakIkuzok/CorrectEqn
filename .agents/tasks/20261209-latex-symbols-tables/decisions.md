# Decisions

- [Claude] Implemented directly instead of via Codex (small mechanical rewrite; Claude also ran the before/after table dump).
- [Claude] Kept the original grouping and order of entries, with section comments; escaped characters carry their Unicode name as a trailing comment.
- [Claude] Also escaped \theta (U+03B8) to pair with \vartheta (U+03D1), per the look-alike rule in spec 6.
- [Claude] Dictionaries use index initializers (`["alpha"] = "α"`); sets use target-typed `new(StringComparer.Ordinal) { ... }`.
