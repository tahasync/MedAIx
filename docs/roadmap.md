# MedAIx Team Roadmap

A 32-week plan for two semesters and a three-person team. The team records Sprints 1–6 as complete; Sprint 7 is the next sprint. A sprint is marked complete when its stories meet the acceptance criteria and QA has recorded the evidence.

**Document owner:** Adil Hayat Khan (QA and documentation). Scrum tracking is
facilitated by Suleman Ahmad; Muhammad Taha Naeem owns Flutter frontend work.

## Team roles and Scrum cadence

| Person | Scrum role | Ownership |
|---|---|---|
| Suleman Ahmad | Scrum Master; backend and AI/ML lead | Facilitates Scrum ceremonies and Trello tracking; owns FastAPI, OCR/NLP, backend integrations, AI/ML services, database/API work, medicine and QR services, and backend performance. |
| Muhammad Taha Naeem | Flutter frontend lead | Owns Flutter architecture, all app screens, navigation, client-side integration, accessibility, and UX. |
| Adil Hayat Khan | QA, documentation, and deployment | Owns test planning and execution, regression/security/usability testing, project documentation, CI/CD workflows, and Render/Neon/Supabase configuration and deployment support. |

Suleman facilitates a 15-minute daily stand-up, sprint planning, review, and retrospective every two weeks, and advisor check-ins twice a month. Trello is the team’s source for story ownership, status, blockers, and the sprint burndown. The backlog is re-prioritized at sprint start using advisor feedback.

Taha’s delivery scope is Flutter frontend work. Adil owns QA, documentation, and deployment/CI configuration; Suleman owns backend and AI/ML delivery. Each person can coordinate and review the shared flow without transferring the primary ownership above.

## Done criteria for every story

Every story has Given/When/Then acceptance criteria and a named owner. Before QA signs off, each applicable screen or flow covers:

- Normal content, empty, loading, error, and success states.
- Offline recovery for flows that sync, with local data retained until synchronization.
- Permission explanation and a useful fallback when a permission is denied.
- Disabled states and first-use onboarding where applicable.
- Plain-language errors, a recovery action, and clear wording about whether user data is safe.
- Action-oriented button labels and a visible next step after success.
- Responsive layouts, accessibility, and supported light and dark themes.

Settings use **Preferences / Account / Help & Support**. Backend stories include authorization, ownership, validation, privacy, and failure-path tests. CI gates must pass before deployment; secrets stay in managed configuration and never enter the repository.

## Sprint status

| Sprint | Weeks | Focus | Status |
|---|---:|---|---|
| 1 | 1–2 | Report upload and OCR | Complete |
| 2 | 3–4 | Report simplification, authentication, profile, onboarding | Complete |
| 3 | 5–6 | Numeric results, alerts, and trends | Complete |
| 4 | 7–8 | Wellness logging | Complete |
| 5 | 9–10 | End-to-end integration | Complete |
| 6 | 11–12 | Defects, design consistency, advisor feedback | Complete |
| 7 | 13–14 | Buffer and hardening | Remaining — next |
| 8 | 15–16 | Semester 1 documentation and defense | Remaining |
| 9 | 17–18 | Medicine safety checker | Remaining |
| 10 | 19–20 | Medicine image scanner | Remaining |
| 11 | 21–22 | Doctor recommendation | Remaining |
| 12 | 23–24 | QR generation | Remaining |
| 13 | 25–26 | Doctor QR scan and notifications | Remaining |
| 14 | 27–28 | Full integration and security testing | Remaining |
| 15 | 29–30 | Usability testing and cloud deployment | Remaining |
| 16 | 31–32 | Final report, documentation, and submission | Remaining |

## Completed through Sprint 6

### Sprint 1 — Report upload and OCR

- **Suleman:** FastAPI upload and OCR processing for report images and PDFs.
- **Taha:** Flutter report capture/selection, upload progress, and recovery and result states.
- **Adil:** OCR and upload test plan, sample-based checks, and defect tracking.

### Sprint 2 — Simplification, profile, and onboarding

- **Suleman:** Report simplification and profile API/storage work.
- **Taha:** Sign-in integration, onboarding questionnaire, profile, report history, and simplified report screens.
- **Adil:** NLP output checks, profile CRUD tests, and sprint documentation.
- **Implementation note:** The repository currently uses Firebase Authentication. The Option A plan describes Supabase Auth instead; this is an architecture difference to resolve deliberately before any migration.

