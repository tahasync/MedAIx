# MedAIx API

FastAPI backend for MedAIx. The Sprint 6 stability pass covers retry-safe report
upload/OCR, SciSpaCy-backed biomedical parsing with deterministic glossary simplification, account-scoped profile and report
storage, rule-based numeric trends, and wellness logging. OCR reads English
text only.

Sprint 7 hardening is included in release 0.2.6. Functional regression evidence and remaining acceptance work are
recorded in [the QA report](../docs/sprint-7-qa-hardening-report.md).

**Team ownership:** Suleman Ahmad owns FastAPI, OCR/NLP, API, and AI/ML
integration and serves as Scrum Master. Muhammad Taha Naeem owns Flutter
frontend delivery. Adil Hayat Khan owns QA, documentation, deployment
coordination, and CI/CD evidence.

## Endpoints

### NLP simplification

`simplify.py` loads SciSpaCy's `en_core_sci_sm` biomedical pipeline locally for
sentence boundaries in free-form explanations, with the unused entity
recognizer excluded. Structured lab reports use deterministic parsers and skip
NLP processing. The reviewed medical glossary and deterministic report rules
control patient-facing wording; values, units and reference ranges are preserved
without model generation. Report-type matching covers local fixtures for CBC,
lipid, liver, glucose/HbA1c, thyroid, renal, urine, stool, dengue, hormone,
genetics and culture reports. Urine/stool OCR label recovery continues to use
the separate local character n-gram model; the experimental anemia and dengue
classifiers are not used to generate report explanations. Install the pinned
SciSpaCy stack with `uv sync --dev`.

All protected routes need `Authorization: Bearer <Neon Auth JWT>` for email/password sessions or `<Firebase ID token>` for Google sessions. Configure `NEON_AUTH_BASE_URL` and `NEON_AUTH_JWKS_URL` from `neon deploy` alongside `FIREBASE_PROJECT_ID`.

| Method | Route | Purpose |
| --- | --- | --- |
| GET | `/health` | Minimal liveness status; the configured database is disclosed only outside production |
| POST | `/upload-report` | OCR a report image/PDF (`file`, optional `language`, optional `upload_id`) and store the text. Reusing `upload_id` safely returns the same report after an ambiguous client retry. |
| POST | `/simplify-report` | `{"report_id": n}` → plain-language version of a stored report |
| GET | `/reports` | The signed-in user's reports, newest first |
| GET | `/profile` | Questionnaire answers + `onboarding_complete` |
| PUT | `/profile` | Partial update: only the keys sent change (see below) |
| DELETE | `/profile` | Clears every health answer, consent and stored reports; name/email stay |
| DELETE | `/account` | Requires recent Firebase or Neon authentication (five minutes); deletes this user's API rows and Neon identity, while Firebase Google identity removal stays client-side |
| GET | `/risk-trends` | Lab values parsed from every report, grouped per marker, with rule-based alerts |
| GET/POST | `/wellness/log` | Read daily totals or add an idempotent, account-scoped wellness entry |
| GET | `/wellness/week` | Seven account-scoped daily summaries, oldest first; accepts `end` and `timezone_offset_minutes` |
| DELETE | `/wellness/log/{client_id}` | Deletes one of the caller's entries and returns that local day's refreshed totals |

### `/profile` fields (Sprint 3 questionnaire)

`name` (2–60), `date_of_birth` (ISO date, must be 18+), `sex_at_birth`
(`female` / `male` / `prefer_not_to_say`), `consent` (`{"terms": true,
"health_data": true}` — the server stamps `version` and `accepted_at`; it can
only be withdrawn with `DELETE`), `conditions`, `allergies`, `takes_medicines`,
`medications`, `pregnancy_status` (stored for female only),
`prostate_urinary_issue` (stored for men 40+ only), `first_goal`
(`reports` / `medicines` / `condition` / `habits`), `height_cm` (50–250),
`weight_kg` (2–400). `age` is derived from `date_of_birth`. The legacy keys
`age`, `weight`, `height`, `sex` are still accepted and echoed.
`onboarding_complete` = name + date of birth + sex at birth + both consents.
Validation errors are 422 with a plain-language `detail` the app shows as-is.

### `/risk-trends`

