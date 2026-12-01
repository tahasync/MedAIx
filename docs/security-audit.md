# MedAIx security audit checklist

**Accountability:** Adil Hayat Khan leads QA and security verification;
Suleman Ahmad owns backend remediation; Muhammad Taha Naeem owns Flutter
client-side security and privacy behavior.

Audit date: 2026-11-28
Scope: local source tree and offline SQLite tests, plus read-only requests to
the public Render `/health` endpoint. No Neon database was contacted. This is
an implementation checklist, not an independent security certification.

## Completed in the local working tree

| Area | Evidence |
| --- | --- |
| Firebase ID-token issuer, audience, algorithm, time, subject and email checks | `api/tests/test_auth_tokens.py` |
| Additive provider-neutral `auth_uid` migration; old UID columns retained | `api/tests/test_auth_uid_migration.py` |
| Production health response omits database backend | `test_production_health_does_not_disclose_database_backend` |
| Unknown request fields rejected; validation responses do not echo submitted values | `test_profile_rejects_unrecognized_or_privileged_fields_without_echo`, `test_validation_errors_do_not_echo_submitted_values` |
| Wellness strict integers, date bounds and daily totals | `api/tests/test_wellness.py` |
| Per-process upload, simplify, wellness and failed-token limits; OCR concurrency cap | `test_simplification_endpoint_rate_limit_returns_retry_after`, `test_repeated_invalid_bearer_tokens_are_limited_by_ip` |
| Image format, frame, pixel, PDF encryption/page, body and extracted-text limits | `api/main.py`; extracted report text is capped at 256 KiB UTF-8 per new report |
| Per-account report storage and upload quotas | 200 reports, 48 MiB uploaded per day; the per-report extracted-text cap bounds new report text to at most 50 MiB across 200 reports |
| API response security headers | `test_security_headers_are_added_to_api_responses` |
| Firebase configuration and signing material ignored by Git | `.gitignore` |
| Firebase Android API key inspected and restricted in Google Cloud Credentials | Application restriction is **Android apps** for `com.tahasync.medaix`, with the local debug and configured release SHA-1 fingerprints; API allowlist reduced from 25 to 21 Firebase-related APIs. Generative Language API is absent. Verified in Chrome on 2026-11-28. |
| Dependency update PRs enabled | `.github/dependabot.yml` |
| Firebase Auth provider and account protection settings reviewed | Email/Password and Google are enabled; email-enumeration protection is enabled; SMS multi-factor authentication is unavailable on the current plan and remains disabled |
| Firebase password policy and app signup checks aligned | Require mode, 10-character minimum, uppercase, lowercase and numeric characters; `ProfileValidation` and the create-account checklist now match |
| GitHub Actions repository defaults reviewed in Chrome | Default workflow token is read-only; PR creation is disabled; first-time contributor approval is required |
| Workflow token permissions are explicitly limited | Build/test workflows use `contents: read`; tagged release uses `contents: write`; keep-alive uses no token permissions |
| Biomedical parsing uses pinned SciSpaCy `en_core_sci_sm`; glossary still controls output | `api/tests/test_simplify.py` |
| Report-query composite index defined additively | `ix_reports_user_uploaded_at` covers user-scoped list, trend and daily-upload queries; the existing startup migration creates missing report indexes with `checkfirst`. Neon index state has not been inspected. |
| Flutter dependency status checked | `flutter pub outdated` (23 locked updates available; Riverpod 3 is a major upgrade and remains constrained to 2.x) |
| Local Git history checked (58 commits) | No credential-pattern matches outside docs/examples/tests and public Firebase client configuration |

Latest local API verification: `cd api; .venv\\Scripts\\python.exe -m pytest -q`
completed with 341 passing tests and no warnings.

Local Windows SciSpaCy smoke measurement (five fresh processes, synthetic CBC
phrase): median model import 1.37 s (1.34–1.51 s), median first simplification
4 ms (4–5 ms), and median RSS after model load 139 MiB (138–139 MiB). Values
were preserved. This is a local baseline, not a Render cold-start or
production capacity measurement.

