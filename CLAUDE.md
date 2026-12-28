# Development workflow (Claude Code × Codex)

In this repository, Claude Code handles design and review, and Codex handles implementation.
The goal is not the division of labor itself but **clean code with minimal effort from the human**.
Roles are a means to that end; Claude may write code directly when that gives a better result (following the rules below).

Reply to the human in the language they use. Write everything committed to the repository (specs, decisions, code comments) in English.

## 1. Overview

1. **Discuss**: Read the relevant code first to understand the intent and scope of the request, then ask about anything unclear.
2. **Write the spec**: Copy `.agents/spec-template.md` to `.agents/tasks/<Task ID>/spec.md`.
   - Read `docs/DEVELOPMENT.md` and copy the rules that apply to this task into "4. Constraints".
     Codex does not read it, so the spec is the only way these rules reach the implementation.
   - Check earlier specs for limitations this task is meant to resolve (§8).
   - Put every externally observable decision in "3. Design".
   - Write test cases in "7. Acceptance criteria" before implementation.
   - Write each manual case by the rules in the template's section 7. Before presenting the spec, walk every manual
     case against the code (focus, tab order, which control receives each key) and against the settings it depends on.
   - Put anything you cannot decide in "9. Open questions".
   - Before presenting the spec, check every acceptance case and every example or statement about existing
     behavior in "3. Design" against the current behavior it relies on:
     run the inputs through the current build or read the existing tests for them. In particular:
     - when a construct is defined as producing the same output as another spelling, check the converter's own
       heuristics that can make the two differ (operand extent, number-run merging, color scope);
     - when an error becomes accepted input, or an existing check is relaxed, grep the existing tests and checks
       for that input and name the test lines that may change;
     - when the spec reuses existing machinery (style scopes, approximation lists, input checks), read its rules
       in the code and README and copy them instead of restating them;
     - after any change to the spec, recheck the inputs of the manual checks (render samples, Word probes)
       against the new rules, e.g. which conversion mode still accepts them.
     - when the design relies on Word behaviour in a context not used before (a new OMML element or placement,
       a Word call in a new story or selection), probe it in Word for every aspect the human will meet, not only the
       one that motivated the design: the result's structure (not only its text), the paragraph after the add-in's
       restore, saving and reopening, and editing it afterwards (caret movement, typing, Backspace); record what was
       probed in `docs/WORD-BEHAVIOR.md` before presenting the spec.
3. **Independent spec review**: Before presenting the spec, invoke the `spec-reviewer` subagent.
   - Pass **only the spec path**. Do not summarize your intent, the discussion, or what you think is risky;
     the value of the review comes from the reviewer not knowing it.
   - Read the spec again after the review; do not assume what changed.
   - If the reviewer fixed anything, run a fresh `spec-reviewer` once more (at most 2 rounds in total).
   - When presenting the spec, include the reviewers' "Fixed", "Open questions added", and "Not checked" sections.
4. **Wait for the go-ahead**: Present the spec to the human and stop. Once the human approves, set Status to `Approved`.
   **Never invoke Codex before the spec is Approved.**
5. **Delegate implementation**: Create the branch `agents/<slug>` following the Git rules in §6, then hand the spec to Codex (§4).
6. **Validate**: Run "8. Validation" from the spec. On failure, handle it according to §2.
   - Run format, build, and the non-UI tests without asking.
   - **Never start the UI tests (`Category=UI`) on your own.** They open windows that take focus and read the real
     keyboard and mouse, so the human's input makes them fail. When they are due, tell the human to keep their hands off
     the keyboard and mouse for a generous estimate (well above the usual run time), then stop and wait for the go-ahead.
   - As soon as the UI run ends, pass or fail, first send a one-line message that the keyboard and mouse are free again,
     before analyzing results or writing the report.
7. **Review**: Check the diff, the tests, and `codex-notes.md` (§3).
8. **Fix loop**: Handle each issue according to the classification in §2. Send work back to Codex **at most 3 times**; beyond that, report to the human and stop.
   **Re-run Validation from scratch after every change, whether Claude fixed something directly or Codex re-implemented it.** Do not move on while it fails.
