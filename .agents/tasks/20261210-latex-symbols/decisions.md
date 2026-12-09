# Decisions

- [Codex] New entries are appended within the matching existing sections of LatexSymbols.cs.
- [Codex] Tests embed an independent copy of symbols.md and check the conversion output only.
- [Claude] Review: a script decoding LatexSymbols.cs from its bytes found all 96 commands with their code points in the right tables (Characters / Nary / Accents, Relations and RelationCharacters, Delimiters), none of the ord-italic names in UppercaseGreek, the 10 excluded names absent, and the 6 required escapes present.
