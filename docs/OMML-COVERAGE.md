# OMML coverage

This survey starts from the OMML elements and properties (ECMA-376 Part 1, §22.1) instead of from LaTeX, and records
which of them CorrectEqn generates. It is a snapshot of `main` at 859ddc8 (2026-12-12); no product code was changed
for it.

## Method

- **Generated today**: the element and property names emitted by `CorrectEqn.Core/Parsing/LatexParser.cs` and
  `OmmlConverter.cs`, checked against the support tables of the LaTeX reference.
- **Not generated**: hand-written OMML cases. `tools/render/Invoke-OmmlProbe.ps1` inserts each case into a separate hidden
  Word with `Range.InsertXML` and then:
  - renders each case to PNG contact sheets;
  - checks which properties survive insertion;
  - saves the document as .docx, reopens it, and checks again.
  The cases are in `tools/render/omml-probe-cases.py`; the case ids below refer to them.

## Categories

| Code | Meaning |
|---|---|
| **A** | CorrectEqn already generates it |
| **B** | A LaTeX construct exists and Word supports the OMML, but CorrectEqn does not generate it |
| **C** | Expressible in OMML, but Word drops it, refuses it, or does not render it |
| **D** | No common LaTeX counterpart |

## Structures

| Element | Code | Notes |
|---|---|---|
| `acc` | A | `\hat \tilde \vec \check \breve …` (`LatexSymbols.Accents`). Word stretches U+0302 and U+0303 over the base, so `\widehat` maps to the same accent as `\hat`. |
| `bar` | A | `\overline`, `\underline` (`pos`) |
| `borderBox` | A | `\boxed`; `\cancel \bcancel \xcancel` (all sides hidden plus diagonal strikes) |
| `box` | B / D | Not generated. See `boxPr` below. |
| `d` | A | `\left … \middle … \right`, matrix delimiters, `\ab`, `\binom` |
| `eqArr` | A | `align`, `gather`, `aligned`, … and numbered rows (`maxDist`) |
| `f` | A (partly) | Only types `bar` (default) and `noBar` (`\binom`); see `fPr` |
| `func` | A | `\sin` …, `\operatorname` |
| `groupChr` | A (partly) | Braces and arrows only; see `groupChrPr` |
| `limLow`, `limUpp` | A | `\underset \overset \stackrel`, limits of `\lim` and similar functions |
| `m` | A | Matrix environments, `cases` |
| `nary` | A | `\sum \int …`, `\limits` / `\nolimits` |
| `phant` | A (partly) | `\phantom \hphantom \vphantom`; see `phantPr` |
| `rad` | A | `\sqrt`, `\sqrt[n]` |
| `sPre` | A (`\prescript`, `\sideset`) | `\prescript` (mathtools), `\sideset` (amsmath) generate `sPre`. CorrectEqn turns `{}^{14}_{6}C` into an `sSubSup` with an empty base. Rendering differs (PRE0 vs PRE): `sPre` right-aligns the scripts against the base, while the empty base leaves them left-aligned with a gap. `sPre` survives a save and reopen. |
| `sSub`, `sSup`, `sSubSup` | A | |
| `r` | A | |
| `oMath`, `oMathPara` | A | Display equations are wrapped in `oMathPara` without `oMathParaPr` |

## Properties

### `argPr` / `argSz` (argument size)

| Case | Code | Result |
|---|---|---|
| `argSz` −1 / −2 in a `box`'s `e` (ARG-1, ARG-2) | **B** | Renders at script / script-script size and survives a save and reopen. Counterparts: `\scriptstyle`, `\scriptscriptstyle`, `smallmatrix`. |
| `argSz` +1 / +2 (ARG1, ARG2, ARGI1) | **C** | Kept, but nothing grows past the equation's own size. An inline fraction does not become a display-size fraction, so `\displaystyle` and an inline `\dfrac` are not possible. Inside scripts, +1 does enlarge (task 3; see the size table in [WORD-BEHAVIOR.md](WORD-BEHAVIOR.md)). |
| `argPr` in `num` or in a `d`'s `e` (ARGE, ARGI2) | **C** | Word drops it on insertion. |
| `argPr` directly in `oMath` (ARGOM) | **C** | `InsertXML` refuses the markup. |

`\tfrac` in a display equation cannot be expressed exactly either. `argSz` −1 gives script size, not the text-style
fraction (C).

### `fPr` / `type`

| Value | Code | Notes |
|---|---|---|
| `bar` | A | Default |
| `noBar` | A | `\binom` |
| `skw` (Fskw) | **B** | Skewed fraction. Counterparts: `\sfrac` (xfrac), `\nicefrac`. Renders correctly and survives a save and reopen. |
| `lin` (Flin) | B / D | Linear `a/b`. It looks the same as a plain `/`; the only difference is that Word edits it as a fraction object. |

