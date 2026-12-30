# Changelog

## 0.2.6 — 2026-12-30

- Complete Sprint 7 buffer and hardening for the locked Sprint 1–6 feature scope.
- Refine two-step sign-up, password feedback and shared splash/account loading presentation.
- Document Neon Managed Better Auth and Firebase Google Sign-In alignment.
- Add report recovery guidance, readable status labels and trend chart legends.
- Refine Home alerts, Wellness actions, Health Connect settings, upload guidance and Android widget icon alignment.
- Record Semester 1 QA evidence and report chapters.

See [release notes](release-notes/v0.2.6.md).

## 0.2.5

- Refresh Android wellness widgets with branded surfaces, metric icons and quick actions.
- Center adaptive launcher icons within the Android safe zone.
- Align biomarker range markers and improve plain-language report summaries.
- Refine wellness cards, fasting time controls and bottom navigation clearance.
- Keep widget snapshots in sync with the active account and app lifecycle.
- Resolve Flutter analyzer findings and update related tests.

See [release notes](release-notes/v0.2.5.md).

## 0.2.4 — 2026-12-30

- Keep informational Dart lint findings visible in CI without failing the
  build. Warnings and errors still fail analysis.
- Rebuild the Android release with the corrected analysis gate.

See [`release-notes/v0.2.4.md`](release-notes/v0.2.4.md) for the user-facing
release notes.

## 0.2.3 — 2026-12-22

- Add Android hydration and Wellness Hub widgets with quick actions and offline
  queueing.
- Expand Health Connect imports to sleep and workouts, with source attribution
  and background sync when permission is granted.
- Improve report summaries, value explanations and trend chart labels.
- Refine Wellness actions, weekly progress, navigation clearance, fasting time
  selection and reminder settings.
- Refresh launcher assets and align build workflow defaults with Health Connect.

See [`release-notes/v0.2.3.md`](release-notes/v0.2.3.md) for the user-facing
release notes.

## 0.2.2 — 2026-12-02

- Fix onboarding choice wrapping, Wellness chip sizing and navigation overlap,
  and the weekly goal-completion marker.
- Show CBC trends across reports on Home and include high- and low-attention
  markers together when both are available.
- Align project documentation with the Scrum Master, Flutter frontend, and
  QA/documentation/deployment ownership agreed for the FYP team.
- Update the release workflow so a rebuilt tag replaces the existing APK asset.
- Run API tests and deployment checks for version tags, including `v0.2.2`.

See [`release-notes/v0.2.2.md`](release-notes/v0.2.2.md) for the user-facing
release notes.

## 0.2.1 — 2026-12-01

- Keep the Sprint 6 build gate and include optional Health Connect step import
  in signed release builds. The feature still requires the user's permission.
- Upgrade GitHub Actions dependencies to Node 24 compatible releases.

See [`release-notes/v0.2.1.md`](release-notes/v0.2.1.md) for the user-facing
release notes.

## 0.2.0 — 2026-12-01

- Restrict report OCR to English across the app and API; remove other OCR
  language data and selection paths.
- Improve backend report processing by skipping unused entity recognition for
  structured lab reports and reducing repeated OCR/NLP work.
- Complete the Wellness W5 gallery and documentation pass, with responsive
  component states and updated privacy notes.
- Improve sign-in token refresh handling and report upload recovery.
- Keep Health Connect step import optional and disabled by default; the Pixel 4
  check confirmed connection, permission, and local API integration, while a
  positive step total remains unverified because the device had no steps.

See [`release-notes/v0.2.0.md`](release-notes/v0.2.0.md) for the user-facing
release notes.

## 0.1.9 — 2026-12-01

- Refresh the Ink & Paper palette and improve layout, contrast, and responsive
  behavior across the app.
- Expand Wellness with habit progress cards, weekly rings, undo, daily check-ins,
  sleep logging, and device-only fasting settings.
- Add optional Health Connect daily step import; it remains disabled by default.
- Add authenticated wellness week and undo API routes without changing existing
  database columns.
- Update Android build requirements and Windows development scripts.

See [`release-notes/v0.1.9.md`](release-notes/v0.1.9.md) for the user-facing
release notes.

## 0.1.8 — 2026-11-29

- Improve the in-app update dialog with readable release-note formatting,
  installed and available version labels, direct APK download, and a
  **Remind me later** action.
- Normalize CBC result units for platelet and total WBC trend charts, including
  OCR variants and reports where the printed unit is missing.
- Use Firebase Authentication with Neon-backed account data, including account
  deletion and Firebase token verification.
- Improve OCR, biomedical parsing, report history, and app settings flows.

See [`release-notes/v0.1.8.md`](release-notes/v0.1.8.md) for the user-facing
release notes.

## 0.1.7 — 2026-11-11

- Improve OCR backend responsiveness by running image/PDF OCR outside the ASGI
  event loop and releasing rendered pages as they are processed.
- Cap PDF uploads at 20 pages and reject SQLite when the API is configured for
  production, preventing oversized scans and ephemeral production storage.
- Keep trend charts legible across single-result and multi-report scans, and
  display one-sided reference ranges.
- Prepare the signed APK release metadata and notes consumed by the in-app
  update dialog.

See [`release-notes/v0.1.7.md`](release-notes/v0.1.7.md) for the user-facing
release notes.