### Sprint 3 — Numeric results and trends

- **Suleman:** Numeric lab parsing, reference ranges, and the rule-based `/risk-trends` API.
- **Taha:** Result cards, trend overview, and per-marker history screens.
- **Adil:** Parser, range, alert, and trend regression coverage.

### Sprint 4 — Wellness tracking

- **Suleman:** Authenticated, account-scoped wellness API and server validation.
- **Taha:** Water, steps, movement, check-in, sleep, fasting preferences, weekly summary, and Health Connect client flow.
- **Adil:** API/UI checks for validation, ownership, offline states, and Health Connect behavior.

### Sprint 5 — Integration

- **All:** Connected upload, report review, profile, risk/trends, and wellness for the integrated flow.
- **Suleman:** API contract and service error handling.
- **Taha:** Screen-by-screen Flutter consistency and UX-state pass.
- **Adil:** Integrated regression testing and defect tracking.

### Sprint 6 — Defects, design consistency, and advisor feedback

- **All:** Closed the agreed Sprint 1–5 defects and incorporated advisor feedback.
- **Suleman:** Backend stability, API documentation, database connection handling, and migration checks.
- **Taha:** Ink & Paper and Soft Clay UI consistency; responsive onboarding chips; readable Wellness quick actions; safe-area clearance above the floating navigation; weekly-ring completion marker; report trends across two CBC reports; and Home summaries that show both high- and low-attention markers when available.
- **Adil:** QA/regression checks and documentation updates for the completed work.
- **Trend correction:** The Trends overview now shows available marker histories when two reports contain comparable values, even if there is no separate automated insight. Home copy now reflects available trend data instead of asking for an unnecessary additional report.
- **Phone verification (2 December 2026):** Debug build 0.2.1 (version code 12), built with Sprint 6 and Health Connect flags, was installed on the Pixel 4 while preserving app data. The phone showed two CBC reports and four marker trends; the weekly tick was positioned at the current day’s ring; the Wellness quick-action pills and sleep choices were readable; and the bottom Wellness content cleared the floating navigation at the scroll end. Home displayed “Your lab trends are ready” and “Compare values across 2 reports.” The regression suite now also checks a Home state containing both a high and a low marker. Two additional PDFs were uploaded to the isolated local SQLite database and parsed (14 and 18 values read); no report contents are recorded here.
- **Automated verification:** `flutter analyze --no-pub` found no issues; `flutter test --no-pub` passed 353 tests. The onboarding wrapping and large-text cases were verified by widget tests. On-device onboarding was not reset because doing so would erase the signed-in profile and local app data.
- **Limits of this verification:** The phone check used the existing two-report account and a debug build. It does not establish release-signing, production-service, or all permission-denial behavior.

## Remaining work

### Sprint 7 — Buffer and hardening (Weeks 13–14)

- **All:** Review defects and unfinished integration from Sprints 1–6; add no feature scope without team agreement.
- **Suleman:** Resolve backend/API stability items and confirm demo service readiness.
- **Taha:** Close remaining Flutter UX and accessibility defects.
- **Adil:** Consolidate QA evidence, open defects, and Semester 1 report material.
- **Exit check:** Team reviews the issue list, regression results, and Sprint 6 release gate.

### Sprint 8 — Semester 1 documentation and defense (Weeks 15–16)

- **All:** Prepare the upload → report review → trend → wellness demo.
- **Suleman:** Keep the demo API stable and prepare backend demonstration notes.
- **Taha:** Verify the app walkthrough and demo build.
- **Adil:** Assemble Semester 1 documentation and QA evidence.

### Sprint 9 — Medicine safety checker (Weeks 17–18)

- **Adil:** Source and validate interaction data, define test pairs, and lead QA.
- **Suleman:** Build the authenticated interaction API and backend data handling.
- **Taha:** Build medicine entry, multi-add, empty, warning, and recovery screens.

### Sprint 10 — Medicine image scanner (Weeks 19–20)

- **Suleman:** Integrate package recognition and medicine-name matching.
- **Taha:** Build camera capture, permission-denied fallback, loading, verified, and mismatch states.
- **Adil:** Test a reviewed medicine-photo set and record recognition limits.

### Sprint 11 — Doctor recommendation (Weeks 21–22)

