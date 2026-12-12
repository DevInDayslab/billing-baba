# Company passcode and support requests

Date: 2026-12-12
Status: waiting for approval

## Intent

A company's 4-digit passcode is set per device today, so signing in on a new device bypasses it. Make it belong to the company: whoever opens that company, on any device, is asked for the same passcode. Someone who cannot get past it can contact support with a few details to verify who they are, and our team takes it from there through the admin panel.

This reverses the device-only decision of 2026-11-26 (`docs/09-decisions.md`, "App-wide passcode").

## Goals

- One passcode per company, the same for every user and device.
- Both protections (app lock, and ask before editing or deleting a transaction) are company-wide and share that passcode.
- Unlocking works offline.
- A locked-out user can send a request that appears in the admin panel.

## Non-goals

- Protecting data against a technically skilled person who already has a signed-in device. This is a screen lock: a cached hash of a 4-digit PIN can be brute-forced.
- A chat or ticket thread inside the app. After the request arrives, the admin contacts the person however they like.
- Help for people who cannot sign in at all (phone or OTP problems). The existing support phone and email cover that.

## Who can do what

| Action | Owner / secondary admin | Other members | Billing Baba admin |
|---|---|---|---|
| Unlock | Yes | Yes | No |
| Set, change, turn on or off | Yes | No | No |
| Reset a forgotten passcode with an OTP to their own phone | Yes | No | No |
| Send a support request | Yes | Yes | n/a |
| Remove a company's passcode | No | No | Yes, with permission |

The server enforces this. Hiding buttons in the app is not enough.

## Behaviour

### Passcode

- Setting, changing, resetting and switching protections need internet.
- An OTP reset is accepted only if the server has verified the OTP, the same way account deletion does.
- Devices keep a copy of the passcode hash and switches in secure storage and check against it offline.
- A device refreshes its copy when a company is opened, when the app returns to the foreground, and with each sync. A change reaches an offline device when it next connects.
- Before opening a company, or running a company-list action on it, the device fetches the current state. If that fails, it uses its cached copy.
- The existing rule of 5 wrong attempts then a 30-second wait stays.

### Moving from device passcodes

- Until a company passcode is set, existing device passcodes keep working as they do now. Members other than the owner and secondary admins cannot create new ones.
- An owner or secondary admin with a device passcode is prompted to set the company passcode.
- Once a company passcode exists, it replaces device passcodes on each device at its next refresh.
- Turning the company passcode off (or an admin removing it) leaves no passcode. Old device passcodes do not come back.
- Older app versions know nothing about the company passcode. It applies only on updated apps.

### "Contact support" (app)

- A "Contact support" link on the lock screen and on every passcode prompt, including for device passcodes that are still in use. The wording never says "report" or "admin".
- It opens a short form:

| Field | Required |
|---|---|
| Phone number to call back (pre-filled with the account's) | Yes |
| What is the problem? | Yes |
| Company owner's registered mobile number | No |
| Company GSTIN, if GST registered | No |
| Business pincode | No |
| Number of the latest sales invoice | No |

- The request also carries the company, the signed-in person, their role and device.
- On success: "Sent. Our support team will contact you on <phone>."
- One open request per person per company. Sending again updates it.
- Offline or on failure: show the support phone and email already used in the app.

### Support requests (admin panel)

- New "Support requests" page: newest first, filtered by status (Open, In progress, Resolved), with an open count in the navigation.
- Each request shows company name, requester name, phone and role, owner name and phone, the problem, device and date.
- **Identity check:** each verification answer is shown as typed, marked Matches, Does not match or Not answered. The server compares them with its records, so the panel never shows the company's GSTIN or invoices. The latest invoice number is compared with what has synced, so a mismatch there can be innocent.
- The marks help the admin decide; they are not proof, since staff may know these details. The removal dialog reminds the admin to confirm with the owner on their registered number first.
- The admin can change status, add internal notes, and call or WhatsApp the person.
- "Remove company passcode": asks for confirmation and a reason, turns both protections off, and is written to the audit log. The owner can then set a new one. Admins never see or choose a passcode.
- New permissions `support.view` and `support.manage` (manage covers status, notes and removal). The built-in `support` role and `super_admin` get both.

## Approaches

| Approach | Trade-off |
|---|---|
| **A. The server holds the hash in its own table with its own endpoints; devices cache it** (chosen) | Server can enforce who changes it and an admin can remove it. Works offline. Needs a small refresh path of its own. |
| B. Put the hash in the synced business settings | Reuses sync, but role rules and admin removal are harder to enforce, and the hash ends up in the local database and backups. |
| C. Check the passcode only on the server | Nothing to cache, but the app could not be unlocked offline. |

The choice of A is the designer's call.

## Shape of the build

- **API:** new migration with `company_passcodes` (company, hash, salt, app lock switch, edit/delete switch, version, updated by and at) and `support_requests` (company, account, message, callback phone, verification answers and match results, device, status, notes, handled by, timestamps). Endpoints to read, set, turn off and reset a passcode, and to create a request. Admin endpoints to list and update requests and remove a passcode. Company and account purges delete both kinds of row.
- **App:** `features/app_lock` reads the company copy first and falls back to the device passcode only when the company has never had one. Settings controls are read-only for members who cannot change them.
- **Admin web:** one new page in `apps/admin`.
- **Docs:** update the ADR in `docs/09-decisions.md` and the passcode paragraph in `apps/api/docs/account-deletion.md`.

The client hashes the PIN with the existing `AppPasscodeCrypto`. The plain PIN is never sent.

## Testing

- API: role checks for every passcode endpoint, OTP reset, request de-duplication, answer matching, admin removal and audit entry, purge.
- App: unlock from cache while offline, change picked up on refresh, device passcode fallback and replacement, staff cannot change, support form sent and offline fallback.
