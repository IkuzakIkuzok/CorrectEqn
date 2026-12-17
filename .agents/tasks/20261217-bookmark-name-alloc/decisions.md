# Decisions

- [Claude] Hexadecimal digits are written and read with a lookup string (`HexDigits`), lower case as `ToString("x4")`.
- [Claude] Each encoded piece is checked against the room left in the builder before it is appended (`TryAppendEncoded`, `TryAppendEscape`).
- [Claude] The reference implementations live in a new test file, `BookmarkNameReferenceTests.cs`; its fixed labels use `DisableDiscoveryEnumeration` because they contain unpaired surrogates.
