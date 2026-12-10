# English user interface

- Status: Approved
- Task ID: 20261210-ui-language
- Branch: agents/ui-language

---

## 1. Objective

All user-facing text of the add-in (ribbon, messages, dialogs, undo entry, macro-file template) is Japanese, so the
English README has to quote Japanese UI. Show the UI in English unless Office is displayed in Japanese, and let each
README describe the UI in its own language.

## 2. Requirements

- R1: With Office's display language Japanese, every text is exactly as now.
- R2: With any other display language, every text is the English of the table in 3.2.
- R3: Nothing else changes: conversion, the document, the macro file's location and reading, and Core.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Choosing the language

- The language is Japanese when Office's UI language
  (`Application.LanguageSettings.LanguageID[MsoAppLanguageID.msoLanguageIDUI]`) is 1041 (ja-JP), and English
  otherwise, including when reading it throws.
- It is read once per Word session, the first time any text is needed (the ribbon asks for its XML at start-up), and
  not read again. Changing Office's display language needs a Word restart anyway.
- No setting, registry key or environment variable to override it.

### 3.2 Texts

Every user-facing string in `LatexRibbon.cs`, `LatexSelectionConverter.cs` and `MacroFile.cs` comes from one string
table with a Japanese and an English version. Japanese = the current text, unchanged. `{0}` = the inserted value as
now (Detail, line number, exception message, path).

| Key (informal) | Japanese (current) | English |
|---|---|---|
| Ribbon: convert button label | LaTeX → 数式 | LaTeX → Equation |
| Ribbon: convert button screentip | 選択した LaTeX を Word の数式に変換します | Convert the selected LaTeX to a Word equation |
| Ribbon: macro button label | マクロ定義 | Macros |
| Ribbon: macro button screentip | よく使うコマンドを定義するファイルを開きます | Open the file that defines your frequently used commands |
| Undo entry | LaTeX → 数式 | LaTeX → Equation |
| Selection not plain text | 文字列のみを選択してください。 | Select text only. |
| `Empty` | 変換する LaTeX が選択されていません。 | No LaTeX is selected. |
| `UnsupportedColor` | 対応していない色の指定です: {0} | Unsupported color specification: {0} |
| `UnsupportedCommand` | 対応していないコマンドです: {0} | Unsupported command: {0} |
| `UnsupportedEnvironment` | 対応していない環境です: {0} | Unsupported environment: {0} |
| `UnbalancedGroup` | 括弧（{ } / \begin…\end / \left…\right）の対応が取れていません。 | Unbalanced brackets ({ } / \begin…\end / \left…\right). |
| `MissingArgument` | 引数が不足しています: {0} | Missing argument: {0} |
| `InvalidDelimiter` | 区切り記号として使えない文字です。 | This character cannot be used as a delimiter. |
| `DoubleScript` | 上付き・下付きが二重になっています。{} で囲んでください。 | Double superscript or subscript. Enclose one of them in {}. |
| `MisplacedToken` | この位置には書けない記号・コマンドです。 | This symbol or command is not allowed here. |
| `DisplayRequiresWholeParagraph` | 別行立て数式は段落全体を選択してから変換してください。 | Select the whole paragraph to convert a display equation. |
| `MacroExpansionLimit` | マクロの展開が終わりません（自分自身を呼び出していませんか）。 | Macro expansion does not end (does a macro call itself?). |
| Error position marker | ⟨ここ⟩ | ⟨here⟩ |
| Unexpected error | 変換中に予期しないエラーが発生しました。 | An unexpected error occurred during conversion. |
| Approximation: intro | このままでは変換できませんが、次のように置き換えると変換できます。 | This cannot be converted as written, but it can be with these replacements: |
| Approximation: removed | （削除） | (removed) |
| Approximation: colour | 色の指定は失われます。 | Color specifications will be lost. |
| Approximation: question | 置き換えて変換しますか？ | Replace and convert? |
| Macro file cannot be opened | マクロ定義ファイルを開けませんでした。 | The macro file could not be opened. |
| Macro file error at line | マクロ定義ファイルの {0} 行目に誤りがあります。 | There is an error in line {0} of the macro file. |
| Macro file cannot be read | マクロ定義ファイルを読み込めませんでした。 | The macro file could not be read. |

