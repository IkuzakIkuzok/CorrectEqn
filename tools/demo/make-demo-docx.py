# Writes the Word document used to record docs/images/demo.gif (see tools/demo/README.md) to the path given as the
# only argument. Needs python-docx.
import sys
from docx import Document
from docx.shared import Cm, Pt
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

out = sys.argv[1]
doc = Document()
sec = doc.sections[0]
# Narrow page so the text fills a small window at a readable zoom.
sec.page_width, sec.page_height = Cm(14), Cm(9)
for side in ("left_margin", "right_margin", "top_margin", "bottom_margin"):
    setattr(sec, side, Cm(1.5))

normal = doc.styles["Normal"]
normal.font.name = "Aptos"
normal.font.size = Pt(16)
normal.paragraph_format.space_after = Pt(10)
# No red squiggles under the LaTeX while recording (document-only setting).
rpr = normal.element.get_or_add_rPr()
rpr.append(OxmlElement("w:noProof"))

doc.add_paragraph("The Gaussian integral:")
doc.add_paragraph("")  # caret goes here; type the LaTeX into this paragraph

settings = doc.settings.element
zoom = settings.find(qn("w:zoom"))
if zoom is None:
    zoom = OxmlElement("w:zoom")
    settings.insert(0, zoom)
zoom.attrib.pop(qn("w:val"), None)  # "bestFit" would override the percent
zoom.set(qn("w:percent"), "150")
doc.save(out)
