extends Node2D
## Isometric TD level (2D only): real [TileMap] isometric tileset ([constant TileSet.TILE_SHAPE_ISOMETRIC]),
## [TileMapLayer] with Y-sort, shared [Node2D] YSort for towers / enemies / projectiles / map.
##
## Flow: [method _design_path_cells] defines the walkway; [IsoPathfinder] (AStarGrid2D) keeps a
## cell graph on that walkway so blocking path tiles can trigger [method _rebuild_enemy_path_curve].
## Enemies are [PathFollow2D] instances on [member _enemy_path] (and on [member _chrome_s1_path] for S1 Chrome Rats—rounded route); towers snap with
## [method TileMap.map_to_local] after [method TileMap.local_to_map].
## Debug: **F9** cycles path corner calibration (Shift+F9 = right bank); **F10** tower aim readout; **F11** CSV ([code]user://iso_tower_aim_debug.csv[/code]).

signal wave_progress(current: int, total_waves: int)
signal wave_traits_announced(current: int, traits: Array[String])
signal level_completed
signal run_state_changed(active: bool)
## Fired when the selected background sprite changes (map click, insert, clear). Empty string = none.
signal background_selection_changed(selected_id: String)

## Path walk uses [code]prev → curr → next[/code]. Corners: [code]d_out[/code] vs 90° CCW/CW from [code]d_in[/code]; **CW** → [constant ATLAS_PATH_RIGHT_*] + [method IsoPathTileCalibration.apply_corner_atlas]; **CCW** → [constant ATLAS_PATH_LEFT_*] + [method IsoPathTileCalibration.apply_left_corner_atlas_for_ccw] + optional 180° flip ([member path_ccw_left_bank_legacy_flip_180], [method _path_corner_tile_alternative_for_atlas]). [IsoTilesetBuilder]: straights col 1 = [path PATH_STRAIGHT_UP-RIGHT_DOWN-LEFT.png], col 2 = [path PATH_STRAIGHT_UP-LEFT_DOWN-RIGHT.png]. Corner PNGs on cols 3–6 / 7–10 follow [member path_corner_swap_lr_bake_sources] (default [code]false[/code] = keep each source in its matching bank; enable only if your atlas pack is legacy-swapped).
@export var grid_width: int = 48
@export var grid_height: int = 30
@export_range(2, 128, 1) var random_grid_cols_min: int = 20
@export_range(2, 128, 1) var random_grid_cols_max: int = 35
@export_range(2, 128, 1) var random_grid_rows_min: int = 15
@export_range(2, 128, 1) var random_grid_rows_max: int = 25
## Starting camera zoom (higher = closer). Use mouse wheel or +/- keys to change in-game.
@export var camera_zoom: float = 0.32
@export var zoom_min: float = 0.25
@export var zoom_max: float = 1.0
## Optional pixel-stable zoom ladder (snaps zoom to discrete steps). Off by default for smooth continuous zoom.
@export var zoom_snap_to_ladder: bool = false
## Ladder spacing when [member zoom_snap_to_ladder] is enabled; 0.0625 = 1/16x increments.
@export var zoom_ladder_step: float = 0.0625
## Per scroll notch; multiplicative (1.09 ≈ 9% in/out).
@export var zoom_scroll_factor: float = 1.0625
@export var zoom_key_step: float = 0.0625
## When true, Reset restores zoom to [member camera_zoom].
@export var reset_zoom_on_level_reset: bool = true
## When true, Reset recenters the camera on the map (clears pan).
@export var reset_pan_on_level_reset: bool = true
## Grow the walkable grid bounds (world px) before clamping the camera so the map never fully leaves view when panning / zooming.
@export var camera_keep_grid_visible_margin: float = 160.0
## Tiny world-space slack at the hard limit so panning feels natural while still keeping some grid in view.
@export var camera_min_grid_visible_world_margin: float = 16.0
## Touch: drag farther than this (px) counts as pan; shorter release = tap-to-build.
@export var touch_tap_max_drag_px: float = 22.0
@export var starting_cash: int = 200
@export var tower_cost: int = 55
@export var enemies_per_wave: int = 10
@export var total_waves: int = 5
@export var spawn_spacing_sec: float = 3.0
## Gold added per enemy kill (menu [code]map_worm_kill_reward[/code] overwrites when launching from map setup).
@export var enemy_kill_reward: int = 18
## Minimum Chebyshev distance from any path cell to allow a tower pad (1 = pads may touch the walkway cardinally/diagonally; 2 = one empty ring around the path).
@export_range(1, 4, 1) var tower_pad_min_chebyshev_from_path: int = 1
## Extra Chebyshev distance added on top of [member tower_pad_min_chebyshev_from_path].
@export var tower_pad_ring_gap: int = 0
## Nudges [PathFollow2D] samples from the cell diamond rim toward the map cell center so worms stay on the conduit art (world px; pair with path tile edge padding).
@export_range(0.0, 16.0, 0.5) var path_walk_edge_inset_px: float = 4.5
## Additive [Line2D] shader on the route — often clips / fights [TileMapLayer] under [YSort]; path tiles already draw the conduit.
@export var show_energy_path_glow: bool = false
## Baked into atlas column 15 ([constant ATLAS_PATH_CROSS]). Default matches directional path pack under [code]PATH/[/code]; override in the inspector if needed.
@export_file("*.png", "*.webp") var path_cross_texture_file: String = "res://assets/tiles/PATH/PATH_CROSS.png"
## When [code]true[/code], every 90° corner uses [constant ATLAS_PATH_RIGHT_0] (bake must use [constant IsoTilesetBuilder.DEBUG_CORNER_ATLAS_ALL_RIGHT_Q0]).
@export var path_debug_uniform_right_corner: bool = false
## When [code]true[/code], each [method _paint_tiles] logs every [member _path_cells] index, final atlas coord, and [code]d_in[/code]/[code]d_out[/code] for interior walkway cells (see Output).
@export var path_debug_log_atlas_picks: bool = false
## Bakes [path PATH_RIGHT_UP-LEFT_DOWN-RIGHT.png] into atlas cols 3–6 (CCW picks) and [path PATH_RIGHT_UP-RIGHT_DOWN-LEFT.png] into cols 7–10 (CW). Enable only for legacy packs that were authored with left/right sources swapped (requires scene reload / tileset rebuild).
@export var path_corner_swap_lr_bake_sources: bool = false
## Legacy [code]PATH_LEFT.png[/code] needed a 180° tile transform on LEFT-bank atlas (cols 3–6) for CCW turns. Baked replacement art is usually already iso-aligned — keep **off** (default) or CCW corners can look like tiny/wrong tiles. Enable if CCW elbows look mirrored.
@export var path_ccw_left_bank_legacy_flip_180: bool = false
## Dev: ignore menu / library / random path and use a small map: one **CW** then **two** **CCW** corners; pushes into [PathGrid]. Leave **off** for normal play ([member _design_path_cells] / library maps).
@export var dev_force_single_cw_right_turn_path: bool = false
## With [member dev_force_single_cw_right_turn_path]: [code]0[/code] west start E→S [constant ATLAS_PATH_RIGHT_3]; [code]1[/code] south start N→E [constant ATLAS_PATH_RIGHT_0]; [code]2[/code] north start S→W [constant ATLAS_PATH_RIGHT_2]; [code]3[/code] east start W→N [constant ATLAS_PATH_RIGHT_1].
@export_range(0, 3, 1) var dev_cw_corner_path_variant: int = 0
## Written by [StartMenu] before [code]change_scene_to_file(Main)[/code]; must match [member StartMenu.pending_iso_map_file].
const PENDING_ISO_MAP_FILE: String = "user://pending_iso_map.json"
const _PENDING_ISO_MAP_BASENAME: String = "pending_iso_map.json"

@export var enemy_follow_scene: PackedScene
@export var tower_scene: PackedScene
@export var parade_enemy_scene: PackedScene
const _PARADE_ENEMY_DEFAULT: PackedScene = preload("res://scenes/iso/ParadeEnemy.tscn")

@onready var _camera: Camera2D = $Camera2D
@onready var _ysort: Node2D = $YSort
@onready var _tile_map: TileMap = $YSort/Ground
@onready var _ground_layer: TileMapLayer = $YSort/Ground/GroundLayer
@onready var _enemy_path: Path2D = $YSort/EnemyPath
@onready var _energy_path_line: Line2D = $YSort/EnemyPath/EnergyPathLine
@onready var _towers_root: Node2D = $YSort/Towers
@onready var _projectiles_root: Node2D = $YSort/Projectiles
@onready var _wireframe_decor: IsoMapWireframeDecor = $YSort/WireframeDecor
@onready var _play_grid_overlay: Node = $YSort/PlayGridOverlay
@onready var _scraps_overlay: Node2D = $YSort/ScrapsOverlay
## Optional; [method get_node_or_null] in [method _ready] (scene variants may omit the node).
var _parade_flock_brain: Node = null
@onready var _locator_gizmo: Node2D = $YSort/LocatorGizmo
var _background_assets_root: Node2D

const ATLAS_GRASS := Vector2i(0, 0)
const ATLAS_PATH_STRAIGHT_N := Vector2i(1, 0)
const ATLAS_PATH_STRAIGHT_E := Vector2i(2, 0)
const ATLAS_PATH_STRAIGHT_S := Vector2i(3, 0)
const ATLAS_PATH_STRAIGHT_W := Vector2i(4, 0)
const ATLAS_PATH_LEFT_0 := Vector2i(5, 0)
const ATLAS_PATH_LEFT_1 := Vector2i(6, 0)
const ATLAS_PATH_LEFT_2 := Vector2i(7, 0)
const ATLAS_PATH_LEFT_3 := Vector2i(8, 0)
const ATLAS_PATH_RIGHT_0 := Vector2i(9, 0)
const ATLAS_PATH_RIGHT_1 := Vector2i(10, 0)
const ATLAS_PATH_RIGHT_2 := Vector2i(11, 0)
const ATLAS_PATH_RIGHT_3 := Vector2i(12, 0)
const ATLAS_BUILD := Vector2i(13, 0)
const ATLAS_PATH_START := Vector2i(14, 0)
const ATLAS_PATH_END := Vector2i(15, 0)
const ATLAS_TOWER_PAD := Vector2i(16, 0)
const ATLAS_PATH_CROSS := Vector2i(17, 0)
const TILE_SOURCE_ID := 0
const TOWER_SELECTION_SCENE: PackedScene = preload("res://scenes/TowerSelectionPopup.tscn")
## Loaded on demand (avoid tight parse/load coupling with [PathGrid] on large projects).
var _path_grid_script_for_temp_gen: GDScript

var _pathfinder: IsoPathfinder = IsoPathfinder.new()
## S1 (Chrome Rat) only: child [Path2D] under [member _enemy_path] with filleted corners (longer, smoother path than the main curve).
var _chrome_s1_path: Path2D = null
## World-space polyline matching [member _enemy_path] curve control points (tile centers + texture origins).
var _enemy_path_route_pts: PackedVector2Array = PackedVector2Array()
## Per edge [i]→[i+1] along that polyline: 0 = ground / underpass, +1 each time this segment crosses an earlier non‑adjacent segment (later segment reads as the bridge).
var _path_edge_deck: Array[int] = []
## True when this edge is the **earlier** segment at a proper crossing (drawn under the later “bridge” leg — see [method path_bridge_path_follow_z_index_at_world]).
var _path_edge_is_under: Array[bool] = []
var _path_cells: Array[Vector2i] = []
## [code]cell[/code] → index along [member _path_cells] for segment atlas picks.
var _path_cell_to_index: Dictionary = {}
## Path cells nearest a **proper** self‑intersection of the walkway polyline, or duplicated in the route (see [method _rebuild_path_cross_cells]); painted with [constant ATLAS_PATH_CROSS]. (Non‑chain “kiss” neighbors no longer force a cross tile — normal straight/corner art is used so parallel legs do not inject a bright X tile.)
var _path_cross_cells: Dictionary = {}
var _path_lookup: Dictionary = {}
var _buildable: Dictionary = {}
var _start_cell: Vector2i = Vector2i.ZERO
var _end_cell: Vector2i = Vector2i.ZERO
var _tower_by_cell: Dictionary = {}
var _wave_index: int = 0
var _run_active: bool = false
var _wave_spawning: bool = false
var _game_cleared: bool = false
## One-shot so [method refresh_wave_count_from_path_grid] does not spam the console when the PathGrid path is wrong.
var _warned_path_grid_for_waves_missing: bool = false
## When true, waves continue after the authored schedule using the last wave row (scaling via [member _wave_index]).
var _endless_waves: bool = false
var _zoom_level: float = 1.0
var _touch_pan_index: int = -1
var _touch_drag_accum: float = 0.0
## F10 / F11 in-game: tower aim debug (see [method _toggle_tower_aim_debug_panels]).
var debug_tower_aim_panels: bool = false
var debug_tower_aim_csv: bool = false
var _tower_selection_popup: Control = null
var _selected_tower: Node2D = null
## When non-empty, walkway is this route from map setup (consumes [constant PENDING_ISO_MAP_FILE] once).
var _menu_path_override: Array[Vector2i] = []
var _dev_path_notice_shown: bool = false
## Subset of [member _buildable] where towers may be placed; empty = all build pads allowed.
var _tower_locator_cells: Dictionary = {}
## From map JSON [code]decor_entries[/code] (preferred) or legacy [code]decor_cells[/code]; values are texture stems or [code]""[/code] for grass. Cleared on randomize / fresh ingest.
var _decor_cells: Dictionary = {}
## Per-scene manually placed background sprites (buildings/streets/etc.) with explicit draw-order list.
var _background_assets_by_id: Dictionary = {}
var _background_asset_order: Array[String] = []
var _background_asset_selected_id: String = ""
var _background_asset_dragging: bool = false
var _background_asset_drag_offset: Vector2 = Vector2.ZERO
var _background_asset_id_seq: int = 1
const BACKGROUND_SCALE_STEP: float = 0.25
var _background_edit_mode: bool = false
@export var background_asset_root: String = "res://assets"
var _locator_edit_mode: bool = false
## When true, LMB/RMB paint/clear decor on the visible iso map (Map setup hides IsoLevel; dimetric [PathGrid] handles input then).
var _decor_edit_mode: bool = false
## Atlas coords for [code]assets/tiles/space/*[/code] (from [method IsoTilesetBuilder.build]); grass uses a stable random pick per cell.
var _unused_floor_space_coords: Array[Vector2i] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000
	set_physics_process(true)
	set_process_input(true)
	set_process_unhandled_input(true)
	RenderingServer.set_default_clear_color(IsoTilesetBuilder.VOID_BG_COLOR)
	_parade_flock_brain = get_node_or_null("ParadeFlockBrain")
	if enemy_follow_scene == null:
		enemy_follow_scene = preload("res://scenes/iso/IsoEnemy.tscn")
	if tower_scene == null:
		tower_scene = preload("res://scenes/iso/IsoTower.tscn")
	IsoPathTileCalibration.reload()
	IsoTilesetBuilder.path_cross_bake_path = path_cross_texture_file.strip_edges()
	IsoTilesetBuilder.swap_path_corner_lr_sources_for_next_build = path_corner_swap_lr_bake_sources
	_tile_map.tile_set = IsoTilesetBuilder.build()
	IsoTilesetBuilder.path_cross_bake_path = ""
	_ensure_background_assets_root()
	_unused_floor_space_coords = IsoTilesetBuilder.last_built_space_atlas_coords.duplicate()
	_ground_layer.y_sort_enabled = true
	_ground_layer.y_sort_origin = 0
	_apply_iso_pixel_texture_filters()
	_try_consume_pending_menu_map()
	_build_level_data()
	if _path_cells.size() >= 2:
		_start_cell = _path_cells[0]
		_end_cell = _path_cells[_path_cells.size() - 1]
	else:
		_start_cell = Vector2i.ZERO
		_end_cell = Vector2i.ZERO
	_paint_tiles()
	_wireframe_decor.setup_from_level(_tile_map, _ground_layer, _scraps_overlay, grid_width, grid_height, _path_lookup, _buildable, _decor_cells)
	_sync_play_grid_overlay()
	_pathfinder.configure(grid_width, grid_height, _path_cells)
	if not _rebuild_enemy_path_curve():
		push_error("IsoLevel: initial path curve failed (blocked).")
	_setup_energy_path_visual()
	var void_fill: Node = $VoidWorldFill
	if void_fill and void_fill.has_method("configure"):
		void_fill.call("configure", grid_width, grid_height)
	_center_camera()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	_setup_tower_selection_popup()


