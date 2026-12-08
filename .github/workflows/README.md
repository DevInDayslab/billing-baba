# GitHub Actions Workflows

CI/CD for Billing Baba. See [07-git-workflow.md](../../docs/07-git-workflow.md) for branch strategy.

## Workflows

| Workflow | Trigger | Purpose |
|----------|---------|---------|
| [backend-ci.yml](./backend-ci.yml) | PR / push → `develop` | API typecheck, lint, build, and tests |
| [website-ci.yml](./website-ci.yml) | PR / push → `develop` / `main` (`apps/website`) | Site typecheck, test, build; deploy hook on `main` |
| [flutter-ci.yml](./flutter-ci.yml) | PR / push → `develop` | Dart format, analyze, and unit/widget tests |
| [release.yml](./release.yml) | push → `main` | Desktop + API production artifacts and GitHub Release |
| [build-demo.yml](./build-demo.yml) | push → `demo` / `develop` / `main`, `v*` tags, manual | Windows installer and notarized macOS DMG, published to the update host and website |

## Branch strategy

- **develop** — CI runs on every PR and push. No desktop binaries are built.
- **main** — Release workflow only. Bump `version` in `apps/client/pubspec.yaml` before merging.

## Backend tests

Tests live under `apps/api/tests/`:

- `unit/` — utilities, validators, pricing, GST, and service rules (no database)
- `integration/` — one focused CRUD flow per module (PostgreSQL required)
- `smoke/` — fast API validation (boot, health, auth, one CRUD per module)

Run locally:

```bash
cd apps/api
bun test tests/unit          # fast, no DB
bun test tests               # full suite (needs DATABASE_URL + JWT secrets)
```

## Flutter version

All Flutter workflows pin `flutter-version` instead of following the latest
`stable`. Each Flutter SDK pins packages such as `matcher` and `test_api`
through `flutter_test`, so a new stable release can make `flutter pub get` fail
without any change in this repository.

To upgrade, install the new SDK locally, update dependencies, and commit
`apps/client/pubspec.lock` together with the new `flutter-version` in
`build-demo.yml`, `release.yml`, and `flutter-ci.yml`.

## Release configuration

Flutter workflows generate `apps/client/.env` at runtime via
[setup-flutter-env.sh](../scripts/setup-flutter-env.sh). Never commit `.env`.

Workflow steps set repository variables/secrets in `env:` and call the script
from the repository root (`working-directory: .`).

Set repository **Variables**:

| Variable | Used by |
|----------|---------|
| `APP_ENV` | Flutter CI, Release |
| `DEBUG` | Flutter CI, Release |
| `ENABLE_DEV_LOGIN` | Flutter CI, Release |
| `DEV_OTP` | Flutter CI, Release |
| `API_BASE_URL` | Flutter CI, Release |

Set repository **Secrets**:

| Secret | Used by |
|--------|---------|
| `MSG91_WIDGET_ID` | Flutter CI, Release |
| `MSG91_WIDGET_AUTH_TOKEN` | Flutter CI, Release |

### macOS DMG (build-demo.yml)

`build-demo.yml` builds the macOS app in parallel with Windows, signs it with a
Developer ID Application certificate, then notarizes and staples it. Windows
publishes without waiting for Apple. When the DMG is ready, the `publish-macos`
job uploads `BillingBaba-macOS-v<version>.dmg` and adds `mac_installer_url` /
`mac_sha256` to the live `version.json` (it changes nothing else), then
redeploys the website. It skips the update if a newer release is already live.

Add these repository **Secrets** to enable it:

| Secret | Value |
|--------|-------|
| `MACOS_CERTIFICATE_P12` | Developer ID Application certificate and private key, exported as `.p12` from Keychain Access, then base64-encoded (`base64 -i cert.p12 \| pbcopy`) |
| `MACOS_CERTIFICATE_PASSWORD` | Password chosen when exporting the `.p12` |
| `APPLE_ID` | Apple ID email of the developer team |
| `APPLE_TEAM_ID` | Team ID (the 10-character code) |
| `APPLE_APP_SPECIFIC_PASSWORD` | App-specific password from account.apple.com |

Without them the macOS job only warns and the Windows release still publishes.
If a release has no new DMG, the manifest step keeps the Mac download already
published, so the website's Mac button keeps working (it then points at the
older version).

Build a DMG by hand with `scripts/package-macos-dmg.sh`. Never zip an `.app`
and rename it to `.dmg`: macOS reports that as a corrupted disk image.

`release.yml` still attaches a plain macOS ZIP to the GitHub Release.
