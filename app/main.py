"""CV Tailor: a local web app on http://127.0.0.1:8765 that only your Mac can open."""
from __future__ import annotations

import datetime as dt
import difflib
import os
import re
import uuid
from pathlib import Path

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse, Response
from fastapi.staticfiles import StaticFiles

from . import export, fit, ingest, llm, tailor
from .vault import Vault

STATIC = Path(__file__).parent / "static"
PROFILE_FIELDS = ["full_name", "city", "email", "phone", "linkedin", "github", "portfolio", "address", "dob",
                  "notice_period", "current_ctc", "expected_ctc", "relocate", "work_mode", "aadhaar_last4", "pan_last4",
                  "gmail"]
STATUSES = ["new", "drafted", "reviewed", "applied", "interview", "offer", "rejected", "closed"]


def exports_dir() -> Path:
    p = Path(os.environ.get("CVT_EXPORTS", Path.home() / "Documents" / "CVTailor"))
    p.mkdir(parents=True, exist_ok=True)
    return p


def add_working_days(day: dt.date, n: int) -> dt.date:
    while n:
        day += dt.timedelta(days=1)
        if day.weekday() < 5:
            n -= 1
    return day


def create_app(vault: Vault | None = None, port: int = 8765) -> FastAPI:
    app = FastAPI(title="CV Tailor", docs_url=None, redoc_url=None, openapi_url=None)
    app.state.vault = vault
    allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}", "testserver"}

    def V() -> Vault:
        if app.state.vault is None:
            app.state.vault = Vault()
        return app.state.vault

    @app.middleware("http")
    async def guard(request: Request, call_next):
        # Only this Mac's browser, and only this app's own page, may call the API.
        if request.headers.get("host", "") not in allowed_hosts:
            return JSONResponse({"error": "Not allowed."}, status_code=403)
        if request.url.path.startswith("/api/") and request.headers.get("x-cvt") != "1":
            return JSONResponse({"error": "Not allowed."}, status_code=403)
        return await call_next(request)

    @app.exception_handler(ingest.IngestError)
    async def _ingest_err(_, e):
        return JSONResponse({"error": str(e)}, status_code=400)

    @app.exception_handler(llm.LLMError)
    async def _llm_err(_, e):
        return JSONResponse({"error": str(e)}, status_code=502)

    # ---------- status and settings ----------
    @app.get("/api/status")
    def status():
        v = V()
        return {"claude": llm.claude_available(), "ocr": ingest.ocr_available(), "settings": v.data["settings"],
                "has_cv": bool(v.data["master_cv"].strip()), "has_profile": bool(v.data["profile"].get("full_name")),
                "exports": str(exports_dir()), "vault": str(v.path)}

    @app.put("/api/settings")
    def put_settings(body: dict):
        v = V()
        s = v.data["settings"]
        if body.get("backend") in ("claude", "ollama", "off"):
            s["backend"] = body["backend"]
        for k in ("claude_model", "ollama_model"):
            if isinstance(body.get(k), str) and body[k].strip():
                s[k] = body[k].strip()[:60]
        v.save()
        return s

    # ---------- profile ----------
    @app.get("/api/profile")
    def get_profile():
        return V().data["profile"]

    @app.put("/api/profile")
    def put_profile(body: dict):
        v = V()
        p = {k: str(body.get(k) or "").strip()[:300] for k in PROFILE_FIELDS}
        for k in ("aadhaar_last4", "pan_last4"):  # by design only the last 4 characters are ever kept
            p[k] = re.sub(r"\s", "", p[k])[-4:]
        v.data["profile"] = p
        v.save()
        return p

    # ---------- master CV ----------
    @app.get("/api/cv")
    def get_cv():
        return {"text": V().data["master_cv"]}

    @app.post("/api/cv")
    async def post_cv(file: UploadFile | None = File(None), text: str = Form("")):
        v = V()
        if file is not None and file.filename:
            text = ingest.cv_text(file.filename, await file.read())
        if len(text.strip()) < 200:
            raise HTTPException(400, "That CV looks too short. Upload the Word or PDF file, or paste the full text.")
        v.data["master_cv"] = text.strip()
        v.save()
        return {"text": v.data["master_cv"]}

    @app.post("/api/cv/confirm-skill")
    def confirm_skill(body: dict):
        """You confirm you really have a skill a job asked for: it joins your master CV."""
        v = V()
        skill = str(body.get("skill") or "").strip()[:80]
        detail = str(body.get("detail") or "").strip()[:300]
        if not skill:
            raise HTTPException(400, "No skill given.")
        cv = v.data["master_cv"].rstrip()
        line = f"- {skill}" + (f": {detail}" if detail else "")
        if "## Confirmed skills" not in cv:
            cv += "\n\n## Confirmed skills"
        v.data["master_cv"] = cv + "\n" + line
        v.save()
        return {"text": v.data["master_cv"]}

    # ---------- jobs ----------
    def job_or_404(jid: str) -> dict:
        j = V().data["jobs"].get(jid)
        if not j:
            raise HTTPException(404, "Job not found.")
        return j

    @app.get("/api/jobs")
    def list_jobs():
        jobs = sorted(V().data["jobs"].values(), key=lambda j: j["created"], reverse=True)
        today = dt.date.today().isoformat()
        return [{k: j.get(k) for k in ("id", "title", "company", "status", "created", "fit_score", "follow_up", "source")}
                | {"follow_up_due": bool(j.get("follow_up") and j["follow_up"] <= today and j["status"] == "applied")}
                for j in jobs]

    @app.post("/api/jobs")
    async def new_job(text: str = Form(""), url: str = Form(""), image: UploadFile | None = File(None)):
        v = V()
        if image is not None and image.filename:
            jd, source = ingest.from_image(await image.read()), "screenshot"
        elif url.strip():
            jd, source = ingest.from_url(url.strip()), url.strip()
        elif len(text.strip()) >= 80:
            jd, source = text.strip(), "pasted text"
        else:
            raise HTTPException(400, "Paste the job text, a link, or a screenshot.")
        jid = uuid.uuid4().hex[:10]
        r = fit.score(jd, v.data["master_cv"]) if v.data["master_cv"] else None
        title = next((ln for ln in jd.splitlines() if 4 <= len(ln) <= 90), "Job")[:90]
        v.data["jobs"][jid] = {"id": jid, "created": dt.datetime.now().isoformat(timespec="seconds"), "source": source,
                               "jd": jd, "title": title, "company": "", "location": "", "status": "new", "fit": r,
                               "fit_score": r["score"] if r else None, "contacts": ingest.contact_emails(jd),
                               "drafts": None, "notes": ""}
        v.save()
        return v.data["jobs"][jid]

    @app.get("/api/jobs/{jid}")
    def get_job(jid: str):
        j = dict(job_or_404(jid))
        if j.get("drafts"):
            j["diff"] = diff(V().data["master_cv"], j["drafts"]["cv"])
        return j

    @app.post("/api/jobs/{jid}/tailor")
    def run_tailor(jid: str):
        v = V()
        j = job_or_404(jid)
        if not v.data["master_cv"].strip():
            raise HTTPException(400, "Add your master CV first.")
        out = tailor.tailor(v.data["settings"], v.data["master_cv"], j["jd"], v.data["profile"])
        j["drafts"] = {k: out[k] for k in ("fit_line", "keywords", "cv_title", "cv", "email_subject", "email_body",
                                           "cover_note", "linkedin_note", "form_answers")}
        j["flags"] = out["flags"]
        j["fit"], j["fit_score"] = out["fit"], out["fit"]["score"]
        for k in ("title", "company", "location"):
            if out["job"].get(k) and out["job"][k] != "Not stated":
                j[k] = out["job"][k]
        j["status"] = "drafted"
        v.save()
        return get_job(jid)

    @app.put("/api/jobs/{jid}")
    def edit_job(jid: str, body: dict):
        v = V()
        j = job_or_404(jid)
        if isinstance(body.get("drafts"), dict) and j.get("drafts"):
            for k, val in body["drafts"].items():
                if k in j["drafts"] and isinstance(val, str):
                    j["drafts"][k] = val
            j["flags"] = tailor.truth_check(j["drafts"]["cv"], v.data["master_cv"])
        for k in ("title", "company", "location", "notes"):
            if isinstance(body.get(k), str):
                j[k] = body[k][:2000]
        if body.get("status") in STATUSES:
            j["status"] = body["status"]
            if body["status"] == "applied" and not j.get("applied_on"):
                j["applied_on"] = dt.date.today().isoformat()
                j["follow_up"] = add_working_days(dt.date.today(), 5).isoformat()
        v.save()
        return get_job(jid)

    @app.delete("/api/jobs/{jid}")
    def delete_job(jid: str):
        v = V()
        job_or_404(jid)
        del v.data["jobs"][jid]
        v.save()
        return {"ok": True}

    @app.get("/api/jobs/{jid}/export")
    def export_cv(jid: str, fmt: str = "docx"):
        v = V()
        j = job_or_404(jid)
        if not j.get("drafts"):
            raise HTTPException(400, "Tailor the CV first.")
        md = tailor.header(v.data["profile"], j["drafts"]["cv_title"]) + "\n\n" + j["drafts"]["cv"]
        data, mime = (export.to_pdf(md), "application/pdf") if fmt == "pdf" else (
            export.to_docx(md), "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
        name = re.sub(r"[^\w-]+", "-", f"{v.data['profile'].get('full_name') or 'CV'} {j.get('company') or ''} {j.get('title') or ''}").strip("-")[:90]
        path = exports_dir() / f"{name}.{'pdf' if fmt == 'pdf' else 'docx'}"
        path.write_bytes(data)
        return Response(data, media_type=mime, headers={"Content-Disposition": f'attachment; filename="{path.name}"',
                                                        "X-Saved-To": str(path)})

    @app.get("/")
    def index():
        return FileResponse(STATIC / "index.html")

    app.mount("/static", StaticFiles(directory=STATIC), name="static")
    return app


def diff(master: str, tailored: str) -> list[list[str]]:
    """Line-level comparison for the review screen: [["same"|"new"|"gone", line], ...]."""
    a = [ln for ln in master.splitlines() if ln.strip()]
    b = [ln for ln in tailored.splitlines() if ln.strip()]
    out = []
    for op, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if op == "equal":
            out += [["same", ln] for ln in b[j1:j2]]
        else:
            out += [["gone", ln] for ln in a[i1:i2]] + [["new", ln] for ln in b[j1:j2]]
    return out
