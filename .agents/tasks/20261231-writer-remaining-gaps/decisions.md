# Decisions

- [Codex] Used a private font-scope enum to track inherited formatting without constructing synthetic OMML.
- [Codex] Used relation lookahead to determine when separate colour groups are necessary.
- [Codex] Recorded tagged arrays in closing order to preserve the specified error precedence.
- [Codex] Grouped round-trip cases into theories and hand-built Word forms into facts. Reused an existing identical C1 regression test.
