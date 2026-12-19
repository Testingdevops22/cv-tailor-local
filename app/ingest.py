"""Getting text in: your master CV (Word, PDF, text) and job posts (text, link, screenshot)."""
from __future__ import annotations

import io
import re
import sys
from pathlib import Path

import httpx
from bs4 import BeautifulSoup


class IngestError(ValueError):
    pass


# ---------- master CV ----------

def cv_text(filename: str, data: bytes) -> str:
    ext = Path(filename).suffix.lower()
    if ext == ".docx":
        from docx import Document
        doc = Document(io.BytesIO(data))
        lines = []
        for p in doc.paragraphs:
            t = p.text.strip()
            if not t:
                continue
            style = (p.style.name or "").lower() if p.style is not None else ""
            if style.startswith("heading") or style == "title":
                lines.append(("# " if style in ("title", "heading 1") else "## ") + t)
            elif "list" in style:
                lines.append("- " + t)
            else:
                lines.append(t)
        for table in doc.tables:
            for row in table.rows:
                cells = [c.text.strip() for c in row.cells if c.text.strip()]
                if cells:
                    lines.append(" | ".join(dict.fromkeys(cells)))
        return "\n".join(lines)
    if ext == ".pdf":
        from pypdf import PdfReader
        return "\n".join((pg.extract_text() or "") for pg in PdfReader(io.BytesIO(data)).pages).strip()
    if ext in (".md", ".txt", ""):
        return data.decode("utf-8", errors="replace")
    raise IngestError("Use a Word (.docx), PDF or text file for your CV.")


# ---------- job posts ----------

LOGIN_WALL = re.compile(r"\b(sign in|log in|login|join now|create an account|captcha|enable javascript)\b", re.I)


def from_url(url: str) -> str:
    if not re.match(r"^https?://", url or "", re.I):
        raise IngestError("That doesn't look like a web link. It should start with https://")
    try:
        r = httpx.get(url, follow_redirects=True, timeout=25, headers={
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            "Accept-Language": "en-IN,en;q=0.9"})
    except httpx.HTTPError as e:
        raise IngestError(f"Couldn't open that link ({e.__class__.__name__}). Paste the job text or drop a screenshot instead.") from e
    if r.status_code >= 400:
        raise IngestError(f"The site answered {r.status_code}. Paste the job text or drop a screenshot instead.")
    text = html_text(r.text)
    if len(text) < 400 or (len(text) < 1500 and len(LOGIN_WALL.findall(text)) >= 2):
        raise IngestError("That page needs a sign-in or loads the job with scripts, so I can't read it. "
                          "Paste the job text or drop a screenshot instead.")
    return text


def html_text(html: str) -> str:
    soup = BeautifulSoup(html, "html.parser")
    for tag in soup(["script", "style", "noscript", "svg", "header", "footer", "nav", "form", "iframe"]):
        tag.decompose()
    # JSON-LD JobPosting is the cleanest source when a site provides it
    main = soup.find("main") or soup.find("article") or soup.body or soup
    text = main.get_text("\n")
    lines = [re.sub(r"\s+", " ", ln).strip() for ln in text.splitlines()]
    return "\n".join(ln for ln in lines if ln)[:20000]


def ocr_available() -> str | None:
    """Which screenshot reader is installed: 'vision' (Apple, on-device), 'tesseract', or None."""
    if sys.platform == "darwin":
        try:
            import ocrmac  # noqa: F401
            return "vision"
        except ImportError:
            pass
    try:
        import pytesseract  # noqa: F401
        from PIL import Image  # noqa: F401
        return "tesseract"
    except ImportError:
        return None


def from_image(data: bytes) -> str:
    engine = ocr_available()
    if engine is None:
        raise IngestError("Screenshot reading isn't installed. Run ./setup.sh again on your Mac, or paste the job text.")
    from PIL import Image
    img = Image.open(io.BytesIO(data)).convert("RGB")
    if engine == "vision":
        from ocrmac import ocrmac
        found = ocrmac.OCR(img, recognition_level="accurate").recognize()
        # each item: (text, confidence, (x, y, w, h)) with y from the bottom; sort top to bottom, left to right
        found.sort(key=lambda t: (-round(t[2][1], 2), t[2][0]))
        text = "\n".join(t[0] for t in found)
    else:
        import pytesseract
        text = pytesseract.image_to_string(img)
    text = text.strip()
    if len(text) < 80:
        raise IngestError("I could read very little text in that screenshot. Try a clearer or larger one, or paste the text.")
    return text


EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")


def contact_emails(text: str) -> list[str]:
    return list(dict.fromkeys(m.group(0).rstrip(".") for m in EMAIL.finditer(text or "")))
