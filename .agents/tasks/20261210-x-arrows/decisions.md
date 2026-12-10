# Decisions

- [Codex] Extracted `OptionalArgument` from `Radical` and shared it with the arrows, so both read `[...]` by the same rules.
- [Codex] Added a dedicated test class (`ExtensibleArrowTests`) that compares the arrow content with the independent conversion of each label.
- [Claude] The lower label is converted once and the same element list is added to both the phantom and `m:lim`; LINQ to XML copies an element that already has a parent, so both copies are identical XML, as 3.2 requires.
