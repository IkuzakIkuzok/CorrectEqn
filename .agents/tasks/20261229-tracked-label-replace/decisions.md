# Decisions: 20261229-tracked-label-replace

- [Codex] `KeepsLabelWhileTracking` checks `oldLabels` and `TrackRevisions` first, then walks the old labels in order, so it reads Word only when needed and names the first kept label in document order.
- [Codex] `Test-TrackedLabelReplace.ps1` shares document setup, replacement assertions and snapshot helpers across L1-L14.
- [Codex] Snapshots keep the original Unicode text, so L13 and L14 tell math italic a from c; the editor messages are asserted in English (`UiStrings.UseForTests($false)`).
- [Claude] USAGE: the tracked-replacement sentence is a paragraph of its own after the editing paragraph (spec 3.3 after review round 1), not part of that paragraph.
