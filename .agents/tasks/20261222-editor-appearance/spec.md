# Configurable fonts and colours of the LaTeX editor (editor.json)

- Status: Approved  <!-- Draft → Approved (Claude updates this once the human gives the go-ahead) -->
- Task ID: 20261222-editor-appearance
- Branch: agents/editor-appearance

---

## 1. Objective

The look of the LaTeX editor's text box is fixed in code today (Consolas 11 pt in `LatexEditorCommand`, the bracket
highlight `#FFE38C` in `BracketHighlighter`, the Windows colours for the text and background). Gather these values in
one place and read them from a per-user file, `%APPDATA%\CorrectEqn\editor.json`, with five items: `fontFamily`,
`fontSize`, `background`, `foreground`, `bracketBackground`. Without the file the editor looks exactly as now. The
RichEdit behaviour this relies on was probed first (docs/WORD-BEHAVIOR.md, "Fonts and colours of the editor's text
box"; probes/).

## 2. Requirements

- R1: Each time the editor opens, it reads `%APPDATA%\CorrectEqn\editor.json` and uses its items for the text box.
  Without the file, or with no usable item, the text box is as now: Consolas 11 pt with ANSI_CHARSET, RichEdit's
  default language options, the Windows colours, the bracket highlight `#FFE38C`.
- R2: Each item is used on its own; an item left out, `null`, or not valid (3.2) uses its default. A file that cannot
  be read or is not JSON uses every default. None of this shows a message box or keeps the editor from opening;
  instead the line under the text (the status line) names the items not used, or says that the file could not be
  read, from the opening until the text is first changed or a check finds an error, whichever comes first (3.2).
- R3: `fontFamily` names an installed font family (either its English or its localized name, any letter case). With a
  font of an East Asian charset, every character typed, committed from the IME, inserted or pasted is in that font;
  with any other font, ASCII is in that font and characters it lacks are bound by RichEdit as now (Japanese in
  游ゴシック with Consolas). The same holds for the LaTeX of an existing equation the editor opens with.
- R4: `background` and `foreground` are the text box's background and text colours for every edit path (typing, IME,
  paste, brace completion, undo and redo, deleting all text and typing again) and for the LaTeX of an existing
  equation the editor opens with; `bracketBackground` is the background
  of the highlighted bracket pair. The colours never change the font.
- R5: With a high-contrast theme on when the text box is created, `background`, `foreground` and
  `bracketBackground` are not used (Windows colours; no bracket highlight, as now). The font items are used.
- R6: The user guide (USAGE.md, USAGE.ja.md) describes the file; docs/DEVELOPMENT.md records the font and colour
  rules.

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Public API

Core (`CorrectEqn.Core/Editor/EditorAppearanceSettings.cs`, namespace `CorrectEqn.Core.Editor`):

```csharp
// The items of editor.json as written by the user; null for an item left out, null or not valid.
public sealed class EditorAppearanceSettings
{
    public static EditorAppearanceSettings Empty { get; }   // every item null, Unreadable false, IgnoredItems empty
    public string? FontFamily { get; }        // trimmed, not empty
    public double? FontSize { get; }          // points, 6 to 72
    public int? Background { get; }           // 0xRRGGBB
    public int? Foreground { get; }           // 0xRRGGBB
    public int? BracketBackground { get; }    // 0xRRGGBB
    public bool Unreadable { get; }                  // the text is not a JSON object the reader accepts
    public IReadOnlyList<string> IgnoredItems { get; }   // keys present but not used, as written, in ordinal order
    public static EditorAppearanceSettings Parse(string text);
}
```

Add-in (`CorrectEqn/Editor/EditorAppearance.cs`, namespace `CorrectEqn.Editor`, internal):

```csharp
// The resolved look of the editor's text box.
internal sealed class EditorAppearance
{
    internal static EditorAppearance Default { get; }    // From(EditorAppearanceSettings.Empty)
    internal static string FilePath { get; }             // %APPDATA%\CorrectEqn\editor.json
    internal string FontFamily { get; }                  // an installed family's Name (localized, as FontFamily.Name gives it)
    internal float FontSize { get; }                     // points
    internal byte CharSet { get; }                       // 128, 129, 134, 136, or 0
    internal Color? Background { get; }
    internal Color? Foreground { get; }
    internal Color BracketBackground { get; }
    internal bool Unreadable { get; }                    // the file exists but could not be read, or is not JSON
    internal IReadOnlyList<string> IgnoredItems { get; } // keys not used, as written, in ordinal order
    internal string? Notice { get; }                     // the status-line text for these (UiStrings.Current), or null
    internal static EditorAppearance Load();             // Load(FilePath)
    internal static EditorAppearance Load(string path);  // never throws
    internal static EditorAppearance From(EditorAppearanceSettings settings);
    internal Font CreateFont();                          // FontFamily, FontSize, Regular, Point, CharSet; the caller disposes it
}
```

