# CorrectEqn user guide

[日本語](USAGE.ja.md) · [README](../README.md) · [LaTeX reference](LATEX-REFERENCE.md)

This guide describes every operation of CorrectEqn. The LaTeX that conversion accepts is described in the
[LaTeX reference](LATEX-REFERENCE.md).

## Where you can convert

Conversion works in the main text, footnotes, endnotes, text boxes, headers and footers.
Conversion is not available in comments, in Read Mode, or in documents whose editing is restricted to filling in forms.
Automatic equation numbers are available only in the main text; use `\tag{…}` elsewhere.

In content controls, equations can be placed only in rich text content controls whose contents can be edited. Elsewhere
(plain text, drop-down list, date and other controls, locked contents) and in documents whose editing is restricted to
comments or allows no changes, Word does not allow the insertion and a message says so. A selection that covers a whole
rich text content control is converted into the control, which stays. A display equation cannot be placed in a content
control that holds only its paragraph, because Word reads it as an inline equation when the document is opened again; a
control over several paragraphs can hold display equations. While Track Changes is on, Paste LaTeX and the LaTeX Editor
do not replace a selection that covers a whole content control.

## Converting LaTeX in the document

1. Type the LaTeX in the document, e.g. `$\frac{a}{b}$` or `\begin{align} x &= 1 \end{align}`.
2. Select it.
3. Press **LaTeX → Equation** on the Insert tab.

With nothing selected, the math around the cursor (`$…$`, `$$…$$`, `\(…\)`, or `\[…\]`) is converted when the cursor
is inside or right after it.

After a conversion the caret is placed where you continue writing: right after an inline equation or a reference,
or at the start of the paragraph after a display equation (an empty paragraph is added when there is none).

Spaces, tabs and line breaks selected before or after the LaTeX stay in the document; only the LaTeX is replaced.
A display equation takes its whole paragraph, so for one the whole selection is replaced.

