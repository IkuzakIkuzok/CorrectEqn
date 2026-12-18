# Decisions: 20261218-latex-editor

- [Codex] The editor window and its text box are private types nested in `LatexEditorCommand`; `EquationLabelView`'s `WordWindow` is left as is and a private copy is used.
- [Codex] Layout: the text box docks to fill, above a right-to-left button panel docked at the bottom; the minimum size is computed from the button row's preferred size.
- [Codex] `ConvertOrPaste` returns true right after `EndRecord`; every other path, including the catch blocks, falls through to `return false`.
- [Codex] Brace tests are theories with inline data, with extra cases for a selection after a non-backslash, an overflowing selection length and a full-width brace.
