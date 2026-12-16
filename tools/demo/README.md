# Recording the README demo GIF

`docs/images/demo.gif` shows typing a display equation, selecting it, and pressing **LaTeX → Equation**.
Record it again when the ribbon or the conversion result changes visibly.

Target: 800 px wide, about 10 s, loops forever, last frame held for 2 s. The current file is about 190 KB.

## 1. Tools

- [ScreenToGif](https://www.screentogif.com/): `winget install NickeManarin.ScreenToGif`
- Python with python-docx, for the document.

## 2. Prepare Word

1. Write the document and open it in Word:

   ```
   python tools/demo/make-demo-docx.py <scratch folder>/demo.docx
   ```

   It has a narrow page, Aptos 16 pt, 150 % zoom (at 160 % the page no longer fits the window), and proofing turned
   off in this document only, so no red underlines appear under the LaTeX. Type into the empty second paragraph.
2. Set Office's display language to English, so the ribbon matches both READMEs.
3. Make the Word window about **900 × 560 px**.
4. Clean up the window:
   - hide ribbon tabs and groups of other add-ins (e.g. Zotero, Editor, Claude) in **File → Options → Customize Ribbon**;
   - turn off formatting marks (Ctrl+Shift+8);
   - hide the ruler (**View → Ruler**);
   - check that no account name or avatar is visible in the recorded area.
5. Select the **Home** tab, so that clicking **Insert** shows up in the video, and put the caret in the empty paragraph.

## 3. Record

1. ScreenToGif → **Recorder** at **15 fps**, with the frame around the ribbon and the page (the title bar can be left out).
2. Press **F7** (record), then:
   1. Run `tools/demo/Write-DemoEquation.ps1` and switch to Word within its 5 s delay; it types
      `$$\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}$$` at the caret. (Typing by hand works too.)
   2. Select the whole paragraph by triple-clicking it.
   3. Click **Insert**, then **LaTeX → Equation**.
   4. Keep the mouse still for about 2 s.
3. Press **F8** (stop). The editor opens.

## 4. Edit and save

1. Delete every frame before the first character appears. On an empty paragraph with a Japanese IME, the font box shows
   the East Asian font (e.g. "ＭＳ 明朝 (Body Asian)") instead of Aptos.
2. If typing takes much longer than 3–4 s, shorten those frames (**Edit → Override delay**).
3. Set the last frame's delay to **2000 ms**.
4. **Image → Resize** to a width of **800 px**, keeping the aspect ratio.
5. **File → Save as → GIF** with **Loop forever** on, and replace `docs/images/demo.gif`.
   Near-white leftovers of earlier frames (RGB 254 on 255) may remain where text was; they are not visible.
