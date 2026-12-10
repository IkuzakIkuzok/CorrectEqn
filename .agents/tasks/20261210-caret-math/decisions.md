# Decisions

- [Codex] Obstacle merging and position mapping use private helpers and tuple lists inside the add-in, keeping Word handling out of Core.
- [Codex] Locator tests are grouped into found ranges (exact indices), rejected inputs, and argument validation.
- [Claude] Renamed PascalCase deconstruction locals in FindMathAtCaret to camelCase, and wrapped the new README.md line to the file's width.
- [Claude] Run 1 stopped on a spec contradiction (A21 vs. the plain-text check rejecting tables); the human chose to keep tables unsupported (A21 now expects the 3.4 message) and to treat table support as a separate task.
- [Claude] A19 corrected with the human's approval: text typed at the end of a display equation's paragraph goes inside the equation, so that case expects the 3.4 message (or conversion if the text lands outside); the field-before case is now explicit.
