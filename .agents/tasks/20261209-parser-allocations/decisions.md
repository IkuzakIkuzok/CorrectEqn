# Decisions

- [Claude] Implemented directly instead of via Codex (small change; Claude also ran the before/after corpus comparison).
- [Claude] Token cache: fields peekedIndex/peekedToken/peekedCommand filled by ReadToken(); PeekCommand() returns the cached command name (null for non-commands, "" for a lone trailing backslash, as Substring(1) gave before).
- [Claude] RelationCharacters and SimpleDelimiters hold char (all 34 relation characters are in the BMP, so token.Length == 1 lookups are equivalent to the old string.Contains).
- [Claude] LatexInputReader tables are private static readonly tuple arrays (MathDelimiters, DisplayEnvironments).
- [Claude] Left selectedText.TrimStart() (used only for the offset) as is: not one of the sites listed in the spec.
- [Claude] Fixed, in a separate commit, the escapes of 20261209-latex-symbols-tables R3 that had been written as literal characters.
