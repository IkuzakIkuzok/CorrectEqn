# Decisions: 20261215-layout-chains

- [Claude] The samples of 3.3 are split: tools/render-samples/layout-chains.tsv (M3, safe with f55a1e0 and the new build) and layout-chains-deep.tsv (M2, new build only), because f55a1e0 accepts \hat, \overline, \boxed and \underline at 123/61 levels without breakers and Word would not finish laying them out.
- [Claude] tools/Measure-EquationLayout.ps1 times EnhMetaFileBits only (saving the PNG is not timed), and logs a conversion error as a line instead of stopping, so one samples file can be run with builds that reject some inputs.
- [Codex] Placed `BreakLayoutChains` and `MaxUnbrokenSteps` in `OmmlNesting` (keeps nesting logic together).
- [Codex] Used reverse document order and a dictionary of maximum path heights (avoids recursion and preserves the innermost steps).
- [Codex] Shared `Omml.ZeroSizePhantom()` with `Sideset` (ensures identical breaker XML).
- [Codex] Extended `NestingLimitTests` with independent XML and path assertions (verifies observable conversion results).
- [Codex] Added coverage for `sSubSup`, `limUpp`, and competing sibling paths (covers all ten chain structures and maximum-height propagation).
- [Codex] (revision 3) Retained the existing algorithm and breaker construction (revision 3 changes only the threshold).
- [Codex] (revision 3) Retained the existing test helpers and renamed the deep-chain test to reflect six steps (preserves independent verification of the output).
