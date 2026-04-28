extends RefCounted
class_name IsoTilesetBuilder
## Cyber-neon isometric [TileSet]: dark plating floor, cyan path conduit, build pads.

## Isometric cell bitmap + [TileMap] [code]tile_size[/code]. Author path/floor/cross PNGs at this exact size (or @2×, e.g. 256×128). Canvas must be **128×64 px** (2:1), not off-by-one on the diamond width.
const TILE_SIZE := Vector2i(128, 64)
## Fixed columns: grass, 4 straights, 4 CCW corners, 4 CW corners, build/start/end, tower pad, path cross (see [method build] [code]match[/code]).
const ATLAS_BASE_COLS := 18
## Optional floor variants: every [code].png[/code] / [code].webp[/code] in this folder becomes one extra atlas column after the base grid.
const SPACE_TILES_DIR := "res://assets/tiles/SPACE/"
## Optional decor: every [code].png[/code] / [code].webp[/code] in this folder becomes one atlas column after space variants (filename stem → atlas coord).
const DECOR_TILES_DIR := "res://assets/tiles/Decor/"
## Filled by [method build]: atlas coords [code](x, 0)[/code] for each file in [constant SPACE_TILES_DIR] (sorted). Empty if the folder is missing or has no textures.
static var last_built_space_atlas_coords: Array[Vector2i] = []
## Filled by [method build]: stem (no extension) → atlas [code]Vector2i(x, 0)[/code] for each file in [constant DECOR_TILES_DIR].
static var last_built_decor_id_to_atlas: Dictionary = {}
## Gutter between atlas columns/texture edge and tiles (avoids neighbor bleed when filtering). Must match [method build] packing.
const ATLAS_CELL_PADDING := 4
## When a bake source PNG is missing, fill the atlas slot with this void tone (check Output for errors) instead of magenta “placeholder” pixels.
const BAKE_MISSING_TEXTURE_VOID := Color(0.05, 0.04, 0.1, 1.0)
const FLOOR_TEXTURE_PATH := "res://assets/tiles/TileTest_2.png"
## Primary tower-pad bake; [member TOWER_PAD_TEXTURE_PATH_ALT] is tried if this file is absent.
const TOWER_PAD_TEXTURE_PATH := "res://assets/tiles/Tower_Pad_Tile.png"
const TOWER_PAD_TEXTURE_PATH_ALT := "res://assets/tiles/Tower_Pad_Tile_SQUARE_96px.png"
## Direction-authored straight source files (no runtime rotation): cols 1..4 = N,E,S,W.
const PATH_STRAIGHT_N_PATH := "res://assets/tiles/PATH/PATH_N.png"
const PATH_STRAIGHT_E_PATH := "res://assets/tiles/PATH/PATH_E.png"
const PATH_STRAIGHT_S_PATH := "res://assets/tiles/PATH/PATH_S.png"
const PATH_STRAIGHT_W_PATH := "res://assets/tiles/PATH/PATH_W.png"
## CCW corners: cols 5..8 = N->W, W->S, S->E, E->N.
const PATH_CCW_N_TO_W_PATH := "res://assets/tiles/PATH/PATH_CCW_N_TO_W.png"
const PATH_CCW_W_TO_S_PATH := "res://assets/tiles/PATH/PATH_CCW_W_TO_S.png"
const PATH_CCW_S_TO_E_PATH := "res://assets/tiles/PATH/PATH_CCW_S_TO_E.png"
const PATH_CCW_E_TO_N_PATH := "res://assets/tiles/PATH/PATH_CCW_E_TO_N.png"
## CW corners: cols 9..12 = N->E, E->S, S->W, W->N.
const PATH_CW_N_TO_E_PATH := "res://assets/tiles/PATH/PATH_CW_N_TO_E.png"
const PATH_CW_E_TO_S_PATH := "res://assets/tiles/PATH/PATH_CW_E_TO_S.png"
const PATH_CW_S_TO_W_PATH := "res://assets/tiles/PATH/PATH_CW_S_TO_W.png"
const PATH_CW_W_TO_N_PATH := "res://assets/tiles/PATH/PATH_CW_W_TO_N.png"
## Intersection / “X” cell (col 15). Same native cell size as other path PNGs when possible ([method _blit_png_into_iso_cell] [code]quarter_turns_cw = 0[/code]).
const PATH_CROSS_TEXTURE_PATH := "res://assets/tiles/PATH/PATH_CROSS.png"
## Set by [IsoLevel] before [method build]; when empty, [constant PATH_CROSS_TEXTURE_PATH] is baked into column 15.
static var path_cross_bake_path: String = ""
## Legacy compatibility flag. When [code]true[/code], CCW and CW banks are exchanged (5..8 <-> 9..12). Reset after [method build] so other callers get defaults.
static var swap_path_corner_lr_sources_for_next_build: bool = false