- **Suleman:** Build rule-based specialist matching and its API contract.
- **Taha:** Show the recommendation and why the specialist was selected.
- **Adil:** Validate agreed scenarios and report match quality.

### Sprint 12 — QR generation (Weeks 23–24)

- **Suleman:** Build time-limited token generation, QR payload creation, and revocation.
- **Taha:** Build duration selection, QR display, success, and revoke screens.
- **Adil:** Define and run expiry, replay, revocation, and authorization tests.

### Sprint 13 — Doctor QR scan and notifications (Weeks 25–26)

- **Suleman:** Build scoped, read-only doctor access and audit logging.
- **Taha:** Build QR scanning/portal states and Settings using Preferences / Account / Help & Support.
- **Adil:** Own local-reminder and FCM QA/coordination, token lifecycle and permission tests, and initial privacy/security checks. Suleman owns backend notification endpoints; Taha owns the Flutter notification screens and client behavior.

### Sprint 14 — Full integration and security testing (Weeks 27–28)

- **Adil:** Lead privacy/security testing, authorization checks, usability-state audit, and QA sign-off.
- **Suleman:** Review API performance, database pooling, asynchronous work, and service behavior under load.
- **Taha:** Complete UI consistency, accessibility, and all applicable UX states across delivered screens.
- **All:** Run end-to-end testing of the agreed feature scope and close release-blocking defects.

### Sprint 15 — User testing and cloud deployment (Weeks 29–30)

- **Adil:** Run usability sessions with 5–10 users, summarize findings, and own CI/CD and deployment coordination.
- **Suleman:** Promote the tested API build, manage reviewed database migrations, and verify backend integration.
- **Taha:** Build and test the signed Android release on physical devices; provide Flutter build/analyze/test workflow requirements to Adil.

### Sprint 16 — Final report, docs, and submission (Weeks 31–32)

- **All:** Complete the final report, user guide, repository cleanup, and defense rehearsal.
- **Adil:** Assemble the university documentation package and QA/deployment evidence.
- **Suleman:** Finalize API documentation, backend runbook, and database migration/backup notes.
- **Taha:** Prepare the app walkthrough and frontend demonstration.

## Architecture alignment to verify

The Option A plan names Render for FastAPI, Neon as the sole relational database, Supabase Auth and private file storage, Firebase Cloud Messaging for push only, and GitHub Actions for checks/deployment. Current project evidence confirms Render/Neon, Firebase Authentication, and a Health Connect client flow. Supabase Auth/private Storage replacement and the server-side FCM lifecycle are not marked complete by this roadmap. The team should confirm this difference in sprint planning before treating those services as current architecture or changing authentication/storage.

- **Suleman:** Own backend contracts, Neon schema/migrations, record ownership, and server-side integration.
- **Taha:** Own Flutter sign-in, upload, notification, and permission UX/client integration.
- **Adil:** Own deployment configuration, CI/CD, secrets handling, and independent security/QA evidence.

Render hosts the API; Neon is the relational application database. Do not maintain duplicate application data in Supabase Postgres. Never place database URLs, service-role credentials, signing keys, or FCM service credentials in Flutter or tracked files. SQLite is reserved for isolated local tests.

## Semester completion checklists

Track these separately from sprint status. A sprint’s “Complete” status does not imply a target, production integration, or release has been independently validated.

### Semester 1

- [ ] OCR accuracy recorded against an agreed sample set.
- [ ] Report simplification and profile CRUD validated.
- [ ] Upload, report view, and onboarding UX states signed off.
- [ ] Risk/trend behavior tested with representative multi-report data.
- [ ] Wellness logging and Health Connect checks recorded.
- [ ] Render/Neon integration and CI checks verified.
- [ ] Architecture decision recorded for Firebase Authentication versus the Option A Supabase Auth/private Storage target.

### Semester 2

- [ ] Medicine checker accuracy and safety cases accepted.
- [ ] Medicine scanner accuracy and permission fallback verified.
- [ ] Doctor recommendation accuracy reviewed.
- [ ] QR expiry, revocation, and access controls pass security tests.
- [ ] Local reminders and FCM are tested in foreground, background, terminated, denied-permission, and offline states.
- [ ] Settings complete: Preferences / Account / Help & Support.
- [ ] UX state checklist signed off on every delivered screen.
- [ ] Load, security, and user testing evidence recorded.
- [ ] Signed release, deployment, backup/restore, final report, and submission completed.