- Message layout (line breaks, what follows each text, the "CorrectEqn" caption, icons and buttons) is unchanged.
- Kinds without a text (`_ => exception.Message`) are unchanged. Exception messages from .NET or Word are shown as
  they come.
- The macro-file template (written only when the file does not exist) is in the session's language. English:

  ```latex
  % CorrectEqn macro definitions.
  % Define commands with \newcommand, \renewcommand or \DeclareMathOperator.
  % Saved definitions are used from the next conversion.
  % Examples:
  % \newcommand{\R}{\mathbb{R}}
  % \newcommand{\abs}[1]{\left|#1\right|}
  % \DeclareMathOperator{\tr}{tr}
  ```

  An existing file is never rewritten.

### 3.3 Structure

- Add-in only. One internal string-table type with an abstract member per text and two sealed implementations
  (Japanese, English), so that a text missing in one language does not compile. The three files use it instead of
  literals. The ribbon XML is built from it (the button ids, `imageMso`, sizes and callbacks unchanged).
- Core is not changed.

## 4. Constraints

- Compatibility: net472, LangVersion 14; no new references or packages.
- Do not modify: `CorrectEqn.Core/**`, `CorrectEqn.Core.Tests/**`, generated files (`ThisAddIn.Designer.cs`,
  `ThisAddIn.Designer.xml`, `Properties/*`), the signing settings in `CorrectEqn.csproj`.
- Conventions: `.editorconfig`; English comments; `dotnet format --verify-no-changes --severity info` passes.
- Design rules (docs/DEVELOPMENT.md): Core references no Office assemblies; Japanese appears only in the add-in's
  user-facing strings, now only in the Japanese string table. Update that rule in `docs/DEVELOPMENT.md` to say
  user-facing strings live in the add-in's string table, in Japanese and English.
- Docs:
  - `README.md`: quote the English texts (`LaTeX → Equation`, `Macros`, `⟨here⟩`, the quoted error messages), and add
    one sentence that the add-in is shown in Japanese when Office's display language is Japanese and in English
    otherwise.
  - `README.ja.md`: keep the Japanese texts; add the same sentence in Japanese.

## 5. Non-goals

- Languages other than Japanese and English; a language setting or switch.
- Translating Core's exception messages (`exception.Message` fallbacks) or the README beyond what section 4 "Docs" lists.
- Changing the wording of any Japanese text.
- Rewriting existing macro files.

## 6. Implementation freedom

- Names of the string-table types and members; how the language is cached; how parameters are inserted.

## 7. Acceptance criteria

The add-in has no automated test project; these are checked by build, review and in Word.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Build | the add-in compiles with `-warnaserror`; the Core tests pass unchanged | R3 | Automated |
| A2 | Review (Claude): every Japanese literal in the add-in is in the Japanese table, unchanged; every English text equals 3.2 | no Japanese literal outside the Japanese table; texts match character for character | R1, R2 | Claude |
| A3 | Office in Japanese: Insert tab; convert `$x$`; Ctrl+Z list; select an image and convert; convert `$\foo$`; convert `$\shortmid$`; open マクロ定義 with no `macros.tex` (rename it first) | everything in Japanese exactly as before, including the template comments | R1 | Manual |
| A4 | Office in English (File → Options → Language → Office display language, restart Word): the same steps as A3, plus `$\color{red!50}x$` and a `macros.tex` with an error on line 2 | the English texts of 3.2: `LaTeX → Equation` and `Macros` buttons with their screentips, undo entry `LaTeX → Equation`, "Select text only.", "Unsupported command: \foo" followed by the input with `⟨here⟩`, the approximation dialog with "(removed)" and the color line, "There is an error in line 2 of the macro file.", an English template | R2 | Manual |
| A5 | After A4, conversions | the same equations as in Japanese | R3 | Manual |
| A6 | Office in Spanish: ribbon, convert `$\foo$` | English texts (fallback), as in A4 | R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
```

Plus A2 by Claude and A3–A6 by hand.

## 9. Open questions

- (none) Q1 resolved: the human installed English and Spanish display languages for A4 and A6.
