# Decisions: 20261211-debug-log

- [Codex] Used method names for catch sites and labeled trace values to identify conversion steps clearly.
- [Claude] Removed the named mutex Codex added around each append: the spec asks for shared appends only, and an unbounded WaitOne could stall Word's UI thread if another process held it (R5, R7). Without it, concurrent rotation can lose a write, which is ignored.
- [Claude] The first ReadEquation entry gives only the mode; it claimed 'approximation offered false' before the approximation was tried.
- [Claude] The A1/A2 IL check script Codex added as tools/Test-DebugLog.ps1 is kept out of the repository (the spec makes it Claude's validation script); it is run from Claude's scratch directory.
- [Claude] Spec 3.3 amended (M2): every refusal in Convert without an exception logs 'Refused: <reason>', with the label where there is one.
- [Claude] Spec 3.3 amended: the logged LaTeX is put on one line by DebugLog.OneLine (¶ ↵ → U+XXXX); exception entries keep their multi-line stack traces.
- [Claude] Spec 3.1/3.2 amended at the human's request: only DebugLog.WriteConversionStart (the 'Convert: selection' entry) may rotate, so one conversion's entries stay in one file; other entries may take the file past 1 MiB.
- [Claude] (Supersedes the decision to keep it out) tools/Test-DebugLog.ps1 is kept in the repository at the human's request, extended to WriteConversionStart, and counts only calls from outside DebugLog (DebugLog's own bodies remain in Release).
