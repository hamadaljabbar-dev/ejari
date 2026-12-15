"""Use the configured browser or discover a local Chrome-compatible executable."""
import os
import shutil

CHROME = os.environ.get("CHROME") or shutil.which("google-chrome") or shutil.which("chromium") or None