## When [code]true[/code], atlas columns 5..12 are all [constant PATH_CW_N_TO_E_PATH] (debug calibration).
## Set [code]false[/code] to restore mixed LEFT/RIGHT bake. Keep in sync with [member IsoLevel.path_debug_uniform_right_corner].
const DEBUG_CORNER_ATLAS_ALL_RIGHT_Q0 := false


## PNG/WebP for atlas baking: prefer [method load] on [code]res://[/code] so the **imported** asset (your art) is used, then disk paths.
static func _load_bake_source_image(res_path: String) -> Image:
	if res_path.is_empty():
		return null
	## Prefer raw source image bytes for atlas baking so import-time filtering/compression cannot introduce subpixel seams.
	var gp: String = ProjectSettings.globalize_path(res_path)
	if not gp.is_empty():
		var from_disk: Image = Image.load_from_file(gp)
		if from_disk != null and not from_disk.is_empty():
			return from_disk
	if res_path.begins_with("res://"):
		var tres: Resource = load(res_path)
		if tres is Texture2D:
			var from_tex: Image = (tres as Texture2D).get_image()
			if from_tex != null and not from_tex.is_empty():
				return from_tex
	var raw: Image = Image.load_from_file(res_path)
	if raw != null and not raw.is_empty():
		return raw
	return null


## One isometric cell as a diamond in **local space** around the cell center (same convention as
## [method TileMap.map_to_local]: origin at cell center; ignores per-tile [member TileData.texture_origin]).
## Order: top, right, bottom, left — matches [constant TILE_SHAPE_ISOMETRIC] + diamond-down layout.
static func cell_diamond_half_extents() -> Vector2:
	return Vector2(float(TILE_SIZE.x) * 0.5, float(TILE_SIZE.y) * 0.5)


static func cell_diamond_vertices_centered() -> PackedVector2Array:
	var h: Vector2 = cell_diamond_half_extents()
	return PackedVector2Array([
		Vector2(0.0, -h.y),
		Vector2(h.x, 0.0),
		Vector2(0.0, h.y),
		Vector2(-h.x, 0.0),
	])


## Same diamond scaled from the center (1 = flush with tile edges in map space).
static func cell_diamond_vertices_scaled(scale: float) -> PackedVector2Array:
	var v: PackedVector2Array = cell_diamond_vertices_centered()
	var out := PackedVector2Array()
	out.resize(v.size())
	for i in v.size():
		out[i] = v[i] * scale
	return out
## Floor base / viewport void; keep in sync with [code]project.godot[/code] [param environment/defaults/default_clear_color].
const VOID_BG_COLOR := Color(0.028, 0.022, 0.055, 1.0)

static func _list_space_texture_paths() -> PackedStringArray:
	var out := PackedStringArray()
	var dir: DirAccess = DirAccess.open(SPACE_TILES_DIR)
	if dir == null:
		return out
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var ext: String = file_name.get_extension().to_lower()
			if ext == "png" or ext == "webp":
				out.append(SPACE_TILES_DIR.path_join(file_name))
		file_name = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func list_space_texture_paths() -> PackedStringArray:
	return _list_space_texture_paths()


