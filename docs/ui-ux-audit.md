# MedAIx UI and UX audit

## Follow-up review and fixes

The follow-up reviewed the signed-in Home, Reports, report detail, Wellness and Settings screens on the emulator in both themes. The earlier review also covered Upload and Trends. Authentication previews and feature-gated screens were reviewed separately as described below.

| Finding | Change |
| --- | --- |
| The `+250 ml water` action in the supplied screenshot was cramped against the Wellness hero text. | The action moves below the summary on narrow screens and with larger text. It fills the available width and can wrap. |
| The supplied Walk, Stretch and Other quick actions had cramped labels and uneven spacing. | Presets use complete labels, balanced columns and a full-width final action. They stack when text size or available width requires it. |
| The Steps quick action displayed a water unit. | Both step presets now explicitly show steps. |
| Report summary tiles had uneven heights. | Tiles in each row share a height and the row adapts to available width. |
| The Home habit score lacked a percent sign. | The score now includes the percent unit. |
| Health Connect attribution could imply that a manual entry came from a phone or watch. | Unknown sources are no longer labelled Phone. The source explanation identifies the latest sync and notes that totals can include manual entries. |

Regression coverage includes Wellness actions at 320 logical pixels and 200% text in both themes. The review used one emulator configuration. TalkBack, formal contrast measurement on-device, other launcher grids and live authentication were not exhaustively verified.

### Verification

- Flutter analysis passed and all 365 Flutter tests passed.
- The Sprint 6 debug APK built and installed on the connected Android emulator. The final Wellness hero, movement actions and step units were visually checked in light mode.
- The build still warns that `home_widget` and `workmanager_android` apply the Kotlin Gradle Plugin. The warning concerns future Flutter compatibility and did not block this build.

## Earlier audit baseline

## Scope and method

Reviewed the Flutter app on the running Android emulator in light and dark appearance, plus isolated sign-in and create-account previews in both themes using the existing fake test harness. The emulator was a single phone configuration with an existing signed-in session. The theme preference was returned to following the system after review.

Home, Reports, report detail, upload, Trends, a marker trend, Wellness and Settings were inspected visually. Authentication previews used a 390 × 844 test viewport. Test rendering can differ from the device, particularly for icons, fonts and asset loading. Onboarding, profile editing, reminders, support, medicine, doctor and sharing screens and native widgets received a source-level review. Some are feature-gated. Their live flows were not exercised. No real reports, accounts or health entries were created or changed for this audit.

## Summary

The visual system is cohesive across the two themes. Navigation and primary actions are generally recognizable, and health statuses include text and icons. The largest issues are truncated labels, limited space for wellness actions, and ambiguity in charts and extracted report summaries. Prioritize legibility and truthful presentation of incomplete report data.

## Findings

| Priority | Area | Evidence | Recommended improvement |
| --- | --- | --- | --- |
| High | Report detail | On the emulator, a report with zero values read displayed extracted page text under “In plain words.” Its summary also shortened the date-source label. | Show an explicit “No values recognized” state and explain how to retry with a clearer report. Only present a plain-language explanation when one is available. Let date-source text wrap. |
| High | Wellness | In both themes, the two-column Water and Steps cards show “Custom…” and the movement source appears as “Sync · He…”. | Let actions wrap or use a full-width action row. Show the complete source in an accessible detail view and use a short, meaningful label on the tile. Verify at narrow widths and enlarged text. |
| Medium | Reports list | Status text “All read values in ran…” is clipped in both themes, competing with long report titles. | Put status below the title and date, or give it a second line. Preserve the full status in both themes and for long titles. |
| Medium | Trends | A two-reading chart in both themes shows only endpoint axis values and a shaded band without an on-chart legend. Equal readings form a flat line. | Label the reference band and the measurement axis. Preserve the reading list as an alternative and test crowded dates, identical dates and single readings. |
| Medium | Home | Alert rows use a minus icon for some high and low readings. The status words carry the meaning, while the icon can suggest a direction or stability. | Separate trend direction from the high/low status. Use a consistent status symbol with a clear text label and reserve directional icons for actual changes. |
| Medium | Settings | The Health Connect explanation occupies a large card before its controls in both themes. When following the system, Dark appearance is disabled and its explanation is small. | Lead with connection status and action. Move device guidance into expandable help. Make the disabled theme control visibly disabled and explain how to change it. |
| Medium | Sign-up | The create-account preview is long, with password requirements, birth date, sex at birth and consent on one scrolling form. The subtitle promises under a minute. | Use the existing step language consistently, provide a progress indicator or split the form into short steps, and remove the time promise unless validated. Keep consent choices clear. |
| Medium | Sign-in | Sign-in and create-account are both visible in the mode switcher. Google is a separate action below the email form. Errors append the same account-change reassurance to all messages. | Preserve the clear mode switch, ensure Google remains reachable with the keyboard open, and provide specific recovery guidance for errors where possible. Check that the error is announced and visible. |
| Medium | Wellness week and check-in | On-device, week rings contain small marks and the check-in options wrap unevenly in the narrow layout. | Give each day a readable selected state and semantic label. Use a balanced wrap or list for check-in options, with adequate touch targets. |
| Medium | Navigation and scrolling | The floating navigation overlaps the visible lower edge while scrolling in Wellness and Reports. | Confirm the last item and its actions can scroll fully above the bar, including with large text and keyboard shown. Keep navigation out of the focused form area. |
| Low | Upload | The upload screen has clear scan and file options in both themes, but “OCR reads English text” uses a technical acronym. | Say “Text recognition supports English” and add brief guidance on report image quality where the user chooses a file. |
| Low | Theme consistency | Dark mode uses distinct primary-button color and readable light text. Light mode relies more on shadows and subtle surface changes. | Retain clear text and borders in both themes. Measure contrast for muted text, controls, focus and disabled states before release. |

