# Next Manual Test Checklist

This checklist is the shortest path to verify the new visual pipeline.

## 1) Drop-in Asset Convention (No Inspector Wiring Needed)

If you place these files, runtime will auto-load them:

- `res://assets/towers/basic_gunner_base_l1.png`
- `res://assets/towers/basic_gunner_base_l2.png`
- `res://assets/towers/basic_gunner_base_l3.png`
- `res://assets/towers/basic_gunner_turret_l1.png`
- `res://assets/towers/basic_gunner_turret_l2.png`
- `res://assets/towers/basic_gunner_turret_l3.png`
- `res://assets/projectiles/basic_bullet.png`
- `res://assets/enemies/worm_head.png`

If any are missing, current vector visuals continue as fallback.

## 2) Path Tile Rendering Setup (One-Time)

In `Level` node Inspector:

- `use_path_tilemap_render` = true
- `path_tile_source_id` = your path tile source id in `TileMap_Path` tileset
- `path_tile_atlas_coords` = atlas coordinate of your dirt path tile

When `path_tile_source_id >= 0`, vector path preview is automatically disabled.

## 3) In-Game Validation Pass

- Generate/load a map and ensure path is still valid for worm movement.
- Place a tower and confirm sprite towers rotate and shoot correctly.
- Confirm bullet sprite visibility at high speed.
- Confirm worm head sprite tracks direction.
- Spawn several waves and check readability with dense worm counts.

## 4) Regression Checks

- Save/load map still preserves wave config.
- Tower selection and upgrade UI still works.
- Start/Pause/Reset flow remains intact.

