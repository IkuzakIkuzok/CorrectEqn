# Decisions
- [Codex] Numbering recognition lives in its own writer partial (OmmlLatexWriter.Numbering.cs).
- [Codex] Field instructions, results, run properties and bookmark ids are normalized before runs are merged (Word's stored form).
- [Codex] The old labels are re-read from the selected equation's bookmarks at replacement time, in document order.
- [Codex] One reference enumeration (EquationFields.References) serves both the removal check and the update.
- [Codex] The field-update condition moved from UpdateEquationNumbers to its caller, covering the old and the new equation.
- [Claude] A lone tagged row is written without an environment only when it has no alignment-marker run (spec 3.2 amended); the check reuses IsAlignmentRun.