### `dPr` (delimiters)

| Property | Code | Notes |
|---|---|---|
| `begChr`, `sepChr`, `endChr` | A | |
| `grow=0` (DGROW0) | B (little benefit) | A delimiter that does not grow. CorrectEqn writes `\big` … `\Bigg` as plain runs, which look almost the same. Neither form shows `\big`'s size steps (C). |
| `shp=match` (DSHPM) | **D** | Fits the delimiters to the content's actual extent instead of centering them on the math axis. Renders differently and survives. LaTeX's `\left`/`\right` always center. |

### `eqArrPr` (`eqArr`)

| Property | Code | Notes |
|---|---|---|
| `maxDist` | A | Numbered equations |
| `baseJc` top / bottom (EQJCtop, EQJCbot) | **B** | `aligned[t]`, `aligned[b]`, `gathered[t]`. Changes the alignment of the rows against the surrounding math. Word normalizes the value `bot` to `bottom` and keeps it. |
| `rSpRule`, `rSp` (EQRSP2, EQRSP3) | **B** | `\\[len]`, `\jot`. Changes the row spacing. |
| `objDist` (EQOBJ) | C / D | No visible effect. |

### `mPr` (matrices)

| Property | Code | Notes |
|---|---|---|
| `mcs` / `mc` / `mcPr` (`count`, `mcJc`) | A (`cases`, `array`) | Per-column alignment, grouped by consecutive equal alignments in `array`. |
| `baseJc` (MBASE) | A (`array`) | `array[t]` / `array[b]`: `top` / `bottom`; centered by default. |
| `cGpRule`, `cGp` (MCSP) | **B** | Column gap. Counterparts: `\arraycolsep`, `@{}` in an `array` column specification. |
| `rSpRule`, `rSp` (MRSP) | **B** | `\arraystretch` |
| `cSp` (MCS) | D | Minimum column width |
| `plcHide` (MPLC) | D | Hides the dotted placeholders of empty cells while editing; the printed result is the same (MPLC0). |

### `naryPr`

| Property | Code | Notes |
|---|---|---|
| `chr`, `limLoc`, `subHide`, `supHide` | A | |
| `grow` (NARYG) | D | No visible difference from NARY in this probe. No common LaTeX counterpart. |

### `phantPr`

| Case | Code | Notes |
|---|---|---|
| `show`, `zeroWid`, `zeroAsc`, `zeroDesc` as phantoms | A | |
| `show=1` with `zeroAsc` and `zeroDesc` (SMASH) | **B** | `\smash` (`[t]` / `[b]` set one of the two). The radical gets lower. |
| `show=1` with `zeroWid` (LAP) | **B** (partly) | `\mathrlap` / `\rlap`: the content is anchored at the left and overlaps what follows. Approximate conversion currently replaces `\mathrlap{x}` with `x`. Right-anchored and centered overlaps (`\mathllap`, `\mathclap`) are not expressible (C). |
| `transp` (TRANSP) | D | No visible effect |

### `borderBoxPr`

| Property | Code | Notes |
|---|---|---|
| `hideTop`, `hideBot`, `hideLeft`, `hideRight`, `strikeBLTR`, `strikeTLBR` | A | |
| Hiding only some sides (BBLR) | D | Renders as expected |
| `strikeH` (BBstrikeH) | D | Horizontal strike. The cancel package has none; `\sout` is for text. |
| `strikeV` (BBstrikeV, BBV2) | C / D | Drawn while the box sides are shown (BBV2). Not drawn when all four sides are hidden (BBstrikeV). |

### `groupChrPr`

| Character | Code | Notes |
|---|---|---|
| Braces and arrows | A | `chr`, `pos`, `vertJc` |
| U+23B4 / U+23B5 (OBRACKET, UBRACKET) | **B** | `\overbracket` / `\underbracket` (mathtools). Stretch correctly. |
| U+23DC / U+23DD (OPAREN) | **B** | `\overparen` / `\underparen` (yhmath and others; less common). Stretch correctly. |
| U+23E0 (OSHELL) | C | Does not stretch; drawn small over the middle |
| U+02DC under the base (UTILDE) | B (uncommon) | `\utilde` (undertilde). Stretches. |

### `sSubSupPr` / `alnScr`

D. No visible difference in this probe (SSSA vs SSS). LaTeX always left-aligns the scripts.

### `boxPr`

| Property | Code | Notes |
|---|---|---|
| `diff` (BOXD) | D | Spaces before the differential. In LaTeX it is written by convention (`\,d`, `\mathrm{d}`) rather than with a dedicated construct. |
| `opEmu` (BOXO, BOXO2) | B / C | Close to `\mathop`: the box gets operator spacing. As the base of an `sSub`, the subscript still goes to the side, not below. `\mathop{…}\limits` is more reliably expressed with `limLow`. |
| `noBreak` | D | No line break inside. LaTeX does not break inside math automatically. |
| `brk`, `aln` | | See `rPr` below |

