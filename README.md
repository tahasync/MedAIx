# MedAIx

MedAIx helps patients review photographed lab reports, understand extracted
values and track daily wellness. The Sprint 7 build includes report upload and
OCR, glossary-based explanations, account profiles, numeric trends, and wellness
logging.

Version 0.2.6 improves account creation, report recovery, trend legends,
Wellness actions, Health Connect settings and Android widgets. Optional Health
Connect sync includes sleep and workouts. Widget actions can be queued offline.

Later roadmap features such as medicine scanning, doctor matching and QR sharing
remain outside the Sprint 7 release.

> **Completed milestone: Sprint 7 (Wk 13–14) — Buffer and Hardening.**
> Advisor and physical-device sign-offs are tracked for Sprint 8.
> **Next milestone: Sprint 8 (Wk 15–16) — Semester 1 Documentation and Defense.**
> See [the roadmap](docs/roadmap.md) for ownership and acceptance work.
>
> **Android version:** `0.2.6+17` — release tag `v0.2.6`.
> See [`release-notes/v0.2.6.md`](release-notes/v0.2.6.md) and
> [`CHANGELOG.md`](CHANGELOG.md).
> Sprint 7 evidence is in the [QA report](docs/sprint-7-qa-hardening-report.md)
> and [UI/UX audit](docs/ui-ux-audit.md).

## Live

| | |
|---|---|
| API | <https://medaix.onrender.com> |
| Health | <https://medaix.onrender.com/health> — returns a minimal liveness status |
| API docs | `/docs` and `/openapi.json` are disabled when `ENV=production`; available in other environments |

Production `/health` returns only `{"status":"ok"}`. Non-production
environments also report the configured database backend for diagnostics; the
public production endpoint does not disclose it.

## Stack

| Layer | Choice |
|---|---|
| Frontend | Flutter + Riverpod, `MEDAIX_SPRINT=6` feature scope |
| Backend | FastAPI + SQLAlchemy |
| NLP simplification | SciSpaCy `en_core_sci_sm` biomedical pipeline + reviewed glossary, preserving report values |
| Auth | Neon Managed Better Auth (email/password) and Firebase Auth (Google); API verifies both JWT issuers |
| Database | Neon Postgres (pooled); SQLite is limited to tests and isolated local QA |
| Hosting | Render free web service |
| CI/CD | GitHub Actions |

Zero paid infrastructure.

## Layout

```
.
├── app/            Flutter client  — path-filtered CI trigger
├── api/            FastAPI backend  — path-filtered CI trigger
├── docs/
│   ├── roadmap.md       32-week team roadmap with completed and remaining sprints
│   └── color-system.md  locked brand palette + semantic states
├── release-notes/       versioned notes shown in the app update dialog
├── CHANGELOG.md         version history
└── .github/workflows/
    ├── api-deploy.yml   on API changes or v* tags — tests, Render deploy, then health check
    ├── app-build.yml    on app/** on main or v* tags — tests and signs APKs; tags publish releases
    ├── app-build-sprint.yml — validates app/** and builds the Sprint 7 debug APK artifact
    └── keep-alive.yml   cron */10  — keeps the free instance awake
```

## Getting started

### API

