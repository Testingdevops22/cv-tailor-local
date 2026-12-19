"""Apply assist, step 1: how well your profile covers a job post, by keyword.
   Must-have skills (in the requirements part of the post, or with words like "must", "required") count double.
   This only compares words. It never decides what you know: gaps are shown for you to confirm or leave out."""
from __future__ import annotations

import re

from .years import years_required
from .synonyms import related

# Skills that Microsoft-stack job posts ask for. Each name matches its other names too (see synonyms.py).
SKILLS = [
    "microsoft 365", "exchange online", "exchange server", "hybrid exchange", "sharepoint", "onedrive", "teams", "teams voice",
    "intune", "autopilot", "sccm", "co-management", "windows 11", "windows 10", "wufb", "patch management", "entra id",
    "conditional access", "mfa", "pim", "entra connect", "active directory", "group policy", "azure", "azure virtual desktop",
    "windows 365", "defender", "purview", "dlp", "sensitivity labels", "retention", "ediscovery", "sentinel", "powershell",
    "graph", "power platform", "power automate", "power apps", "copilot", "cross-tenant migration", "quest", "sharegate",
    "bittitan", "spmt", "migration", "mail flow", "dns", "spf", "dkim", "dmarc", "itil", "servicenow", "jira", "qualys", "tenable",
    "vmware", "citrix", "linux", "networking", "dns", "terraform", "bicep", "arm templates", "devops", "zero trust", "sso", "saml",
    "oauth", "scim", "jamf", "ios", "android enterprise", "macos", "m365 copilot", "governance", "licensing", "team leadership",
    "client-facing", "training", "documentation", "solution design", "pre-sales",
]
EXTRA = {  # other names that only matter here
    "hybrid exchange": ["exchange hybrid", "hybrid configuration"], "teams voice": ["teams phone", "direct routing", "operator connect", "calling plans"],
    "co-management": ["comanagement", "co management"], "wufb": ["windows update for business", "update rings", "wufb"],
    "patch management": ["patching", "patch management", "windows updates"], "pim": ["privileged identity management", "pim"],
    "entra connect": ["azure ad connect", "aad connect", "entra connect", "cloud sync"], "group policy": ["gpo", "group policy"],
    "sensitivity labels": ["sensitivity label", "aip", "information protection"], "retention": ["retention policies", "retention labels", "retention"],
    "ediscovery": ["ediscovery", "e-discovery", "litigation hold"], "mail flow": ["mail flow", "transport rules", "connectors"],
    "team leadership": ["lead a team", "leading a team", "team lead", "led a team", "mentor", "people management", "lead engineer"],
    "client-facing": ["client-facing", "customer-facing", "stakeholder", "client facing", "customer facing"],
    "training": ["training", "trained", "knowledge transfer", "workshops"], "solution design": ["solution design", "architect", "design and implement", "hld", "lld"],
    "pre-sales": ["pre-sales", "presales", "rfp", "proposals"], "m365 copilot": ["microsoft 365 copilot", "m365 copilot", "copilot for microsoft 365"],
    "zero trust": ["zero trust"], "arm templates": ["arm template", "arm templates"], "licensing": ["licensing", "licences", "licenses"],
}
CERTS = {"MS-102": r"ms-102|ms-100|ms-101|microsoft 365 (certified:? )?administrator", "SC-300": r"sc-300|identity and access administrator",
         "MD-102": r"md-102|md-100|md-101|endpoint administrator", "AZ-104": r"az-104|azure administrator",
         "AZ-305": r"az-305|azure solutions architect", "SC-100": r"sc-100|cybersecurity architect", "MS-700": r"ms-700|teams administrator",
         "SC-401": r"sc-401|sc-400|information security administrator", "AZ-500": r"az-500|azure security engineer", "ITIL": r"\bitil\b"}
MUST_HINT = re.compile(r"\b(must|required|requirements?|responsibilit(?:y|ies)|mandatory|essential|minimum|need to have|you have|you bring|qualifications?|"
                       r"what you.ll need|skills? required|key skills|experience (with|in))\b", re.I)
NICE_HINT = re.compile(r"\b(nice to have|preferred|desirable|bonus|plus|good to have|advantage|ideally)\b", re.I)


def names(skill: str) -> list[str]:
    return list(dict.fromkeys([skill, *related(skill), *EXTRA.get(skill, [])]))


def _rx(name: str) -> re.Pattern:
    return re.compile(rf"(?<![a-z0-9]){re.escape(name)}(?![a-z0-9])", re.I)


