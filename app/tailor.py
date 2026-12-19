"""Turns a job post plus your master CV into a tailored CV and drafts, then checks the result
against your master CV so nothing invented slips through."""
from __future__ import annotations

import re
from pathlib import Path

from . import fit, llm, privacy

PROMPT = (Path(__file__).parent / "prompts" / "tailor.md").read_text(encoding="utf-8")
TAGS = ["job", "fit_line", "keywords", "cv_title", "cv", "email_subject", "email_body", "cover_note", "linkedin_note", "form_answers"]


def build_user(master_cv: str, jd: str, fit_result: dict, profile: dict) -> str:
    cv = privacy.redact(master_cv, profile)
    job = privacy.redact(jd, profile)  # a post rarely holds your data, but a pasted page might
    name = (profile.get("full_name") or "").strip()
    return (f"Candidate name: {name or 'Not given'}\n"
            f"Candidate city: {profile.get('city') or 'Not given'}\n\n"
            f"Master CV:\n{cv}\n\nKeyword fit check:\n{fit.as_text(fit_result)}\n\nJob post:\n{job}")


def parse(raw: str) -> dict:
    out = {}
    for t in TAGS:
        m = re.search(rf"<{t}>\s*(.*?)\s*</{t}>", raw, re.S)
        out[t] = m.group(1).strip() if m else ""
    job_raw = out["job"]
    out["job"] = {}
    for key in ("Title", "Company", "Location"):
        m = re.search(rf"^{key}:\s*(.+)$", job_raw, re.M)
        out["job"][key.lower()] = m.group(1).strip() if m else ""
    out["cv"] = strip_contact_lines(out["cv"])
    return out


def strip_contact_lines(cv: str) -> str:
    """Drops any name or contact lines before the first section, and any label the model echoed."""
    lines = cv.splitlines()
    while lines and not lines[0].startswith("## "):
        lines.pop(0)
    text = "\n".join(lines)
    return re.sub(r"\[(?:PHONE|EMAIL|ID NUMBER|DATE OF BIRTH|ADDRESS|[A-Z_]+)\]\s*\|?\s*", "", text).strip()


def header(profile: dict, cv_title: str) -> str:
    bits = [cv_title, profile.get("city"), profile.get("phone"), profile.get("email"),
            profile.get("linkedin"), profile.get("github"), profile.get("portfolio")]
    return f"# {profile.get('full_name') or 'Your Name'}\n" + " | ".join(b.strip() for b in bits if b and b.strip())


def signature(profile: dict) -> str:
    bits = [profile.get("full_name"), profile.get("phone"), profile.get("email"), profile.get("linkedin")]
    return "\n".join(b for b in bits if b)


NUM = re.compile(r"(?<![\w.])(\d[\d,]*(?:\.\d+)?\s*(?:%|\+|k\b|K\b)?)")


def _nums(text: str) -> set[str]:
    return {re.sub(r"[,\s]", "", m.group(1)).lower() for m in NUM.finditer(text) if len(re.sub(r"\D", "", m.group(1))) >= 2}


def truth_check(tailored: str, master: str) -> list[dict]:
    """Things in the tailored CV that your master CV doesn't show. Each needs your OK or removal."""
    flags = []
    for skill in dict.fromkeys(fit.SKILLS):
        if fit.found_in(tailored, skill) and not fit.found_in(master, skill):
            flags.append({"kind": "skill", "item": skill, "why": "This skill is in the tailored CV but not in your master CV."})
    for cert, rx in fit.CERTS.items():
        if re.search(rx, tailored, re.I) and not re.search(rx, master, re.I):
            flags.append({"kind": "certification", "item": cert, "why": "This certification isn't in your master CV."})
    master_nums = _nums(master)
    for n in sorted(_nums(tailored) - master_nums):
        if re.fullmatch(r"(19|20)\d\d", n) and n in re.sub(r"\D", " ", master):
            continue
        flags.append({"kind": "number", "item": n, "why": "This number doesn't appear in your master CV."})
    return flags


def tailor(settings: dict, master_cv: str, jd: str, profile: dict) -> dict:
    fit_result = fit.score(jd, master_cv)
    user = build_user(master_cv, jd, fit_result, profile)
    left = privacy.leaks(user, profile)
    if left:  # belt and braces: never send if anything private survived redaction
        raise llm.LLMError(f"Stopped before sending: private details still present ({', '.join(left)}).")
    raw = llm.ask(settings, PROMPT, user)
    out = parse(raw)
    if not out["cv"]:
        raise llm.LLMError("The AI answer came back in an unexpected shape. Try again.")
    out["fit"] = fit_result
    out["flags"] = truth_check(out["cv"], master_cv)
    out["email_body"] = out["email_body"].rstrip() + "\n\n--\n" + signature(profile)
    return out
