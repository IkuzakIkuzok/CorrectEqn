# Decisions

- [Claude] The shared numbering row is created before the first line and replaces the last line's row at the end, taking its content; the lines' own rows carry content only.
- [Claude] The tests are in a new file, `MultlineApproximationTests.cs`; A1 compares paragraphs with `XNode.DeepEquals` and the approximation lists as strings.
