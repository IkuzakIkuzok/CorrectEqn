# Decisions

- [Codex] Used a single throwaway parser pass to record infix positions by sequence start (avoids repeated nested scans).
- [Codex] Shared fraction construction and sizing between existing and new commands (preserves established style behavior).
- [Codex] Used a bounded, culture-invariant dimension matcher (supports the specified units and decimal separators).
- [Codex] Organized new tests into `AmsmathFractionTests`, `FractionDiagnosticTests` and `FractionWriterTests` (separates conversion, diagnostics and read-back coverage).