Returns `reports_count`, `needs_reports` (true until 2 reports exist),
`focus_markers` (from the profile's conditions), one `insight` and a `trends`
list: per marker the unit, the reference range (printed on the report, else a
default by sex at birth), `direction`, dated `points` with `ok`/`warn`/`error`
status and an optional `alert` (`rising_streak`, `falling_streak`,
`crossed_high`, `crossed_low`, `out_of_range`). Pure rules in `trends.py`;
values are echoed exactly as OCR printed them.

### OCR and report summaries

OCR first uses Tesseract's single-column layout. Sparse or low-confidence pages
retry with uniform-block layout and, when those passes still recover few
validated rows, sparse-text layout. The API keeps the pass with more validated
lab rows, then confidence as a tie-breaker. Trend coverage counts validated result
rows and recognized missing-value rows, not arbitrary digits from dates,
ages, phone numbers, or page fragments. Explicit qualitative outcomes count
toward report coverage but remain separate from numeric trend values.

Selectable PDF text is read on every page. Scanned PDF pages are rendered and
OCRed one at a time so a report does not keep all page bitmaps in memory. CPU
and Tesseract work runs in a worker thread rather than blocking the async HTTP
loop. Uploads are limited to 12 MB, 20 PDF pages, and 256 KiB of extracted
UTF-8 text per report; each account can store up to 200 reports and upload
48 MiB per day. Split longer or text-heavy documents before uploading.

Urine and stool summaries use a small offline character n-gram classifier to
match noisy OCR labels against an allowlist. It does not generate prose or
change a result, unit, or printed range. Patient-facing text is still rendered
by deterministic report-aware templates, with a reminder to check the source
report. This is not a diagnostic model and does not establish clinical
accuracy.

Numeric rows support both common column orders: result → unit → reference
range, and reference range → unit → result. In the second layout, the final
numeric token after the printed range is treated as the result; if OCR does not
capture a separate result, the row is omitted rather than displaying a range
bound as a patient value.

### OCR validation (2026-10-31)

The backend OCR and row parsers were run on 138 Train and 122 Test report
images. Every image yielded at least one numeric or explicit qualitative row;
there were no OCR execution errors. A manually transcribed sample of 12 Test
images (14 expected rows) scored 92.9% row-level precision, recall, and F1,
with all sampled rows matched on 11 of 12 images. Matching normalizes known
analyte aliases and allows up to 0.01 or 0.1% numeric tolerance. One remaining
miss was a decimal point lost by OCR. Since the dataset lacks paired ground
truth for the full splits, these sample scores are not full-dataset accuracy.

On this Windows development machine, sequential OCR plus parsing of the 122
Test images averaged 0.579 seconds per image (median 0.588 seconds, p95 0.808
seconds; 1.73 images/second), after three warm-up images. This excludes HTTP,
database, and network time and has no before/after baseline.

Run the repeatable sample-panel benchmark from `api/` with
`.venv/Scripts/python scripts/benchmark_ocr.py --runs 5`. It checks marker
recall and latency on six synthetic panels (upright and skewed); it is a
regression check, not a benchmark of arbitrary phone photos.

### Experimental local dengue classifier

The local training pipeline is separate from OCR simplification and from the
existing report/trend flow. It trains a small NumPy logistic classifier from a
CSV supplied by the developer. The CSV remains outside the repository, and
`api/local_models/` is gitignored. The pipeline evaluates a stratified 80/20
holdout and five-fold cross-validation; imputation and scaling are fitted
inside each training split. `differential_count` and `rbc_count` are excluded
because they contain only 0/1 values and their meaning is not documented.

```powershell
cd api
.venv\Scripts\python scripts\train_dengue_model.py 'C:\path\to\dataset.csv'
```

The small trained artifact is included in the API image for the opt-in
`POST /experimental/dengue-screening` endpoint. The endpoint remains disabled
by default and requires authentication plus an explicit
`MEDAIX_DENGUE_SCREENING_ENABLED=true` server setting. It returns only an
uncalibrated model score and an out-of-training-range notice; it is not a
diagnosis, clinical risk tier, or treatment advice. It is research/demo only,
is never wired into the Flutter app, and must remain disabled for patient care.

For the supplied 989-row CSV, the stratified holdout result was ROC-AUC 0.924,
recall 0.961, specificity 0.725, and Brier score 0.099. Five-fold cross-
validation mean ROC-AUC was 0.899 (SD 0.032). These are internal dataset
metrics only; the lower specificity means false positives remain common even
on this holdout, and the scores should not guide patient care.

### Experimental local anemia classifier

The supplied `anemia.csv` contains 1,421 rows with an explicit `Result` target.
Train it locally with:

```powershell
cd api
.venv\Scripts\python scripts\train_anemia_model.py 'D:\Fyp\Fyp material\DataSets\anemia.csv'
```

This writes `api/local_models/anemia_screening.json` and reports a stratified
holdout plus five-fold cross-validation. The checked-in artifact is packaged in
the API image; the endpoint remains disabled by default. The model excludes
`Gender` because the dataset's binary encoding is undocumented. Its experimental
`POST /experimental/anemia-screening` endpoint is separately disabled by
default; it requires authentication and `MEDAIX_ANEMIA_SCREENING_ENABLED=true`.
This endpoint is research/demo only and must remain off in production. It is
not called by report upload, trends, or the Flutter client. The score is
not a diagnosis or treatment recommendation.

The other supplied files were inspected but not used as labeled training/test
data: `CBC data_for_meandeley_csv.csv` and `cbc information.xlsx` contain CBC
measurements without a verified outcome target, while `Train/` and `Test/`
contain report images without paired ground-truth transcriptions. These can
support an unlabeled OCR compatibility review, but cannot produce supervised
accuracy or train a new OCR model until verified labels are provided. Dataset
provenance and redistribution rights should be confirmed before enabling the
hosted experimental endpoints. Neither model is part of the report or trend
pipeline.

For the supplied 1,421-row anemia CSV, the internal holdout ROC-AUC was 0.968,
recall 0.887, specificity 0.888, and Brier score 0.097. Five-fold mean ROC-AUC
was 0.973 (SD 0.002). These are internal dataset results only; they are not
evidence of clinical performance or external validation.

## Requirements

Python 3.12+ and [`uv`](https://docs.astral.sh/uv/). No `requirements.txt`, no
manual `venv` — dependencies are declared in `pyproject.toml` and locked in
`uv.lock`.

## Setup

On Windows, install `uv` once if it is not already available, then use the
project setup script. It installs Python 3.12 and syncs the locked dependencies;
it also recreates `.venv` when it points to a Python install from another PC.

```powershell
winget install --id astral-sh.uv -e
# Open a new PowerShell window after installation.
.\api\setup_windows.ps1
```

On macOS or Linux, install `uv` using the instructions at
<https://docs.astral.sh/uv/getting-started/installation/>, then run:

```bash
cd api
uv sync --dev
```

Before starting the API, configure the pooled Neon `DATABASE_URL` and
`FIREBASE_PROJECT_ID` in `api/.env` or the repo-root `.env.local`. On Windows,
`api.bat` uses the locked `uv` environment, verifies PostgreSQL reachability,
and binds to `0.0.0.0:8000` so the Android emulator can reach the host at
`http://10.0.2.2:8000`. Set `MEDAIX_API_PORT` to use a different port.

For local UI smoke tests that must not contact Neon, set
`MEDAIX_LOCAL_TEST=1` before running `api.bat`. That mode selects an isolated
temporary SQLite database and removes it when the server exits.

For a persistent local device screenshot session, start the API in a separate
PowerShell window with a SQLite file under the ignored `app/build/` directory
and `ENV=development`. Bind it to `127.0.0.1`, then map the device connection
with `adb reverse tcp:8000 tcp:8765`. This is local QA only; production rejects
SQLite and must use pooled Neon PostgreSQL. The `API Deploy` workflow runs API
tests for matching changes and deploys from `main` or a pushed version tag
(`v*`, including `v0.2.2`). Local commits do not deploy the API.

### OCR language data

Report OCR uses only Tesseract's English (`eng`) model. Upload requests that
specify any other language are rejected. `pytesseract` is only a Python
wrapper; the Tesseract executable and English traineddata file must also be
installed.

On Ubuntu/Debian, install the English language data with:

```bash
sudo apt-get update
sudo apt-get install -y tesseract-ocr tesseract-ocr-eng
```

On Windows, install Tesseract, then run this from the `api` directory:

```powershell
.\setup_ocr_languages.ps1
```

The script copies the English model into an ignored project-local `.tessdata`
directory, so it does not need to write to `Program Files`. The Render service
uses the repo-root `render.yaml` and `api/Dockerfile`, which install Tesseract
and the English language pack into the deployed image.

## Run

```bash
uv run uvicorn main:app --reload --port 8000
```

- Health: <http://localhost:8000/health>
- Swagger docs: <http://localhost:8000/docs>

## Test

If uv cannot write to its default user cache, set a project-local cache in
PowerShell before running setup or tests. `.uv-cache` is ignored by Git.

```powershell
$env:UV_CACHE_DIR = "$PWD\.uv-cache"
```

```bash
uv run pytest -v
```

## Database

The API requires `DATABASE_URL` or `NEON_DATABASE_URL` to point at PostgreSQL.
Use Neon's **pooled** connection string (hostname includes `-pooler`) so a
single Render dyno does not exhaust direct connections. There is no SQLite
runtime fallback. Production also refuses to start if configured with SQLite.
Automated tests use a disposable SQLite file; manual local QA may use a
separate ignored SQLite file. Neither is a production database.

`api/database.py` reads the URL in this order, first match wins:

1. Real process environment (`DATABASE_URL`, then `NEON_DATABASE_URL`)
2. `api/.env` (hand-written local settings)
3. repo-root `.env.local` (where `neon link` / `neon env pull` write)
4. Startup fails with a configuration error if none is set.

Report uploads are processed by the API and report text is stored in Neon
Postgres. Firebase Storage is not currently configured in this app.

### Which database is production actually using?

```bash
curl -s https://medaix.onrender.com/health
```

In production it returns only `{"status":"ok"}`. Outside production it also
reports the configured backend for diagnostics. Production startup rejects a
SQLite URL, so the Render service must be configured with Neon's pooled URL.

### Production database check

Render gives each deploy an ephemeral filesystem, so report data must stay in
Neon. The API exits at startup if `ENV=production` is paired with SQLite.
Verify the live health endpoint returns `{"status":"ok"}` and confirm the
Render environment has the pooled Neon `DATABASE_URL` configured.

### Render service configuration

The desired Docker service is declared in the repo-root [`render.yaml`](../render.yaml).
It sets the image context, health check, Singapore region, and production mode.
The Neon connection string and Firebase project ID remain dashboard values and
are never written into the Blueprint. When creating or syncing the Blueprint,
provide `DATABASE_URL` as Neon's pooled URL and `FIREBASE_PROJECT_ID` as
`tahasyncmedaix`.

If the existing Render service is not Blueprint-managed, apply the same values
in its dashboard before linking it to the Blueprint. A local `render.yaml` edit
does not change the remote service by itself.

**1. Set the connection string on the service**

Render → `medaix-api` → **Environment** → *Add Environment Variable*:

| Key | Value |
| --- | --- |
| `DATABASE_URL` | `postgresql://<user>:<password>@<endpoint>-pooler.<region>.aws.neon.tech/<database>?sslmode=require` (copy it from Neon → *Connection string*, pooled) |

Use the **pooled** host (`-pooler`), never the direct one. Save, then redeploy —
Render only applies env changes on a new deploy.

**2. Configure the deploy hook**

The `API Deploy` workflow calls the Render deploy hook on `main` and pushed
version tags (`v*`, including `v0.2.2`) and fails if the
`RENDER_DEPLOY_HOOK_URL` repository secret is missing. A green deploy workflow
then waits for the configured health URL to pass.

Copy the hook from Render → `medaix-api` → **Settings** → **Deploys** →
*Deploy hook* (also shown as the URL behind the blue status badge), then:

```bash
gh secret set RENDER_DEPLOY_HOOK_URL --repo tahasync/MedAIx
```

Verify both landed:

```bash
curl -s https://medaix.onrender.com/health   # expect {"status":"ok"}
```

## Deploying to Render

API URL: <https://medaix.onrender.com>. Desired deployment settings are in
[`render.yaml`](../render.yaml); verify the actual dashboard and `/health`
response after syncing them.

| Setting | Value |
| --- | --- |
| Environment | **Docker** — uses `api/Dockerfile` |
| Build | Handled by `Dockerfile` (installs Tesseract eng, then `uv sync --frozen --no-dev`) |
| Start | Handled by `Dockerfile` `CMD` (`uvicorn main:app --host 0.0.0.0 --port $PORT`) |
| Health Check Path | `/health` |
| `ENV` | `production` (disables interactive API docs and requires PostgreSQL) |
| `DATABASE_URL` | Neon pooled PostgreSQL URL, set in the Render dashboard |
| `FIREBASE_PROJECT_ID` | Firebase project ID (`tahasyncmedaix`) |
| `PYTHON_VERSION` | `3.12.11` |
| Plan / Region | Free / Singapore |

**Why Docker, not a native build command.** Tesseract is not part of Render's
native Python runtime, and `apt-get install` run inside a native build command
does **not** persist into the runtime container — the binary is gone by the time
a request arrives, so every upload returned `503 Tesseract is not installed`.
Deploying the `api/Dockerfile` image is Render's documented way to ship a system
dependency it does not preinstall. To switch an existing native service over,
set **Environment → Docker** in the Render dashboard (this is a one-time
dashboard change; the API Deploy workflow's deploy hook then rebuilds the image
on the next push to `main`).

The Docker image includes Tesseract `eng`, the pinned SciSpaCy model, and
the locked Python dependencies. Use the `API Deploy` GitHub Actions workflow to
run the API checks, trigger Render on `main` or a pushed version tag, and wait
for `/health` to recover.
The health check confirms liveness; confirm `DATABASE_URL` in Render to verify
the hosted Neon connection configuration.

Two notes on the free tier:

- **Cold starts.** The instance sleeps after ~15 idle minutes and takes up to
  ~50s to wake. `.github/workflows/keep-alive.yml` pings `/health` every 10
  minutes to hold it resident; GitHub Actions can delay those runs under load,
  so an occasional slow first request is expected. The app retries transient
  failures three times before reporting an error.
- **Region is permanent.** Render cannot move an existing service between
  regions, so Singapore is fixed for this service.

The app runs straight from the venv the image built (`/app/.venv/bin/uvicorn`),
so there is no `uv run` on the start path and no `VIRTUAL_ENV` path warning.
