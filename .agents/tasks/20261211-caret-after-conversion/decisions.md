# Decisions: 20261211-caret-after-conversion

- [Claude] Implemented directly instead of through Codex (Word behavior checked by experiments E1-E7).
- [Claude] The inserted content is kept as a Word Range right after InsertXML, from the story-length change read afresh from the range's story (a kept story Range shrinks when the last paragraph is replaced: M3 error); the caret is placed from the last OMath in it after the numbers are updated.
- [Claude] Inline vs display is taken from the conversion (m:oMathPara present), not from OMath.Type: Word reports an inline equation alone in its paragraph as display, and the user continues the sentence after `$x$` there (found in M3).
- [Claude] A caret placement failure goes through the existing failure path (rollback of the whole conversion), so no partial result is left.
