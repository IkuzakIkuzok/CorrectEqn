# Decisions
- USAGE sections, in order: where you can convert, converting, inline and display, pasting, LaTeX Editor, editing an existing equation, equation numbers, references and labels, Track Changes, macros, approximate conversion, limitations, Help, installing/updating/uninstalling. The editor paragraph is split at the editing sentences; the Japanese one-line paragraphs stay one line.
- The approximate-conversion intro is split after "User macros take precedence…" (USAGE: dialog and macros first); the rest of that paragraph opens the reference section.
- English troubleshooting: after the removed release-1.0.0 clause, "Right-click the zip…" reads "If installation still fails, right-click the zip…"; the Japanese text already gives the steps first and only loses the clause.
- README "Features" adds the ninth line of 3.1 ("ordinary Word equations"); the UI-language sentence says "the user guide opened by Help".
- `OmmlLatexWriterTests.UserGuideDescribesReplacementUnderItsHeading` checks the editing text right under its USAGE heading (blank lines skipped when joining), since it no longer follows the Ctrl+Tab sentence.
- The `m:box` sentence goes to a new DEVELOPMENT section "Spacing corrections in the output", pointing to the WORD-BEHAVIOR rows; WORD-BEHAVIOR has only probe tables there.
- `docs/OMML-COVERAGE.md` named "the README's support tables"; it now names the LaTeX reference (same rule as 3.7).
- The A3/A4 check is committed as `tools/compare-doc-content.py` so it can be rerun.
