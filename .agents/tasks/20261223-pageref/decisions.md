# Decisions: 20261223-pageref

- [Codex] One field-code generator `EquationFields.ReferenceCode(name, page)` keeps the exact REF and PAGEREF forms.
- [Codex] Each rename target keeps its page flag with the field, so the rewrite needs no second COM lookup of the type.
- [Codex] `Test-PageReferences.ps1` runs P1-P7 as independently selectable cases on one shared setup.
- [Claude] P6 checks the two added revisions by type and text (`1 [2], 2 [\pageref{eq:a}]`), after the spec fix.
