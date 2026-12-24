# CorrectEqn

[日本語](README.ja.md)

A Word add-in that converts LaTeX math into native Word equations.

![Typing LaTeX in Word, selecting it, and pressing LaTeX → Equation turns it into a Word equation](docs/images/demo.gif)

Ribbon buttons, dialogs, error messages, and the user guide opened by **Help** are in Japanese when Office's display language is Japanese, and in English otherwise.

Select LaTeX text in a document, press **Insert → LaTeX → LaTeX → Equation**, and the selection is replaced by a
Word equation (OMML). The result is an ordinary Word equation: the document does not depend on CorrectEqn, and anyone
can open and edit it later with Word's own equation editor.

## Features

- Convert LaTeX selected in the document, or the math around the cursor, into a Word equation.
- Paste LaTeX from the clipboard as an equation (**Paste LaTeX**).
- Write LaTeX in the **LaTeX Editor**, with brace and environment completion, indentation keys, live error display, and find and replace that understands LaTeX structure.
- Edit an existing equation as LaTeX in the editor and replace it.
- Number equations automatically or with `\tag`, label them with `\label`, and insert references with `\ref` /
  `\eqref` / `\pageref`; the **Labels** window lists the labels.
- Define your own macros in a file that every conversion reads.
- Convert LaTeX that Word cannot reproduce exactly by approximation, after listing what changes.
- Record conversions as tracked changes when Track Changes is on.
- Get ordinary Word equations: documents do not need CorrectEqn to be opened or edited.

## Requirements

- Windows, Word 2013 or later (desktop, 32- or 64-bit)
- .NET Framework 4.7.2 and the Visual Studio 2010 Tools for Office Runtime (VSTO runtime)

## Installing

1. Download `CorrectEqn-<version>.zip` from the [Releases](https://github.com/IkuzakIkuzok/CorrectEqn/releases) page.
2. Extract the whole zip file (any folder will do).
3. Run `install.cmd` in the extracted folder. When Windows says the publisher cannot be verified, choose **Install**.
4. Restart Word if it is running. The **LaTeX → Equation** button appears on the Insert tab.

Administrator rights are not needed unless .NET Framework 4.7.2 or the VSTO runtime is missing; `setup.exe` then
installs them first. The installer keeps its files in `%LOCALAPPDATA%\CorrectEqn`.

To update, click **Check for Updates** in the LaTeX ribbon group. To uninstall, use Windows Settings → Apps.
For details, and for what to do when installation fails, see
[Installing, updating and uninstalling](docs/USAGE.md#installing-updating-and-uninstalling) in the user guide.

## Getting started

Conversion works in the main text, footnotes, endnotes, text boxes, headers and footers.

1. Type the LaTeX in the document, e.g. `$\frac{a}{b}$` or `\begin{align} x &= 1 \end{align}`.
2. Select it.
3. Press **LaTeX → Equation** on the Insert tab.

To insert LaTeX written elsewhere, copy it and press **Insert → LaTeX → Paste LaTeX**.
To write LaTeX with help for braces and environments, press **Insert → LaTeX → LaTeX Editor**, write it, and press
**Ctrl+Enter**. With the cursor in an equation, the editor opens with that equation as LaTeX.

## Documentation

- [User guide](docs/USAGE.md): every operation, with its rules, messages and limits.
- [LaTeX reference](docs/LATEX-REFERENCE.md): the LaTeX that is supported, approximated or not supported, and macro
  definitions.
- Developers can also build the add-in from source; see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
