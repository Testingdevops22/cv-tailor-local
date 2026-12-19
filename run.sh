#!/bin/bash
# Starts CV Tailor at http://127.0.0.1:8765 and opens your browser. Press Ctrl+C to stop.
cd "$(dirname "$0")"
[ -x .venv/bin/python ] || { echo "Run ./setup.sh first."; exit 1; }
exec ./.venv/bin/python run.py
