# <Task title>

- Status: Draft  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: YYYYMMDD-<slug>
- Branch: agents/<slug>

---

## 1. Objective

<!-- Why this change is needed and what counts as success. 2–5 lines. -->

## 2. Requirements

<!-- Behavior that must hold. Write each one so it can be verified. -->

- R1:
- R2:

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

```csharp
// Write the type and member signatures as they should be (no XML docs needed; a one-line comment for intent)
```

### 3.2 Behavioral contract

- Exceptions: <which exception type is thrown under which condition>
- Null / empty: <accepted or not, and how it is handled>
- Thread safety: <guaranteed or not>
- Ownership / lifetime: <who disposes IDisposable resources; whether references are captured or held>
- Async: <CancellationToken handling, ConfigureAwait policy, etc.>

### 3.3 Structure

- Project / namespace:
- Relationship to existing code (who calls it, what it calls):
- README changes: for each addition, name the section and anchor (after which paragraph, or as which bullet), and give
  the Japanese text or the language-specific tokens the README checks read.

## 4. Constraints

- Compatibility: <breaking changes allowed or not; target frameworks>
- Dependencies: <packages that may be added / are forbidden>
- Do not modify: <files or types that must not be touched>
- Conventions: <follow .editorconfig / analyzer settings, etc.>
- Design rules: <rules from docs/DEVELOPMENT.md that apply here (layer dependencies, validation responsibilities,
  units, acquisition identity, background publication, etc.), stated concretely for this task>
- Existing tests whose expectations change: list them from a run of the full test suite against a prototype or stub of
  the change, not from a search of test inputs (inputs can be assembled in code); state that all other tests pass
  unchanged.

## 5. Non-goals

<!-- Head off things Codex tends to do "while it's at it": refactoring, optimization, adjacent features. -->

-

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- Splitting and naming of private / internal types and methods
- Choice of algorithms and data structures (within the contract in 3.2 and any performance requirements)
- <anything else to delegate>

## 7. Acceptance criteria

> Define test cases **before implementation**. Codex implements these as tests.
> Each case must fail if the behavior it covers breaks.
> Every expected value (text, selection, output, counts) is copied from a run or probe of the current build or of a
> prototype, and the run is named; never derived from the input keys or from memory.
> Before the first spec review, stage the spec and its probes and run `sh .githooks/check-local-paths.sh --index`;
> respell any LaTeX it reports (a letter, a colon and a backslash; `\\` followed by two names) in the spec, the probes
> and the planned tests, instead of adding an exception.
> A probe that gives a Word expectation performs the add-in's own operation through its checks (calling the add-in's
> code or the harness); a probe that drives Word directly shows only Word's behaviour. Before using its result, check
> each case's place and range (a comment, a whole equation's range) against the add-in's checks and preparation.
> For things that are hard to test automatically (GUI, etc.), set Verification to "Manual" and write the steps.
> Manual cases are run one at a time, in any order, by a tester who reads only that row (and the common start, if
> the section gives one). Write each so that:
> - **It starts from scratch.** Say what to close, start and open, and set every state the result depends on (input
>   mode, view, Track Changes, where the caret is). A case never continues from another case's end: no "then" across
>   cases, no "as A4, but …", no "the same text".
> - **Every action has a place.** Name the window or control that receives each key or click (the document, the
>   editor's text box, a message box's button).
> - **Actions are exact.** Give the keys in order and the text verbatim. Check counts and focus against the code
>   (tab order, which control has the keys) before writing them.
> - **It names the state to reach, not a key, when the means does not matter.** For example "set the input mode to
>   「あ」 (any way)", not a key whose effect depends on the tester's settings. Name a key only when the key itself is
>   under test.
> - **The result can be decided objectively.** Quote the exact text in the UI language, say where it appears, and
>   say what must be absent. Never write "works", "looks right" or "as before".
> - **Shared words are defined once.** Words such as "type" (press the keys without clicking first) or "wait" (one
>   second without input) are defined above the table and used only in that sense.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 |                   |                 | R1          | Automated    |
| A2 |                   |                 | R1          | Automated    |
| A3 | (error case)      |                 | 3.2         | Automated    |
| A4 |                   |                 |             | Manual: <steps> |

## 8. Validation

```sh
dotnet format Mira.slnx --verify-no-changes --severity info
dotnet build Mira.slnx -c Release -warnaserror
dotnet test Mira.slnx -c Release --filter "Category!=UI"
```

UI tests (run by Claude only after the human's go-ahead; see CLAUDE.md §1):

```sh
dotnet test Mira.slnx -c Release --filter "Category=UI"
```

## 9. Open questions

<!-- Points Claude could not decide during design. Must be empty before the spec becomes Approved. -->

-