Changed signatures:

- `LatexTextBox`: `internal LatexTextBox(EditorAppearance appearance)`; the parameterless constructor stays and is
  `this(EditorAppearance.Default)` (the checks create the box through it).
- `EditorWindow(Word.Application application, EditorAppearance appearance, (bool Covers, LatexMacros Macros)?
  checkInputs, string? initialText)` replaces the `Font editorFont` parameter; it creates
  `new LatexTextBox(appearance)` with the same `Dock` and `TabIndex` as now.
- `BracketHighlighter` takes the highlight colour from the text box's appearance instead of its `Highlight` constant.
- `LatexEditorCommand.Show` calls `EditorAppearance.Load()` where it now creates the Consolas font, and passes the
  result to `EditorWindow`.

### 3.2 Behavioural contract

**`EditorAppearanceSettings.Parse(text)`**

- `text` null: `ArgumentNullException`. Any other string: never throws.
- A leading U+FEFF is removed. The rest is read with `DataContractJsonSerializer` into
  `Dictionary<string, object?>` with `UseSimpleDictionaryFormat = true`, as `UpdateSettings` reads update.json (Core
  references `System.Runtime.Serialization`). If that throws or gives null, the result has every item null,
  `Unreadable` true and no `IgnoredItems`. Results of that serializer copied from `probes/result-json-reading.txt` (these hold for the parser and are
  not to be changed by it): `{"a": 1,}` and ` {"a": 1} ` are read; `[]` gives no items (not `Unreadable`); `""`, `{`,
  `"x"`, `{'a': 1}`, `{"a": 1} x` and a duplicated key throw; numbers come as `Int32`, `Int64` or `Decimal`
  (`1e1` as `Decimal` 10); an object value comes as `Object`, an array as `Object[]`.
- Keys are matched exactly (case-sensitive). A key other than the five is not used and is in `IgnoredItems`, so
  that `FontSize` is reported.
- A value `null` is the same as the key left out (not in `IgnoredItems`).
- `fontFamily`: a string; leading and trailing white space removed; empty after that is not valid. Whether the
  family is installed is not checked here.
- `fontSize`: a number (`Int32`, `Int64`, `Decimal` or `Double`) from 6 to 72 inclusive; fractions allowed. A string
  such as `"11"` is not valid.
- `background`, `foreground`, `bracketBackground`: a string of exactly `#` and six hexadecimal digits (either case),
  read as `0xRRGGBB`. Anything else (`"red"`, `"#FFF"`, `"FFE38C"`, `"#1E1E1E "`, a number) is not valid.
- The key of each value that is not valid is in `IgnoredItems`; the other items are used. `IgnoredItems` holds each
  key once, sorted with `StringComparer.Ordinal`.

**`EditorAppearance`**

- `Load(path)`: reads the whole file with `File.ReadAllText(path)` (UTF-8, or the encoding its byte order mark
  names). `FileNotFoundException` or `DirectoryNotFoundException`: `Default`, nothing logged. Any other exception:
  `Default`'s values with `Unreadable` true, the exception logged with `DebugLog.Exception`. Otherwise
  `From(EditorAppearanceSettings.Parse(text))`; the unused items are also written with `DebugLog.Write`. It never
  throws.
- `From(settings)` (it never throws for any settings):
  - Family: when `settings.FontFamily` is null (the key left out, `null`, or not valid; a value not valid is already in
    `IgnoredItems`), Consolas, and nothing is added. Otherwise that name if `new FontFamily(name)` succeeds and
    `IsStyleAvailable(FontStyle.Regular)`; if not, Consolas, and `fontFamily` is added to `IgnoredItems` (keeping the
    ordinal order). Only an item written in the file can be in `IgnoredItems`. `FontFamily` is the created family's `Name`, so `MS Gothic` gives `ＭＳ ゴシック`
    (`probes/result-font-names.txt`).
  - `FontSize`: `settings.FontSize`, else 11.
  - `CharSet`: GDI `EnumFontFamiliesEx` with `DEFAULT_CHARSET` and the family's `Name` lists the family's charsets;
    the first of 128, 129, 134, 136 in that order that is listed, else 0. Results to expect
    (`probes/result-east-asian-fonts.txt`): Consolas, Cascadia Mono, Courier New 0; BIZ UDゴシック, 游ゴシック,
    ＭＳ ゴシック 128; Malgun Gothic 129; Microsoft YaHei, SimSun 134; Microsoft JhengHei 136.
  - `Background`, `Foreground`: the colour, or null. `BracketBackground`: the colour, else `#FFE38C`.