static func _list_decor_texture_paths() -> PackedStringArray:
	var out := PackedStringArray()
	var dir: DirAccess = DirAccess.open(DECOR_TILES_DIR)
	if dir == null:
		return out
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var ext: String = file_name.get_extension().to_lower()
			if ext == "png" or ext == "webp":
				out.append(DECOR_TILES_DIR.path_join(file_name))
		file_name = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func list_decor_texture_paths() -> PackedStringArray:
	return _list_decor_texture_paths()


static func build() -> TileSet:
	IsoPathTileCalibration.reload()
	var swap_lr: bool = swap_path_corner_lr_sources_for_next_build
	swap_path_corner_lr_sources_for_next_build = false
	var ccw_paths: Array[String] = [
		PATH_CCW_N_TO_W_PATH,
		PATH_CCW_W_TO_S_PATH,
		PATH_CCW_S_TO_E_PATH,
		PATH_CCW_E_TO_N_PATH,
	]
	var cw_paths: Array[String] = [
		PATH_CW_N_TO_E_PATH,
		PATH_CW_E_TO_S_PATH,
		PATH_CW_S_TO_W_PATH,
		PATH_CW_W_TO_N_PATH,
	]
	if swap_lr:
		var tmp: Array[String] = ccw_paths
		ccw_paths = cw_paths
		cw_paths = tmp
	last_built_space_atlas_coords.clear()
	last_built_decor_id_to_atlas.clear()
	var space_paths: PackedStringArray = _list_space_texture_paths()
	var decor_paths: PackedStringArray = _list_decor_texture_paths()
	var n_space: int = space_paths.size()
	var n_decor: int = decor_paths.size()
	var total_cols: int = ATLAS_BASE_COLS + n_space + n_decor
	var pad: int = ATLAS_CELL_PADDING
	var img_w: int = total_cols * TILE_SIZE.x + (total_cols + 1) * pad
	var img_h: int = TILE_SIZE.y + pad * 2
	var img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in range(ATLAS_BASE_COLS):
		var ox: int = pad + i * (TILE_SIZE.x + pad)
		var oy: int = pad
		var r := Rect2i(ox, oy, TILE_SIZE.x, TILE_SIZE.y)
		if DEBUG_CORNER_ATLAS_ALL_RIGHT_Q0 and i >= 5 and i <= 12:
			_blit_png_into_iso_cell(img, r, PATH_CW_N_TO_E_PATH, 0)
			continue
		match i:
			0:
				_paint_floor_plating(img, r)
			1:
				_blit_png_into_iso_cell(img, r, PATH_STRAIGHT_N_PATH, 0)
			2:
				_blit_png_into_iso_cell(img, r, PATH_STRAIGHT_E_PATH, 0)
			3:
				_blit_png_into_iso_cell(img, r, PATH_STRAIGHT_S_PATH, 0)
			4:
				_blit_png_into_iso_cell(img, r, PATH_STRAIGHT_W_PATH, 0)
			5:
				_blit_png_into_iso_cell(img, r, ccw_paths[0], 0)
			6:
				_blit_png_into_iso_cell(img, r, ccw_paths[1], 0)
			7:
				_blit_png_into_iso_cell(img, r, ccw_paths[2], 0)
			8:
				_blit_png_into_iso_cell(img, r, ccw_paths[3], 0)
			9:
				_blit_png_into_iso_cell(img, r, cw_paths[0], 0)
			10:
				_blit_png_into_iso_cell(img, r, cw_paths[1], 0)
			11:
				_blit_png_into_iso_cell(img, r, cw_paths[2], 0)
			12:
				_blit_png_into_iso_cell(img, r, cw_paths[3], 0)
			13:
				_paint_build_pad_tile(img, r)
			14:
				_paint_path_marker_tile(img, r, true)
			15:
				_paint_path_marker_tile(img, r, false)
			16:
				_paint_tower_pad_tile(img, r)
			17:
				var cross_path: String = path_cross_bake_path.strip_edges()
				if cross_path.is_empty():
					cross_path = PATH_CROSS_TEXTURE_PATH
				_blit_png_into_iso_cell(img, r, cross_path, 0)
			_:
				_paint_floor_plating(img, r)
	for k in range(n_space):
		var col: int = ATLAS_BASE_COLS + k
		var ox2: int = pad + col * (TILE_SIZE.x + pad)
		var oy2: int = pad
		var r2 := Rect2i(ox2, oy2, TILE_SIZE.x, TILE_SIZE.y)
		_blit_png_into_iso_cell(img, r2, space_paths[k], 0)
		last_built_space_atlas_coords.append(Vector2i(col, 0))
	for j in range(n_decor):
		var col_d: int = ATLAS_BASE_COLS + n_space + j
		var ox3: int = pad + col_d * (TILE_SIZE.x + pad)
		var oy3: int = pad
		var r3 := Rect2i(ox3, oy3, TILE_SIZE.x, TILE_SIZE.y)
		var dpath: String = decor_paths[j]
		_blit_png_into_iso_cell(img, r3, dpath, 0)
		var stem: String = dpath.get_file().get_basename()
		last_built_decor_id_to_atlas[stem] = Vector2i(col_d, 0)
	var tex := ImageTexture.create_from_image(img)
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = TILE_SIZE
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = TILE_SIZE
	## Without margins/separation, Godot assumes a tight grid at (0,0),([constant TILE_SIZE].x,0),… — our atlas inserts [constant ATLAS_CELL_PADDING]
	## gutters, so every column’s UV was shifted; the last column (tower pad) clipped/wrapped into the wrong pixels.
	src.margins = Vector2i(pad, pad)
	src.separation = Vector2i(pad, pad)
	for x in range(total_cols):
		src.create_tile(Vector2i(x, 0))
	ts.add_source(src, 0)
	return ts


