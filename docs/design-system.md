# MedAIx — Design System

**Accountability:** Muhammad Taha Naeem owns Flutter components and visual behavior; Adil Hayat Khan maintains the documentation and QA checklist.

The app's UI uses the **Ink & Paper** palette with a **Soft Clay + Bento**
surface system. The visual source of truth is
[`design/medaix-mockup.html`](../design/medaix-mockup.html);
the engineering rules are in [`engineering-guide.md`](engineering-guide.md) §3. This page
documents what is implemented in `app/lib/theme` and `app/lib/core/widgets`.
Decorative depth is restricted to the clay theme files and light navigation;
automated-action glow and skeleton shimmer retain their scoped exceptions. No
blur is used. The [`app/test/design_system_test.dart`](../app/test/design_system_test.dart)
fails the build if any come back.

## 1. Principles

- Depth uses tone and clay elevation: `background` → `surface` →
  `surfaceModal`. Calm light cards use a 1 px hairline; raised cards use the
  shared elevation tokens. Dark mode stays shadow-free and uses a subtle rim.
- Semantic colours come from `context.colors.<token>` (`AppColors` theme
  extension); the four Wellness accents come from `context.accents`.
  No hex literals or Material swatches outside `lib/theme/`.
- Status never by colour alone: `StatusLabel` / `CardTag` pair an icon and
  text with the colour.
- Plain, sentence-case copy; action-named CTAs; errors state data safety.
- Every screen ships its Normal, Empty, Loading, Error, Success, Offline,
  Permission-denied and Disabled states.
- Automated content uses the solid tint and 1.5 px border in
  `app/lib/theme/ai_surface.dart`; dark glow is limited to a busy automated
  action button.

## 2. Colour tokens (`AppColors`)

| Token | Dark | Light | Use |
| --- | --- | --- | --- |
| `background` | `#0E0D15` | `#EFEAEB` | canvas |
| `surface` | `#1E1D2B` | `#FCFAFA` | cards; light cards have a 1 px hairline |
| `surface2` | `#2A293C` | `#E4DEE2` | raised tiles, inputs, ghost buttons, chips, nav |
| `surfaceModal` | `#353449` | `#FFFFFF` | dialogs and bottom sheets |
| `primary` / `onPrimary` | `#B4BDEE` / `#0E0D15` | `#182346` / `#FFFFFF` | primary actions |
| `text` | `#F1EEF4` | `#15131C` | body and headings |
| `muted` | `#B2AEC3` | `#5B566A` | secondary text |
| `ai` / `aiFill` / `onAiFill` | `#E6B8DC` / `#9B4A8B` / `#FFFFFF` | `#7E3B70` / `#7E3B70` / `#FFFFFF` | automated content |
| `ok` / `warn` / `error` | `#6FCFAE` / `#E7B65C` / `#F58C9A` | `#17694F` / `#7F5200` / `#A8243B` | status icon and word |
| `hairline` / `outlineStrong` | `#383750` / `#8E8AA6` | `#DDD6DB` / `#767084` | dividers and visible boundaries |
| `viewfinder` / `scanFrame` | `#05050A` / `#BFA9BA` | same | scanner |
| `qrPaper` / `qrInk` | `#FFFFFF` / `#0E0D15` | same | QR tile |

The Ink & Paper palette uses a warm, brand-derived paper light canvas and an ink-based dark canvas. Plum distinguishes rule-based automated content. `aiTint` blends `ai` at 4% over `surface` in light mode and 10% in dark mode; `aiGlow` is `#409B4A8B`.

Contrast ratios use role over `background`, `surface`, `surface2`, and `surfaceModal`, in that order. Text roles meet 4.5:1; `outlineStrong` meets 3:1 on every layer.

| Light role | Background | Surface | Surface2 | Modal |
| --- | ---: | ---: | ---: | ---: |
| text | 15.45 | 17.69 | 13.88 | 18.39 |
| muted | 5.91 | 6.77 | 5.31 | 7.04 |
| primary | 12.90 | 14.76 | 11.59 | 15.35 |
| ok | 5.56 | 6.37 | 5.00 | 6.62 |
| warn | 5.67 | 6.49 | 5.10 | 6.75 |
| error | 5.92 | 6.78 | 5.32 | 7.05 |
| ai | 6.42 | 7.35 | 5.77 | 7.65 |

| Dark role | Background | Surface | Surface2 | Modal |
| --- | ---: | ---: | ---: | ---: |
| text | 16.81 | 14.44 | 12.34 | 10.51 |
| muted | 8.96 | 7.69 | 6.57 | 5.60 |
| primary | 10.54 | 9.05 | 7.73 | 6.59 |
| ok | 10.31 | 8.86 | 7.57 | 6.45 |
| warn | 10.34 | 8.88 | 7.59 | 6.47 |
| error | 8.37 | 7.19 | 6.15 | 5.23 |
| ai | 11.27 | 9.68 | 8.28 | 7.05 |

