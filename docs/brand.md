# MedAIx Brand Identity & Android Implementation Guidelines

**Version:** 2027.1  
**Platform:** Android (Native Kotlin/Java & Flutter)  
**Brand Spelling:** `MedAIx` (exact casing required across all UI, manifests, strings, and Play Store metadata)  
**Tagline:** *AI Healthcare for a More Connected, Personalized Health Journey*

---

## 1. Visual System & Construction

* **Design Style:** Flat 2D vector geometry with precision-balanced over-under intersections. Zero drop shadows, gradients, bevels, or artificial 3D lighting.
* **Primary Symbol:** Four-directional interlocking ribbon mark combining a vertical Deep Navy loop (`#182346`) and a horizontal infinity-style Lavender loop (`#E6B8DC`).
* **Small-Scale Legibility:** Optical negative spaces and balanced ribbon widths ensure crisp clarity down to `24dp` and `32dp` status/notification and launcher sizes.
* **Typography:** Clean geometric sans-serif (`MedAIx` wordmark) with optical kerning between `d`, `A`, `I`, and `x`.

---

## 2. Android Color Tokens (`colors.xml` / Compose `Color.kt`)

| Token Name | Android Resource Name | Hex | RGB | Usage |
| :--- | :--- | :--- | :--- | :--- |
| **Deep Navy** | `medaix_navy` / `ic_launcher_background` | `#182346` | `rgb(24, 35, 70)` | Primary brand color, adaptive icon background, light-mode wordmark |
| **Lavender** | `medaix_lavender` | `#E6B8DC` | `rgb(230, 184, 220)` | Secondary accent, ribbon loop, dark-mode highlights |
| **Pure White** | `medaix_white` | `#FFFFFF` | `rgb(255, 255, 255)` | Dark-mode wordmark, monochrome dark-background icon |
| **Off-White Surface** | `medaix_surface_light` | `#F7F5FA` | `rgb(247, 245, 250)` | Light app surfaces and light header backgrounds |

---

## 3. Android Asset Manifest (`MedAIx_Brand_Assets.zip`)

* **Adaptive Foreground Layer:** `Android/medaix-android-adaptive-foreground.png` (`108dp` canvas with symbol centered inside the `66dp` safe zone)
* **Adaptive Background Layer:** `Android/medaix-android-adaptive-background.png` (solid `#182346` Deep Navy)
* **Adaptive Icon XML:** `Android/res/mipmap-anydpi-v26/ic_launcher.xml`
* **Color Resources XML:** `Android/res/values/colors.xml`
* **Flutter Launcher Config:** `Android/flutter_launcher_icons.yaml`
* **Play Store & Legacy Master Icon (`1024x1024`):** `PNG/medaix-app-icon-dark-1024.png`
* **In-App Vector Symbols & Wordmarks:**
  * `SVG/medaix-symbol.svg` (Primary two-tone symbol)
  * `SVG/medaix-symbol-navy.svg` / `SVG/medaix-symbol-white.svg` / `SVG/medaix-symbol-black.svg` (Monochrome variants)
  * `SVG/medaix-horizontal.svg` & `SVG/medaix-horizontal-dark.svg` (Header & splash lockups)
  * `SVG/medaix-stacked.svg` (Centered onboarding/splash lockup)

---

## 4. Android Engineering Rules

1. **Preserve the `66/108` Adaptive Safe Zone:** Do not zoom, crop, or stretch `medaix-android-adaptive-foreground.png`. All OEM launcher masks (circle, squircle, rounded square, teardrop) rely on the `108dp` outer canvas padding.
2. **Unified `ic_launcher` & `ic_launcher_round`:** Both `@mipmap/ic_launcher` and `@mipmap/ic_launcher_round` in `res/mipmap-anydpi-v26/` must reference the same foreground and background resources so round and squircle launchers look consistent.
3. **Legacy Pre-API 26 Fallbacks:** Regenerate raster fallbacks from `PNG/medaix-app-icon-dark-1024.png` across `mipmap-mdpi` (`48px`), `mipmap-hdpi` (`72px`), `mipmap-xhdpi` (`96px`), `mipmap-xxhdpi` (`144px`), and `mipmap-xxxhdpi` (`192px`).
4. **Vector Drawables for In-App UI:** Convert `SVG/medaix-symbol.svg` and `SVG/medaix-horizontal.svg` to Android Vector Drawables (`res/drawable/ic_medaix_*.xml`) rather than bundling oversized PNGs in layouts.