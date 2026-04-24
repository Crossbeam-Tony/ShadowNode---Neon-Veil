# Retro-Modern Pixel Art Style Guide

This project uses a crisp top-down pixel art style inspired by high-readability tower defense visuals.

## Goals

- Preserve clarity when 200+ enemies are on screen.
- Keep silhouettes readable first, detail second.
- Use limited per-object palettes (4-8 colors).
- Maintain premium polish with controlled highlights and subtle dithering.

## Base Technical Rules

- **Runtime viewport (Godot `project.godot`)**: 640×360 with integer stretch to the device—good for performance and crisp pixels on mobile.
- **Layout / art “design size”** (tutorials, grid mockups, UI comps): 1280×720 at 2× the runtime base, or work directly in 360p—both are valid; keep exports and tests on the 640×360 base.
- Texture filtering: Nearest.
- Tower source size: 48x48 or 64x64.
- Worm head source size: 32x32.
- Worm body texture: seamless strip for `Line2D` tiling.
- Avoid noisy texture detail; prioritize clean clusters.

## Outline Rules

- External silhouette outline: 1-2 px dark line.
- Internal separations: dark local color instead of pure black.
- Reserve absolute black for deepest cuts only.

## Shading Rules

- Use 1-2 highlight tones per object.
- Keep midtone mass dominant (large readable shape blocks).
- Use dithering only in controlled transition areas.
- No blurry gradients.

## Master Palette Anchors

Use these as the core direction while building production palettes.

- Outline dark: `#0F1115`
- Secondary dark: `#1A1E24`
- Neutral light: `#E6E9EF`
- Hit flash core: `#FFF6B0`

### Grass Ramp

- `#1A5A2A`
- `#257A37`
- `#319948`
- `#4AB85F`
- `#76D984`
- `#A6F0B0`

### Dirt Ramp

- `#4E2F20`
- `#6A4129`
- `#865236`
- `#A66844`
- `#C97F5A`
- `#E39D76`

### Tower Accent Families

- Cannon: warm metal + orange accents.
- Ice: cyan/blue accents.
- Fire: red/orange accents.
- Sniper: olive/teal accents.

## Readability Checklist

Before accepting any sprite set:

- Can tower type be identified in under 0.5s?
- Can worm head direction be read instantly?
- Is projectile visibility high on both grass and dirt?
- Do effects communicate impact without obscuring units?
- Is readability preserved on smaller mobile viewport sizes?

