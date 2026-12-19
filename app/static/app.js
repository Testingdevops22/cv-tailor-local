"use strict";
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));

async function api(path, opts = {}) {
  const headers = Object.assign({"X-CVT": "1"}, opts.headers || {});
  if (opts.json !== undefined) { headers["Content-Type"] = "application/json"; opts.body = JSON.stringify(opts.json); }
  const r = await fetch(path, Object.assign({}, opts, {headers}));
  if (!r.ok) {
    let msg = `Something went wrong (${r.status}).`;
    try { const j = await r.json(); msg = j.error || j.detail || msg; } catch (_) {}
    throw new Error(msg);
  }
  return r;
}
const getJSON = async (p, o) => (await api(p, o)).json();

function banner(msg, err) {
  const b = $("banner");
  if (!msg) { b.classList.add("hidden"); return; }
  b.textContent = msg; b.className = "banner" + (err ? " err" : "");
  if (!err) setTimeout(() => b.classList.add("hidden"), 5000);
}

// ---------- navigation ----------
let current = null;
function show(view) {
  document.querySelectorAll(".view").forEach((v) => v.classList.add("hidden"));
  $("view-" + view).classList.remove("hidden");
  document.querySelectorAll("nav button").forEach((b) => b.classList.toggle("active", b.dataset.view === view));
  ({jobs: loadJobs, cv: loadCV, profile: loadProfile, settings: loadSettings})[view]?.();
}
document.querySelectorAll("nav button, [data-go]").forEach((b) => b.onclick = () => show(b.dataset.view || b.dataset.go));

// ---------- jobs list ----------
function fitPill(score) {
  if (score === null || score === undefined) return '<span class="pill">n/a</span>';
  const c = score >= 70 ? "good" : score >= 45 ? "mid" : "low";
  return `<span class="pill ${c}">${score}%</span>`;
}
async function loadJobs() {
  const [jobs, st] = await Promise.all([getJSON("/api/jobs"), getJSON("/api/status")]);
  const hint = [];
  if (!st.has_profile) hint.push('Fill in your <a href="#" data-go="profile">Profile</a>.');
  if (!st.has_cv) hint.push('Import your <a href="#" data-go="cv">Master CV</a>.');
  if (st.settings.backend === "claude" && !st.claude) hint.push('Install Claude Code and sign in (see <a href="#" data-go="settings">Settings</a>).');
  $("setup-hint").innerHTML = hint.length ? "<b>Set up:</b> " + hint.join(" ") : "";
  $("setup-hint").classList.toggle("hidden", !hint.length);
  $("setup-hint").querySelectorAll("[data-go]").forEach((a) => a.onclick = (e) => { e.preventDefault(); show(a.dataset.go); });
  $("jobs-empty").classList.toggle("hidden", jobs.length > 0);
  $("jobs-body").innerHTML = jobs.map((j) => `<tr class="click" data-id="${j.id}">
    <td>${esc(j.title)}</td><td>${esc(j.company || "")}</td><td>${fitPill(j.fit_score)}</td><td>${esc(j.status)}</td>
    <td class="${j.follow_up_due ? "due" : ""}">${esc(j.follow_up || "")}${j.follow_up_due ? " · due" : ""}</td>
    <td class="muted">${esc(j.created.slice(0, 10))}</td></tr>`).join("");
  $("jobs-body").querySelectorAll("tr").forEach((tr) => tr.onclick = () => openJob(tr.dataset.id));
}

// ---------- new job ----------
let pickedImage = null;
function setImage(file) {
  pickedImage = file; const p = $("preview");
  if (file) { p.src = URL.createObjectURL(file); p.classList.remove("hidden"); } else p.classList.add("hidden");
}
$("img").onchange = (e) => setImage(e.target.files[0] || null);
const drop = $("drop");
drop.ondragover = (e) => { e.preventDefault(); drop.classList.add("over"); };
drop.ondragleave = () => drop.classList.remove("over");
drop.ondrop = (e) => { e.preventDefault(); drop.classList.remove("over"); const f = [...e.dataTransfer.files].find((f) => f.type.startsWith("image/")); if (f) setImage(f); };
document.addEventListener("paste", (e) => {
  if ($("view-new").classList.contains("hidden")) return;
  const item = [...(e.clipboardData?.items || [])].find((i) => i.type.startsWith("image/"));
  if (item) { setImage(item.getAsFile()); e.preventDefault(); }
});
$("add-job").onclick = async () => {
  const fd = new FormData();
  if (pickedImage) fd.append("image", pickedImage, pickedImage.name || "screenshot.png");
  fd.append("url", $("url").value); fd.append("text", $("jdtext").value);
  $("add-job").disabled = true; $("add-status").textContent = pickedImage ? "Reading the screenshot…" : "Reading the job…";
  try {
    const j = await getJSON("/api/jobs", {method: "POST", body: fd});
    setImage(null); $("img").value = ""; $("url").value = ""; $("jdtext").value = "";
    openJob(j.id);
  } catch (e) { banner(e.message, true); }
  finally { $("add-job").disabled = false; $("add-status").textContent = ""; }
};

