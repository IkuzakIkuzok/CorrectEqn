# Split the README into a README, a user guide and a LaTeX reference

- Status: Approved
- Task ID: 20261220-docs-split
- Branch: agents/docs-split

---

## 1. Objective

`README.md` (329 lines) and `README.ja.md` (293 lines) hold an overview, a user manual, the LaTeX reference and
implementation notes together, with the installation at the end. Split them by purpose:

- the **README** is for starting to use CorrectEqn;
- the **user guide** is for using it fully;
- the **LaTeX reference** is for answering questions about what is accepted;
- implementation details are written only where a user needs them for a decision or an action; the rest moves to
  the developer documents.

The human decided (2026-12-20): this structure; the **Help** button opens the user guide; Claude writes the documents
and the related code and test changes itself (no Codex run); links between documents are relative, so that a page
opened at a version tag leads to the same version of the other documents; macro file handling goes to the user guide
and macro syntax to the reference; `docs/DEVELOPMENT.md` defines each document's responsibility so the README does not
grow again.

## 2. Requirements

- R1: New files with the content of 3.2; the READMEs reduced to 3.1 (both languages).
- R2: No user-facing information is lost, except the items 3.4 removes; outdated statements are corrected (3.4).
- R3: Links between documents are relative (3.5).
- R4: **Help** opens the user guide of the running version (3.6).
- R5: `docs/DEVELOPMENT.md` defines the documents' responsibilities and wording rules, and holds the moved
  implementation details (3.7).
- R6: Tests that read the READMEs read the new files (3.8).

## 3. Design

> Everything in this section is **Fixed**. Neither Codex nor Claude changes it without human approval.

### 3.1 Files

| File | Language | Role |
|---|---|---|
| `README.md` / `README.ja.md` | en / ja | Overview, features, requirements, installation, getting started, links |
| `docs/USAGE.md` / `docs/USAGE.ja.md` | en / ja | User guide: every operation, its rules, messages and limits |
| `docs/LATEX-REFERENCE.md` / `docs/LATEX-REFERENCE.ja.md` | en / ja | Accepted LaTeX, spacing and style rules, macro definition syntax, approximate conversion, unsupported LaTeX |
| `docs/DEVELOPMENT.md`, `docs/WORD-BEHAVIOR.md`, `docs/OMML-COVERAGE.md` | en | Unchanged roles (developers) |

Each user document starts with its title and a link to the other language's version, as the README does today.

README content, in this order (about 100 lines per language):

1. Title, language link, one-sentence description, the demo GIF, the sentence on the UI language.
2. **Features**: one line each — converting selected LaTeX; Paste LaTeX; the LaTeX Editor (brace completion,
   indentation, live error display); editing an existing equation as LaTeX; equation numbers, labels and references
   (with the Labels window); user macros; approximate conversion; Track Changes; the result is an ordinary Word
   equation that does not need CorrectEqn.
3. **Requirements** (as today).
4. **Installing**: the four steps and the sentence on administrator rights (as today); one sentence each on updating
   (**Check for Updates**) and uninstalling, with a link to the user guide for details.
5. **Getting started**: the three ways (convert a selection, Paste LaTeX, LaTeX Editor) in a few lines each.
6. **Documentation**: links to the user guide, the LaTeX reference and `docs/DEVELOPMENT.md`.

### 3.2 Where each part of today's README goes

Headings below are the English ones; the Japanese files mirror them.

| Today (README.md) | Goes to |
|---|---|
| Intro paragraphs (description, GIF, UI language, "ordinary Word equation") | README 1–2 |
| Usage: where conversion works (stories, comments, Read Mode, forms, numbers only in the main text) | USAGE "Where you can convert" |
| Usage: the three steps, caret conversion, caret after conversion, one undo step, error messages | USAGE "Converting LaTeX in the document"; README 5 (short) |
| Usage: Paste LaTeX paragraph | USAGE "Pasting LaTeX"; README 5 (short) |
| Usage: LaTeX Editor paragraph (keys, completion, indentation, live errors, Esc) | USAGE "LaTeX Editor"; README 2/5 (short) |
| Usage: editing an existing equation (from the editor paragraph) | USAGE "Editing an existing equation" |
| Usage: Track Changes paragraphs | USAGE "Track Changes" |
| Usage: Help sentence | USAGE "Help" |
| Inline and display equations (table and paragraphs) | USAGE "Inline and display equations" |
| Equation numbers | USAGE "Equation numbers" |
| References (\label/\ref, Labels window, field updates, label names) | USAGE "References and labels"; the bookmark-name encoding to DEVELOPMENT (3.7) |
| Supported LaTeX (table and all notes) | LATEX-REFERENCE "Supported LaTeX" |
| Macros: the button, the file location, Notepad, examples file, reading on every conversion, missing or empty file, every document, expansion in the result, file errors stop conversion | USAGE "Macros" |
| Macros: accepted commands, names, arguments, optional arguments, expansion limit, what is not accepted | LATEX-REFERENCE "Macro definitions" |
| Approximate conversion: the dialog (Yes/No, list, single undo, retry error, macros first) | USAGE "Approximate conversion" |
| Approximate conversion: the rules and the substitution list | LATEX-REFERENCE "Approximate conversion" |
| Not supported: LaTeX items (environments, array features, commands, symbols, color, fonts, packages, delimiter sizes, nesting depth) | LATEX-REFERENCE "Not supported" |
| Not supported: several equations per selection, selections with non-text content, whole-document conversion, the original LaTeX not being kept | USAGE "Limitations" (corrected, 3.4) |
| Requirements | README 3 |
| Installing: steps, administrator rights | README 4 |
| Installing: troubleshooting, updating details (startup check, **Check at Startup**, `update.json`), installing a newer zip, uninstalling details | USAGE "Installing, updating and uninstalling" |
| "Developers can build from source" | README 6 |

