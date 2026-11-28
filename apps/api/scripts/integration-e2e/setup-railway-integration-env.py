#!/usr/bin/env python3
"""Idempotent production integration env on Railway (BB api + Nazdikwala backend).

Does not print secret values. Sets cross-service API URLs and optional missing keys.
"""

from __future__ import annotations

import base64
import json
import secrets
import subprocess
import sys
from pathlib import Path

BB_API_DIR = Path(__file__).resolve().parents[2]
NW_BACKEND_DIR = BB_API_DIR.parents[2] / "nazdikwala" / "backend"

BB_PUBLIC_API = "https://billing-baba-production-6b5e.up.railway.app/api/v1"
NW_PUBLIC_API = "https://backend-production-55e64.up.railway.app/v1"


def railway_json(cwd: Path) -> dict[str, str]:
    result = subprocess.run(
        ["railway", "variables", "--json"],
        cwd=cwd,
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(result.stdout)


def railway_set(cwd: Path, key: str, value: str) -> None:
    subprocess.run(
        ["railway", "variables", "set", f"{key}={value}"],
        cwd=cwd,
        capture_output=True,
        text=True,
        check=True,
    )


def fingerprint(value: str | None) -> str:
    if not value:
        return "MISSING"
    import hashlib

    return hashlib.sha256(value.encode()).hexdigest()[:20]


def main() -> int:
    if not NW_BACKEND_DIR.is_dir():
        print(f"Nazdikwala backend not found at {NW_BACKEND_DIR}", file=sys.stderr)
        return 1

    bb = railway_json(BB_API_DIR)
    nw = railway_json(NW_BACKEND_DIR)

    print("Before:")
    print(f"  BB NAZDIKWALA_API_BASE_URL={bb.get('NAZDIKWALA_API_BASE_URL', 'MISSING')}")
    print(f"  NW BILLING_BABA_API_BASE_URL={nw.get('BILLING_BABA_API_BASE_URL', 'MISSING')}")
    print(f"  NW BILLING_BABA_API={nw.get('BILLING_BABA_API', 'MISSING')}")
    print(
        "  INTEGRATION_PLATFORM_SECRET match:",
        fingerprint(bb.get("INTEGRATION_PLATFORM_SECRET"))
        == fingerprint(nw.get("INTEGRATION_PLATFORM_SECRET")),
    )

    railway_set(BB_API_DIR, "NAZDIKWALA_API_BASE_URL", NW_PUBLIC_API)
    railway_set(NW_BACKEND_DIR, "BILLING_BABA_API_BASE_URL", BB_PUBLIC_API)
    railway_set(NW_BACKEND_DIR, "BILLING_BABA_API", BB_PUBLIC_API)

    if not nw.get("INTEGRATION_CREDENTIALS_KEY", "").strip():
        creds_key = base64.b64encode(secrets.token_bytes(32)).decode()
        railway_set(NW_BACKEND_DIR, "INTEGRATION_CREDENTIALS_KEY", creds_key)
        print("  Set NW INTEGRATION_CREDENTIALS_KEY (new 32-byte key)")
    else:
        print("  NW INTEGRATION_CREDENTIALS_KEY already set (unchanged)")

    plat_bb = bb.get("INTEGRATION_PLATFORM_SECRET") or bb.get(
        "NAZDIKWALA_INTEGRATION_PLATFORM_SECRET"
    )
    plat_nw = nw.get("INTEGRATION_PLATFORM_SECRET") or nw.get(
        "BILLING_BABA_INTEGRATION_PLATFORM_SECRET"
    )
    if plat_bb and plat_nw and fingerprint(plat_bb) != fingerprint(plat_nw):
        print(
            "ERROR: INTEGRATION_PLATFORM_SECRET differs between services. "
            "Set the same value manually on both Railway services.",
            file=sys.stderr,
        )
        return 2

    print("After URLs:")
    print(f"  BB → NW: {NW_PUBLIC_API}")
    print(f"  NW → BB: {BB_PUBLIC_API}")
    print("Done. Redeploy both services if they were already running.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
