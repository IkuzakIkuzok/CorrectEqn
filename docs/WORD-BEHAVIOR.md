# How Word behaves with CorrectEqn's output

Findings from Word (Microsoft 365, Windows, Cambria Math) about what the add-in writes and does: how inserted OMML is
rendered, what Word changes in stored data, and how its object model behaves. Word does not always follow the file
format specification or its own documentation, so check here before relying on a construct or an operation, and add
what you find. Each entry gives the date it was checked and the task that relied on it.
Results for OMML elements and properties that CorrectEqn does not generate are in [OMML-COVERAGE.md](OMML-COVERAGE.md).

## Rendering

Checked by inserting OMML with `Range.InsertXML` and exporting to PDF.

Before trusting a check, confirm that the Word installation renders a Word-built reference equation correctly (a
stretching `\left( \frac{a}{b} \right)`, for example). A malfunctioning installation once rendered every delimiter
without stretching and rewrote the inserted XML (2026-12-09).

### Not shown as intended

| Construct | What Word does | Consequence | Checked |
|---|---|---|---|
| U+0338 COMBINING LONG SOLIDUS OVERLAY after a symbol | Shown as a separate slash after the symbol, not over it | `\not` only where Unicode has a precomposed negated character; the eight amssymb negations without one are unsupported | 2026-12-10, 20261210-boxed-cancel-not |
| Variation selectors U+FE00 / U+FE01 after script capitals (chancery / roundhand) | Kept in the document, but the glyph is the same as without them (Cambria Math has one script style), and extra width is added | `\mathscr` cannot be told apart from `\mathcal`; unsupported | 2026-12-10, 20261210-approximate-conversion |
| `⟮ ⟯` (U+27EE/F) and `⎰ ⎱` (U+23B0/1) as `m:d` delimiters | Do not stretch (`(` and `⟨` in the same document do) | `\lgroup \rgroup \lmoustache \rmoustache` unsupported | 2026-12-10, 20261210-latex-symbols |
| `m:aln` in the run properties of an `m:eqArr` row | Ignored: rows stay centered | Alignment uses a literal `&` run instead | 2026-12-09, 20261209-latex-to-omml |
| `m:eqArr` row with several `&` pairs and no gap run (`a&=b&c&=d`), no equation number | The pairs touch: "a = bc = d" | A U+2003 run before every even-numbered `&` in `align`, `align*`, `aligned` | 2026-12-14, 20261214-explicit-spaces |
| The same `m:eqArr` when a row ends with an equation number (`#(1)`) | Word spreads the pairs across the line itself, with or without a U+2003 run | The U+2003 run only matters without equation numbers; the README says so | 2026-12-14, 20261214-explicit-spaces |
| U+2004 run, relation, U+2004 run, then `−` (`a\iff -1`) | The minus stays a prefix sign | The spaces of `\iff` need no box | 2026-12-14, 20261214-explicit-spaces |
| `m:d` containing `m:eqArr` (Word's own `cases` form) | Renders, but the gap between value and condition is cramped | `cases` uses `m:d` + `m:m` | 2026-12-09, 20261209-latex-to-omml |
| `m:sty` or `m:scr` on a text run (`m:nor`) | No effect: the text stays upright and in the text font | Bold / italic text uses `w:b` / `w:i` in the run's `w:rPr` | 2026-12-10, 20261210-exact-commands |
| `w:i` on a text run, then the paragraph style is set again (`Paragraph.Style`, or `Paragraph.Format` with a different style) | `w:i` is removed from the equation's text runs and also from directly formatted text after the equation in the same paragraph; `w:b` stays | The add-in no longer sets the style again: it inserts the target paragraph's own `WordOpenXML` package with the body replaced, which keeps style, numbering and all run formatting | 2026-12-10, 20261210-exact-commands, 20261210-paragraph-restore |
| An `m:eqArr` taller than a page (80 rows) | Not split: the equation moves whole to the next page, and the rows that do not fit (61–80) are not shown, also in PDF export | `\\*` needs no conversion of its own; very long arrays are cut off in Word | 2026-12-12, 20261212-environment-options |
| `m:acc` with U+20D7 COMBINING RIGHT ARROW ABOVE over several letters | The arrow stretches over all of them (also U+20D6, U+20E1) | `\vec{AB}` shows a long arrow, unlike LaTeX's small one | 2026-12-10, 20261210-exact-commands |
| U+00B7 MIDDLE DOT in an `m:r` between letters | Spaced as an operator on both sides | `\cdotp` does not look like LaTeX's punctuation dot (tight before it); left unchanged | 2026-12-13, 20261213-punct-spacing |
| `,` directly after an `m:func` (`\sin x,y`) | A gap before the comma, also when no space run follows the function (`\sin x{,}y`) | Word's own spacing after a function; not caused by the space after punctuation | 2026-12-13, 20261213-punct-spacing |
| `−` after an `m:func` whose `m:e` holds only `(` (`[(]` in `m:e`, then `[−][x][)]`) | The minus gets binary-operator spacing: "sin( − x)" | A whole bracket pair after a function name goes into `m:e` | 2026-12-14, 20261214-function-operand |
| `−` after an `m:nary` whose `m:e` holds only `(` (`\int(-x)`, `\sum_i(-1)^i`) | The minus gets binary-operator spacing: "∫( − x)", "∑( − 1)ⁱ" | A whole bracket pair in a large operator's operand goes into `m:e` | 2026-12-14, 20261214-nary-operand |
| Items after an `m:func` (`f(x)` after `lim`, `B` after `det A⁻¹`, `x` after `sin 2`) | A gap after the function, where LaTeX has none | Items TeX sets without space after the first one go into `m:e`; the argument still ends at operators, relations, punctuation, functions, fractions, `\left`, spaces and text | 2026-12-14, 20261214-function-operand |

### Normalized by Word

| Construct | What Word stores | Consequence | Checked |
|---|---|---|---|
| Math-italic letters (U+1D6E4 …, U+1D6A4, U+1D6A5) | The plain letter (Γ, ı, ȷ) without a style | Emit the plain letter; it is shown in italic | 2026-12-10, 20261210-latex-symbols |
| `m:sty` = `i` on a run | Dropped (italic is the default for letters) | Only `m:sty` = `p` makes a letter upright; `\Gamma` (upright) and `\varGamma` (italic) stay distinct | 2026-12-10, 20261210-latex-symbols |
| `m:sty` = `i` on digits | Dropped; digits stay upright (Unicode has no italic digits) | `\mathit{1}` cannot be italic | 2026-12-10, 20261210-exact-commands |
| `m:baseJc` = `bot` or `center` in `m:eqArrPr` | `bot` is rendered as bottom but dropped when saved; `center` (the default) is dropped | Write `bottom` | 2026-12-12, 20261212-environment-options |
| Default property values (e.g. `m:pos` = `bot`, `m:vertJc` = `top` in `m:groupChrPr`) | Omitted | Compare rendered output, not stored XML, when checking a mapping | 2026-12-10, 20261210-x-arrows |
| Adjacent `m:r` with the same properties (`[1][,][5]`) | Merged into one run (`1,5`) when saved | Compare rendering, not run boundaries | 2026-12-13, 20261213-punct-spacing |

### Works as expected

| Construct | Result | Used for | Checked |
|---|---|---|---|
| `,` or `;` in an `m:r`, alone or in one run with its neighbors, in display, inline and script positions | No space after it | LaTeX's thin space after punctuation is written as a U+2009 run | 2026-12-13, 20261213-punct-spacing |
| U+2009 run between `,` and `−` (`(a,-b)`) | The minus stays a prefix sign, without binary-operator spacing | The space after punctuation | 2026-12-13, 20261213-punct-spacing |
| `:` in an `m:r` between letters (`a:b`, `f:A→B`) | Spaced like punctuation, not as a relation as in LaTeX | `:` goes in an `m:box` with U+2004 runs around it | 2026-12-14, 20261214-math-classes |
| `!` in an `m:r` (`n!`, before `=` or `+`) | Sometimes a gap after it, as after a closing bracket | `!` goes in an `m:box` | 2026-12-14, 20261214-math-classes |
| `△` (U+25B3) in an `m:r` (`\triangle ABC`) | Spaced as a binary operator; TeX's `\triangle` is ordinary | `\triangle` goes in an `m:box` | 2026-12-14, 20261214-math-classes |
| `m:box` with no properties around one symbol | The content is spaced as an ordinary symbol, in display, inline and script positions | Used to cancel Word's own class of a symbol | 2026-12-14, 20261214-math-classes |
| `m:groupChr` (`\xrightarrow`) between letters | No relation spacing around it; treated as ordinary | U+2004 runs around `\xrightarrow`, `\xleftarrow` | 2026-12-14, 20261214-math-classes |
| U+2004 run, `m:box` holding `:`, then `=` in an `m:r` (`x:=y`) | A gap between `:` and `=` (Word spaces `=` as a relation after the ordinary box) | Every relation next to a boxed `:` is boxed too; boxing both, or `:=` in one box, renders as LaTeX | 2026-12-14, 20261214-math-classes |
| `−` or `+` directly after a boxed relation and a U+2004 run (`x:=-1`, `a:-1`) | Binary-operator spacing ("x := − 1"); an unboxed `=` keeps the minus a prefix sign | A sign next to a corrected relation goes in an `m:box`, which renders as a prefix sign | 2026-12-14, 20261214-math-classes |
| `m:nary`, `m:func`, `m:f` after a boxed `:=` and a U+2004 run | Same gap as after a plain `=` | No correction needed | 2026-12-14, 20261214-math-classes |
| `m:borderBox` with empty properties | A box around the content | `\boxed` | 2026-12-10, 20261210-boxed-cancel-not |
| `m:borderBox` with all four `hide*` and `strikeBLTR` / `strikeTLBR` | Only the diagonal strokes, also across a fraction | `\cancel \bcancel \xcancel` | 2026-12-10, 20261210-boxed-cancel-not |
| `m:groupChr` with an arrow, `pos` = `vertJc` = `bot` | Arrow under the content, stretched to it, on the baseline; content in script size | `\xrightarrow{…}` | 2026-12-10, 20261210-x-arrows |
| Same with `pos` = `vertJc` = `top` | Arrow over the content, on the baseline | `\xrightarrow[…]{}` | 2026-12-10, 20261210-x-arrows |
| `m:phant` (`show` 0, `zeroAsc` 1, `zeroDesc` 1) as a row of an `m:eqArr` | Invisible, takes width only; kept unchanged | Matching the arrow to the wider label | 2026-12-10, 20261210-x-arrows |
| `m:d` without `m:grow` | Delimiters stretch (also with `grow` = `1`, `on`, or empty) | All `\left … \right` | 2026-12-09, 20261209-latex-to-omml |
| `m:phant` with `show` 0 | A blank the size of the content | `\phantom` | 2026-12-10, 20261210-exact-commands |
| `m:phant` with `show` 0, `zeroAsc` 1, `zeroDesc` 1 | Width only; a surrounding `m:d` does not grow | `\hphantom` | 2026-12-10, 20261210-exact-commands |
| `m:phant` with `show` 0, `zeroWid` 1 | Height only; a surrounding `m:d` grows to it | `\vphantom` | 2026-12-10, 20261210-exact-commands |
| `m:groupChr` with an arrow, `pos` `top` and `vertJc` `bot` (or `bot` and `top`) | Arrow over (under) the content, stretched to it; content at normal size on the baseline | `\overrightarrow`, `\underrightarrow`, … | 2026-12-10, 20261210-exact-commands |
| `w:color` in the `w:rPr` of math and text runs | The runs are coloured; the characters a structure draws (fraction bar, radical sign, `m:d` delimiters, n-ary symbol, accent, bar, group character, border box) stay black | `\color`, `\textcolor` | 2026-12-10, 20261210-color |
| `m:ctrlPr` with `<w:rPr><w:color …/></w:rPr>` as the last child of a structure's properties | The structure's own characters take the colour; Word keeps the `m:ctrlPr` | `\color`, `\textcolor` | 2026-12-10, 20261210-color |
| `w:b`, `w:i`, `w:rFonts` in the `w:rPr` of a text run | Bold, italic, the given font | `\textbf`, `\textit` | 2026-12-10, 20261210-exact-commands |
| `m:f` with `m:type` `skw` | Skewed fraction (raised numerator, slash, lowered denominator), inline and display; kept | `\sfrac`, `\nicefrac` | 2026-12-12, 20261212-omml-leaf-commands |
| `m:phant` without `show`, with `zeroAsc` and/or `zeroDesc` | Content shown; the zeroed side no longer enlarges a surrounding radical | `\smash`, `\smash[t]`, `\smash[b]` | 2026-12-12, 20261212-omml-leaf-commands |
| `m:phant` without `show`, with `zeroWid` 1 | Content shown from its position; what follows overlaps it | `\mathrlap` | 2026-12-12, 20261212-omml-leaf-commands |
| `m:groupChr` with U+23B4 / U+23B5 / U+23DC / U+23DD, wrapped in `m:limUpp` / `m:limLow` | Bracket or parenthesis stretched over (under) the content, label above (below) it | `\overbracket`, `\underbracket`, `\overparen`, `\underparen` | 2026-12-12, 20261212-omml-leaf-commands |
| `m:eqArrPr` `m:baseJc` `top` / `bottom` | First / last row on the surrounding baseline, in display and inline math and inside a numbered row; no `baseJc` centers the array | `aligned[t]`, `aligned[b]`, `gathered[t]`, `gathered[b]` | 2026-12-12, 20261212-environment-options |
| `m:sPre`, also with an empty `m:sub` or `m:sup`, and as the base of `m:sSup` | Scripts right-aligned before the base; an empty script prints nothing; scripts after the base work | `\prescript` | 2026-12-12, 20261212-omml-leaf-commands |
| `m:nary` with an empty `m:e` and the operand after it; with a hidden zero phantom in `m:e`; inside `m:sPre` and `m:limLow` / `m:limUpp` | Empty `m:e` leaves a gap of about one em before the operand; the phantom removes it. Corner scripts sit at the operator; limits are centred on it | `\sideset` | 2026-12-12, 20261212-sideset |
| `m:f` (bar or `noBar`) inside a fraction part, at any depth, or in a matrix cell, in display math | Drawn at the same size as a top-level fraction; in inline math each level is smaller | `\dfrac`, `\dbinom`, `\cfrac`, `\displaystyle` inside display fractions | 2026-12-13, 20261213-cfrac-style |
| `m:box` with `argSz` −1 as the whole content of each part of an `m:f` (bar or `noBar`), in display math | Both parts at script size, also inside a fraction part or a matrix cell; a fraction inside such a part has script-script parts; bar gaps stay those of a full-size fraction | `\frac`, `\binom`, `\tfrac`, `\tbinom` in text style in display math | 2026-12-13, 20261213-nested-frac |
| `m:limLow` / `m:limUpp` (also `m:limUpp` around `m:limLow`) in `m:fName` | Limits under / over the name in every position, also in inline math, a fraction part or a script; Word does not move them to the side as it does for `m:nary` | `\lim`-type functions in display style, and with `\limits` | 2026-12-13, 20261213-limit-functions |

### `m:scr` × `m:sty`

Letters, Greek capitals and digits with each combination (2026-12-10, 20261210-exact-commands). "None" means no
`m:sty`.

| `m:scr` | none | `p` | `i` | `b` | `bi` |
|---|---|---|---|---|---|
| (none) | italic (digits upright) | upright | italic | bold upright | bold italic (digits bold upright) |
| `sans-serif` | sans italic | sans upright | sans italic | sans bold | sans bold italic |
| `script`, `fraktur` | the alphabet | the alphabet | the alphabet | bold alphabet | bold alphabet |
| `monospace`, `double-struck` | no effect of `m:sty` | | | | |

A missing `m:sty` therefore means italic, also for `sans-serif`: `\mathsf` needs `p` to be upright.

### `m:argSz` in an `m:box`

Content wrapped as `<m:box><m:e><m:argPr><m:argSz m:val="n"/></m:argPr>…</m:e></m:box>`, rendered at a larger zoom
and compared by eye, in display and inline math (2026-12-12, 20261212-style-switches).

Word has three size levels: normal (the equation's own size), script (Word's size for a subscript) and script-script
(a subscript of a subscript). `argSz` moves the content from the level where the box is, not to a fixed level, and
nested boxes add up (−1 inside −1 gives script-script; +1 inside −1 is back to normal).

| Level where the box is | −2 | −1 | 0 | +1 | +2 |
|---|---|---|---|---|---|
| Normal (top of the equation) | script-script | script | unchanged | unchanged (nothing grows past normal) | unchanged |
| Script (in `x_{…}`; also an inline fraction's numerator) | script-script (clamped) | script-script | unchanged | normal | normal |
| Script-script (in `x_{y_{…}}`) | unchanged (clamped) | unchanged (clamped) | unchanged | **script** | **script, not normal** |
| Script-script, content an `m:m` | | | | **normal, not script** | |

Enlarging from script-script is irregular:
- Ordinary content goes up at most one level: `+2`, and `+1` inside `+1`, both give script size, the same as one `+1`.
- A matrix (`m:m`) given `+1` jumps two levels to normal size, so a matrix cannot be set at script size there. A
  matrix without a box in a subscript has its cells at script size, like the rest of the subscript.

What follows the box and what does not:
- Follows the size:
  - glyphs, including text runs (`m:nor`);
  - spacing around binary operators and relations: Word drops it at reduced size and restores it with `+1`, as LaTeX
    does in script styles;
  - scripts, radicals, accents, `m:d` delimiters, `m:limLow` (as for `\lim`);
  - the content of `m:eqArr`, `m:m` and `m:borderBox`, which are resized with everything else.
- Does not follow:
  - Fractions: a fraction under `−1` is drawn raised (its bar near the top of the neighbouring letters) and with
    smaller parts than a native fraction in a subscript. `+1` does not enlarge a fraction in inline math, but `+1`
    inside a numerator enlarges that numerator.
  - Large operators (`m:nary`): their form follows where they sit, not the box. In display math Word draws the
    display form (large symbol; limits above and below unless `limLoc` is `subSup`) at the top level and inside
    `m:d`, `m:rad`, `m:eqArr`, `m:m`, `m:box`, `m:limLow` and a linear (`lin`) fraction. In the numerator or
    denominator of a stacked fraction and in scripts it draws the inline form (text-size symbol, limits at the side)
    whatever the `limLoc`, as LaTeX does in text style. Under `−1` in display math the limits stay above and below;
    `+1` around an `m:nary` in a display fraction's numerator still gives the inline form (2026-12-13, probe cases
    `NF*` of `tools/render/Invoke-OmmlProbe.ps1`).
- Word does not distinguish display and inline math for superscript position or radical spacing either: `x^2` and
  `\sqrt{x}` look the same in both.

### Caveats

- `m:groupChr` sets its content in script size when `pos` = `vertJc` (the character on the baseline), and at normal
  size when they differ (the content on the baseline).
- An `m:groupChr` arrow is only as wide as its content: a short label gives an arrow no longer than `→`. Pad the
  content (CorrectEqn uses an EM SPACE on each side).
- Structures that copy part of the input (such as the `m:phant` copy above) do not follow later edits in Word.

## Bookmarks and fields

Checked through the object model (`Bookmarks`, `Fields`, `Range.InsertXML`) in a separate Word instance.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Bookmark name longer than 40 characters, through `Bookmarks.Add` or in `w:bookmarkStart` inserted with `InsertXML` | Cut to the first 40 characters without an error | Check a generated name's length before inserting it: a cut name no longer matches its source and can collide with another | 2026-12-11, 20261211-equation-references |
| Bookmark names differing only in case (also non-ASCII, e.g. Greek) | The same bookmark: `Exists` ignores case; adding `CEq_ABC` moves the existing `CEq_abc` (one bookmark remains) | A name cannot carry case information; encode it | 2026-12-11, 20261211-equation-references |
| Characters in a name through `Bookmarks.Add` | Letters (also Japanese, Greek, `Ä`), digits and `_` are accepted, also some letter-like symbols (U+02D0, U+02D7, U+00B7); `:` `-` `.` and space are refused (error "bookmark name is invalid"); a leading digit is refused; a leading `_` makes a hidden bookmark | `InsertXML` accepts a name with `:` that `Bookmarks.Add` refuses; do not rely on that | 2026-12-11, 20261211-equation-references |
| `w:bookmarkStart` / `w:bookmarkEnd` as children of an `m:e` in an `m:eqArr` row, around a `SEQ` complex field | Kept; the bookmark's text is the field result; `REF <name> \h` in body text shows it (`1`) and survives save and reopen | Equation numbers can be referenced | 2026-12-11, 20261211-equation-references |
| `InsertXML` of a bookmark whose name already exists in the document | The new bookmark is dropped silently; the existing one stays | Check `Bookmarks.Exists` before inserting | 2026-12-11, 20261211-equation-references |
| The same `w:id` (e.g. `0`) in bookmarks of separate `InsertXML` calls | Word renumbers ids; all bookmarks are kept | Ids need only be unique within one inserted paragraph | 2026-12-11, 20261211-equation-references |
| `Field.Update()` one by one in document order, REF fields before the SEQ fields they show | The REF fields keep the old numbers | Update SEQ fields first, then REF fields | 2026-12-11, 20261211-equation-references |
| `Document.Fields.Update()` (all at once) in the same document | REF fields show the new numbers | (Word's own full update orders this itself) | 2026-12-11, 20261211-equation-references |
| `Field.Code.OMaths.Count` for a `SEQ` field inside an equation | `1` | Tells a field inside math from one in text | 2026-12-11, 20261211-equation-references |
| `REF <name> \h` (also with `\* MERGEFORMAT`, `\* Lower`) to a bookmark inside an equation | The result is a copy of the bookmarked math: a math zone (`Result.OMaths.Count` = 1, Cambria Math) inside the text. In the interactive Word the user saw it as nothing (`()` for an `\eqref`) after renumbering, and the add-in's next reference insertion, which set `Result.Font`, failed with E_INVALIDARG | Do not rely on the result's text alone when checking a REF field: check `Result.OMaths` and its font | 2026-12-11, 20261211-equation-references |
| `REF <name> \h \# 0` or `\* Arabic` to the same bookmark | Plain text for a number; for a letter tag (`𝐴`) still a math zone | Not usable for `\tag` labels | 2026-12-11, 20261211-equation-references |
| `REF <name> \h \* CHARFORMAT` to the same bookmark | Plain text (`OMaths.Count` = 0) for numbers and tags, before and after renumbering and after `Document.Fields.Update()`; formatted like the field code's first character (font, bold, color of the replaced reference text) | CorrectEqn's reference fields use this switch | 2026-12-11, 20261211-equation-references |
| `Range.Font = …` on a collapsed range | Fails with E_INVALIDARG ("value does not fall within the expected range") | Keep formatting by replacing text with a placeholder character instead of copying fonts | 2026-12-11, 20261211-equation-references |
| `Fields.Add(range, wdFieldEmpty, "REF x \h", false)` | Code becomes ` REF x \h ` (Word adds one space on each side) | Pass the code without the outer spaces | 2026-12-11, 20261211-equation-references |

## Renaming the references to a label

Measured with `tools/probes/Measure-ReferenceUpdate.ps1` (Release, hidden Word, 2026-12-20, task 20261220-reference-cost).
The timed code runs inside Word through the test automation entry. Each document holds two numbered equations
(`eq:target`, `eq:other`) and N references to each, so 2N+2 fields: all in the main text (one per paragraph), or
spread over the main text, ten footnotes, ten comments, the primary header and a text box. The rename adds the new
bookmark on the old one's range, scans every story (`StoryRanges` and `NextStoryRange`, every field's `Code.Text`),
rewrites the matching codes, updates them, deletes the old bookmark, all in one `UndoRecord` custom record.
"Each" calls `Field.Update()` after each rewrite; "story" rewrites all codes and then calls `Fields.Update()` once per
story that holds one. Times are milliseconds or seconds of the whole rename unless noted.

| Layout | N | Scan | Each: rewrite + update | Story: rewrite, then `Fields.Update` | Tracked (as each) | Undo (each) |
|---|---|---|---|---|---|---|
| main | 100 | 27 ms | 1.8 s (18 ms a field) | 0.2 s + 0.5 s | 2.0 s | 11 ms |
| main | 1000 | 1.4 s | 111 s (111 ms a field) | 31 s + 80 s | 97 s | 85 ms |
| main | 3000 | 12 s | 528 s (176 ms a field) | not measured | not measured | 0.2 s |
| spread | 100 | 21 ms | 4.8 s | 0.2 s + 0.8 s (5 stories) | 18 s | 0.13 s |
| spread | 1000 | 0.65 s | 62 s | 6.0 s + 23.5 s (5 stories) | 1762 s (29 min) | 0.48 s |

Building the documents (not part of a rename: `Fields.Add` and `Field.Update` per reference, at the end of a story)
took 7 s for N = 100, 286 s for 1000 and 1939 s for 3000 in the main text.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Enumerating `Range.Fields` of a story and reading each `Code.Text` | Time grows faster than the number of fields in the story (main text: 27 ms for 202 fields, 1.4 s for 2002, 12 s for 6002); the same fields spread over several stories scan faster (0.65 s for 2002) | A full scan is cheap below about a thousand fields; it is the per-field rewrite that dominates | 2026-12-20, 20261220-reference-cost |
| `Field.Code.Text = …` then `Field.Update()` for each of N REF fields in one story | The cost per field grows with N (18 ms at 100, 111 ms at 1000, 176 ms at 3000) | Renaming a label with a thousand references takes minutes | 2026-12-20, 20261220-reference-cost |
| Rewriting all codes first, then `Fields.Update()` once per story | Faster than updating each field in the spread layout (30 s against 62 s for 1000); about the same in the main text (111 s against 111 s), since it also updates every other field of the story | Prefer it when the references are spread; it updates unrelated fields too | 2026-12-20, 20261220-reference-cost |
| `Field.Code.Text = …` with Track Changes on (main text) | The code keeps the old text as a tracked deletion: `Code.Text` reads `" REF CEq_new \h \* CHARFORMAT  REF CEq_old \h \* CHARFORMAT "`, the result reads both results (`11`), and each field gets several revisions (60 revisions for 10 fields) | With Track Changes on, a rewritten reference no longer matches CorrectEqn's exact field form until the revisions are accepted: refuse, or write fields another way, when tracking | 2026-12-20, 20261220-reference-cost |
| The same in the spread layout | Only some of the rewritten references read as the new form afterwards (42 of 100, 435 of 1000); the rename of 1000 took 29 minutes | As above; the tracked path is also by far the slowest | 2026-12-20, 20261220-reference-cost |
| `Document.Undo(1)` after a rename in one `UndoRecord` custom record | Restores the old codes, results and bookmark in one step, within 2 s in every case measured | One undo step for a rename is practical | 2026-12-20, 20261220-reference-cost |
| `Bookmarks.Add(newName, oldBookmark.Range)`, then deleting the old bookmark | Both take about 1 ms; the new bookmark holds the same text (`1`) | Renaming the bookmark itself costs nothing | 2026-12-20, 20261220-reference-cost |

### Rewriting the codes without updating the fields

A second run (same day) built the documents differently: the references are written as WordprocessingML with their
results in place and inserted with one `InsertXML` per story (0.15 s for 202 fields, 2.7 s for 6002, against 7 s
and 32 minutes with `Fields.Add`). "None" sets `Code.Text` only and updates no field; the label's number does not
change, so the shown results stay right.

| Layout | N | Scan | None: rewrite only | None: whole rename | Each, same kind of document | Full update afterwards (all stories) |
|---|---|---|---|---|---|---|
| main | 100 | 28 ms | 0.08 s | 0.16 s | 1.4 s | 0.6 s |
| main | 1000 | 1.6 s | 4.0 s | 7.1 s | 25 s | 28 s |
| main | 3000 | 12 s | 53 s | 77 s | not measured | 180 s |
| spread | 100 | 74 ms | 0.9 s | 1.0 s | 4.9 s | 1.5 s |
| spread | 1000 | 0.7 s | 3.9 s | 5.3 s | not measured | 68 s |

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| `Field.Code.Text = …` on a REF field without `Field.Update()`, to a bookmark that shows the same text | The result keeps the shown number; a later update of every field shows the same number | Renaming a label needs no field update | 2026-12-20, 20261220-reference-cost |
| The same rename (each) in documents built with `InsertXML` and with `Fields.Add` plus `Field.Update()` one by one in the same session | 25 s against 111 s for 1000 references in the main text; about the same for 100 (1.4 s against 1.8 s) | The cost depends on the document's state, not only on the number of fields; measure on documents that were saved and reopened before deciding limits | 2026-12-20, 20261220-reference-cost |
| Scanning the same document twice | 12 s the first time and 30 s the second time for 6002 fields in the main text | Times of one try vary; take them as orders of magnitude | 2026-12-20, 20261220-reference-cost |
| `Range.InsertXML` at the end of a footnote's `Range` (`Footnotes[n].Range.End`) | The content goes to the start of the next footnote, and for the last footnote into the footnote story outside every footnote; such references are not restored by undo and are gone after saving and reopening | Insert at least one character inside the note. The spread rows above (InsertXML documents) had about 5 % of the references misplaced this way | 2026-12-20, 20261220-reference-cost |
| `Document.Undo(1)` after a rename in one `UndoRecord` custom record, references in ten footnotes (30 to the label): added by `InsertXML` inside the notes, by `Fields.Add` as the add-in does, or by converting `\ref{…}` with the add-in; each with the document fresh or saved and reopened; codes rewritten with or without `Field.Update()` | Every reference and the old bookmark come back in all twelve cases (`tools/probes/Test-FootnoteReferenceUndo.ps1`) | One undo step restores a rename in footnotes | 2026-12-20, 20261220-reference-cost |

### Fresh and reopened documents

A third run (same day, `-State fresh,reopened`, references inserted inside their notes) built each document, then
either renamed at once or saved it as .docx, closed it, opened it again and renamed. "Again" is a second rename of the
same document after undoing the first.

| Layout | N | State | Scan | None: whole rename | None: again | Each: whole rename | Full update afterwards |
|---|---|---|---|---|---|---|---|
| main | 100 | fresh | 28 ms | 0.14 s | 0.19 s | 1.4 s | 0.5 s |
| main | 100 | reopened | 59 ms | 0.19 s | 0.19 s | 1.4 s | 0.6 s |
| main | 1000 | fresh | 1.5 s | 6.4 s | 7.3 s | 26 s | 28 s |
| main | 1000 | reopened | 1.5 s | 6.6 s | 21 s | 30 s | 61 s |
| main | 3000 | fresh | 12 s | 77 s | 62 s | 195 s | 182 s |
| main | 3000 | reopened | 12 s | 76 s | 45 s | 191 s | 187 s |
| spread | 100 | fresh | 23 ms | 0.24 s | 0.29 s | 4.4 s | 1.1 s |
| spread | 100 | reopened | 85 ms | 0.28 s | 0.32 s | 4.4 s | 1.0 s |
| spread | 1000 | fresh | 0.7 s | 21 s | 36 s | 60 s | 74 s |
| spread | 1000 | reopened | 0.7 s | 7.9 s | 22 s | 69 s | 72 s |

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Renaming in a document saved and reopened, against the same document right after `InsertXML` | About the same times in the main text (6.6 s against 6.4 s for 1000, 76 s against 77 s for 3000); the spread case varies between runs (8 s to 36 s for 1000) | Reopening does not make the rename faster or slower; the 111 s of the first run came from documents built field by field in the same session | 2026-12-20, 20261220-reference-cost |
| Rewriting `Code.Text` in one story as the story holds more fields | 0.8 ms per reference for 100 in the main text, 3.5 ms for 1000, 18 ms for 3000; the scan grows the same way (28 ms, 1.5 s, 12 s) | Both the scan and the rewrite grow faster than the number of fields; thousands of references in one story take a minute or more even without updates | 2026-12-20, 20261220-reference-cost |

### References and equations with tracked changes

`tools/probes/Probe-ReferenceRevisions.ps1` (task 20261220-rename-label) renames eq:target with Track Changes off, as the
rename would (new bookmark on the old one's range, codes rewritten, old bookmark deleted, one custom undo record), in
a document whose one reference or equation carries tracked changes; each outcome on a fresh copy, F9 after each.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Rewriting `Code.Text` of a reference converted with Track Changes on (not accepted; an insertion and a formatting change "font: +body font, check spelling" over the field) | The code changes and the insertion stays; the formatting change is gone. Accept all: the renamed reference shows `1`. Reject all: the reference goes and the LaTeX `\ref{eq:target}` comes back, with the old label. Saving and reopening keeps the rename; one undo brings back the old code and both revisions | Insertions survive a rewrite; tracked formatting on the code does not | 2026-12-20, 20261220-rename-label |
| Rewriting `Code.Text` of a reference deleted with Track Changes on | The deletion stays over the field. Accept all removes the reference; reject all restores it with the new code, showing `1` | Deletions survive a rewrite | 2026-12-20, 20261220-rename-label |
| Rewriting `Code.Text` of a reference made bold with Track Changes on | The tracked bold over the field stays, but the document loses two of its five revisions (those over the code). After reject all the reference is still bold (`CHARFORMAT` takes the untracked bold of the new code) | A rename turns tracked formatting of a reference's code into untracked formatting | 2026-12-20, 20261220-rename-label |
| A reference whose code was set again with Track Changes on | `Code.Text` reads both codes joined (`" REF CEq_eq_ctarget \h \* CHARFORMAT  REF CEq_eq_ctarget \h \* CHARFORMAT "`), so the exact-code scan does not find it; after the rename it shows 「エラー! 参照元が見つかりません。」, also after accept or reject all | Such a field refers to the bookmark without the exact code: it has to be found by name | 2026-12-20, 20261220-rename-label |
| Renaming the label of an equation converted with Track Changes on (the reference has no revisions) | The new bookmark is in place and the reference shows `1`; accept all keeps both. Reject all removes the equation and the bookmark, restores `\begin{equation}x\label{eq:target}\end{equation}` with the old label, and the reference shows the error (as it would without the rename) | Renaming works on a tracked equation; rejecting it afterwards gives back the old name | 2026-12-20, 20261220-rename-label |
| Finding which of 1000 references overlap a revision, no revision in the document | `Revisions.Count` once per story: 88 ms (main) and 768 ms (spread). Once per reference over its extent (`Code.Start - 1` to `Result.End + 1`): 21 s and 43 s | Never ask each field's range for its revisions | 2026-12-20, 20261220-rename-label |
| The same with ten typed revisions in the main text, by comparing each story's revision positions with each reference's begin and end | 1.7 s (main) and 1.3 s (spread), the scan for the references included | Comparing positions costs about as much as the scan | 2026-12-20, 20261220-rename-label |

## Shapes and their anchors

Checked through the object model in a separate Word instance, with a text box (`wp:anchor` in `mc:AlternateContent`,
VML fallback) placed by Word and by `Shapes.AddTextbox`, and a picture added with `InlineShapes.AddPicture`.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Anchor of a floating shape (text box) | Takes one character position where its run is: at the start, in the middle of the text, between `$a+` and `b$`, or at the end of the paragraph. `Shape.Anchor` is that one-position range. Its `Range.Text` is null, and the text of any range containing it is one character shorter than `End - Start` (`$a$ and $b$` at positions 0–12 with the anchor at 0: 11 characters). The anchor is not visible to the user | Text positions cannot be computed from a range's text when the range holds an anchor. CorrectEqn's caret search found no equation in such a paragraph until 20261213-caret-shape-anchor | 2026-12-13, 20261213-caret-shape-anchor |
| `Paragraph.Range.ShapeRange` | Lists the floating shapes anchored in the paragraph, with their anchors, in the main text and in headers (positions in the header's story). Empty, without an error, for a paragraph inside a text box and in a footnote. `InlineShapes` does not count floating shapes | Use it to find anchors in a paragraph | 2026-12-13, 20261213-caret-shape-anchor |
| `Range.WordOpenXML` of a range holding an anchor | Contains the shape (`w:drawing`, `w:pict`, `mc:AlternateContent`) only when the range includes the paragraph mark: for `$$x$$` with the anchor at 0, range 0–6 (all the text) has none of them, range 0–7 has all; `Range.ShapeRange.Count` is 1 for 0–2, 0–6 and 0–7 and 0 for 1–6 | Detect anchors in a range with `ShapeRange`, not by looking for drawings in its `WordOpenXML`. Until 20261213-caret-shape-anchor a selection of the whole text of such a paragraph passed the plain-text check, and converting it as display math deleted the text box | 2026-12-13, 20261213-caret-shape-anchor |
| Display equation in a paragraph holding an anchor | Word's own display equation (`OMaths.Add` + `BuildUp` on the whole paragraph, `Type` 0) becomes inline (`Type` 1) when a text box is anchored in its paragraph; setting `Type` to display then fails ("コマンドは正常終了できませんでした"); deleting the shape makes it display again. A display equation converted by CorrectEqn in such a paragraph is also inline | Display math cannot share a paragraph with an anchor: CorrectEqn refuses display conversion there (20261213-caret-shape-anchor) | 2026-12-13, 20261213-caret-shape-anchor |
| `Range.Characters.Count` on a range with an anchor | Skips an anchor in the middle of the range but counts one at its end (11 for the 12-position example above; 8 for `$c$ end` + anchor at 8 positions) | Not a reliable width; compare `End - Start` with the anchors found by `ShapeRange` | 2026-12-13, 20261213-caret-shape-anchor |
| Inline picture (`InlineShapes`) | One character position whose text is `/` (U+002F); text length and width agree | Only floating shapes make the text shorter than the range | 2026-12-13, 20261213-caret-shape-anchor |
| `Shapes.AddTextbox(…, Anchor)` with a collapsed range | The anchor is placed exactly at that position, also inside a word or between `$` signs (the text around it is unchanged) | Tests can put an anchor anywhere in a paragraph | 2026-12-13, 20261213-caret-shape-anchor |
| `Shapes.AddTextbox` anchored in the paragraph of a converted numbered equation (`\begin{equation}x\label{eq:a}\end{equation}`, `\[ x \tag{A} \]`, a two-row `align`): anchor range the whole paragraph, the equation's start, or its end | The anchor goes into the math zone: `OMath.Range` grows by one position, and `OMath.Functions` gains a text function (`wdOMathFunctionText`, 20) of one position at the anchor, before or after the equation array (6), whose `Range.Text` is null and `Range.ShapeRange.Count` is 1. Two anchors at the start make one text function of two positions (`ShapeRange.Count` 2); one at the start and one at the end make two such functions (1 each). The same in the primary header (`\[ x \tag{H} \]`, the shape added to the header's `Shapes`). Not known whether a null-text function can come from anything else. The equation array, its rows and their functions are unchanged; the anchor is not in the `m:oMath` element of `OMath.Range.WordOpenXML`. The equation becomes inline (`Type` 1, as in the row above) | `EquationLabelView.ReadRows`, which took only an equation whose single function is an equation array, listed none of its rows (issue #6). The editor refuses the now-inline equation ("cannot be written as LaTeX (w:bookmarkStart)", or `(m:eqArr)` for `\tag`) | 2026-12-20, 20261220-anchor-label-rows |
| The same, anchored inside the row (`x+y`, two positions into the equation) | `OMath.Functions` keeps one function (the equation array) and the row's functions are unchanged; the shape is inside `m:oMath` in the equation's `WordOpenXML`. `OMath.Range.Delete()` deletes the text box with the equation; with the other anchors it leaves the shape | `ReadRows` lists the row. The editor refuses the equation (`mc:AlternateContent`), so a replace cannot delete the text box | 2026-12-20, 20261220-anchor-label-rows |
| A document with the anchor at the equation's start, saved as .docx and reopened | The anchor is outside the math zone again: `OMath.Functions` is the equation array alone, the shape is kept | The rows are listed again after a reopen; the anchor's text function exists only in the session that added the shape | 2026-12-20, 20261220-anchor-label-rows |
| Text boxes placed from Word's UI next to a converted display `\begin{equation}a=b\label{eq:a}\end{equation}` (visible Word started by a script, the user acting in the UI; the script read the state without saving; Release build of 2060a44) | **Insert → Text Box → a gallery text box** with the caret at the end of the equation's paragraph (after the equation): the anchor goes into the math zone, as with `AddTextbox` above (text function 20 at 6–7, null text, `ShapeRange.Count` 1, then the equation array), and the Labels window reports no numbered equation. With the caret inside the equation the Text Box button is disabled. **Draw Text Box**: the anchor lands on the paragraph before (`intro`) wherever the box is drawn; dragging the anchor to the equation's line puts it just before the math zone (anchor 6–7, `OMath` 7–45, the equation array alone), and the rows are listed. `AddTextbox` on the paragraph after the equation became inline (another anchor already there) also stays outside the math zone; on the display equation's paragraph it goes inside | Issue #6 is reachable from the UI through the gallery. When the anchor is inside the math zone, clicking the equation draws the math zone's frame around the text box too; a box anchored outside is not framed | 2026-12-20, 20261220-anchor-label-rows |
| `EquationLabelView.AddLabel` and `RenameLabel` on the row of an equation with the anchor at its start (the row built by hand, since `ReadRows` did not list it) | Both return null; the bookmark `CEq_eq_cnew` covers the number's field; `\eqref{eq:new}` converted in the next paragraph shows `(1)`; the text box and the anchor's text function stay | Labels can be added and renamed once `ReadRows` lists such a row | 2026-12-20, 20261220-anchor-label-rows |
| `Range.ShapeRange.Count` on a range with no shape: the equation-array function of a converted `\[ x \tag{A} \]` in the main text, a footnote, an endnote, a text box and the primary header, of Word-built `x#1` in a comment, and a collapsed range at each function's start and at each equation's end | 0 everywhere, without an error | A shapeless or empty range can be asked for its shapes; whether every other range can is not known | 2026-12-20, 20261220-anchor-label-rows |
| A letter typed into the math zone before a converted equation array (`InsertBefore("q")` at the equation's start, no shape) | A text function of one position whose `Range.Text` is the letter, before the equation array; `ShapeRange.Count` 0 | A text function with text is part of the equation, not an anchor | 2026-12-20, 20261220-anchor-label-rows |
| `Shapes.AddTextbox` anchored to a range in a footnote | The hidden Word instance crashed (RPC server unavailable) | Do not try it in probes; floating shapes are not anchored in notes | 2026-12-13, 20261213-caret-shape-anchor |

## Stories other than the main text

Checked through the object model with `tools/word-checks/Test-StoryConversions.ps1` and one-off probes in a separate Word instance.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| `Document.Range(start, end)`, `Document.Paragraphs`, `Document.Fields` | Always the main text, whatever story the selection is in | A position from a footnote, header etc. used there addresses the main text: build ranges from the converted range (`Duplicate` + `SetRange`) | 2026-12-12, 20261212-story-support |
| `Document.StoryRanges[type]` | The first story of that type only; the second text box, a later section's header/footer or the first-page header are reached through `NextStoryRange` | Measure the converted range's own story with `Expand(wdStory)`; to visit every story, follow each `NextStoryRange` chain | 2026-12-12, 20261212-story-support |
| All footnotes (endnotes, comments) of a document | One story; `Paragraph.Next()` at the end of one note returns the first paragraph of the next | "The next paragraph" must be limited to the same note or comment | 2026-12-12, 20261212-story-support |
| `Range.InsertXML` on a range that reaches the end of the last paragraph of a footnote or endnote (inline at the end, or the whole last paragraph) | The inserted content ends up outside the note: right after it `Footnotes(1).Range` no longer contains it (with two notes, footnote 2's range includes it). Saved and reopened, it is lost (one note) or moved into the next note (two notes); in the interactive Word it vanished and could not be undone. In the middle of a note, in text boxes, headers, comments and the main text the content stays | Before `InsertXML`, add an empty paragraph after the note's last paragraph so the range no longer reaches the note's end, by `InsertBefore("\r")` right before that paragraph's mark (`InsertParagraphAfter` there puts the paragraph at the start of the next note when one follows); for an inline result delete the converted paragraph's mark afterwards (kept after saving). Word's own `OMaths.Add` + `InsertParagraphAfter` there are not affected, nor is a REF field added at a note's end | 2026-12-12, 20261212-story-support |
| Equation in a comment of Word's current ("modern") comments | The comment card shows "content not supported yet"; the equation is only visible in the Revisions pane. While a comment is being edited, the add-in's selection is in the main text | CorrectEqn refuses conversion in comments | 2026-12-12, 20261212-story-support |
| What the add-in sees while a modern comment card has the keyboard (the human's Word, 2026-12-18; a read-only probe sampling `Selection` and `GetGUIThreadInfo` of Word's UI thread) | Editing a posted comment (its pen button) and writing a reply: `Selection.StoryType` is `wdCommentsStory`. Writing a new comment before posting it: `Selection` is a collapsed range in the main text. In all of these and with the caret in the document, the focus and caret windows are the document pane (`_WwG < _WwB < _WwF < OpusApp`) and the foreground window is Word's (`OpusApp`) | The comment-story check refuses edits and replies; a new, unposted comment is not seen by it, and the focused window does not tell it apart. This supersedes the 2026-12-12 observation above for edits | 2026-12-18, 20261218-paste-latex |
| A new modern comment being written, not yet posted, on a selected word, with a posted comment elsewhere (the human's Word, 2026-12-18; the same probe, also logging `Document.Comments` and the main text around the caret), its input empty and with `abc` typed | `Document.Comments.Count` stays 1 and lists only the posted comment; the main text's length is unchanged. `Selection` is a collapsed range in the main text right after the selected word, the same as a caret placed there in the document | Neither the selection, the comment list nor the focused window tells an unposted comment apart from a caret in the main text, so an insertion at the selection then lands in the main text; but reading `Document.TrackRevisions` does (next rows). The paste feature of 20261218-paste-latex was put on hold for this reason | 2026-12-18, 20261218-paste-latex |
| Reading `Document.TrackRevisions` while a modern comment card is selected (the human's Word, 2026-12-18; `Type.InvokeMember` from PowerShell, and the add-in's own conversion) | A new comment being written, input empty or with text typed, also after a click on the ribbon (the add-in's conversion): `COMException` 0x800A11FD (Word error 4605), "ウィンドウでコメント カードが選択されています、TrackRevisions メソッドまたはプロパティは使用できません。" ("the TrackRevisions method or property is not available because a comment card is selected in the window"). With the caret in the main text, and after the new comment was cancelled and the main text clicked: `False`, no error. The read leaves the card open | A collapsed main-text selection with this error is a comment card, not the main text. Error 4605 is Word's generic "method or property is not available" number, also used for other causes, so the number alone does not name the comment card. The add-in's conversion reads it before any other check that could tell, so it showed "An unexpected error occurred" with Word's message instead of refusing the comment | 2026-12-18, 20261218-paste-latex |
| `Document.TrackRevisions` and `Document.ShowRevisions` read with PowerShell's property syntax while a posted comment's card is clicked, edited (pen button) or replied to (selection in `wdCommentsStory`), and while a new comment is being written | Both return `$null` (PowerShell hides an error from a property get); the same reads give `False` and `True` with the caret in the main text or a main-text selection. `Revisions.Count`, `Comments.Count`, `Bookmarks.Count`, `View.RevisionsFilter`, `View.Type` and the selection range's `Text`, `Revisions`, `OMaths`, `Fields`, `Paragraphs(1)`, `Information(wdWithInTable)` and `WordOpenXML` are read without error in all of these | Probably the same error as in the previous row for posted comments too (not checked by number); those cases are refused earlier by the comment-story check | 2026-12-18, 20261218-paste-latex |
| The reads of the previous row, once a second, while a new comment is being written (empty) | The new comment's card disappeared from the screen during the samples; Word still held the unposted comment (closing Word asked about a comment not yet posted). Reading only `Selection` (story, start, end, text), `Document.Comments` and the main text around the caret did not close it, nor did `TrackRevisions` alone | One of the other reads closes an unposted comment's card, which one was not narrowed down: check that the comment-card case is decided before any of them | 2026-12-18, 20261218-paste-latex |
| `Document.TrackRevisions` read in other states (separate hidden Word, `Type.InvokeMember`; then the add-in's conversion of a selected `$x$` through `tools/harness/ConversionHarness.ps1`, build of e8ce5a6) | `COMException` 0x800A11FD (Word error 4605) also with restricted editing set to filling in forms (`Protect(wdAllowOnlyFormFields)`: "文書が保護されているため、…"), in Read Mode (`View.ReadingLayout`: "閲覧ではこのコマンドを使用できないため、…") and for a document opened read-only (it opens in Read Mode). No error with restricted editing set to tracked changes, comments or no changes (read only), in the Original view, or with Track Changes on. The add-in's conversion in the forms and Read Mode documents shows "An unexpected error occurred during conversion." with Word's message and changes nothing. With restricted editing set to comments it shows the same error with "この選択範囲は保護されているため、編集できません。" ("this selection is protected"), raised later than this read. Mark as Final was not checked (it showed a dialog that hidden Word could not answer) | Error 4605 at this read means a comment card, a forms-protected document or Read Mode, so a refusal on it must not name only comments | 2026-12-18, 20261218-comment-card-refusal |
| `InsertParagraphAfter` on the last paragraph of a comment followed by another comment (also on a range of just its paragraph mark) | Nothing is added, no error | `InsertBefore("\r")` at the paragraph's `End - 1` (or `Selection.TypeParagraph`) adds the paragraph; the display equation stays display | 2026-12-12, 20261212-story-support |
| `SEQ` fields in footnotes, endnotes, comments, text boxes | Counted per story, independently of the main text (`(1)` again) | Automatic numbers are refused outside the main text | 2026-12-12, 20261212-story-support |
| `SEQ` fields in headers and footers | Result "エラー! メイン文書しかありません。" (main document only) | Same | 2026-12-12, 20261212-story-support |
| Bookmarks in footnotes, text boxes, headers, comments | Listed by `Document.Bookmarks` (`Exists`); `REF` in the main text shows them | `\tag{…}\label{…}` works in every story, and duplicate labels are found across stories | 2026-12-12, 20261212-story-support |

## Tracked revisions

Checked through the object model with `tools/word-checks/Test-TrackedRevisions.ps1` in a separate Word instance (GitHub issue #1),
in All Markup, Simple Markup, No Markup and Original. "Before" is the add-in at 3253cdd.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Tracked deletion or insertion, `Range.Start` / `End` | Both are counted in every view | Positions do not depend on the view | 2026-12-16, issue #1 |
| Tracked deletion, `Range.Text` and `Characters.Count` | Deleted text is included in All Markup and left out in Simple Markup and No Markup (`$a$+b$` with the middle `$` deleted: `Text` is `$a$+b$` or `$a+b$`, `Characters.Count` 7 or 6, range 0–7 in both) | Text offsets map to positions one to one only in All Markup; in the other views `Text.Length` is shorter than `End - Start`. Text read in All Markup contains deleted characters | 2026-12-16, issue #1 |
| Tracked insertion, `Range.Text` | Included in All Markup, Simple Markup and No Markup. In Original, on a reopened document, inserted text is left out and deleted text included (`Text` is the original version) | Text read in Original is the text before the revisions | 2026-12-16, issue #1 |
| `RevisionsFilter.View = wdRevisionsViewOriginal` set on a new document before its revisions were made | `Range.Text` behaved as in No Markup; set on a document opened with revisions, it took effect | Do not rely on the view a hidden probe sets on a new document | 2026-12-16, issue #1 |
| A replacement (`+` typed over with `-`) | A deletion and an insertion; All Markup `Text` is `$a-+b$`, the other views `$a-b$` | Read in All Markup, both versions together can be valid LaTeX: before, the add-in converted `$a-+b$` to `a−+b` without an error. A deletion inside display math (`$$a+c+b$$` with `+c` deleted) was converted to `a+c+b` the same way | 2026-12-16, issue #1 |
| Formatting revision (`a` made bold) | Type 3 (property); `Range.Text` unchanged | Does not change what the add-in reads | 2026-12-16, issue #1 |
| `Range.Revisions.Count` of the target | Counts only revisions overlapping the target (0 when the only revision is elsewhere in the document) | Tells "revisions in the target" from "revisions elsewhere" | 2026-12-16, issue #1 |
| Converting while Track Changes is on | The equation (with its fields) is one insertion and the LaTeX one deletion. Earlier deletions inside the target merge into the new deletion; earlier insertions inside it are removed without a deletion mark. In All Markup the deleted LaTeX stays visible right after the equation, and the caret is placed between them. One undo per conversion restores the document, revisions included; save and reopen keep everything; Reject All gives the text before the earlier revisions too (`$a$+b$`), Accept All gives the equation; revisions elsewhere are untouched | Converting with Track Changes on keeps the history: nothing is accepted or discarded | 2026-12-16, issue #1 |
| Converting a numbered display equation followed by a paragraph while Track Changes is on, in All Markup | Accept All gives one paragraph `¶a+b#(1)¶see 1.¶`: the following paragraph is merged into the equation's. In Simple Markup, No Markup, or without Track Changes the result is two paragraphs, `¶a+b#(1)¶¶` and `see 1.¶` | The add-in's paragraph handling after a display equation is wrong in All Markup with Track Changes on: the inserted content has one paragraph mark too few | 2026-12-16, issue #1 |
| Converting while Track Changes is on, with another author's revisions in the target (author set in the inserted XML, `+` replaced by `-` in `$a+b$`, or `$` deleted from `$a$+b$`), then rejecting only the converter's own revisions | The other author's deletions are merged into the converter's deletion and no longer listed under that author; the other author's insertions stay listed as theirs (inserted by them, deleted by the converter). Rejecting the converter's revisions gives `$a+-b$` with only the insertion `-` left, or `$a$+b$` with no revision: the other author's deletions are lost | Deleting the whole target loses earlier deletions in it; deleting only the text that is not already deleted keeps them (next row) | 2026-12-16, issue #1 |
| Replacing piece by piece with Track Changes on (probe `-Replace Pieces`): delete each part of the target outside earlier deletions and moved-from text, last first, then `InsertXML` over the first part, in one custom undo record | Earlier deletions and moves by another author stay theirs, as separate revisions between the converter's; earlier insertions stay listed as theirs. Rejecting only the converter's revisions gives the document from before the conversion with all of the other author's revisions; Accept All gives the equation of the visible text; one undo restores; save and reopen keep it. Inline, display (`$$a+c+b$$` with `+c` deleted), replacement and moves checked in All Markup and Simple Markup | A way to convert without losing earlier revisions | 2026-12-16, issue #1 |
| Moves by another author (`w:moveFrom` / `w:moveTo` inserted as XML) | Types 14 (moved from) and 15 (moved to). In `Range.Text` moved-from text behaves like a deletion (included only in All Markup) and moved-to text like an insertion. Converting with the add-in leaves the move revisions as they are (not merged into the conversion's deletion): rejecting only the converter's revisions restores the moves | Treat moved-from as deleted and moved-to as inserted text. Before, a target the text was moved out of (`$a$` shown, `+b` moved away) was converted as `a+b` in All Markup | 2026-12-16, issue #1 |
| Typing after an inline equation converted with Track Changes on (caret placed by the add-in, or as it does after the piece-by-piece replacement; probe `-Edit`), All Markup and Simple Markup | `Z` is inserted right after the equation, before the deleted LaTeX, and joins the conversion's insertion; Backspace removes it, a second Backspace deletes the equation's last character, the same as without Track Changes | Editing after a tracked conversion behaves as after an untracked one | 2026-12-16, issue #1 |
| Paragraph mark that is a tracked deletion (`w:pPr/w:rPr/w:del`), `Document.Paragraphs` / `Range.Paragraphs` | In All Markup the two paragraphs are separate (`Paragraphs.Count` 2 for `$a+` / `b$ end`); in Simple Markup and No Markup they are one paragraph (`Count` 1, `Text` `$a+b$ end`) | `Paragraphs`, their ranges and counts depend on the view when a paragraph mark is deleted; code that counts or walks paragraphs gives different results by view | 2026-12-16, issue #1 |
| Tracked paragraph marks and the add-in before the fix | A deleted mark inside inline LaTeX: from the caret nothing is found in any view; a selection converts (in All Markup the mark is read as whitespace). A deleted mark between `\[` / `a+b` / `\]` or after `$$a+b$$`: in All Markup Accept All merges the equation with the next paragraph (`a+b next`). An inserted mark inside inline LaTeX (`$a+` / `b$ end`, selected): All Markup gives one paragraph after Accept All, Simple Markup two; converting the same text as two plain paragraphs without Track Changes gives two (`a+b` / ` end`) | Results depend on the view; Accept All differs from accepting first | 2026-12-16, issue #1 |
| The user's own earlier revisions in the target (author = `Application.UserName`) | Written as XML with a date from 2026-01-01 up to the same minute as the conversion: with the piece-by-piece replacement they stay separate revisions, and rejecting the conversion's revisions gives the document from before with them. A deletion made with the object model in the same Word session right before converting is joined with the conversion's deletion into one revision (rejecting it rejects both). With the add-in before the fix, earlier own deletions are merged as another author's are | Word may join the user's own deletion made just before with the conversion's | 2026-12-16, issue #1 |
| `View.RevisionsFilter.Markup` | A user's change in their Word (to Simple Markup) was the starting value of the next hidden Word | The markup view is kept across Word starts: probes must set it back (the script does) | 2026-12-16, issue #1 |
| `\label` or `\eqref` name with another author's tracked replacement (`eq:old` → `eq:new`), the add-in before the fix | In All Markup the name read is `eq:oldnew`: the label's bookmark is made for `eq:oldnew` (no error), and a reference renamed the same way fails with "Label not found: eq:oldnew". In Simple Markup the names are `eq:new`, and `\eqref{eq:new}` gives `(1)` | Label and reference names must come from the final text | 2026-12-16, issue #1 |
| Bookmark of a label made by a conversion with Track Changes on | Bookmark creation is not a revision. Rejecting the conversion's revisions (or Reject All) removes the bookmark with the equation, and the REF fields of references converted after it with their insertions; converting the same equation again then makes the bookmark again without a "label already used" error. One undo removes it; Accept All and save and reopen keep it | No bookmark is left behind by a rejected conversion. Not checked: a reference accepted on its own while its equation's conversion is rejected | 2026-12-16, issue #1 |
| Converting while Track Changes is off, with revisions in the target | The revisions in the target disappear without a trace (Reject All no longer gives the earlier text); revisions elsewhere are untouched | Converting there accepts the target's revisions silently | 2026-12-16, issue #1 |
| `Range.Delete` of `+c` in `$$a+c+b$$` with Track Changes on | Word's smart cut and paste also inserts a space (tracked) | Probe setups get extra revisions; check the "before" text | 2026-12-16, issue #1 |
| Display equation converted with tracking on, piece by piece (first commit of the fix), when another author's deletion stays inside the LaTeX (`$$a+c+b$$`, `+c` deleted) | The equation is inserted without a paragraph mark, so it shares its paragraph with the deleted LaTeX: `OMath.Type` is 1 (inline) in every markup view until Accept All, then 0. Without earlier revisions the conversion inserts the equation with its own mark and deletes the whole old paragraph, mark included, and `OMath.Type` is 0 at once | To stay a display equation before acceptance, the equation needs its own paragraph mark, and the old paragraph's mark must be deleted with its visible pieces | 2026-12-16, issue #1 |
| `InsertXML` of a `w:p` with `w:del` / `w:ins` over the last character of a footnote's range (setup of `Test-TrackedRevisions.ps1`) | The footnote is left with only `intro`: the inserted content and the replaced `X` are gone, and the target computed from the footnote's range lies outside the note (7-8, the note's end mark) | Probe setups in notes cannot use `InsertXML` this way; check the setup's text before converting | 2026-12-16, issue #1 |
| `RevisionsFilter.View = 1` (Original) on a reopened document with no revisions and Track Changes off, then `TrackRevisions = $true` | The view reads back as 0 (Final): setting it did not take. Set after `TrackRevisions = $true` it reads back as 1 | A probe in the Original view must read the view back after setting it; a clean document with tracking turned on later needs the view set after that | 2026-12-17, issue #1 |
| Converting a clean `$$a+b$$` paragraph followed by `next`, Track Changes on, Original view (build of run 3) | Selected up to the closing `$$`, or from the caret: the equation's paragraph mark is removed, `OMath.Type` 1, and after Accept All the text is `a+bnext` plus an empty paragraph. Whole paragraph selected: display, but an inserted empty paragraph is added at the end of the document (the caret step finds no next paragraph). All Markup, Simple and No Markup are correct for all three | Found by the user after M5; the script had no clean display case in the Original view | 2026-12-17, issue #1 |
| Reading revisions of a story with N tracked deletions (one per paragraph), PowerShell over COM, hidden Word | `foreach` over the whole story's `Range.Revisions` with `Type` and `Range.Text`: 0.87 s at N = 100, 2.7 s at 300, 9.0 s at 1000. `Revisions.Item(i)` in a loop: 150 s at 300 (quadratic). `Revisions.Count`, `Paragraphs.Count` and `WordOpenXML` of the whole story: at most 0.16 s at 1000. A 60-character range at the start or end of the story: `Revisions` enumerated, `Paragraphs.Count` and `WordOpenXML` each 0.01–0.10 s, independent of N | Walking every revision of a story makes each conversion slower in proportion to the deletions anywhere in it (inline 13 s, display 26 s at 300 with the add-in at bc07209); reading revisions of a small range does not | 2026-12-17, 20261217-paragraph-count-cost |

## Inserting at a caret

Checked on 2026-12-18 for task `20261218-paste-latex`, in a separate hidden Word with the add-in at c6f901e: the
add-in's own `InsertionState` (`Insert`, `UpdateEquationNumbers`, `PlaceCaretAfterEquation`, `InsertReference`) was
called through reflection with a collapsed range, and the result compared with converting the same LaTeX typed at
that place and selected. "Same as conversion" means the same story text, `OMath` types and ranges, paragraph count
and caret, and the same text after typing `Z` and pressing Backspace three times. Every case was also undone once,
redone, saved as .docx and reopened. The task is on hold (see "Stories other than the main text"); the findings
hold for any insertion at a caret.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| `InsertXML` of an inline equation at a collapsed range: middle, start and end of a paragraph, in a table cell, a header, the end of a footnote's text | Same as conversion. One undo restores the text; the equation survives save and reopen. At a note's end the existing temporary-paragraph step keeps it in the note | Inserting at a caret needs no new insertion code | 2026-12-18, 20261218-paste-latex |
| `InsertXML` of a display equation at a collapsed range in an empty paragraph: between paragraphs, the document's last paragraph, the only paragraph, an empty table cell, a footnote's empty second paragraph (last or followed by another) | Same as conversion, including the empty paragraph added for the caret when none follows (in the cell: inside the same cell). Numbered `equation` gets `(1)` | Same | 2026-12-18, 20261218-paste-latex |
| The same in a paragraph holding only two spaces, the range left collapsed between them | The equation is inserted between the spaces, which stay in its paragraph, and `OMath.Type` is 1 (inline) | Widen the range to the paragraph's content first; then it is the same as conversion | 2026-12-18, 20261218-paste-latex |
| A note's first paragraph | `ConversionTarget.CoversWholeParagraphs` is false at a caret there (the note's reference mark precedes it), so display math is refused, as for a selection | — | 2026-12-18, 20261218-paste-latex |
| `InsertXML` with Track Changes on, at a collapsed range | Inline: one insertion. Display into an empty paragraph: insertion of the equation and its mark plus a tracked deletion of the empty paragraph's mark (with only spaces: of the spaces and the mark), so All Markup shows an extra deleted paragraph mark; at the document's last paragraph a formatting revision on the mark instead. Converting `$$a$$` records the insertion plus the deleted LaTeX and its mark in the same way | The paste leaves the same kind of revisions as conversion | 2026-12-18, 20261218-paste-latex |
| `InsertXML` of an inline equation at a collapsed range at the start or end of an existing inline equation (also where the caret is left after converting it) | The new math joins the existing equation: one `OMath` with both contents. Converting `$y$` typed right after or before an equation joins them in the same way | A caret touching an equation must be decided on: `Range.OMaths.Count` of a collapsed range is 1 at the equation's start, inside it and at its end (also at the caret left after a conversion, although typing there goes outside) | 2026-12-18, 20261218-paste-latex |
| Deleting the text between two inline equations (Word's interactive editing) | The two equations join into one; with any character between them they stay apart | Observed by the human; an insertion next to an equation joins it however it is made | 2026-12-18, 20261218-paste-latex |
| `Range.Fields` of a collapsed range inside a field's result | 0 | Find a field around a caret from the paragraph's fields by position, as `ConversionTarget.IsPlainText` does | 2026-12-18, 20261218-paste-latex |
| `InsertReference` (`\eqref`, `\ref`) at a collapsed range, main text (Track Changes off and on) and the end of a footnote | `see (1) here` / `see 1 here`; typing goes after the field; one undo removes it; kept after save and reopen. With tracking: insertion of `(1)` and a formatting revision on the result | Same | 2026-12-18, 20261218-paste-latex |

## Focus after a modal window

Checked on 2026-12-19 for task `20261219-window-focus` (issue #4), in the human's visible Word with the add-in built
from main at 904154a, Microsoft IME and ATOK. `tools/probes/Watch-WordFocus.ps1` logged the focus of Word's UI thread
(`GetGUIThreadInfo`) while the human opened the LaTeX Editor and closed it, and applied one object-model call from
outside the process right after the editor closed (10–40 ms later). The Labels window opens the same way and showed
the same symptom (keys typed after Esc reach nothing); it was not logged.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| A WinForms form shown with `ShowDialog(owner)`, the owner wrapping `Application.ActiveWindow.Hwnd` (class `OpusApp`), closed by Esc, the Close button or after an insertion | Before opening, the focus is on the document pane `_WwG` (`_WwG < _WwB < _WwF < OpusApp`). After closing, `OpusApp` is in the foreground but the focus stays on `OpusApp` itself; Word does not move it back to `_WwG`. Keys typed next reach nothing; with the IME on, the composition text shows at the screen's top-left corner | The add-in has to return the focus to the document after its windows close | 2026-12-19, 20261219-window-focus |
| `Application.ActiveWindow.Activate()` right after closing | No change: the focus stays on `OpusApp` | Not a fix | 2026-12-19, 20261219-window-focus |
| `Application.ActiveWindow.SetFocus()` right after closing, caret in the main text, a header, a footnote and a text box (closed by Esc); and in a text box after Ctrl+Enter inserted `$y$` | The focus returns to `_WwG` within about 100 ms; the next key goes to where the caret was: the main text, the header, the footnote, the text box, or right after the inserted equation. A second text box in the same document did not confuse it | Calling it after the window closes fixes the focus without Win32 calls (the call from inside the add-in is checked by the task's acceptance criteria) | 2026-12-19, 20261219-window-focus |
| A message box (`MessageBox.Show`, class `#32770`) shown directly over Word and closed with OK: the conversion error for a selected `$\foo$`, and 「コメント内では変換できません。」 from the LaTeX Editor button while a posted comment is being edited (logged without any call) | The focus is on the box's button while it is open and back on `_WwG` after it closes. After the error the next key replaces the selection, as usual. After the comment refusal the key reaches nothing although the focus is on `_WwG`: the comment card is not a separate window (the focus stayed on `_WwG` while the comment was being edited) and leaves editing when the box closes | Message boxes need no focus fix. The comment card leaving editing is a separate matter that a window-focus call does not address | 2026-12-19, 20261219-window-focus |
| The LaTeX Editor's text box with `ImeMode.Off` (task `20261219-editor-ime-off`), opened and closed while Word's input mode is 「あ」, and while it is 「A」 after the user switched the IME on in the editor | Word's input mode 「あ」: the editor starts in 「A」, and after Esc Word shows 「あ」 again; `a`, Enter types 「あ」. Word's input mode 「A」, IME switched on in the editor: after closing Word shows 「あ」 | The text box's `ImeMode.Off` does not leak to Word; a switch the user makes in the editor does. The add-in leaves it as is (no IMM calls). Checked after the focus fix | 2026-12-19, 20261219-editor-ime-off |

## Reading and replacing an existing equation

Checked on 2026-12-20 for task `20261220-edit-equation`, in a separate hidden Word: equations made by the add-in's
conversion (harness, add-in at 62cfe2a with test automation) or inserted with `InsertXML` of the converter's package;
read through `OMath.Range.WordOpenXML`, compared with the converter's `m:oMath` (structure and text, run properties
and `xml:space` left aside); saved as .docx and reopened; edited by `Selection.TypeText`.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| `OMath.Range.WordOpenXML` of an inline equation (`OMath.Type` 1, text around it) | The body's paragraph holds `m:oMathPara` > `m:oMath`, although the paragraph itself stores a bare `m:oMath` (`Paragraphs(1).Range.WordOpenXML` has no `m:oMathPara`) | Take the equation from the first `m:oMath`; tell inline from display by `OMath.Type` or the paragraph's XML, not by the range's XML | 2026-12-20, 20261220-edit-equation |
| `$a+b$` converted as the only content of its paragraph | `OMath.Type` 0 (display), and the paragraph stores `m:oMathPara`: Word shows and stores a lone inline equation as display | Such an equation is a display equation for reading and replacing | 2026-12-20, 20261220-edit-equation |
| `OMath.Type` against `ConversionTarget.CoversWholeParagraphs` on the selected equation (`Range.Select` of the equation, then the selection's range), and replacing each equation with its own `ReadEquation` text through `InsertFromEditor` (hidden Word, add-in at f9f15bb with test automation; `a+b`) | Inline in text: 1, false. A display paragraph, `$a+b$` alone in its paragraph, and `$a+b$` alone in a table cell: 0, true. `$a+b$` between spaces (` $a+b$ `) or after a tab: 1, true; the replacement succeeds and the equation stays inline (1). A display equation whose paragraph holds a text box's anchor (`Shapes.AddTextbox` anchored to it): 1, true; the replacement is refused with the shape-anchor message | The equation's type and the selection's coverage, which decides the replacement's default mode, disagree for an inline equation that has only white space beside it in its paragraph and for a display equation made inline by an anchor. Text written for the equation's type is read as display there | 2026-12-22, 20261222-editor-session-conditions |
| Replacing ` $\lim_{n\to\infty}a_n$ ` (inline, between spaces) unedited through the editor's path (same build) | `ReadEquation` writes `\lim_{n\to\infty}a_{n}`; after the replacement the equation's `m:oMath` equals that of pasting `$$\lim_{n\to\infty}a_n$$` (limits below), not the original's. Pasting `\lim_{n\to\infty}a_n` into an empty paragraph gives the same `m:oMath` as `$$…$$`, `$…$` a different one | An unedited replacement can change such an equation. Written for display mode (the coverage), the same equation is `\lim\nolimits_{n\to\infty}a_{n}` (Core, `OmmlLatexWriter.Write(…, Display)`) | 2026-12-22, 20261222-editor-session-conditions |
| `Bookmarks.Add` on the `b` of a converted `\vec{a}+b` (inline, math 4–11, bookmark 9–11) | The bookmark is placed inside the math zone; `ReadEquation` refuses the equation: "This equation cannot be written as LaTeX (w:bookmarkStart)." | A bookmark makes an equation unwritable for a check | 2026-12-22, 20261222-editor-session-conditions |
| Run structure read back after insertion (`a+b`, `\alpha+\beta`, `\color{red}{x}+y`, `\int_0^1 f(x)\,dx`, `\overbrace{a+b}^{n}`, `\lim_{x\to 0} f`, `\sum_{i=1}^{n} i`) | Adjacent runs with the same properties are merged (`a`, `+`, `b` become one `m:t` `a+b`); every run gets `w:rPr` with `w:rFonts` Cambria Math | Read a run's text character by character; do not rely on one character per run | 2026-12-20, 20261220-edit-equation |
| Properties read back (`\frac`, `x_{i}^{2}`, `\sin x`, `\operatorname{tr} A`, `\lim`, `\overbrace`, `\sqrt[3]{x}`, `\sum`, `\int`, `\left(…\right)`, `pmatrix`, `\hat{x}`) | Empty `fPr`, `sSubSupPr`, `funcPr`, `limUppPr`, `sSubPr` holding only `m:ctrlPr` are added. Values equal to the OMML defaults are dropped: `degHide` 0, `subHide` / `supHide` 0, `begChr` `(` / `endChr` `)`, `nary` `chr` ∫, `acc` `chr` U+0302. `pmatrix` gains `mPr` > `mcs` > `mc` with `count` 2 and `mcJc` center. `m:sty` (`\mathbf` b, `\mathrm` p) is kept | Read every property with its OMML default when it is absent | 2026-12-20, 20261220-edit-equation |
| Saving as .docx and reopening the 18 samples of this probe | The read-back XML is unchanged | — | 2026-12-20, 20261220-edit-equation |
| Typing `z` with the caret just before the equation's end | The character joins the last run of the innermost argument there (`bz` in a denominator); inside `m:d` or `pmatrix` after the content, a new run; at the top level a run split (`a+`, `z`, and an empty `m:t`) | Empty runs occur in edited equations | 2026-12-20, 20261220-edit-equation |
| `Range.OMaths.Count` of a collapsed range at each position of `x ␣[a+b]␣ y` (math 2–7) | 1 at 2 through 7 (both ends included), 0 outside | — | 2026-12-20, 20261220-edit-equation |
| `Selection.MoveLeft` / `MoveRight` over the equation | Each end is visited twice at the same position: once outside and once inside the math zone. `Selection.Font.Name` tells them apart (the document font outside, Cambria Math inside); `Selection.Flags`, `Type` and `OMaths.Count` do not. After a conversion the caret is at the end, outside (document font), and typing goes outside | A position at an equation's end alone does not say on which side the caret is | 2026-12-20, 20261220-edit-equation |
| `Range.Delete` of an equation's range between spaces (`p ␣[a+b]␣ q`) | One of the spaces is deleted too (Word's smart spacing): `p q` | Replace the equation in place instead of deleting it first | 2026-12-20, 20261220-edit-equation |
| `InsertXML` directly over an inline equation's range | The paragraph is split after the new equation (an extra paragraph mark) | Use the add-in's insertion path (`InsertionState`), which removes the extra mark | 2026-12-20, 20261220-edit-equation |
| The add-in's paste path (`InsertionState.Insert`, `UpdateEquationNumbers`, `PlaceCaretAfterEquation`) with the range set to an equation's whole range (prototype: `CheckInsertionTarget` let such a selection through): inline in the middle, at the start and at the end of a paragraph, after a space next to another equation, with no spaces around (`p[a+b]q`); a lone inline (Type 0) replaced by inline and by display LaTeX; an unnumbered display; a display replaced by inline LaTeX; a numbered `equation` | The equation is replaced in place: spaces and neighbours are kept, the paragraph count is unchanged (display LaTeX over a lone equation adds the empty paragraph a display conversion adds), the caret is after the new equation and typing goes outside it, and one undo restores the old equation. The numbered one shows `(1)` again | Replacing an equation needs no new insertion code | 2026-12-20, 20261220-edit-equation |
| A comment posted on an equation, read and replaced with the editor's path (`LatexEditorCommand.ReadEquation`, then `LatexSelectionConverter.InsertFromEditor(…, "$a=bc$", true)` on the equation's range; `see $a=b$ here`, math 4–9; hidden Word, add-in at c066851 with test automation) | `ReadEquation` refuses a scope inside the equation (`w:commentRangeStart`) and a collapsed scope at its start (`w:commentReference`), but passes a scope equal to the equation (4–9), sharing one end with it (0–9, 4–14), or crossing one end (3–5, 8–10). Replacing: a scope equal to the equation, inside it, or collapsed in it is **deleted with the equation** (the comment disappears); a scope sharing or crossing one end shrinks to its part outside the equation (0–9 → 0–4, 4–14 → 11–16, 3–5 → 3–4, 8–10 → 11–12); a scope strictly enclosing the equation (0–14, or from the previous paragraph to the next) grows with it and keeps its text; a scope touching the equation from outside (3–4, 9–10) is kept | A comment whose scope starts or ends in the equation, or equals it, is lost or cut by a replacement; the editor must refuse those. A display equation's comment (the whole paragraph selected) gets the equation's range as its scope (6–11), so it is lost too | 2026-12-21, 20261221-editor-comments |
| `Range.Comments` of an equation's range | Lists the comments whose reference mark is in the range (both ends included), not those whose scope overlaps it: 1 for scopes 5–6, 4–9, 3–5, 4–4, 0–9; 0 for 8–10, 4–14 and 0–14 | Find the comments of an equation from `Document.Comments` and each `Scope`, not from `Range.Comments` | 2026-12-21, 20261221-editor-comments |
| `Comments.Add` on a range in a footnote, a text box or a header | Refused: 「コメント、脚注および文末脚注は、本文にのみ追加できます」 | Comment scopes are always in the main text; positions from another story must not be compared with them | 2026-12-21, 20261221-editor-comments |
| A comment written in Word's UI on part of an equation but not yet posted (visible Word, the state read by a script without saving) | `Document.Comments.Count` 0 and no comment marks in the equation's `WordOpenXML` while the draft is open, also after the editor replaced the equation; when the draft is posted afterwards, its scope is empty at the equation's start (6–6) with the reference mark in the math zone. Word's own equation editor keeps the scope, since it edits in place | The add-in cannot see a draft comment; the user guide gives the workaround (discard the draft, edit, comment again) | 2026-12-21, 20261221-editor-comments |

## Replacing a numbered or labelled equation

Checked on 2026-12-20 for task `20261220-edit-numbered`, in a separate hidden Word (harness, add-in at a76c41f with
test automation). Documents of display equations made by the add-in's conversion (`\begin{equation}a=b\label{eq:a}\end{equation}`,
`\begin{equation}c=d\label{eq:b}\end{equation}`, then `see \eqref{eq:a} and \ref{eq:b}.` converted). Replacement ran the
add-in's insertion path (`InsertionState.Insert`, `EquationFields.UpdateEquationNumbers`, `PlaceCaretAfterEquation`,
`EndRecord`) with the range set to the first equation's `OMath.Range`, without the add-in's label check. Read through
`OMath.Range.WordOpenXML`, `Document.Bookmarks` and `Document.Fields`.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| `OMath.Range.WordOpenXML` of `\begin{equation}a=b\label{eq:a}\end{equation}` | One `m:eqArr` row: a run `a=b#(` (the `#` and `(` merged into the content's run), `w:bookmarkStart` `CEq_eq_ca` directly in `m:e`, the field as five `m:r` (`w:fldChar` begin, the instruction ` SEQ Equation \* ARABIC ` as an `m:t`, not `w:instrText`, `w:fldChar` separate, the result `1` as an `m:t`, `w:fldChar` end), each with `m:rPr` > `m:sty` p, then `w:bookmarkEnd` and a run `)`. Bookmark ids are renumbered from 0. Unchanged after saving as .docx and reopening | Recognise the number by this shape, not by the converter's `w:instrText`; ignore the field result and the bookmark ids | 2026-12-20, 20261220-edit-numbered |
| `OMath.Range.WordOpenXML` of `\begin{equation}a\tag{A}\label{eq:t}\end{equation}` and of `x\tag*{B}` | `a#(`, bookmark `CEq_eq_ct` around a run `A`, `)`; `x#B` as one run | A `\tag` number is plain text after `#`, merged with the content | 2026-12-20, 20261220-edit-numbered |
| `Range.Fields.Count` / `Range.Bookmarks.Count` of the numbered equation's `OMath.Range` | 1 / 1 | — | 2026-12-20, 20261220-edit-numbered |
| `Range.OMaths.Count` of a collapsed range at each position of the numbered equation's paragraph (0–38, number included) | 1 everywhere, also inside the number | A caret in the number belongs to the equation | 2026-12-20, 20261220-edit-numbered |
| Replacing with the same label (`\begin{equation}x=y\label{eq:a}\end{equation}`), also after saving and reopening | The old bookmark and field go with the old equation; `CEq_eq_ca` is created again around the new number; the equations show `(1)`, `(2)` and the references `(1)`, `2`. One undo restores the old equation, its bookmark and its field | Keeping a label keeps its references | 2026-12-20, 20261220-edit-numbered |
| Replacing with two numbered rows, the label on the second (`\begin{gather}p\\q\label{eq:a}\end{gather}`) | Rows `(1)`, `(2)`, the next equation `(3)`; the references show `(2)` and `3` | `UpdateEquationNumbers` renumbers fields and references when the new equation has an automatic number | 2026-12-20, 20261220-edit-numbered |
| Replacing without the label (`\begin{equation}x\end{equation}`) or with another (`\label{eq:c}`) | `CEq_eq_ca` is gone (`CEq_eq_cc` is added); the reference to `eq:a` shows Word's error text (`エラー! 参照元が見つかりません。` in Japanese Word) | Removing a referenced label breaks its references | 2026-12-20, 20261220-edit-numbered |
| Replacing `\tag{A}\label{eq:t}` with `\tag{C}\label{eq:t}` | The bookmark now holds `C`, but the reference still shows `A` | `UpdateEquationNumbers` returns early when the new equation has no automatic number, so references are not updated | 2026-12-20, 20261220-edit-numbered |
| Replacing a numbered equation `(1)` by `\begin{equation*}x\end{equation*}` before another numbered one | The other one still shows `(2)` | Same early return: numbers are not updated when only the old equation had one | 2026-12-20, 20261220-edit-numbered |

## Array and matrix layout

Findings from the 2026-12-12 Word probe, recorded for task `20261212-array-environment`:

- `m:m` without `cGp` has a 1em column gap, matching LaTeX's two `\arraycolsep` spaces (10pt in a 10pt document).
- `mcs` / `mc` / `mcPr` with `count` and `mcJc` (`left`, `center`, `right`) aligns groups of columns. Uncovered columns are centered.
- `mPr baseJc=top` puts the first row on the surrounding baseline; `bottom` puts the last row there, in display and inline math. `bot` renders like `bottom` but is dropped on save; `center` is also dropped because it is the default.
- A row with fewer `m:e` elements is aligned to the last columns: Word supplies missing cells at the start. Explicit trailing empty cells preserve LaTeX column placement.
- U+2002 EN SPACE runs immediately before and after the matrix inside a delimiter supply LaTeX's outer array padding, including inside `\left( … \right)`.
- Measured `cGpRule` gaps: absent or `0`, 1em; `1`, 1.5em; `2`, 2em; `3`, absolute `cGp` in twips; `4`, `cGp` in units of 0.5em.
- Word inserts a 255-column matrix (`mcPr count=255`) but refuses a 256-column matrix.

## Nesting depth

Checked with `Range.InsertXML` in a separate Word instance, one display equation per try in an empty document (or in
the target named below). The package is CorrectEqn's Flat OPC package: `pkg:package` > `pkg:part` > `pkg:xmlData` >
`w:document` > `w:body` > `w:p`, so the paragraph is at element depth 6. "Paragraph depth" below counts `w:p` as 1.

| Construct or operation | What Word does | Consequence | Checked |
|---|---|---|---|
| Element nesting of the inserted package | Accepted up to paragraph depth 251 (256 elements deep from `pkg:package`). At paragraph depth 252 or more the call fails within 0.3 s with "XML マークアップは指定した場所に挿入できません。" (the XML markup cannot be inserted at the specified location) and nothing is inserted. Boundary checked with nested `\sum_{…}` (odd depths) and `\sin(…)` (even depths) at depths 250–253 | Deepest accepted nesting of one construct (display): `\sqrt{…}`, `\sum_{…}`, `x^{…}`, `\left( … \right)` 123 levels; `\frac{…}{…}`, `\sin(…)` 122; `matrix` 82 (2 to 3 paragraph-depth levels per nesting level). Braced groups add no OMML level. CorrectEqn rejects a deeper paragraph itself | 2026-12-15, 20261215-nesting-limit |
| The same equations inserted elsewhere | The same boundary (251 accepted, 252 refused) in the main text, a table cell, the innermost cell of tables nested 2, 5 and 20 deep, and a text box | Only the inserted package's own depth counts, not where it goes | 2026-12-15, 20261215-nesting-limit |
| Saving and reopening | A paragraph-depth-251 equation saved as .docx in the main text and in the innermost cell of tables nested 1, 5 and 20 deep (`word/document.xml` 254, 257, 269 and 314 elements deep) reopens in about 2 s with the equation (`OMaths.Count` = 1) | The limit is on `InsertXML`'s input, not on documents | 2026-12-15, 20261215-nesting-limit |
| Chains of structures whose base argument holds only another structure (a *step*: `m:rad`, `m:sSup`, `m:sSub`, `m:sSubSup`, `m:sPre`, `m:acc`, `m:bar`, `m:borderBox`, `m:limLow` or `m:limUpp` whose `m:e` has exactly one child element, itself one of these) | `InsertXML` takes 0.1 s at any depth; the cost is in layout (`Information`, `ComputeStatistics`) and rendering (`EnhMetaFileBits`), and doubles with each step on a path, also when the steps are not adjacent. Layout: `\sqrt{R}` 14 levels 0.7 s, 18 10.4 s; `\sqrt{R^2}` 8 levels 0.7 s, 12 166 s; `\hat{R}`, `\overline{R}`, `\boxed{R}`, `{R}_2`, `\underset{2}{R}` 22 levels 0.7 s. Font size and italic make no difference. In Word's own equation editor, typed `√(√(…))` lags from about 10 levels and is very slow at about 15, also on another PC with Word 365 without CorrectEqn | CorrectEqn inserts a breaker (next row) so that no path has more than 3 steps | 2026-12-15, 20261215-layout-chains |
| The same nestings when they are not steps | Within 0.2 s at 24 levels: text beside the inner structure (`1+\sqrt{2+\sqrt{…}}`, also made in Word's editor; `\sqrt{R+1}`), the inner structure inside `m:d`, `m:f`, `m:groupChr`, `m:box`, `m:phant`, `m:func` or `m:nary`, nesting in a superscript, a radical degree, a lower limit or a left subscript. Breaker-free `1+\sqrt{2+…}` with 122 radicals: layout 3.6 s | Not limited | 2026-12-15, 20261215-layout-chains |
| A hidden zero-size `m:phant` (`show` 0, `zeroWid`, `zeroAsc`, `zeroDesc` 1, empty `m:e`) as the first child of a step's `m:e` | Ends the step: every chain kind above within 0.2 s at 24 levels; rendering pixel-identical to the plain chain except for `m:acc` over a letter: each accent whose base holds the breaker moves left by about a sixth of its width, no longer following the letter's slant (`\hat{` ×6 `x` or `A`; not over a radical). The same shift with the breaker after the inner structure, a zero-width space before or after it, `m:box` or a shown `m:phant`; kept after a save and reopen. Breaking every 4th step only, or leaving the 8 outermost steps unbroken, stays slow; leaving the 3 innermost unbroken is as fast as breaking all (`\sqrt{R}` 100 levels 2.3 s vs 2.4 s). A zero-width space before the inner structure also works; an empty `m:r` does not | The breaker CorrectEqn inserts (the element `\sideset` already emits) | 2026-12-15, 20261215-layout-chains |
| Caret movement over a step's breaker | Leaving a level whose base starts with the hidden phantom takes three Left / Right presses instead of one (the human in Word, `\sqrt{` ×24 with 17 broken levels; a hidden-Word count of `Selection.MoveLeft` / `MoveRight` over `\sqrt{` ×8 with 4 broken levels: 25 positions instead of 17). Other breakers per broken level: a zero-width space before or after the inner structure one extra stop, `m:d` without delimiters two, `m:box` two. Backspace at a broken level has the same visible result as at an unbroken one | CorrectEqn keeps the phantom (it adds no character) and leaves the 6 innermost steps of each path unbroken, so only chains of 8 or more levels get extra stops | 2026-12-15, 20261215-layout-chains |

## The installation folder and VSTO's update check

Checked on the development PC (Word 64-bit, Microsoft 365) with three test versions 1.17.101–1.17.103 published with
`UpdateInterval=0`, which writes `<vstav3:update enabled="true" />` without an `expiration`, so that VSTO checks the
deployment manifest at every Word start. Releases are published with the default 7 days
(`<vstav3:expiration maximumAge="7" unit="days" />`). Scripts and the log are in
`.agents/tasks/20261221-update-recovery/probes/`.

| Operation or state | What happens | Consequence | Checked |
|---|---|---|---|
| First installation with `setup.exe` from `%LOCALAPPDATA%\CorrectEqn\app` | Windows Apps gets an entry under `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall`: `DisplayName` `CorrectEqn`, `DisplayVersion` `1.17.101.0`, `UninstallString` `…\VSTOInstaller.exe /Uninstall file:///…/CorrectEqn/app/CorrectEqn.vsto` (the path is not quoted). The Word add-in registration's `Manifest` is the same file URI | The installed version can be read from that entry | 2026-12-21, 20261221-update-recovery |
| `VSTOInstaller /Silent /Install` of a newer `app` (the add-in's update) | Exit code 0; the same entry's `DisplayVersion` changes to the new version | The entry follows updates | 2026-12-21, 20261221-update-recovery |
| Word start with no `app` folder | No dialog; the installed version loads; the entry is unchanged | Harmless for Word | 2026-12-21, 20261221-update-recovery |
| Word start with a complete older version in `app` (1.17.101 while 1.17.102 is installed) | No dialog; VSTO installs the older version and Word runs it; the entry reads 1.17.101 | A complete folder older than the installation downgrades the add-in silently at the next check | 2026-12-21, 20261221-update-recovery |
| Word start with a complete newer version in `app` that was not installed (1.17.103 while 1.17.102 is installed) | A progress window like the installer's appears and closes by itself; Word runs 1.17.103; the entry reads 1.17.103 | A complete newer folder is installed at the next check | 2026-12-21, 20261221-update-recovery |
| Word start with `app` holding `CorrectEqn.vsto` but no `Application Files`, of the installed version or of a newer one | No dialog; the installed version loads; the entry is unchanged | A broken folder is ignored | 2026-12-21, 20261221-update-recovery |
| `VSTOInstaller /Uninstall` of the entry's `UninstallString` (not silent) | Asks to confirm, then removes the entry and the Word registration; exit code 0 with the manifest present in `app` | Uninstalling needs the manifest of the installed version in place (not checked without it) | 2026-12-21, 20261221-update-recovery |

## Formatting characters in the editor's text box

Checked for bracket highlighting in the LaTeX Editor's text box (`LatexTextBox`, RichEdit 4.1): the mechanics in the
built text box outside Word (`.agents/tasks/20261221-bracket-highlight/probes/highlight-mechanics.ps1`, typing by
`WM_CHAR`, undo and redo by `EM_UNDO` / `EM_REDO`), and IME input inside Word with a prototype highlighter in a
window opened in Word's process through the test automation entry (`Show-HighlightProbe.ps1`, the human typing with
Microsoft IME; log `result-highlight-word.log`). "Suspended" means between TOM `ITextDocument.Undo(tomSuspend)` and
`Undo(tomResume)`; the highlight is TOM `ITextRange.Font.BackColor` on a range of the text (the selection is not moved).

| Operation or state | What happens | Consequence | Checked |
|---|---|---|---|
| Background colour set on a range, suspended, while a redo is pending | No undo step is added; `EM_CANREDO` stays true and the redo works. Not suspended: the redo is lost, and the next undo removes the colour instead of the text. Through `Select` + `SelectionBackColor` (suspended): `SelectionChanged` twice per change as well | Change formats only suspended, through TOM ranges | 2026-12-21, 20261221-bracket-highlight |
| Undo or redo of typed text whose characters were highlighted when the step was recorded | The characters come back with the background they had then | After every change, clear the colour of the whole text before applying the new one | 2026-12-21, 20261221-bracket-highlight |
| Background colour change through TOM | `TextChanged` once per change (`EN_CHANGE`), no `SelectionChanged`. With `ENM_CHANGE` removed by `EM_SETEVENTMASK` during the change: none; typing afterwards still raises it. Inside Word: 85 refreshes, none raised `TextChanged` | Mask `ENM_CHANGE` while formatting, or the error check and the highlighter run again | 2026-12-21, 20261221-bracket-highlight |
| Caret placed by a key (Left, Right, Home) or `Select(n, 0)` right after a highlighted character, then typing | The insertion format is that character's: the typed character is highlighted. Typing at the caret where the highlight was applied without a caret move does not inherit it | After highlighting, set the collapsed selection's `Font.BackColor` to `tomAutoColor` (suspended); then typed characters have no background | 2026-12-21, 20261221-bracket-highlight |
| A highlighted character selected and typed over | The new character keeps the highlight; with the highlight cleared before typing it does not | Highlight only with a collapsed selection | 2026-12-21, 20261221-bracket-highlight |
| `SelectedRtf` of a highlighted character | Contains `\highlight` | Copy and cut would put highlighted RTF on the clipboard | 2026-12-21, 20261221-bracket-highlight |
| Microsoft IME composition (`kanji`, Space, Enter) inside Word right after a highlighted `{` and right after a highlighted `}`, with the highlighter refreshing on `TextChanged` and `SelectionChanged` | The composition stays uncommitted with its underline and no background until Enter; the committed 「漢字」 and a later `x` have no background. No `TextChanged` or `SelectionChanged` arrived during the composition (the highlighter's skip while composing never ran); `TextChanged` came at the commit | Highlighting does not disturb a composition when it runs only on these events; the skip while composing stays (reads during a composition commit it, see `DEVELOPMENT.md`) | 2026-12-21, 20261221-bracket-highlight |
| Inside Word: Ctrl+Z, Ctrl+Y, Ctrl+Z, then caret moves (four refreshes), then Ctrl+Shift+Z | 「漢字」 removed, back, removed, back; `EM_CANREDO` true across the refreshes; the restored text has no highlight | Redo survives highlighting | 2026-12-21, 20261221-bracket-highlight |
| A caret move by key or `Select`, a selection of a highlighted character, or an undo and redo, then typing before a posted refresh has run | The typed character takes the highlight (`(y`, after undo and redo `v`). Clearing the applied ranges and resetting the insertion format synchronously in `SelectionChanged` (suspended, `ENM_CHANGE` masked) leaves every typed character without background (`probes/prototype-typing-cost.ps1`) | Do that step in `SelectionChanged` itself, not only in the posted refresh | 2026-12-21, 20261221-bracket-highlight |
| Ctrl+C, Ctrl+Insert, Ctrl+X, Shift+Delete during a Microsoft IME composition inside Word (`kanji` uncommitted, prototype text box logging its copy and cut handlers) | None of them reaches the text box's `ProcessCmdKey`; the composition stays uncommitted and the text unchanged; the next `TextChanged` came when Esc cancelled the composition (`result-copy-word.log`) | Inside Word copy and cut cannot run during a composition; the handlers still check `IsComposing` first, before reading anything | 2026-12-21, 20261221-bracket-highlight |

## Fonts and colours of the editor's text box

Checked for configurable fonts and colours of the LaTeX Editor's text box (`LatexTextBox`, RichEdit 4.1, 11 pt): in
the built text box outside Word (`.agents/tasks/20261222-editor-appearance/probes/`, typing by `WM_CHAR` with a
Unicode `SendMessage`, insertion by `SelectedText` as `PastePlain` does; fonts read per character with
`SelectionFont` or TOM `ITextFont.Name`), and inside Word in a window opened in Word's process through the test
automation entry (`Show-AppearanceProbe.ps1`, the human typing with Microsoft IME, logs `result-appearance-word.log`
and `result-appearance-word-2.log`). Windows with a Japanese system locale. "East Asian charsets" are SHIFTJIS (128),
HANGUL (129), GB2312 (134) and CHINESEBIG5 (136); the language options are `EM_GETLANGOPTIONS` /
`EM_SETLANGOPTIONS` (default `0x82`: `IMF_AUTOFONT` | `IMF_DUALFONT`).

| Operation or state | What happens | Consequence | Checked |
|---|---|---|---|
| `ForeColor` set before the handle exists (with or without `BackColor`), Consolas charset 0 (`font-order.ps1`) | The text box's font becomes Segoe UI. Font, then handle, then `BackColor` and `ForeColor`: Consolas stays | Set the font before the handle exists and the colours after | 2026-12-22, 20261222-editor-appearance |
| Font of an East Asian or other non-Latin charset (BIZ UDゴシック, 游ゴシック, ＭＳ ゴシック, 源ノ角ゴシック Code JP, Malgun Gothic, Microsoft YaHei, SimSun, Microsoft JhengHei, MingLiU-ExtB with their charset or 0; Consolas or Cascadia Mono with charset 1), language options unchanged (`color-setters.ps1`, `east-asian-fonts.ps1`) | ASCII typed after the first character, and ASCII inserted, is in Calibri; Japanese in 游ゴシック, Hangul in Malgun Gothic. The colour setting makes no difference. Latin fonts (Consolas, Cascadia Mono, Courier New) with charset 0: ASCII stays in the font, Japanese and Chinese in 游ゴシック, Hangul in Malgun Gothic | The current behaviour is right only for a Latin font with charset 0 | 2026-12-22, 20261222-editor-appearance |
| `IMF_DUALFONT` cleared (`lang-options.ps1`, `east-asian-fonts.ps1`) | Japanese fonts with charset 128: every character in the font except Hangul (Malgun Gothic). Korean and Chinese fonts with their charset (or 128): ASCII, kana and Han in 游ゴシック. Consolas charset 0: ASCII after Japanese in 游ゴシック | Clearing `IMF_DUALFONT` works only for fonts of the system's East Asian charset | 2026-12-22, 20261222-editor-appearance |
| `IMF_AUTOFONT` cleared (`lang-options.ps1`, `east-asian-variants.ps1`) | Every character, typed or inserted, ASCII, kana, Han and Hangul, is in the chosen font, for Japanese, Korean, Chinese and Latin fonts | Clear `IMF_AUTOFONT` for fonts of an East Asian charset; keep the default for Latin fonts, so that Japanese stays in 游ゴシック with Consolas | 2026-12-22, 20261222-editor-appearance |
| Font name not installed (`NoSuchFont`) | `new Font(...)` silently gives Microsoft Sans Serif | Check that the family is installed before using it | 2026-12-22, 20261222-editor-appearance |
| GDI `EnumFontFamiliesEx` with `DEFAULT_CHARSET` per face (`east-asian-fonts.ps1`) | Consolas, Cascadia Mono, Courier New: no East Asian charset. BIZ UDゴシック, 游ゴシック, ＭＳ ゴシック: 128. Malgun Gothic: 129. Microsoft YaHei, SimSun, NSimSun: 134. Microsoft JhengHei, MingLiU-ExtB: 136 | A font's East Asian charset can be found by enumeration | 2026-12-22, 20261222-editor-appearance |
| `BackColor` #1E1E1E and `ForeColor` #D4D4D4 set after the handle (`appearance-mechanics.ps1`, `color-setters.ps1`) | Typed, inserted, brace-completed, undone and redone text, and text typed after Select All and Delete or after `Text = ""`, has `ForeColor` #D4D4D4 and an automatic background; a TOM background set back to `tomAutoColor` is drawn in #1E1E1E (`PrintWindow`) | The colours hold for every edit path; the highlighter's clearing needs no change | 2026-12-22, 20261222-editor-appearance |
| Inside Word, #1E1E1E / #D4D4D4: A Consolas charset 0, options unchanged; B BIZ UDゴシック charset 128, `IMF_DUALFONT` cleared; `x(a)`, Left, End, `kanji` composition, commit, `b`, Ctrl+A | A: ASCII in Consolas, 「漢字」 in 游ゴシック. B: every character in BIZ UDゴシック. Both: every character #D4D4D4 with an automatic background; the caret, the composition text and its underline and the selection were visible; the composition had no highlight; the bracket highlight (#FFE38C) was shown but hard to read with #D4D4D4 text | Dark colours work in Word; the highlight colour needs its own setting | 2026-12-22, 20261222-editor-appearance |
| Inside Word, #1E1E1E / #D4D4D4, `IMF_AUTOFONT` cleared: B BIZ UDゴシック charset 128, C Malgun Gothic charset 129; `x(a)`, `kana` and `kanji` compositions, `b`, `한글` pasted | Every character logged in the chosen font; compositions shown correctly; no character drawn as □ (characters the font lacks are drawn by a substitute); in B the Hangul `한` was drawn with its parts overlapping | Characters missing from the font may be drawn by a substitute with wrong glyph placement | 2026-12-22, 20261222-editor-appearance |
