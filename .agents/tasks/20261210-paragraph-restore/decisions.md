# Decisions

- [Codex] The package is parsed and written with LINQ to XML, preserving whitespace, so every part outside the replaced body is kept as Word wrote it.
- [Codex] Dedicated `ParagraphPackageTests` for the new overload; the `\textit` cases moved back into `ExactCommandTests`.
- [Codex] `RestoreParagraph` renamed `RemoveExtraParagraphMark`, its only remaining job.
- [Claude] A14: the ten-document comparison was rerun with the built `FlatOpcPackage.Create(paragraph, paragraphPackage)` producing the package (scratch script driving Word, PowerShell calling the Core DLL): same result as before implementation.
