# Decisions

- [Codex] Used typed release contracts and dictionary-based settings serialization (independent defaults for malformed members).
- [Codex] Used unique replacement backup names with cleanup (prevents concurrent writes leaving Windows-generated files).
- [Codex] Used `WriteCodeFragment` under `obj/` (embeds the application version without changing tracked files).
- [Codex] Used a UI-thread `Control.BeginInvoke` dispatcher and UI-owned ribbon state (keeps Office calls on Word’s thread).
- [Codex] Used temporary zip fixtures and fake installer delegates (tests validation and rollback without installing anything).
- [Claude] `LatexRibbon` takes the `UpdateCommand` instead of six separate delegates (the update callbacks belong to one object; keeps the constructor short).
- [Claude] Removed the BOM Codex added to `LatexRibbon.cs`; rewrapped DEVELOPMENT.md lines to 120 columns and listed the new projects after `CorrectEqn.Core.Tests`.
- [Claude] `ReleaseClient` adds TLS 1.2 to `ServicePointManager.SecurityProtocol` unless it is SystemDefault (Word's add-in AppDomain defaulted to SSL 3/TLS 1.0, which GitHub refuses); `UpdateException` messages from requests include the innermost cause.
