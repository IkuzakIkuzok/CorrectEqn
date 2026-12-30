# Decisions

- [Codex] Used `EndsParagraphOnly` to isolate the paragraph and section boundary checks and reuse the character range for paragraph expansion.
- [Codex] Added shared PowerShell helpers for document setup, selection, detection, refusal assertions, and temporary-file cleanup to keep the cases consistent.
- [Codex] Used value snapshots for unchanged-document assertions because live Word ranges can move during edits.