func _ensure_background_assets_root() -> void:
	if _ysort == null:
		return
	var existing: Node = _ysort.get_node_or_null("BackgroundAssets")
	if existing is Node2D:
		_background_assets_root = existing as Node2D
	else:
		var root := Node2D.new()
		root.name = "BackgroundAssets"
		root.y_sort_enabled = false
		root.z_as_relative = false
		## Above [member _play_grid_overlay] (z=0) so buildings sit on top of the placement grid; below towers / path decor (z≥5).
		root.z_index = 2
		_ysort.add_child(root)
		_background_assets_root = root
	var ground_n: Node = _ysort.get_node_or_null("Ground")
	if ground_n != null:
		var gi: int = ground_n.get_index()
		if _background_assets_root.get_index() > gi:
			_ysort.move_child(_background_assets_root, gi)
	_background_assets_root.z_as_relative = false
	_background_assets_root.z_index = 2


func _physics_process(_delta: float) -> void:
	## Runs early ([member process_physics_priority]) so cryo [code]cryo_field_apply[/code] on towers can stack after this reset, still before worm [method IsoEnemy._physics_process].
	for n in get_tree().get_nodes_in_group("enemies"):
		if n != null and is_instance_valid(n) and n.has_method("cryo_field_begin_frame"):
			n.call("cryo_field_begin_frame")


func _setup_tower_selection_popup() -> void:
	var hud: Node = get_node_or_null("../IsoHUD")
	if hud == null:
		return
	_tower_selection_popup = TOWER_SELECTION_SCENE.instantiate() as Control
	hud.add_child(_tower_selection_popup)
	if _tower_selection_popup.has_signal("closed"):
		_tower_selection_popup.closed.connect(_on_tower_selection_popup_closed)


func _on_tower_selection_popup_closed() -> void:
	_clear_selected_tower()


func _clear_selected_tower() -> void:
	if _selected_tower != null and is_instance_valid(_selected_tower):
		if _selected_tower.has_method("set_selected"):
			_selected_tower.call("set_selected", false)
	_selected_tower = null


func _dismiss_interaction_popup() -> void:
	if _tower_selection_popup != null and _tower_selection_popup.has_method("dismiss"):
		_tower_selection_popup.dismiss()


func _focus_camera_on_cell(cell: Vector2i) -> void:
	var local_map: Vector2 = _tile_map.map_to_local(cell)
	var td: TileData = _ground_layer.get_cell_tile_data(cell)
	if td:
		local_map += Vector2(td.texture_origin)
	_camera.global_position = _tile_map.to_global(local_map)
	_clamp_camera_to_keep_grid_visible()


func _open_build_sheet(cell: Vector2i) -> void:
	_clear_selected_tower()
	if _tower_selection_popup != null and _tower_selection_popup.has_method("present_build_at_cell"):
		_tower_selection_popup.present_build_at_cell(cell)


func _open_tower_selection(tower: Node2D) -> void:
	if tower == null:
		return
	if _tower_selection_popup != null and _selected_tower == tower and _tower_selection_popup.visible:
		_tower_selection_popup.dismiss()
		return
	_clear_selected_tower()
	_selected_tower = tower
	var cell: Vector2i = Vector2i.ZERO
	if _selected_tower.has_method("get_placed_cell"):
		cell = _selected_tower.get_placed_cell()
	else:
		var lm: Vector2 = _tile_map.to_local(_selected_tower.global_position)
		cell = _tile_map.local_to_map(lm)
	_focus_camera_on_cell(cell)
	if _selected_tower.has_method("set_selected"):
		_selected_tower.call("set_selected", true)
	if _tower_selection_popup != null and _tower_selection_popup.has_method("present_for"):
		_tower_selection_popup.present_for(_selected_tower)


func _build_level_data() -> void:
	_path_cells = _design_path_cells()
	if dev_force_single_cw_right_turn_path:
		_dev_sync_path_grid_to_current_path()
		if not _dev_path_notice_shown:
			var vnote: String = _dev_cw_corner_variant_note(dev_cw_corner_path_variant)
			push_warning("IsoLevel: dev_force_single_cw_right_turn_path variant %d — 16×12 L, %s. Disable for normal play." % [dev_cw_corner_path_variant, vnote])
			_dev_path_notice_shown = true
	_path_lookup.clear()
	_buildable.clear()
	for c in _path_cells:
		_path_lookup[c] = true
	var need_cheb: int = _tower_pad_placement_min_chebyshev()
	for y in range(grid_height):
		for x in range(grid_width):
			var c: Vector2i = Vector2i(x, y)
			if _path_lookup.has(c):
				continue
			if _chebyshev_dist_to_path(c) >= need_cheb:
				_buildable[c] = true
	_prune_iso_locators_vs_path()
	_prune_iso_locators_not_buildable()
	_rebuild_path_cell_index_map()


func _rebuild_path_cell_index_map() -> void:
	_path_cell_to_index.clear()
	for i: int in range(_path_cells.size()):
		var pc: Vector2i = _path_cells[i]
		if not _path_cell_to_index.has(pc):
			_path_cell_to_index[pc] = i
	_rebuild_path_cross_cells()


func _tower_pad_placement_min_chebyshev() -> int:
	return maxi(1, tower_pad_min_chebyshev_from_path) + maxi(0, tower_pad_ring_gap)


func _chebyshev_dist_to_path(cell: Vector2i) -> int:
	var best: int = 1_000_000
	for pc: Vector2i in _path_cells:
		var d: int = maxi(absi(cell.x - pc.x), absi(cell.y - pc.y))
		best = mini(best, d)
	return best


func _prune_iso_locators_not_buildable() -> void:
	var rm: Array[Vector2i] = []
	for c: Vector2i in _tower_locator_cells.keys():
		if not _buildable.has(c):
			rm.append(c)
	for c: Vector2i in rm:
		_tower_locator_cells.erase(c)


func _locator_ok_vs_path_cells(loc: Vector2i, path: Array[Vector2i]) -> bool:
	var need: int = _tower_pad_placement_min_chebyshev()
	for pc: Vector2i in path:
		if maxi(absi(loc.x - pc.x), absi(loc.y - pc.y)) < need:
			return false
	return true


func _prune_iso_locators_vs_path() -> void:
	var rm: Array[Vector2i] = []
	for c: Vector2i in _tower_locator_cells.keys():
		if not _locator_ok_vs_path_cells(c, _path_cells):
			rm.append(c)
	for c: Vector2i in rm:
		_tower_locator_cells.erase(c)


func _try_consume_pending_menu_map() -> void:
	if not FileAccess.file_exists(PENDING_ISO_MAP_FILE):
		return
	var f: FileAccess = FileAccess.open(PENDING_ISO_MAP_FILE, FileAccess.READ)
	if f == null:
		return
	var txt: String = f.get_as_text()
	f = null
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		_erase_pending_iso_map_file()
		return
	var d: Dictionary = parsed as Dictionary
	if _ingest_menu_map_dictionary(d):
		_erase_pending_iso_map_file()


## Shared with [StartMenu] file load and [method rebuild_from_menu_map_dictionary].
func _ingest_menu_map_dictionary(d: Dictionary) -> bool:
	var cw: int = int(d.get("cols", 0))
	var ch: int = int(d.get("rows", 0))
	if cw < 2 or ch < 2:
		return false
	grid_width = cw
	grid_height = ch
	var cells_raw: Array[Vector2i] = _path_cells_from_map_json_array(d.get("path_cells", []))
	if cells_raw.size() < 2:
		return false
	var allowed: Dictionary = {}
	for c: Vector2i in cells_raw:
		if c.x >= 0 and c.x < cw and c.y >= 0 and c.y < ch:
			allowed[c] = true
	if allowed.size() < 2:
		return false
	var sa: Variant = d.get("start_cell", [])
	var ea: Variant = d.get("end_cell", [])
	var sc_g: Vector2i = Vector2i.ZERO
	var ec_g: Vector2i = Vector2i.ZERO
	var have_term: bool = sa is Array and (sa as Array).size() >= 2 and ea is Array and (ea as Array).size() >= 2
	if have_term:
		sc_g = Vector2i(int((sa as Array)[0]), int((sa as Array)[1]))
		ec_g = Vector2i(int((ea as Array)[0]), int((ea as Array)[1]))
	var ordered: Array[Vector2i] = _path_cells_ordered_like_map_terminals(cells_raw, d)
	var cells: Array[Vector2i] = []
	if _cells_form_cardinal_walk_with_edge_terminals(ordered, cw, ch):
		cells = ordered
	elif have_term and _cell_on_map_edge(sc_g, cw, ch) and _cell_on_map_edge(ec_g, cw, ch) and allowed.has(sc_g) and allowed.has(ec_g):
		cells = _bfs_cardinal_path_in_allowed(sc_g, ec_g, allowed)
	if cells.is_empty() and ordered.size() >= 2:
		var o0: Vector2i = ordered[0]
		var o1: Vector2i = ordered[ordered.size() - 1]
		if _cell_on_map_edge(o0, cw, ch) and _cell_on_map_edge(o1, cw, ch) and allowed.has(o0) and allowed.has(o1):
			cells = _bfs_cardinal_path_in_allowed(o0, o1, allowed)
	if cells.is_empty():
		push_warning("IsoLevel: map path is not a valid edge-to-edge walkway (disconnected segments or bad terminals). Regenerate in Map setup → Random path.")
		return false
	_menu_path_override.clear()
	for c: Vector2i in cells:
		_menu_path_override.append(c)
	var path_use: Array[Vector2i] = cells
	starting_cash = int(d.get("starting_cash", starting_cash))
	if d.has("worm_kill_reward"):
		enemy_kill_reward = maxi(0, int(d.get("worm_kill_reward")))
	var ld0: Variant = d.get("level_data", null)
	if ld0 is Dictionary:
		var pg0: Node = _path_grid_for_waves()
		if pg0:
			pg0.map_level_data = (ld0 as Dictionary).duplicate(true)
		var fl0: Node = get_node_or_null("../FinishLineHealth")
		if fl0 and fl0.has_method("configure_max_hp"):
			var cs: int = maxi(1, int((ld0 as Dictionary).get("core_strength", 250)))
			fl0.call("configure_max_hp", cs)
	var wc: Variant = d.get("wave_config", null)
	if wc is Dictionary:
		var wcd: Dictionary = wc as Dictionary
		var waves: Variant = wcd.get("waves", [])
		if waves is Array and (waves as Array).size() > 0:
			total_waves = maxi(1, (waves as Array).size())
			var w0: Variant = (waves as Array)[0]
			if w0 is Dictionary:
				var wd: Dictionary = w0 as Dictionary
				enemies_per_wave = maxi(1, int(LevelData.wave_get(wd, "count", enemies_per_wave)))
				spawn_spacing_sec = maxf(0.05, float(LevelData.wave_get(wd, "spawn_interval_sec", spawn_spacing_sec)))
	_tower_locator_cells.clear()
	for c in _path_cells_from_map_json_array(d.get("tower_locators", [])):
		if _locator_ok_vs_path_cells(c, path_use):
			_tower_locator_cells[c] = true
	_decor_cells.clear()
	var dent: Variant = d.get("decor_entries", [])
	if dent is Array and not (dent as Array).is_empty():
		for item in dent as Array:
			var c0: Vector2i = Vector2i.ZERO
			var id0: String = ""
			if item is Dictionary:
				var dd: Dictionary = item as Dictionary
				c0 = Vector2i(int(dd.get("x", 0)), int(dd.get("y", 0)))
				id0 = str(dd.get("id", ""))
			elif item is Array:
				var ar: Array = item as Array
				if ar.size() < 2:
					continue
				c0 = Vector2i(int(ar[0]), int(ar[1]))
				id0 = str(ar[2]) if ar.size() >= 3 else ""
			if allowed.has(c0) or c0.x < 0 or c0.x >= cw or c0.y < 0 or c0.y >= ch:
				continue
			_decor_cells[c0] = id0
	else:
		for c: Vector2i in _path_cells_from_map_json_array(d.get("decor_cells", [])):
			if not allowed.has(c) and c.x >= 0 and c.x < cw and c.y >= 0 and c.y < ch:
				_decor_cells[c] = ""
	## [method _wave_dict_for_current] reads [PathGrid.map_waves]; without this, workshop / pending-map iso play kept stale waves (often all E1).
	_sync_path_grid_waves_from_map_dict(d)
	_load_background_assets_from_map_dict(d)
	return true


## Copies [code]wave_config[/code] from map JSON into [PathGrid] so iso [method start_wave] matches the loaded library entry.
func _sync_path_grid_waves_from_map_dict(d: Dictionary) -> void:
	var wc: Variant = d.get("wave_config", null)
	if not (wc is Dictionary):
		return
	var wcd: Dictionary = wc as Dictionary
	var wl: Variant = wcd.get("waves", [])
	if not (wl is Array) or (wl as Array).is_empty():
		return
	var gap: float = float(wcd.get("time_between_waves_sec", 12.0))
	var waves_src: Array = wl as Array
	var built: Array = []
	var ivals: Array = []
	for item in waves_src:
		if not (item is Dictionary):
			continue
		var wcopy: Dictionary = (item as Dictionary).duplicate(true)
		built.append(wcopy)
		ivals.append(maxf(0.25, float(wcopy.get("spawn_interval_sec", 5.0))))
	if built.is_empty():
		return
	var pg: Node = _path_grid_for_waves()
	if pg == null or not pg.has_method("set_wave_config_from_editor"):
		return
	pg.call("set_wave_config_from_editor", gap, built, ivals)


## Apply map JSON from the dimetric editor while staying on [code]Main[/code] (no scene change).
func rebuild_from_menu_map_dictionary(d: Dictionary) -> bool:
	if not _ingest_menu_map_dictionary(d):
		return false
	_refresh_level_geometry_from_path("menu map")
	return true


## New random walkway (same generator as [PathGrid]); clears towers / run state like a fresh map.
func randomize_walkway_layout() -> bool:
	_apply_random_grid_size_for_layout()
	var rnd: Array[Vector2i] = _path_cells_from_pathgrid_generation()
	if rnd.size() < 2:
		push_warning("IsoLevel.randomize_walkway_layout: got %d path cells for grid %dx%d." % [rnd.size(), grid_width, grid_height])
		return false
	_menu_path_override.clear()
	for c: Vector2i in rnd:
		_menu_path_override.append(c)
	_tower_locator_cells.clear()
	_decor_cells.clear()
	_clear_combat_state_and_entities()
	_build_level_data()
	_assign_start_end_from_path_cells()
	_paint_tiles()
	_finish_path_geometry_world_refresh("randomize walkway")
	focus_camera_zoomed_out_centered()
	return true