def found_in(text: str, skill: str) -> bool:
    return any(_rx(n).search(text) for n in names(skill))


def _sections(jd: str) -> list[tuple[str, str]]:
    """Splits the post into sentences or bullets, each tagged must / nice / other."""
    parts = [p.strip() for p in re.split(r"(?:\n|•|·|;|(?<=[.!?])\s+(?=[A-Z]))", jd) if p.strip()]
    mode, out = "other", []
    for p in parts:
        if NICE_HINT.search(p):
            mode = "nice"
        elif MUST_HINT.search(p):
            mode = "must"
        elif re.match(r"^(about|who we are|benefits|what we offer|perks|why join)", p, re.I):
            mode = "other"
        out.append((mode, p))
    return out


def score(jd: str, profile: str) -> dict:
    """Fit of a profile to a job post: {score, must, nice, other, certs, years_asked, years_have}.
       Each skill list holds [skill, covered] pairs, most important first."""
    tagged = _sections(jd)
    asked: dict[str, str] = {}
    for skill in dict.fromkeys(SKILLS):
        where = [mode for mode, text in tagged if found_in(text, skill)]
        if where:
            asked[skill] = "must" if "must" in where else "nice" if "nice" in where else "other"
    if asked and not any(v == "must" for v in asked.values()):  # the post has no requirements section: what it names counts as must
        asked = {k: ("nice" if v == "nice" else "must") for k, v in asked.items()}
    groups = {g: [[k, found_in(profile, k)] for k, v in asked.items() if v == g] for g in ("must", "nice", "other")}
    weight = {"must": 2, "nice": 1, "other": 1}
    total = sum(weight[g] * len(v) for g, v in groups.items())
    have = sum(weight[g] * sum(1 for _, ok in v if ok) for g, v in groups.items())
    certs = [[c, bool(re.search(rx, profile, re.I))] for c, rx in CERTS.items() if re.search(rx, jd, re.I)]
    yrs_have = re.findall(r"(\d{1,2})\+?\s*(?:years|yrs)", profile, re.I)
    return {"score": round(100 * have / total) if total else None, **groups, "certs": certs,
            "years_asked": years_required("", jd), "years_have": max(map(int, yrs_have)) if yrs_have else None}


def as_text(r: dict) -> str:
    fmt = lambda xs: ", ".join(f"{k} ({'in profile' if ok else 'NOT in profile'})" for k, ok in xs) or "none found"
    return (f"Score: {r['score']}%\nMust-haves: {fmt(r['must'])}\nNice-to-haves: {fmt(r['nice'])}\nAlso mentioned: {fmt(r['other'])}\n"
            f"Certifications asked: {fmt(r['certs'])}\nYears asked: {r['years_asked']}; years in profile: {r['years_have']}")


def summary(j: dict, r: dict, profile_kind: str) -> str:
    """The Telegram card for an apply pack."""
    lines = [f"🧰 Apply pack · {j['title']}" + (f" at {j['company']}" if j.get("company") and j["company"] != "the company" else "")]
    if r["score"] is None:
        lines.append("Fit: the post names no Microsoft skills I can match, so the pack is based on the title.")
    else:
        must_ok = sum(1 for _, ok in r["must"] if ok)
        nice_ok = sum(1 for _, ok in r["nice"] if ok)
        lines.append(f"Fit: {r['score']}%  (must-haves {must_ok} of {len(r['must'])}"
                     + (f", nice-to-haves {nice_ok} of {len(r['nice'])}" if r["nice"] else "") + ")")
        cover = [k for g in ("must", "nice") for k, ok in r[g] if ok]
        gaps = [k for g in ("must", "nice") for k, ok in r[g] if not ok]
        if cover:
            lines.append("You cover: " + ", ".join(cover[:10]))
        if gaps:
            lines.append("Not in your profile: " + ", ".join(gaps[:10]) + ". Add to your CV only if true.")
    if r["certs"]:
        lines.append("Certifications asked: " + ", ".join(f"{c} {'✓' if ok else '✗'}" for c, ok in r["certs"]))
    if r["years_asked"] is not None:
        lines.append(f"Years asked: {r['years_asked']}+")
    if profile_kind != "master":
        lines.append("\nThis used the short profile in config.yaml. Add your full CV as data/profile/master.md for a sharper match.")
    lines.append("\nOpen your pack for the tailored CV (Word or PDF), cover note, LinkedIn note, referral request and interview prep.")
    return "\n".join(lines)
