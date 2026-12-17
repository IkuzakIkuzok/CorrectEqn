# Encode bookmark names without a string per character

- Status: Draft
- Task ID: 20261217-bookmark-name-alloc
- Branch: agents/bookmark-name-alloc (from agents/label-name-check, which changes the same test file)

---

## 1. Objective

`EquationLabels.TryGetBookmarkName` (`CorrectEqn.Core/EquationReference.cs:84`) builds the name with a switch
expression that yields a string per character: `c.ToString()` for every letter and digit (the common case), a
concatenation for each upper-case letter (`"_k" + …`) and a formatted number for the others (`"_x" + ….ToString("x4")`).
The `StringBuilder` starts at its default capacity and grows, and the result is a second concatenation
(`Prefix + encoded`). Requested by the human: no allocation per character, a sized builder, and a label that needs no
encoding copied in one piece. Success: the same result for every input, with one string for a label that needs no
encoding and one builder of fixed capacity otherwise.

## 2. Requirements

- R1: Same contract as now for every input: `ArgumentNullException` for null; `false` and `name == null` for an empty
  label or when the encoded label would exceed 36 characters; otherwise `true` and the same name as the current
  implementation.
- R2: A label made only of `a`–`z` and `0`–`9`, of at most 36 characters, is returned as `Prefix + label`, with no
  builder.
- R3: Otherwise the characters before the first one that needs encoding are copied in one `Append(string, int, int)`,
  and the rest are encoded one by one without creating a string per character.
- R4: The builder is created with capacity `Prefix.Length + 36` (40) and never grows: each piece's length is checked
  before it is appended.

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

1. Null check, empty check as now.
2. Find the index of the first character outside `a`–`z` / `0`–`9`. None: return `Prefix + label` when the length is
   at most 36, else `false`. More than 36 plain characters before it: `false`.
3. `new StringBuilder(Prefix.Length + 36)`, `Append(Prefix)`, `Append(label, 0, index)`.
4. For each remaining character, a switch statement appends a `char`, a two-character literal followed by nothing or
   a `char` (`_k`), or `_x` and four hexadecimal digits written as `char`s, after checking that the piece fits.
5. `name = builder.ToString()`.

- `LabelOf` and the other members are unchanged.
- README changes: none.

## 4. Constraints

- Core depends only on the BCL; `net472`, nullable enabled; C# as in the file.
- Do not modify: other Core members, the add-in, existing tests.
- Existing tests whose expectations change: none (`EncodingIsReversibleAndCaseInsensitive`, `EncodingLimit`,
  `NullArgumentsAreRejected` and the rest pass unchanged).

## 5. Non-goals

- No change to `LabelOf` (its `Substring`, `ToLowerInvariant` and builder), `IsReferable` or `Of`.
- No `Span`/`stackalloc` or new package references.

## 6. Implementation freedom

- Names of the constant and locals; how the hexadecimal digits are produced (a lookup string or arithmetic).

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Differential test: the current implementation copied into the test file as the reference; 5000 deterministic pseudo-random labels (fixed seed) of length 0–45 over `a z 0 9 A Z : - . _`, space, `é`, `式`, U+FFFF, a lone high and a lone low surrogate, plus the fixed labels of A2 | For each, the same return value and the same `name` as the reference | R1 | Automated |
| A2 | Boundaries of the new paths: 36 plain → `CEq_` + label; 37 plain → false; 37 plain then `:` → false; 33 plain + `A` → true (`_ka` ends at 36); 34 plain + `A` → false; 30 plain + `式` → true (`_x5f0f` ends at 36); 31 plain + `式` → false; `A` first; `式` alone; plain after encoded (`a:b1`) | The reference's result for each (also checked by name in the test) | R1–R4 | Automated |
| A3 | Existing `EquationReferenceTests` | Pass unchanged | R1 | Automated |
| A4 | Timing, 1 000 000 calls each for `eq1`, `eq:navier-stokes`, `eq:E_field`, before and after (Release Core DLLs, same process run twice) | Reported in the completion report (no threshold) | R2–R4 | Manual (Claude) |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

The change is one method and its tests; Claude implements it directly. No Word check is needed: the add-in calls the
method with the same results (A1).

## 9. Open questions

- None.
