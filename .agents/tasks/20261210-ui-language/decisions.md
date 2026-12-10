# Decisions

- [Codex] `UiStrings` is an abstract class with private sealed `Japanese` and `English` implementations; a missing text does not compile.
- [Codex] The language is chosen once per session through `Lazy<UiStrings>`; any exception while reading Office's UI language gives English.
- [Codex] Parameters are inserted with `string.Format` and `{0}` in the table texts.
- [Claude] The caption "CorrectEqn", the ribbon group label "LaTeX" and the " → " separator are the same in both languages, so they stay literals instead of table entries.
- [Claude] The English README quotes UI text in bold or English quotation marks instead of 「」.
