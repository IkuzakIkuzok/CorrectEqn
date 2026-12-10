# Decisions

- [Codex] "Inside one cell" is decided by probing the cell at the range start and at the last included position (End − 1), comparing their cell ranges, and rejecting any U+0007 in the text.
- [Codex] A1–A4 are in a new test class `TableCellPackageTests` (including nesting depths 1, 2 and 4 and whole-package preservation).
- [Codex] `TrimEndOfCellMark` runs before the macro file is loaded (the spec asks for it before anything else; the order has no visible effect).
- [Claude] A position on an end-of-row mark counts as "not in a cell" (Word reports it inside a table but `Cells` is empty and `Cells[1]` throws); such ranges are still rejected by the table check.