`onPrimary` on `primary`: 15.35:1 light, 10.54:1 dark. `onAiFill` on `aiFill`: 7.65:1 light, 5.61:1 dark. `outlineStrong` ranges from 3.58:1 to 4.75:1 in light mode and 3.64:1 to 5.83:1 in dark mode. `ai` / `text` / `muted` on `aiTint`: 6.92 / 16.65 / 6.37 light and 7.80 / 11.64 / 6.20 dark.

Depth uses tone: `background` → `surface` → `surfaceModal`. Automated cards use only `theme/ai_surface.dart`: solid `aiTint`, a 1.5 px `ai` border, and dark `aiGlow` on a busy automated action button. Dark mode has no black drop shadows. Status colour is paired with an icon and word.

Brand (logo only): Ink `#0E0D15`, Navy `#182346`, Steel `#3D5387`, Slate `#7C83AD`, Mauve `#BFA9BA`. `Brand` stays unchanged.
## 3. Spacing, radius, size (`AppSpace`, `AppRadius`, `AppSize`)

| Group | Values |
| --- | --- |
| Spacing | xxs 2 · xs 4 · sm 6 · md 8 · lg 12 · xl 16 · xxl 20 · xxxl 24 · huge 32; screen/card padding 18/20; card gap 12; chip gap 8; content max width 560 |
| Radius | card 28 · tile 24 · button / chip pill · icon tile 18 · nav 36 · input 16 · toast 18 · QR 20 |
| Hit targets | buttons / icon buttons / chips 48 · nav 64 tall, inset 14, five equal full-height slots (≥ 56 wide) with a 64 × 32 primary indicator behind the active icon and the label beneath · switch 52 × 30 |
| Other | progress bar 10 · icon tile 44 · empty-state tile 64 · QR 200 · viewfinder 300 |

## 4. Typography (`AppType`, bundled Figtree)

| Role | Size / weight | Theme slot |
| --- | --- | --- |
| h1 | 28 / 700, −0.4 tracking | `headlineMedium` |
| h2 | 19 / 600 | `titleLarge` |
| h3 | 16 / 600 | `titleMedium` |
| body | 15 / 400, line-height 1.45 | `bodyMedium` |
| small | 13 / 400 | `bodySmall` |
| button | 16 / 600 | `labelLarge` |

Figtree is shipped under `app/assets/fonts` (OFL) so first launch and offline
use render correctly; google_fonts is deliberately not used. The UI is tested
at 200 % text scale and 320 dp width.

## 5. Motion (`AppMotion`)

| Motion token | Use | Reduced motion |
| --- | --- | --- |
| fast 150 ms | Press feedback, banners | Zero duration |
| normal 200 ms | Switches, navigation, sheets, scan | Zero duration; scan pauses |
| slow 250 ms | State changes, score ring, progress | Zero duration |
| shimmer 1300 ms | Loading skeleton gradient | Static surface; ticker stops |
| scanSweep 2 s | Camera scan guide | Sweep stops |
| splashMinimum 1400 ms | Brand boot screen minimum | Delay skipped |
| toast 1800 ms | Message visibility | Not an animation |

All easing uses `AppMotion.curve` (`easeOut`). `AppMotion.of(context, d)` returns
zero when reduced motion is requested. Page transitions skip and sheets use the
normal token. `AppScreen` owns one lifecycle-aware shimmer ticker, shared by its
skeletons; each skeleton is isolated in a repaint boundary. Repeating motion
pauses when the app is backgrounded or its route is ticker-disabled.

`AppHaptics` is provided through Riverpod, defaults on, and can be disabled in
Settings → Haptic feedback. The device-local setting is loaded at app startup;
cues are rate limited to one every 60 ms.

| User event | Cue | Where it fires |
| --- | --- | --- |
| Primary button press | `tap` (light) | `PrimaryButton` |
| Tab change | `tap` (light impact) | `FloatingNav`; fires when the active tab changes |
| Chip, segmented/list-row selection | `select` | Shared selection widgets |
| Switch change | `toggle` (selection click) | `AppSwitch` |
| Pull-to-refresh trigger | `refresh` (light) | `AppScreen` |
| Report uploaded, profile saved, wellness entry logged | `success` (medium) | Feature controller/result |
| Delete/sign-out confirmation | `confirm` (medium) | Confirm button in sheet |
| Upload/profile save/wellness log failure | `error` (heavy) | One per surfaced failure |
| Offline banner, abnormal health value, scrolling, timer, loading | None | Passive state |

