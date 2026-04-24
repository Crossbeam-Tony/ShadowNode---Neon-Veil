extends RefCounted
class_name IsoPathTileCalibration
## Optional tuning for path atlas picks without recompiling. Edit [code]user://iso_path_tile_calibration.json[/code]
## (create it if missing) or press **F9** / **Shift+F9** in-game to cycle offsets and auto-save.
##
## Example file:
## [codeblock]
## {
##   "left_corner_slot_offset": 0,
##   "right_corner_slot_offset": 0,
##   "swap_straight_atlas_columns": false,
##   "swap_left_right_corner_bands": false
## }
## [/codeblock]
##
## - [code]left_corner_slot_offset[/code] / [code]right_corner_slot_offset[/code]: add 0–3 to the slot index within the LEFT (cols 3–6) or RIGHT (7–10) bank after the fixed (d_in,d_out) table picks a tile.
## - [code]swap_straight_atlas_columns[/code]: swap STRAIGHT_A vs STRAIGHT_B for the same grid step.
## - [code]swap_left_right_corner_bands[/code]: remap **CW** corners between LEFT/RIGHT banks (legacy tuning). **CCW** picks always stay on LEFT columns — use [method apply_left_corner_atlas_for_ccw] — so this flag does not affect left turns.

const USER_JSON_PATH: String = "user://iso_path_tile_calibration.json"

static var _left_slot_offset: int = 0
static var _right_slot_offset: int = 0
static var _swap_straight_ab: bool = false
static var _swap_corner_lr_bands: bool = false


static func reload() -> void:
	_left_slot_offset = 0
	_right_slot_offset = 0
	_swap_straight_ab = false
	_swap_corner_lr_bands = false
	if not FileAccess.file_exists(USER_JSON_PATH):
		return
	var f: FileAccess = FileAccess.open(USER_JSON_PATH, FileAccess.READ)
	if f == null:
		return
	var txt: String = f.get_as_text()
	f.close()
	var data: Variant = JSON.parse_string(txt)
	if typeof(data) != TYPE_DICTIONARY:
		return
	var d: Dictionary = data as Dictionary
	_left_slot_offset = clampi(int(d.get("left_corner_slot_offset", 0)), 0, 3)
	_right_slot_offset = clampi(int(d.get("right_corner_slot_offset", 0)), 0, 3)
	_swap_straight_ab = bool(d.get("swap_straight_atlas_columns", false))
	_swap_corner_lr_bands = bool(d.get("swap_left_right_corner_bands", false))


static func save() -> void:
	var d: Dictionary = {
		"left_corner_slot_offset": _left_slot_offset,
		"right_corner_slot_offset": _right_slot_offset,
		"swap_straight_atlas_columns": _swap_straight_ab,
		"swap_left_right_corner_bands": _swap_corner_lr_bands,
	}
	var f: FileAccess = FileAccess.open(USER_JSON_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("IsoPathTileCalibration: could not write %s" % USER_JSON_PATH)
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()


static func cycle_left_offset() -> void:
	_left_slot_offset = (_left_slot_offset + 1) % 4
	save()
	reload()


static func cycle_right_offset() -> void:
	_right_slot_offset = (_right_slot_offset + 1) % 4
	save()
	reload()


static func debug_summary() -> String:
	return "path cal L+%d R+%d swapAB=%s swapLR=%s → %s" % [
		_left_slot_offset,
		_right_slot_offset,
		_swap_straight_ab,
		_swap_corner_lr_bands,
		USER_JSON_PATH,
	]


## After the fixed directed-turn table returns a corner atlas coord, apply band offsets / L↔R swap.
static func apply_corner_atlas(atlas: Vector2i) -> Vector2i:
	var x: int = atlas.x
	var y: int = atlas.y
	if x >= 3 and x <= 6:
		var k: int = x - 3
		if _swap_corner_lr_bands:
			x = 7 + ((k + _right_slot_offset) % 4)
		else:
			x = 3 + ((k + _left_slot_offset) % 4)
		return Vector2i(x, y)
	if x >= 7 and x <= 10:
		var k2: int = x - 7
		if _swap_corner_lr_bands:
			x = 3 + ((k2 + _left_slot_offset) % 4)
		else:
			x = 7 + ((k2 + _right_slot_offset) % 4)
		return Vector2i(x, y)
	return atlas


## [param atlas] must be a **LEFT** bank coord (cols 3–6). Applies [member _left_slot_offset] only — never [member _swap_corner_lr_bands] (that would paint RIGHT/CW art on CCW cells).
static func apply_left_corner_atlas_for_ccw(atlas: Vector2i) -> Vector2i:
	var x: int = atlas.x
	var y: int = atlas.y
	if x >= 3 and x <= 6:
		var k: int = x - 3
		x = 3 + ((k + _left_slot_offset) % 4)
		return Vector2i(x, y)
	return atlas


## [param atlas_a] = column baked for grid ref [code](0,-1)[/code]; [param atlas_b] for [code](1,0)[/code] ([IsoTilesetBuilder] cols 1–2: UP-RIGHT / DOWN-LEFT vs UP-LEFT / DOWN-RIGHT straight art).
static func straight_atlas_for_iso_pick(use_straight_a: bool, atlas_a: Vector2i, atlas_b: Vector2i) -> Vector2i:
	var pick_a: bool = use_straight_a
	if _swap_straight_ab:
		pick_a = not pick_a
	return atlas_a if pick_a else atlas_b


## Legacy: [code]step.x == 0[/code] → A. Prefer [IsoLevel]’s [method TileMap.map_to_local]-based pick on isometric maps.
static func straight_atlas_for_step(step: Vector2i, atlas_a: Vector2i, atlas_b: Vector2i) -> Vector2i:
	return straight_atlas_for_iso_pick(step.x == 0, atlas_a, atlas_b)
