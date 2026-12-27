# Put the thin space into the names of \liminf and \limsup

- Status: Approved
- Task ID: 20261227-liminf-spacing
- Branch: agents/liminf-spacing

---

## 1. Objective

Issue #35: `\liminf` and `\limsup` give the function names `liminf` and `limsup`, while amsmath (amsopn.sty) defines
them as `\qopname\relax m{lim\,inf}` and `{lim\,sup}`: LaTeX shows "lim inf" and "lim sup" with a thin space. The
amsmath-names task (20261227-amsmath-names) gave `\injlim` / `\projlim` the names `inj<U+2009>lim` / `proj<U+2009>lim`;
this task does the same for `\liminf` / `\limsup`, so the four names agree.

## 2. Requirements

- R1: `\liminf` and `\limsup` convert to functions with limits named `lim<U+2009>inf` and `lim<U+2009>sup`; everything
  else about them (limits, `\limits` / `\nolimits`, operands, styles) is unchanged.
- R2: The read-back writes the new names as `\liminf` / `\limsup`.
- R3: Equations already in documents (name `liminf` / `limsup` without the space) still read back, and the text read
  back converts to the same OMML.
- R4: Nothing else changes.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

None.

### 3.2 Behavioral contract

Notation: `<U+2009>` stands for that one character (U+2009 THIN SPACE). Tests and code write it as `"\u2009"`.

Prototype: a scratch copy of main 723c30e with `liminf` / `limsup` added to `LatexSymbols.LimitFunctionName`
(2026-12-27). Results in `probes/`: `result-read-back.txt` (`probes/read-back.ps1`); the comparison and test runs are
quoted below.