func _apply_random_grid_size_for_layout() -> void:
	var cmin: int = max(2, min(random_grid_cols_min, random_grid_cols_max))
	var cmax: int = max(cmin, max(random_grid_cols_min, random_grid_cols_max))
	var rmin: int = max(2, min(random_grid_rows_min, random_grid_rows_max))
	var rmax: int = max(rmin, max(random_grid_rows_min, random_grid_rows_max))
	grid_width = randi_range(cmin, cmax)
	grid_height = randi_range(rmin, rmax)


func focus_camera_zoomed_out_centered() -> void:
	_zoom_level = zoom_min
	_apply_zoom_to_camera()
	_recenter_camera_position_only()


func _refresh_level_geometry_from_path(context: String) -> void:
	_clear_combat_state_and_entities()
	_build_level_data()
	_assign_start_end_from_path_cells()
	_paint_tiles()
	_finish_path_geometry_world_refresh(context)


func merge_tower_locators_into_menu_map(d: Dictionary) -> void:
	var pairs: Array = []
	for c: Vector2i in _tower_locator_cells.keys():
		pairs.append([c.x, c.y])
	d["tower_locators"] = pairs


## Overwrites path, grid size, start/end, and tower pads in a menu-map dict (e.g. from [method PathGrid.get_map_data]) so saves match the live isometric layout.
func merge_walkway_geometry_into_menu_map_dictionary(d: Dictionary) -> void:
	d["cols"] = grid_width
	d["rows"] = grid_height
	var path_pairs: Array = []
	for c: Vector2i in _path_cells:
		path_pairs.append([c.x, c.y])
	d["path_cells"] = path_pairs
	d["start_cell"] = [_start_cell.x, _start_cell.y]
	d["end_cell"] = [_end_cell.x, _end_cell.y]
	merge_tower_locators_into_menu_map(d)
	var decor_entries: Array = []
	var decor_pairs: Array = []
	for c: Vector2i in _decor_cells.keys():
		decor_entries.append({"x": c.x, "y": c.y, "id": str(_decor_cells[c])})
		decor_pairs.append([c.x, c.y])
	d["decor_entries"] = decor_entries
	d["decor_cells"] = decor_pairs
	d["background_assets"] = _serialize_background_assets()


## Copy iso pad locators into the dimetric [PathGrid] so the editor and saves stay aligned after Apply.
func sync_tower_locators_to_path_grid(pg: Node) -> void:
	if pg == null:
		return
	pg.tower_locators.clear()
	if _tower_locator_cells.is_empty():
		return
	for c: Vector2i in _tower_locator_cells.keys():
		pg.tower_locators[c] = true


func sync_decor_to_path_grid(pg: Node) -> void:
	if pg == null:
		return
	if not ("decor_cells" in pg):
		return
	pg.decor_cells.clear()
	for c: Vector2i in _decor_cells.keys():
		pg.decor_cells[c] = str(_decor_cells[c])


func _sync_pg_decor_from_iso() -> void:
	sync_decor_to_path_grid(_path_grid_for_waves())


func _refresh_wireframe_after_decor_change() -> void:
	_wireframe_decor.setup_from_level(_tile_map, _ground_layer, _scraps_overlay, grid_width, grid_height, _path_lookup, _buildable, _decor_cells)


func _paint_decor_at_world(world: Vector2) -> void:
	var cell: Vector2i = _world_pos_to_map_cell(world)
	if not _in_bounds(cell):
		return
	if _path_lookup.has(cell):
		return
	var pg: Node = _path_grid_for_waves()
	var stem: String = ""
	if pg != null and "decor_paint_id" in pg:
		stem = str(pg.decor_paint_id)
	_decor_cells[cell] = stem
	if _tower_locator_cells.has(cell):
		_tower_locator_cells.erase(cell)
	_set_ground_cell_atlas(cell)
	_refresh_wireframe_after_decor_change()
	_sync_pg_decor_from_iso()


func _erase_decor_or_pad_at_world(world: Vector2) -> void:
	var cell: Vector2i = _world_pos_to_map_cell(world)
	if not _in_bounds(cell):
		return
	var changed: bool = false
	if _tower_locator_cells.has(cell):
		_tower_locator_cells.erase(cell)
		changed = true
	if _decor_cells.has(cell):
		_decor_cells.erase(cell)
		changed = true
	if not changed:
		return
	_set_ground_cell_atlas(cell)
	_queue_locator_gizmo_redraw()
	_refresh_wireframe_after_decor_change()
	_sync_pg_decor_from_iso()


func set_locator_edit_mode(on: bool) -> void:
	_locator_edit_mode = on
	if on:
		_decor_edit_mode = false
	_queue_locator_gizmo_redraw()


func set_decor_edit_mode(on: bool) -> void:
	_decor_edit_mode = on
	if on:
		_locator_edit_mode = false
		_background_edit_mode = false
	_queue_locator_gizmo_redraw()


func is_decor_edit_mode() -> bool:
	return _decor_edit_mode


func set_background_edit_mode(on: bool) -> void:
	_background_edit_mode = on
	if on:
		_locator_edit_mode = false
		_decor_edit_mode = false
	_queue_locator_gizmo_redraw()


func is_background_edit_mode() -> bool:
	return _background_edit_mode


func list_background_asset_paths() -> Array[String]:
	var out: Array[String] = []
	var root: String = background_asset_root
	var da: DirAccess = DirAccess.open(root)
	if da == null:
		root = "res://assets"
	_collect_background_asset_paths(root, out)
	out.sort()
	return out


func insert_background_asset_at_view_center(asset_path: String) -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var inv_t: Transform2D = vp.get_canvas_transform().affine_inverse()
	var world: Vector2 = inv_t * (vp.get_visible_rect().size * 0.5)
	return _create_background_asset(asset_path, world)


func background_hierarchy_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(_background_asset_order.size()):
		var id: String = _background_asset_order[i]
		var meta: Dictionary = _background_assets_by_id.get(id, {})
		if meta.is_empty():
			continue
		var p: String = str(meta.get("path", ""))
		out.append({
			"id": id,
			"name": p.get_file() if not p.is_empty() else id,
			"path": p,
			"order": i
		})
	return out


func select_background_asset_by_id(asset_id: String) -> void:
	_set_background_selected(asset_id)


func get_selected_background_asset_id() -> String:
	return _background_asset_selected_id


func get_selected_background_asset_scale() -> float:
	if _background_asset_selected_id.is_empty():
		return 1.0
	var md: Dictionary = _background_assets_by_id.get(_background_asset_selected_id, {})
	var spr: Sprite2D = md.get("sprite", null) as Sprite2D
	if spr == null:
		return 1.0
	return maxf(0.01, absf(float(spr.scale.x)))


func set_selected_background_asset_scale(scale_value: float) -> bool:
	if _background_asset_selected_id.is_empty():
		return false
	var md: Dictionary = _background_assets_by_id.get(_background_asset_selected_id, {})
	var spr: Sprite2D = md.get("sprite", null) as Sprite2D
	if spr == null:
		return false
	var s: float = clampf(scale_value, 0.1, 8.0)
	# Keep editor scale clean/predictable (0.25 increments).
	s = maxf(0.1, snappedf(s, BACKGROUND_SCALE_STEP))
	var sx_sign: float = -1.0 if spr.scale.x < 0.0 else 1.0
	var sy_sign: float = -1.0 if spr.scale.y < 0.0 else 1.0
	spr.scale = Vector2(sx_sign * s, sy_sign * s)
	return true


func scale_selected_background_asset(multiplier: float) -> bool:
	if multiplier <= 0.0:
		return false
	var cur: float = get_selected_background_asset_scale()
	return set_selected_background_asset_scale(cur * multiplier)


func nudge_selected_background_asset_scale(steps: int) -> bool:
	if steps == 0:
		return false
	var cur: float = get_selected_background_asset_scale()
	return set_selected_background_asset_scale(cur + float(steps) * BACKGROUND_SCALE_STEP)


func flip_selected_background_asset_x() -> bool:
	if _background_asset_selected_id.is_empty():
		return false
	var md: Dictionary = _background_assets_by_id.get(_background_asset_selected_id, {})
	var spr: Sprite2D = md.get("sprite", null) as Sprite2D
	if spr == null:
		return false
	spr.scale.x = -spr.scale.x
	return true


func duplicate_selected_background_asset(offset: Vector2 = Vector2(32.0, 0.0)) -> bool:
	if _background_asset_selected_id.is_empty():
		return false
	var md: Dictionary = _background_assets_by_id.get(_background_asset_selected_id, {})
	var spr: Sprite2D = md.get("sprite", null) as Sprite2D
	if spr == null:
		return false
	var path: String = str(md.get("path", "")).strip_edges()
	if path.is_empty():
		return false
	# Preserve full edited transform state (including flip via scale sign).
	return _create_background_asset(path, spr.position + offset, "", spr.scale)


func move_background_asset(asset_id: String, delta: int) -> bool:
	var idx: int = _background_asset_order.find(asset_id)
	if idx < 0:
		return false
	var ni: int = clampi(idx + delta, 0, _background_asset_order.size() - 1)
	if ni == idx:
		return false
	_background_asset_order.remove_at(idx)
	_background_asset_order.insert(ni, asset_id)
	_apply_background_draw_order()
	return true


## Reorder the currently selected background sprite in the draw list (same as [method move_background_asset]).
func move_selected_background_asset_order(delta: int) -> bool:
	if _background_asset_selected_id.is_empty():
		return false
	return move_background_asset(_background_asset_selected_id, delta)


## Remove one background sprite by id (editor / map save); clears selection if it was the removed asset.
func delete_background_asset_by_id(asset_id: String) -> bool:
	var id: String = asset_id.strip_edges()
	if id.is_empty() or not _background_assets_by_id.has(id):
		return false
	var meta: Dictionary = _background_assets_by_id[id]
	var spr: Sprite2D = meta.get("sprite", null) as Sprite2D
	if spr != null and is_instance_valid(spr):
		spr.queue_free()
	_background_assets_by_id.erase(id)
	var idx: int = _background_asset_order.find(id)
	if idx >= 0:
		_background_asset_order.remove_at(idx)
	if _background_asset_selected_id == id:
		_background_asset_dragging = false
		_set_background_selected("")
	_apply_background_draw_order()
	return true


func delete_selected_background_asset() -> bool:
	if _background_asset_selected_id.is_empty():
		return false
	return delete_background_asset_by_id(_background_asset_selected_id)


func _collect_background_asset_paths(dir_path: String, out: Array[String]) -> void:
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	while true:
		var nm: String = da.get_next()
		if nm.is_empty():
			break
		if nm == "." or nm == "..":
			continue
		var full: String = "%s/%s" % [dir_path, nm]
		if da.current_is_dir():
			_collect_background_asset_paths(full, out)
		else:
			var ext: String = nm.get_extension().to_lower()
			if ext == "png":
				out.append(full)
	da.list_dir_end()


func _create_background_asset(asset_path: String, world_pos: Vector2, forced_id: String = "", forced_scale: Vector2 = Vector2.ONE) -> bool:
	_ensure_background_assets_root()
	var tex: Texture2D = load(asset_path) as Texture2D
	if tex == null:
		var im: Image = Image.load_from_file(asset_path)
		if im != null and not im.is_empty():
			tex = ImageTexture.create_from_image(im)
	if tex == null:
		return false
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.centered = true
	spr.position = world_pos
	spr.scale = forced_scale
	spr.z_as_relative = true
	spr.z_index = 0
	if _background_assets_root != null:
		_background_assets_root.add_child(spr)
	else:
		_ysort.add_child(spr)
	var aid: String = forced_id if not forced_id.is_empty() else _next_background_asset_id()
	spr.set_meta("bg_asset_id", aid)
	_background_assets_by_id[aid] = {"id": aid, "path": asset_path, "sprite": spr}
	if _background_asset_order.find(aid) < 0:
		_background_asset_order.append(aid)
	_apply_background_draw_order()
	_set_background_selected(aid)
	return true


func _set_background_selected(asset_id: String) -> void:
	_background_asset_selected_id = asset_id
	for id in _background_asset_order:
		var meta: Dictionary = _background_assets_by_id.get(id, {})
		var spr: Sprite2D = meta.get("sprite", null) as Sprite2D
		if spr == null:
			continue
		spr.modulate = Color(1.0, 0.95, 0.8, 1.0) if id == asset_id else Color(1, 1, 1, 1)
	background_selection_changed.emit(asset_id)


func _next_background_asset_id() -> String:
	while true:
		var id: String = "bg_%d" % _background_asset_id_seq
		_background_asset_id_seq += 1
		if not _background_assets_by_id.has(id):
			return id
	return "bg_fallback"


func _apply_background_draw_order() -> void:
	if _background_assets_root == null:
		return
	for i in range(_background_asset_order.size()):
		var id: String = _background_asset_order[i]
		var meta: Dictionary = _background_assets_by_id.get(id, {})
		var spr: Sprite2D = meta.get("sprite", null) as Sprite2D
		if spr == null or spr.get_parent() != _background_assets_root:
			continue
		spr.z_as_relative = true
		spr.z_index = 0
		_background_assets_root.move_child(spr, i)


func _background_asset_at_world(world: Vector2) -> String:
	for i in range(_background_asset_order.size() - 1, -1, -1):
		var id: String = _background_asset_order[i]
		var meta: Dictionary = _background_assets_by_id.get(id, {})
		var spr: Sprite2D = meta.get("sprite", null) as Sprite2D
		if spr == null or spr.texture == null:
			continue
		var local: Vector2 = spr.to_local(world)
		var size: Vector2 = spr.texture.get_size() * spr.scale.abs()
		var r: Rect2 = Rect2(-size * 0.5, size) if spr.centered else Rect2(Vector2.ZERO, size)
		if r.has_point(local):
			return id
	return ""


func _serialize_background_assets() -> Array:
	var out: Array = []
	for i in range(_background_asset_order.size()):
		var id: String = _background_asset_order[i]
		var meta: Dictionary = _background_assets_by_id.get(id, {})
		var spr: Sprite2D = meta.get("sprite", null) as Sprite2D
		if spr == null:
			continue
		out.append({
			"id": id,
			"path": str(meta.get("path", "")),
			"x": spr.position.x,
			"y": spr.position.y,
			"scale": absf(float(spr.scale.x)),
			"scale_x": float(spr.scale.x),
			"scale_y": float(spr.scale.y),
			"order": i
		})
	return out


func _clear_background_assets() -> void:
	for id in _background_asset_order:
		var meta: Dictionary = _background_assets_by_id.get(id, {})
		var spr: Sprite2D = meta.get("sprite", null) as Sprite2D
		if spr != null and is_instance_valid(spr):
			spr.queue_free()
	_background_assets_by_id.clear()
	_background_asset_order.clear()
	_background_asset_selected_id = ""
	_background_asset_dragging = false


