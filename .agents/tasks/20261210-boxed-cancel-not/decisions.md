# Decisions

- [Codex] BorderBox and Negation helpers handle the new commands; error Detail is cut from the source text.
- [Codex] Tests are in a dedicated class with explicit expected Unicode values.
- [Claude] Spec amended (human approved): A5 no longer includes \not\prec and \not\succ, which contradicted 3.2; Codex stopped on it correctly. Removed those two test cases.
- [Claude] Simplified Negation: the operand text (one token, or both halves of a surrogate pair) is computed once and used for the lookup, the error Detail and the advance, instead of a nested length expression.
