# Lessons

Record, one line each, problems that could have been prevented by the spec.
Once 2–3 issues of the same kind accumulate, propose a template update to the human (never apply it automatically).

<!-- Format: - YYYY-MM-DD [Task ID] description -->

- 
- 2026-12-09 [20261209-latex-to-omml] Codex's workspace-write sandbox could not run `dotnet format`/`dotnet test` (SDK cache access) or the VSTO MSBuild build (certificate store), so its validation was incomplete; Claude had to run all of section 8.
- 2026-12-09 [20261209-latex-to-omml] Spec named the ribbon anchor only as "after the Symbols group"; Codex guessed a non-existent idMso (`GroupSymbols`). Specs should give exact Office idMso values (verified with `CommandBars.GetLabelMso`).
- 2026-12-09 [20261209-latex-to-omml] Two OMML mappings in the Approved spec were schema-valid but rendered wrongly in Word (`m:aln` for eqArr alignment; `m:eqArr` nested in `m:d` for `cases`), and the tests passed because they mirrored the spec. Mappings for Office formats should be checked by rendering a sample in the real application (or copying what the application itself writes) before approval.
- 2026-12-09 [20261209-latex-to-omml] The development machine's Word rendered math incorrectly (no stretchy delimiters, no placeholders) and rewrote inserted XML, which led to one wrong diagnosis and an unnecessary spec amendment rationale. Before trusting rendering checks, confirm the Word installation renders a Word-built reference equation correctly (or check on a second machine).
- 2026-12-09 20261209-latex-symbols-tables: Claude's file-writing tools turned \uXXXX escapes into literal characters and the review only looked at the rendered text; when a spec asks for escapes, check the bytes (e.g. grep for the escape sequence) instead of reading the file.
- 2026-12-09 20261209-release-packaging: the install path was only tested with locally built files; downloaded files carry the mark of the web, which changes Office's trust decision. Test installers with a package that went through the real download path (or carries Zone.Identifier).
- 2026-12-10 [20261210-exact-commands] The pre-spec Word check inserted the OMML with InsertXML only, so it missed that the add-in's paragraph restore (re-applying the style) removes `w:i` from text runs; `\textit` had to be dropped after the manual check. Render checks for run-level Word formatting should repeat the add-in's insertion steps, not just InsertXML.
- 2026-12-10 20261210-color: Codex stopped twice on contradictions in the Approved spec (`\middle` listed as a scope end while A8 needed colour across it; an exact-XML equivalence rule that ignored number-run merging). Before approval, check every acceptance example against the scope/equivalence rules it relies on.
- 2026-12-10 20261210-caret-math: A21 expected conversion in a table cell while 3.3 required the existing plain-text check, which rejects tables; read the existing checks a spec relies on before writing acceptance criteria.
- 2026-12-10 20261210-table-cells: The pre-spec probe covered end-of-cell marks but not end-of-row marks, where Word reports a table position with no cell and `Cells[1]` throws; whole-row selections would have shown an unexpected error. When a spec relies on Word position queries near tables, list cell, row and table end positions among the probed cases.
- 2026-12-11 20261211-optional-arguments: The spec made a previously rejected definition valid but kept "existing tests unchanged"; an existing test asserted that rejection, so Codex had to stop. When a spec turns an error into accepted input, grep the existing tests for that input and say which test lines may change.
