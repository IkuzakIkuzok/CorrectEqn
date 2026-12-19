# Decisions
- `using` directives were added only for sibling namespaces a file refers to (parent namespaces resolve without one) and sorted by `dotnet format`; `using static CorrectEqn.Core.LatexSymbols` in three parser parts became `CorrectEqn.Core.Latex.LatexSymbols`.
- `ThisAddIn.cs` (root, not generated) received the `using` directives of the folders it creates objects from.
- `tools/Compare-ConversionOutputs.ps1` skips string literals that `Regex.Unescape` cannot read (such as `\U0001D465`): the script failed on them on `main` too, which blocked A5. Recursion skips `bin` and `obj`.
- The folder rule and the folder table go into DEVELOPMENT "Project layout", before the file table.
