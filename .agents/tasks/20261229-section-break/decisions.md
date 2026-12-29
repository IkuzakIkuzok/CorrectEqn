# Decisions: 20261229-section-break

- [Codex] `TrimSectionBreak` reads the final character through `TrackedText.Slice`, which already makes the story-local `Duplicate` + `SetRange` range.
- [Codex] `TrimSectionBreak` checks for an empty range and the story type before reading the final character, to avoid needless COM reads.
- [Codex] `Test-SectionBreaks.ps1` shares document setup, state comparison, undo and reopening helpers across its cases, so the expectations stay consistent.