Requires Python 3.12+ and [uv](https://docs.astral.sh/uv/).

In PowerShell, keep uv's cache in the ignored workspace folder if the default
user cache is not writable:

```powershell
$env:UV_CACHE_DIR = "$PWD\.uv-cache"
```

```bash
cd api
uv sync --dev
uv run uvicorn main:app --reload --port 8000
```

On Windows, install the English OCR model once from PowerShell:

```powershell
cd api
.\setup_ocr_languages.ps1
```

- Health: <http://localhost:8000/health>
- Swagger: <http://localhost:8000/docs>
- Tests: `uv run pytest -v` (set `UV_CACHE_DIR` as above if the default cache
  is not writable)

Account access uses Neon Managed Better Auth for email/password and Firebase Authentication for Google sign-in. See the [API guide](api/README.md) for configuration.

| Route | Sprint | Purpose |
|---|---|---|
| `POST /upload-report` | 1 | OCR a report image/PDF and store extracted text; retry-safe with `upload_id` |
| `POST /simplify-report` | 2 | Use SciSpaCy and the reviewed glossary to build a deterministic plain-language report summary |
| `GET /reports` | 2 | The signed-in user's reports, newest first |
| `GET/PUT/DELETE /profile` | 2 | Onboarding answers and profile CRUD |
| `DELETE /account` | 6 | Deletes API data after recent auth; Neon identities are removed server-side and Firebase Google identities client-side |
| `GET /risk-trends` | 3 | Numeric lab trends and rule-based alerts |
| `GET/POST /wellness/log` | 4 | Account-scoped daily wellness totals and entries |
| `GET /wellness/week` | 4 | Seven daily wellness summaries |
| `PUT /wellness/imported-steps/{day}` | 6 | Replace an imported daily step total |
| `PUT /wellness/imported-sleep/{day}` | 6 | Replace an imported daily sleep total |
| `DELETE /wellness/imported-health` | 6 | Remove imported Health Connect entries |

On Linux, install the OCR binaries and language data with `apt-get`; see
[`api/README.md`](api/README.md#ocr-language-data) for local and Render setup.

### App

Requires Flutter.

```bash
cd app
flutter pub get
flutter run --dart-define=API_BASE_URL=https://medaix.onrender.com
```

On Windows, `emulator.bat` starts the `Medium_Phone_API_37.0` AVD with host GPU
by default (override with `MEDAIX_AVD_NAME`), and shares the standard ADB server with
Flutter. Android emulator builds use `http://10.0.2.2:8000` by default;
web and desktop builds use localhost. `api.bat` runs the API in a separate shell using the locked `uv`
environment after verifying its active database is PostgreSQL/Neon. Android
Firebase settings come from the gitignored `google-services.json`; CI writes it from
`FIREBASE_ANDROID_CONFIG_JSON` before building.

### Database

Reads `DATABASE_URL` (or `NEON_DATABASE_URL`) from the environment, then
`api/.env`, then the repo-root `.env.local`. The API refuses to start without a
PostgreSQL URL; there is no local SQLite runtime fallback. With `neon link` run
locally, `.env.local` is populated automatically and the app talks to Neon.
API tests force a disposable temporary SQLite database before importing the
application, so they cannot connect to or modify Neon. For manual device QA,
use a separate local SQLite file under the ignored `app/build/` directory;
production refuses to start with SQLite.

For a Pixel screenshot session, run the API with a local SQLite URL on
`127.0.0.1:8765`, then map the phone's localhost port with
`adb reverse tcp:8000 tcp:8765`. Build/run the app with
`API_BASE_URL=http://localhost:8000`. This path is local to the device test and
does not deploy or connect to Neon.

## Deployment

Pushing changes under `api/` or changes to `render.yaml` to any branch or
opening a matching pull request runs `uv run pytest -q`. A push to `main` or a
version tag (`v*`, including `v0.2.3`) runs the same gate, calls the Render
deploy hook, and checks `/health`; a manual run deploys only from `main` or a
version tag. The workflow fails if the deploy-hook
secret is missing or the health check does not pass. Render builds the API from
`api/Dockerfile`, and its `DATABASE_URL` must be Neon pooled PostgreSQL.

Pushing app changes to `main` runs Flutter analyze and tests, then uploads a
signed APK artifact. Pushing a version tag that matches `app/pubspec.yaml`
(for example, `v0.1.8` for `0.1.8+9`) runs the same gates, verifies the APK
signature, and publishes the APK with the matching release notes through the
GitHub CLI. Tag builds use repository secrets; never commit signing files or
client keys. The Sprint workflow builds a debug APK artifact for demos.

The app checks GitHub's latest published release and shows an update dialog
once per app session when a newer version is available. The dialog compares the
installed and available versions, formats GitHub Markdown release notes for a
small screen, and offers **Update now** (download the APK) or **Remind me
later**. For each release, bump `app/pubspec.yaml`, add matching
`release-notes/vX.Y.Z.md`, update `CHANGELOG.md` and this README, then create a
local `vX.Y.Z` tag. The dialog becomes available after the tag is pushed and
the release workflow publishes the signed APK; a local tag alone does not
publish an update.

| Secret | Purpose |
|---|---|
| `RENDER_DEPLOY_HOOK_URL` | Render deploy hook, called by `api-deploy.yml` |
| `ANDROID_SIGNING_KEY` + keystore password/alias/key | APK signing |
| `FIREBASE_ANDROID_CONFIG_JSON` | Firebase Android app config used by the APK workflow |
| `API_BASE_URL`, `API_HEALTH_URL`, `FLUTTER_VERSION` | Repository variables, not secrets |

`DATABASE_URL` is configured in the **Render service environment** with Neon’s
pooled PostgreSQL connection string; it is never stored in GitHub or the
Blueprint. See [`render.yaml`](render.yaml) and [`api/README.md`](api/README.md)
for the service settings and required dashboard values.

### Uptime monitoring

The free Render tier sleeps after ~15 idle minutes and takes up to ~50s to wake.
`keep-alive.yml` pings `/health` every 10 minutes to hold it resident, but
GitHub delays scheduled runs under load — so pair it with an external monitor:

1. Sign up at <https://uptimerobot.com> (free tier: 5-minute interval, 50
   monitors, no credit card)
2. **Add New Monitor** → type **HTTP(s)**
3. Friendly name: `MedAIx API`
4. URL: `https://medaix.onrender.com/health`
5. Monitoring interval: **5 minutes** (the shortest the free plan offers)

Choose alert contacts that you monitor. The GitHub cron is best-effort and may
be delayed under load.

> Ping a real app route, never `/robots.txt` — Render answers that path itself
> even while spun down, so it never reaches the app and never resets the idle
> timer.

## Contributing

Follow the team cadence in [`docs/roadmap.md`](docs/roadmap.md): agree on the
API contract, build the screen that consumes it, integrate the two, and verify
the relevant states. Every screen includes empty, loading, error, and success
states.

## Documentation

- [`docs/roadmap.md`](docs/roadmap.md) — 32-week team roadmap and sprint status
- [`docs/color-system.md`](docs/color-system.md) — brand palette + semantic states
- [`docs/design-system.md`](docs/design-system.md) — Flutter components, motion, and haptic conventions
- [`api/README.md`](api/README.md) — backend specifics and Neon/Render setup