// ---------- one job ----------
const DRAFT_KEYS = ["cv_title", "cv", "email_subject", "email_body", "cover_note", "linkedin_note", "form_answers"];
const STATUSES = ["new", "drafted", "reviewed", "applied", "interview", "offer", "rejected", "closed"];
$("j-status").innerHTML = STATUSES.map((s) => `<option>${s}</option>`).join("");

async function openJob(id) {
  current = await getJSON("/api/jobs/" + id);
  show("job"); renderJob();
}
function chips(list, kind) {
  return list.map(([k, ok]) => ok ? `<span class="have">${esc(k)}</span>`
    : `<span class="miss">${esc(k)}${kind === "gap" ? `<button data-skill="${esc(k)}" title="Add to your master CV only if you really have it">I have this</button>` : ""}</span>`).join("");
}
function renderJob() {
  const j = current, d = j.drafts;
  $("j-title").textContent = j.title || "Job";
  $("j-sub").textContent = [j.company, j.location, j.contacts?.length ? "Contact: " + j.contacts.join(", ") : ""].filter(Boolean).join(" · ");
  $("j-fit").outerHTML = `<span id="j-fit">${fitPill(j.fit_score)}</span>`;
  $("j-status").value = j.status;
  const f = j.fit;
  $("j-fitbox").innerHTML = !f ? '<p class="muted">Import your master CV to score fit.</p>' : `
    ${d?.fit_line ? `<p>${esc(d.fit_line)}</p>` : ""}
    <div class="chips"><b>Must-haves</b><br>${chips(f.must, "gap") || '<span class="muted">none found</span>'}</div>
    <div class="chips"><b>Nice to have</b><br>${chips(f.nice, "gap") || '<span class="muted">none found</span>'}</div>
    ${f.certs.length ? `<div class="chips"><b>Certifications asked</b><br>${chips(f.certs)}</div>` : ""}
    <p class="muted">Years asked: ${f.years_asked ?? "not stated"} · in your CV: ${f.years_have ?? "not found"}.
    Green is in your CV; red isn't. Use "I have this" only for skills you really have.</p>
    ${d?.keywords ? `<pre class="jd">${esc(d.keywords)}</pre>` : ""}`;
  $("j-fitbox").querySelectorAll("[data-skill]").forEach((b) => b.onclick = () => confirmSkill(b.dataset.skill));
  const flags = j.flags || [];
  $("j-flags").innerHTML = !d ? $("j-flags").innerHTML : flags.length
    ? flags.map((x) => `<div class="flag"><b>${esc(x.item)}</b> (${esc(x.kind)}): ${esc(x.why)} Remove it from the CV, or add it to your master CV if it's true.</div>`).join("")
    : '<p class="ok">Nothing in the tailored CV goes beyond your master CV.</p>';
  for (const b of ["j-save", "j-docx", "j-pdf", "j-mail", "j-applied"]) $(b).classList.toggle("hidden", !d);
  $("j-tailor").textContent = d ? "Tailor again" : "Tailor CV and drafts";
  for (const k of DRAFT_KEYS) $("d-" + k).value = d ? d[k] || "" : "";
  $("j-diff").innerHTML = (j.diff || []).map(([op, line]) => `<div class="${op}">${op === "new" ? "+ " : op === "gone" ? "− " : "  "}${esc(line)}</div>`).join("")
    || '<p class="muted">Tailor first to see what changes.</p>';
  $("d-to").innerHTML = (j.contacts || []).map((c) => `<option>${esc(c)}</option>`).join("") + '<option value="">(type the address in Mail)</option>';
  $("j-source").textContent = "Source: " + j.source;
  $("j-jd").textContent = j.jd;
  renderQuick();
}
let profileCache = {};
async function renderQuick() {
  profileCache = await getJSON("/api/profile");
  const rows = [["Full name", "full_name"], ["City", "city"], ["Email", "email"], ["Phone", "phone"], ["LinkedIn", "linkedin"],
    ["Notice period", "notice_period"], ["Current CTC", "current_ctc"], ["Expected CTC", "expected_ctc"],
    ["Open to relocate", "relocate"], ["Work mode", "work_mode"]];
  $("j-quick").innerHTML = rows.filter(([, k]) => profileCache[k]).map(([l, k]) =>
    `<div class="muted">${l}</div><div>${esc(profileCache[k])}</div><button data-val="${esc(profileCache[k])}">Copy</button>`).join("")
    || '<p class="muted">Fill in your Profile to get these.</p>';
  $("j-quick").querySelectorAll("[data-val]").forEach((b) => b.onclick = () => copyText(b.dataset.val));
}
async function confirmSkill(skill) {
  const detail = prompt(`Add "${skill}" to your master CV.\n\nOnly do this if it's true. Where did you use it? (optional, one line)`);
  if (detail === null) return;
  await getJSON("/api/cv/confirm-skill", {method: "POST", json: {skill, detail}});
  banner(`"${skill}" is now in your master CV. Tailor again to use it.`);
}
document.querySelectorAll("#j-tabs button").forEach((b) => b.onclick = () => {
  document.querySelectorAll("#j-tabs button").forEach((x) => x.classList.toggle("active", x === b));
  document.querySelectorAll(".tab").forEach((t) => t.classList.toggle("hidden", t.id !== "tab-" + b.dataset.tab));
});
async function busy(label, fn) {
  $("j-busy").textContent = label;
  document.querySelectorAll(".actions button").forEach((b) => b.disabled = true);
  try { await fn(); } catch (e) { banner(e.message, true); }
  finally { $("j-busy").textContent = ""; document.querySelectorAll(".actions button").forEach((b) => b.disabled = false); }
}
$("j-tailor").onclick = () => busy("Tailoring… this can take a minute.", async () => {
  if (current.drafts && !confirm("Tailor again? This replaces your edited drafts.")) return;
  current = await getJSON(`/api/jobs/${current.id}/tailor`, {method: "POST"}); renderJob();
  banner("Drafts ready. Review the CV, the email and anything listed under Check before sending.");
});
function drafts() { const o = {}; for (const k of DRAFT_KEYS) o[k] = $("d-" + k).value; return o; }
$("j-save").onclick = () => busy("Saving…", async () => {
  current = await getJSON("/api/jobs/" + current.id, {method: "PUT", json: {drafts: drafts(), status: current.status === "drafted" ? "reviewed" : current.status}});
  renderJob(); banner("Saved.");
});
$("j-status").onchange = () => busy("Saving…", async () => {
  current = await getJSON("/api/jobs/" + current.id, {method: "PUT", json: {status: $("j-status").value}}); renderJob();
});
async function download(fmt) {
  await getJSON("/api/jobs/" + current.id, {method: "PUT", json: {drafts: drafts()}});
  const r = await api(`/api/jobs/${current.id}/export?fmt=${fmt}`);
  const blob = await r.blob(); const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = (r.headers.get("Content-Disposition") || "").match(/filename="(.+)"/)?.[1] || `CV.${fmt}`;
  a.click();
  banner("Saved to " + (r.headers.get("X-Saved-To") || "your Documents/CVTailor folder") + ". Read it once before you attach it.");
}
$("j-docx").onclick = () => busy("Building Word file…", () => download("docx"));
$("j-pdf").onclick = () => busy("Building PDF…", () => download("pdf"));
$("j-mail").onclick = async () => {
  if ((current.flags || []).length && !confirm("Some items in the CV aren't in your master CV (see Check before sending). Open the email anyway?")) return;
  const to = $("d-to").value || "";
  const url = `mailto:${encodeURIComponent(to)}?subject=${encodeURIComponent($("d-email_subject").value)}&body=${encodeURIComponent($("d-email_body").value)}`;
  window.location.href = url;
  banner("Your Mail app has the draft. Attach the CV file, check it, and press Send there.");
};
$("j-applied").onclick = () => busy("Saving…", async () => {
  current = await getJSON("/api/jobs/" + current.id, {method: "PUT", json: {drafts: drafts(), status: "applied"}});
  renderJob(); banner("Marked as applied. Follow-up reminder: " + current.follow_up + ".");
});
$("j-delete").onclick = async () => {
  if (!confirm("Delete this job and its drafts from the app? Exported files stay in your Documents folder.")) return;
  await api("/api/jobs/" + current.id, {method: "DELETE"}); show("jobs");
};
async function copyText(t) { await navigator.clipboard.writeText(t); banner("Copied."); }
document.querySelectorAll("[data-copy]").forEach((b) => b.onclick = () => copyText($(b.dataset.copy).value));

