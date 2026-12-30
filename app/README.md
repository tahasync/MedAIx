# MedAIx — Flutter client

The Flutter client for MedAIx. The current integration baseline is Sprint 7.
Version `0.2.6+17` completes Sprint 7 hardening. Debug and release builds are locked to the delivered Sprint 1–6 functionality with `MEDAIX_SPRINT=6`. Sprint 8 focuses on Semester 1 documentation and defense.

**Ownership:** Muhammad Taha Naeem leads Flutter frontend delivery. Suleman
Ahmad owns backend/API work and Scrum ceremonies. Adil Hayat Khan owns QA,
documentation, deployment coordination, and CI/CD evidence.

- **Sprint 1:** camera capture with an explained runtime permission, report
  file selection, English-only OCR progress, results, and recovery states,
  alongside the API health check.
- **Sprint 2:** Neon email/password sign-in and Firebase Google Sign-In, a three-step onboarding
  questionnaire that gates the app until the profile is complete, a profile
  screen (view, edit, delete), and the simplified-report screen that lists
  scanned reports and rewrites a chosen one in plain language with a
  side-by-side original view.
- **Sprint 3–5:** numeric report values and trends, API-backed wellness logs,
  retry-safe report upload, profile-aware refresh, and data-deletion cleanup
  across server and local caches.
- **UI foundation:** token-driven navigation with Home, Reports, Wellness and
  More enabled in Sprint 6. Wellness includes quick actions, weekly progress,
  optional Health Connect sync and Android home screen widgets. Reminders are
  available in Settings.

See the [root README](../README.md) for the full stack and deployment notes,
[`docs/color-system.md`](../docs/color-system.md) for the palette, and
[`docs/design-system.md`](../docs/design-system.md) for the UI/UX system
(type scale, spacing, radii, elevation, motion, component rules).

## Requirements

Flutter 3.x with Dart 3.12+. Android Firebase configuration is loaded from
`android/app/google-services.json` by the Google Services Gradle plugin. Keep
that file local (it is gitignored); CI writes it from the
`FIREBASE_ANDROID_CONFIG_JSON` GitHub secret before building. The generated
`lib/firebase_options.dart` is not required for this Android-only app and must
not be committed.

## Setup

```bash
flutter pub get
```

## Run

Point the client at a local API. Ensure the ignored Android Firebase config
exists at `android/app/google-services.json` before running:

```bash
flutter run
```

Android emulator builds automatically use `http://10.0.2.2:8000` to reach the
host PC; web and desktop builds use `http://localhost:8000`. For a physical
Android device, override `API_BASE_URL` with the host PC's LAN address. On Windows, the repo-root
`emulator.bat` starts the `Medium_Phone_API_37.0` Android Virtual Device with
host GPU by default; set `MEDAIX_AVD_NAME` to choose another installed AVD. `api.bat` starts
the API in a separate shell. The emulator can reach the host API at
`http://10.0.2.2:8000`.

Start `api.bat` in one terminal, then run `emulator.bat` in another. The
emulator script builds the debug APK with the selected API port and checks
the local health endpoint. For another port, use `api.bat --port 8001`
and `emulator.bat --api-port 8001`. Both scripts also accept the
`MEDAIX_API_PORT` environment variable. Use `emulator.bat --no-build` to
reuse an APK built with the same API address.

Or at production:

```bash
flutter run --dart-define=API_BASE_URL=https://medaix.onrender.com
```

`API_BASE_URL` defaults to `http://10.0.2.2:8000` on Android emulators and to
`http://localhost:8000` on web and desktop, so it is only needed when targeting
something else. Release builds bake it in at compile time — see
`.github/workflows/app-build.yml`, which reads it from the `API_BASE_URL`
repository variable and fails the build if unset rather than shipping an APK
pointing at localhost.

### Build-time flags

| Flag | Default | Purpose |
| --- | --- | --- |
| `API_BASE_URL` | Android emulator: `http://10.0.2.2:8000`; web/desktop: `http://localhost:8000` | API root |
| Sprint gate | `7` | Fixed in `lib/core/features.dart` for debug and release; later sprint routes and tabs remain hidden |
| `MEDAIX_HEALTH_CONNECT` | `true` | Show the Health Connect connection and import controls (set to `false` to hide them) |
| `MEDAIX_FAKE_DATA` | `false` | Use in-memory fakes for reports and profile too (no backend needed) |
| `API_HEALTH_TIMEOUT` | `30` | Seconds to wait for one health probe |
| `API_HEALTH_ATTEMPTS` | `3` | Retries before reporting unreachable |
| `API_UPLOAD_ATTEMPTS` | `3` | Retries for upload / simplify / list calls |

Tag-triggered signed release builds set `MEDAIX_HEALTH_CONNECT=true`; the
import remains permission-gated on the device.

The timeout is generous because the free Render instance can take ~50s to wake
from sleep. See `lib/data/api/api_client.dart`.

## Test

```bash
flutter analyze
flutter test
```

## Update dialog and release notes

The home screen checks the latest published GitHub release and displays its
version and release notes once per app session. The update action opens the
release APK download in the browser. To prepare a release, match the tag to the
version in `pubspec.yaml`, add `../release-notes/vX.Y.Z.md`, and use the root
README release checklist. A local tag does not publish the release or show the
dialog to installed users; GitHub must publish the signed APK first.

