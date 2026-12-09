# Decisions

- [Codex] Used recursive descent with direct XML construction and lookup tables (keeps Core dependency-free).
- [Codex] Used row metadata for tags and automatic numbering (supports per-row suppression).
- [Codex] Selected `EquationInsertNew` as the ribbon icon.
- [Codex] Combined Word collections, story-range intersection checks, and selection XML inspection to detect non-text content.
- [Codex] Compared story XML before rollback (avoids undoing an unrelated user action when insertion fails without changes).
- [Claude] Ribbon group placed with insertAfterMso="GroupInsertSymbols" (Codex used "GroupSymbols", which is not a valid idMso; verified in Word via CommandBars.GetLabelMso).
