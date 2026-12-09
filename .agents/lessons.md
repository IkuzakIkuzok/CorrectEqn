# Lessons

Record, one line each, problems that could have been prevented by the spec.
Once 2–3 issues of the same kind accumulate, propose a template update to the human (never apply it automatically).

<!-- Format: - YYYY-MM-DD [Task ID] description -->

- 
- 2026-12-09 [20261209-latex-to-omml] Codex's workspace-write sandbox could not run `dotnet format`/`dotnet test` (SDK cache access) or the VSTO MSBuild build (certificate store), so its validation was incomplete; Claude had to run all of section 8.
- 2026-12-09 [20261209-latex-to-omml] Spec named the ribbon anchor only as "after the Symbols group"; Codex guessed a non-existent idMso (`GroupSymbols`). Specs should give exact Office idMso values (verified with `CommandBars.GetLabelMso`).
