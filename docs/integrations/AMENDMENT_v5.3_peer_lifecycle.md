# Amendment v5.3 — peer disconnect/reconnect (DEFERRED)

**Status:** Not approved. **Do not implement** until explicitly accepted.

## Problem

Billing Baba and Nazdikwala store integration lifecycle state in independent databases. Frozen contract v2026-11-09.5.2 defines JWT-only `disconnect` and `reconnect` on each side. A vendor action on Nazdikwala alone does not revoke or reissue credentials on Billing Baba (and vice versa), which can cause split brain.

## Proposed amendment (draft)

- Optional peer-authenticated variants of disconnect/reconnect using Partner-HMAC (or Platform-HMAC) so the initiating backend can notify the counterpart.
- Normative error codes and idempotency scopes aligned with BB-INT-011 / SYNC-070.

## Current operator expectation (until v5.3)

- Credential changes that affect Billing Baba Partner-HMAC verification must be initiated with a Billing Baba JWT (`disconnect`, `reconnect`, `credentials/rotate`).
- Nazdikwala JWT routes update Nazdikwala state only; `GET` status may show `link_health: degraded` when probes fail.

## Acceptance impact

Initial link acceptance does **not** require v5.3. Bilateral disconnect/reconnect parity is out of scope until this amendment is approved.