Hosted Render `/health` smoke check (five requests to
`https://medaix.onrender.com/health`, 2026-11-28): all returned HTTP 200. The
first request took 7.79 s; the four subsequent requests took 0.37–0.61 s
(0.40 s median). These timings include this machine's network path. `/health`
does not load SciSpaCy or query the database, so this is not a hosted model
cold-start, simplification-latency, or capacity measurement.

## Owner follow-up before release

- [x] Restrict the Firebase Android API key to Android apps and add
  `com.tahasync.medaix` with the debug SHA-1
  `34:F7:17:AA:47:2C:8E:19:9C:FE:3A:11:82:4B:DF:88:E0:93:E7:0B` and release
  SHA-1 `47:4F:28:78:FD:9F:B5:67:D4:9F:CE:EE:C4:B4:F4:35:FC:BA:CF:BB`.
  Reviewed all 25 former allowlist entries; removed four unrelated APIs, kept
  21 Firebase-related APIs, and confirmed Generative Language API is absent.
  Debug and release builds both succeeded after saving. Play App Signing does
  not apply to this GitHub-only release workflow; revisit only if Play Store
  distribution is adopted.
- [ ] Keep phone/SMS sign-in disabled. Email-enumeration protection is enabled,
  Email/Password and Google are enabled, and the password policy is enforced.
  The Firebase Auth users page currently reports no users; reconcile this with
  the requirement to preserve existing users before release.
- [ ] Confirm a separate Neon branch is used for the Firebase release. Compare
  only sanitized database/branch identity with Render; do not paste connection
  URLs into tickets or chat.
- [ ] Take a restorable production snapshot before any schema migration.
- [x] Add full account deletion with recent-auth UI and client-side Firebase
  account deletion. `DELETE /account` requires a Firebase `auth_time` within
  five minutes and deletes only the verified user's Neon rows; the client then
  clears report/wellness caches and removes the Firebase sign-in. If that final
  Firebase step fails, the UI reports that API data was already deleted.
  `DELETE /profile` remains health-data-only and preserves sign-in.
  Local API integration tests cover both old-auth rejection and owner-scoped
  deletion. This change is not deployed: on 2026-11-28 Render still served the
  2026-11-11 release, `/account` returned 404, and `/health` included the
  database field. Do not call live account deletion verified until a release
  is deployed and the full flow is run with a disposable Firebase user and an
  isolated Neon test branch.
- [ ] Confirm Firebase API token refresh/sign-out behavior on a real Android
  device and test sign-in throttling in Firebase.
- [ ] Run history secret scanning on the Git machine and enable GitHub secret
  scanning/push protection. Rotate any credential ever committed.
- [ ] Measure SciSpaCy model memory, cold-start time and report simplification
  latency on the intended Render instance before release. The hosted `/health`
  timings above do not exercise the model; `/simplify-report` requires a
  Firebase ID token, which was not available for this read-only check.
- [ ] Harden GitHub Actions policy by restricting allowed actions and requiring
  full-SHA pinning. Chrome review confirmed **Allow all actions** is selected
  and full-SHA pinning is off; the default GITHUB_TOKEN is read-only, PR
  creation is disabled, and first-time outside contributors need approval. Also
  confirm the API health URL and required secrets/variables. The `gh` token
  remains invalid and shell DNS to GitHub failed, so the CLI cannot verify
  variables/secrets. No remote setting was changed.
- [ ] Ask an advisor or teammate to review the final diff and test the 14
  listed attack cases against a local instance.

## Deployment boundary

The API migration is additive: `auth_uid` is nullable and backfilled while
`supabase_uid` and `firebase_uid` remain readable. Do not drop legacy columns
until the old release is retired and a restorable snapshot is confirmed.
Rate-limit buckets are process-local and reset on restart; use a shared store
before running multiple API instances.
