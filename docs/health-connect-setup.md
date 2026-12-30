# Health Connect setup

**Accountability:** Muhammad Taha Naeem owns the Flutter permission and import
flow; Suleman Ahmad owns related API behavior; Adil Hayat Khan owns device,
privacy, and release-readiness verification.

## Current implementation

The connection controls are visible by default and can be hidden with
`MEDAIX_HEALTH_CONNECT=false`. MedAIx requests Health Connect access for steps,
sleep sessions and exercise sessions. It imports the current local day's steps
and workouts, plus sleep crossing the 18:00 local-day boundary. Manual wellness
entries remain separate. Background reads are scheduled when Android grants
the additional permission. Disconnecting stops future imports; it does not
remove previously imported entries. **Delete imported Health Connect data**
removes imported steps, sleep and workouts from the signed-in MedAIx account.

Android requires API 26 to build this integration and the package compiles
against API 37. Health Connect itself is available on Android 9 / API 28 and
later. On Android 13 and earlier, the Health Connect app must be installed.

## Before release

- Review the Health Connect disclosure and privacy policy. The permission
  rationale and permission-usage route must lead users to the published policy.
- Complete the Health Connect declaration and permission review in Google
  Play Console before publishing a build that requests Health Connect access.
- Confirm the data-use description matches this implementation: steps, sleep,
  and workouts are read only, synced to the signed-in MedAIx account, and can
  be removed with **Delete imported Health Connect data**.
- Test on physical Android 13 and Android 14+ phones with Health Connect
  present, missing, permission granted, permission denied, and permission
  revoked. Confirm manual steps do not double count and deleting imported
  totals leaves manual wellness entries intact.

No credential, service-account key, or signing material belongs in this file.
