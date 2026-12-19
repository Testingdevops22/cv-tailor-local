import json

from fastapi.testclient import TestClient

from app import llm, privacy, tailor
from app.main import add_working_days, create_app
from app.vault import Vault

MASTER = """# Priyanshu Upadhyay
+91 98765 43210 | me@example.com | Noida
## Summary
Microsoft 365 solution architect with 8+ years in cross-tenant migration, Exchange Online, SharePoint and Intune.
## Experience
### Solution Architect, Example Co | 2024 - 2026
- Led cross-tenant migration of 12,000 mailboxes with Quest ODM and SPMT.
- Managed a team of 10 engineers.
### Technical Trainer, Example Training | 2020 - 2024
- Trained close to 10,000 engineers and end users on Microsoft 365.
## Certifications
MS-102, SC-300, MD-102, AZ-104
"""
JD = """Senior Microsoft 365 Migration Consultant
Contoso Ltd, Bengaluru (hybrid). Apply: talent@contoso.example
Requirements: 6+ years Microsoft 365. Must have Exchange Online, SharePoint, cross-tenant migration, Intune, PowerShell.
Nice to have: Purview, Microsoft 365 Copilot. MS-102 required."""

FAKE = """<job>
Title: Senior Microsoft 365 Migration Consultant
Company: Contoso Ltd
Location: Bengaluru
</job>
<fit_line>Strong match on migration; PowerShell is not shown.</fit_line>
<keywords>Use these: Exchange Online, SharePoint
Only if true: PowerShell, Purview</keywords>
<cv_title>Microsoft 365 Migration Architect</cv_title>
<cv>
# Priyanshu Upadhyay
[PHONE] | [EMAIL]
## Summary
Microsoft 365 architect with 8+ years leading cross-tenant migration across Exchange Online and SharePoint.
## Key skills
Migration: cross-tenant migration, Quest ODM, SPMT; Messaging: Exchange Online; PowerShell
## Experience
### Solution Architect, Example Co | 2024 - 2026
- Led cross-tenant migration of 12,000 mailboxes with Quest ODM and SPMT, cutting downtime by 40%.
## Certifications
MS-102, SC-300, MD-102, AZ-104
</cv>
<email_subject>Application: Senior Microsoft 365 Migration Consultant</email_subject>
<email_body>Hi,

I'd like to apply.

Priyanshu</email_body>
<cover_note>Cover.</cover_note>
<linkedin_note>Note.</linkedin_note>
<form_answers>Q: Why?
A: Because.</form_answers>"""


def client(env, monkeypatch, answer=FAKE, seen=None):
    def fake_ask(settings, system, user):
        if seen is not None:
            seen.append(user)
        return answer
    monkeypatch.setattr(llm, "ask", fake_ask)
    return TestClient(create_app(Vault()), headers={"X-CVT": "1"})


def test_vault_is_encrypted(env):
    v = Vault()
    v.data["profile"] = {"phone": "+91 98765 43210"}
    v.save()
    raw = v.path.read_bytes()
    assert b"98765" not in raw
    assert Vault().data["profile"]["phone"] == "+91 98765 43210"


def test_api_needs_app_header_and_local_host(env, monkeypatch):
    c = TestClient(create_app(Vault()))
    assert c.get("/api/profile").status_code == 403
    assert c.get("/api/profile", headers={"X-CVT": "1", "host": "evil.example"}).status_code == 403
    assert c.get("/api/profile", headers={"X-CVT": "1"}).status_code == 200


def test_ids_keep_only_last4(env, monkeypatch):
    c = client(env, monkeypatch)
    p = c.put("/api/profile", json={"full_name": "P U", "aadhaar_last4": "1234 5678 9012", "pan_last4": "ABCDE1234F"}).json()
    assert p["aadhaar_last4"] == "9012" and p["pan_last4"] == "234F"


def test_full_flow_never_sends_contact_details(env, monkeypatch):
    seen = []
    c = client(env, monkeypatch, seen=seen)
    c.put("/api/profile", json={"full_name": "Priyanshu Upadhyay", "city": "Noida", "phone": "+91 98765 43210",
                                "email": "me@example.com", "dob": "05/09/2002", "expected_ctc": "40 LPA"})
    assert c.post("/api/cv", data={"text": MASTER}).status_code == 200
    j = c.post("/api/jobs", data={"text": JD}).json()
    assert j["fit_score"] is not None and "talent@contoso.example" in j["contacts"]
    j = c.post(f"/api/jobs/{j['id']}/tailor").json()
    sent = seen[0]
    for secret in ("98765", "me@example.com", "05/09/2002", "40 LPA"):
        assert secret not in sent
    d = j["drafts"]
    assert d["cv"].startswith("## Summary") and "[PHONE]" not in d["cv"]
    assert j["company"] == "Contoso Ltd" and j["status"] == "drafted"
    flagged = {f["item"] for f in j["flags"]}
    assert "powershell" in flagged and "40%" in flagged       # invented skill and number are caught
    assert "12000" not in flagged and "ms-102" not in {x.lower() for x in flagged}
    assert "+91 98765 43210" in d["email_body"]                # signature added locally
    assert any(op == "new" for op, _ in j["diff"])
    # export carries the contact line the model never saw
    r = c.get(f"/api/jobs/{j['id']}/export?fmt=docx")
    assert r.status_code == 200 and r.content[:2] == b"PK"
    r = c.get(f"/api/jobs/{j['id']}/export?fmt=pdf")
    assert r.content[:4] == b"%PDF"
    # editing out the invented parts clears the flags
    cv = d["cv"].replace("; PowerShell", "").replace(", cutting downtime by 40%", "")
    j = c.put(f"/api/jobs/{j['id']}", json={"drafts": {"cv": cv}, "status": "applied"}).json()
    assert j["flags"] == [] and j["follow_up"]


def test_confirm_skill_adds_to_master(env, monkeypatch):
    c = client(env, monkeypatch)
    c.post("/api/cv", data={"text": MASTER})
    cv = c.post("/api/cv/confirm-skill", json={"skill": "PowerShell", "detail": "migration scripts"}).json()["text"]
    assert "## Confirmed skills\n- PowerShell: migration scripts" in cv


def test_redaction_keeps_years_and_counts():
    out = privacy.redact("2019-2023, 10,000 users, call +91 98765 43210, PAN ABCDE1234F")
    assert "2019-2023" in out and "10,000" in out and "98765" not in out and "ABCDE1234F" not in out


def test_working_days():
    import datetime as dt
    assert add_working_days(dt.date(2026, 12, 18), 5) == dt.date(2026, 12, 25)  # Fri + 5 working days


def test_stops_if_ai_off(env, monkeypatch):
    c = TestClient(create_app(Vault()), headers={"X-CVT": "1"})
    c.put("/api/settings", json={"backend": "off"})
    c.post("/api/cv", data={"text": MASTER})
    j = c.post("/api/jobs", data={"text": JD}).json()
    r = c.post(f"/api/jobs/{j['id']}/tailor")
    assert r.status_code == 502 and "switched off" in r.json()["error"]
