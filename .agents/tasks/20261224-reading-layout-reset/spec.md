# Leave Word's view as the Word checks found it

- Status: Approved
- Task ID: 20261224-reading-layout-reset
- Branch: agents/reading-layout-reset
- Issue: #31

---

## 1. Objective

Word keeps the view a document was last switched to for later sessions. `Test-PasteLatex.ps1` case A37 (variant
`ReadMode`) and `Test-UnavailableDocuments.ps1` case `ReadMode` switch a document to Read Mode and close it, so every
later Word session, the human's Word included, opens documents in Read Mode, and later Word checks fail on documents
they reopen. Success: after any Word check, a new Word session opens a saved document in the view it used before.

## 2. Requirements

- R1: After `Test-PasteLatex.ps1` or `Test-UnavailableDocuments.ps1` has run, in full or any single case, a new Word
  session opens a saved document not in Read Mode, when it did not before the run.
- R2: The checks check what they checked before: A37 and `ReadMode` still refuse the paste and conversion in Read
  Mode with the same message, and every other case's result is unchanged.
- R3: The harness never changes a document's view except to turn off Read Mode, so a view the human prefers
  (print, web, draft, outline) is left as it is.
- R4: A tool reports whether Word opens a saved document in Read Mode, so the human and Claude can check the state
  before and after the Word checks.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

No product code changes. In `tools/harness/ConversionHarness.ps1`:

```powershell
# Word keeps the view a document is closed in for later sessions: leave Read Mode first.
function Close-HarnessDocument($document)
```

New script `tools/word-checks/Test-ReadingLayoutDefault.ps1` (no parameters). Claude has written it on the branch
with this spec; Codex leaves it as it is.

### 3.2 Behavioral contract

