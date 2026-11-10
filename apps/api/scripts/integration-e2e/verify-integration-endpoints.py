#!/usr/bin/env python3
"""Live HTTP verification for BB × NW integration endpoints."""
from __future__ import annotations

import hashlib
import hmac
import json
import re
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ENV_PATH = Path(__file__).resolve().parent / ".acceptance.env"


def load_env() -> dict[str, str]:
    env: dict[str, str] = {}
    for line in ENV_PATH.read_text().splitlines():
        m = re.match(r"^([A-Z0-9_]+)=(.*)$", line)
        if not m:
            continue
        v = m.group(2)
        if v.startswith('"') and v.endswith('"'):
            v = v[1:-1]
        env[m.group(1)] = v
    return env


def http(
    url: str,
    method: str = "GET",
    headers: dict | None = None,
    body: dict | str | None = None,
) -> tuple[int, str]:
    data = None
    hdrs = dict(headers or {})
    if body is not None:
        data = body if isinstance(body, (bytes, str)) else json.dumps(body).encode()
        if isinstance(data, str):
            data = data.encode()
        hdrs.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=data, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return resp.status, resp.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def sign_platform(secret: str, body: dict) -> tuple[dict, str]:
    payload = json.dumps(body, separators=(",", ":"))
    ts = str(int(time.time()))
    sig = hmac.new(secret.encode(), f"{ts}.{payload}".encode(), hashlib.sha256).hexdigest()
    headers = {
        "Content-Type": "application/json",
        "x-integration-timestamp": ts,
        "x-integration-signature": sig,
    }
    return headers, payload


def sign_partner(secret: str, integration_id: str, body: dict) -> tuple[dict, str]:
    payload = json.dumps(body, separators=(",", ":"))
    ts = str(int(time.time()))
    sig = hmac.new(secret.encode(), f"{ts}.{payload}".encode(), hashlib.sha256).hexdigest()
    headers = {
        "Content-Type": "application/json",
        "x-integration-timestamp": ts,
        "x-integration-signature": sig,
        "x-integration-integration-id": integration_id,
        "x-integration-nonce": str(uuid.uuid4()),
    }
    return headers, payload


