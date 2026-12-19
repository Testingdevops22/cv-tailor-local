#!/bin/bash
# One-time setup on your Mac. Run from this folder:  ./setup.sh
set -e
cd "$(dirname "$0")"
if ! command -v python3 >/dev/null; then echo "Python 3 is needed. Install it from python.org or with: brew install python"; exit 1; fi
python3 -m venv .venv
./.venv/bin/pip install --upgrade pip -q
./.venv/bin/pip install -r requirements.txt -q
echo
if command -v claude >/dev/null; then
  echo "✓ Claude Code found. If you haven't yet, run 'claude' once in Terminal to sign in with your Claude account."
else
  echo "! Claude Code not found. Install it (see README), then run 'claude' once to sign in."
fi
echo "✓ Setup done. Start the app with ./run.sh"
