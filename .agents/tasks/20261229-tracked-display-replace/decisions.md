# Decisions
- [Codex] Used the supplied comments verbatim (preserves the approved design rationale).
- [Codex] Shared case definitions across equivalent scenarios (keeps expectations consistent).
- [Codex] Included both body and footnote paragraphs in note snapshots (detects unintended changes in either story).
- [Claude] Test-TrackedDisplayReplace.ps1 casts the reopen path to [string] for SaveAs2 and Documents.Open, as the other checks do (D8 hung without it).
