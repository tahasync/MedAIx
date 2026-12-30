# MedAIx brand assets

This folder contains the source PNG and SVG assets used by `tool/generate_icons.py`.
The current symbol and lockups come from the MedAIx brand asset pack.

## Colour tokens

| Token | Hex |
|---|---|
| Deep Navy | `#182346` |
| Lavender | `#E6B8DC` |
| Pure White | `#FFFFFF` |
| Off-White Surface | `#F7F5FA` |

## Main files

- `medaix-launcher-icon-1024.png`: full-bleed legacy launcher and store icon.
- `medaix-launcher-foreground-1024.png`: adaptive foreground with the supplied safe zone.
- `medaix-mark-512.png` and `medaix-mark-dark-512.png`: light and dark UI symbol sources.
- `medaix-lockup.png` and `medaix-lockup-dark.png`: light and dark horizontal logos.
- `medaix-symbol*.svg` and `medaix-horizontal*.svg`: vector masters.

Run `uv run --with pillow python tool/generate_icons.py` from the repository root
to regenerate the platform raster assets from these sources.
