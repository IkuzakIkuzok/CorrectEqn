# Decisions: 20261220-anchor-label-rows

- [Codex] `FindEquationArray` selects the sole equation array with `foreach`, so `ReadRows` keeps its loop structure.
- [Codex] `ContainsOnlyShapeAnchors` holds the 3.2 test, so the short-circuit order (text, length, shapes) is explicit.
- [Claude] A6 wording in spec section 7 corrected to match the check: the reference is inserted before `end`, so paragraph 3 reads `(1) end`.