- `Unreadable` is copied from the settings (or set by `Load` as above).
- `Notice`: when `Unreadable`, `UiStrings.Current.EditorAppearanceUnreadable`; else when `IgnoredItems` is not empty,
  `string.Format(UiStrings.Current.EditorAppearanceIgnored, string.Join(", ", IgnoredItems))`; else null.
- `Default` has Consolas, 11, charset 0, no colours, `#FFE38C`, `Unreadable` false, no `IgnoredItems`, `Notice` null.
- UI thread only; no state is shared between instances; `Load` keeps nothing open.

**`LatexTextBox`**

- The constructor sets `Font` to `appearance.CreateFont()` before the handle exists; the text box owns that font and
  disposes it in `Dispose`. It never sets the `ForeColor` property (with a colour set before the handle exists, or
  when the handle is created again, it loses the font: `probes/font-order.ps1`).
- `OnHandleCreated` (after `base`), each time a handle is created:
  1. when `CharSet` is not 0: `EM_SETLANGOPTIONS` with the options from `EM_GETLANGOPTIONS` less `IMF_AUTOFONT`
     (0x2), so that every character stays in the font (`probes/result-east-asian-variants.txt`). With charset 0 the
     options are not changed.
  2. unless `SystemInformation.HighContrast`: `Background` set as `BackColor`; `Foreground` set with
     `EM_SETCHARFORMAT` and a `CHARFORMAT2W` with only `CFM_COLOR`, first `SCF_ALL` then `SCF_DEFAULT`
     (`probes/color-setters.ps1`, "CharFormat").
