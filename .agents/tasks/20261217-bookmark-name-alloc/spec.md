# Encode and decode bookmark names without a string per character

- Status: Approved
- Task ID: 20261217-bookmark-name-alloc
- Branch: agents/bookmark-name-alloc (from agents/label-name-check, which changes the same test file)

---

## 1. Objective

`EquationLabels.TryGetBookmarkName` (`CorrectEqn.Core/EquationReference.cs:84`) builds the name with a switch
expression that yields a string per character: `c.ToString()` for every letter and digit (the common case), a
concatenation for each upper-case letter (`"_k" + …`) and a formatted number for the others (`"_x" + ….ToString("x4")`).
The `StringBuilder` starts at its default capacity and grows, and the result is a second concatenation
(`Prefix + encoded`). Requested by the human: no allocation per character, a sized builder, and a label that needs no
encoding copied in one piece. On review the human asked to improve the decoding side as well: `EquationLabels.LabelOf`
(called for every bookmark by `EquationFields`, the Labels window and `EquationLabels.Of`) allocates a LINQ enumerator
(`Any`), a `Substring` and a `ToLowerInvariant` copy, a default-capacity builder, a `Substring` per `_x`, and re-encodes
its result with `TryGetBookmarkName` to reject non-canonical names. Success: the same result for every input on both
sides; one string for a name or label that needs no conversion, and one builder of fixed capacity otherwise.

## 2. Requirements

- R1: Same contract as now for every input: `ArgumentNullException` for null; `false` and `name == null` for an empty
  label or when the encoded label would exceed 36 characters; otherwise `true` and the same name as the current
  implementation.
- R2a: A label longer than 36 characters returns `false` before any other work: every character encodes to at least
  one character, so its encoded part is longer than 36 (suggested by the human).
- R2: A label made only of `a`–`z` and `0`–`9`, of at most 36 characters, is returned as `Prefix + label`, with no
  builder.
- R3: Otherwise the characters before the first one that needs encoding are copied in one `Append(string, int, int)`,
  and the rest are encoded one by one without creating a string per character.
- R4: The builder is created with capacity `Prefix.Length + 36` (40) and never grows: each piece's length is checked
  before it is appended.
- R5: `LabelOf` keeps its contract: `ArgumentNullException` for null; the same label or `null` as now for every
  string.
- R6: `LabelOf` allocates no enumerator, no substring and no lower-case copy: it reads the name in place, lowering
  `A`–`Z` per character. A name whose part after the prefix is only `a`–`z` / `0`–`9` in lower case is returned as one
  `Substring`; otherwise the plain characters before the first `_` or upper-case letter are copied in one
  `Append(string, int, int)` into a builder of capacity 36, and the rest decoded per character.
- R7: `_x` takes four hexadecimal digits (either case) parsed in place, without `ushort.TryParse` on a substring.
- R8: The canonical-form check no longer re-encodes the label. A decoded name is rejected exactly when the current
  re-encoding check rejects it: the label is empty, or an `_x` encodes a character that has a shorter form
  (`a`–`z`, `A`–`Z`, `0`–`9`, `:`, `-`, `.`, `_`). The other cases the check covers are already implied by the decoding
  rules and the length limit of 40 (encoded part at most 36; names compared ignoring case).
  Checked before the spec: the current decoding with the re-encoding check replaced by these two rules gave the same
  result as the current `LabelOf` for 400 000 pseudo-random names (two seeds; about 22 000 accepted), including `_x`
  forms of the shorter-form characters and upper-case hexadecimal.

## 3. Design

### 3.1 Public API

None changed. A private constant may name the limit 36.

### 3.2 Behavioral contract

- Encoding unchanged: `a`–`z`, `0`–`9` as is; `:` `_c`; `-` `_h`; `.` `_d`; `_` `_u`; `A`–`Z` `_k` + lower case;
  any other UTF-16 code unit `_x` + four lower-case hexadecimal digits (as `ToString("x4")`, invariant).
- The limit is unchanged: the encoded part may have 36 characters; a label whose encoded part would have more
  returns `false` (checked before appending, which gives the same answer as appending and then checking).
- Thread safety: the method keeps no state.

### 3.3 Structure

`CorrectEqn.Core/EquationReference.cs`, `TryGetBookmarkName` only:

1. Null check, empty check as now; `label.Length > 36` returns `false`.
2. Find the index of the first character outside `a`–`z` / `0`–`9`. None: return `Prefix + label` when the length is
   at most 36, else `false`. More than 36 plain characters before it: `false`.