No `VIBRATE` permission is declared; Android system feedback behavior still
needs confirmation on a physical device.

## 5.1 Wellness patterns

- `HabitRing` shows the logged-habit score with a visible track and semantic
  value. Its surrounding copy says the score is based on habits logged here and
  is not a health assessment.
- `HabitTile` pairs a habit icon and label with its value, optional progress,
  status text, and quick actions. Fluid-limit entries omit the water goal and
  progress indicator. Pending entries say “Saved on this device.”
- `QuickAddChips` use consistent, minimum 48 dp action targets. Labels and
  semantic names identify the amount or activity being added.
- `WellnessWeekStrip` shows seven dates oldest first, with the latest date at
  the right. Each day has a full outer ring and an inner habit-score ring; the
  completed state also has a checkmark. It counts days logged and uses no
  streak language.
- `CheckInTile` presents five icon-and-word choices. Selection uses a 2 px
  primary border and selected semantics, without mood colours or thresholds.
  The optional note is capped at 200 characters. The supportive line appears
  only for “Very low”; its wording remains pending owner/advisor review.
- Sleep is a duration-only log. It has no ring, goal, or judging language.
- Fasting state is described as device-only. When active, habit goals pause;
  the fluid-limit rule continues to take precedence.
- Health Connect copy identifies step totals as the only imported data and
  provides connection, permission, availability, and deletion states.

Logging success uses one medium success cue. Undo uses one select cue after a
successful undo. A newly reached goal uses a once-per-day success cue. Viewing
passive progress does not trigger haptics.

## 5.2 Soft Clay foundations

`ClayDepth` defines `flat`, `calm`, `raised`, and `pressed` treatments.
`ClayTokens` is a theme extension available as `context.clay`; it owns the
light-mode shadow sets and the dark-mode rim token. Dark surfaces remain free
of shadows and gradients. `ClayAccents`, available as `context.accents`, holds
the Water, Steps, Movement, and Note tint/ink pairs. Accent ink, text, and
muted-text contrast is checked against each pair.

`ClaySurface` in `app/lib/theme/clay_surface.dart` is the only widget that
paints clay shadows, gradients, or dark raised rims. Light calm and raised
surfaces use two soft shadows and a faint directional gradient. Dark surfaces
use tonal fills; raised surfaces add a subtle top and leading rim. Existing
`Pressable` supplies interaction scale feedback. Ordinary cards and tiles
default to `calm`; Home, entry, and primary Wellness habit tiles opt into
`raised`. Calm depth also applies to report/history cards, profile, sharing,
settings, and legal content.

## 6. Component kit (`app/lib/core/widgets/widgets.dart`)

| Area | Widgets |
| --- | --- |
| Frame | `AppScaffold`, `AppScreen` (padding, offline banner, nav clearance, pull-to-refresh), `ScreenHeader`, `SectionTitle`, `ScreenSkeleton` |
| Surfaces | `AppCard` (`CardTone.surface` / `raised`), `CardTag`, `AiInsightCard`, `SummaryRow`, `QrCard` |
| Actions | `PrimaryButton`, `GhostButton`, `LinkButton`, `AppIconButton`, `TileButton`, `Pressable` |
| Selection & status | `AppChip`, `StatusLabel` (`ValueStatus`), `AppSwitch`, `IconTile`, `ListRow` / `ListRows` |
| Feedback | `ProgressBar`, `ScoreRing`, `SkeletonBox` / `SkeletonCard`, `EmptyState`, `ErrorCard`, `OfflineBanner`, `showToast`, `FadeIn`, `StateSwitcher` |
| Navigation | `FloatingNav` (the current sprint's tabs — 3 at Sprint 3, 5 when every epic has shipped; hidden during onboarding and when the keyboard is open) |

The `/gallery` route (debug builds, Settings → Help → Component gallery)
renders every component and Wellness example state in both themes as the
visual regression reference. Wellness examples use sample values and do not
save entries.

## 7. Guards

`app/test/design_system_test.dart` checks: palette equals the table above,
contrast thresholds, 48 dp targets for buttons / icon buttons / switches,
chip heights, nav item size, and that `lib/` contains no `BackdropFilter`,
`ImageFilter.blur`, unscoped `BoxShadow` (outside `app_tokens.dart`,
`ai_surface.dart`, `clay_tokens.dart`, and `clay_surface.dart`), gradients
(outside the shimmer and `clay_surface.dart`), hex colour literals outside
theme token files, or `Colors.*` swatches outside the theme.
