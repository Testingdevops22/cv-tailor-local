"""Starts CV Tailor and opens it in your browser."""
import os
import threading
import webbrowser

import uvicorn

from app.main import create_app

PORT = int(os.environ.get("CVT_PORT", "8765"))

if __name__ == "__main__":
    threading.Timer(1.2, lambda: webbrowser.open(f"http://127.0.0.1:{PORT}")).start()
    uvicorn.run(create_app(port=PORT), host="127.0.0.1", port=PORT, log_level="warning")
