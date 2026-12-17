# Decisions

- [Codex] Each counting window is a named tuple `(int Start, int Tail)` keeping its bounds together.
- [Codex] Neighboring paragraphs of the window are reached with `Paragraph.Previous()` and `Next()`.
- [Codex] The growing search of D3 is one iterator (`NextPieces`) so that `SelectNextParagraph` keeps `First()` and `HasNextParagraphInSameContainer` keeps `FirstOrDefault()`.
- [Codex] A6 finds `next` by text, because the deleted mark after it makes the text up to the story end view-dependent.