func _load_background_assets_from_map_dict(d: Dictionary) -> void:
	_clear_background_assets()
	var raw: Variant = d.get("background_assets", [])
	if not (raw is Array):
		return
	var entries: Array = raw as Array
	entries.sort_custom(func(a, b):
		var da: Dictionary = a as Dictionary if a is Dictionary else {}
		var db: Dictionary = b as Dictionary if b is Dictionary else {}
		return int(da.get("order", 0)) < int(db.get("order", 0))
	)
	for v in entries:
		if not (v is Dictionary):
			continue
		var e: Dictionary = v as Dictionary
		var path: String = str(e.get("path", "")).strip_edges()
		if path.is_empty():
			continue
		var id: String = str(e.get("id", "")).strip_edges()
		var pos: Vector2 = Vector2(float(e.get("x", 0.0)), float(e.get("y", 0.0)))
		var scx: float = 1.0
		var scy: float = 1.0
		if e.has("scale_x") or e.has("scale_y"):
			scx = float(e.get("scale_x", 1.0))
			scy = float(e.get("scale_y", 1.0))
		else:
			var sc: float = 1.0
			if e.has("scale"):
				sc = float(e.get("scale", 1.0))
			elif e.has("sx"):
				sc = float(e.get("sx", 1.0))
			scx = sc
			scy = sc
		var mag_x: float = maxf(0.1, snappedf(absf(scx), BACKGROUND_SCALE_STEP))
		var mag_y: float = maxf(0.1, snappedf(absf(scy), BACKGROUND_SCALE_STEP))
		var sx_sign: float = -1.0 if scx < 0.0 else 1.0
		var sy_sign: float = -1.0 if scy < 0.0 else 1.0
		var scv: Vector2 = Vector2(sx_sign * mag_x, sy_sign * mag_y)
		_create_background_asset(path, pos, id, scv)
	_set_background_selected("")

func toggle_locator_edit_mode() -> void:
	set_locator_edit_mode(not _locator_edit_mode)


func is_locator_edit_mode() -> bool:
	return _locator_edit_mode


func should_redraw_locator_overlay() -> bool:
	## Placed pads use the tile atlas only (no ring overlay). Redraw while editing so buildable hints stay live.
	return _locator_edit_mode


func _queue_locator_gizmo_redraw() -> void:
	if _locator_gizmo:
		_locator_gizmo.queue_redraw()


func _draw_cell_diamond_outline(ci: CanvasItem, cell: Vector2i, color: Color, width: float, scale_rel: float) -> void:
	var center_map: Vector2 = _tile_map.map_to_local(cell)
	var td: TileData = _ground_layer.get_cell_tile_data(cell)
	if td:
		center_map += Vector2(td.texture_origin)
	var verts: PackedVector2Array = IsoTilesetBuilder.cell_diamond_vertices_scaled(scale_rel)
	var n: int = verts.size()
	for i in n:
		var a: Vector2 = ci.to_local(_tile_map.to_global(center_map + verts[i]))
		var b: Vector2 = ci.to_local(_tile_map.to_global(center_map + verts[(i + 1) % n]))
		ci.draw_line(a, b, color, width, true)


## Buildable-cell hints while placing pads (placed pads are drawn on [member _ground_layer] only).
func draw_pad_locator_overlay(ci: CanvasItem) -> void:
	if _locator_edit_mode:
		var hint := Color(0.55, 0.88, 1.0, 0.28)
		for c: Vector2i in _buildable.keys():
			if _tower_locator_cells.has(c):
				continue
			_draw_cell_diamond_outline(ci, c, hint, 1.25, 0.72)


func _clear_combat_state_and_entities() -> void:
	_run_active = false
	_wave_spawning = false
	_game_cleared = false
	_wave_index = 0
	_dismiss_interaction_popup()
	_clear_selected_tower()
	for c in _towers_root.get_children():
		c.queue_free()
	_queue_free_enemy_path_followers()
	for c in _projectiles_root.get_children():
		c.queue_free()
	_tower_by_cell.clear()
	_pathfinder.clear_path_blocks()


func _assign_start_end_from_path_cells() -> void:
	if _path_cells.size() >= 2:
		_start_cell = _path_cells[0]
		_end_cell = _path_cells[_path_cells.size() - 1]
	else:
		_start_cell = Vector2i.ZERO
		_end_cell = Vector2i.ZERO


func _finish_path_geometry_world_refresh(context: String) -> void:
	_wireframe_decor.setup_from_level(_tile_map, _ground_layer, _scraps_overlay, grid_width, grid_height, _path_lookup, _buildable, _decor_cells)
	_sync_play_grid_overlay()
	_pathfinder.configure(grid_width, grid_height, _path_cells)
	if not _rebuild_enemy_path_curve():
		push_error("IsoLevel: path curve rebuild failed (%s)." % context)
	_setup_energy_path_visual()
	var void_fill: Node = $VoidWorldFill
	if void_fill and void_fill.has_method("configure"):
		void_fill.call("configure", grid_width, grid_height)
	_center_camera()
	var econ: Node = get_node_or_null("../PlayerEconomy")
	if econ:
		econ.money = starting_cash
		if econ.has_signal("money_changed"):
			econ.money_changed.emit(econ.money)
	var fl: Node = get_node_or_null("../FinishLineHealth")
	if fl and fl.has_method("reset_to_full"):
		fl.reset_to_full()
	run_state_changed.emit(false)
	_set_wave_text_on_hud()
	_queue_locator_gizmo_redraw()


func _is_tower_pad_allowed(cell: Vector2i) -> bool:
	if not _buildable.has(cell):
		return false
	## Towers only on cells where you placed locator pads (editor / iso pad mode), not every build tile.
	return _tower_locator_cells.has(cell)


func _world_pos_to_map_cell(world: Vector2) -> Vector2i:
	return _tile_map.local_to_map(_tile_map.to_local(world))


func _locator_edit_click_reaches_gamefield() -> bool:
	var h: Control = get_viewport().gui_get_hovered_control()
	if h == null:
		return true
	return h.mouse_filter == Control.MOUSE_FILTER_IGNORE


func _erase_locator_pad_at_world(world: Vector2) -> void:
	var cell: Vector2i = _world_pos_to_map_cell(world)
	if _tower_locator_cells.has(cell):
		_tower_locator_cells.erase(cell)
		_set_ground_cell_atlas(cell)
		_queue_locator_gizmo_redraw()


func _toggle_locator_at_world(world: Vector2) -> void:
	var cell: Vector2i = _world_pos_to_map_cell(world)
	if _tower_locator_cells.has(cell):
		_tower_locator_cells.erase(cell)
		_set_ground_cell_atlas(cell)
		_queue_locator_gizmo_redraw()
		return
	if not _buildable.has(cell):
		return
	if not _locator_ok_vs_path_cells(cell, _path_cells):
		return
	_tower_locator_cells[cell] = true
	_set_ground_cell_atlas(cell)
	_queue_locator_gizmo_redraw()


func _set_wave_text_on_hud() -> void:
	var hud: Node = get_node_or_null("../IsoHUD")
	if hud and hud.has_method("reset_wave_display_idle"):
		hud.call("reset_wave_display_idle")


func _erase_pending_iso_map_file() -> void:
	var dir: DirAccess = DirAccess.open("user://")
	if dir:
		dir.remove(_PENDING_ISO_MAP_BASENAME)


