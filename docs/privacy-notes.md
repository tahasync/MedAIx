# On-device privacy notes

**Accountability:** Adil Hayat Khan maintains privacy documentation and QA
evidence; Suleman Ahmad owns API-side data handling; Muhammad Taha Naeem owns
Flutter-side data flows and user controls.

## Wellness data

Water, steps, movement, check-in scores, optional check-in notes, and sleep
duration are stored as account-scoped Wellness data by the API. Check-in notes
and sleep duration are not part of the habit-score formula. The app does not
put these details in notifications or diagnostic messages. The current app has
no Wellness export flow.

Fasting preferences, chosen time windows, and per-day flags are stored on the
device in `SharedPreferences`; they are not sent to the API. Enabling fasting
does not use location or calculate times from a calendar. The local health-data
clear operation removes the Wellness cache and device-only Wellness settings.

Health Connect is optional and disabled by default. With permission, the app
can import steps, sleep sessions and workouts. Sync attempts are normally
throttled to five-minute intervals. Background sync requires the additional
background-read permission. The app may store a source label for the
contributing device or service. Android widgets display daily totals and support
quick logging, including locally queued actions when offline. Users can
disconnect Health Connect or delete imported data. Deleting health data removes
the account's Wellness entries.

## Local storage

The app caches Wellness days, pending offline outbox entries, the selected
theme, and the onboarding completion flag in unencrypted `SharedPreferences` on
the device. Android cloud backup and device transfer are disabled for app data.
Signing out does not remove cached preferences. Deleting health data clears
account health records and the local Wellness cache and settings.

Do not include report photos or health details in support email.