- `Close-HarnessDocument $document`: in a `try`, if `$document.ActiveWindow.View.ReadingLayout` is true, sets it to
  false; in the `finally`, `$document.Close([ref]0)` (no save). It changes no other view property (`View.Type` stays
  as it is), because setting a view explicitly replaces the view Word keeps (docs/WORD-BEHAVIOR.md, "The view Word
  opens documents in").
- Exceptions: an exception from reading or setting the view does not prevent the close: the document is closed, then
  that exception propagates to the caller as it does today for a failing case. An exception from `Close` propagates
  as today.
- Callers (exactly these):
  - `Stop-ConversionHarness`: the loop that closes the documents still open uses it instead of `Close([ref]0)`, so a
    check that stops before its own close still leaves no Read Mode behind.
  - `Test-PasteLatex.ps1`, `Test-PasteCase`'s `finally`: `if ($doc) { Close-HarnessDocument $doc }`.
  - `Test-UnavailableDocuments.ps1`, the case loop's `finally`: `Close-HarnessDocument $doc`.
- `Test-ReadingLayoutDefault.ps1`: in a fresh hidden Word without the add-in it saves a new document under
  `GetTempPath()`, quits, opens it in a second fresh hidden Word, reads `ActiveWindow.View.ReadingLayout`, closes,
  quits, deletes the file and folder, prints `Opened in Read Mode: <True|False>` and exits 1 when true. It sets no
  view property. Close Word before running it (like the other Word scripts).

The prototype (`probes/prototype.diff`, reverted) is this design without the `try`/`finally`, which changes only the
failure path; see 7 for its runs.

### 3.3 Structure

- Files: `tools/harness/ConversionHarness.ps1`, `tools/word-checks/Test-PasteLatex.ps1`,
  `tools/word-checks/Test-UnavailableDocuments.ps1`, `tools/word-checks/Test-ReadingLayoutDefault.ps1` (new),
  `docs/DEVELOPMENT.md`.
- `docs/DEVELOPMENT.md`:
  - Story conversion checks: after the list of check commands, add the line
    `powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-ReadingLayoutDefault.ps1` as the block's last
    line. After the block, add the paragraph: "Word keeps the view a
    document was last switched to for later sessions, the human's Word included. A check that switches a document to
    Read Mode closes it with `Close-HarnessDocument`, which turns Read Mode off first. `Test-ReadingLayoutDefault.ps1`
    exits 1 when a new Word session opens a saved document in Read Mode."
  - Tools table: after the `Test-TrackedParagraphEnd.ps1` row, add
    `| tools/word-checks/Test-ReadingLayoutDefault.ps1 | Reports whether a new Word session opens a saved document in Read Mode (Word closed) |`
    with the path in backticks as in the other rows.
- No README change.

## 4. Constraints

- Compatibility: Windows PowerShell 5.1, as the other scripts. CRLF line endings as in the existing files.
- Dependencies: none added.
- Do not modify: product code (`CorrectEqn/`, `CorrectEqn.Core/`, …), any other check's cases or expectations,
  `.githooks/`, `.claude/settings.json`.
- Conventions: the style of the existing scripts. No absolute local paths in tracked files.
- Design rules (docs/DEVELOPMENT.md): Word checks run in their own hidden Word through the harness; scripts must not
  change Word's global settings or views beyond what they restore.
- Existing tests whose expectations change: none. On the prototype, all of `Test-PasteLatex.ps1` (37) and
  `Test-UnavailableDocuments.ps1` (6) passed unchanged.

## 5. Non-goals

- Replacing other `Close([ref]0)` calls in the Word checks or probes: they never switch to Read Mode.
- Restoring Read Mode state left by earlier runs: the human or Claude turns it off once by hand if
  `Test-ReadingLayoutDefault.ps1` reports it.
- Changing the order the Word checks are run in, or the A37 / `ReadMode` cases themselves.

## 6. Implementation freedom

- Placement of `Close-HarnessDocument` within `ConversionHarness.ps1` (before `Stop-ConversionHarness`).
- The comment wording.

## 7. Acceptance criteria

"Default" means running `Test-ReadingLayoutDefault.ps1` with Word closed. Every row starts from Default printing
`Opened in Read Mode: False`. Expected values are from `probes/result-main.txt` (main, db651f1) and
`probes/result-prototype.txt` (the prototype).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `Test-PasteLatex.ps1 -Configuration Release -Case A37`, then Default | `== 2 cases, 0 failures`; Default `False` (main: `True`) | R1, R2 | Automated (Claude runs) |
| A2 | `Test-UnavailableDocuments.ps1 -Configuration Release -Case ReadMode`, then Default | `== 1 cases, 0 failures`; Default `False` (main: `True`) | R1, R2 | Automated (Claude runs) |
| A3 | `Test-PasteLatex.ps1 -Configuration Release` (all), then Default | `== 37 cases, 0 failures`; Default `False` | R1, R2 | Automated (Claude runs) |
| A4 | `Test-UnavailableDocuments.ps1 -Configuration Release` (all), then Default | `== 6 cases, 0 failures`; Default `False` | R1, R2 | Automated (Claude runs) |
| A5 | Diff of `ConversionHarness.ps1`, `Test-PasteLatex.ps1` and `Test-UnavailableDocuments.ps1` read | Harness: the only view change is `ReadingLayout = $false` inside `Close-HarnessDocument`'s `try`, with `Close` in its `finally`; the harness sets no `View.Type` or other view property. Checks: the lines that set `ReadingLayout = $true` in A37 (`ReadMode` variant) and in `Test-UnavailableDocuments.ps1`'s `ReadMode` case, and its existing `$view.Type = 3`, are unchanged; the only change in each check is its document close calling `Close-HarnessDocument`. The three callers of 3.2 use it | R3 | Review |
| A6 | All other Word checks of docs/DEVELOPMENT.md, in the listed order, then Default | All pass; Default `False` | R2 | Automated (Claude runs) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
```

Word checks (Claude, with Word closed and the human's go-ahead): build with `EnableTestAutomation=true`, check
`-Expect Present`, run A1–A6, then rebuild normally and check `-Expect Absent`.

## 9. Open questions

- (none)