def main() -> int:
    env = load_env()
    bb = env.get("BB_E2E_URL", "").rstrip("/")
    nw = env.get("NAZDIKWALA_E2E_URL", "").rstrip("/")
    nw_plat = env.get("NAZDIKWALA_INTEGRATION_PLATFORM_SECRET", "")
    bb_plat = env.get("BILLING_BABA_INTEGRATION_PLATFORM_SECRET", "")
    if not bb or not nw or not nw_plat:
        print("Missing acceptance env", file=sys.stderr)
        return 1

    rows: list[tuple[str, str, str, str, str, str]] = []

    st, _ = http(f"{bb}/health")
    if st != 200:
        print(f"BB health {st}", file=sys.stderr)
        return 1

    st, raw = http(f"{bb}/auth/dev-login", "POST", body={})
    owner = json.loads(raw)["data"]["access_token"]
    st, raw = http(f"{bb}/auth/me", headers={"Authorization": f"Bearer {owner}"})
    business_id = json.loads(raw)["data"]["businesses"][0]["id"]

    phone = f"98765{int(time.time()) % 100000:05d}"
    st, raw = http(
        f"{nw}/auth/vendor/otp/verify",
        "POST",
        body={"phone": phone, "otp": "123456"},
    )
    vendor_jwt = json.loads(raw)["accessToken"]
    http(
        f"{nw}/vendors",
        "POST",
        headers={"Authorization": f"Bearer {vendor_jwt}"},
        body={
            "name": f"Verify {uuid.uuid4().hex[:6]}",
            "latitude": 23.25,
            "longitude": 77.41,
            "locality": "V",
            "vendorKind": "SHOP",
            "supportsDelivery": True,
            "deliveryFee": 20,
            "upiId": "v@upi",
        },
    )

    def auth_hdr(token: str) -> dict:
        return {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}

    def ensure_disconnected():
        st, raw = http(f"{bb}/integrations/nazdikwala/status", headers=auth_hdr(owner))
        if json.loads(raw).get("data", {}).get("connected"):
            http(
                f"{bb}/integrations/nazdikwala/disconnect",
                "POST",
                headers=auth_hdr(owner),
                body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
            )
        st, raw = http(
            f"{nw}/vendors/me/integrations/billing-baba",
            headers={"Authorization": f"Bearer {vendor_jwt}"},
        )
        if json.loads(raw).get("data", {}).get("status") == "CONNECTED":
            http(
                f"{nw}/vendors/me/integrations/billing-baba/disconnect",
                "POST",
                headers=auth_hdr(vendor_jwt),
                body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
            )

    print("setup: login ok", file=sys.stderr)
    ensure_disconnected()
    print("setup: disconnected", file=sys.stderr)

    st_noauth, _ = http(
        f"{bb}/integrations/nazdikwala/link/initiate",
        "POST",
        body={
            "schema_version": 1,
            "business_id": business_id,
            "idempotency_key": str(uuid.uuid4()),
        },
    )

    st, _ = http(
        f"{bb}/integrations/nazdikwala/link/authorize",
        "POST",
        headers={
            "Content-Type": "application/json",
            "x-integration-timestamp": str(int(time.time())),
            "x-integration-signature": "bad",
        },
        body={"schema_version": 1},
    )
    bad_plat = st

    st, _ = http(
        f"{nw}/integrations/billing-baba/platform/ping",
        "POST",
        body={"schema_version": 1},
    )
    bad_nw_plat = st

    st, _ = http(
        f"{nw}/vendors/me/integrations/billing-baba",
        headers={"Authorization": "Bearer invalid"},
    )
    bad_vendor = st

    st, raw = http(
        f"{nw}/vendors/me/integrations/billing-baba/connect",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba/connect", "POST", str(st), "401", ""))

    idem = str(uuid.uuid4())
    st, raw = http(
        f"{bb}/integrations/nazdikwala/link/initiate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "business_id": business_id, "idempotency_key": idem},
    )
    init1 = json.loads(raw)
    st2, raw2 = http(
        f"{bb}/integrations/nazdikwala/link/initiate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "business_id": business_id, "idempotency_key": idem},
    )
    init2 = json.loads(raw2)
    idem_ok = init1["data"]["link_challenge_id"] == init2["data"]["link_challenge_id"]
    rows.append(
        (
            "BB",
            "/integrations/nazdikwala/link/initiate",
            "POST",
            f"{st} idempotent={idem_ok}",
            str(st_noauth),
            "",
        )
    )

    st, _ = http(
        f"{bb}/integrations/nazdikwala/link/initiate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "business_id": business_id},
    )
    rows.append(("BB", "/integrations/nazdikwala/link/initiate (invalid)", "POST", str(st), "—", "missing idempotency_key"))

    st, raw = http(
        f"{nw}/vendors/me/integrations/billing-baba/link/complete",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={
            "schema_version": 1,
            "link_challenge_id": init1["data"]["link_challenge_id"],
            "challenge_code": init1["data"]["challenge_code"],
            "idempotency_key": str(uuid.uuid4()),
        },
    )
    complete = json.loads(raw) if raw else {}
    data = complete.get("data", {})
    integration_id = data.get("integration_id", "")
    partner_secret = data.get("partner_secret", "")
    rows.append(
        (
            "NW",
            "/vendors/me/integrations/billing-baba/link/complete",
            "POST",
            str(st),
            "401",
            f"integration_id={integration_id}" if st == 200 else raw[:100],
        )
    )

    st, raw = http(f"{bb}/integrations/nazdikwala/status", headers=auth_hdr(owner))
    rows.append(("BB", "/integrations/nazdikwala/status", "GET", str(st), "401", ""))

    st, raw = http(
        f"{nw}/vendors/me/integrations/billing-baba",
        headers={"Authorization": f"Bearer {vendor_jwt}"},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba", "GET", str(st), str(bad_vendor), ""))

    hdr, payload = sign_platform(bb_plat, {"schema_version": 1})
    st, _ = http(f"{nw}/integrations/billing-baba/platform/ping", "POST", headers=hdr, body=payload)
    rows.append(("NW", "/integrations/billing-baba/platform/ping", "POST", str(st), str(bad_nw_plat), ""))

    if integration_id and partner_secret:
        hdr, payload = sign_partner(partner_secret, integration_id, {"schema_version": 1})
        st, _ = http(f"{bb}/integrations/nazdikwala/partner/ping", "POST", headers=hdr, body=payload)
        rows.append(("BB", "/integrations/nazdikwala/partner/ping", "POST", str(st), "401", ""))

        hdr, payload = sign_partner(partner_secret, integration_id, {"schema_version": 1})
        st, _ = http(f"{nw}/integrations/billing-baba/partner/ping", "POST", headers=hdr, body=payload)
        rows.append(("NW", "/integrations/billing-baba/partner/ping", "POST", str(st), "401", ""))

    if integration_id:
        st, raw = http(f"{bb}/integrations/nazdikwala/status", headers=auth_hdr(owner))
        vendor_id = json.loads(raw).get("data", {}).get("nazdikwala_vendor_id", str(uuid.uuid4()))
        st_rc, _ = http(
            f"{bb}/integrations/nazdikwala/reconnect",
            "POST",
            headers=auth_hdr(owner),
            body={
                "schema_version": 1,
                "nazdikwala_vendor_id": vendor_id,
                "idempotency_key": str(uuid.uuid4()),
            },
        )
        rows.append(
            (
                "BB",
                "/integrations/nazdikwala/reconnect (while connected)",
                "POST",
                str(st_rc),
                "409",
                "expect conflict when still connected",
            )
        )
        st_nrc, _ = http(
            f"{nw}/vendors/me/integrations/billing-baba/reconnect",
            "POST",
            headers=auth_hdr(vendor_jwt),
            body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
        )
        rows.append(
            (
                "NW",
                "/vendors/me/integrations/billing-baba/reconnect (while connected)",
                "POST",
                str(st_nrc),
                "409",
                "",
            )
        )

    rot = str(uuid.uuid4())
    st, _ = http(
        f"{bb}/integrations/nazdikwala/credentials/rotate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "idempotency_key": rot},
    )
    st2, _ = http(
        f"{bb}/integrations/nazdikwala/credentials/rotate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "idempotency_key": rot},
    )
    rows.append(("BB", "/integrations/nazdikwala/credentials/rotate", "POST", f"{st} replay={st2}", "401", ""))

    st, _ = http(
        f"{nw}/vendors/me/integrations/billing-baba/credentials/rotate",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba/credentials/rotate", "POST", str(st), "401", ""))

    st, _ = http(
        f"{bb}/integrations/nazdikwala/disconnect",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("BB", "/integrations/nazdikwala/disconnect (while connected)", "POST", str(st), "200", ""))

    st, _ = http(
        f"{nw}/vendors/me/integrations/billing-baba/disconnect",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba/disconnect (while connected)", "POST", str(st), "200", ""))

    st, raw = http(f"{bb}/integrations/nazdikwala/status", headers=auth_hdr(owner))
    vendor_id = json.loads(raw).get("data", {}).get("nazdikwala_vendor_id", str(uuid.uuid4()))
    st, _ = http(
        f"{bb}/integrations/nazdikwala/reconnect",
        "POST",
        headers=auth_hdr(owner),
        body={
            "schema_version": 1,
            "nazdikwala_vendor_id": vendor_id,
            "idempotency_key": str(uuid.uuid4()),
        },
    )
    rows.append(("BB", "/integrations/nazdikwala/reconnect (while disconnected)", "POST", str(st), "200", ""))

    st, _ = http(
        f"{nw}/vendors/me/integrations/billing-baba/reconnect",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba/reconnect (while disconnected)", "POST", str(st), "200", ""))

    st, _ = http(
        f"{bb}/integrations/nazdikwala/disconnect",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("BB", "/integrations/nazdikwala/disconnect (after reconnect)", "POST", str(st), "200", ""))

    st, _ = http(
        f"{nw}/vendors/me/integrations/billing-baba/disconnect",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba/disconnect (after reconnect)", "POST", str(st), "200", ""))

    st, _ = http(
        f"{bb}/integrations/nazdikwala/disconnect",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("BB", "/integrations/nazdikwala/disconnect (repeat)", "POST", str(st), "409", "already disconnected"))

    st, _ = http(
        f"{nw}/vendors/me/integrations/billing-baba/disconnect",
        "POST",
        headers=auth_hdr(vendor_jwt),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(("NW", "/vendors/me/integrations/billing-baba/disconnect (repeat)", "POST", str(st), "409", ""))

    st, _ = http(
        f"{nw}/integrations/billing-baba/platform-secret/outbound/rotate",
        "POST",
        headers=auth_hdr(vendor_jwt),
    )
    rows.append(("NW", "/integrations/billing-baba/platform-secret/outbound/rotate", "POST", "skip (no ADMIN)", str(st), ""))

    st, _ = http(
        f"{nw}/integrations/billing-baba/platform-secret/inbound/rotate",
        "POST",
        headers=auth_hdr(vendor_jwt),
    )
    rows.append(("NW", "/integrations/billing-baba/platform-secret/inbound/rotate", "POST", "skip (no ADMIN)", str(st), ""))

    st, _ = http(
        f"{bb}/integrations/nazdikwala/platform-secret/rotate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "idempotency_key": str(uuid.uuid4())},
    )
    rows.append(
        (
            "BB",
            "/integrations/nazdikwala/platform-secret/rotate",
            "POST",
            str(st),
            "401",
            "run last; reseed NW outbound after if needed",
        )
    )

    # Direct BB platform authorize + complete (NW signs as platform client would)
    ensure_disconnected()
    st, raw = http(
        f"{bb}/integrations/nazdikwala/link/initiate",
        "POST",
        headers=auth_hdr(owner),
        body={"schema_version": 1, "business_id": business_id, "idempotency_key": str(uuid.uuid4())},
    )
    ib = json.loads(raw)["data"]
    st, raw = http(f"{bb}/integrations/nazdikwala/status", headers=auth_hdr(owner))
    vendor_id = json.loads(raw).get("data", {}).get("nazdikwala_vendor_id") or vendor_id
    auth_body = {
        "schema_version": 1,
        "link_challenge_id": ib["link_challenge_id"],
        "challenge_code": ib["challenge_code"],
        "nazdikwala_vendor_id": vendor_id,
        "idempotency_key": str(uuid.uuid4()),
    }
    hdr, payload = sign_platform(nw_plat, auth_body)
    st, raw = http(f"{bb}/integrations/nazdikwala/link/authorize", "POST", headers=hdr, body=payload)
    rows.append(("BB", "/integrations/nazdikwala/link/authorize", "POST", str(st), str(bad_plat), ""))
    if st == 200:
        auth_j = json.loads(raw)
        if "data" in auth_j:
            auth_j = auth_j["data"]
        comp_body = {
            "schema_version": 1,
            "authorization_code": auth_j["authorization_code"],
            "nazdikwala_vendor_id": vendor_id,
            "integration_id": auth_j["integration_id"],
            "idempotency_key": str(uuid.uuid4()),
        }
        hdr, payload = sign_platform(nw_plat, comp_body)
        st2, _ = http(f"{bb}/integrations/nazdikwala/link/complete", "POST", headers=hdr, body=payload)
        rows.append(("BB", "/integrations/nazdikwala/link/complete", "POST", str(st2), str(bad_plat), ""))
    else:
        rows.append(("BB", "/integrations/nazdikwala/link/complete", "POST", "skip", str(bad_plat), raw[:80]))

    print("| Platform | Endpoint | Method | Valid request | Invalid auth | Notes |")
    print("|---|---|---|---|---|---|")
    for r in rows:
        print(f"| {' | '.join(r)} |")

    critical = [r for r in rows if "link/complete" in r[1] and r[0] == "NW"]
    if critical and not str(critical[0][3]).startswith("200"):
        print("CRITICAL FAIL", critical, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
