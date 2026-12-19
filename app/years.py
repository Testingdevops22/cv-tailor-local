"""How many years of experience a job post asks for (from Community Copilot's Jobs Radar)."""
from __future__ import annotations

import re

YEARS = [re.compile(p, re.I) for p in (
    r"(\d{1,2})\s*\+\s*(?:years?|yrs?)",
    r"(\d{1,2})\s*(?:-|–|to)\s*\d{1,2}\s*(?:years?|yrs?)",
    r"(?:minimum|min\.?|at least|atleast)\s*(?:of\s*)?(\d{1,2})\s*(?:years?|yrs?)",
    r"(\d{1,2})\s*(?:years?|yrs?)\s*(?:or more|and above|plus|of (?:relevant |hands-on |professional |total )?(?:it |work )?experience|experience)",
)]
FRESHER_TEXT = re.compile(r"\bfreshers?\b|no (prior )?experience (is )?required|recent graduates?|new grad|campus hire|0\s*(?:-|–|to)\s*1\s*years?", re.I)


def years_required(title: str, text: str) -> int | None:
    """Smallest number of years of experience the post asks for, or None when it does not say."""
    blob = f"{title}. {text}"
    found = [int(m.group(1)) for rx in YEARS for m in rx.finditer(blob) if int(m.group(1)) <= 25]
    if found:
        return min(found)
    if FRESHER_TEXT.search(blob) or re.search(r"\b(intern|internship|trainee|graduate|fresher)\b", title, re.I):
        return 0
    return None