### `rPr` (math runs)

| Property | Code | Notes |
|---|---|---|
| `nor`, `scr`, `sty` | A | Font commands. They have no effect on text runs (docs/WORD-BEHAVIOR.md). |
| `lit` (LIT) | D | Keeps an operator literal when Word converts linear format. The rendering is the same. |
| `brk` (BRK, BRK2, BRK3) | **C** | Manual line break, as in `multline` or `\\` inside an equation. Kept but not shown. See below. |
| `brk` `alnAt` (BRKA) | **C** | Dropped on insertion |
| `aln` (ALN) | B / C | Alignment point, like `&` in `align`. No visible effect outside `eqArr` in this probe. Inside `eqArr` rows Word ignores it (docs/WORD-BEHAVIOR.md). |

Details of `brk`:
- It is kept only on a run that starts with an operator (BRK2, BRK3), including after a save and reopen. On a run that
  starts with a letter (BRK), Word drops it on insertion.
- Word does not show the break. The hidden Word shows the equation on one line, both in the rendering and in a PDF
  export. The same holds for a break made by Word's own `OMath.Breaks.Add`, which writes the same XML.
- A visible Word does not show it either (checked 2026-12-13). `OMath.Breaks.Count` is 1 for BRK2, BRK3 and ALN, but
  the equations stay on one line on screen (checked by eye) and in a PDF export.

### `oMathParaPr` / `jc`

B (weak). `left`, `right` and `centerGroup` render as expected and survive (JCleft, JCright, JCcenterGroup). The
nearest LaTeX constructs are the `fleqn` class option and `flalign`, which are not per-equation syntax.

### `ctrlPr`

A. Carries colors.

### Document settings (`m:mathPr` in settings.xml)

D, not probed. The settings include:
- `mathFont`, `brkBin`, `smallFrac`, `dispDef`, `intLim` / `naryLim`, `defJc`, and margins.

`intLim` and `naryLim` match the amsmath options `intlimits` and `nosumlimits`. CorrectEqn writes `limLoc` on every
large operator, so the defaults do not matter, and it does not change document settings.

## Implementation plan

Agreed on 2026-12-12. Each task goes through its own spec (CLAUDE.md), in this order. A task's ID is filled in when
its spec is written.

| # | Task | Scope | Expected effort | Task ID |
|---|---|---|---|---|
| 1 | Leaf commands and pre-scripts | `\sfrac`, `\nicefrac` (`fPr type=skw`); `\smash`, `\smash[t]`, `\smash[b]`, `\mathrlap` (`phant` shown); `\overbracket`, `\underbracket`, `\overparen`, `\underparen` (`groupChr`); `\prescript` (`sPre`) | Low | 20261212-omml-leaf-commands |
| 2 | Environment options and row spacing | `aligned[t]`/`[b]`, `gathered[t]`/`[b]` (`eqArrPr baseJc`); `\\[length]` (`rSpRule`/`rSp`, which Word sets per array, not per row) | Medium | 20261212-environment-options |
| 3 | Style switches | `\scriptstyle`, `\scriptscriptstyle`, `smallmatrix` (`argSz` in a `box`); revisits `\displaystyle` and `\textstyle`, which are ignored today, and the math-style option of `\mathrlap` / `\mathllap` / `\mathclap`, which task 1 approximates | Medium | 20261212-style-switches |
| 4 | `array` environment | Column specification (`l c r`, `@{}`), `[t]`/`[b]` (`mcJc`, `cGp`, `baseJc`) | Medium to high | 20261212-array-environment |
| 5 | `\sideset` | Corner scripts on large operators; the OMML layout needs a Word probe first | High | 20261212-sideset |

Rules for all tasks:
- Where Word cannot reproduce what the LaTeX asks for (an option, a size, a per-row value), follow the approximate
  conversion policy:
  - strict conversion rejects the input;
  - approximate conversion drops or replaces that part and lists the substitution in its dialog.
  - Nothing is silently ignored.
- Probe new OMML shapes in Word (`tools/render/Invoke-OmmlProbe.ps1`) before presenting the spec.

Left out:
- `\big` as a non-growing `d`: no visible benefit.
- `oMathParaPr jc`: no per-equation LaTeX syntax.
- `\mathop` as `box opEmu`: Word does not put limits below it. Revisit with `limLow` if needed.
- Manual line breaks and `multline` (planned as task 6): Word keeps `m:brk` but does not show the break (see `rPr`
  above). `multline` is offered through approximate conversion as `gather` (task 20261217-multline-approximation).
