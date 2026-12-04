# CleanCruisers logo

**The idea:** the C is a road that comes to your door, and it ends in a gloss streak: the car is clean and shining.
The C stands for CleanCruisers. The road stands for "we come to you". The streak stands for the shine.

The symbol does not try to say "car wash at your doorstep" on its own. The tagline says it, so in public the
logo is used **with the tagline** (standee, vehicle, uniform, visiting card, splash). The symbol alone is for
the app icon and small spaces.

## Files

| File | Use |
|---|---|
| `logo_tagline.svg`, `logo_tagline_on_dark.svg`, `logo_tagline_mono_white.svg` | Main logo: standee, vehicle, print, website header |
| `logo_horizontal*.svg` | Without the tagline: where the work is already clear (inside the app, invoices) |
| `symbol.svg`, `symbol_on_dark.svg`, `symbol_mono_*.svg` | The symbol alone, 32 px and bigger |
| `symbol_simple.svg`, `app_icon_small.svg` | The symbol the app uses everywhere (no lane marks); `app_icon_small` is the round in-app logo |
| `app_icon_launcher.svg`, `app_icon_foreground.svg`, `splash*.svg` | App icon (square / Android adaptive) and splash: simple symbol, as big as the masks allow |
| `app_icon_green.svg`, `app_icon_dark.svg` | Icon tiles with the lane-mark symbol, for large marketing use |
| `splash*.svg` | Native splash art |
| `png/` | Rendered from the SVGs: launcher icon sources and ~6000 px logo PNGs |

For print, send the **SVG** (or a PDF made from it), never the PNG.

## Colours

| Name | Hex | Where |
|---|---|---|
| Brand green | `#1DE874` | Streak and "Cruisers" on dark, icon background |
| Ink | `#0B0F10` | Symbol and "Clean" on light |
| Deep green | `#0A8A42` | "Cruisers" on white (the brand green is too light to read on white) |
| Uniform green | `#14532D` | One-colour version on T-shirts and caps |

## Rules

- Leave clear space around the logo at least the height of the streak on every side.
- The symbol is never smaller than 16 px on screen or 10 mm in print; the tagline lockup never narrower than 40 mm.
- Embroidery: use the one-colour version at 50 mm wide or more so the lane marks stay at least 2 mm.
- Don't recolour the streak to anything but brand green or white, don't add shadows, gradients or outlines,
  don't stretch it, and don't put the sparkle (✦) back.

## Regenerate

```
python design/brand/make_logo.py design/brand assets/google_fonts/Manrope-ExtraBold.ttf assets/google_fonts/Manrope-SemiBold.ttf
```

Then render the PNGs (headless Chrome, transparent background), copy `app_icon_small` (in-app logo) to
`assets/images/logo.png`, and run `dart run flutter_launcher_icons` and `dart run flutter_native_splash:create`.

`explorations/` keeps the earlier directions (pin, drop, shine, C-spark, road v1–v4) and why they were dropped
is in the commit history.
