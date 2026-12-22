# Decisions

- [Codex] Stored the error revision and position in a nullable named tuple (keeps the related values together).
- [Codex] Retained the stored error after the status clears (revision matching prevents stale jumps).
- [Codex] Shared `TryJumpToError()` between click and F8 (keeps the IME guard and navigation behavior identical).
- [Claude] Test-EditorWindow.ps1 W1: the expected message is built from verbatim pieces, because a doubled backslash in a regular C# string matched the pre-commit hook's UNC path pattern; the check itself is unchanged.
