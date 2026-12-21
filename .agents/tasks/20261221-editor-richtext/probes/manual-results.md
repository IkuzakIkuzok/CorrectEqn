# Manual checks of the RichTextBox prototypes (2026-12-21)

Run by the human with `Show-RichEditor.ps1` (a test window holding only the prototype text box, no Word). Prototype v1
is `prototype-v1.diff` (base class only); v2 is `prototype-v2.diff` (LF line breaks, plain paste, shortcut filter, menu).

## Prototype v1

| Check | Result |
|-------|--------|
| Paste bold red 16 pt "abc" copied from Word (Ctrl+V) | Pasted with its format: RTF fonts 2, colors 1, selection font 游明朝 16 |
| Paste a picture (Ctrl+V) | The picture is inserted (pictures 1) |
| Ctrl+E / Ctrl+R / Ctrl+L | Alignment Center / Right / Left |
| Ctrl+1, Ctrl+2 with text selected | Line spacing changes |
| Ctrl+I / Ctrl+B / Ctrl+U | Italic applies; bold and underline did not |
| IME (MS IME and ATOK): switch to 「あ」 and type `a` | Possible; `あ` is typed; ImeMode Hiragana |
| Right click (background, text, selection) | No menu |
| `ab`, Enter, `cd`, Ctrl+Z ×3, Ctrl+Y ×3 | `ab\ncd` → `ab\n` → `ab` → `` → `ab` → `ab\n` → `ab\ncd` |

## Prototype v2

