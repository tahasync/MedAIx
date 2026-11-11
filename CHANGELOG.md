# Changelog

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
