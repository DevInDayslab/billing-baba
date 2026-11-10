#!/usr/bin/env python3
"""Merge integration-related vars from linked Railway service into apps/api/.env."""

from __future__ import annotations

import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENV_FILE = ROOT / ".env"

KEYS = [
    "INTEGRATION_SECRET_ENCRYPTION_KEY",
    "INTEGRATION_PLATFORM_SECRET",
    "NAZDIKWALA_API_BASE_URL",
    # Legacy (pull until Railway vars are renamed)
    "NAZDIKWALA_INTEGRATION_PLATFORM_SECRET",
]

def railway_vars() -> dict[str, str]:
    result = subprocess.run(
        ["railway", "variables", "--json"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    data = json.loads(result.stdout)
    out: dict[str, str] = {}
    for k in KEYS:
        v = data.get(k)
        if v:
            out[k] = str(v)
    # Map legacy → new in local .env when new name absent
    if "INTEGRATION_PLATFORM_SECRET" not in out:
        legacy = data.get("NAZDIKWALA_INTEGRATION_PLATFORM_SECRET")
        if legacy:
            out["INTEGRATION_PLATFORM_SECRET"] = str(legacy)
    return out

def read_env() -> str:
    if ENV_FILE.exists():
        return ENV_FILE.read_text()
    return ""

def upsert_env(content: str, key: str, value: str) -> str:
    line = f"{key}={value}"
    pattern = re.compile(rf"^{re.escape(key)}=.*$", re.MULTILINE)
    if pattern.search(content):
        return pattern.sub(line, content)
    if content and not content.endswith("\n"):
        content += "\n"
    return content + line + "\n"

def main() -> None:
    vars_map = railway_vars()
    if not vars_map:
        raise SystemExit("No integration variables returned from Railway (is billing-baba-api linked?)")
    content = read_env()
    for key, value in sorted(vars_map.items()):
        if key == "NAZDIKWALA_INTEGRATION_PLATFORM_SECRET":
            continue
        content = upsert_env(content, key, value)
    ENV_FILE.write_text(content)
    print(f"Updated {ENV_FILE} ({len(vars_map)} keys, values not printed)")

if __name__ == "__main__":
    main()
