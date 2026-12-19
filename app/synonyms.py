"""Other names for the same Microsoft skill, so a search or a CV match for one finds the others.
   The list is also written to data/synonyms.json for the Jobs bot and the public /jobs page."""
from __future__ import annotations

import re

GROUPS: list[list[str]] = [
    ["microsoft 365", "m365", "office 365", "o365"],
    ["entra id", "entra", "azure ad", "azure active directory", "aad"],
    ["intune", "endpoint manager", "mem", "microsoft endpoint manager"],
    ["sccm", "configmgr", "configuration manager", "mecm", "config manager"],
    ["exchange online", "exo", "exchange"],
    ["sharepoint online", "spo", "sharepoint"],
    ["onedrive", "onedrive for business", "odb"],
    ["teams", "microsoft teams"],
    ["purview", "compliance", "dlp", "information protection"],
    ["defender", "microsoft defender", "mde", "defender for endpoint", "defender for office 365", "mdo"],
    ["active directory", "ad ds", "on-prem ad", "on-premises active directory"],
    ["azure virtual desktop", "avd", "wvd", "windows virtual desktop"],
    ["windows 365", "cloud pc"],
    ["power platform", "power apps", "power automate", "powerapps"],
    ["graph", "microsoft graph", "graph api"],
    ["powershell", "ps", "scripting"],
    ["autopilot", "windows autopilot"],
    ["conditional access", "ca policies"],
    ["cross-tenant migration", "tenant to tenant", "tenant-to-tenant", "t2t", "cross tenant"],
    ["modern workplace", "modern work", "euc", "end user computing"],
    ["administrator", "admin"],
    ["support engineer", "support", "helpdesk", "help desk", "service desk"],
]

_WORD = re.compile(r"[a-z0-9+#.\-]+(?: [a-z0-9+#.\-]+)*")


def related(term: str) -> list[str]:
    """Every name in the same group as term (term included), or [term]."""
    t = term.lower().strip()
    for g in GROUPS:
        if t in g:
            return g
    return [t]


def expand(query: str) -> list[list[str]]:
    """Splits a search into terms and returns, for each term, the names that count as a match.
       Known two- and three-word names ("azure ad", "exchange online") are kept together."""
    words = query.lower().split()
    out, i = [], 0
    names = {n for g in GROUPS for n in g}
    while i < len(words):
        for n in (3, 2, 1):
            chunk = " ".join(words[i:i + n])
            if n == 1 or chunk in names:
                out.append(related(chunk))
                i += n
                break
    return out


def matches(text: str, query: str) -> bool:
    """True when every term of the query (or one of its other names) appears in text."""
    low = f" {text.lower()} "
    return all(any(re.search(rf"(?<![a-z0-9]){re.escape(n)}(?![a-z0-9])", low) for n in alts) for alts in expand(query))