**Conversion (R1).** The name run of `\liminf` / `\limsup` holds `lim<U+2009>inf` / `lim<U+2009>sup` instead of
`liminf` / `limsup`; nothing else in the OMML changes. `Compare-ConversionOutputs.ps1 -Readers`, main 723c30e against
the prototype: 4,474 inputs, 40,266 cases, 20 differ, all from the inputs `\liminf`, `\limsup`, `\varliminf`,
`\varlimsup`, and each only in that name text (the strict paragraph, and the approximate paragraph of the `\var…`
forms). The approximations `\varliminf` → `\liminf` and `\varlimsup` → `\limsup` follow without change of their own.
Word keeps U+2009 in a function name and shows it as a thin gap (`docs/WORD-BEHAVIOR.md`, "Function names with a
space, and `&` outside alignment", probed with `inj<U+2009>lim`); no new Word context.

**Read-back of the new names (R2).** `OmmlLatexWriter` writes a name run `lim<U+2009>inf` / `lim<U+2009>sup` as it
writes `\injlim` today (prototype `result-read-back.txt`, OMML from the prototype):

| Source | Display | Inline |
|---|---|---|
| `\liminf_n a_n` | `\liminf_{n}a_{n}` | `\liminf_{n}a_{n}` |
| `\limsup_{n} a_n` | `\limsup_{n}a_{n}` | `\limsup_{n}a_{n}` |
| `\liminf\nolimits_n a` | `\liminf\nolimits_{n}a` | `\liminf_{n}a` |
| `\limsup\limits_n a` | `\limsup_{n}a` | `\limsup\limits_{n}a` |
| `\boldsymbol{\liminf}_n a` | `\boldsymbol{\liminf}_{n}a` | `\boldsymbol{\liminf}_{n}a` |

Each text read back converts to the same OMML.

**Equations already in documents (R3).** An equation converted before this change holds `liminf` / `limsup`. The
writer only writes a spelling that converts back to the same OMML (its existing check), and `\liminf` no longer does,
so such a name reads back through `\operatorname` (prototype, OMML from main 723c30e):

| Source converted by main | Display | Inline |
|---|---|---|
| `\liminf_n a_n` | `\operatorname*{liminf}_{n}a_{n}` | `\operatorname{liminf}_{n}a_{n}` |
| `\limsup_{n} a_n` | `\operatorname*{limsup}_{n}a_{n}` | `\operatorname{limsup}_{n}a_{n}` |
| `\liminf\nolimits_n a` | `\operatorname{liminf}_{n}a` | `\operatorname{liminf}_{n}a` |
| `\limsup\limits_n a` | `\operatorname*{limsup}_{n}a` | `\operatorname*{limsup}\limits_{n}a` |
| `\boldsymbol{\liminf}_n a` | `\boldsymbol{\operatorname{liminf}}_{n}a` | `\boldsymbol{\operatorname{liminf}}_{n}a` |

Each converts to the same OMML as the old equation, so opening an old equation in the editor and applying it without
edits leaves it unchanged. Rewriting `\operatorname*{liminf}` as `\liminf` and `\operatorname{liminf}` as
`\liminf\nolimits` gives the new name with the limits where they were, in both modes (prototype: `\liminf_n a`,
`\liminf\nolimits_n a`, `\liminf\nolimits_n^m a`, `\limsup\nolimits x`, `\limsup\limits_n a` against the
`\operatorname` spellings with the new name, display and inline: same OMML); plain `\liminf` in place of
`\operatorname{liminf}` would move the limits under the name in display. The same holds for a name the user typed as `\operatorname*{liminf}` or
`\operatorname{limsup}` (unchanged read-back). The writer must not map `liminf` / `limsup` to the commands.

### 3.3 Structure

- `CorrectEqn.Core/Latex/LatexSymbols.cs`: `LimitFunctionName` gains `liminf` → `"lim\u2009inf"` and `limsup` →
  `"lim\u2009sup"`. The parser and the writer's table (`OmmlLatexWriter.LimitCommands`) already go through it.
- Tests: the existing tests named in section 4, and new cases in `CorrectEqn.Core.Tests/Conversion/AmsmathNameTests.cs`
  or a new file next to it (ASCII only).
- `docs/LATEX-REFERENCE.md`, the paragraph that begins "The amsmath names `\injlim` and `\projlim`": its first sentence
  becomes "`\liminf`, `\limsup` and the amsmath names `\injlim` and `\projlim` are the function names “lim inf”, “lim
  sup”, “inj lim” and “proj lim”, with a thin space (U+2009) in the name. Equations converted by earlier versions of
  CorrectEqn hold “liminf” and “limsup” without the space; they read back as `\operatorname*{liminf}`
  (`\operatorname{liminf}` where the limits are beside the name) and keep their look. To give such an equation the new
  look without moving its limits, change `\operatorname*{liminf}` to `\liminf` and `\operatorname{liminf}` to
  `\liminf\nolimits` in the LaTeX Editor, and likewise for `limsup`." The rest of the paragraph is
  unchanged.
- `docs/LATEX-REFERENCE.ja.md`, the same paragraph: its first sentence becomes 「`\liminf`・`\limsup` と amsmath の
  `\injlim`・`\projlim` は、名前の中に細いスペース（U+2009）を含む関数名「lim inf」「lim sup」「inj lim」「proj lim」です。
  以前の版の CorrectEqn で変換した数式はスペースのない「liminf」「limsup」のままで、LaTeX に戻すと
  `\operatorname*{liminf}`（上下限が名前の横にある場合は `\operatorname{liminf}`）になり、見た目は変わりません。上下限の位置を変えずに新しい見た目にするには、LaTeX
  エディタで `\operatorname*{liminf}` を `\liminf` に、`\operatorname{liminf}` を `\liminf\nolimits` に書き直してください（`limsup`
  も同様です）。」
  (With both texts in the prototype, the 22 documentation tests pass.)

## 4. Constraints

- Compatibility: Core net472 BCL only.
- Conventions: `.editorconfig`, analyzers, `-warnaserror`; English comments; U+2009 written as `\u2009`.
- Design rules (docs/DEVELOPMENT.md): LaTeX knowledge in Core; the writer offers only text that converts back to the
  same OMML.
- Existing tests whose expectations change (full Core test run against the prototype, 2026-12-27: 4 failures of 5,739;
  all other tests pass unchanged):
  - `CoverageTests.LimitFunctionSubscriptIsUnderName` for `\liminf` and `\limsup` (data `LimitFunctions`, lines
    191–192): expected name text `"lim\u2009inf"` / `"lim\u2009sup"`.
  - `LimitFunctionTests.AllLimitFunctions` (A3) for `liminf` and `limsup`: the expected name text becomes
    `"lim\u2009inf"` / `"lim\u2009sup"`; the command stays `\liminf` / `\limsup`.
- `Compare-ConversionOutputs.ps1 -Readers` against main: exactly the 20 cases of 3.2 differ, each only in the name
  text.

## 5. Non-goals

- Reading old `liminf` / `limsup` names back as `\liminf` / `\limsup` (they would not convert back to the same OMML).
- Changing equations already in documents.
- The argument of `\operatorname` (issue #36): `\operatorname*{lim\,inf}` still keeps `\,` as text.
- Other function names (none of the other amsopn names has a space).

## 6. Implementation freedom

- How the new test cases are grouped.

## 7. Acceptance criteria

Core (xUnit).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| S1 | `\liminf`, `\limsup` alone, display and inline | one `m:func`; its `m:fName` holds one run, text `"lim\u2009inf"` / `"lim\u2009sup"`, `m:sty` `p` | R1 | Automated |
| S2 | for `\liminf` / `\operatorname*{lim\u2009inf}` and `\limsup` / `\operatorname*{lim\u2009sup}`, each function place of `AmsmathNameTests` (`FunctionPlaces`), inline and display | same OMML | R1 | Automated |
| S3 | approximate `\varliminf_n a`, `\varlimsup_n a`, display | paragraph = strict OMML of `\liminf_n a` / `\limsup_n a`; name text `"lim\u2009inf"` / `"lim\u2009sup"` | R1 | Automated |
| S4 | `OmmlLatexWriter.Write` of each source of the 3.2 "new names" table converted by the build under test, display and inline | the table's text; it converts to the same OMML | R2 | Automated |
| S5 | `Write` of OMML holding the old names: the five sources of the 3.2 "already in documents" table, each converted by the build under test with its name run text replaced by `liminf` / `limsup` (no space), display and inline | the table's text; it converts to OMML equal to the old OMML | R3 | Automated |
| S6 | `Write` of the converted `\operatorname*{liminf}_n a` (display; inline), `\operatorname{limsup}x` (display) | `\operatorname*{liminf}_{n}a`; `\operatorname{liminf}_{n}a`; `\operatorname{limsup}x` | R3 | Automated |
| K1 | `Compare-ConversionOutputs.ps1 -Readers`, main as baseline | 20 differing cases, inputs `\liminf`, `\limsup`, `\varliminf`, `\varlimsup` only, each differing only in the name text (checked by Claude) | R4 | Automated (validation) |

Manual case. **Common start:** close Word; with the Office display language Japanese, start Word with a blank
document. **Common end:** close Word without saving.

| ID | Steps (after the common start) | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| M1 | Type `$$\liminf_{n} a_n \quad \limsup_{n} b_n \quad \operatorname*{liminf}_{n} c_n$$` in the document. Select it with Ctrl+A. On the Insert tab click 「LaTeX」→「数式」. | No message box. One display equation: "lim inf" with a narrow gap between "lim" and "inf" and `n` centred under the whole name, then `a` with subscript `n`; "lim sup" the same way, then `b` with subscript `n`; "liminf" with no gap, `n` under it, then `c` with subscript `n`. | R1 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 -Readers -Baseline <scratchpad>/base/CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll -Candidate CorrectEqn.Core/bin/Release/net472/CorrectEqn.Core.dll
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorWindow.ps1 -Configuration Release
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

No Word check beyond M1: the name with U+2009 is a probed context (WORD-BEHAVIOR.md).

## 9. Open questions

- (none)