// ---------- master CV ----------
async function loadCV() { $("cv-text").value = (await getJSON("/api/cv")).text; }
$("cv-upload").onclick = async () => {
  const f = $("cv-file").files[0]; if (!f) return banner("Pick your CV file first.", true);
  const fd = new FormData(); fd.append("file", f);
  try { $("cv-text").value = (await getJSON("/api/cv", {method: "POST", body: fd})).text; $("cv-status").textContent = "Imported and saved. Check the text below and fix anything the import missed."; }
  catch (e) { banner(e.message, true); }
};
$("cv-save").onclick = async () => {
  const fd = new FormData(); fd.append("text", $("cv-text").value);
  try { await api("/api/cv", {method: "POST", body: fd}); $("cv-status").textContent = "Saved."; } catch (e) { banner(e.message, true); }
};

// ---------- profile ----------
const PROFILE = [["full_name", "Full name"], ["city", "City (shown on CV)"], ["email", "Email for applications"], ["phone", "Phone"],
  ["linkedin", "LinkedIn URL"], ["github", "GitHub URL"], ["portfolio", "Portfolio / website"], ["address", "Address (forms only)"],
  ["dob", "Date of birth (forms only)"], ["notice_period", "Notice period"], ["current_ctc", "Current CTC"], ["expected_ctc", "Expected CTC"],
  ["relocate", "Open to relocate?"], ["work_mode", "Preferred work mode"], ["aadhaar_last4", "Aadhaar, last 4 digits only (optional)"],
  ["pan_last4", "PAN, last 4 characters only (optional)"], ["gmail", "Gmail for sending (used in phase 2)"]];
