"""Encrypted local store for your profile, master CV, jobs and settings.

Everything lives in one file, vault.enc, encrypted with a key kept in the macOS Keychain
(through the `keyring` library). Without the key the file is unreadable.
Nothing here is ever sent anywhere.
"""
from __future__ import annotations

import json
import os
import threading
from pathlib import Path

from cryptography.fernet import Fernet

SERVICE = "cv-tailor-local"
ACCOUNT = "vault-key"


def home() -> Path:
    """Where the vault lives: $CVT_HOME, else ~/Library/Application Support/CVTailor on a Mac, else ~/.cvtailor."""
    if os.environ.get("CVT_HOME"):
        p = Path(os.environ["CVT_HOME"]).expanduser()
    elif (Path.home() / "Library" / "Application Support").exists():
        p = Path.home() / "Library" / "Application Support" / "CVTailor"
    else:
        p = Path.home() / ".cvtailor"
    p.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(p, 0o700)
    except OSError:
        pass
    return p


def _key() -> bytes:
    """The vault key from the Keychain, created on first run.
    CVT_KEY_FILE (tests, or a machine without a keychain) keeps it in a file instead."""
    key_file = os.environ.get("CVT_KEY_FILE")
    if key_file:
        kp = Path(key_file).expanduser()
        if not kp.exists():
            kp.write_bytes(Fernet.generate_key())
            os.chmod(kp, 0o600)
        return kp.read_bytes().strip()
    import keyring  # macOS: stored in your login keychain as "cv-tailor-local"
    k = keyring.get_password(SERVICE, ACCOUNT)
    if not k:
        k = Fernet.generate_key().decode()
        keyring.set_password(SERVICE, ACCOUNT, k)
    return k.encode()


EMPTY = {"profile": {}, "master_cv": "", "jobs": {}, "settings": {"backend": "claude", "claude_model": "sonnet",
                                                                     "ollama_model": "llama3.1:8b"}}


class Vault:
    def __init__(self, path: Path | None = None):
        self.path = path or home() / "vault.enc"
        self.f = Fernet(_key())
        self.lock = threading.RLock()
        self.data = self._load()

    def _load(self) -> dict:
        if not self.path.exists():
            return json.loads(json.dumps(EMPTY))
        data = json.loads(self.f.decrypt(self.path.read_bytes()))
        for k, v in EMPTY.items():
            data.setdefault(k, json.loads(json.dumps(v)))
        for k, v in EMPTY["settings"].items():
            data["settings"].setdefault(k, v)
        return data

    def save(self) -> None:
        with self.lock:
            tmp = self.path.with_suffix(".tmp")
            tmp.write_bytes(self.f.encrypt(json.dumps(self.data, ensure_ascii=False).encode()))
            os.chmod(tmp, 0o600)
            tmp.replace(self.path)
