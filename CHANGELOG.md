# Changelog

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
