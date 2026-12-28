# Decisions: 20261228-tag-escapes

- [Codex] Stored tag content as XML runs and reused `LiteralAmpersand` for boxing (preserves the existing boxing pass).
- [Codex] Tracked escaped math symbols with source-position annotations (reports the correct offending escape without rescanning source text).
- [Codex] Separated tag math parsing, parenthesis stripping, and number serialization into helpers (keeps the existing math parser and reconversion guard intact).
- [Codex] Shared normal-text escaping between `\text` and tags (ensures consistent read-back).
- [Codex] Used hand-built OMML fixtures for Word and legacy cases (independently verifies compatibility).