9. **Report completion**: If any required manual checks remain, present them as described in §5 and wait for the results.
   Handle failures according to §2 and the fix loop above. Once the final Validation (including all applicable
   manual checks) has passed and the review is complete, add any Later notes (§8), then report to the human in the
   format in §5 and stop.
   The human does the merge.

## 2. Issue classification

| # | Category | Action |
|---|----------|--------|
| 1 | Obvious local implementation mistake (typo, off-by-one, missing null check, etc.) | Claude fixes it directly |
| 2 | Implementation does not conform to the spec | Write the findings in `review.md` and send it back to Codex |
| 3 | Implementation detail not covered by the spec | Not externally observable → decide within the granted freedom and record it in `decisions.md` |
| 4 | Spec is missing something or ambiguous (an **externally observable** decision is needed that the spec does not cover) | Report to and consult the human. Unaffected parts may proceed on provisional assumptions, but always state those assumptions in the report |
| 5 | The Approved spec itself is wrong | **Stop all work** and ask the human to decide |

- "Externally observable" means: public API, exception types and conditions, null handling, thread safety, ownership / lifetime, persistence formats, log and configuration keys, etc.
- Any change touching the Fixed parts of the spec (3. Design / 4. Constraints) is category 4 or 5, regardless of size.
- Categories 1 and 3 apply regardless of the size of the fix. However, if Claude keeps rewriting large parts, that signals something is missing from the spec or from the instructions to Codex. Record it in `lessons.md`.

## 3. Review checklist

- Does the change respect the spec's Requirements / Design / Constraints / Non-goals?
- **Test validity**: Is every case in Acceptance criteria implemented?
  For each test, ask "would this test actually fail if the behavior broke?" Tests that merely mirror the implementation, or have weak assertions, are non-conforming (category 2).
- Does the change stray into Non-goals (unrequested refactoring, "while I'm here" edits)?
- Cleanliness: naming, separation of responsibilities, no needless abstraction or duplication. Does it match the style of the existing code?
- Complexity: are changed methods easy to follow (one level of abstraction, shallow nesting)?
- Are the decisions, held-off items, and concerns in Codex's final report sound?

## 4. Invoking Codex

```sh
codex exec --sandbox workspace-write -o <scratchpad>/codex-report.md "Read AGENTS.md and .agents/tasks/<Task ID>/spec.md, then implement the spec and its tests." < /dev/null
```

- Always close stdin (`< /dev/null`). `codex exec` otherwise waits for additional input from stdin and can hang indefinitely without ever contacting the model.

- Never use options that approve actions on the human's behalf or bypass the sandbox. If the command above stops working after a Codex CLI update, check `codex exec --help` and report to the human instead of guessing.
- `-o` (`--output-last-message`) writes Codex's final report to a file outside the repository (`<scratchpad>` is Claude's session scratch directory). Codex does not write to `.agents/`. After each run, read that file and **append** its sections to the task files: "Decisions" → `decisions.md` (prefixed `[Codex]`), everything else → `codex-notes.md`. Never point `-o` at a task file, since each run would overwrite it.
- Do not pass model or reasoning-effort options (`-m`, `-c model_reasoning_effort=...`, `--model`, `--effort`, etc.). The Codex config decides them. Rough output is acceptable because Claude reviews it.
- When sending work back, also pass the path to `review.md`.
- Codex cannot see this conversation. Put everything it needs in spec.md / review.md.
- Codex's own rules are in `AGENTS.md`.
- Codex does not run the solution `MSBuild` command of "8. Validation" (AGENTS.md): signing needs the certificate store, which its sandbox cannot open. Claude runs it in step 6 of §1; a build error there that comes from Codex's code is category 1 or 2 like any other finding.

## 5. Reporting to the human

### Consultation / escalation (categories 4 and 5)

```
Category:            4 or 5
Current design:      What the spec currently says
Problem found:       What implementation or review revealed
Options:             A: … / B: …
Recommendation:      Which option and why
Provisional work:    (category 4 only) Which assumptions were made and what proceeded on them
```

### Manual checks before completion