- Nothing else changes: an item left out leaves that property as it is now.
- Text set before the handle exists (`EditorWindow` sets an existing equation's LaTeX in its constructor) gets the
  font and the colour as typed text does; no extra step is needed (`probes/result-initial-text.txt`: BIZ UDゴシック and
  Malgun Gothic, every character in the font with #D4D4D4; Consolas, ASCII in Consolas and Japanese in 游ゴシック;
  re-applying the font to all text changed nothing).

**`EditorWindow` status line** (the `Label` under the text):

- At the end of the constructor (after an existing equation's LaTeX has been set), when `appearance.Notice` is not
  null, the status line shows it, in place of `EditorCheckUnavailable` when the live check is unavailable. The notice
  is then "pending".
- The first `TextChanged` of the text box after the constructor ends the notice. The status line then shows what it
  shows without a notice: `EditorCheckUnavailable` when the live check is unavailable (at once), else the result of
  the next check.
- While the notice is pending, a check result without an error (including the empty-text case) leaves the notice
  shown; a check result with an error shows the error, as now, and ends the notice. (An existing equation's LaTeX is not checked until the first edit: the text set in the
  constructor raises no `TextChanged`. Corrected after review; see probes/result-initial-check-paths.txt.)
- Without a notice the status line behaves as now.

**`UiStrings`** (new members, both languages):

| Member | Japanese | English |
|---|---|---|
| `EditorAppearanceIgnored` (format, `{0}` the keys) | `editor.json の次の項目は使用しませんでした: {0}` | `These items of editor.json were not used: {0}` |
| `EditorAppearanceUnreadable` | `editor.json を読み込めなかったため、既定の設定を使います。` | `editor.json could not be read; the default settings are used.` |

**`BracketHighlighter`**: highlights with `BracketBackground` (as a COLORREF) where it now uses `0x8CE3FF`; in high
contrast it highlights nothing (as now). The clearing to `tomAutoColor` is unchanged: an automatic background is drawn
in the text box's `BackColor` (probe, docs/WORD-BEHAVIOR.md).

### 3.3 Structure

- `CorrectEqn.Core/Editor/EditorAppearanceSettings.cs` (new) and `CorrectEqn.Core.Tests/EditorAppearanceSettingsTests.cs`
  (new). `CorrectEqn.Core/CorrectEqn.Core.csproj`: `<Reference Include="System.Runtime.Serialization" />` in an
  `ItemGroup`.
- `CorrectEqn/Editor/EditorAppearance.cs` (new; the GDI `EnumFontFamiliesEx` declaration in it). Added to
  `CorrectEqn.csproj` as a one-line `Compile` item next to the other `Editor\` items (the file keeps its layout: no
  final newline).
- Changed: `CorrectEqn/Editor/LatexTextBox.cs`, `BracketHighlighter.cs`, `EditorWindow.cs` (the appearance and the
  status-line notice), `CorrectEqn/Commands/LatexEditorCommand.cs`, `CorrectEqn/UI/UiStrings.cs` (the two members, in
  both language classes, next to the other `Editor…` members).
- `tools/checks/Test-EditorTextBox.ps1`: the cases of 7.1. Existing cases are not changed.
- docs/USAGE.md, section "LaTeX Editor": a new paragraph after the one that ends `**No** returns to the text.`:

  ````
  You can change the editor's font and colours in `%APPDATA%\CorrectEqn\editor.json`, a file you create yourself
  (for example in Notepad, saved as UTF-8). It is read each time the editor opens. For example:

  ```json
  {
    "fontFamily": "Consolas",
    "fontSize": 11,
    "background": "#1E1E1E",
    "foreground": "#D4D4D4",
    "bracketBackground": "#264F78"
  }
  ```

  `fontFamily` is the name of an installed font, `fontSize` its size in points (6 to 72), and `background`,
  `foreground` and `bracketBackground`, written as `#RRGGBB`, are the colours of the background, the text and the
  highlighted brackets. Each item can be left out; an item left out or not valid uses its default (Consolas, 11, the
  Windows colours, and pale yellow for the brackets). When the editor opens, the line under the text names the items
  that were not used (an unknown name, such as a wrong letter case, or a value that is not valid), or says that the
  file could not be read; the line returns to its usual use when you change the text, or when it shows an error in
  the LaTeX.
  With a high-contrast theme the colours are not used. Characters not included in the chosen font may be shown in a substitute font; their shapes and spacing may then
  not look as intended.
  ````

- docs/USAGE.ja.md, section 「LaTeX エディタ」: a new paragraph after the paragraph of the editor (the one that ends
  「**いいえ** を選ぶと入力に戻ります。」), with the same JSON block:

  ````
  エディタのフォントと色は、`%APPDATA%\CorrectEqn\editor.json` で変更できます。このファイルは自分で作成します（メモ帳などで UTF-8 で保存します）。エディタを開くたびに読み込みます。例:

  ```json
  （USAGE.md と同じ）
  ```

  `fontFamily` にはインストールされているフォントの名前を、`fontSize` には 6 から 72 までのポイント数を書きます。`background`・`foreground`・`bracketBackground` には、背景、文字、強調する括弧の背景の色を `#RRGGBB` の形式で書きます。どの項目も省略できます。省略した項目や正しくない値の項目には既定値（Consolas、11、Windows の配色、括弧は淡い黄色）を使います。エディタを開いたとき、使わなかった項目（大文字・小文字の違いを含む知らない名前の項目や、正しくない値の項目）があればテキストの下の行にその名前を表示し、ファイルを読み込めなかった場合はその旨を表示します。テキストを変更するか、この行に LaTeX のエラーが表示されると、通常の表示に戻ります。ハイコントラストのテーマでは色の設定を使いません。指定したフォントに含まれない文字は、代替フォントで表示されることがあります。その場合、字形や字間が意図どおりに表示されないことがあります。
  ````

- docs/DEVELOPMENT.md, design rules: the sentence `The LaTeX editor's text box is a RichTextBox holding a RichEdit 4.1
  control, with Consolas created with ANSI_CHARSET so that ASCII stays in Consolas next to Japanese.` becomes
  `The LaTeX editor's text box is a RichTextBox holding a RichEdit 4.1 control. Its font and colours come from
  EditorAppearance (editor.json): the font is set before the handle exists and the colours after, the text colour
  through EM_SETCHARFORMAT, never the ForeColor property (which loses the font); a font of an East Asian charset is
  created with that charset and IMF_AUTOFONT cleared, any other font with ANSI_CHARSET and the default language
  options, so that ASCII stays in the chosen font next to Japanese (see WORD-BEHAVIOR.md).` (identifiers in code
  spans). File table: after the `BracketMatch.cs` row
  `| `CorrectEqn.Core/Editor/EditorAppearanceSettings.cs` | Reads the items of the editor's editor.json |`; after the
  `BracketHighlighter.cs` row
  `| `CorrectEqn/Editor/EditorAppearance.cs` | The editor's font and colours: loads editor.json and resolves the font and its charset |`.
  The `Test-EditorTextBox.ps1` row becomes `Checks the LaTeX editor's text box (edits, undo and redo, blocked shortcuts, bracket highlight, plain copy, fonts and colours) in a hidden control of the built add-in`.
- README: no change.

## 4. Constraints

- Compatibility: Core `net472`, BCL only (`System.Runtime.Serialization` is BCL); the add-in is the legacy VSTO
  csproj. Without editor.json nothing observable changes.
- Dependencies: no packages.
- Do not modify: the editor's edits, paste, copy and cut, the live check, `ImeCompositionState`, `BracketMatch`, the
  highlighter's refresh logic (only its colour source), `UpdateSettings`, `MacroFile`, generated files.
- Conventions: `.editorconfig`; `dotnet format` reports no changes; keep each file's encoding and line endings; code
  and comments in English. `Test-EditorTextBox.ps1` is ASCII: write non-ASCII text in it (font names, `漢`) as
  `\uXXXX` escapes in its C# source.
- Design rules (docs/DEVELOPMENT.md): while a composition is open nothing reads the text box's text, selection or
  formatting (the appearance is applied only when the handle is created, before any input). Core holds the parsing,
  the add-in resolves fonts and applies them. Release builds never log (`DebugLog` calls only). Check IME behaviour
  inside Word. User documents describe what users can do, in each language on its own, one feature per paragraph.
  No absolute local paths in tracked files.
- Existing tests whose expectations change: none expected. No prototype of the whole change was run; the defaults
  reproduce the current text box (Consolas 11 pt, charset 0, language options unchanged, no colour set, `#FFE38C`),
  and the existing checks create the box through the parameterless constructor and set their own font. Claude
  confirms at Validation that every existing test and check passes unchanged.

## 5. Non-goals

- A settings window, a ribbon button, or creating or writing editor.json; reloading it while the editor is open.
- Colours of the editor window itself (buttons, the error line), the selection, the caret, the IME composition.
- Syntax highlighting, font style (bold, italic), line spacing, tab width.
- A message box or any other notice than the status line for problems of the file; listing why each item was not
  used (the debug log has that).
- Changing how a Latin font binds Japanese (it stays 游ゴシック with Consolas).

## 6. Implementation freedom

- Internal structure of the two new types, helper methods, the wording of the debug-log lines.
- Where the `EM_SETCHARFORMAT` / `EM_SETLANGOPTIONS` declarations live.
- Test helpers; how the checks write their temporary editor.json files (under the temp folder, deleted afterwards).

## 7. Acceptance criteria

### 7.1 Check script cases (`tools/checks/Test-EditorTextBox.ps1`)

A new box for each case. "Load" means `EditorAppearance.Load(path)` on a temporary file with the given content
(UTF-8 without a byte order mark unless the case says otherwise); "a box of" means `new LatexTextBox(appearance)`
with its handle created (as the existing cases do). "Fonts" means `SelectionFont.Name` per character
(selecting each); "colour" means TOM `ITextFont.ForeColor` per character; "options" means `EM_GETLANGOPTIONS`.
"Pump" as in the existing H cases. "Default options" means the options of the parameterless box of E1 (the text box
does not change them for charset 0); every case first checks that they include `IMF_AUTOFONT` (0x2), and compares
only against them, never against a fixed number. Expected values copied from the probes named (`probes/`).

| ID | Steps | Expected |
|----|-------|----------|
| E1 | the parameterless box; type `ab漢c` (`WM_CHAR`) | `Font` Consolas 11, `GdiCharSet` 0; default options include 0x2; `BackColor` = `SystemColors.Window`; fonts a Consolas, b Consolas, 漢 游ゴシック, c Consolas (`result-lang-options.txt`, cleared 0x0); `SelectionColor` of each character = `SystemColors.WindowText` (`result-color-setters.txt`, None) |
| E2 | Load `{"fontFamily": "BIZ UDGothic", "fontSize": 14, "background": "#1E1E1E", "foreground": "#D4D4D4", "bracketBackground": "#264F78"}`; a box of it; type `ab漢かc`; insert `d字e` by `SelectedText`; type `f` | `FontFamily` `BIZ UDゴシック`, `CharSet` 128; `Font` BIZ UDゴシック 14, `GdiCharSet` 128; options = default options without 0x2 (every other bit as in the default); `BackColor` #1E1E1E; every character in BIZ UDゴシック (`result-east-asian-variants.txt`, cleared 0x2) with colour 0xD4D4D4 (`result-color-setters.txt`, CharFormat) |
| E3 | as E2's box; type `ab`; Select All; Delete (`WM_KEYDOWN`); type `g漢h` | every character in BIZ UDゴシック, colour 0xD4D4D4 |
| E4 | as E2's box; type `(a)`; pump | TOM `BackColor` of `(` and `)` is 0x784F26 (`#264F78` as COLORREF); `a` has `tomAutoColor` |
| E5 | as E2's box; type `x`; `EM_UNDO`; `EM_REDO`; type `y` | text `xy`; both characters BIZ UDゴシック with colour 0xD4D4D4 |
| E6 | Load `{"fontFamily": "Malgun Gothic"}`; a box of it; type `ab漢かc`; insert `d字e` | `CharSet` 129; options = default options without 0x2; every character in Malgun Gothic (`result-east-asian-variants.txt`, charset 129 cleared 0x2); `BackColor` = `SystemColors.Window` |
| E7 | Load `{"foreground": "#D4D4D4"}`; a box of it; type `ab漢c` | Consolas, charset 0, options = default options; fonts as E1; colour 0xD4D4D4 for every character |
| E8 | Load of a path that does not exist; Load of a file with `{`; Load of a file with `{"fontFamily": "NoSuchFont", "fontSize": 200, "background": "red", "bracketBackground": "#FFF"}` | each: `FontFamily` Consolas, `FontSize` 11, `CharSet` 0, `Background` null, `Foreground` null, `BracketBackground` #FFE38C. Then, in order: not `Unreadable`, `IgnoredItems` empty, `Notice` null; `Unreadable`, `IgnoredItems` empty, `Notice` = `EditorAppearanceUnreadable`; not `Unreadable`, `IgnoredItems` `[background, bracketBackground, fontFamily, fontSize]`, `Notice` = the `EditorAppearanceIgnored` format with `background, bracketBackground, fontFamily, fontSize` |
| E9 | Load of a file with a UTF-8 byte order mark and `{"fontFamily": "ＭＳ ゴシック", "fontSize": 9.5}` | `FontFamily` `ＭＳ ゴシック`, `FontSize` 9.5, `CharSet` 128, `Notice` null |
| E10 | Load of a path that is a folder (the temporary folder itself) | `Default`'s font and colour values, `Unreadable`, `Notice` = `EditorAppearanceUnreadable`; no exception |
| E13 | Load of a file with `{"fontFamily": "NoSuchFont", "foreground": "#010203"}` | `FontFamily` Consolas; `Foreground` #010203; `IgnoredItems` `[fontFamily]` |
| E11 | Load E2's text; `new LatexTextBox(appearance)`; before its handle exists set `Text` to `x^{2}+\text{漢字}a` + `\n` + `\alpha かb` and select its end (as `EditorWindow` does); create the handle; type `yz` | options = default options without 0x2; every character, the set text and `yz`, in BIZ UDゴシック with colour 0xD4D4D4 (`result-initial-text.txt`) |
| E12 | the parameterless box, `Text` set as in E11 before the handle; create the handle | options = default options; `漢字` and `か` in 游ゴシック, every other character in Consolas (`result-initial-text.txt`, Consolas) |

### 7.2 Cases

Core tests (`EditorAppearanceSettingsTests`), each `Parse` result compared item by item, by `Unreadable` and by
`IgnoredItems` (exact list):

| ID | Input | Expected |
|----|-------|----------|
| P1 | all five items valid (E2's text) | the five values (`FontSize` 14.0, colours 0x1E1E1E, 0xD4D4D4, 0x264F78); not `Unreadable`; `IgnoredItems` empty |
| P2 | `{}`, `[]`, `{"fontFamily": null, "fontSize": null}` | every item null; not `Unreadable`; `IgnoredItems` empty |
| P3 | `""`, `{`, `"x"`, `{'a': 1}`, `{"a": 1} x`, `{"fontFamily": "A", "fontFamily": "B"}` | every item null; `Unreadable`; `IgnoredItems` empty |
| P4 | `\uFEFF{"fontSize": 12}` | `FontSize` 12; `IgnoredItems` empty |
| P5 | `{"fontFamily": "  Consolas  "}`; `{"fontFamily": "   "}`; `{"fontFamily": 1}` | `Consolas`, `IgnoredItems` empty; null, `[fontFamily]`; null, `[fontFamily]` |
| P6 | `fontSize` 6, 72, 9.5, `1e1` | 6, 72, 9.5, 10; `IgnoredItems` empty |
| P7 | `fontSize` 5.9, 72.5, 0, -1, 12345678901, `"11"`, `true`, `[1]`, `{}` | null, `[fontSize]` each |
| P8 | `background` `#1e1e1e`, `#ABCDEF` | 0x1E1E1E, 0xABCDEF; `IgnoredItems` empty |
| P9 | `background` `red`, `#FFF`, `FFE38C`, `#1E1E1E ` (trailing space), `#GGGGGG`, `#1E1E1E1E`, 0x1E1E1E as a number | null, `[background]` each |
| P10 | `{"FontSize": 11, "fontSize": 12, "color": "#000000"}` | `FontSize` 12; `IgnoredItems` `[FontSize, color]` (ordinal: `F` before `c`) |
| P11 | `{"fontSize": 99, "foreground": "#010203"}` | `FontSize` null, `Foreground` 0x010203; `IgnoredItems` `[fontSize]` |
| P13 | `{"zeta": 1, "background": "x", "Alpha": 2, "fontSize": "1"}` | `IgnoredItems` `[Alpha, background, fontSize, zeta]` |
| P12 | `Parse(null)` | `ArgumentNullException` |

Manual cases (Word). Common start: close every Word window. If `%APPDATA%\CorrectEqn\editor.json.keep` exists, stop:
do not run the case, change no file, and report that the file exists. If `%APPDATA%\CorrectEqn\editor.json` exists,
rename it to `editor.json.keep` and note that this case did so. Then make
`%APPDATA%\CorrectEqn\editor.json` as the row says: "no file" means leave it absent; otherwise open Notepad, paste the
row's text exactly, and save it as `%APPDATA%\CorrectEqn\editor.json` with the encoding "UTF-8". Start Word, open a new blank document, press
**挿入 → LaTeX → LaTeX エディタ**. "Type" means pressing the keys without clicking anywhere first (the editor's text
box has the keys when it opens, with the input mode off). "Wait" means two seconds without input. "Commit `kanji`"
means: set the input mode to 「あ」 (any way), type `kanji`, press **Space**, then **Enter**, then set the input mode
to off (any way); "commit `kana`" likewise with `kana`.

Common end (after every row, whatever its result): if the editor is open, press **Esc** in it and, when asked, **はい**;
close Word and choose **保存しない** for the document; close Notepad without saving; delete
`%APPDATA%\CorrectEqn\editor.json` if it exists; only if this case's common start renamed the file, rename
`editor.json.keep` back to `editor.json`. A row that changes a Windows setting says how to set it back.

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | 7.1 E1–E13 and the existing cases | `tools/checks/Test-EditorTextBox.ps1 -Configuration Release` prints `PASS` for every case and exits with 0 | R1–R4 | Automated (script) |
| A2 | 7.2 P1–P13 | As in the table | R2 | Automated |
| A3 | Existing tests and checks (section 8) | All pass | R1 | Automated |
| A4 | No file. Type `iii`, **Enter**, `WWW` | The text box has a white background and black text; the right ends of `iii` and `WWW` are at the same horizontal position | R1 | Manual |
| A5 | No file. Type `(a)` | `(` and `)` have a pale yellow background; `a` has none | R1 | Manual |
| A6 | File `{"background": "#1E1E1E", "foreground": "#D4D4D4", "bracketBackground": "#264F78"}`. Type `(a)`. Type ` ab` (a space, `a`, `b`). Commit `kanji`. Type `ab` | The text box's background is near black and every character is light grey. Right after `(a)`: `(` and `)` have a dark blue background and `a` has none. After the last `ab` (text `(a) ab漢字ab`, or the first candidate in place of 漢字): no character has a coloured background; the caret is visible; the two `ab` have the same shapes | R4 | Manual |
| A7 | File `{"fontFamily": "BIZ UDGothic", "fontSize": 14}`. Type `iii`, **Enter**, `WWW`, **Enter**, `ab`. Commit `kanji`. Type `ab` | The right ends of `iii` and `WWW` are at the same horizontal position; the two `ab` on the last line have the same shapes; while composing, 「かんじ」 is shown underlined and not as □ | R3 | Manual |
| A8 | File `{"fontFamily": "NoSuchFont", "background": "red", "fontSize": 200}`. Before typing, read the line under the text. Type `iii`, **Enter**, `WWW` | No message box. Before typing, the line under the text reads 「editor.json の次の項目は使用しませんでした: background, fontFamily, fontSize」 (possibly cut off with …). After typing, that line is empty; the text box has a white background; the right ends of `iii` and `WWW` are at the same horizontal position | R2 | Manual |
| A9 | File `{` (one character). Before typing, read the line under the text. Type `(a)` | No message box. Before typing, the line reads 「editor.json を読み込めなかったため、既定の設定を使います。」; after typing it is empty; white background; `(` and `)` have a pale yellow background | R2 | Manual |
| A10 | File `{"background": "#1E1E1E", "foreground": "#D4D4D4"}`. Press **Esc** (the editor closes). In Notepad change `#1E1E1E` to `#FFFFFF`, `#D4D4D4` to `#000000`, and save. In Word press **挿入 → LaTeX → LaTeX エディタ** | The editor that opened first has a near-black background; the one opened after saving has a white background and black text | R1 | Manual |
| A11 | File `{"background": "#1E1E1E", "foreground": "#D4D4D4", "bracketBackground": "#264F78"}`. Before starting Word, note the current choice in Settings → Accessibility → Contrast themes, then choose any theme there and press **Apply**. Type `(a)`. After the common end, choose the noted choice again in Contrast themes and press **Apply** (for **None**, choose **None** and press **Apply**) | The text box has the theme's colours, not near black and light grey; `(` and `)` have no coloured background | R5 | Manual |
| A12 | USAGE.md, USAGE.ja.md, DEVELOPMENT.md | The paragraphs and rows of 3.3 | R6 | Review (Claude) |
| A13 | `EditorAppearanceSettings`, `EditorAppearance`, `LatexTextBox`, `BracketHighlighter`, `EditorWindow`, `UiStrings` | 3.2 as written (no `ForeColor` property set; the font before the handle, options and colours in `OnHandleCreated`; `Load` never throws; the status-line notice rules, also with the live check unavailable; the two strings in both languages) | R1–R5 | Review (Claude) |
| A14 | File `{"fontFamily": "BIZ UDGothic", "background": "#1E1E1E", "foreground": "#D4D4D4"}`. In the editor, type `ab\text{` (the closing `}` is completed), commit `kana`, type `}ab` (the `}` moves past the completed one), press **Ctrl+Enter** (the editor closes and the equation is inserted). In the document, click inside the inserted equation. Press **挿入 → LaTeX → LaTeX エディタ** | The editor's title is 「LaTeX エディタ - 数式の編集」 and its text box holds the equation's LaTeX; the text box's background is near black and every character is light grey; the `ab` before and the `ab` after the kana have the same shapes | R3, R4 | Manual |
| A15 | File `{"FontSize": 12}`. Type `x`, press **Ctrl+Enter** (the editor closes and the equation is inserted). In the document, click inside the inserted equation. Press **挿入 → LaTeX → LaTeX エディタ**; wait. Read the line under the text. In the text box press **End** and type `y` | The editor's title is 「LaTeX エディタ - 数式の編集」. After the wait, the line under the text reads 「editor.json の次の項目は使用しませんでした: FontSize」; after typing `y`, it is empty | R2 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
MSBuild CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/checks/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
powershell -ExecutionPolicy Bypass -File tools/checks/Test-EditorTextBox.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/harness/Test-ConversionHarness.ps1
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A4–A11, A14 and A15 by the human (Word closed before the build; the normal Release build registered).

## 9. Open questions

None. Decided by the human (2026-12-22): the five keys; `%APPDATA%\CorrectEqn\editor.json` (JSON, like update.json's
reading); read at each opening; an invalid item uses its default; unused items and an unreadable file are named on
the status line from the opening until the first change or a check error (no message box); no editing UI; the East Asian
charset test for the font; the USAGE wording on substitute fonts. Chosen in this draft for the human's review: the
size range 6–72; case-sensitive keys (an unknown key is named on the status line); the status-line wording and the
ordinal order of the names; a check error replacing the notice; `#RRGGBB` only; Consolas when the family
is not installed or has no regular style; the charset order 128, 129, 134, 136; colours ignored in high contrast,
fonts kept.
