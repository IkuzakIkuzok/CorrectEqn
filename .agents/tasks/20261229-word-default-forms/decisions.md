# Decisions: 20261229-word-default-forms

- [Codex] Added `IsOperatorName` to find the nearest of `m:fName`, `m:sub`, `m:sup` and `m:lim` among a run's ancestors (keeps nested operator names unmapped).
- [Codex] Put the group-character defaults next to the existing bar defaults, and `m:sepChr` next to the other `m:dPr` defaults (related normalization rules stay together).
- [Codex] The test helper `WordForm` finds the operator name with its own ancestor query, not the writer's code (the helper must not share the normalization it tests).
