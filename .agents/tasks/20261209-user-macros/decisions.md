# Decisions

- [Codex] Expansion works on a token stream (iterative, no recursion); expanded tokens carry the position of the outermost call.
- [Codex] Error positions are mapped back with a per-character position array of the expanded text.
- [Codex] Token boundaries are kept by inserting a space between a control word and a following letter in the expanded text.
- [Codex] Known built-in names are found by parsing the bare command with the parser (anything but UnsupportedCommand means known), so there is no second command list to keep in step.
- [Codex] The add-in's error-context formatting is shared between conversion errors and definition-file errors.
- [Claude] Moved the definition-file handling (path, template, Notepad, loading and its messages) from LatexSelectionConverter into a new MacroFile class; the converter only calls MacroFile.TryLoad.
- [Claude] README (en/ja): added that an error in the definition file stops conversion until it is fixed.