## Screen coverage

| Screen or flow | Review | Notes |
| --- | --- | --- |
| Home | Device, light and dark | Quick actions and alert hierarchy are clear. Check status icon meaning and reconcile the presentation of latest readings with report dates. |
| Reports and report detail | Device, light and dark | List truncation and the zero-value report state need attention. Review original text and explanation switching with long content. |
| Upload | Device, light and dark | Scan and file choices are clear. Camera permission, file picker, scan failure and offline recovery were not exercised. |
| Trends and marker detail | Device, light and dark | Readings provide a text alternative to the chart. Test dense and identical dates and longer marker names. |
| Wellness | Device, light and dark | Quick actions are discoverable but cramped. Review logging sheets, source attribution and check-in at larger text sizes. |
| Settings | Device, light and dark | Theme state is understandable with supporting text. Health Connect could be more compact. |
| Sign-in and sign-up | Isolated widget previews, light and dark | Mode selection and primary actions are visually distinct. Review keyboard, validation, loading and error states on a physical device. Test icons and asset rendering on-device. |
| Onboarding and profile | Source only | Step labels, progress and skip options are present. Check required-field guidance, date picker, consent and long forms with large text. |
| Reminders and support | Source only | Device delivery is described. Verify time formatting, permission-denied recovery and support contact availability. |
| Medicine and scan | Source only, feature-gated | Manual entry is offered as an alternative to camera capture. Verify long medicine names, interaction results and camera-denied states. |
| Doctor and sharing | Source only, feature-gated | Duration, expiry and revocation are represented in the UI. Verify countdown readability, QR sizing and alternative text with large display settings. |
| Android widgets | Source only | Two native layouts exist. Verify labels, spacing, tap targets and text scaling on launcher grids in both system themes. |

## Accessibility and validation plan

1. Test at 320 dp and common phone widths with 200% text, display scaling and the keyboard open. Look for ellipses, clipped buttons and obscured content.
2. Check TalkBack reading order and labels for navigation, status labels, chart data, toggles, errors and quick actions. Verify focus returns after dialogs.
3. Measure text and control contrast in both themes, including muted text and disabled controls. Check touch targets and reduced-motion settings.
4. Exercise empty, loading, offline, error and populated states with synthetic data. Include unreadable reports, long labels, equal-date readings and a disconnected Health Connect source.
5. Review feature-gated flows and launcher widgets on supported Android versions and launcher sizes. Validate authentication and onboarding with a test account.

## Limits

This was a visual and source-level audit, with no formal contrast measurements, screen-reader session, user study or complete device matrix. Findings inferred from source are validation targets. The findings below describe the initial review before the subsequent polish pass.



## Sprint 7 resolution

The delivered scope retains the Sprint 6 feature gate. Report recovery now identifies unrecognized measurements and links to upload, report statuses wrap below titles, chart legends identify measurements and reference bands, and Home uses static alert symbols for high/low statuses. Settings presents Health Connect help in a disclosure, sign-up uses two steps, and upload guidance explains image quality. Device and advisor acceptance remain open.

Final verification passed `flutter analyze --no-pub` and all 365 `flutter test --no-pub` cases. The repository diff passed `git diff --check`.
