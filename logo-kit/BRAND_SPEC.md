# Pastability — Finalized Brand & Logo System

## Selected Direction: Folded Copy-Slip P (Finalized v2)
Two stacked archival paper slips with a 45° peeled orange dog-ear corner, cobalt duplicate pass, crimson registration dash, and zero-blur black ink shadow—distilling physical cut/copy/paste craft into a scalable macOS mark.

## Color Specification (Verified Values)
| Role | Name | HEX | RGB | OKLCH | Approx. CMYK | Closest Pantone *(verify swatch)* |
|---|---|---|---|---|---|---|
| Ink / Stroke / Shadow | Archival Ink | `#141312` | `rgb(20, 19, 18)` | `oklch(0.187 0.003 67.7)` | `0/5/10/92` | Black 6 C |
| Front Paper Slip | Studio Paper | `#F6F3EC` | `rgb(246, 243, 236)` | `oklch(0.965 0.010 87.5)` | `0/1/4/4` | Warm Gray 1 C (tint) |
| Badge Ground | Warm Desk Mauve | `#9C8B8E` | `rgb(156, 139, 142)` | `oklch(0.653 0.021 5.6)` | `0/11/9/39` | 408 C |
| Back Copy Slip | Cobalt Label | `#2473D8` | `rgb(36, 115, 216)` | `oklch(0.564 0.172 256.8)` | `83/47/0/15` | 2727 C |
| Peeled Corner | Craft Orange | `#E87E24` | `rgb(232, 126, 36)` | `oklch(0.699 0.161 54.7)` | `0/46/84/9` | 158 C |
| Print Dash | Shear Crimson | `#C9372C` | `rgb(201, 55, 44)` | `oklch(0.557 0.185 28.8)` | `0/73/78/21` | 1797 C |

## Typography
- **Primary Wordmark:** Space Grotesk Bold (SIL OFL) · Title Case (`Pastability`) · tracking `-25`
- **System / Monospace UI:** SF Mono / IBM Plex Mono Bold (SIL OFL)

## Asset Files
- `pastability-icon-macos.svg` — 1024×1024 Apple HIG proportioned vector master
- `AppIcon.icns` — Complete macOS icon bundle (`16`–`1024 px`, `@1x`/`@2x`)
- `pastability-mono-black.svg` / `MenuBarIcon.png` / `MenuBarIcon@2x.png` — 18 pt monochrome menu-bar template icon
- `pastability-mono-white.svg` — Reversed 1-color symbol
- `pastability-lockup-horizontal.svg` — Horizontal symbol + wordmark lockup
- `../logo-concepts/v1/` — Alternate v1 concepts (`B` Notch-Cut Stamp, `C` 45° Sheared Print-Plate P, `D` Stacked Cut-Strip P) preserved for instant swapping if desired.

## Usage Guidelines
- **Clear space:** Maintain at least `0.25×` icon width around the badge.
- **Minimum size:** `16 px` full-color app icon; use the 1-color solid `pastability-mono` mark for `16–18 px` menu-bar / monochrome contexts.
- **Do not:** Add glossy gradients, stretch disproportionately, or place Craft Orange `#E87E24` directly on white without Archival Ink framing.
- **Trademark note:** Perform a formal trademark search before commercial distribution (not legal advice).

## Outfits

The logo can be changed in Settings, under Look. Every outfit keeps the folded slip in the same place, so the
silhouette stays recognizable at 16 pixels. The original stays on the app icon, the website and everything we publish.

| Outfit | File | Story |
| --- | --- | --- |
| Night Shift | `outfits/pastability-night.svg` | One window is still lit |
| Blueprint | `outfits/pastability-blueprint.svg` | The slip before anyone folded it |
| Sunday Comic | `outfits/pastability-sunday.svg` | Printed a little out of register |
| Al Dente | `outfits/pastability-noodle.svg` | You were always going to ask about the name |
| 8-Bit | `outfits/pastability-pixel.svg` | 22 squares across, no curves |

All of them are drawn in `design/logos.mjs` and written out by `node design/build.mjs`.

## Next

Five sketches in `next/`. The captions are all you get: *Somebody's in. It blinks back. Say nothing. Five minutes left.
There are two of them.*