3. `new StringBuilder(Prefix.Length + 36)`, `Append(Prefix)`, `Append(label, 0, index)`.
4. For each remaining character, a switch statement appends a `char`, a two-character literal followed by nothing or
   a `char` (`_k`), or `_x` and four hexadecimal digits written as `char`s, after checking that the piece fits.
5. `name = builder.ToString()`.

`LabelOf`:

1. Null check; prefix (ignoring case), length at most 40 and no character above 127, checked with a loop.
2. Find the first index after the prefix holding `_` or `A`–`Z`. None: every character must be `a`–`z` / `0`–`9`
   (else `null`) and the rest non-empty; return `bookmarkName.Substring(Prefix.Length)`.
3. `new StringBuilder(36)`, `Append(bookmarkName, Prefix.Length, index - Prefix.Length)`; decode the rest with the
   current rules, lowering `A`–`Z` first, parsing `_x` digits in place and rejecting an `_x` value with a shorter form.
4. Reject an empty result; return `builder.ToString()`.

- `IsReferable`, `Of` and the other members are unchanged.
- README changes: none.

## 4. Constraints

- Core depends only on the BCL; `net472`, nullable enabled; C# as in the file.
- Do not modify: Core members other than `TryGetBookmarkName` and `LabelOf`, the add-in, existing tests.
- Existing tests whose expectations change: none (`EncodingIsReversibleAndCaseInsensitive`, `EncodingLimit`,
  `NullArgumentsAreRejected` and the rest pass unchanged).

## 5. Non-goals

- No change to `IsReferable` or `Of`.
- No `Span`/`stackalloc` or new package references.

## 6. Implementation freedom

- Names of the constant and locals; how the hexadecimal digits are produced (a lookup string or arithmetic).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Differential test: the current implementation copied into the test file as the reference; 5000 deterministic pseudo-random labels (fixed seed) of length 0–45 over `a z 0 9 A Z : - . _`, space, `é`, `式`, U+FFFF, a lone high and a lone low surrogate, plus the fixed labels of A2 | For each, the same return value and the same `name` as the reference | R1 | Automated |
| A2 | Boundaries of the new paths: 36 plain → `CEq_` + label; 37 plain → false; 37 plain then `:` → false; 33 plain + `A` → true (`_ka` ends at 36); 34 plain + `A` → false; 30 plain + `式` → true (`_x5f0f` ends at 36); 31 plain + `式` → false; `A` first; `式` alone; plain after encoded (`a:b1`) | The reference's result for each (also checked by name in the test) | R1–R4 | Automated |
| A3 | Existing `EquationReferenceTests` | Pass unchanged | R1 | Automated |
| A4 | `tools/Measure-BookmarkNames.ps1 -Dll <Core DLL>` in a fresh process for the Core DLL before the change and after: 1 000 000 calls of `TryGetBookmarkName` each for `eq1`, `eq:navier-stokes`, `eq:E_field` | Time (ns/call) and allocated bytes per call (`AppDomain.MonitoringTotalAllocatedMemorySize`) reported in the completion report (no threshold). Before (Release, 2026-12-17): 107 / 255 / 178 ns, 273 / 794 / 514 B | R2–R4 | Manual (Claude) |
| A5 | Differential test for `LabelOf`: the current implementation copied as the reference; inputs: the names of A1's valid labels, each also in upper case and in random mixed case; 5000 deterministic pseudo-random strings of length 0–45 that start with `CEq_` or `ceq_` (or not) over `a z 0 9 A Z _ c h d u k x f -`, `é`; the existing `RejectsNoncanonicalNames` rows; `_x` with each shorter-form character (`_x0061`, `_x0041`, `_x0031`, `_x003a`, `_x002d`, `_x002e`, `_x005f`) and with upper-case hex (`_X5F0F`, `_x5F0f`); `CEq_` alone | For each, the same label or `null` as the reference | R5–R8 | Automated |
| A6 | The same script: 1 000 000 calls of `LabelOf` for the names of A4's labels | Time and bytes per call reported (no threshold). Before: 311 / 684 / 544 ns, 506 / 1123 / 810 B | R6–R8 | Manual (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

The change is two methods (`TryGetBookmarkName` and `LabelOf`) and their tests; Claude implements it directly. No Word
check is needed: the add-in calls both with the same results (A1, A5). `tools/Measure-BookmarkNames.ps1` (A4, A6) is
added with a row in the Project layout table of `docs/DEVELOPMENT.md`.

## 9. Open questions

- None.
