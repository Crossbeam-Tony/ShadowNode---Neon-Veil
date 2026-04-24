# Visual Overhaul Plan

## Objective

Transition from procedural/vector visuals to a cohesive retro-modern pixel art pipeline while keeping gameplay readability and mobile performance.

## Current State Summary

- Rendering and gameplay are stable.
- Visuals are mostly procedural (`Polygon2D`, `Line2D`, runtime textures).
- There is no production sprite pipeline yet.

## Phase Order

1. Foundation settings and style lock.
2. Terrain and path tile pipeline.
3. One vertical combat slice.
4. Full tower and worm set expansion.
5. UI kit and consistency pass.

## Phase 1: Foundation

- Lock style guide and palette references.
- Standardize asset directory layout.
- Keep all new assets imported with Nearest filtering.

## Phase 2: Terrain and Path

- Build 32x32 grass and dirt tileset.
- Create path transitions for corners, junctions, and wide lanes.
- Replace path visual from neon polyline look to tile-based visuals.

## Phase 3: Vertical Slice

- Implement one tower sprite set (cannon) with projectile and impact effects.
- Implement one worm variant (32x32 head + seamless body texture for `Line2D`).
- Validate readability under high enemy count.

## Phase 4: Expand Content

- Add ice, fire, sniper tower sets.
- Add worm variants (common, armored, elite) with color identity.
- Build unified projectile and explosion packs.

## Phase 5: UI and Polish

- Replace default UI visuals with pixel UI kit.
- Unify iconography, bars, counters, and panel styles.
- Tune VFX intensity and screen shake tiers for clarity.

## Definition of Done (Visual)

- All gameplay entities use cohesive pixel art language.
- No placeholder neon/vector-style visuals remain in core gameplay.
- Assets are readable at gameplay zoom and mobile scale.
- Performance remains stable with high spawn counts.

