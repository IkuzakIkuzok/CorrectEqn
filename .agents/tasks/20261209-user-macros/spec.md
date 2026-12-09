# User-defined macros

- Status: Approved
- Task ID: 20261209-user-macros
- Branch: agents/user-macros

---

## 1. Objective

Users write their own shorthand commands in LaTeX (`\R` for `\mathbb{R}`, `\abs{x}`, `\tr`). Writing `\newcommand`
in every selection is impractical, so the add-in keeps a per-user macro definition file that is applied to every
conversion. Success: a macro defined once in the file converts in any document, and the converted equation is the
same as if the user had typed the expansion (the document does not depend on the file).

## 2. Requirements

- R1: Core parses a macro definition text made of `\newcommand`, `\renewcommand` and `\DeclareMathOperator`
  definitions and rejects anything else with a position.
- R2: Core expands the defined macros in the selection body before parsing, with LaTeX-like argument and token rules.
- R3: Errors inside an expansion are reported at the macro call in the selection; endless expansion is stopped with
  an error.
- R4: The add-in reads the definition file at every conversion (edits apply without restarting Word); a missing file
  means no macros.
- R5: A ribbon button opens the definition file in Notepad, creating it with an explanatory comment first if missing.
- R6: Without a definition file (or with an empty one), every conversion behaves exactly as before.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.
> Rule of thumb: **every externally observable decision** is made here.

### 3.1 Public API

```csharp
namespace CorrectEqn.Core;

public enum LatexErrorKind
{
    // existing members unchanged, then:
    InvalidMacroDefinition, // the definition text is not valid; Position is an offset in the definition text
    MacroExpansionLimit,    // more than 1000 macro expansions in one selection; Position is the outermost call
}

// An immutable set of macro definitions.
public sealed class LatexMacros
{
    public static LatexMacros Empty { get; }
    // Throws LatexConversionException(InvalidMacroDefinition) for invalid text.
    public static LatexMacros Parse(string definitions);
}

public static class OmmlConverter
{
    public static XElement Convert(LatexInput input);                     // unchanged; same as Convert(input, LatexMacros.Empty)
    public static XElement Convert(LatexInput input, LatexMacros macros);
}
```

### 3.2 Behavioral contract

Definition text (`LatexMacros.Parse`):

- Allowed at the top level: whitespace, `%` comments (to the end of the line), and these definitions:
  - `\newcommand{\name}{body}` and `\newcommand{\name}[n]{body}` with n = 1–9. The name may also be written
    without braces (`\newcommand\name{body}`). `\newcommand*` is accepted and means the same.
  - `\renewcommand` with the same forms.
  - `\DeclareMathOperator{\name}{text}`, which means `\newcommand{\name}{\operatorname{text}}` (including the
    "already defined" check below).
- `name` is a control word (letters `a`–`z`, `A`–`Z`, case-sensitive). A defined macro takes precedence over the
  built-in command of the same name.