func _path_cells_from_map_json_array(raw: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if raw == null:
		return out
	## Accept plain JSON arrays, typed [code]Array[/code], and anything [code]Array()[/code] can iterate.
	var arr: Array = Array(raw)
	for p in arr:
		if p is Vector2i:
			out.append(p as Vector2i)
		elif p is Array and (p as Array).size() >= 2:
			var a: Array = p as Array
			out.append(Vector2i(int(a[0]), int(a[1])))
	return out


## PathGrid saves [code]start_cell[/code] / [code]end_cell[/code] with the polyline; if [code]path_cells[/code] is stored
## in the opposite walk direction, reverse so iso spawn/finish tiles match the dimetric editor.
func _path_cells_ordered_like_map_terminals(cells: Array[Vector2i], d: Dictionary) -> Array[Vector2i]:
	if cells.size() < 2:
		return cells
	var sa: Variant = d.get("start_cell", [])
	var ea: Variant = d.get("end_cell", [])
	if not (sa is Array) or not (ea is Array):
		return cells
	var sar: Array = sa as Array
	var ear: Array = ea as Array
	if sar.size() < 2 or ear.size() < 2:
		return cells
	var sc: Vector2i = Vector2i(int(sar[0]), int(sar[1]))
	var ec: Vector2i = Vector2i(int(ear[0]), int(ear[1]))
	var first: Vector2i = cells[0]
	var last: Vector2i = cells[cells.size() - 1]
	if sc == first and ec == last:
		return cells
	if sc == last and ec == first:
		var rev: Array[Vector2i] = []
		for i in range(cells.size() - 1, -1, -1):
			rev.append(cells[i])
		return rev
	return cells


func _cell_on_map_edge(c: Vector2i, w: int, h: int) -> bool:
	return c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == h - 1


func _cells_form_cardinal_walk_with_edge_terminals(cells: Array[Vector2i], w: int, h: int) -> bool:
	if cells.size() < 2:
		return false
	if not _cell_on_map_edge(cells[0], w, h) or not _cell_on_map_edge(cells[cells.size() - 1], w, h):
		return false
	for i in range(cells.size() - 1):
		var a: Vector2i = cells[i]
		var b: Vector2i = cells[i + 1]
		if absi(a.x - b.x) + absi(a.y - b.y) != 1:
			return false
	return true


func _bfs_cardinal_path_in_allowed(start: Vector2i, goal: Vector2i, allowed: Dictionary) -> Array[Vector2i]:
	var q: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var seen: Dictionary = {start: true}
	while not q.is_empty():
		var cur: Vector2i = q[0]
		q.remove_at(0)
		if cur == goal:
			var out: Array[Vector2i] = []
			var p: Vector2i = goal
			while true:
				out.append(p)
				if p == start:
					break
				if not came_from.has(p):
					return []
				p = came_from[p]
			out.reverse()
			return out
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + dir
			if seen.has(nxt):
				continue
			if not allowed.has(nxt):
				continue
			seen[nxt] = true
			came_from[nxt] = cur
			q.append(nxt)
	return []


func _design_path_cells() -> Array[Vector2i]:
	if dev_force_single_cw_right_turn_path:
		_menu_path_override.clear()
		grid_width = 16
		grid_height = 12
		return _dev_path_cells_single_cw_corner_l(dev_cw_corner_path_variant)
	if not _menu_path_override.is_empty():
		var copy: Array[Vector2i] = []
		for c: Vector2i in _menu_path_override:
			copy.append(c)
		return copy
	return _path_cells_from_pathgrid_generation()


static func _dev_cw_corner_variant_note(v: int) -> String:
	match clampi(v, 0, 3):
		0:
			return "west start: CW (4,5), CCW (4,8)+(12,8), end N (12,0)"
		1:
			return "south start: CW (8,7), CCW (12,7)+(12,3), end W (0,3)"
		2:
			return "north start: CW (10,4), CCW (5,4)+(5,9), end W (0,9)"
		3:
			return "east start: CW (10,6), CCW (10,3)+(4,3), end S (4,11)"
		_:
			return "?"


## Four dev routes (one start edge each): one **CW** then **two** **CCW** corners before the finish. Only [member dev_force_single_cw_right_turn_path] uses this.
func _dev_path_cells_single_cw_corner_l(variant: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	match clampi(variant, 0, 3):
		0:
			## CW (4,5); CCW (4,8) S→E; east to (12,8); CCW (12,8) E→N; north to (12,0)
			for x: int in range(0, 5):
				out.append(Vector2i(x, 5))
			for y: int in range(6, 9):
				out.append(Vector2i(4, y))
			for x: int in range(5, 13):
				out.append(Vector2i(x, 8))
			for y: int in range(7, -1, -1):
				out.append(Vector2i(12, y))
		1:
			## CW (8,7); CCW (12,7) E→N; north to (12,3); CCW (12,3) N→W; west to (0,3)
			for y: int in range(11, 6, -1):
				out.append(Vector2i(8, y))
			for x: int in range(9, 13):
				out.append(Vector2i(x, 7))
			for y: int in range(6, 3, -1):
				out.append(Vector2i(12, y))
			for x: int in range(11, -1, -1):
				out.append(Vector2i(x, 3))
		2:
			## CW (10,4); CCW (5,4) W→S; south to (5,9); CCW (5,9) S→W; west to (0,9)
			for y: int in range(0, 5):
				out.append(Vector2i(10, y))
			for x: int in range(9, 4, -1):
				out.append(Vector2i(x, 4))
			for y: int in range(5, 10):
				out.append(Vector2i(5, y))
			for x: int in range(4, -1, -1):
				out.append(Vector2i(x, 9))
		3:
			## CW (10,6); CCW (10,3) N→W; west to (4,3); CCW (4,3) W→S; south to (4,11)
			for x: int in range(15, 9, -1):
				out.append(Vector2i(x, 6))
			for y: int in range(5, 2, -1):
				out.append(Vector2i(10, y))
			for x: int in range(9, 3, -1):
				out.append(Vector2i(x, 3))
			for y: int in range(4, 12):
				out.append(Vector2i(4, y))
		_:
			for x: int in range(0, 5):
				out.append(Vector2i(x, 5))
			for y: int in range(6, 9):
				out.append(Vector2i(4, y))
			for x: int in range(5, 13):
				out.append(Vector2i(x, 8))
			for y: int in range(7, -1, -1):
				out.append(Vector2i(12, y))
	return out


func _dev_sync_path_grid_to_current_path() -> void:
	var pg: Node = _path_grid_for_waves()
	if pg == null or not pg.has_method("load_map_data"):
		return
	var pairs: Array = []
	for c: Vector2i in _path_cells:
		pairs.append([c.x, c.y])
	var d: Dictionary = {
		"cols": grid_width,
		"rows": grid_height,
		"path_cells": pairs,
		"start_cell": [_path_cells[0].x, _path_cells[0].y],
		"end_cell": [_path_cells[_path_cells.size() - 1].x, _path_cells[_path_cells.size() - 1].y],
		"tower_locators": [],
		"decor_cells": [],
		"decor_entries": [],
		"starting_cash": starting_cash,
		"worm_kill_reward": enemy_kill_reward,
		"wave_config": {"time_between_waves_sec": 12.0, "waves": []},
	}
	pg.call("load_map_data", d, false)


func _path_cells_from_pathgrid_generation() -> Array[Vector2i]:
	## Keep the generator out of the tree: [PathGrid._sync_enemy_path_curve] would otherwise rewrite [code]Main/MapEditRoot/EditorPathPreview/Path[/code].
	if _path_grid_script_for_temp_gen == null:
		var res: Resource = load("res://scripts/PathGrid.gd")
		if res is GDScript:
			_path_grid_script_for_temp_gen = res as GDScript
	if _path_grid_script_for_temp_gen == null:
		push_warning("IsoLevel: PathGrid.gd failed to load; cannot run temp path generator.")
		return []
	var gen: Node2D = _path_grid_script_for_temp_gen.new() as Node2D
	gen.name = "TempPathGenerator"
	var rnd_variant: Variant = gen.call("run_random_path_generation_sync", grid_width, grid_height)
	gen.queue_free()
	var out: Array[Vector2i] = []
	if rnd_variant is Array:
		for item in rnd_variant as Array:
			if item is Vector2i:
				out.append(item as Vector2i)
			elif item is Vector2:
				var v2: Vector2 = item as Vector2
				out.append(Vector2i(int(v2.x), int(v2.y)))
	return out


func _in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < grid_width and c.y < grid_height


func _ref_cell_for_path_geometry() -> Vector2i:
	if _in_bounds(_start_cell):
		return _start_cell
	return Vector2i(clampi(grid_width / 2, 0, maxi(0, grid_width - 1)), clampi(grid_height / 2, 0, maxi(0, grid_height - 1)))


## Direction-authored straight atlas pick (N/E/S/W) from cardinal step.
func _straight_atlas_for_step(step: Vector2i) -> Vector2i:
	match step:
		Vector2i(0, -1):
			return ATLAS_PATH_STRAIGHT_N
		Vector2i(1, 0):
			return ATLAS_PATH_STRAIGHT_E
		Vector2i(0, 1):
			## Opposite direction of N uses same visual straight to avoid directional 1px drift.
			return ATLAS_PATH_STRAIGHT_N
		Vector2i(-1, 0):
			## Opposite direction of E uses same visual straight to avoid directional 1px drift.
			return ATLAS_PATH_STRAIGHT_E
		_:
			return ATLAS_PATH_STRAIGHT_N


## 90° corners: compare [param d_out] to one CCW / one CW step from [param d_in] (screen y-down cardinals).
## **CW** (“math right”) uses [constant ATLAS_PATH_RIGHT_*] (cols 7–10; user-validated: [code]d_in=(0,-1)[/code] → [code]d_out=(1,0)[/code] = [constant ATLAS_PATH_RIGHT_0]). Source PNG depends on [member path_corner_swap_lr_bake_sources] / [member IsoTilesetBuilder.swap_path_corner_lr_sources_for_next_build].
## **CCW** uses [constant ATLAS_PATH_LEFT_*] (cols 3–6); same bake swap applies.
## Then [method IsoPathTileCalibration.apply_corner_atlas] (CW) or [method IsoPathTileCalibration.apply_left_corner_atlas_for_ccw] (CCW) applies [code]user://iso_path_tile_calibration.json[/code] slot nudges (skipped when [member path_debug_uniform_right_corner]).
## [param d_in] = [code]curr - prev[/code], [param d_out] = [code]next - curr[/code] (unit cardinals).
static func _path_grid_turn_left(d_in: Vector2i) -> Vector2i:
	## One 90° CCW step on the {E,N,W,S} cardinal cross (Godot y-down).
	return Vector2i(d_in.y, -d_in.x)


static func _path_grid_turn_right(d_in: Vector2i) -> Vector2i:
	## One 90° CW step on the same cross.
	return Vector2i(-d_in.y, d_in.x)


static func _corner_atlas_math_ccw(d_in: Vector2i) -> Vector2i:
	## d_out == CCW(d_in) → [constant ATLAS_PATH_LEFT_*] (see [method _corner_atlas_math_cw] for CW).
	match d_in:
		Vector2i(1, 0):
			return ATLAS_PATH_LEFT_3
		Vector2i(0, -1):
			return ATLAS_PATH_LEFT_0
		Vector2i(-1, 0):
			return ATLAS_PATH_LEFT_1
		Vector2i(0, 1):
			return ATLAS_PATH_LEFT_2
		_:
			return ATLAS_PATH_LEFT_0


static func _corner_atlas_math_cw(d_in: Vector2i) -> Vector2i:
	## d_out == CW(d_in) → baked **RIGHT_*** columns (zoom-validated N→E = [constant ATLAS_PATH_RIGHT_0]).
	match d_in:
		Vector2i(1, 0):
			return ATLAS_PATH_RIGHT_1
		Vector2i(0, 1):
			return ATLAS_PATH_RIGHT_2
		Vector2i(-1, 0):
			return ATLAS_PATH_RIGHT_3
		Vector2i(0, -1):
			return ATLAS_PATH_RIGHT_0
		_:
			return ATLAS_PATH_RIGHT_0


func _corner_atlas_for_directed_turn(d_in: Vector2i, d_out: Vector2i) -> Vector2i:
	if path_debug_uniform_right_corner:
		return ATLAS_PATH_RIGHT_0
	var raw: Vector2i = ATLAS_PATH_LEFT_0
	if d_out == _path_grid_turn_left(d_in):
		raw = _corner_atlas_math_ccw(d_in)
		return IsoPathTileCalibration.apply_left_corner_atlas_for_ccw(raw)
	if d_out == _path_grid_turn_right(d_in):
		raw = _corner_atlas_math_cw(d_in)
		return IsoPathTileCalibration.apply_corner_atlas(raw)
	return IsoPathTileCalibration.apply_corner_atlas(raw)


func _atlas_for_cell(c: Vector2i) -> Vector2i:
	if c == _start_cell:
		return ATLAS_PATH_START
	if c == _end_cell:
		return ATLAS_PATH_END
	if _path_lookup.has(c):
		return _atlas_for_path_walk_cell(c)
	if _decor_cells.has(c):
		var sid: String = str(_decor_cells.get(c, ""))
		if sid.is_empty():
			return ATLAS_GRASS
		var atl: Variant = IsoTilesetBuilder.last_built_decor_id_to_atlas.get(sid, null)
		if atl is Vector2i:
			return atl as Vector2i
		return ATLAS_GRASS
	if _tower_locator_cells.has(c):
		return ATLAS_TOWER_PAD
	return _atlas_for_unused_floor(c)


func _unused_floor_texture_salt() -> int:
	var h: int = int(hash(grid_width) ^ hash(grid_height))
	for c: Vector2i in _path_cells:
		h = int(h ^ hash(c))
	return h


func _atlas_for_unused_floor(c: Vector2i) -> Vector2i:
	## Inside-grid empty cells should stay neutral floor; space textures are rendered only by VoidWorldFill outside the board.
	return ATLAS_GRASS


## Path tile art for cells that are not the authored start/end markers (see [constant ATLAS_PATH_START] / [constant ATLAS_PATH_END]).
## Interior cells: [code]d_in[/code] = heading into tile, [code]d_out[/code] = heading out (same as first segment’s “forward” chain along [member _path_cells]).
func _atlas_for_path_walk_cell(c: Vector2i) -> Vector2i:
	if _path_cross_cells.has(c):
		return ATLAS_PATH_CROSS
	var n: int = _path_cells.size()
	if n < 3:
		if n == 2:
			return _straight_atlas_for_step(_path_cells[1] - _path_cells[0])
		return ATLAS_PATH_STRAIGHT_N
	var idx: Variant = _path_cell_to_index.get(c, null)
	var i: int = (int(idx) if idx != null else _path_cells.find(c))
	if i < 0:
		return ATLAS_PATH_STRAIGHT_N
	if i <= 0:
		return _straight_atlas_for_step(_path_cells[1] - _path_cells[0])
	if i >= n - 1:
		return _straight_atlas_for_step(_path_cells[n - 1] - _path_cells[n - 2])
	var prev: Vector2i = _path_cells[i - 1]
	var nxt: Vector2i = _path_cells[i + 1]
	var d_in: Vector2i = c - prev
	var d_out: Vector2i = nxt - c
	if d_in == d_out:
		return _straight_atlas_for_step(d_in)
	if absi(d_in.x) + absi(d_in.y) != 1 or absi(d_out.x) + absi(d_out.y) != 1:
		return _straight_atlas_for_step(d_in)
	## 180° U-turn: opposite cardinals — keep a straight tile; only true 90° bends use corner columns.
	if d_in.x * d_out.x + d_in.y * d_out.y != 0:
		return _straight_atlas_for_step(d_in)
	return _corner_atlas_for_directed_turn(d_in, d_out)


## -1 = not a 90° path corner; 0 = CCW (left turn); 1 = CW (right turn).
func _path_corner_chirality_at(c: Vector2i) -> int:
	if not _path_lookup.has(c) or c == _start_cell or c == _end_cell:
		return -1
	var idx_v: Variant = _path_cell_to_index.get(c, null)
	var i: int = (int(idx_v) if idx_v != null else _path_cells.find(c))
	if i < 0:
		return -1
	var n: int = _path_cells.size()
	if n < 3 or i <= 0 or i >= n - 1:
		return -1
	var prev: Vector2i = _path_cells[i - 1]
	var nxt: Vector2i = _path_cells[i + 1]
	var d_in: Vector2i = c - prev
	var d_out: Vector2i = nxt - c
	if d_in == d_out:
		return -1
	if absi(d_in.x) + absi(d_in.y) != 1 or absi(d_out.x) + absi(d_out.y) != 1:
		return -1
	if d_in.x * d_out.x + d_in.y * d_out.y != 0:
		return -1
	if d_out == _path_grid_turn_left(d_in):
		return 0
	if d_out == _path_grid_turn_right(d_in):
		return 1
	return -1


## CCW / LEFT-bank elbows: optional 180° tile transform (see [member path_ccw_left_bank_legacy_flip_180]).
func _path_corner_tile_alternative_for_atlas(atlas: Vector2i, chirality: int) -> int:
	if atlas == ATLAS_PATH_CROSS:
		return 0
	if not path_ccw_left_bank_legacy_flip_180:
		return 0
	if chirality != 0:
		return 0
	if atlas.x < 3 or atlas.x > 6:
		return 0
	return TileSetAtlasSource.TRANSFORM_FLIP_H | TileSetAtlasSource.TRANSFORM_FLIP_V


func _set_ground_cell_atlas(c: Vector2i) -> void:
	if not _in_bounds(c):
		return
	var atlas: Vector2i = _atlas_for_cell(c)
	var alt: int = _path_corner_tile_alternative_for_atlas(atlas, _path_corner_chirality_at(c))
	_ground_layer.set_cell(c, TILE_SOURCE_ID, atlas, alt)


func _sync_play_grid_overlay() -> void:
	if _play_grid_overlay != null and _play_grid_overlay.has_method("configure"):
		_play_grid_overlay.call("configure", _tile_map, grid_width, grid_height, _path_cells, _path_lookup, _tower_locator_cells)


func _apply_iso_pixel_texture_filters() -> void:
	## Path / floor atlas is authored as pixel art; default linear sampling softens fine street edges when zoomed.
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		vp.canvas_item_default_texture_repeat = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_REPEAT_DISABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ysort.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tile_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _paint_tiles() -> void:
	## Without a full clear, shrinking the map or fixing the path leaves old path/start/end tiles outside the new bounds (ghost markers).
	_ground_layer.clear()
	for y in range(grid_height):
		for x in range(grid_width):
			_set_ground_cell_atlas(Vector2i(x, y))
	_path_debug_maybe_log_atlas_picks()


func _path_debug_maybe_log_atlas_picks() -> void:
	if not path_debug_log_atlas_picks:
		return
	var n: int = _path_cells.size()
	if n < 1:
		print("IsoLevel path_debug_log_atlas_picks: empty _path_cells")
		return
	print("IsoLevel path_debug_log_atlas_picks: %d cells (atlas x: 1–2 straight, 3–6 LEFT / 7–10 RIGHT corners)" % n)
	for i: int in range(n):
		var c: Vector2i = _path_cells[i]
		var atlas: Vector2i = _atlas_for_cell(c)
		var role: String = "start" if c == _start_cell else ("end" if c == _end_cell else "walk")
		var detail: String = ""
		if n >= 3 and i > 0 and i < n - 1 and role == "walk":
			var prev: Vector2i = _path_cells[i - 1]
			var nxt: Vector2i = _path_cells[i + 1]
			var d_in: Vector2i = c - prev
			var d_out: Vector2i = nxt - c
			detail = " d_in=%s d_out=%s" % [d_in, d_out]
		print("  [%d] cell=%s role=%s atlas=%s%s" % [i, c, role, atlas, detail])


## Logical cell center in TileMap local space, plus [member TileData.texture_origin] so the path
## matches where the diamond art is drawn ([method TileMap.map_to_local] ignores texture origin).
func _enemy_path_point_for_cell(cell: Vector2i) -> Vector2:
	var cell_center: Vector2 = _tile_map.map_to_local(cell)
	var p: Vector2 = cell_center
	var td: TileData = _ground_layer.get_cell_tile_data(cell)
	if td:
		p += Vector2(td.texture_origin)
	if path_walk_edge_inset_px > 0.001:
		## Inset along (cell center → art pivot) to keep units off the diamond edge / “on the street”.
		var toward: Vector2 = cell_center - p
		var d: float = toward.length()
		if d > 0.5:
			p += toward.normalized() * minf(path_walk_edge_inset_px, d * 0.92)
	return p


## [Curve2D] defaults to smooth Bézier handles between points, which pulls the route toward tile
## corners. Use colinear one-third tangents so each segment is a straight line through cell centers.
func _segment_proper_cross_iso(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var ip: Vector2 = _proper_cross_intersection_point(a, b, c, d)
	return ip.x < 1e20


## Intersection of open segments [code]a→b[/code] and [code]c→d[/code] in the same space as [member _enemy_path_route_pts]; invalid if not a proper cross (same eps as [method _segment_proper_cross_iso]).
func _proper_cross_intersection_point(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2:
	var invalid := Vector2(1e30, 1e30)
	var eps: float = 3.5
	var ab: Vector2 = b - a
	var cd: Vector2 = d - c
	var den: float = ab.x * cd.y - ab.y * cd.x
	if absf(den) < 1e-8:
		return invalid
	var ca: Vector2 = c - a
	var t: float = (ca.x * cd.y - ca.y * cd.x) / den
	var u: float = (ca.x * ab.y - ca.y * ab.x) / den
	if t <= eps or t >= 1.0 - eps or u <= eps or u >= 1.0 - eps:
		return invalid
	return a + ab * t


func _rebuild_path_cross_cells() -> void:
	_path_cross_cells.clear()
	var n: int = _path_cells.size()
	if n < 2:
		return
	## “Two lanes on one tile”: same grid cell appears more than once in the authored walkway order.
	var visit_counts: Dictionary = {}
	for c: Vector2i in _path_cells:
		var key: Vector2i = c
		visit_counts[key] = int(visit_counts.get(key, 0)) + 1
	for c2 in visit_counts:
		if int(visit_counts[c2]) >= 2:
			_path_cross_cells[c2 as Vector2i] = true
	var pts := PackedVector2Array()
	pts.resize(n)
	for i: int in range(n):
		pts[i] = _enemy_path_point_for_cell(_path_cells[i])
	var ec: int = n - 1
	var tw: float = float(IsoTilesetBuilder.TILE_SIZE.x)
	if _tile_map.tile_set != null:
		tw = float(_tile_map.tile_set.tile_size.x)
	## Same segment intersection test as bridge deck; only the **closest** path vertex to the crossing gets [constant ATLAS_PATH_CROSS].
	## Keep this radius tight: a too-large snap can falsely classify sharp bends as “crossings” and paint [constant ATLAS_PATH_CROSS] on a corner cell.
	var snap_r2: float = maxf(6.0, tw * 0.14)
	snap_r2 *= snap_r2
	for e: int in range(ec):
		for j: int in range(e - 1):
			var ip: Vector2 = _proper_cross_intersection_point(pts[e], pts[e + 1], pts[j], pts[j + 1])
			if ip.x > 1e20:
				continue
			var best_k: int = -1
			var best_d2: float = 1e30
			for k: int in range(pts.size()):
				var d2k: float = ip.distance_squared_to(pts[k])
				if d2k < best_d2:
					best_d2 = d2k
					best_k = k
			if best_k >= 0 and best_d2 <= snap_r2:
				_path_cross_cells[_path_cells[best_k]] = true


func _rebuild_path_edge_decks_and_under(pts: PackedVector2Array) -> void:
	_path_edge_deck.clear()
	_path_edge_is_under.clear()
	var ec: int = pts.size() - 1
	if ec <= 0:
		return
	_path_edge_deck.resize(ec)
	_path_edge_is_under.resize(ec)
	for i: int in range(ec):
		_path_edge_deck[i] = 0
		_path_edge_is_under[i] = false
	for e: int in range(ec):
		for j: int in range(e - 1):
			if _segment_proper_cross_iso(pts[e], pts[e + 1], pts[j], pts[j + 1]):
				_path_edge_deck[e] = maxi(_path_edge_deck[e], _path_edge_deck[j] + 1)
				## Earlier segment along the route is the underpass leg; the later segment is the bridge (matches typical tile paint order).
				_path_edge_is_under[j] = true


func _path_bridge_nearest_edge_index_at_local(local: Vector2) -> int:
	var pts: PackedVector2Array = _enemy_path_route_pts
	if pts.size() < 2:
		return 0
	var best_i: int = 0
	var best_d2: float = 1e30
	for i: int in range(pts.size() - 1):
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(local, pts[i], pts[i + 1])
		var d2: float = local.distance_squared_to(q)
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
	return best_i


## Bridge / overpass deck for a world position: which route edge the head is nearest to, then that edge's stack height.
func path_bridge_deck_at_world(world: Vector2) -> int:
	if _path_edge_deck.is_empty() or _enemy_path_route_pts.size() < 2:
		return 0
	var local: Vector2 = _enemy_path.to_local(world)
	var best_i: int = _path_bridge_nearest_edge_index_at_local(local)
	return clampi(_path_edge_deck[best_i], 0, 64)


## [PathFollow2D] [member CanvasItem.z_index] (relative): 0 on normal legs; negative only on the **under** segment at a self‑crossing so worms sit under the bridge art.
func path_bridge_path_follow_z_index_at_world(world: Vector2) -> int:
	if _path_edge_deck.is_empty() or _enemy_path_route_pts.size() < 2:
		return 0
	var mx: int = 0
	for d: int in _path_edge_deck:
		mx = maxi(mx, d)
	if mx <= 0:
		return 0
	var local: Vector2 = _enemy_path.to_local(world)
	var best_i: int = _path_bridge_nearest_edge_index_at_local(local)
	if best_i < 0 or best_i >= _path_edge_is_under.size():
		return 0
	if _path_edge_is_under[best_i]:
		return -10 + clampi(_path_edge_deck[best_i], 0, 12) * 2
	return 0


func _curve2d_straight_through(points: PackedVector2Array) -> Curve2D:
	var cv := Curve2D.new()
	var n: int = points.size()
	if n == 0:
		return cv
	if n == 1:
		cv.add_point(points[0], Vector2.ZERO, Vector2.ZERO)
		return cv
	for i in range(n):
		var p: Vector2 = points[i]
		var v_in := Vector2.ZERO
		var v_out := Vector2.ZERO
		if i > 0:
			v_in = (points[i - 1] - p) / 3.0
		if i < n - 1:
			v_out = (points[i + 1] - p) / 3.0
		cv.add_point(p, v_in, v_out)
	return cv


## Chaikin-style subdivision (same idea as [code]PathGrid._smooth_polyline[/code]) so sharp grid corners become smooth arcs; Chrome Rats use this.
func _smooth_polyline_chrome_s1(src: PackedVector2Array, strength: float, passes: int) -> PackedVector2Array:
	if src.size() < 3:
		return src
	var s: float = clampf(strength, 0.0, 0.49)
	var out: PackedVector2Array = src
	for _i in range(maxi(0, passes)):
		if out.size() < 3:
			break
		var next: PackedVector2Array = PackedVector2Array()
		next.append(out[0])
		for j in range(out.size() - 1):
			var a: Vector2 = out[j]
			var b: Vector2 = out[j + 1]
			var q: Vector2 = a.lerp(b, s)
			var r: Vector2 = a.lerp(b, 1.0 - s)
			next.append(q)
			next.append(r)
		next.append(out[out.size() - 1])
		out = next
	return out


const _CHROME_S1_CORNER_SMOOTH: float = 0.42
const _CHROME_S1_SMOOTH_PASSES: int = 5


func _sync_chrome_s1_path_curve() -> void:
	if not is_instance_valid(_chrome_s1_path):
		return
	if _enemy_path_route_pts.size() < 2:
		_chrome_s1_path.curve = Curve2D.new()
		return
	var smooth: PackedVector2Array = _smooth_polyline_chrome_s1(
		_enemy_path_route_pts, _CHROME_S1_CORNER_SMOOTH, _CHROME_S1_SMOOTH_PASSES
	)
	var cv: Curve2D = _curve2d_straight_through(smooth)
	cv.bake_interval = 3.0
	_chrome_s1_path.curve = cv


func _ensure_chrome_s1_path_node() -> Path2D:
	if is_instance_valid(_chrome_s1_path):
		_sync_chrome_s1_path_curve()
		return _chrome_s1_path
	var p := Path2D.new()
	p.name = "ChromeRatPath"
	p.position = Vector2.ZERO
	_enemy_path.add_child(p)
	_chrome_s1_path = p
	_sync_chrome_s1_path_curve()
	return p


func _queue_free_enemy_path_followers() -> void:
	for c in get_tree().get_nodes_in_group("parade_movers"):
		if is_instance_valid(c):
			c.queue_free()
	for c in _enemy_path.get_children():
		if c is PathFollow2D:
			c.queue_free()
		elif c is Path2D and c == _chrome_s1_path:
			for c2 in c.get_children():
				if c2 is PathFollow2D:
					c2.queue_free()


## True when [member _path_cells] is one cardinal step per tile from [member _start_cell] to [member _end_cell].
func _path_cells_is_valid_walk_sequence() -> bool:
	var n: int = _path_cells.size()
	if n < 2:
		return false
	if _path_cells[0] != _start_cell or _path_cells[n - 1] != _end_cell:
		return false
	for i in range(n - 1):
		var a: Vector2i = _path_cells[i]
		var b: Vector2i = _path_cells[i + 1]
		var manh: int = absi(a.x - b.x) + absi(a.y - b.y)
		if manh != 1:
			return false
	return true


## Ordered cells for the enemy [Curve2D]: use the designed walkway order unless towers block path tiles (then A*).
func _enemy_route_cells() -> Array[Vector2i]:
	if not _pathfinder.blocked_path_cells.is_empty():
		return _pathfinder.get_cell_path(_start_cell, _end_cell)
	if _path_cells_is_valid_walk_sequence():
		var out: Array[Vector2i] = []
		for c: Vector2i in _path_cells:
			out.append(c)
		return out
	return _pathfinder.get_cell_path(_start_cell, _end_cell)


func _rebuild_enemy_path_curve() -> bool:
	var cells: Array[Vector2i] = _enemy_route_cells()
	## Runtime safety: if pathfinder route is unexpectedly empty, use authored walkway order directly
	## so spawns still have a valid curve instead of silently failing.
	if cells.is_empty() and _path_cells.size() >= 2 and _path_cells_is_valid_walk_sequence():
		for c in _path_cells:
			cells.append(c)
		push_warning("IsoLevel._rebuild_enemy_path_curve: route fallback to authored _path_cells (%d)." % cells.size())
	if cells.size() < 2:
		_enemy_path_route_pts = PackedVector2Array()
		_path_edge_deck.clear()
		_path_edge_is_under.clear()
		_enemy_path.curve = Curve2D.new()
		_sync_energy_path_line()
		_sync_chrome_s1_path_curve()
		return false
	var pts := PackedVector2Array()
	for i in range(cells.size()):
		pts.append(_enemy_path_point_for_cell(cells[i]))
	_enemy_path_route_pts = pts
	_rebuild_path_edge_decks_and_under(pts)
	var cv := _curve2d_straight_through(pts)
	cv.bake_interval = 3.0
	_enemy_path.curve = cv
	_sync_energy_path_line()
	_sync_chrome_s1_path_curve()
	return true


func _setup_energy_path_visual() -> void:
	if _energy_path_line == null:
		return
	if not show_energy_path_glow:
		_energy_path_line.visible = false
		_energy_path_line.material = null
		_energy_path_line.clear_points()
		_energy_path_line.antialiased = false
		return
	_energy_path_line.visible = true
	_energy_path_line.antialiased = false
	var smat := ShaderMaterial.new()
	smat.shader = preload("res://shaders/energy_path_line.gdshader")
	_energy_path_line.material = smat
	_energy_path_line.default_color = Color(1, 1, 1, 1)
	var tw: float = float(IsoTilesetBuilder.TILE_SIZE.x)
	if _tile_map.tile_set:
		tw = float(_tile_map.tile_set.tile_size.x)
	_energy_path_line.width = clampf(tw * 0.22, 7.0, 16.0)
	_sync_energy_path_line()


func _sync_energy_path_line() -> void:
	if _energy_path_line == null:
		return
	if not show_energy_path_glow:
		_energy_path_line.visible = false
		_energy_path_line.clear_points()
		return
	var cv: Curve2D = _enemy_path.curve
	if cv == null or cv.point_count == 0:
		_energy_path_line.clear_points()
		return
	_energy_path_line.points = cv.get_baked_points()


func _center_camera() -> void:
	_camera.make_current()
	_zoom_level = clampf(camera_zoom, zoom_min, zoom_max)
	_apply_zoom_to_camera()
	## Snap immediately so we never frame stale space (e.g. after randomize); deferred pass refines for HUD rect.
	_camera.global_position = _path_world_center()
	_clamp_camera_to_keep_grid_visible()
	call_deferred("_apply_camera_play_area_nudge")


func _recenter_camera_position_only() -> void:
	_camera.global_position = _path_world_center()
	_clamp_camera_to_keep_grid_visible()
	call_deferred("_apply_camera_play_area_nudge")


func refit_camera_to_visible_play_area() -> void:
	call_deferred("_apply_camera_play_area_nudge")


func _path_world_center() -> Vector2:
	if _path_cells.is_empty():
		var mid := Vector2i(grid_width / 2, grid_height / 2)
		return _tile_map_cell_center_world(mid)
	var acc := Vector2.ZERO
	for c: Vector2i in _path_cells:
		acc += _tile_map_cell_center_world(c)
	return acc / float(_path_cells.size())


func _tile_map_cell_center_world(cell: Vector2i) -> Vector2:
	var local_map: Vector2 = _tile_map.map_to_local(cell)
	var td: TileData = _ground_layer.get_cell_tile_data(cell)
	if td:
		local_map += Vector2(td.texture_origin)
	return _tile_map.to_global(local_map)


## Places the path centroid at the viewport center, then pans so it sits in the middle of the band above the
## bottom [IsoHUD] bar (and slightly left if the top [PlayerHUD] strip is visible).
## Uses viewport center as the “actual” screen point for the centroid — [Camera2D] centers [member Camera2D.global_position]
## on screen; do not use [code]get_canvas_transform() * path_world[/code] (wrong space / breaks with camera stack).
func _apply_camera_play_area_nudge() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vs: Vector2 = vp.get_visible_rect().size
	if vs.x < 8.0 or vs.y < 8.0:
		return
	var path_world: Vector2 = _path_world_center()
	_camera.global_position = path_world
	var viewport_center := Vector2(vs.x * 0.5, vs.y * 0.5)
	var desired: Vector2 = _desired_path_focus_screen_point(vs)
	var screen_delta: Vector2 = desired - viewport_center
	if screen_delta.length_squared() < 0.25:
		_clamp_camera_to_keep_grid_visible()
		return
	var inv: Transform2D = vp.get_canvas_transform().affine_inverse()
	_camera.global_position -= inv.basis_xform(screen_delta)
	_clamp_camera_to_keep_grid_visible()


func _desired_path_focus_screen_point(viewport_size: Vector2) -> Vector2:
	var x: float = viewport_size.x * 0.5
	var y: float = viewport_size.y * 0.5
	var top_panel: Control = get_node_or_null("../IsoHUD/PlayerHUD") as Control
	if top_panel != null and top_panel.visible:
		var tr: Rect2 = top_panel.get_global_rect()
		var inset: float = mini(tr.size.x * 0.35, viewport_size.x * 0.12)
		x = clampf(viewport_size.x * 0.5 - inset, viewport_size.x * 0.22, viewport_size.x * 0.5)
	return Vector2(x, y)


func _on_viewport_size_changed() -> void:
	refit_camera_to_visible_play_area()


func _grid_world_bounds_rect() -> Rect2:
	var min_v := Vector2(1e18, 1e18)
	var max_v := Vector2(-1e18, -1e18)
	for c: Vector2i in [Vector2i.ZERO, Vector2i(grid_width, 0), Vector2i(grid_width, grid_height), Vector2i(0, grid_height)]:
		var gp: Vector2 = _tile_map.to_global(_tile_map.map_to_local(c))
		min_v.x = minf(min_v.x, gp.x)
		min_v.y = minf(min_v.y, gp.y)
		max_v.x = maxf(max_v.x, gp.x)
		max_v.y = maxf(max_v.y, gp.y)
	return Rect2(min_v, max_v - min_v)


func _clamp_camera_to_keep_grid_visible() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var gr: Rect2 = _grid_world_bounds_rect().grow(camera_keep_grid_visible_margin)
	var grid_raw: Rect2 = _grid_world_bounds_rect()
	var z: float = maxf(0.001, _camera.zoom.x)
	var vs: Vector2 = vp.get_visible_rect().size
	var half: Vector2 = Vector2(vs.x / (2.0 * z), vs.y / (2.0 * z))
	var lo_x: float = gr.position.x - half.x
	var hi_x: float = gr.end.x + half.x
	var lo_y: float = gr.position.y - half.y
	var hi_y: float = gr.end.y + half.y
	if lo_x > hi_x:
		var mx: float = (gr.position.x + gr.end.x) * 0.5
		lo_x = mx
		hi_x = mx
	if lo_y > hi_y:
		var my: float = (gr.position.y + gr.end.y) * 0.5
		lo_y = my
		hi_y = my
	var hard_m: float = maxf(0.0, camera_min_grid_visible_world_margin)
	var keep_lo_x: float = grid_raw.position.x + hard_m - half.x
	var keep_hi_x: float = grid_raw.end.x - hard_m + half.x
	var keep_lo_y: float = grid_raw.position.y + hard_m - half.y
	var keep_hi_y: float = grid_raw.end.y - hard_m + half.y
	if keep_lo_x > keep_hi_x:
		var kx: float = (grid_raw.position.x + grid_raw.end.x) * 0.5
		keep_lo_x = kx
		keep_hi_x = kx
	if keep_lo_y > keep_hi_y:
		var ky: float = (grid_raw.position.y + grid_raw.end.y) * 0.5
		keep_lo_y = ky
		keep_hi_y = ky
	lo_x = maxf(lo_x, keep_lo_x)
	hi_x = minf(hi_x, keep_hi_x)
	lo_y = maxf(lo_y, keep_lo_y)
	hi_y = minf(hi_y, keep_hi_y)
	if lo_x > hi_x:
		var cx: float = (keep_lo_x + keep_hi_x) * 0.5
		lo_x = cx
		hi_x = cx
	if lo_y > hi_y:
		var cy: float = (keep_lo_y + keep_hi_y) * 0.5
		lo_y = cy
		hi_y = cy
	_camera.global_position.x = clampf(_camera.global_position.x, lo_x, hi_x)
	_camera.global_position.y = clampf(_camera.global_position.y, lo_y, hi_y)
	_snap_camera_to_zoom_pixel()


func _pan_by_screen_delta(screen_delta: Vector2) -> void:
	if screen_delta.length_squared() < 0.0001:
		return
	var inv: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
	var world_delta: Vector2 = inv.basis_xform(screen_delta)
	_camera.global_position -= world_delta
	_clamp_camera_to_keep_grid_visible()


## Snap camera world position to whole world pixels to keep atlas texels phase-stable while panning/zooming.
func _snap_camera_to_zoom_pixel() -> void:
	var gp: Vector2 = _camera.global_position
	gp.x = round(gp.x)
	gp.y = round(gp.y)
	_camera.global_position = gp


func _zoom_snap_to_ladder(z: float) -> float:
	var zc: float = clampf(z, zoom_min, zoom_max)
	var step: float = maxf(0.0001, zoom_ladder_step)
	var k: int = int(round((zc - zoom_min) / step))
	return clampf(zoom_min + float(k) * step, zoom_min, zoom_max)


func _apply_zoom_to_camera() -> void:
	_zoom_level = clampf(_zoom_level, zoom_min, zoom_max)
	if zoom_snap_to_ladder:
		_zoom_level = _zoom_snap_to_ladder(_zoom_level)
	_camera.zoom = Vector2(_zoom_level, _zoom_level)
	_clamp_camera_to_keep_grid_visible()


func _adjust_zoom_scroll(direction: int) -> void:
	var z0: float = (_zoom_snap_to_ladder(_zoom_level) if zoom_snap_to_ladder else _zoom_level)
	if direction > 0:
		_zoom_level = z0 * zoom_scroll_factor
	else:
		_zoom_level = z0 / zoom_scroll_factor
	_apply_zoom_to_camera()


func _adjust_zoom_keys(direction: int) -> void:
	var s: float = zoom_key_step * float(direction)
	_zoom_level = _zoom_level + s
	_apply_zoom_to_camera()


func play_run() -> void:
	_game_cleared = false
	_run_active = true
	_wave_index = 0
	## Always clear any stale followers/movers before a new run; hidden leftovers inflated UNIT counts.
	_queue_free_enemy_path_followers()
	if not _ensure_runtime_wave_state("play_run"):
		_run_active = false
		run_state_changed.emit(false)
		push_error("IsoLevel.play_run: aborting because no runtime wave config is available.")
		return
	total_waves = maxi(1, total_waves)
	run_state_changed.emit(true)
	_apply_starting_economy()
	## [method reset_level] and PathGrid/iso drift can leave [member _enemy_path] with no [Curve2D]; spawners still run but nothing visible moves.
	if not _rebuild_enemy_path_curve():
		push_error("IsoLevel.play_run: enemy path has no valid curve. PathGrid and the isometric map are out of sync — in Map tool use the control that applies the dimetric path to the battlefield, or re-open this map from the library list.")


func reset_level() -> void:
	_run_active = false
	_wave_spawning = false
	_game_cleared = false
	_wave_index = 0
	_dismiss_interaction_popup()
	_clear_selected_tower()
	for c in _towers_root.get_children():
		c.queue_free()
	_queue_free_enemy_path_followers()
	for c in _projectiles_root.get_children():
		c.queue_free()
	_tower_by_cell.clear()
	_pathfinder.clear_path_blocks()
	_rebuild_enemy_path_curve()
	if reset_zoom_on_level_reset:
		_zoom_level = clampf(camera_zoom, zoom_min, zoom_max)
		_apply_zoom_to_camera()
	if reset_pan_on_level_reset:
		_recenter_camera_position_only()
	run_state_changed.emit(false)
	## Must run before [member starting_cash] is applied to [PlayerEconomy] — otherwise money stays one refresh behind the live [PathGrid].
	refresh_wave_count_from_path_grid()
	var econ: Node = get_node_or_null("../PlayerEconomy")
	if econ:
		econ.money = starting_cash
		if econ.has_signal("money_changed"):
			econ.money_changed.emit(econ.money)
	var fl: Node = get_node_or_null("../FinishLineHealth")
	if fl and fl.has_method("reset_to_full"):
		fl.reset_to_full()


func set_endless_waves(on: bool) -> void:
	_endless_waves = on


func is_endless_mode() -> bool:
	return _endless_waves


## Same live node as [member StartMenu.path_grid_path] on Main ([code]MapEditRoot/PathGrid[/code] under the scene root). Export lets alternate scene layouts override.
@export var path_grid_for_waves: NodePath = ^"../MapEditRoot/PathGrid"


func _path_grid_for_waves() -> Node:
	if not path_grid_for_waves.is_empty():
		var n0: Node = get_node_or_null(path_grid_for_waves)
		if n0 != null and is_instance_valid(n0):
			return n0
	var par: Node = get_parent()
	if par != null:
		var n1: Node = par.get_node_or_null("MapEditRoot/PathGrid")
		if n1 != null and is_instance_valid(n1):
			return n1
	return get_node_or_null("../MapEditRoot/PathGrid")


## After the level editor updates [PathGrid] waves without a full map rebuild, keep [member total_waves] and [member starting_cash] aligned.
func refresh_wave_count_from_path_grid() -> void:
	var pg: Node = _path_grid_for_waves()
	if pg == null:
		if not _warned_path_grid_for_waves_missing:
			_warned_path_grid_for_waves_missing = true
			push_warning("IsoLevel.refresh_wave_count_from_path_grid: PathGrid not found (export path_grid_for_waves = %s)." % str(path_grid_for_waves))
		return
	_warned_path_grid_for_waves_missing = false
	## PathGrid is the live source for map starting cash; Apply in the drawer does not reload this node, so stale [member starting_cash] used to ignore editor changes until a full map reload.
	var cash_v: Variant = pg.get("map_starting_cash")
	if cash_v != null:
		starting_cash = maxi(0, int(round(float(cash_v))))
	var mw: Variant = pg.get("map_waves")
	if not (mw is Array) or (mw as Array).is_empty():
		## Do not call [method PathGrid.ensure_wave_config] here — it replaces the schedule with 3 default waves and undoes 1-wave (etc.) maps.
		total_waves = 1
		return
	total_waves = maxi(1, (mw as Array).size())


func _ensure_runtime_wave_state(context: String) -> bool:
	var pg: Node = _path_grid_for_waves()
	if pg == null:
		push_error("IsoLevel.%s: PathGrid missing; cannot resolve wave config." % context)
		return false
	if pg.has_method("ensure_wave_config_for_runtime"):
		pg.call("ensure_wave_config_for_runtime")
	elif pg.has_method("ensure_wave_config"):
		pg.call("ensure_wave_config")
	var mw: Variant = pg.get("map_waves")
	if not (mw is Array) or (mw as Array).is_empty():
		push_error("IsoLevel.%s: map_waves still empty after recovery." % context)
		return false
	refresh_wave_count_from_path_grid()
	return true


func _repair_runtime_path_sync(context: String) -> bool:
	var pg: Node = _path_grid_for_waves()
	if pg == null or not pg.has_method("get_map_data"):
		push_error("IsoLevel.%s: cannot repair path sync (PathGrid missing)." % context)
		return false
	var snap: Dictionary = pg.call("get_map_data")
	var pcv: Variant = snap.get("path_cells", [])
	var path_n: int = 0 if pcv == null else Array(pcv).size()
	if path_n < 2:
		push_error("IsoLevel.%s: cannot repair path sync (snapshot path_cells=%d)." % [context, path_n])
		return false
	if not rebuild_from_menu_map_dictionary(snap):
		push_error("IsoLevel.%s: rebuild_from_menu_map_dictionary rejected live PathGrid snapshot." % context)
		return false
	return _rebuild_enemy_path_curve()


func _wave_dict_for_current() -> Dictionary:
	var pg: Node = _path_grid_for_waves()
	if pg == null:
		return {}
	## Script vars like [code]map_waves[/code] are not visible to [code]in[/code] on Nodes — use [method Object.get].
	var waves: Variant = pg.get("map_waves")
	if not (waves is Array) or (waves as Array).is_empty():
		return {}
	var arr: Array = waves as Array
	var idx: int = clampi(_wave_index - 1, 0, arr.size() - 1)
	var wv: Variant = arr[idx]
	if wv is Dictionary:
		return LevelData.normalized_wave_dict(wv as Dictionary)
	return {}


func start_wave() -> void:
	if not _run_active or _wave_spawning or _game_cleared:
		if not _run_active:
			push_warning("IsoLevel.start_wave: ignored because run is not active (press Play first).")
		return
	## Re-sync; play without opening the map dock can leave 0 total if nothing pushed waves into the grid.
	if not _ensure_runtime_wave_state("start_wave"):
		return
	total_waves = maxi(1, total_waves)
	if not _endless_waves and _wave_index >= total_waves:
		return
	if not _rebuild_enemy_path_curve():
		push_error("IsoLevel.start_wave: no walkable path curve; wave not started. Apply the map from the PathGrid to IsoLevel, or re-load the map after fixing the library entry.")
		return
	_wave_index += 1
	if _endless_waves and _wave_index > total_waves:
		wave_progress.emit(_wave_index, 0)
	else:
		wave_progress.emit(_wave_index, total_waves)
	_wave_spawning = true
	var we: Dictionary = _wave_dict_for_current()
	if we.is_empty():
		push_warning("IsoLevel.start_wave: wave %d has no wave dict in PathGrid.map_waves; using scene fallback count/spacing." % _wave_index)
	var trait_ids: Array[String] = LevelData.wave_traits_from_wave(we)
	wave_traits_announced.emit(_wave_index, trait_ids)
	var cnt: int = enemies_per_wave
	var gap: float = spawn_spacing_sec
	var entry_list: Array = LevelData.enemy_entries_from_wave(we)
	if not we.is_empty():
		gap = maxf(0.05, float(LevelData.wave_get(we, "spawn_interval_sec", spawn_spacing_sec)))
		if not entry_list.is_empty():
			cnt = entry_list.size()
		else:
			cnt = maxi(1, int(LevelData.wave_get(we, "count", enemies_per_wave)))
	for i in range(cnt):
		if not entry_list.is_empty() and i < entry_list.size() and (entry_list[i] is Dictionary):
			var ed: Dictionary = entry_list[i] as Dictionary
			var eid_res2: String = str(ed.get("enemy_id", LevelData.DEFAULT_ENEMY_ID))
			var use_b: bool = bool(ed.get("burst", false))
			var bn: int = maxi(1, int(ed.get("burst_count", 1)))
			bn = clampi(bn, 1, 500)
			if use_b and bn > 0:
				## Burst waves feel more like a crowd when a few units spawn at once.
				## Optional wave key: burst_batch (default 3, clamped 2..8).
				var bb: int = clampi(int(LevelData.wave_get(we, "burst_batch", 3)), 2, 8)
				var rem: int = bn
				while rem > 0:
					var grp: int = mini(bb, rem)
					var spawn_b: Dictionary = LevelData.wave_editor_opts_for_spawn(we, i + 1, cnt)
					for _j in range(grp):
						var we_b: Dictionary = we.duplicate(true)
						we_b["enemy_id"] = eid_res2
						we_b["trait_ids"] = trait_ids.duplicate()
						for ok in spawn_b.keys():
							we_b[str(ok)] = spawn_b[ok]
						_spawn_one_enemy_from_wave(we_b)
					rem -= grp
					if rem > 0:
						await get_tree().create_timer(randf_range(0.18, 0.42), true).timeout
			else:
				var we_eff2: Dictionary = we.duplicate(true)
				we_eff2["enemy_id"] = eid_res2
				we_eff2["trait_ids"] = trait_ids.duplicate()
				var spawn_e2: Dictionary = LevelData.wave_editor_opts_for_spawn(we, i + 1, cnt)
				for ok2 in spawn_e2.keys():
					we_eff2[str(ok2)] = spawn_e2[ok2]
				_spawn_one_enemy_from_wave(we_eff2)
		else:
			var eid_res: String = LevelData.resolve_enemy_id_for_spawn(we, i + 1, cnt)
			var we_eff: Dictionary = we.duplicate(true)
			we_eff["enemy_id"] = eid_res
			we_eff["trait_ids"] = trait_ids.duplicate()
			var spawn_opts: Dictionary = LevelData.wave_editor_opts_for_spawn(we, i + 1, cnt)
			for ok in spawn_opts.keys():
				we_eff[str(ok)] = spawn_opts[ok]
			_spawn_one_enemy_from_wave(we_eff)
		if i < cnt - 1:
			## process_always so spacing advances even if something toggles pause mid-wave.
			await get_tree().create_timer(gap, true).timeout
	_wave_spawning = false
	if _wave_index >= total_waves and not _endless_waves:
		_check_level_complete_after_delay()


func _check_level_complete_after_delay() -> void:
	await get_tree().create_timer(0.5).timeout
	while _count_active_enemies() > 0:
		await get_tree().create_timer(0.25).timeout
	if not _game_cleared and _run_active:
		_game_cleared = true
		level_completed.emit()


func _count_active_enemies() -> int:
	var n: int = 0
	for node in _enemy_path.get_children():
		if node is PathFollow2D:
			var en: Node = (node as Node).get_node_or_null("Enemy")
			if en == null:
				continue
			if en is CanvasItem and not (en as CanvasItem).visible:
				continue
			n += 1
		elif node is Path2D and node == _chrome_s1_path:
			for c2 in node.get_children():
				if c2 is PathFollow2D:
					var en2: Node = (c2 as Node).get_node_or_null("Enemy")
					if en2 == null:
						continue
					if en2 is CanvasItem and not (en2 as CanvasItem).visible:
						continue
					n += 1
	for pm in get_tree().get_nodes_in_group("parade_movers"):
		if is_instance_valid(pm):
			var en3: Node = (pm as Node).get_node_or_null("Enemy")
			if en3 == null:
				continue
			if en3 is CanvasItem and not (en3 as CanvasItem).visible:
				continue
			n += 1
	return n


func _spawn_one_enemy() -> void:
	_spawn_one_enemy_from_wave({})


func _spawn_one_parade_enemy_from_wave(we: Dictionary) -> void:
	var path_curve: Curve2D = _enemy_path.curve if _enemy_path != null else null
	if path_curve == null or path_curve.point_count < 2:
		_rebuild_enemy_path_curve()
		path_curve = _enemy_path.curve if _enemy_path != null else null
		if path_curve == null or path_curve.point_count < 2:
			push_error("IsoLevel._spawn_one_parade_enemy_from_wave: no valid parade path curve available.")
			return
	var eid: String = str(LevelData.wave_get(we, "enemy_id", LevelData.DEFAULT_ENEMY_ID))
	var pscn: PackedScene = parade_enemy_scene if parade_enemy_scene != null else _PARADE_ENEMY_DEFAULT
	var inst: Node = pscn.instantiate()
	if inst == null or not (inst is Node2D):
		push_error("IsoLevel: parade_enemy_scene did not produce a Node2D root; check res://scenes/iso/ParadeEnemy.tscn")
		return
	var root: Node2D = inst as Node2D
	_ysort.add_child(root)
	root.z_as_relative = false
	root.z_index = 24
	var brain: Node = _parade_flock_brain
	if brain == null or not is_instance_valid(brain):
		brain = get_node_or_null("ParadeFlockBrain")
	var scatter: Vector2 = Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
	if root.has_method("setup_parade_mover"):
		root.call("setup_parade_mover", _enemy_path, brain, self, scatter)
	if root.has_method("apply_initial_scatter"):
		root.call("apply_initial_scatter")
	var enemy: Node = root.get_node_or_null("Enemy")
	if enemy:
		var stage_L2: int = _wave_index
		if LevelData.wave_has(we, "balance_level") and int(LevelData.wave_get(we, "balance_level", 0)) > 0:
			stage_L2 = clampi(int(LevelData.wave_get(we, "balance_level", 0)), 1, 100)
		var w_super2: bool = false
		for wk2 in we.keys():
			var wks2: String = str(wk2)
			if wks2 == "supersedes_wave_hp_scale" or wks2 == "supersedes_wave_hp":
				w_super2 = bool(we[wk2])
				break
		var w0b: int = maxi(0, _wave_index - 1)
		var opts2: Dictionary = LevelData.wave_editor_opts_from_wave(we)
		if enemy.has_method("configure_from_balance"):
			enemy.call("configure_from_balance", stage_L2, eid, w0b, w_super2, opts2)
		elif enemy.has_method("configure_for_wave"):
			enemy.call("configure_for_wave", _wave_index)
		if enemy.has_signal("reached_end"):
			enemy.reached_end.connect(_on_enemy_reached_end.bind(enemy))
		if enemy.has_signal("died"):
			enemy.died.connect(_on_enemy_died.bind(enemy))


func _spawn_one_enemy_from_wave(we: Dictionary) -> void:
	_spawn_one_parade_enemy_from_wave(we)


func _on_enemy_reached_end(enemy: Node) -> void:
	var fl: Node = get_node_or_null("../FinishLineHealth")
	var dmg: int = 1
	if enemy.has_method("get_leak_damage_amount"):
		dmg = int(enemy.call("get_leak_damage_amount"))
	if fl and fl.has_method("take_damage"):
		fl.call("take_damage", dmg)
	var pf: Node = enemy.get_parent()
	if pf:
		pf.queue_free()


func _on_enemy_died(enemy: Node = null) -> void:
	var econ: Node = get_node_or_null("../PlayerEconomy")
	if econ == null or not econ.has_method("add_kill_reward"):
		return
	if enemy != null and enemy.has_method("get_balance_kill_reward"):
		var r: int = int(enemy.call("get_balance_kill_reward"))
		if r > 0:
			econ.call("add_kill_reward", r)
			return
	econ.call("add_kill_reward", enemy_kill_reward)


## Locator / decor paint use [method _input] so clicks are not lost when no control is hovered (full-screen IGNORE panels).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _run_active or get_tree().paused:
		return
	if _background_edit_mode:
		if event is InputEventMouseButton:
			var bge: InputEventMouseButton = event as InputEventMouseButton
			if not bge.pressed:
				if bge.button_index == MOUSE_BUTTON_LEFT:
					_background_asset_dragging = false
				return
			if bge.button_index == MOUSE_BUTTON_RIGHT:
				if not _locator_edit_click_reaches_gamefield():
					return
				_set_background_selected("")
				get_viewport().set_input_as_handled()
				return
			if bge.button_index == MOUSE_BUTTON_LEFT:
				## Same rule as pad/decor: clicks on HUD controls (e.g. BG +/-) must not hit-test the map or selection clears.
				if not _locator_edit_click_reaches_gamefield():
					return
				var hit_id: String = _background_asset_at_world(get_global_mouse_position())
				if hit_id.is_empty():
					_set_background_selected("")
					return
				_set_background_selected(hit_id)
				var md: Dictionary = _background_assets_by_id.get(hit_id, {})
				var spr: Sprite2D = md.get("sprite", null) as Sprite2D
				if spr != null:
					_background_asset_drag_offset = spr.global_position - get_global_mouse_position()
					_background_asset_dragging = true
				get_viewport().set_input_as_handled()
				return
		elif event is InputEventMouseMotion and _background_asset_dragging and not _background_asset_selected_id.is_empty():
			var md2: Dictionary = _background_assets_by_id.get(_background_asset_selected_id, {})
			var spr2: Sprite2D = md2.get("sprite", null) as Sprite2D
			if spr2 != null:
				spr2.global_position = get_global_mouse_position() + _background_asset_drag_offset
				get_viewport().set_input_as_handled()
			return
	if not _locator_edit_mode and not _decor_edit_mode:
		return
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		return
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	if not _locator_edit_click_reaches_gamefield():
		return
	## [kbd]global_position[/kbd] on the event is viewport space; [method Node2D.get_global_mouse_position] matches tower placement and [TileMap.to_local].
	var wp: Vector2 = get_global_mouse_position()
	if _decor_edit_mode:
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_erase_decor_or_pad_at_world(wp)
		else:
			_paint_decor_at_world(wp)
	elif _locator_edit_mode:
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_erase_locator_pad_at_world(wp)
		else:
			_toggle_locator_at_world(wp)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _background_edit_mode:
		if event is InputEventMouseMotion and _background_asset_dragging and not _background_asset_selected_id.is_empty():
			var md: Dictionary = _background_assets_by_id.get(_background_asset_selected_id, {})
			var spr: Sprite2D = md.get("sprite", null) as Sprite2D
			if spr != null:
				spr.global_position = get_global_mouse_position() + _background_asset_drag_offset
				get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			var b: InputEventMouseButton = event as InputEventMouseButton
			if b.button_index == MOUSE_BUTTON_LEFT and not b.pressed:
				_background_asset_dragging = false
				return
	## Zoom (wheel)
	if event is InputEventMouseButton and event.pressed:
		var mb0: InputEventMouseButton = event as InputEventMouseButton
		if mb0.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_zoom_scroll(1)
			get_viewport().set_input_as_handled()
			return
		if mb0.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_zoom_scroll(-1)
			get_viewport().set_input_as_handled()
			return

	## Pan (middle mouse hold + drag, any zoom)
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			_pan_by_screen_delta(mm.relative)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			get_viewport().set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _run_active and not _game_cleared and not get_tree().paused:
				_try_place_tower_at_world(get_global_mouse_position())
				get_viewport().set_input_as_handled()
				return

	## Touch: one-finger drag past threshold = pan; shorter gesture release = tap-to-build.
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if st.index == 0:
				_touch_pan_index = 0
				_touch_drag_accum = 0.0
			elif _touch_pan_index == 0:
				_touch_drag_accum = touch_tap_max_drag_px
		else:
			if st.index == 0 and _touch_pan_index == 0:
				var is_pan_gesture: bool = _touch_drag_accum >= touch_tap_max_drag_px
				if not is_pan_gesture:
					var inv_t: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
					var wpos: Vector2 = inv_t * st.position
					if _decor_edit_mode and not _run_active:
						_paint_decor_at_world(wpos)
					elif _locator_edit_mode and not _run_active:
						_toggle_locator_at_world(wpos)
					elif _run_active and not _game_cleared and not get_tree().paused:
						_try_place_tower_at_world(wpos)
				_touch_pan_index = -1
				_touch_drag_accum = 0.0
		get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if _touch_pan_index == 0 and sd.index == 0:
			_touch_drag_accum += sd.relative.length()
			if _touch_drag_accum >= touch_tap_max_drag_px:
				_pan_by_screen_delta(sd.relative)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey and event.pressed and not event.echo:
		var k: InputEventKey = event as InputEventKey
		match k.keycode:
			KEY_F9:
				## Path tile atlas: cycle calibration (writes [code]user://iso_path_tile_calibration.json[/code]).
				if k.shift_pressed:
					IsoPathTileCalibration.cycle_right_offset()
				else:
					IsoPathTileCalibration.cycle_left_offset()
				_paint_tiles()
				print("IsoPathTileCalibration: ", IsoPathTileCalibration.debug_summary())
				get_viewport().set_input_as_handled()
			KEY_F10:
				_toggle_tower_aim_debug_panels()
				get_viewport().set_input_as_handled()
			KEY_F11:
				_toggle_tower_aim_debug_csv()
				get_viewport().set_input_as_handled()
			KEY_EQUAL, KEY_KP_ADD, KEY_BRACKETRIGHT:
				_adjust_zoom_keys(1)
				get_viewport().set_input_as_handled()
			KEY_MINUS, KEY_KP_SUBTRACT, KEY_BRACKETLEFT:
				_adjust_zoom_keys(-1)
				get_viewport().set_input_as_handled()


func _toggle_tower_aim_debug_panels() -> void:
	debug_tower_aim_panels = not debug_tower_aim_panels
	_apply_tower_debug_flags_to_children()


func _toggle_tower_aim_debug_csv() -> void:
	debug_tower_aim_csv = not debug_tower_aim_csv
	if debug_tower_aim_csv:
		print("IsoTower CSV log: user://iso_tower_aim_debug.csv — F11 again to stop.")
	_apply_tower_debug_flags_to_children()


func _apply_tower_debug_flags_to_children() -> void:
	for n in _towers_root.get_children():
		if n.has_method("sync_debug_aim_flags"):
			n.call("sync_debug_aim_flags", debug_tower_aim_panels, debug_tower_aim_csv)


## Spawns a tower on an empty locator pad during a run. Used by the bottom build sheet UI.
## [param tower_id] [code]T1[/code]–[code]T10[/code] ([code]basic_gunner[/code] normalizes to [code]T1[/code]; see [IsoTowerRuntime]).
func try_build_tower_at_cell(cell: Vector2i, tower_id: String = "T1") -> bool:
	var tid: String = str(tower_id).strip_edges()
	if not _is_tower_pad_allowed(cell):
		return false
	var pg_b: Node = _path_grid_for_waves()
	if pg_b != null and pg_b.has_method("is_tower_build_allowed") and not bool(pg_b.call("is_tower_build_allowed", tid)):
		return false
	if _tower_by_cell.has(cell):
		return false
	if not _run_active or _game_cleared or get_tree().paused:
		return false
	var econ: Node = get_node_or_null("../PlayerEconomy")
	if econ == null or not econ.has_method("spend"):
		return false
	var cost: int = IsoTowerRuntime.base_cost_gold(tid)
	if not bool(econ.call("spend", cost)):
		return false
	var snapped: Vector2 = _tile_map.map_to_local(cell)
	var tower: Node2D = tower_scene.instantiate() as Node2D
	_towers_root.add_child(tower)
	tower.global_position = _tile_map.to_global(snapped)
	if tower.has_method("setup"):
		tower.call_deferred("setup", cell)
	if tower.has_method("note_purchase_cost"):
		tower.call("note_purchase_cost", cost)
	if tower.has_method("apply_tower_preset"):
		tower.call("apply_tower_preset", tid)
	if tower.has_method("sync_debug_aim_flags"):
		tower.call("sync_debug_aim_flags", debug_tower_aim_panels, debug_tower_aim_csv)
	_tower_by_cell[cell] = tower
	if _path_lookup.has(cell):
		_pathfinder.set_tower_blocks_cell(cell, true)
		if not _rebuild_enemy_path_curve():
			_pathfinder.set_tower_blocks_cell(cell, false)
			_rebuild_enemy_path_curve()
			_tower_by_cell.erase(cell)
			tower.queue_free()
			if "money" in econ:
				econ.money = int(econ.money) + cost
				if econ.has_signal("money_changed"):
					econ.money_changed.emit(econ.money)
			return false
	return true


## One L1 iso gunner per empty tower locator, no gold cost (Start menu “fill locators on play”).
func populate_all_locators_with_basic_gunners() -> void:
	if not _run_active or _game_cleared:
		return
	var pg_b: Node = _path_grid_for_waves()
	for c in _tower_locator_cells.keys():
		if not (c is Vector2i):
			continue
		var cell: Vector2i = c as Vector2i
		if _tower_by_cell.has(cell):
			continue
		if not _is_tower_pad_allowed(cell):
			continue
		if pg_b != null and pg_b.has_method("is_tower_build_allowed") and not bool(pg_b.call("is_tower_build_allowed", "T1")):
			continue
		_spawn_iso_gunner_at_cell_no_charge(cell)


func _spawn_iso_gunner_at_cell_no_charge(cell: Vector2i) -> void:
	var snapped: Vector2 = _tile_map.map_to_local(cell)
	var tower: Node2D = tower_scene.instantiate() as Node2D
	_towers_root.add_child(tower)
	tower.global_position = _tile_map.to_global(snapped)
	if tower.has_method("setup"):
		tower.call_deferred("setup", cell)
	if tower.has_method("note_purchase_cost"):
		tower.call("note_purchase_cost", 0)
	if tower.has_method("apply_tower_preset"):
		tower.call("apply_tower_preset", "T1")
	if tower.has_method("sync_debug_aim_flags"):
		tower.call("sync_debug_aim_flags", debug_tower_aim_panels, debug_tower_aim_csv)
	_tower_by_cell[cell] = tower
	if _path_lookup.has(cell):
		_pathfinder.set_tower_blocks_cell(cell, true)
		if not _rebuild_enemy_path_curve():
			_pathfinder.set_tower_blocks_cell(cell, false)
			_rebuild_enemy_path_curve()
			_tower_by_cell.erase(cell)
			tower.queue_free()


## Refund ~55% of build + upgrade gold, free the pad, rebuild path blocking.
func try_sell_tower(tower: Node2D) -> bool:
	if tower == null or not is_instance_valid(tower):
		return false
	if not _run_active or _game_cleared or get_tree().paused:
		return false
	if not tower.has_method("get_placed_cell"):
		return false
	var cell: Vector2i = tower.call("get_placed_cell") as Vector2i
	if _tower_by_cell.get(cell) != tower:
		return false
	var invested: int = tower_cost
	if tower.has_method("get_purchase_cost"):
		invested = int(tower.call("get_purchase_cost"))
	if tower.has_method("get_gunner_level"):
		var gl: int = int(tower.call("get_gunner_level"))
		if gl >= 2:
			invested += 150
		if gl >= 3:
			invested += 300
	var refund: int = maxi(1, int(floor(float(invested) * 0.55)))
	if _path_lookup.has(cell):
		_pathfinder.set_tower_blocks_cell(cell, false)
	_tower_by_cell.erase(cell)
	tower.queue_free()
	_rebuild_enemy_path_curve()
	var econ: Node = get_node_or_null("../PlayerEconomy")
	if econ and "money" in econ:
		econ.money = int(econ.money) + refund
		if econ.has_signal("money_changed"):
			econ.money_changed.emit(econ.money)
	return true


func _try_place_tower_at_world(world: Vector2) -> void:
	var local_on_map: Vector2 = _tile_map.to_local(world)
	var cell: Vector2i = _tile_map.local_to_map(local_on_map)
	if not _is_tower_pad_allowed(cell):
		_dismiss_interaction_popup()
		return
	if _tower_by_cell.has(cell):
		_open_tower_selection(_tower_by_cell[cell] as Node2D)
		return
	if _tower_selection_popup != null and _tower_selection_popup.visible:
		if _tower_selection_popup.has_method("matches_build_cell") and bool(_tower_selection_popup.call("matches_build_cell", cell)):
			_tower_selection_popup.dismiss()
			return
	_focus_camera_on_cell(cell)
	_open_build_sheet(cell)


func _apply_starting_economy() -> void:
	var econ: Node = get_node_or_null("../PlayerEconomy")
	if econ and "money" in econ:
		econ.money = starting_cash
		if econ.has_signal("money_changed"):
			econ.money_changed.emit(econ.money)


func is_run_active() -> bool:
	return _run_active


func can_start_wave() -> bool:
	return _run_active and not _wave_spawning and not _game_cleared and (_wave_index < total_waves or _endless_waves)


func get_active_enemy_count() -> int:
	return _count_active_enemies()


func force_stop_run() -> void:
	_run_active = false
	_wave_spawning = false
	run_state_changed.emit(false)
