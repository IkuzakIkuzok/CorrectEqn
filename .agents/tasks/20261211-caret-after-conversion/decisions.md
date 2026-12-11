# Decisions: 20261211-caret-after-conversion

- [Claude] Implemented directly instead of through Codex (Word behavior checked by experiments E1-E7).
- [Claude] The inserted content is kept as a Word Range right after InsertXML, from the story-length change; the caret is placed from the last OMath in it after the numbers are updated.
- [Claude] Inline vs display is taken from OMath.Type, the form Word actually shows, not from the LaTeX delimiters.
- [Claude] A caret placement failure goes through the existing failure path (rollback of the whole conversion), so no partial result is left.
