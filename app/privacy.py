"""Keeps personal identifiers out of anything sent to an AI model.

The model only ever sees your CV text and the job post. Before that, this removes phone numbers,
email addresses, ID numbers (Aadhaar, PAN, passport), date of birth and the exact values from your
profile's private fields. The app adds your contact line back itself when it builds the CV file.
"""
from __future__ import annotations

import re

PRIVATE_FIELDS = ("phone", "email", "personal_email", "address", "dob", "current_ctc", "expected_ctc", "gmail")

PATTERNS = [
    ("[ID NUMBER]", re.compile(r"\b\d{4}[ -]?\d{4}[ -]?\d{4}\b")),                     # Aadhaar
    ("[ID NUMBER]", re.compile(r"\b[A-Z]{5}\d{4}[A-Z]\b")),                              # PAN
    ("[ID NUMBER]", re.compile(r"\b[A-PR-WY][1-9]\d\s?\d{4}[1-9]\b")),                   # Indian passport
    ("[EMAIL]", re.compile(r"[\w.+-]+@[\w-]+\.[\w.-]+")),
    ("[PHONE]", re.compile(r"(?<!\w)\+\d{1,3}[\s-]?\d{2,5}[\s-]?\d{3,5}(?:[\s-]?\d{3,5})?(?!\w)")),      # with country code
    ("[PHONE]", re.compile(r"(?<![\w.,])\d{5}[\s-]?\d{5}(?![\w.,])")),                                    # 10-digit mobile
    ("[PHONE]", re.compile(r"(?<!\w)\(?\d{3}\)?[\s-]\d{3}[\s-]\d{4}(?!\w)")),                            # 123-456-7890
    ("[DATE OF BIRTH]", re.compile(r"(?i)\b(?:d\.?o\.?b\.?|date of birth|born)\s*[:\-]?\s*[\w ,./-]{6,20}")),
]


def redact(text: str, profile: dict | None = None) -> str:
    """Text safe to send to a model: private profile values and identifier patterns replaced by labels."""
    out = text or ""
    for field in PRIVATE_FIELDS:
        val = str((profile or {}).get(field) or "").strip()
        if len(val) >= 4:
            out = re.sub(re.escape(val), f"[{field.upper()}]", out, flags=re.I)
    for label, rx in PATTERNS:
        out = rx.sub(label, out)
    return out


def leaks(text: str, profile: dict | None = None) -> list[str]:
    """Names of private items still present in text (used by tests and as a last check before a call)."""
    found = []
    for field in PRIVATE_FIELDS:
        val = str((profile or {}).get(field) or "").strip()
        if len(val) >= 4 and val.lower() in (text or "").lower():
            found.append(field)
    for label, rx in PATTERNS:
        if rx.search(text or ""):
            found.append(label)
    return found
