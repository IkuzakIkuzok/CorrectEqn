# Decisions
- [Codex] Layout is applied while rendering (cells and rows stay structural), so the round-trip search is unchanged.
- [Codex] The indentation travels in the writer's Style through nested structures.
- [Codex] Relation tokens after & are recognised with LatexLexer.ControlSequenceEnd and LatexSymbols.ClassOf.
- [Codex] EditorIndent's Unit and NewLine constants became internal and are shared.
- [Claude] Accepted: a&:=b in align* is still written a & \;{:=}\;b (the existing relation-spacing spelling; 3.3 keeps it); a later readability task may address it.