## True when [param src] has the same width:height ratio as an iso cell ([constant TILE_SIZE]), e.g. 256×128 @2×.
static func _cell_texture_matches_tile_aspect(src: Image) -> bool:
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	if sw < 1 or sh < 1:
		return false
	return sw * TILE_SIZE.y == sh * TILE_SIZE.x


## Exact [constant TILE_SIZE], or same-aspect (e.g. @2× / @0.5×) scaled with nearest-neighbor to one texel per cell — no diamond UV warp.
static func _texture_as_cell_native(src: Image) -> Image:
	if src == null or src.is_empty():
		return null
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	if sw == TILE_SIZE.x and sh == TILE_SIZE.y:
		return src
	if _cell_texture_matches_tile_aspect(src):
		var dup: Image = src.duplicate()
		dup.resize(TILE_SIZE.x, TILE_SIZE.y, Image.INTERPOLATE_NEAREST)
		return dup
	return null


## Bilinear sample of [param src] with [param u01],[param v01] in 0…1 (reduces shimmer on high‑frequency intersection art in [method _paint_texture_into_iso_diamond]).
static func _sample_src_bilinear(src: Image, u01: float, v01: float) -> Color:
	var sw: int = maxi(1, src.get_width())
	var sh: int = maxi(1, src.get_height())
	var uf: float = clampf(u01, 0.0, 1.0) * float(maxi(1, sw - 1))
	var vf: float = clampf(v01, 0.0, 1.0) * float(maxi(1, sh - 1))
	var x0: int = clampi(int(floor(uf)), 0, sw - 1)
	var x1: int = clampi(x0 + 1, 0, sw - 1)
	var y0: int = clampi(int(floor(vf)), 0, sh - 1)
	var y1: int = clampi(y0 + 1, 0, sh - 1)
	var tx: float = uf - float(x0)
	var ty: float = vf - float(y0)
	var c00: Color = src.get_pixel(x0, y0)
	var c10: Color = src.get_pixel(x1, y0)
	var c01: Color = src.get_pixel(x0, y1)
	var c11: Color = src.get_pixel(x1, y1)
	var c0: Color = c00.lerp(c10, tx)
	var c1: Color = c01.lerp(c11, tx)
	return c0.lerp(c1, ty)