## Layout

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | `ProviderScope` → `BootSplash` → `MaterialApp.router` (text scale clamped 0.8–2.0) |
| `lib/theme/app_colors.dart` | `AppColors` ThemeExtension — every colour token for dark and light — plus the locked `Brand` palette |
| `lib/theme/app_tokens.dart` | `AppSpace`, `AppRadius`, `AppSize`, `AppMotion`, `AppType` |
| `lib/theme/clay_tokens.dart` | `ClayTokens`, `ClayAccents`, `ClayDepth`, `context.clay`, and `context.accents` |
| `lib/theme/clay_surface.dart` | Shared surface depth painter for Soft Clay components |
| `lib/theme/app_theme.dart` | `AppTheme.light` / `.dark` built from the tokens; flat Material 3 component themes |
| `lib/core/features.dart` | `FeatureFlags` / `featuresProvider`: fixed Sprint 7 build gate |
| `lib/core/router.dart` | go_router: `StatefulShellRoute` with the tabs of the current sprint, nested sub-routes, short-path aliases, sign-in redirect and the onboarding gate (`AppShell`) |
| `lib/core/widgets/` | The component kit (`AppScreen`, `AppCard`, buttons, chips, `StatusLabel`, `ListRow`, `ProgressBar`, skeletons, `EmptyState`, `ErrorCard`, `OfflineBanner`, `AppSwitch`, `FloatingNav`, `QrCard`, `showToast`) |
| `lib/core/brand/brand.dart` | Brand lockup, tile mark, cold-start splash |
| `lib/core/connectivity.dart` | `isOfflineProvider` (connectivity_plus) behind the offline banner |
| `lib/core/update_checker.dart` | "Update available" check against GitHub releases; shown once per session from the shell |
| `lib/data/repositories.dart` | Riverpod providers wiring each repository interface to its implementation (`--dart-define=MEDAIX_FAKE_DATA=true` swaps reports/profile to fakes) |
| `lib/data/api/` | `ApiClient` (HTTP, retry/timeout) and the API-backed reports/profile repositories |
| `lib/data/fake/` | In-memory fakes: reports, meds, wellness, share, doctor match, insights, profile, settings |
| `lib/data/prefs/` | SharedPreferences-backed settings (theme mode, reminders, onboarding seen) |
| `lib/features/<feature>/{data,providers,ui}` | auth, onboarding, home, reports (list / upload / report / trends), meds (list / scan), wellness, doctor, share (QR / doctor portal), settings (settings / reminders), profile, gallery |
| `test/support/test_app.dart` | `testApp()`, `testAppAt(route)`, `testScreen(widget)` and zero-latency `fakeOverrides()` |
| `test/design_system_test.dart` | Palette, contrast, hit-target, theme-depth, and scoped-effect guards |

## Design system

Ink & Paper tokens with Soft Clay depth; the visual source of truth is
[`design/medaix-mockup.html`](../design/medaix-mockup.html) and the rules are in
[`engineering-guide.md`](../docs/engineering-guide.md) §3 with the implemented tokens documented in
[`docs/design-system.md`](../docs/design-system.md). In short:

- No `BackdropFilter` or blur. Clay shadows and gradients are scoped to the
  clay theme files; dark mode has no shadows and uses a subtle raised rim.
  Surfaces step from `background` → `surface` → `surfaceModal`.
- Calm cards use a 1 px light hairline. Automated content uses the solid tint and
  border in `theme/ai_surface.dart`; glow is reserved for a busy automated
  action button in dark mode.
- **One colour source.** Widgets read `context.colors.<token>`; there are no
  hex literals or `Colors.*` swatches outside `lib/theme/`, and
  `test/design_system_test.dart` fails if any appear.
- **Fonts** are bundled under `assets/fonts/` (SIL OFL licences alongside):
  Figtree for all UI text. Bundling instead of
  `google_fonts` keeps first paint deterministic offline and avoids a runtime
  download on a health app.
- **Icons** are Lucide via `lucide_icons_flutter`; status is never conveyed by
  colour alone (`StatusLabel` / `CardTag` pair an icon with text).
- **States.** Every screen ships Normal, Empty, Loading (skeleton), Error,
  Success, Offline, Permission-denied and Disabled states; copy is sentence
  case with action-named CTAs and errors always say whether data is safe.
- **Theme mode** (System / Light / Dark) persists in SharedPreferences and is
  chosen in Settings. The `/gallery` route (debug builds) renders the whole
  kit in both themes.
## Branding

`assets/logo.png` is the complete lockup (gradient tile, "MedAIx" wordmark,
"SMARTER CARE. BETTER LIVES." tagline). It is shown by the Flutter-side splash,
the sign-in screen, and the profile-loading gate. The launcher icon is the tile
only: Android clips adaptive icons to a circle or squircle and the Android 12+
system splash draws that icon, so the wordmark cannot fit there. Every bitmap
(launcher icons, `launch_image.png`, iOS `LaunchImage`, `assets/*.png`) is
kept in sync by `tool/generate_icons.py`; do not hand-edit them.
