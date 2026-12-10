# Decisions

- [Codex] The table stores each macro definition next to its display strings; `WithApproximations` adds only the names the user did not define, so user definitions win.
- [Codex] Reused the existing macro expansion and position mapping, so the expansion limit and error positions behave as for user macros.
- [Codex] Parameterized public-API tests cover every table row.
- [Claude] Wrote the U+2026 in the display strings as `\u2026` escapes (docs/DEVELOPMENT.md: look-alikes of ASCII `...` are escaped in lookup tables). Category 1.
