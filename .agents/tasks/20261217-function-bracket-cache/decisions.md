# Decisions

- [Claude] The record is a value tuple in a `Dictionary<int, ...>` on the parser that creates the probe; the open brackets are a `Stack` of tuples with local functions `Open`, `Close` and `Unmatched`.
- [Claude] The timing test (`FunctionBracketLookaheadIsLinear`) sits in `NestingLimitTests` next to `ExcessiveNestingIsRejectedPromptly`.
- [Claude] Added `RecordedBracketEndsKeepTheLimitOfDeeperProbes` (an input the depth-condition mutant changes, found by the comparison), so the unit tests also catch that mutant, not only A3.