## Map a **square** (or rectangular) bitmap into the iso diamond footprint of [param rect] — same inverse UV as floor legacy art (e.g. 96×96 → [constant TILE_SIZE] cell).
static func _paint_texture_into_iso_diamond(img: Image, rect: Rect2i, src: Image, quarter_turns_cw: int = 0, bilinear: bool = false) -> void:
	if src == null or src.is_empty():
		return
	var cx: float = float(rect.position.x) + float(rect.size.x) * 0.5
	var cy: float = float(rect.position.y) + float(rect.size.y) * 0.5
	var hw: float = float(rect.size.x) * 0.5
	var hh: float = float(rect.size.y) * 0.5
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	if sw < 1 or sh < 1:
		return
	var q: int = ((quarter_turns_cw % 4) + 4) % 4
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			var px: float = float(x) + 0.5 - cx
			var py: float = float(y) + 0.5 - cy
			var man: float = absf(px) / maxf(0.001, hw) + absf(py) / maxf(0.001, hh)
			if man > 1.0:
				continue
			var nx: float = px / maxf(0.001, hw)
			var ny: float = py / maxf(0.001, hh)
			## Inverse diamond mapping (square / non-2:1 sources):
			## nx = u - v, ny = u + v - 1  =>  u = (nx + ny + 1)/2, v = (ny - nx + 1)/2
			var u: float = clampf((nx + ny + 1.0) * 0.5, 0.0, 1.0)
			var v: float = clampf((ny - nx + 1.0) * 0.5, 0.0, 1.0)
			if q == 1:
				var uu1: float = u
				u = 1.0 - v
				v = uu1
			elif q == 2:
				u = 1.0 - u
				v = 1.0 - v
			elif q == 3:
				var uu3: float = u
				u = v
				v = 1.0 - uu3
			if bilinear:
				img.set_pixel(x, y, _sample_src_bilinear(src, u, v))
			else:
				var sx: int = clampi(int(floor(u * float(sw - 1))), 0, sw - 1)
				var sy: int = clampi(int(floor(v * float(sh - 1))), 0, sh - 1)
				img.set_pixel(x, y, src.get_pixel(sx, sy))


## Load a PNG and place it in [param rect]: native 2:1 copy, else square→iso diamond UV (same as floor legacy).
static func _blit_png_into_iso_cell(img: Image, rect: Rect2i, res_path: String, quarter_turns_cw: int = 0, diamond_bilinear: bool = false) -> void:
	var src: Image = _load_bake_source_image(res_path)
	if src == null or src.is_empty():
		var syn: Image = IsoPathTileSynth.try_make_from_res_path(res_path)
		if syn != null and not syn.is_empty():
			src = syn
	if src == null or src.is_empty():
		push_error("IsoTilesetBuilder: missing texture at %s" % res_path)
		for y0 in range(rect.position.y, rect.position.y + rect.size.y):
			for x0 in range(rect.position.x, rect.position.x + rect.size.x):
				img.set_pixel(x0, y0, BAKE_MISSING_TEXTURE_VOID)
		return
	var q: int = ((quarter_turns_cw % 4) + 4) % 4
	var native: Image = _texture_as_cell_native(src)
	if native != null and q == 0:
		for ly in range(rect.size.y):
			for lx in range(rect.size.x):
				img.set_pixel(rect.position.x + lx, rect.position.y + ly, native.get_pixel(lx, ly))
		return
	_paint_texture_into_iso_diamond(img, rect, src, q, diamond_bilinear)


## Same mapping as [method _blit_png_into_iso_cell] but from an in‑memory [param src] (void mosaic outside the grid, etc.).
static func paint_src_image_into_iso_cell_rect(img: Image, rect: Rect2i, src: Image, quarter_turns_cw: int = 0) -> void:
	if src == null or src.is_empty():
		return
	var q: int = ((quarter_turns_cw % 4) + 4) % 4
	var native: Image = _texture_as_cell_native(src)
	if native != null and q == 0:
		for ly in range(rect.size.y):
			for lx in range(rect.size.x):
				img.set_pixel(rect.position.x + lx, rect.position.y + ly, native.get_pixel(lx, ly))
		return
	_paint_texture_into_iso_diamond(img, rect, src, q)