| Check | Result |
|-------|--------|
| Ctrl+←/→, Ctrl+Shift+←/→, Ctrl+Home/End, Ctrl+Backspace/Delete, Ctrl+A, Ctrl+C/X/V, Ctrl+Insert, Shift+Insert, Shift+Delete, Ctrl+Z, Ctrl+Y, Ctrl+Shift+Z | As expected. Ctrl+Backspace with ATOK starts an ATOK conversion; Notepad does the same (ATOK's own key) |
| Ctrl+Tab | Logged `Tab, Control: handled`; focus stays because the test window has no other tab stop (the editor has buttons) |
| Ctrl+E/R/L/J, Ctrl+1/2/5, Ctrl+I/B/U, Ctrl+Shift+A, Ctrl+(Shift+)= (JIS: Ctrl+(Shift+)-), Ctrl+Shift+>/<, Ctrl+Shift+L, right Ctrl+right Shift, left Ctrl+left Shift | No visible change; alignment Left, rtlpar 0 |
| Paste formatted "abc" by Ctrl+V, Shift+Insert and the menu's Paste | `abcabcabc` plain (fonts 1, colors 0) |
| Paste a picture by Ctrl+V | Nothing inserted (pictures 0) |
| Context menu: items, enabled states, Cut / Undo / Redo / Paste / Select All / Delete | As expected |
| MS IME: `kanji` with the status line reading the text box after every key | Broken: shown 「ｋああｎｊｊい」, only the last 「い」 uncommitted; keys logged as `ProcessKey (vk 0xE5): passed` |
| MS IME after making the status line skip reads while composing: Ctrl+U/I/O/P/T, F6–F10, Space, candidate list, Enter, Esc, reconversion, 半角/全角, 無変換, Ctrl+変換 | As in Notepad (Esc: first closes the candidate list, second clears the composition, as in Notepad); no `BLOCKED` |
| ATOK, same checks plus the human's usual Ctrl keys | As in Notepad; no `BLOCKED` |

## What breaks an IME composition (MS IME, type `kanji`, wait 1 s)

| Mode | Reads of the text box | Result | Compositions started |
|------|-----------------------|--------|----------------------|
| Quiet (prototype, never read) | none | 「かんじ」 all uncommitted | |
| Timer (Text and selection every 300 ms) | `Text`, `SelectionStart`, `SelectionLength` | 「かｎじ」, nothing uncommitted | |
| PlainRich (plain RichTextBox, never read) | none | 「かんじ」 all uncommitted | |
| TextBox (current build, never read) | none | 「かんじ」 all uncommitted | |
| TimerText | `Text` every 300 ms | 「ｋあｎじ」, nothing uncommitted | 8 |
| TimerSel | `SelectionStart`, `SelectionLength` every 300 ms | 「ｋあｎじ」, nothing uncommitted | 4 |
| TimerGetText | `WM_GETTEXT` every 300 ms | 「かんじ」 all uncommitted | 1 |
| TimerDefer | `Text` every 300 ms, skipped between WM_IME_STARTCOMPOSITION and WM_IME_ENDCOMPOSITION | 「かんじ」 all uncommitted | 1 |

Conclusion: in the RichTextBox, reading `Text` or the selection while a composition is open commits it; reading
nothing during the composition (or only `WM_GETTEXT`) keeps it.

## Fonts (2026-12-21)

The current editor (`TextBox`) uses Consolas 11 and shows Japanese through font linking without changing the font of
the text around it. Consolas has no Japanese glyphs; every Japanese font tried draws `\` (U+005C) as `¥`
(font-glyphs.png, from font-glyphs.ps1), so the text box cannot use one Japanese font for everything.

| Check (human, test window, MS IME) | Result |
|------------------------------------|--------|
| v2 (RichEdit 3.0, `RichEdit20W`), default language options: `a`, 「漢字」 by IME, `\frac{x}{y}` | 「漢字」 correct; the `\` right after it takes the Japanese font; `frac…` and later `\` are Consolas |
| v2 with IMF_AUTOFONT cleared (`-NoAutoFont`) | 「漢字」 drawn overlapping (shown in Consolas); `\frac…` Consolas |
| v3 (RichEdit 4.1, `RICHEDIT50W`, Consolas with ANSI_CHARSET), MS IME and ATOK | 「かんじ」 stays uncommitted during a 1 s wait; 「漢字」 correct; `\` shown as `\`; ASCII all in Consolas |
| v3: paste formatted text (Ctrl+V, Shift+Insert, menu), formatting shortcuts, right/left Ctrl+Shift, picture paste | As for v2: plain `abcabcabc`, fonts 1, colors 0; alignment Left, rtlpar 0; pictures 0 |

Automated (font-binding.ps1; result-font-binding-prototype-v2.txt / -v3.txt; the last section "charset" is the one
that matters): in v3 with a Consolas font created with gdiCharSet 0, typed text, text typed after select all +
Backspace, and text set through `Text` all give ASCII in Consolas and Japanese in 游ゴシック. With gdiCharSet 1 (the
WinForms default) typed ASCII becomes Calibri. In v2 no charset keeps ASCII after Japanese in Consolas when the text
is set through `Text` (ＭＳ Ｐゴシック). The Japanese font is chosen by RichEdit, not by the add-in.

undo-suspend.ps1 (result-undo-suspend-richedit50.txt): in RichEdit 4.1 a format change made between TOM
`Undo(tomSuspend)` and `Undo(tomResume)` adds no undo step; in RichEdit 3.0 the same change was undone by the next
Ctrl+Z (recorded in the conversation, not needed by this task; relevant to later highlighting).

The v3 automated probes (result-prototype-v3*.txt) are identical to v2.

## Context menu during a composition (2026-12-21, v3, Microsoft IME)

Test window logging `WM_RBUTTONDOWN`, `WM_CONTEXTMENU` and the menu keys before the control handles them. Typed
`kanji` (uncommitted), then a right-click on it, a right-click away from it, the Application key, Shift+F10: each time
the log showed `composing=True`, the composition was committed and the menu opened. Notepad: the composition is
committed and the menu opens. (The prototype's `Opening` read `SelectionLength`, so which of the IME or that read
committed it was not separated; the spec commits explicitly.)

## IME inside Word (2026-12-21, implementation e444cc2 built as Debug with temporary logging, Microsoft IME)

The first Word check of the implementation hung: after `kanji` was committed, converting `test` left 「てｓｔ」
uncommitted and Word stopped responding for over 60 s (ended from Task Manager). The debug log showed:

- No `WM_IME_STARTCOMPOSITION` / `WM_IME_ENDCOMPOSITION` reached the text box inside Word (only 0x0281, 0x0282 and
  key messages), so `IsComposing` stayed false.
- The live check read `Text` 6849 times, about every 6 ms: each read raised `TextChanged`, and `FinishCheck` restarted
  the check at once because the revision had changed.

Probes with the live check off (log every 500 ms; switched by %LOCALAPPDATA%\CorrectEqn\probe-mode.txt):

| Probe | Result |
|-------|--------|
| Queries only: `kanji`, Space, Enter, `test`, Space ×2, Esc… | `ImmGetCompositionString(GCS_COMPSTR)` 0 and `EM_GETIMECOMPTEXT` 0 throughout. `EM_GETIMECOMPMODE` 5 (ICM_CTF) exactly while a composition was open, 0 otherwise. `EM_GETEDITSTYLE` 0 (SES_USECTF not set, yet TSF is used). `TextChanged` only at the commit and at the clear. No visible effect |
| Reading `Text` every 500 ms | The composition is not committed or broken (human: no problem). While it is open, every read raises `TextChanged` twice; after it ends, reads raise nothing |
| Right-click on an open composition, and Shift+F10 | The menu opens; the composition stays uncommitted. The first Esc clears the composition, the second closes the menu. The menu's reads raised `TextChanged` |

The stand-alone test window (PowerShell) uses the IMM32 path, where the composition messages arrive and a read commits
the composition; the editor inside Word uses TSF. Checks of IME behaviour have to be made inside Word.

## Composition state inside Word (2026-12-21, implementation f3ece8e built as Debug with temporary logging, Microsoft IME)

A16 failed: with `kanji` uncommitted, the third **Shift+F10** opened the menu (right-clicks did not). The log of
`EM_GETIMECOMPMODE` before and after each message, every 500 ms, at each `TextChanged`, in `Opening` and in the live
check showed:

- Shift+F10 (probe 4): the first `Opening` saw 5 and was cancelled. A later `WM_SYSKEYDOWN` (F10) went from 5 to 0
  while it was handled; inside it `TextChanged` (0), `Opening` (0, menu shown) and then `TextChanged` (5) followed.
  The composition stayed uncommitted throughout.
- Probe 5, each step on a fresh `kanji`: (a) F7, F8, F10, F6; (b) Space ×2, ↓ ×2, ↑; (c) Shift+→, Shift+←;
  (d) Ctrl+Backspace; (e) a click on the title bar: the composition stayed uncommitted, and the 500 ms ticks and the
  live check saw 5 from the first key to the commit. (f) Alt+Tab committed the composition; the Alt key produced the
  same 0, 5, 0 sequence of `TextChanged` inside its handling. Once, while typing, a `TextChanged` inside a key's
  handling saw 0 with 5 again at the next tick.
- The live check (timer, between messages) never read the text during a composition; each read came after a commit.

So the query is reliable between messages and can read 0 inside the handling of a key during a composition.
