# Sprint 7 — QA and hardening evidence

**Owner:** Adil Hayat Khan

**Status:** Sprint 7 implementation complete for v0.2.6. Independent review and device
acceptance remain open for Sprint 8.

## Scope

Sprint 7 covers regression work on the delivered Sprint 1–6 flows. The build
feature scope is fixed at Sprint 6 for debug and release. Medicine checking and scanning,
doctor matching, QR sharing and push notifications remain outside the gate.

## Semester 1 completion checklist

| Roadmap item | Evidence and location | Status |
|---|---|---|
| OCR accuracy on an agreed sample set | `api/README.md` OCR validation and `api/scripts/benchmark_ocr.py`; upload flow at `POST /upload-report` | Historical sample results exist. Agree and run a representative annotated set before final sign-off. |
| Simplification and profile CRUD | `api/tests/test_simplify.py`, `api/tests/test_main.py`, `POST /simplify-report`, `GET/PUT/DELETE /profile` | Simplification verified locally in this pass. Profile API acceptance remains to be independently recorded. |
| Upload, report and onboarding states | `app/test/upload_screen_test.dart`, `reports_test.dart`, `onboarding_test.dart` | Functional widget tests passed locally. Physical-device sign-off pending. |
| Risk and trends across reports | `api/tests/test_trends.py`, `app/test/risk_trends_test.dart`, `GET /risk-trends` | Local parsing and UI regression checks passed. Repeat with representative multi-report data on the demo device. |
| Wellness and Health Connect | `api/tests/test_wellness.py`, `app/test/wellness_test.dart`, `health_connect_repository_test.dart`, `GET/POST /wellness/log`, `GET /wellness/week`, imported steps and sleep routes | Flutter functional tests passed. API import and physical wearable/widget acceptance remain open in this pass. |
| Render, Neon and CI | `.github/workflows/api-deploy.yml`, `app-build.yml`, `app-build-sprint.yml` | Local build and test evidence below. Live deployment and CI results require a separate run. |
| Identity architecture decision | `README.md`, `docs/roadmap.md` | Current email/password and Google integrations are documented. The proposed alternative architecture still needs a team decision. |

## Release 0.2.6 verification

- Flutter analysis passed with no issues. All 365 Flutter tests passed.
- The full API suite passed 406 tests using the locked development environment.
- Git diff formatting checks passed. Hosted CI and deployment results remain pending.

## Earlier local automated evidence

- `flutter analyze` reported no issues.
- Functional Flutter regression run passed 330 tests across the selected
  files. The API-client and sign-in test files were excluded from this run.
  Coverage includes the feature gate, report and trend views, onboarding,
  wellness, settings, navigation and design-system checks. Existing widget
  tests exercise 320 dp and 200% text in several screens and both themes.
- Functional API run passed 214 cases across `test_simplify.py`,
  `test_trends.py`, `test_anemia_model.py` and `test_dengue_model.py`.
  The full API suite was not run in this pass.
- The API breakdown was 56 simplification, 154 trend, 2 anemia-model and
  2 dengue-model cases. Run the selected files with
  `python -m pytest -v tests/test_simplify.py tests/test_trends.py tests/test_anemia_model.py tests/test_dengue_model.py`
  from `api/` after installing the locked development dependencies.
- The added structured-summary regression checks printed values, units and
  range endpoints on synthetic examples. It cannot establish clinical
  accuracy across all OCR formats.
- Local debug and release build outcomes are recorded below. Build success
  does not establish device behavior or production availability.

## Build evidence

- Debug APK compiled at `app/build/app/outputs/flutter-apk/app-debug.apk`.
- Flutter reported Kotlin Gradle Plugin compatibility warnings for
  `home_widget` and `workmanager_android`. The warnings did not block the
  debug build.
- Release APK compiled at `app/build/app/outputs/flutter-apk/app-release.apk`
  (62.5 MB). The final release build included the Cupertino icon font after
  adding its asset dependency. Kotlin plugin warnings remain.

## Review boundaries and open checks

This pass records functional and layout evidence. Security-specific review,
token validation, rate-limit and account-isolation verification have not been
performed. Independent review is required before those items can be signed off.
Local health-data behavior and production service configuration also need
separate acceptance evidence. No clinical validation is claimed.

## Sprint 8 usability and demonstration plan

Adil should facilitate the [Sprint 4 usability script](sprint-4-usability-test.md)
with 5–10 consenting participants using synthetic data. Record task completion,
hesitation, accessibility issues and recovery behavior without identifying or
medical details. Taha should check narrow screens, large text, theme contrast,
permission-denied states and home-screen widget interactions on a physical
Android device. Include a delayed sync and an unavailable Health Connect source.

For the demonstration, sign in to a prepared demo account, upload a synthetic
report, open the plain-language view and its explanation, then compare two
reports in Trends. Log a wellness action, check the home-screen widget and
finish in Profile and Settings. Suleman should confirm the demo API and
database are available and record the environment and result. Adil should
attach the CI run and device evidence to the defense portfolio.
