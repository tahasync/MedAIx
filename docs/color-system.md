# MedAIx color system

**Accountability:** Muhammad Taha Naeem owns Flutter palette implementation; Adil Hayat Khan maintains this design documentation and its QA evidence.

This is the canonical UI palette for Flutter. The values live in `app/lib/theme/app_colors.dart`; widgets read them through `context.colors`. `Brand` remains unchanged and is reserved for logos and launcher artwork. The light palette uses warm paper derived from the brand palette, the dark palette uses brand ink, and plum marks rule-based automated surfaces. Project design rules are in [`engineering-guide.md`](engineering-guide.md) §3.

## UI tokens

| Token | Light | Dark |
|---|---|---|
| background | #EFEAEB | #0E0D15 |
| surface | #FCFAFA | #1E1D2B |
| surface2 | #E4DEE2 | #2A293C |
| surfaceModal | #FFFFFF | #353449 |
| text | #15131C | #F1EEF4 |
| muted | #5B566A | #B2AEC3 |
| primary / onPrimary | #182346 / #FFFFFF | #B4BDEE / #0E0D15 |
| ai | #7E3B70 | #E6B8DC |
| aiFill / onAiFill | #7E3B70 / #FFFFFF | #9B4A8B / #FFFFFF |
| ok | #17694F | #6FCFAE |
| warn | #7F5200 | #E7B65C |
| error | #A8243B | #F58C9A |
| hairline | #DDD6DB | #383750 |
| outlineStrong | #767084 | #8E8AA6 |

`aiTint` is `ai` at 4% over `surface` in light mode and 10% in dark mode. Scanner and QR tokens are unchanged.

`aiGlow` is `#409B4A8B` in both themes. Text roles meet 4.5:1 over all four surface layers; `outlineStrong` meets 3:1.

## Soft Clay accents

These accents are used through `context.accents`; each pair is a tint and its
matching ink for icons and headings.

| Accent | Light tint / ink | Dark tint / ink |
|---|---|---|
| Water | `#DCE4F5` / `#1F3A73` | `#1F2B4A` / `#B9C6F5` |
| Steps | `#D9EBE3` / `#14573F` | `#15372F` / `#9BE0C4` |
| Movement | `#F4DFD8` / `#7A3420` | `#40251F` / `#F2B9A6` |
| Note | `#EBDDE8` / `#5E2E56` | `#35263A` / `#E6BDD9` |

Accent ink, primary text, and muted text each meet 4.5:1 against every accent
tint. Status colours remain on standard surfaces and are not placed on accent
tints. `ClaySurface` paints the light-mode shadows and gradient; dark mode uses
tonal fills and a subtle rim for raised depth, without shadows or gradients.

## Contrast ratios

Each value is role over background, surface, surface2, and modal, in that order.

| Light role | Background | Surface | Surface2 | Modal |
|---|---:|---:|---:|---:|
| text | 15.45 | 17.69 | 13.88 | 18.39 |
| muted | 5.91 | 6.77 | 5.31 | 7.04 |
| primary | 12.90 | 14.76 | 11.59 | 15.35 |
| ok | 5.56 | 6.37 | 5.00 | 6.62 |
| warn | 5.67 | 6.49 | 5.10 | 6.75 |
| error | 5.92 | 6.78 | 5.32 | 7.05 |
| ai | 6.42 | 7.35 | 5.77 | 7.65 |

| Dark role | Background | Surface | Surface2 | Modal |
|---|---:|---:|---:|---:|
| text | 16.81 | 14.44 | 12.34 | 10.51 |
| muted | 8.96 | 7.69 | 6.57 | 5.60 |
| primary | 10.54 | 9.05 | 7.73 | 6.59 |
| ok | 10.31 | 8.86 | 7.57 | 6.45 |
| warn | 10.34 | 8.88 | 7.59 | 6.47 |
| error | 8.37 | 7.19 | 6.15 | 5.23 |
| ai | 11.27 | 9.68 | 8.28 | 7.05 |

`onPrimary` on `primary`: 15.35:1 light, 10.54:1 dark. `onAiFill` on `aiFill`: 7.65:1 light, 5.61:1 dark. `outlineStrong` ranges from 3.58:1 to 4.75:1 in light mode and 3.64:1 to 5.83:1 in dark mode. `ai` / `text` / `muted` on `aiTint`: 6.92 / 16.65 / 6.37 light and 7.80 / 11.64 / 6.20 dark.

## Layers and use

- Layer 0: `background`.
- Layer 1: `surface`; light-mode cards use a 1 px `hairline` border.
- Layer 2: `surfaceModal` for dialogs and bottom sheets.
- Dark mode has no drop shadows. Raised clay uses a tone-derived top/leading rim; light clay uses the depth shadows from `ClayTokens`.
- Automated content uses only `app/lib/theme/ai_surface.dart`: a solid `aiTint`, a 1.5 px `ai` border, and a dark `aiGlow` on a busy automated action button. Plum is reserved for automated content and is paired with its label or icon.
- `ok`, `warn`, and `error` use icons and words. On modal surfaces, status color is icon-only and the word uses `text`.
- Inputs and unselected chips use a visible fill or `outlineStrong` border.

## Brand palette (unchanged)

| Brand token | Hex | Use |
|---|---|---|
| `Brand.ink` | #0E0D15 | Logo artwork |
| `Brand.navy` | #182346 | Logo artwork and launcher |
| `Brand.steel` | #3D5387 | Logo artwork |
| `Brand.slate` | #7C83AD | Logo artwork |
| `Brand.mauve` | #BFA9BA | Logo artwork |

Do not use `Brand` constants as application UI tokens. Clay decorations are limited to the clay theme files; blur remains prohibited.
