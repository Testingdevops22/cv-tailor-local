import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))


@pytest.fixture()
def env(tmp_path, monkeypatch):
    monkeypatch.setenv("CVT_HOME", str(tmp_path / "home"))
    monkeypatch.setenv("CVT_KEY_FILE", str(tmp_path / "key"))
    monkeypatch.setenv("CVT_EXPORTS", str(tmp_path / "exports"))
    return tmp_path
