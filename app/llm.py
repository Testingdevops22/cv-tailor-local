"""Where the AI writing runs.

claude : Claude Code on your Mac (`claude -p`), signed in with your Claude subscription. No API key.
         Only the redacted CV text and the job post are sent, for that one request.
ollama : a local model through Ollama (http://127.0.0.1:11434). Nothing leaves the Mac.
off    : no AI. You still get the fit score and keyword lists.
"""
from __future__ import annotations

import json
import shutil
import subprocess

import httpx


class LLMError(RuntimeError):
    pass


def claude_available() -> bool:
    return shutil.which("claude") is not None


def ask_claude(system: str, user: str, model: str = "sonnet", timeout: int = 300) -> str:
    if not claude_available():
        raise LLMError("Claude Code is not installed. Install it, run `claude` once to sign in with your Claude account, then try again.")
    # No tools, no MCP servers, and no session saved to disk: one text answer, nothing kept by Claude Code.
    cmd = ["claude", "-p", "--model", model, "--system-prompt", system, "--output-format", "json", "--tools", "",
           "--strict-mcp-config", "--no-session-persistence"]
    try:
        proc = subprocess.run(cmd, input=user, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired as e:
        raise LLMError("Claude Code took too long to answer. Try again.") from e
    if proc.returncode != 0 and not proc.stdout.strip():
        raise LLMError(f"Claude Code failed: {proc.stderr.strip()[:400] or proc.returncode}")
    try:
        data = json.loads(proc.stdout)
    except json.JSONDecodeError:
        return proc.stdout
    if data.get("is_error"):
        raise LLMError(f"Claude Code error: {str(data.get('result'))[:400]}")
    return str(data.get("result", ""))


def ask_ollama(system: str, user: str, model: str = "llama3.1:8b", timeout: int = 600) -> str:
    try:
        r = httpx.post("http://127.0.0.1:11434/api/chat", timeout=timeout, json={
            "model": model, "stream": False, "options": {"temperature": 0.3},
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]})
    except httpx.HTTPError as e:
        raise LLMError("Ollama isn't running. Start the Ollama app, or switch the AI engine in Settings.") from e
    if r.status_code != 200:
        raise LLMError(f"Ollama error {r.status_code}: {r.text[:300]}")
    return r.json().get("message", {}).get("content", "")


def ask(settings: dict, system: str, user: str) -> str:
    backend = settings.get("backend", "claude")
    if backend == "claude":
        return ask_claude(system, user, settings.get("claude_model") or "sonnet")
    if backend == "ollama":
        return ask_ollama(system, user, settings.get("ollama_model") or "llama3.1:8b")
    raise LLMError("The AI engine is switched off in Settings, so only the fit score is available.")