- "Already defined" check, following LaTeX as far as CorrectEqn can know:
  - A name is *known* when it is a built-in command (every control word that the parser accepts as a command: the
    names in the `LatexSymbols` tables and the commands the parser handles itself, such as `frac`, `sqrt`, `text`,
    `begin`, `end`, `left`, `right`, `middle`, `tag`, `label`, `quad`, `operatorname`, `limits`) or was defined
    earlier in the same text.
  - `\newcommand` / `\DeclareMathOperator` of a known name → `InvalidMacroDefinition` (LaTeX's "already defined").
  - `\renewcommand` of a known name redefines it (`\renewcommand{\vec}[1]{\mathbf{#1}}`); a later definition
    replaces an earlier one.
  - `\renewcommand` of a name that is not known is also accepted: CorrectEqn cannot tell an undefined name from a
    LaTeX command it does not support (`\renewcommand{\boxed}...` is valid LaTeX).
- In a body, `#1`–`#n` stand for the arguments. Braces in the body must balance; `\{` `\}` `\#` `\%` are escaped
  characters and do not count.
- `InvalidMacroDefinition` (Position = offset of the offending definition or token in the definition text) for:
  any other top-level text (e.g. `\def`, `\usepackage`, stray characters); a name that is not a control word; n
  outside 1–9; an optional-argument default (`[2][x]`); unbalanced braces; `#` not followed by a digit 1–n;
  `\DeclareMathOperator*`; `\newcommand` / `\DeclareMathOperator` of a known name; a definition cut off by the
  end of the text.
- `null` → `ArgumentNullException`. Empty or comment-only text → a set with no macros.

Expansion (inside `OmmlConverter.Convert(input, macros)`, before parsing):

- Applies to the whole body outside `%` comments, including inside `\text{…}`, `\tag{…}` and `\operatorname{…}`
  (as in LaTeX). `LatexInputReader` is not affected: delimiters and display environments are detected on the
  selection as typed.
- A call is a control word whose name is defined. Whitespace after the control word is skipped (as in TeX).
- Each argument is the next braced group (outer braces removed) or, after skipping whitespace, the next single token
  (one character, one surrogate pair, or one control sequence). End of input, `}`, or a missing argument →
  `MissingArgument` with Detail `\name`, at the call.
- `#k` in the body is replaced by argument k. The result is expanded again (macros in the body and in arguments are
  expanded). More than 1000 expansions in one selection → `MacroExpansionLimit` at the outermost call.
- Token boundaries are kept: a control word produced by an expansion is never joined with the following letters.
  With `\newcommand\a{\alpha}`, `\a b` converts as `\alpha b` (α then b), not `\alphab`.
- Error positions: a position inside text produced by an expansion is reported as the start of the outermost call in
  the body; other positions are unchanged (still relative to the body, as today).
- `macros` null → `ArgumentNullException`.
- Thread safety: `LatexMacros` is immutable and may be shared.

Add-in:

- Definition file: `%APPDATA%\CorrectEqn\macros.tex` (`Environment.SpecialFolder.ApplicationData`), UTF-8 (BOM
  optional). Read at the start of every conversion. A missing file means `LatexMacros.Empty`.
- Read failure (I/O, access) → error message 「マクロ定義ファイルを読み込めませんでした。」 + newline + the exception
  message + newline + the path; nothing is converted.
- `InvalidMacroDefinition` → 「マクロ定義ファイルの {line} 行目に誤りがあります。」 + newline + the path + newline +
  the same 20-character context with 「⟨ここ⟩」 that conversion errors use, taken from the definition text
  (line = 1 + number of `\n` before Position); nothing is converted.
- `MacroExpansionLimit` → 「マクロの展開が終わりません（自分自身を呼び出していませんか）。」 with the usual context
  from the selection.
- Ribbon: a second button in the existing LaTeX group, after the convert button: id `EditMacros`, label
  「マクロ定義」, normal size, no image, screentip 「よく使うコマンドを定義するファイルを開きます」.
  On click: create the folder if needed; if the file does not exist, write this text (UTF-8 without BOM):

  ```
  % CorrectEqn のマクロ定義ファイルです。
  % \newcommand・\renewcommand・\DeclareMathOperator で定義できます。
  % 保存すると、次の変換から使われます。
  % 例:
  % \newcommand{\R}{\mathbb{R}}
  % \newcommand{\abs}[1]{\left|#1\right|}
  % \DeclareMathOperator{\tr}{tr}
  ```

  Then start `notepad.exe` with the path. Failures → 「マクロ定義ファイルを開けませんでした。」 + newline + the
  exception message.

### 3.3 Structure

- Project / namespace: `CorrectEqn.Core` (`LatexMacros` and expansion in a new file `LatexMacros.cs`),
  `CorrectEqn` (file handling and ribbon).
- `OmmlConverter.Convert(input, macros)` expands, then runs `LatexParser` on the expanded text, mapping error
  positions back. `LatexParser` itself does not know about macros.
- `LatexSelectionConverter` loads the file and passes the macros; `LatexRibbon` gets a second callback.

## 4. Constraints

- Compatibility: net472, LangVersion 14. Existing public API and behavior unchanged (only additions).
- Dependencies: none added.
- Do not modify: `ThisAddIn.Designer.cs`, `ThisAddIn.Designer.xml`, `Properties/*`, the signing settings in
  `CorrectEqn.csproj`.
- Conventions: `.editorconfig`; English code and comments; `dotnet format --verify-no-changes --severity info` passes.
- Design rules (docs/DEVELOPMENT.md):
  - `CorrectEqn.Core` must not reference Office or VSTO assemblies and does no file I/O for macros; it takes the
    definition text as a string. All LaTeX knowledge (definition syntax, expansion) lives in Core; the add-in only
    reads the file, opens Notepad, and shows messages.
  - The add-in writes nothing to the document except the converted equation; macros leave no trace in the document.
  - Japanese only in user-facing strings in the add-in; Core error details stay as they are (command names).
  - No third-party LaTeX libraries.
- Docs: update `README.md` and `README.ja.md` (move macros out of "Not supported" into a new "Macros" section that
  describes the file, the button, the accepted forms, and that `\newcommand` in a selection is still not supported),
  and add `LatexMacros.cs` to the file table in `docs/DEVELOPMENT.md`.

## 5. Non-goals

- `\newcommand` / `\def` written inside the selection (still `UnsupportedCommand`).
- `\def`, `\let`, `\DeclareMathOperator*`, optional arguments with defaults, `\newenvironment`.
- Per-document macros, or more than one definition file.
- A built-in editor dialog, file watching, or caching the parsed file between conversions.
- Macros affecting delimiter / display-environment detection in `LatexInputReader`.
- Refactoring `LatexParser` beyond what the position mapping needs (preferably no change at all).

## 6. Implementation freedom

> Anything not externally observable belongs here by default. Record each decision as one line in decisions.md.

- How expansion and the position map are implemented (e.g. building the expanded string with segment records).
- How the set of known built-in names is obtained (it must stay in step with what the parser accepts; a single
  source is preferred over a hand-copied list).
- How a token boundary is kept (e.g. inserting a space after a control word when the next character is a letter;
  the parser ignores whitespace).
- Splitting and naming of internal types and methods; test helper structure.

## 7. Acceptance criteria

> Define test cases **before implementation**. Codex implements these as tests.

Definitions below are given as `LatexMacros.Parse` input; "same as X" means the converted XML equals
`OmmlConverter.Convert` of X without macros (compare with `XNode.DeepEquals`).

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | `\newcommand{\R}{\mathbb{R}}`, body `x\in\R` | same as `x\in\mathbb{R}` | R1, R2 | Automated |
| A2 | `\newcommand\abs[1]{\left|#1\right|}`, body `\abs{x+1}` | same as `\left|x+1\right|` | R1, R2 | Automated |
| A3 | `\newcommand{\pair}[2]{(#1,#2)}`, body `\pair a{bc}` and `\pair{a} {bc}` | both same as `(a,bc)` | R2 | Automated |
| A4 | `\DeclareMathOperator{\tr}{tr}`, body `\tr A` | same as `\operatorname{tr}A` | R1 | Automated |
| A5 | `\renewcommand{\vec}[1]{\mathbf{#1}}`, body `\vec{v}` | same as `\mathbf{v}` | R1, R2 | Automated |
| A6 | `\newcommand\a{\alpha}`, body `\a b` | same as `\alpha b` (no UnsupportedCommand `\alphab`) | R2 | Automated |
| A7 | `\newcommand\R{\mathbb{R}}` and `\newcommand\Rn{\R^n}`, body `\Rn` | same as `\mathbb{R}^n` | R2 | Automated |
| A8 | `\newcommand\R{\mathbb{R}}`, body `\text{\R}` | same as `\text{\mathbb{R}}` | R2 | Automated |
| A9 | `\newcommand\R{\mathbb{R}}`, body `a % \R` | same as `a` | R2 | Automated |
| A10 | `\newcommand\x{X}`, body `\xi` | same as `\xi` (only whole control words are calls) | R2 | Automated |
| A11 | `\newcommand*{\R}{\mathbb{R}}` and comments / blank lines around | parses; A1 holds | R1 | Automated |
| A12 | Empty text, and text with only comments | `Parse` succeeds; any body converts the same as `Convert(input)` | R6 | Automated |
| A13 | `LatexMacros.Empty` with every existing test body | (existing tests keep passing through the unchanged `Convert(input)`) | R6 | Automated |
| A14 | Invalid definitions: `\def\x{y}`, `\usepackage{amsmath}`, `x`, `\newcommand{x}{y}`, `\newcommand{\x}[0]{y}`, `\newcommand{\x}[10]{y}`, `\newcommand{\x}[2][a]{#1#2}`, `\newcommand{\x}{{y}`, `\newcommand{\x}[1]{#2}`, `\newcommand{\x}{#}`, `\DeclareMathOperator*{\x}{y}`, `\newcommand\x{a}\newcommand\x{b}`, `\newcommand\x{a}\DeclareMathOperator{\x}{b}`, `\newcommand{\x}` | `InvalidMacroDefinition`; Position checked for at least `x` (0), the duplicate (offset of the second definition), and `\newcommand{\x}[1]{#2}` (inside the definition, ≥ 0 and ≤ text length) | R1 | Automated |
| A14b | `\newcommand{\name}{x}` for each of `alpha frac sum sin lim vec mathbb begin end left right middle tag notag text quad overbrace langle big sqrt operatorname label limits` | `InvalidMacroDefinition` (known built-in) | R1 | Automated |
| A14c | `\renewcommand{\R}{\mathbb{R}}` (name not known), body `\R` | parses; same as `\mathbb{R}` | R1 | Automated |
| A14d | `\newcommand\x{a}` then `\renewcommand\x{b}`, body `\x` | same as `b` | R1 | Automated |
| A14e | `\DeclareMathOperator{\Tr}{Tr}` then `\renewcommand{\Tr}{T}`, body `\Tr` | same as `T` | R1 | Automated |
| A15 | `\newcommand{\x}{\{#\}}`-style escapes: `\newcommand{\lb}{\{}`, body `\lb a\}` | parses; same as `\{a\}` | R1 | Automated |
| A16 | `\newcommand\abs[1]{|#1|}`, body `a+\abs` and `a+\abs}` | `MissingArgument`, Detail `\abs`, Position 2 | R2, R3 | Automated |
| A17 | `\newcommand\x{\foo}`, body `ab\x` | `UnsupportedCommand`, Position 2 (the call) | R3 | Automated |
| A18 | `\newcommand\x{\x}`, body `a\x`; and `\newcommand\x{\y}` + `\newcommand\y{\x}` | `MacroExpansionLimit`, Position 1 | R3 | Automated |
| A19 | `\newcommand\x{a}`, body `\x+\foo` | `UnsupportedCommand`, Position 3 (unexpanded text keeps its position) | R3 | Automated |
| A20 | `Parse(null)`, `Convert(input, null)` | `ArgumentNullException` | 3.2 | Automated |
| A21 | Add-in, no `macros.tex`: convert `$x^2$` | converts as before | R4, R6 | Manual: rename the file away, convert |
| A22 | Click 「マクロ定義」 with no file | folder and file created with the template; Notepad opens it | R5 | Manual |
| A23 | Add `\newcommand{\R}{\mathbb{R}}`, save, convert `$x\in\R$` without restarting Word | ℝ appears; the document has no trace of the macro | R4 | Manual |
| A24 | Add a line `\def\x{y}` on line 9, convert anything | 「マクロ定義ファイルの 9 行目に誤りがあります。」 with path and context; nothing converted | R4 | Manual |
| A25 | `\newcommand\x{\x}`, convert `$\x$` | the expansion-limit message; nothing converted | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

A21–A25 are checked by hand in Word.

## 9. Open questions

- (none; the choices the human should confirm are listed in the presentation of this spec)
