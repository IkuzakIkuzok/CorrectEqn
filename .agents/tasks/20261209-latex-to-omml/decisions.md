# Decisions

- [Codex] Used recursive descent with direct XML construction and lookup tables (keeps Core dependency-free).
- [Codex] Used row metadata for tags and automatic numbering (supports per-row suppression).
- [Codex] Selected `EquationInsertNew` as the ribbon icon.
- [Codex] Combined Word collections, story-range intersection checks, and selection XML inspection to detect non-text content.
- [Codex] Compared story XML before rollback (avoids undoing an unrelated user action when insertion fails without changes).
- [Claude] Ribbon group placed with insertAfterMso="GroupInsertSymbols" (Codex used "GroupSymbols", which is not a valid idMso; verified in Word via CommandBars.GetLabelMso).
- [Codex] Encapsulated insertion and rollback state in a private class to simplify conversion flow.
- [Codex] Extracted parser helpers while preserving evaluation order.
- [Codex] Cached uppercase Greek names in a shared set to avoid repeated allocations.
- [Codex] Emit alignment runs directly in the sequence parser (preserves position and prevents numeric merging).
- [Codex] Reused matrix cell parsing with a private cases-formatting helper (preserves other environments).
- [Codex] Shared equation-array construction through one private helper (keeps both creation paths consistent).
