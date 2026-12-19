"""Builds the tailored CV as a Word file and a PDF from its Markdown.
Plain, single-column layout that applicant tracking systems read reliably."""
from __future__ import annotations

import io
import re
from xml.sax.saxutils import escape

NAVY = (0x0B, 0x2A, 0x4A)
TEAL = (0x0E, 0x7C, 0x86)


def _runs(text: str):
    """Splits **bold** spans: yields (text, bold)."""
    for i, part in enumerate(re.split(r"\*\*(.+?)\*\*", text)):
        if part:
            yield part, i % 2 == 1


def _lines(md: str):
    for raw in md.splitlines():
        line = raw.rstrip()
        if not line.strip():
            continue
        if line.startswith("# "):
            yield "name", line[2:].strip()
        elif line.startswith("## "):
            yield "section", line[3:].strip()
        elif line.startswith("### "):
            yield "role", line[4:].strip()
        elif re.match(r"^\s*[-*•]\s+", line):
            yield "bullet", re.sub(r"^\s*[-*•]\s+", "", line)
        else:
            yield "text", line.strip()


def to_docx(md: str) -> bytes:
    from docx import Document
    from docx.shared import Pt, RGBColor, Cm

    doc = Document()
    for s in doc.sections:
        s.top_margin = s.bottom_margin = Cm(1.6)
        s.left_margin = s.right_margin = Cm(1.8)
    base = doc.styles["Normal"]
    base.font.name = "Calibri"
    base.font.size = Pt(10.5)
    for kind, text in _lines(md):
        if kind == "name":
            p = doc.add_paragraph()
            r = p.add_run(text)
            r.bold, r.font.size, r.font.color.rgb = True, Pt(20), RGBColor(*NAVY)
            p.paragraph_format.space_after = Pt(2)
            continue
        if kind == "section":
            p = doc.add_paragraph()
            r = p.add_run(text.upper())
            r.bold, r.font.size, r.font.color.rgb = True, Pt(11.5), RGBColor(*TEAL)
            p.paragraph_format.space_before, p.paragraph_format.space_after = Pt(10), Pt(3)
            continue
        if kind == "role":
            p = doc.add_paragraph()
            r = p.add_run(text)
            r.bold, r.font.color.rgb = True, RGBColor(*NAVY)
            p.paragraph_format.space_before, p.paragraph_format.space_after = Pt(6), Pt(1)
            continue
        p = doc.add_paragraph(style="List Bullet" if kind == "bullet" else None)
        p.paragraph_format.space_after = Pt(2)
        for t, bold in _runs(text):
            run = p.add_run(t)
            run.bold = bold
    buf = io.BytesIO()
    doc.save(buf)
    return buf.getvalue()


def to_pdf(md: str) -> bytes:
    from reportlab.lib.colors import Color
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.units import cm
    from reportlab.platypus import ListFlowable, ListItem, Paragraph, SimpleDocTemplate, Spacer

    navy, teal = Color(*(c / 255 for c in NAVY)), Color(*(c / 255 for c in TEAL))
    st = {
        "name": ParagraphStyle("name", fontName="Helvetica-Bold", fontSize=20, leading=24, textColor=navy, spaceAfter=2),
        "section": ParagraphStyle("section", fontName="Helvetica-Bold", fontSize=11, leading=14, textColor=teal, spaceBefore=10, spaceAfter=3),
        "role": ParagraphStyle("role", fontName="Helvetica-Bold", fontSize=10.5, leading=13, textColor=navy, spaceBefore=6, spaceAfter=1),
        "text": ParagraphStyle("text", fontName="Helvetica", fontSize=10, leading=13.5, spaceAfter=2),
    }

    def inline(text: str) -> str:
        return "".join(f"<b>{escape(t)}</b>" if b else escape(t) for t, b in _runs(text))

    story, bullets = [], []

    def flush():
        if bullets:
            story.append(ListFlowable([ListItem(Paragraph(b, st["text"]), leftIndent=12) for b in bullets],
                                      bulletType="bullet", start="•", leftIndent=12, bulletFontSize=8))
            bullets.clear()

    for kind, text in _lines(md):
        if kind == "bullet":
            bullets.append(inline(text))
            continue
        flush()
        if kind == "section":
            story.append(Paragraph(escape(text.upper()), st["section"]))
        else:
            story.append(Paragraph(inline(text) if kind == "text" else escape(text), st[kind]))
    flush()
    buf = io.BytesIO()
    SimpleDocTemplate(buf, pagesize=A4, leftMargin=1.8 * cm, rightMargin=1.8 * cm, topMargin=1.5 * cm,
                      bottomMargin=1.5 * cm, title="CV").build(story or [Spacer(1, 1)])
    return buf.getvalue()