## Dark reflective plating + faint iso grid on diamond edges.
static func _paint_floor_plating(img: Image, rect: Rect2i) -> void:
	var floor_src: Image = _load_bake_source_image(FLOOR_TEXTURE_PATH)
	if floor_src == null or floor_src.is_empty():
		push_error("IsoTilesetBuilder: missing floor texture at %s" % FLOOR_TEXTURE_PATH)
		for y0 in range(rect.position.y, rect.position.y + rect.size.y):
			for x0 in range(rect.position.x, rect.position.x + rect.size.x):
				img.set_pixel(x0, y0, BAKE_MISSING_TEXTURE_VOID)
		return
	var native: Image = _texture_as_cell_native(floor_src)
	if native != null:
		for ly in range(rect.size.y):
			for lx in range(rect.size.x):
				var c: Color = native.get_pixel(lx, ly)
				img.set_pixel(rect.position.x + lx, rect.position.y + ly, c)
		return
	_paint_texture_into_iso_diamond(img, rect, floor_src)


## Tower locator pad: native 2:1 blit + optional centering, **or** square art (e.g. 96×96) via iso diamond UV like the floor.
static func _paint_tower_pad_tile(img: Image, rect: Rect2i) -> void:
	var pad_src: Image = _load_bake_source_image(TOWER_PAD_TEXTURE_PATH)
	if pad_src == null or pad_src.is_empty():
		pad_src = _load_bake_source_image(TOWER_PAD_TEXTURE_PATH_ALT)
	if pad_src == null or pad_src.is_empty():
		push_error(
			"IsoTilesetBuilder: missing tower pad texture (tried %s and %s)"
			% [TOWER_PAD_TEXTURE_PATH, TOWER_PAD_TEXTURE_PATH_ALT]
		)
		for y0 in range(rect.position.y, rect.position.y + rect.size.y):
			for x0 in range(rect.position.x, rect.position.x + rect.size.x):
				img.set_pixel(x0, y0, BAKE_MISSING_TEXTURE_VOID)
		return
	var native: Image = _texture_as_cell_native(pad_src)
	if native != null:
		_center_native_into_cell_rect(img, rect, native)
		return
	_paint_texture_into_iso_diamond(img, rect, pad_src)


## Shift [param native] (exact [constant TILE_SIZE]) so the opaque bounding box is centered in the cell rect (matches floor/path diamond framing).
static func _center_native_into_cell_rect(img: Image, rect: Rect2i, native: Image) -> void:
	var tw: int = rect.size.x
	var th: int = rect.size.y
	var min_x: int = tw
	var min_y: int = th
	var max_x: int = -1
	var max_y: int = -1
	for ly in range(th):
		for lx in range(tw):
			if native.get_pixel(lx, ly).a > 0.08:
				min_x = mini(min_x, lx)
				min_y = mini(min_y, ly)
				max_x = maxi(max_x, lx)
				max_y = maxi(max_y, ly)
	if max_x < min_x:
		for ly in range(th):
			for lx in range(tw):
				img.set_pixel(rect.position.x + lx, rect.position.y + ly, native.get_pixel(lx, ly))
		return
	var cx_f: float = (float(min_x) + float(max_x)) * 0.5
	var cy_f: float = (float(min_y) + float(max_y)) * 0.5
	var tw_half: float = (float(tw) - 1.0) * 0.5
	var th_half: float = (float(th) - 1.0) * 0.5
	## Nearest-neighbor remap; **do not** clamp OOB — that smears edge colors into rectangles (read as "broken" iso cells).
	var clear := Color(0, 0, 0, 0)
	for ly in range(th):
		for lx in range(tw):
			var xi: int = int(floor(float(lx) + cx_f - tw_half + 0.5))
			var yi: int = int(floor(float(ly) + cy_f - th_half + 0.5))
			if xi < 0 or xi >= tw or yi < 0 or yi >= th:
				img.set_pixel(rect.position.x + lx, rect.position.y + ly, clear)
			else:
				img.set_pixel(rect.position.x + lx, rect.position.y + ly, native.get_pixel(xi, yi))