Headings the README consistency tests read stay in the reference with the same text: `## Supported LaTeX`,
`## Approximate conversion`, `## Not supported` (ja: `## 対応している LaTeX`, `## 近似変換`, `## 対応していないもの`).

Content is moved, not rewritten: sentences keep their wording except where a sentence refers to another part
("see References", "below", "this page"), which becomes a relative link or is reworded for its new place, and the
items of 3.4.

### 3.3 Cross references

Where USAGE describes a rule whose details are in the reference (approximate conversion rules, macro syntax,
supported environments), it links to the reference section; the reference links back to USAGE for operations
(the Macros button, the approximation dialog).

### 3.4 Removed or corrected

- Removed: "Environments are written one row per line, indented by two spaces." (and the Japanese sentence).
- Removed: the release-1.0.0 sentence in the installation troubleshooting ("…but the `install.cmd` of release 1.0.0
  does not"); the Unblock steps stay in USAGE as the remedy when installation fails with that message.
- Corrected: "**Reverse conversion**: Word equation → LaTeX is not supported, and the original LaTeX is not kept in
  the document." becomes, in USAGE "Limitations": the original LaTeX is not kept in the document; **LaTeX Editor**
  writes an existing equation back as LaTeX (link to "Editing an existing equation"), which may differ from what was
  typed (macros are expanded, spelling is normalized). Japanese likewise.
- Moved out of user documents (to DEVELOPMENT, 3.7): the label bookmark-name encoding table (`_c _h _d _u`, `_k`,
  `_x` + four hex digits); the sentence on `m:box` in the spacing correction ("For this, `:`, `!`, … are placed in a
  box (`m:box`)."). Kept for users: labels are stored in bookmarks named `CEq_…` that appear in Word's **Bookmark**
  and **Cross-reference** dialogs, `CEq_` must not be used for other bookmarks, and how long a label can be: its
  encoded form must fit 36 characters, counted per UTF-16 code unit of the label — an ASCII lowercase letter or digit
  counts 1, `:` `-` `.` `_` and an ASCII uppercase letter count 2, every other UTF-16 code unit counts 6, so a
  character outside the Basic Multilingual Plane (a surrogate pair, such as an emoji) counts 12 (the Japanese text
  says the same); the spaces around `:` and the arrows are space characters that can be seen and deleted in Word.

### 3.5 Links

- Every link from one repository document to another is relative: from the READMEs `docs/USAGE.md`,
  `docs/LATEX-REFERENCE.md`, `docs/DEVELOPMENT.md`; from `docs/` files `USAGE.md`, `LATEX-REFERENCE.md`,
  `../README.md`; section links with `#anchor` as GitHub generates them. No absolute `github.com/…/blob/…` links to
  repository files.
- The language link of each pair points to the other file of the pair.
- The demo GIF path stays relative (`docs/images/demo.gif` from the README).

### 3.6 Help button

- `UiStrings.HelpReadmeFile` becomes `docs/USAGE.ja.md` (ja) / `docs/USAGE.md` (en) (rename the property to
  `HelpFile`).
- Screen tip: 「使い方の説明 (ユーザーガイド) をブラウザーで開きます」 / "Opens the user guide in your browser".
- Error: 「ブラウザーでユーザーガイドを開けませんでした。」 / "Could not open the user guide in your browser."
- The URL is built as today (`ReleaseFeed.ReadmeUri`: the running version's tag, `main` for a development build);
  rename it `DocumentUri` and its comment. Releases before this change open their own README, as today.

### 3.7 docs/DEVELOPMENT.md

- A new section **"User documentation"** replacing "README wording":
  - the responsibilities of 3.1, stated as rules: the README lists a feature in one line and links to the guide; it
    has no key-by-key behaviour, no command lists, no rule details, no messages; it stays at about 100 lines per
    language;
  - where a change is documented: operations, messages and limits in USAGE; accepted syntax, spacing, styles,
    approximations and unsupported LaTeX in LATEX-REFERENCE; implementation details in DEVELOPMENT or
    WORD-BEHAVIOR; a new feature gets one README line only when it is a new kind of operation;
  - links relative (3.5);
  - the existing wording rules, applied to all user documents (both languages of each document describe the same
    behaviour; each is understandable on its own; no release-note wording; one term per concept; one feature per
    paragraph; check the behaviour before writing; review the other language when changing one).
- A new section **"Label bookmark names"** with the encoding moved from the README.
- The `m:box` sentence moved into the existing spacing / Word-behaviour material of DEVELOPMENT (or WORD-BEHAVIOR
  if a matching section exists there).
- References to "the README" that now mean another document are updated (the `ReadmeConsistencyTests` paragraph:
  the reference files; "see the README" for installing: the README is still right; the `HelpCommand.cs` row: opens
  the user guide).

### 3.8 Tests

Each test reads the file where its text now is; assertions are otherwise unchanged except for 3.4:

- `ReadmeConsistencyTests`: `README.md` / `README.ja.md` → `docs/LATEX-REFERENCE.md` / `docs/LATEX-REFERENCE.ja.md`
  (same headings). Rename the class to `ReferenceConsistencyTests`.
- `ExplicitSpacingTests`, `FunctionOperandTests`: the reference files.
- `MathClassSpacingTests`: the reference files; its expected paragraph loses the `m:box` sentence (3.4).
- `OmmlLatexWriterTests.ReadmeDescribesReplacementAfterKeyboardNavigation`: the USAGE files; the expected text
  without the removed layout sentence.
- `ReleaseFeedTests`: the renamed method; add rows for `docs/USAGE.md` and `docs/USAGE.ja.md` (tag and `main`).
- New: `DocumentLinksTests` (Core.Tests): in the six user documents and `docs/DEVELOPMENT.md`, every Markdown link
  to a repository file is relative and resolves to an existing file (anchors not checked); no link starts with
  `https://github.com/IkuzakIkuzok/CorrectEqn/blob/`.

## 4. Constraints

- No change to the converter, the editor, or any behaviour other than the Help button's target and strings.
- Keep encodings (UTF-8) and line endings of the files touched; new files UTF-8 with CRLF like the READMEs.
- English and Japanese documents stay equivalent (the C6 translation test keeps passing).
- `CLAUDE.md`, `AGENTS.md` and `.agents/spec-template.md` mention the README; they are not changed in this task
  (any wording change there is proposed separately).

## 5. Non-goals

- Rewriting or adding explanations beyond 3.2–3.4; new screenshots.
- Changing `docs/WORD-BEHAVIOR.md` or `docs/OMML-COVERAGE.md` beyond receiving the `m:box` sentence if it fits there.
- Release notes (done at release time).

## 6. Implementation freedom

- Section order inside USAGE and LATEX-REFERENCE beyond 3.2, and their sub-headings.
- The exact short texts of README 2 and 5, within 3.1.

## 7. Acceptance criteria

| ID | Condition / input | Expected result | Requirement | Verification |
|----|-------------------|-----------------|-------------|--------------|
| A1 | Core and Update tests | Pass, with the changes of 3.8 | R6 | Automated |
| A2 | `DocumentLinksTests` | Passes; fails when a link is made absolute or points to a missing file (checked once by hand during the work) | R3 | Automated |
| A3 | Today's README.md against the new English files (README.md, docs/USAGE.md, docs/LATEX-REFERENCE.md, docs/DEVELOPMENT.md), excluding the items of 3.4 | Claude checks with a script and reports each kind: (a) every sentence of a prose paragraph or list item (split at `. `) is present; (b) every backtick span (each command list item, each code token) occurs at least as many times in total as before; (c) every Markdown table row is present with the same cells (whitespace normalized); (d) every fenced code block (the macro example) is present verbatim. Any difference is listed and justified in the report | R2 | Automated (script, not a test) |
| A4 | Same for README.ja.md against the new Japanese files (sentences split at `。`) and docs/DEVELOPMENT.md for the moved details | As A3 | R2 | Automated (script) |
| A5 | `README.md` and `README.ja.md` line counts | At most 120 lines each | R1 | Automated (script) |
| A6 | Start Word with the add-in built from this branch (Office in Japanese); press **挿入 → LaTeX → ヘルプ** | The browser opens the address `https://github.com/IkuzakIkuzok/CorrectEqn/blob/main/docs/USAGE.ja.md` (a development build opens `main`). Before the branch is merged the page there does not exist yet (GitHub shows 「404」); only the address is checked | R4 | Manual |
| A7 | With the branch on GitHub (pushed by the human), open `https://github.com/IkuzakIkuzok/CorrectEqn/blob/agents/docs-split/docs/USAGE.md` and click the link to the LaTeX reference | The reference opens, and its URL contains `/blob/agents/docs-split/` | R3 | Manual |

## 8. Validation

```sh
dotnet format CorrectEqn.slnx --verify-no-changes --severity info
"C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe" CorrectEqn.slnx -restore -p:Configuration=Release -warnaserror -nologo -v:m
powershell -ExecutionPolicy Bypass -File tools/Test-TestAutomation.ps1 -Configuration Release -Expect Absent
dotnet test CorrectEqn.Core.Tests/CorrectEqn.Core.Tests.csproj -c Release
dotnet test CorrectEqn.Update.Tests/CorrectEqn.Update.Tests.csproj -c Release
```

Then A3–A5 (scripts) and A6–A7 by the human.

## 9. Open questions

- (none)