$("profile-form").innerHTML = PROFILE.map(([k, l]) => `<label>${l}<input id="p-${k}" ${k.endsWith("last4") ? 'maxlength="4"' : ""}></label>`).join("");
async function loadProfile() { const p = await getJSON("/api/profile"); for (const [k] of PROFILE) $("p-" + k).value = p[k] || ""; }
$("profile-save").onclick = async () => {
  const body = {}; for (const [k] of PROFILE) body[k] = $("p-" + k).value;
  try { await getJSON("/api/profile", {method: "PUT", json: body}); $("profile-status").textContent = "Saved, encrypted on this Mac."; } catch (e) { banner(e.message, true); }
};

// ---------- settings ----------
async function loadSettings() {
  const st = await getJSON("/api/status");
  document.querySelectorAll("[name=backend]").forEach((r) => r.checked = r.value === st.settings.backend);
  $("s-claude_model").value = st.settings.claude_model; $("s-ollama_model").value = st.settings.ollama_model;
  $("status-box").innerHTML = `
    <p>Claude Code: ${st.claude ? '<span class="ok">installed</span>' : '<b class="danger">not found</b>. Install it, then run <code>claude</code> once in Terminal to sign in with your Claude account.'}</p>
    <p>Screenshot reading: ${st.ocr === "vision" ? '<span class="ok">Apple on-device text recognition</span>' : st.ocr ? esc(st.ocr) : '<b class="danger">not installed</b> (run ./setup.sh again)'}</p>
    <p class="muted">Encrypted data: ${esc(st.vault)}<br>Exported CVs: ${esc(st.exports)}</p>`;
}
$("settings-save").onclick = async () => {
  const backend = document.querySelector("[name=backend]:checked")?.value;
  try { await getJSON("/api/settings", {method: "PUT", json: {backend, claude_model: $("s-claude_model").value, ollama_model: $("s-ollama_model").value}});
    $("settings-status").textContent = "Saved."; } catch (e) { banner(e.message, true); }
};

show("jobs");