## Spawn (mint) vs goal (rose) — same diamond shape as path, distinct read at a glance.
static func _paint_path_marker_tile(img: Image, rect: Rect2i, is_start: bool) -> void:
	var cx: float = float(rect.position.x) + float(rect.size.x) * 0.5
	var cy: float = float(rect.position.y) + float(rect.size.y) * 0.5
	var hw: float = float(rect.size.x) * 0.5
	var hh: float = float(rect.size.y) * 0.5
	var void_c := Color(0.015, 0.02, 0.045, 1.0)
	var core: Color
	var core_soft: Color
	var rim_accent: Color
	if is_start:
		core = Color(0.15, 0.98, 0.72, 1.0)
		core_soft = Color(0.06, 0.42, 0.38, 1.0)
		rim_accent = Color(0.1, 0.72, 0.55, 1.0)
	else:
		core = Color(1.0, 0.32, 0.58, 1.0)
		core_soft = Color(0.45, 0.08, 0.22, 1.0)
		rim_accent = Color(0.85, 0.15, 0.38, 1.0)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			var px: float = float(x) + 0.5 - cx
			var py: float = float(y) + 0.5 - cy
			var man: float = absf(px) / maxf(0.001, hw) + absf(py) / maxf(0.001, hh)
			if man > 1.0:
				continue
			var c: Color = void_c
			if man < 0.35:
				var k: float = 1.0 - man / 0.35
				c = void_c.lerp(core, pow(k, 1.75))
			elif man < 0.55:
				c = void_c.lerp(core_soft, smoothstep(0.35, 0.55, 1.0 - man))
			elif man < 0.82:
				c = void_c.lerp(core_soft, (0.82 - man) / 0.27 * 0.25)
			if man > 0.78:
				var e: float = smoothstep(0.78, 1.0, man)
				c = c.lerp(rim_accent, e * 0.42)
			var stripe: float = sin(float(x) * 0.55 + float(y) * 0.9) * 0.5 + 0.5
			if man < 0.5:
				c = c.lightened(stripe * 0.07)
			img.set_pixel(x, y, c)


## Build slot: dark pad + dual neon trim (cyan / magenta corners).
static func _paint_build_pad_tile(img: Image, rect: Rect2i) -> void:
	var cx: float = float(rect.position.x) + float(rect.size.x) * 0.5
	var cy: float = float(rect.position.y) + float(rect.size.y) * 0.5
	var hw: float = float(rect.size.x) * 0.5
	var hh: float = float(rect.size.y) * 0.5
	var base := Color(0.04, 0.035, 0.09, 1.0)
	var inner := Color(0.07, 0.06, 0.14, 1.0)
	var cy_trim := Color(0.2, 0.95, 1.0, 1.0)
	var mg_trim := Color(0.95, 0.25, 0.9, 1.0)
	var steel := Color(0.12, 0.15, 0.22, 1.0)
	var bolt := Color(0.2, 0.24, 0.32, 1.0)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			var px: float = float(x) + 0.5 - cx
			var py: float = float(y) + 0.5 - cy
			var man: float = absf(px) / maxf(0.001, hw) + absf(py) / maxf(0.001, hh)
			if man > 1.0:
				continue
			var c: Color = base.lerp(inner, smoothstep(0.0, 0.75, 1.0 - man) * 0.4)
			if man < 0.62:
				var panel_band: bool = (x - rect.position.x) % 10 == 0 or (y - rect.position.y) % 5 == 0
				if panel_band:
					c = c.lerp(steel, 0.2)
				var near_corner: bool = absf(px) > hw * 0.25 and absf(py) > hh * 0.25 and absf(px) < hw * 0.44 and absf(py) < hh * 0.44
				if near_corner:
					c = c.lerp(bolt, 0.28)
			if man > 0.88:
				var e: float = smoothstep(0.88, 1.0, man)
				var use_cyan: bool = (px + py) > 0.0
				var trim: Color = cy_trim if use_cyan else mg_trim
				c = c.lerp(trim, e)
			img.set_pixel(x, y, c)


static func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
