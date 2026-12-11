# Decisions

- [Codex] Find the closing token with a pre-scan, then parse the content in place with a parser-level limit (restored in finally) so that the closing token looks like the end of input.
- [Codex] Changing the limit invalidates the cached peeked token.
- [Codex] Content that needs tokens past the closing delimiter reports the error at the closing delimiter (for example \ab(\frac{a}) gives MissingArgument \frac at the ")").
- [Codex] Private tables AutoBracePairs, NamedAutoBraces and AutoBraceSizes in LatexSymbols.
- [Claude] Renamed the delimiter-character and content-end parameters of ParseAutoBrace / BoundedAutoBrace so that "end" always means a position.