One conversion is one undo step (“LaTeX → Equation” in Word's undo list). On an error, a message shows the reason and the
place in the input (`⟨here⟩`), and the document is left unchanged.

LaTeX that gives an empty equation is an error, since Word does not keep an empty equation: for example
`$\displaystyle$`, `${}$`, `$\label{e}$` or a paragraph holding only `\notag`. An equation that holds only a space,
such as `$\,$`, or an empty structure, such as `${}^{}$`, is converted.

When an unsupported command or environment is one character away from a supported name (one character added, removed or
changed, or two neighbouring characters swapped), the message suggests up to three such names, for example `\alhpa`
(did you mean `\alpha`?). Names defined in `macros.tex` count.

When exactly one such name fits and correcting it at every place the name is read (not in comments, not inside
`\text`) makes the whole input convert, CorrectEqn asks whether to correct it and convert. The default answer is
No; nothing else in the input is changed.

## Inline and display equations

| Selection | Result |
|---|---|
| `$…$`, `\(…\)` | Inline equation |
| `$$…$$`, `\[…\]` | Display equation |
| `\begin{equation}…\end{equation}` (also `equation*`, `align`, `align*`, `gather`, `gather*`) | Display equation |
| No delimiters, whole paragraph selected | Display equation |
| No delimiters, part of a paragraph selected | Inline equation |

When pasting, a cursor in an empty paragraph counts as the whole paragraph selected.

The environments in the table above, and `multline` and `multline*` in approximate conversion, must each be the whole
equation, with only `\color` before them: write a period or comma that ends the equation inside the environment, as in
`\begin{equation}x=1.\end{equation}`. The rule is described in the LaTeX reference
([Supported LaTeX](LATEX-REFERENCE.md#supported-latex)).

An equation converted by earlier versions of CorrectEqn from text before or after a numbered environment, such as
`\begin{equation}x=1\end{equation}.`, or from a numbered environment inside another command, does not have its number at
its end. It does not read back to LaTeX and is not listed by **Labels**; delete it and convert its LaTeX again, written
by the rule above.

An inline equation converted or pasted right next to another equation, with nothing between them, joins it:
Word makes the two one equation. Word also joins two equations when the text between them is deleted later. Leave
a space or other text between equations that should stay separate.

A display equation occupies its own paragraph, so it must be converted by selecting the whole paragraph (or
paragraphs). The paragraph's style and formatting are kept.

A display equation also replaces the spaces, tabs and line breaks left in its paragraph outside the selection, so
that the equation is alone in its paragraph. This holds for converting, pasting and inserting from the LaTeX
editor. When anything else is left there, such as hidden text, a field, a bookmark, a comment or a tracked change,
the display equation is not inserted and a message asks you to select the whole paragraph.

## Pasting LaTeX

To insert LaTeX written elsewhere, copy it and press **Insert → LaTeX → Paste LaTeX**. The LaTeX on the clipboard
is converted and inserted at the cursor, or replaces the selected text. It is read as plain text, and the
clipboard is left as it is. Everything that can be converted from a selection can be pasted, including
`\ref{…}` / `\eqref{…}` / `\pageref{…}`, where conversion is possible, with the same rules for inline and display equations
([Inline and display equations](#inline-and-display-equations)): a display equation needs the cursor in an empty paragraph or the whole paragraph selected.
With a whole equation selected (for example with the handle at its left edge, or the whole paragraph of an equation that
stands alone), the pasted LaTeX replaces it, under the rules for replacing an equation from the editor
([Editing an existing equation](#editing-an-existing-equation)): labels are kept, and equations with tracked
changes or comments, or in a paragraph of several equations, cannot be replaced. Part of an equation, or an
equation selected together with other text, cannot be pasted over.
The cursor cannot be inside an equation or a field. A paste is one undo step, and with Track Changes on the equation is
recorded as an insertion.

## LaTeX Editor

To write LaTeX with help for braces, press **Insert → LaTeX → LaTeX Editor**, write the LaTeX, and press
**Ctrl+Enter** (or **Insert**). It is inserted as **Paste LaTeX** inserts the clipboard's text: at the cursor or in
place of the selected text, with the same rules and checks. When it cannot be inserted, the editor stays open
with your text. Typing `{` also types the closing `}` (around the selected text, if any), except for an escaped
brace such as `\{`; typing `(` or `[` with text selected puts it between `(` and `)` or `[` and `]` (without a
selection, only the character is typed, and an escaped `\(` or `\[` does not wrap); typing `}` right before a `}`
moves past it, and Backspace between `{` and `}` deletes both.
Typing the `}` that closes `\begin{…}` also types the matching `\end{…}` after the cursor, unless the text
already has an `\end` for it.
**Tab** inserts two spaces at the cursor, or indents every selected line by two spaces, and **Shift+Tab** removes one
level. **Enter** keeps the current line's indentation; between `\begin{…}` and its `\end{…}` it puts the
`\end{…}` on its own line, with an indented line in between. **Ctrl+Tab** moves to the buttons.
**Ctrl+Z** undoes changes one at a time, whether typed or made by these aids, and **Ctrl+Y** or **Ctrl+Shift+Z**
redoes them. Pasting inserts the text without its formatting.
When the cursor is next to a bracket, the bracket and its partner are highlighted; `\left…` and `\right…` are
matched with each other, as a whole.
Commands, environment names (in `\begin{…}` and `\end{…}`), the symbols `&`, `^`, `_` and `$`, and comments are
shown in their own colours. While you type `\` and letters, a list shows the commands that start with them, and after
`\begin{` the environments. **Up** and **Down** choose, **Tab** or **Enter** inserts the name (for an environment also
`}` and its `\end{…}`), and **Esc** closes the list. Names defined in `macros.tex` are included; names that only convert
approximately are not. Copying and cutting also take the text only.
While you type, the line under the text shows the first conversion error and where it is (line and character);
the document-dependent checks, such as undefined labels, are made when inserting.
The text at the error is underlined with a wavy line (red, or blue when the text converts only approximately)
until you change the text.
Click that line, or press **F8**, to move the cursor to the error; this does nothing while the line still shows
the error of text you have changed since.
**Esc** closes the editor without inserting; if it contains text other than spaces, it asks first, and
**No** returns to the text.

Press **Ctrl+H** to find and replace plain text or **Ctrl+Shift+H** to search by LaTeX structure.
With text selected on one line, the selection becomes the text to find and the cursor goes to the replacement box.
You can switch modes in the panel. Text mode lets you choose whether to match case and inserts exactly what you type.
In structure mode, searching for `x` skips the `x` in `\exp`, and `x_i` also finds `x_{i}`.
The editor adds braces or a space when needed. Replacing `i` with `ij` in `x_i` gives `x_{ij}`, and replacing
`a` with `\alpha` in `ab` gives `\alpha b`. It skips replacements that would change how the surrounding LaTeX is read.
Press **F3** for the next match or **Shift+F3** for the previous one, even after closing the panel with **Esc**.
One **Ctrl+Z** in the editor undoes the entire **Replace all** action.

You can change the editor's font and colours in `%APPDATA%\CorrectEqn\editor.json`, a file you create yourself
(for example in Notepad, saved as UTF-8). It is read each time the editor opens. For example:

```json
{
  "fontFamily": "Consolas",
  "fontSize": 11,
  "background": "#1E1E1E",
  "foreground": "#D4D4D4",
  "bracketBackground": "#264F78",
  "commandForeground": "#569CD6",
  "environmentForeground": "#4EC9B0",
  "syntaxForeground": "#C586C0",
  "commentForeground": "#6A9955",
  "errorUnderline": "red",
  "approximationUnderline": "blue"
}
```

`fontFamily` is the name of an installed font, `fontSize` its size in points (6 to 72), and `background`,
`foreground`, `bracketBackground`, `commandForeground`, `environmentForeground`, `syntaxForeground` and
`commentForeground`, written as `#RRGGBB`, are the colours of the background, the text, the highlighted brackets,
commands, environment names, the symbols and comments. Each item can be left out; an item left out or not valid
uses its default (Consolas, 11, the Windows colours, pale yellow for the brackets, and blue, teal, purple and green
for commands, environment names, the symbols and comments). When the editor opens, the line under the text names the items
that were not used (an unknown name, such as a wrong letter case, or a value that is not valid), or says that the
file could not be read; the line returns to its usual use when you change the text, or when it shows an error in
the LaTeX.
With a high-contrast theme the colours are not used. Characters not included in the chosen font may be shown in a substitute font; their shapes and spacing may then
not look as intended.

`errorUnderline` and `approximationUnderline` are the colours of the error underline, written as one of the names
`black`, `blue`, `aqua` (or `cyan`), `lime`, `fuchsia` (or `magenta`), `red`, `yellow`, `white`, `navy`, `teal`, `green`,
`purple`, `maroon`, `olive` and `gray` in lower case (defaults `red` and `blue`).

## Editing an existing equation

With the cursor in an equation (or the equation selected), **LaTeX Editor** opens with that equation written as
LaTeX, and **Ctrl+Enter** (**Replace**) replaces it.
Equation numbers, `\tag` and `\label` are written back too, and a replacement keeps references to the labels it keeps;
it cannot remove a label that is referenced in the document.
Equations with tracked changes, with parts that cannot be written as LaTeX, or with a comment cannot be edited
this way. The editor also refuses to open an equation if a command redefined in the macro file would change
the equation when converted back from LaTeX.
An equation has a comment when a comment's range overlaps it without also covering text on both sides of
it; a comment on a whole sentence that contains the equation is kept by the replacement and does not count.
If a comment on an equation is still being written (not yet posted), editing the equation in the editor can lose
the comment's range: discard the draft comment, edit the equation, then add the comment again.

While Track Changes is on, a replacement cannot keep any of the equation's labels; turn Track Changes off for such a replacement.

Within the same Word session, opening the editor on the equation you inserted last from it shows the text as you
wrote it, spaces and line breaks included, but only when the add-in can be sure the text belongs to that equation:
the equation itself, the macro file and the equation's place (inline or on its own line) must not have changed since,
and the equation must not have been moved, undone and redone, or renumbered. Otherwise, and after Word is restarted,
the editor shows the equation written back as LaTeX, as for any other equation.

## Equation numbers

- Rows of `equation`, `align` and `gather` are numbered automatically; `\notag` / `\nonumber` suppress the number
  of a row. Starred environments are not numbered.
- `\tag{X}` gives `(X)`; `\tag*{X}` gives `X`. Both work in any display equation; inside `aligned`, `gathered`
  and `split`, only when that environment is the whole equation
  ([Supported LaTeX](LATEX-REFERENCE.md#supported-latex)).
- Numbers are placed at the right margin, as in equations numbered in Word itself.
- Automatic numbers are Word `SEQ Equation` fields. They are renumbered in document order after every conversion of an equation with automatic numbers.
  After moving or deleting equations by hand, update them with Word's field update (select all, then F9).

## References and labels

Put `\label{eq:energy}` in a numbered equation row, then select `\ref{eq:energy}`, `\eqref{eq:energy}` or
`\pageref{eq:energy}` written outside math (or place the caret inside it) and press **Convert**.
These become a Word REF field showing `1` or `(1)`, or a PAGEREF field showing the number of the page the
equation is on, such as `3`. References can be converted wherever equations can. Convert the labeled equation
first: undefined references and labels already used in the document are refused without changes.
Labels in inline or unnumbered rows are ignored; empty labels are errors. References inside math are not
supported. After editing, update the fields in Word as needed (select all, then F9) to refresh the page numbers.

Place the cursor in a converted equation, or select several equations, and press **Insert → LaTeX → Labels**
to see each numbered row and its decoded label, such as `(2)  eq:energy`, in document order.
Rows without a label appear as `(2)  (no label)`.

A row is not listed when its number holds a fraction or another structure, or an ampersand or `#` on its own,
such as `\tag{\&}`; such a number cannot take a label.

Select a row without a label and press **Add Label...** (also Enter or
double-click) to add a label, using the same rules as `\label`; one undo removes it.

Select a row with a label and press **Rename Label...** to rename the label. The new name follows the same rules
as `\label`. Every reference in the document (main text, footnotes, endnotes, comments, text boxes, headers and
footers) is rewritten to the new name, and the numbers shown do not change. One undo reverts the rename. A label
cannot be renamed while changes are being tracked, when the equation or a reference to it has tracked changes,
or when a field that is not a CorrectEqn reference (such as one inserted with Word's Cross-reference) uses its
bookmark. In documents with many references, renaming can take tens of seconds.

Select a labeled row and press **Copy \eqref** (also Enter or double-click) or **Copy \ref** to copy the reference
and close the window. **Close** or Esc copies nothing.
Only **Add Label...** and **Rename Label...** change the document; the selection never changes.
A number in parentheses is labeled inside the parentheses, as for `\tag{…}`. For an equation converted
with `\tag*{(A)}`, `\ref` to the added label therefore shows `A`.

Label text is preserved exactly, including case and spaces. Labels are stored in bookmarks whose names start with
the reserved prefix `CEq_`, followed by the label in an encoded form that must fit **36 characters**: each UTF-16
code unit of the label counts 1 if it is an ASCII lowercase letter or digit, 2 if it is `:`, `-`, `.`, `_` or an
ASCII uppercase letter, and 6 otherwise, so a character outside the Basic Multilingual Plane (a surrogate pair, such
as an emoji) counts 12. Longer labels are refused. These visible bookmark names (for example, `CEq_eq_cenergy` for
`eq:energy`) appear in Word's **Bookmark** and **Cross-reference** dialogs. Do not use `CEq_` names for your own
bookmarks.

After inserting automatic equation numbers, CorrectEqn updates its equation number fields in
the main text and then its reference fields everywhere in the document (main text, footnotes, endnotes, comments,
text boxes, headers and footers). Equation number fields exist only in the main text. It updates only its exact
field forms; caption fields outside math and other fields are not updated.
References survive saving and reopening the document.

## Track Changes

With Track Changes on, a conversion is recorded as a change: the equation as an insertion and the LaTeX as a
deletion. LaTeX that already has tracked changes, including inserted or deleted paragraph marks, is converted as it
reads with all changes accepted, whichever markup view is shown. Rejecting the conversion later leaves the earlier
changes as they were; only a deletion of your own made just before converting may be joined with the
conversion's and restored with it.

LaTeX with tracked changes is not converted while Track Changes is off, since the conversion would accept the
changes. While Track Changes is on, nothing is converted in the Original view, which would not show the result.

While Track Changes is on, an equation cannot be replaced from the LaTeX editor or by pasting if the replacement keeps any of its labels ([Editing an existing equation](#editing-an-existing-equation)).

## Macros

Use **Insert → LaTeX → Macros** to open `%APPDATA%\CorrectEqn\macros.tex` in Notepad. The button creates
the UTF-8 file with commented examples if it is missing. Save your definitions; they are read again on every
conversion, without restarting Word. A missing or empty file leaves conversion unchanged. Definitions apply in
every document, and converted equations contain the expansion, so they do not depend on the file.

The LaTeX editor reads the file when it opens and uses those definitions until it closes, both to check what you
type and to insert the equation. Definitions saved while the editor is open apply the next time you open it.

If the file has an error, nothing is converted and the LaTeX editor does not open until you fix it.
The message shows the line and the location of the error.

The definitions the file accepts are described in [Macro definitions](LATEX-REFERENCE.md#macro-definitions) in the
LaTeX reference.

## Approximate conversion

When strict conversion fails, the add-in tries approximate conversion by the rules in [Approximate conversion](LATEX-REFERENCE.md#approximate-conversion) in the LaTeX reference. Only a successful result is offered in a Yes/No dialog listing every approximation. Yes inserts it with the usual single undo; No shows the original error. If the retry fails, its error is shown instead. User macros take precedence, and the substitutions also apply to their expansions.

## Limitations

- **More than one equation per selection**: `$a$ and $b$` is not split into two equations; convert each one separately.
- **Selections with non-text content**: equations, fields and shapes cannot be part of the selection.
  Math inside one table cell can be converted, but a selection cannot cross cell boundaries or contain a table.
  A selection cannot cross a section break. A section break at the end of the selection is kept.
  A display equation cannot be converted in a paragraph that holds the anchor of a text box or other floating shape: Word cannot show display math there. Anchor the shape to another paragraph first.
- **A page break that ends its paragraph**: plain text with a page break (form feed) followed by a line break, pasted into the document, can leave a paragraph that ends at the page break. Word stops responding when it reads tracked changes in such a document, so CorrectEqn refuses to convert, paste, open the LaTeX editor, insert from it or rename labels in it. Save the document, close it and open it again: Word repairs the paragraph when it opens the document.
- **Whole-document conversion**: there is no command that finds and converts every `$…$` in a document.
- **Original LaTeX**: the LaTeX you typed is not kept in the document. **LaTeX Editor** writes an existing
  equation back as LaTeX ([Editing an existing equation](#editing-an-existing-equation)), but the text may differ from
  what you typed: macros are expanded and the spelling is normalized. Only the equation inserted last from the editor,
  in the same Word session and when it can be restored, reopens with the text as typed (see above). Keep the source
  elsewhere if you need it exactly.

## Help

**Insert → LaTeX → Help** opens this guide in your browser, as it stands for the installed version.

## Installing, updating and uninstalling

The installation steps are in the [README](../README.md#installing).

**If installation fails** with "the certificate is not trusted, or the application is not in a trusted location":
Windows marks files downloaded from the internet, and Office refuses such an add-in signed with a self-signed
certificate. `install.cmd` removes the mark from its copy. If installation still fails, right-click
the zip → Properties → General → check **Unblock** → OK, extract it again, and run `install.cmd` again.
If Windows asks whether to run `install.cmd` itself, choose **Run**.

**Updating**: click **Check for Updates** in the LaTeX ribbon group and accept the update, then restart Word to use it.
At Word start, CorrectEqn also checks silently in the background, at most once a day. A newer version changes the
button to **Update Available**; nothing is downloaded until you accept. Turn off **Check at Startup** to disable the
automatic check. Settings and the last check result are saved in `%LOCALAPPDATA%\CorrectEqn\update.json`.
You can still install a newer zip using the same steps above; there is no need to uninstall first, and the zip may
be extracted to a different folder.

**Uninstalling**: Windows Settings → Apps → *CorrectEqn* → Uninstall, then restart Word.
The folder `%LOCALAPPDATA%\CorrectEqn` can be deleted afterwards.
