# Health Connect setup

**Accountability:** Muhammad Taha Naeem owns the Flutter permission and import
flow; Suleman Ahmad owns related API behavior; Adil Hayat Khan owns device,
privacy, and release-readiness verification.

## Current implementation

The optional integration is behind `MEDAIX_HEALTH_CONNECT` and is disabled by
default. It requests Health Connect `READ_STEPS` only. When connected, MedAIx
reads the current local day's aggregated step total while the app is in the
foreground and replaces that day's imported entry at most once every five
minutes. Manual step entries remain separate. Disconnecting revokes the app's
Health Connect permission and stops imports; it does not remove previously
imported MedAIx entries. **Delete imported steps** removes those entries from
the signed-in MedAIx account.

Android requires API 26 to build this integration and the package compiles
against API 37. Health Connect itself is available on Android 9 / API 28 and
later. On Android 13 and earlier, the Health Connect app must be installed.

## Owner tasks before enabling the build flag

- Review the Health Connect disclosure and privacy policy. The permission
  rationale and permission-usage route must lead users to the published policy.
- Complete the Health Connect declaration and permission review in Google
  Play Console before publishing a build that requests Health Connect access.
- Confirm the data-use description matches this implementation: daily steps
  are read only, synced to the signed-in MedAIx account, and can be removed
  with **Delete imported steps**. Do not describe other Health Connect data as
  collected.
- Test on physical Android 13 and Android 14+ phones with Health Connect
  present, missing, permission granted, permission denied, and permission
  revoked. Confirm manual steps do not double count and deleting imported
  totals leaves manual wellness entries intact.
- Keep `MEDAIX_HEALTH_CONNECT` false until the physical-device checks above
  are complete.

No credential, service-account key, or signing material belongs in this file.
