# Reuse bracket ends found by the function-argument lookahead

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261217-function-bracket-cache
- Branch: agents/function-bracket-cache

---

## 1. Objective

After a function (`\sin`, `\log`, `\operatorname{f}`, ...) or a large operator (`\sum`, `\int`, ...), the parser looks
ahead for the bracket that closes an opening bracket (`FunctionBracketEnd`), with a throwaway probe parser that reads
items to the matching bracket or to the end of the group. Each function repeats this scan, so the cost grows with the
number of functions times the length of the input:

| Input (display, current `main`) | Time | Result |
|---|---|---|
| `\sin(` ×1000 `x` | 0.86 s | converts |
| `\sin(` ×10000 `x` | 82 s | converts |
| `\sin(` ×10000 `x` `)` ×10000 | 5.3 s | NestingLimit at 1274 |
| `\sum(` ×10000 `x` | 5.2 s | NestingLimit at 1274 |

(follow-up recorded as a Non-goal of 20261215-nesting-limit). Success: these inputs take well under a second, and
every input converts exactly as before.

## 2. Requirements

- R1: Conversion results are unchanged for every input: the same OMML, approximation list, or error kind, position and
  detail, in both modes and both conversion kinds.
- R2: A scan records the end it finds for every opening bracket it passes at its own level (the matching closing
  bracket, or "none" when the scan stops at the end of the group, a terminator or an error first). A later lookahead
  from such a bracket uses the recorded end instead of scanning again, when the result would be the same (§3.2).
- R3: The inputs of §1 take at most a few hundred milliseconds (A2).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

No change.

### 3.2 Behavioral contract

- A recorded end is used only for an opening bracket (`(`, `[`, `\{`, `\langle`, ..., `FunctionBracket.Open`); a lookahead
  from `|` or `\|` always scans, as now.
- A probe's result depends on where it starts, the style, the full-size context flag (`reducedContext`), the parse
  limit and the nesting level it starts at. A recorded end stores the first four as seen by the scan at the bracket,
  and how many levels below its own level the scan's items went between the bracket and its end (its depth). It is
  used only when the start, style, flag and limit are equal, and the new probe's start level plus that depth is below
  the nesting limit, so that the new probe would not have reached the limit either. Otherwise the probe scans as now
  (and reaches the limit, or finds the same end).
- Colors are not part of the key: they change only the output's run properties, which probes discard.
- A NestingLimit error in a scan still ends the conversion (20261215-nesting-limit R3); nothing is recorded for the
  brackets it was inside. Other errors end the scan as "none", as now, and record "none" for the brackets still open.
- Records belong to one parser (one conversion); they are not shared across conversions.
- Checked with a prototype (patch kept by Claude):
  - all 3183 Core tests pass unchanged;
  - `tools/Compare-ConversionOutputs.ps1` against `main`: 0 differences over the 3327 test inputs, and 0 over 20840
    more inputs from `tools/New-BracketInputs.ps1` (20000 random sequences of functions, large operators, every bracket
    kind, braces, style switches, colors, scripts, fractions, `\left`/`\right`, environments and terminators, and 840
    deep nestings around the nesting limit);
  - the prototype without the depth condition gives 360 differences on those inputs, so they exercise it;
  - times: `\sin(` ×1000 `x` 67 ms, ×10000 70 ms, ×100000 0.8 s; `\sin(` ×10000 `x` `)` ×10000 66 ms;
    `\sum(` ×10000 `x` 34 ms, ×100000 0.2 s; `\sin(x)` ×10000 0.13 s (main 0.09 s); `\sin(` ×122 `x` `)` ×122 1 ms.

### 3.3 Structure

- `CorrectEqn.Core/LatexParser.Functions.cs`: `FunctionBracketEnd` keeps a stack of the opening brackets it is inside
  and records each end in a dictionary of the parser that created the probe, keyed by the bracket's index.
- `CorrectEqn.Core/LatexParser.cs`: `Primary` updates a peak nesting counter (one comparison), used for the depth.
- `tools/Compare-ConversionOutputs.ps1`: new optional `-InputList <file>`: one more input per line.
- `tools/New-BracketInputs.ps1` (new): writes the inputs above (`-OutFile`, `-Count` 20000, `-Seed` 20261217).
- `docs/DEVELOPMENT.md`, Project layout: rows for `tools/Compare-ConversionOutputs.ps1` (missing today: "Converts
  every test input with two Core DLLs and lists the differences (`-Baseline`, `-Candidate`, `-InputList`)") and
  `tools/New-BracketInputs.ps1` ("Writes random and deep bracket inputs for `Compare-ConversionOutputs.ps1 -InputList`").
- No README change (no user-visible behaviour other than speed).

## 4. Constraints

- Compatibility: net472, C# 14 (no `record struct`: `IsExternalInit` is missing on net472), nullable enabled.
- Dependencies: none added.
- Do not modify: the probe's reading rules, the nesting limits (parser 255, output 251, radicals 18), the error kinds.
- Conventions: `.editorconfig` and analyzers; files keep their encoding and line endings (CRLF).
- Design rules (docs/DEVELOPMENT.md): "Code that needs to know where an item ends asks the parser (a throwaway
  `LatexParser` on the same source)": the probe stays the only reader; records only remember its answers.
  Reusable check scripts are committed in `tools/`.
- Existing tests whose expectations change: none (prototype run of the full suite).

## 5. Non-goals

- Other lookaheads or quadratic paths (macro expansion, array columns, `\left` matching).
- Changing what a function's argument is.
- Running the conversion on another thread or with a time limit.

## 6. Implementation freedom

- The record's type (tuple or small struct), the dictionary and stack types, local function names.
- Where the timing test lives.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Existing Core tests, including the nesting-limit tests of 20261215-nesting-limit (A2, A3, A3a, A6) | pass unchanged | R1 | Automated |
| A2 | Display, strict: `\sin(` ×10000 `x`; `\sin(` ×30000 `x` `)` ×30000; `\sum(` ×30000 `x` | converts; NestingLimit at 1274; NestingLimit at 1274; each within 3 s (on `main`: 82 s, and about 16 s each, estimated from the ×10000 times) | R2, R3 | Automated |
| A3 | `tools/Compare-ConversionOutputs.ps1 -Baseline <main> -Candidate <branch> -InputList <New-BracketInputs output>` | 0 differences | R1 | Manual (Claude, in Validation) |
| A4 | Mutant: drop the depth condition | A3 reports differences | R2 | Manual (Claude, once) |
| A5 | The §3.2 timing list, on the branch build, in a fresh process | within 2× of the prototype's times | R3 | Manual (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
powershell -ExecutionPolicy Bypass -File tools/New-BracketInputs.ps1 -OutFile <scratch>/bracket-inputs.txt
powershell -ExecutionPolicy Bypass -File tools/Compare-ConversionOutputs.ps1 -Baseline <main Core DLL> -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -InputList <scratch>/bracket-inputs.txt
```

No UI tests and no Word checks (the OMML does not change).

## 9. Open questions

-