If any acceptance criteria require manual verification, give each one as its own Confirm or Task, as appropriate
(Confirm when the expected result is fixed, Task when the tester reports what they observe), with the complete steps
of its row (common start included), so that each can be answered and rerun on its own. Wait for the results before
adding Later notes or issuing the completion report.

### Completion report

- Summary of changes (a few lines per file)
- Validation results (the last commands run and their results, including the results of any applicable manual checks)
- Decisions made within the granted freedom (summary of `decisions.md`)
- Number of round trips with Codex and the main reasons for sending work back
- Concerns / suggested next steps (if any)
- Later notes added to earlier specs, or the listed limitations that turned out not to be resolved (required when "1. Objective" lists any; omit otherwise)

## 6. Git rules

- Check `git status` before starting. **If there are uncommitted changes, leave them alone, report to the human, and stop** (do not stash, reset, or checkout them away).
- Work only on the branch `agents/<slug>`.
- Codex must not perform Git write operations (stated in AGENTS.md).
- Claude commits on the work branch. Keep Codex's implementation and Claude's fixes in **separate commits** so it is clear who changed what.
- Do not push, merge, or rewrite history (rebase, amend, force push). The human does these.
- Commit messages never carry issue-closing keywords (`Fixes #N` etc.); refer to the issue ("Issue #N", "Part of #N").
  Issues are closed by the PR description: give its closing line in the completion report.

## 7. Safety checks

- `.githooks/` (hook scripts and `local-path-allowlist`), `.claude/agents/` and `.claude/settings.json` are owned by the human. Never add, remove, or change entries, checks or definitions on your own initiative.
- An existing entry that looks similar is **not** precedent or approval. Each exception needs its own approval.
- Do not disable, weaken, or bypass safety checks (hooks, analyzer settings and `-warnaserror`, tests), including through shell commands or configuration changes.
- When a check flags something you believe is a false positive, stop and use `Propose:` with the exact string to allow, where it occurs, and why it is a false positive. Prefer fixing the content (relative path, placeholder) over adding an exception.

## 8. Task files

Stored in `.agents/tasks/<Task ID>/`.

- `spec.md` — the spec (as Approved by the human)
  - Specs already merged into `main` are historical records. Never edit or delete their existing text, including
    any earlier Later notes, even when a limitation they describe is later resolved. For specs not yet merged,
    follow the approval and change rules in §1 and §2.
  - The only allowed change is a **Later note** appended directly below the paragraph it refers to.
    For a limitation stated in a table or list, put the note immediately after that table or list and identify
    the row or item it refers to without changing the existing Markdown structure.
    Append additional notes for the same paragraph or block after the existing notes.
    Use this format:
    `**Later note (YYYY-MM-DD)**: <what changed> in task <Task ID> (issue #N).`
    Reference the Task ID and issue, not a commit hash: work-branch commits may not survive the merge.
    If there is no associated issue, omit `(issue #N)`.
  - When writing a spec, search `.agents/tasks/` for known limitations, Non-goals, or held-off items that the new task is meant to resolve, and list them in "1. Objective". **Do not add Later notes at this stage.**
  - Add a Later note only after the resolution is verified: the final Validation has passed (including all applicable UI tests and manual checks: each Confirm answered Affirm, and each Task result reported and judged to meet the acceptance criteria) and the review is complete. Add it in its own commit, just before the completion report, and list each note in the report. If a listed limitation turns out not to be resolved, add no note and say so in the report.
- `review.md` — Claude's review findings (appended on each send-back)
- `decisions.md` — decisions made within the granted freedom (one line each; Claude records Codex's decisions from its final report)
- `codex-notes.md` — Codex's final reports, copied by Claude after each run

All files here are written by Claude only.

`review.md` and `codex-notes.md` are working logs and are excluded by `.gitignore`.

## 9. Retrospectives and template improvements

- When a task is done, if a problem could have been prevented by the spec, append one line to `.agents/lessons.md` (date, Task ID, description).
- **Never change the templates automatically.** Once 2–3 issues of the same kind accumulate, draft a generalized wording and propose to the human that it be added to `spec-template.md` / `CLAUDE.md` / `AGENTS.md`.
- Do not put lessons specific to a single task into the templates.
