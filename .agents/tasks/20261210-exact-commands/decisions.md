# Decisions

- [Codex] Aliases delegate to the existing helpers (`Fraction`, `Text`, `Font`, the spacing cases), so they share the established argument rules.
- [Codex] "Decided by an inner font command" is an internal `XObject` annotation (`FontDecision`); it never reaches the output XML.
- [Codex] The lower label of `\xrightarrow[…]{…}` is copied explicitly with its annotations, because LINQ to XML's implicit copy drops them and an outer font command would then override the inner choice in the visible label only.
- [Codex] `\bmod` / `\pmod` / `\mod` / `\pod` build their runs directly; tests check that the XML equals the spec's "same as" input.
- [Claude] No existing test asserted the fixed font behaviour, so no existing test was changed.
