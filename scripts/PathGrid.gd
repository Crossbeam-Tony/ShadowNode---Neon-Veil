extends Node2D

signal path_cells_changed(path_cells: Array)
## Emitted once when [method generate_random_path] finishes (BFS route or theory path applied).
signal random_path_generation_completed(success: bool)

@export var config_path: NodePath = ^"../GridConfig"
# Visuals (vector glow style)
@export var show_vector_path_preview: bool = true
@export var show_pixel_path_preview: bool = true
## When true, skip drawing the thick vector tube; isometric path glow lives on [IsoLevel] (see [code]show_energy_path_glow[/code] and its path [Line2D]).
@export var skip_vector_path_drawing: bool = false
@export var path_fill: Color = Color(0.08, 0.14, 0.22, 0.96)
@export var path_glow: Color = Color(0.2, 0.55, 0.62, 0.34)
@export var path_core: Color = Color(0.65, 0.88, 0.92, 0.92)
@export var pixel_path_fill: Color = Color8(96, 210, 255, 255)
@export var pixel_path_outline: Color = Color8(32, 48, 120, 255)
@export var glow_px: int = 9
@export var corner_round_strength: float = 0.49 # 0..0.49, higher = rounder corners
@export var corner_round_passes: int = 4        # smoothing iterations
@export var start_fill: Color = Color(0.2, 1.0, 0.85, 0.62)
@export var end_fill: Color = Color(1.0, 0.25, 0.65, 0.62)
# Path shape parameters
@export var coverage_target: float = 0.60 # ~60% coverage of grid cells (upper bound)
@export var min_segment_len: int = 3     # min straight cells before turning
@export var max_segment_len: int = 12    # max straight cells before forcing a turn
@export var min_start_end_distance: int = 20 # min manhattan tiles apart
@export var turn_bias: float = 0.65      # >0.5 favors many turns after min segment
@export var min_turns: int = 5           # require at least this many direction changes
@export var min_path_tiles: int = 75     # absolute minimum path length in tiles
@export var target_grid_usage: float = 0.18 # desired fraction of grid path should cover
@export var reveal_tiles_per_second: float = 15.0       # animation speed (tiles/sec)
@export var edge_clearance_min: int = 6  # while within this sum distance, moves must increase clearance
@export var side_clear_threshold: int = 2 # prefer moving away when within N tiles of side edges
@export var border_margin: int = 2       # no path tiles closer than this many cells to any edge
## Dev: try greedy [code]path_theory_generator.gd[/code] first; on failure (or when off) routes use **BFS** on the open grid.
@export var use_theory_path_generator: bool = false

## Cached [GDScript] for [code]path_theory_generator.gd[/code] (loaded on demand so a bad/missing file cannot break [PathGrid] at parse time).
var _path_theory_generator_script: GDScript

var path_cells: Array[Vector2i] = []
var start_cell: Vector2i
var end_cell: Vector2i
var _config: Node
var _revealed_tiles: int = 0
var _reveal_progress: float = 0.0
var _is_revealing: bool = false
var _gen_active: bool = false
var _gen_target_len: int = 0
var _gen_min_seg: int = 2
var _gen_goal: Vector2i
var _gen_cols: int = 0
var _gen_rows: int = 0
var _gen_last_dir: Vector2i = Vector2i(0, 0)
var _gen_prev_dir: Vector2i = Vector2i(0, 0)
var _gen_seg_len: int = 0
var _gen_visited: Dictionary[Vector2i, bool] = {}
var _gen_dead_ends: Dictionary[Vector2i, int] = {}
var _gen_step_accum: float = 0.0
var _gen_forced_inward_remaining: int = 0
var _gen_inward_dir: Vector2i = Vector2i(0, 0)
var _gen_retry_count: int = 0
## Caps async [method _process] retries so a bad seed / impossible constraints cannot spin forever.
var _gen_retry_max: int = 64
var _gen_required_len: int = 0
var _gen_required_sep: int = 0
var _gen_relaxed_edge_clearance: int = 0
var _gen_relaxed_side_clear: int = 0
var _gen_relaxed_min_seg: int = 0
var _gen_stall_steps: int = 0
var _gen_best_goal_dist: int = 0
var tower_locators: Dictionary[Vector2i, bool] = {}
## Keys: cell; values: decor texture stem ([code]assets/tiles/Decor/*.png[/code] basename) or [code]""[/code] for legacy grass-only marker.
var decor_cells: Dictionary = {}
## In decor edit mode, LMB toggles this stem on a cell (like tower pads toggle [code]true[/code]); change stem from the level editor menu. [code]""[/code] = grass plate.
var decor_paint_id: String = ""
## Saved with map; used when level loads / economy sync.
@export var map_starting_cash: int = 350
@export var map_worm_kill_reward: int = 25
## Per-map wave schedule (see get_default_wave_config).
@export var map_wave_time_between_waves: float = 12.0
## Array of { "worm_type": "worm", "count": int, "spawn_interval_sec": float }
var map_waves: Array = []
## Parallel to map_waves: sec between worm spawns in that wave (filled from the menu; this is what the spawner uses).
var map_wave_spawn_intervals: Array = []
## Serialized as [code]level_data[/code] in map JSON: tower allowlist, core HP, boss flags ([LevelData]).
var map_level_data: Dictionary = {}
## Scene background sprite placements: [{id,path,x,y,order}].
var map_background_assets: Array = []
var _edit_mode: String = "none" # none | locator | decor | path_add | path_erase


## Use this instead of [code]get("path_cells") is Array[/code] — typed [code]Array[Vector2i][/code] may fail that check in GDScript 4.
func get_path_cell_count() -> int:
	return path_cells.size()


func _ready() -> void:
	_config = get_node_or_null(config_path)
	if _config and _config.has_signal("grid_updated"):
		_config.grid_updated.connect(func(): queue_redraw())
	if get_viewport():
		get_viewport().size_changed.connect(func(): queue_redraw())
	# Enable processing so reveal animation runs
	set_process(true)
	## Locator / decor / path edits use [method Node._input] so clicks hit the grid under full-screen [code]MOUSE_FILTER_IGNORE[/code] HUD (same reason as [IsoLevel] locator paint).
	set_process_input(true)
	queue_redraw()

func set_edit_mode(mode: String) -> void:
	if mode in ["none", "locator", "decor", "path_add", "path_erase"]:
		_edit_mode = mode

func get_edit_mode() -> String:
	return _edit_mode


func set_decor_paint_id(stem: String) -> void:
	decor_paint_id = stem


## Empty allowlist = all towers permitted (backward compatible).
func is_tower_build_allowed(tower_id: String) -> bool:
	var allow: Variant = map_level_data.get("allowed_tower_ids", [])
	if not (allow is Array):
		return true
	var arr: Array = allow as Array
	if arr.is_empty():
		return true
	var want: String = str(tower_id)
	if want == "basic_gunner":
		want = "T1"
	for x in arr:
		var ax: String = str(x)
		if ax == want:
			return true
		## Legacy maps list [code]basic_gunner[/code] only; canonical id is [code]T1[/code].
		if want == "T1" and ax == "basic_gunner":
			return true
	return false

func is_tower_cell_allowed(cell: Vector2i) -> bool:
	if path_cells.has(cell):
		return false
	if decor_cells.has(cell):
		return false
	if tower_locators.is_empty():
		return true
	return tower_locators.has(cell)


## Locator pads may sit next to the path; only path tiles themselves are forbidden (see locator paint branch).
func locator_respects_path_buffer(cell: Vector2i) -> bool:
	return not path_cells.has(cell)


func _prune_locators_vs_path_buffer() -> void:
	var drop: Array[Vector2i] = []
	for c: Vector2i in tower_locators.keys():
		if not locator_respects_path_buffer(c):
			drop.append(c)
	for c: Vector2i in drop:
		tower_locators.erase(c)


func _prune_decor_on_path_cells() -> void:
	var drop: Array[Vector2i] = []
	for c: Vector2i in decor_cells.keys():
		if path_cells.has(c):
			drop.append(c)
	for c: Vector2i in drop:
		decor_cells.erase(c)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pressed := false
	var erase := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
		pos = get_viewport().get_mouse_position()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		pressed = true
		erase = true
		pos = get_viewport().get_mouse_position()
	elif event is InputEventScreenTouch and event.pressed:
		pressed = true
		pos = event.position
	if not pressed:
		return
	var c = _screen_to_cell(pos)
	if c == null:
		return
	var cell: Vector2i = c as Vector2i
	if erase:
		var changed: bool = false
		if tower_locators.has(cell):
			tower_locators.erase(cell)
			changed = true
		if decor_cells.has(cell):
			decor_cells.erase(cell)
			changed = true
		if changed:
			queue_redraw()
		return
	if _edit_mode == "none":
		return
	if _edit_mode == "locator":
		if path_cells.has(cell):
			return
		if tower_locators.has(cell):
			tower_locators.erase(cell)
		else:
			if not locator_respects_path_buffer(cell):
				return
			tower_locators[cell] = true
			decor_cells.erase(cell)
	elif _edit_mode == "decor":
		if path_cells.has(cell):
			return
		## LMB paints the stem chosen in the editor on any off-path cell (RMB clears decor / pads).
		decor_cells[cell] = decor_paint_id
		tower_locators.erase(cell)
	elif _edit_mode == "path_add":
		if not path_cells.has(cell) and _insert_path_cell(cell):
			decor_cells.erase(cell)
			tower_locators.erase(cell)
			_sync_enemy_path_curve()
	elif _edit_mode == "path_erase":
		if _remove_path_cell(cell):
			_sync_enemy_path_curve()
	queue_redraw()

func _process(delta: float) -> void:
	# Stepwise generator drives reveal one tile per tick
	if _gen_active:
		_gen_step_accum += delta
		var sec_per_tile: float = 1.0 / max(1.0, reveal_tiles_per_second)
		if _gen_step_accum >= sec_per_tile and _gen_active:
			_gen_step_accum -= sec_per_tile
			var progressed: bool = _step_generation()
			# Draw exactly the current path; avoid multi-step/per-frame flicker
			_revealed_tiles = path_cells.size()
			queue_redraw()
			if not progressed:
				var reached_goal: bool = (not path_cells.is_empty() and path_cells.back() == _gen_goal)
				if reached_goal:
					_gen_active = false
					_is_revealing = false
					random_path_generation_completed.emit(true)
				else:
					_gen_retry_count += 1
					if _gen_retry_count > _gen_retry_max:
						_finish_generator_with_guaranteed_edge("async path retries exhausted")
					else:
						_start_generation_attempt()
						if path_cells.is_empty():
							_finish_generator_with_guaranteed_edge("no valid start/end for path generation")
	# Back-compat reveal for precomputed paths
	if _is_revealing and path_cells.size() > 0 and not _gen_active:
		_reveal_progress += reveal_tiles_per_second * delta
		var new_count: int = int(floor(_reveal_progress))
		new_count = clamp(new_count, 0, path_cells.size())
		if new_count != _revealed_tiles:
			_revealed_tiles = new_count
			queue_redraw()
		if _revealed_tiles >= path_cells.size():
			_is_revealing = false
	# Keep path animation (pulse / shimmer) alive after reveal.
	if not path_cells.is_empty():
		queue_redraw()

func _draw() -> void:
	if path_cells.is_empty():
		return
	if show_pixel_path_preview:
		var to_draw_px: int = _revealed_tiles if _is_revealing else path_cells.size()
		to_draw_px = mini(to_draw_px, path_cells.size())
		if _config and bool(_config.get("isometric_enabled")):
			_draw_iso_pixel_path_merged(to_draw_px)
		else:
			for i in range(to_draw_px):
				var c0: Vector2i = path_cells[i]
				_draw_cell(c0, pixel_path_outline, 0)
				_draw_cell_inset(c0, pixel_path_fill, 2)
		if typeof(start_cell) != TYPE_NIL:
			_draw_cell_inset(start_cell, start_fill, 6)
		if typeof(end_cell) != TYPE_NIL:
			_draw_cell_inset(end_cell, end_fill, 6)
		for c1 in decor_cells.keys():
			_draw_cell(c1, Color(0.12, 0.45, 0.9, 0.22), 0)
		for c2 in tower_locators.keys():
			_draw_cell(c2, Color(0.2, 0.85, 1.0, 0.42), 0)
		return
	if not show_vector_path_preview:
		return
	if not skip_vector_path_drawing:
		var to_draw: int = _revealed_tiles if _is_revealing else path_cells.size()
		to_draw = mini(to_draw, path_cells.size())
		var tile_size := 32
		if _config:
			tile_size = int(_config.tile_size)
		var pts: PackedVector2Array = PackedVector2Array()
		for i in range(to_draw):
			pts.append(_cell_center(path_cells[i]))
		var draw_pts: PackedVector2Array = _smooth_polyline(pts, corner_round_strength, corner_round_passes)
		var pulse: float = 0.94 + 0.06 * sin(Time.get_ticks_msec() * 0.0011)
		var pulse2: float = 0.97 + 0.03 * sin(Time.get_ticks_msec() * 0.0016 + 1.2)
		if draw_pts.size() == 1:
			var g_wide: Color = path_glow
			g_wide.a *= 0.22 * pulse
			draw_circle(draw_pts[0], float(tile_size) * 0.72, g_wide)
			var g_mid: Color = path_glow
			g_mid.a *= pulse2
			draw_circle(draw_pts[0], float(tile_size) * 0.58, g_mid)
			draw_circle(draw_pts[0], float(tile_size) * 0.4, path_fill)
			draw_circle(draw_pts[0], maxf(2.0, float(tile_size) * 0.13), path_core)
		else:
			var halo: Color = path_glow
			halo.a *= 0.24 * pulse
			draw_polyline(draw_pts, halo, float(tile_size) * 1.08, true)
			var glow2: Color = path_glow
			glow2.a *= pulse2
			draw_polyline(draw_pts, glow2, float(tile_size) * 0.88, true)
			draw_polyline(draw_pts, path_fill, float(tile_size) * 0.54, true)
			draw_polyline(draw_pts, path_core, maxf(2.0, float(tile_size) * 0.18), true)
	# Start/end highlights (optional)
	if typeof(start_cell) != TYPE_NIL:
		_draw_cell(start_cell, start_fill, 0)
	if typeof(end_cell) != TYPE_NIL:
		_draw_cell(end_cell, end_fill, 0)
	# Editor overlays
	for c in decor_cells.keys():
		_draw_cell(c, Color(0.12, 0.45, 0.9, 0.22), 0)
	for c in tower_locators.keys():
		_draw_cell(c, Color(0.2, 0.85, 1.0, 0.42), 0)

## Isometric preview: one filled diamond per path cell (shared faces merge), then outline only on edges bordering non‑path cells — avoids doubled borders and “broken” lanes at junctions.
func _draw_iso_pixel_path_merged(to_draw_px: int) -> void:
	if _config == null:
		return
	var n_path: int = path_cells.size()
	if n_path <= 0:
		return
	var cap: int = clampi(to_draw_px, 0, n_path)
	if cap <= 0:
		return
	var path_set: Dictionary = {}
	for k: int in range(cap):
		path_set[path_cells[k]] = true
	for k2: int in range(cap):
		var c0: Vector2i = path_cells[k2]
		var ptsf: PackedVector2Array = _config.iso_cell_diamond(c0)
		var caf: PackedColorArray = PackedColorArray([pixel_path_fill, pixel_path_fill, pixel_path_fill, pixel_path_fill])
		draw_polygon(ptsf, caf)
	var outline_w: float = clampf(float(_config.tile_size) * 0.07, 1.0, 3.5)
	for k3: int in range(cap):
		var c1: Vector2i = path_cells[k3]
		var ptsb: PackedVector2Array = _config.iso_cell_diamond(c1)
		for ei: int in range(4):
			var nb: Variant = _iso_neighbor_across_diamond_edge(c1, ei)
			if nb is Vector2i and path_set.has(nb as Vector2i):
				continue
			draw_line(ptsb[ei], ptsb[(ei + 1) % 4], pixel_path_outline, outline_w, false)


## Cell across [param edge_idx]→[code](edge_idx+1)%4[/code] on [param cell]’s iso diamond (probe slightly outward from edge midpoint).
func _iso_neighbor_across_diamond_edge(cell: Vector2i, edge_idx: int) -> Variant:
	var pts: PackedVector2Array = _config.iso_cell_diamond(cell)
	var a: Vector2 = pts[edge_idx]
	var b: Vector2 = pts[(edge_idx + 1) % 4]
	var mid: Vector2 = (a + b) * 0.5
	var cen: Vector2 = _config.cell_center_world(cell)
	var outward: Vector2 = mid - cen
	if outward.length_squared() < 1e-8:
		return null
	var probe: Vector2 = mid + outward.normalized() * maxf(3.0, float(_config.tile_size) * 0.08)
	return _config.world_to_cell(probe)


func _draw_cell(cell: Vector2i, color: Color, expand_px: int) -> void:
	if _config and _config.get("isometric_enabled"):
		var pts: PackedVector2Array = _config.iso_cell_diamond(cell)
		if expand_px > 0 and pts.size() == 4:
			var c: Vector2 = _cell_center(cell)
			var t: float = 1.0 + float(expand_px) / maxf(8.0, float(_config.tile_size) * 0.35)
			for i in range(pts.size()):
				pts[i] = c + (pts[i] - c) * t
		var ca: PackedColorArray = PackedColorArray([color, color, color, color])
		draw_polygon(pts, ca)
		return
	var tile_size := 32
	var origin := Vector2(16, 16)
	if _config:
		tile_size = int(_config.tile_size)
		origin = _config.origin
	var rect := Rect2(origin + Vector2(cell.x, cell.y) * tile_size, Vector2(tile_size, tile_size))
	if expand_px > 0:
		rect = rect.grow(expand_px)
	draw_rect(rect, color, true)

func _draw_cell_inset(cell: Vector2i, color: Color, inset_px: int) -> void:
	if _config and _config.get("isometric_enabled"):
		var c: Vector2 = _cell_center(cell)
		var hw: float = _config.iso_half_w()
		var hh: float = _config.iso_half_h()
		var t: float = clampf(1.0 - float(inset_px) / maxf(6.0, float(_config.tile_size) * 0.4), 0.2, 1.0)
		var pts := PackedVector2Array([
			c + Vector2(0.0, -2.0 * hh) * t,
			c + Vector2(hw, 0.0) * t,
			c + Vector2(0.0, 2.0 * hh) * t,
			c + Vector2(-hw, 0.0) * t
		])
		var ca: PackedColorArray = PackedColorArray([color, color, color, color])
		draw_polygon(pts, ca)
		return
	var tile_size := 32
	var origin := Vector2(16, 16)
	if _config:
		tile_size = int(_config.tile_size)
		origin = _config.origin
	var rect := Rect2(origin + Vector2(cell.x, cell.y) * tile_size, Vector2(tile_size, tile_size))
	var inset: float = clamp(float(inset_px), 0.0, float(tile_size) * 0.45)
	rect.position += Vector2.ONE * inset
	rect.size -= Vector2.ONE * inset * 2.0
	draw_rect(rect, color, true)

func _cell_center(cell: Vector2i) -> Vector2:
	if _config and _config.has_method("cell_center_world"):
		return _config.cell_center_world(cell)
	var tile_size := 32
	var origin := Vector2(16, 16)
	if _config:
		tile_size = int(_config.tile_size)
		origin = _config.origin
	return origin + Vector2(cell.x * tile_size + tile_size * 0.5, cell.y * tile_size + tile_size * 0.5)

func _smooth_polyline(src: PackedVector2Array, strength: float, passes: int) -> PackedVector2Array:
	if src.size() < 3:
		return src
	var s: float = clamp(strength, 0.0, 0.49)
	var out: PackedVector2Array = src
	var pcount: int = max(0, passes)
	for _i in range(pcount):
		if out.size() < 3:
			break
		var next: PackedVector2Array = PackedVector2Array()
		next.append(out[0]) # preserve start exactly
		for j in range(out.size() - 1):
			var a: Vector2 = out[j]
			var b: Vector2 = out[j + 1]
			var q: Vector2 = a.lerp(b, s)
			var r: Vector2 = a.lerp(b, 1.0 - s)
			next.append(q)
			next.append(r)
		next.append(out[out.size() - 1]) # preserve end exactly
		out = next
	return out

func get_grid_dims() -> Vector2i:
	if _config:
		return Vector2i(int(_config.cols), int(_config.rows))
	var inner := get_viewport_rect().size - Vector2(16 * 2, 16 * 2)
	return Vector2i(int(floor(inner.x / 32.0)), int(floor(inner.y / 32.0)))


func _load_path_theory_generator_script() -> GDScript:
	if _path_theory_generator_script != null:
		return _path_theory_generator_script
	const theory_path: String = "res://scripts/path_theory_generator.gd"
	var res: Resource = load(theory_path)
	if res is GDScript:
		_path_theory_generator_script = res as GDScript
		return _path_theory_generator_script
	return null


func _shuffle_vec2i_array(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = t


## Shortest cardinal path on an empty grid; neighbor expansion order is shuffled for varied geodesics.
func _bfs_cardinal_path_open_grid(cols: int, rows: int, start: Vector2i, goal: Vector2i, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var q: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var visited: Dictionary = {start: true}
	var dirs_seed: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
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
				p = came_from[p]
			out.reverse()
			return out
		var dirs: Array[Vector2i] = dirs_seed.duplicate()
		_shuffle_vec2i_array(dirs, rng)
		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= cols or nxt.y >= rows:
				continue
			if visited.has(nxt):
				continue
			visited[nxt] = true
			came_from[nxt] = cur
			q.append(nxt)
	return []


## Picks random edge terminals (respecting [method _is_valid_start_end_pair]) and BFS-connects them.
func _try_fill_random_path_via_bfs(cols: int, rows: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var sep: int = _required_start_end_distance(cols, rows)
	for _i in range(400):
		var s: Vector2i = _random_edge_cell(rng.randi() % 4, cols, rows)
		var e: Vector2i = _random_edge_cell(rng.randi() % 4, cols, rows)
		if not _is_valid_start_end_pair(s, e, cols, rows, sep):
			continue
		var pth: Array[Vector2i] = _bfs_cardinal_path_open_grid(cols, rows, s, e, rng)
		if pth.size() >= 2:
			path_cells = pth
			start_cell = s
			end_cell = e
			return true
	path_cells = guaranteed_cardinal_edge_path_for_dims(cols, rows)
	if path_cells.is_empty():
		return false
	start_cell = path_cells[0]
	end_cell = path_cells[path_cells.size() - 1]
	return true


func generate_random_path() -> void:
	if _config and _config.has_method("randomize_grid_size_in_range"):
		_config.call("randomize_grid_size_in_range")
	var dims: Vector2i = get_grid_dims()
	var cols: int = max(dims.x, 2)
	var rows: int = max(dims.y, 2)
	_gen_cols = cols
	_gen_rows = rows
	_gen_required_len = _target_path_length(cols, rows)
	_gen_required_sep = _required_start_end_distance(cols, rows)
	_gen_retry_count = 0
	tower_locators.clear()
	decor_cells.clear()
	if use_theory_path_generator:
		var theory_scr: GDScript = _load_path_theory_generator_script()
		if theory_scr == null:
			push_warning("PathGrid: could not load path_theory_generator.gd (missing or has errors). Using default generator.")
		else:
			var sep0: int = _required_start_end_distance(cols, rows)
			for __t in range(160):
				var s0: Vector2i = _random_edge_cell(randi() % 4, cols, rows)
				var e0: Vector2i = _random_edge_cell(randi() % 4, cols, rows)
				if not _is_valid_start_end_pair(s0, e0, cols, rows, sep0):
					continue
				var _theory = theory_scr.new()
				var pth0: Array[Vector2i] = _theory.generate(cols, rows, s0, e0)
				if pth0.size() >= 2:
					path_cells = pth0
					start_cell = s0
					end_cell = e0
					_gen_active = false
					_is_revealing = true
					_reveal_progress = 0.0
					_revealed_tiles = path_cells.size()
					_sync_enemy_path_curve()
					random_path_generation_completed.emit(true)
					queue_redraw()
					return
			push_warning("PathGrid: theory path generator failed after many attempts; using BFS layout.")
	_gen_active = false
	_try_fill_random_path_via_bfs(cols, rows)
	_is_revealing = false
	_reveal_progress = 0.0
	_revealed_tiles = path_cells.size()
	_sync_enemy_path_curve()
	random_path_generation_completed.emit(true)
	queue_redraw()


## Deterministic cardinal route: west→east along the top row, then north→south along the right column
## (or a single strip if the grid is only one cell thick). Used when the stochastic generator times out.
func guaranteed_cardinal_edge_path_for_dims(cols: int, rows: int) -> Array[Vector2i]:
	var c: int = maxi(cols, 2)
	var r: int = maxi(rows, 2)
	var out: Array[Vector2i] = []
	if c == 1:
		for y in range(r):
			out.append(Vector2i(0, y))
		return out
	for x in range(c):
		out.append(Vector2i(x, 0))
	if r == 1:
		return out
	for y in range(1, r):
		out.append(Vector2i(c - 1, y))
	return out


func _finish_generator_with_guaranteed_edge(context: String) -> void:
	var dims: Vector2i = get_grid_dims()
	path_cells = guaranteed_cardinal_edge_path_for_dims(dims.x, dims.y)
	if path_cells.is_empty():
		_gen_active = false
		_is_revealing = false
		push_error("PathGrid: guaranteed edge path was empty (%s)." % context)
		random_path_generation_completed.emit(false)
		queue_redraw()
		return
	start_cell = path_cells[0]
	end_cell = path_cells[path_cells.size() - 1]
	_gen_active = false
	_is_revealing = false
	_reveal_progress = 0.0
	_revealed_tiles = path_cells.size()
	_sync_enemy_path_curve()
	push_warning("PathGrid: %s — using guaranteed edge route (%d tiles)." % [context, path_cells.size()])
	random_path_generation_completed.emit(true)
	queue_redraw()


## Same route as [method generate_random_path] (BFS on open grid), but finishes in one call for [IsoLevel] temp instances.
func run_random_path_generation_sync(cols: int, rows: int) -> Array[Vector2i]:
	var c: int = maxi(cols, 2)
	var r: int = maxi(rows, 2)
	_gen_cols = c
	_gen_rows = r
	_gen_required_len = _target_path_length(c, r)
	_gen_required_sep = _required_start_end_distance(c, r)
	_gen_active = false
	_is_revealing = false
	tower_locators.clear()
	decor_cells.clear()
	_try_fill_random_path_via_bfs(c, r)
	var out: Array[Vector2i] = []
	for cell: Vector2i in path_cells:
		out.append(cell)
	return out


func get_default_wave_config() -> Dictionary:
	return {
		"time_between_waves_sec": 12.0,
		"waves": [
			{"worm_type": "worm", "enemy_id": "S1", "count": 5, "spawn_interval_sec": 10.0},
			{"worm_type": "worm", "enemy_id": "S2", "count": 6, "spawn_interval_sec": 7.5},
			{"worm_type": "worm", "enemy_id": "S3", "count": 4, "spawn_interval_sec": 7.0}
		]
	}

func ensure_wave_config() -> void:
	if map_waves.is_empty():
		var d: Dictionary = get_default_wave_config()
		map_wave_time_between_waves = float(d.get("time_between_waves_sec", 12.0))
		map_waves = []
		for item in d.get("waves", []):
			if item is Dictionary:
				map_waves.append((item as Dictionary).duplicate(true))
		_sync_map_wave_spawn_intervals()


## Runtime-safe wave recovery used by play/start flow.
## Order: keep live waves -> restore from [code]map_level_data.waves[/code] -> fallback defaults.
## Returns [code]true[/code] when waves are available after recovery.
func ensure_wave_config_for_runtime() -> bool:
	if not map_waves.is_empty():
		_sync_map_wave_spawn_intervals()
		return true
	if not map_level_data.is_empty():
		var wl: Variant = LevelData.wave_get(map_level_data, "waves", null)
		if wl is Array and not (wl as Array).is_empty():
			map_waves = _sanitize_waves_array(wl as Array)
			if LevelData.wave_has(map_level_data, "wave_interval_sec"):
				map_wave_time_between_waves = maxf(0.0, float(LevelData.wave_get(map_level_data, "wave_interval_sec", map_wave_time_between_waves)))
			_sync_map_wave_spawn_intervals()
			push_warning("PathGrid.ensure_wave_config_for_runtime: recovered %d wave(s) from level_data.waves." % map_waves.size())
			return not map_waves.is_empty()
	ensure_wave_config()
	if not map_waves.is_empty():
		push_warning("PathGrid.ensure_wave_config_for_runtime: no saved waves found; using default wave config.")
		return true
	push_error("PathGrid.ensure_wave_config_for_runtime: failed to recover or build wave config.")
	return false

func _decor_entries_for_save() -> Array:
	var out: Array = []
	for c in decor_cells.keys():
		if c is Vector2i:
			var cid: Variant = decor_cells[c]
			out.append({"x": (c as Vector2i).x, "y": (c as Vector2i).y, "id": str(cid)})
	return out


func get_map_data() -> Dictionary:
	var dims: Vector2i = get_grid_dims()
	## Do not call ensure_wave_config() here — it can replace map_waves with defaults before serialize
	## and undo edits that are only in the wave UI / about to be flushed.
	var payload: Dictionary = {
		"cols": dims.x,
		"rows": dims.y,
		"path_cells": _cells_to_pairs(path_cells),
		"start_cell": [start_cell.x, start_cell.y],
		"end_cell": [end_cell.x, end_cell.y],
		"tower_locators": _cells_to_pairs(tower_locators.keys()),
		"decor_entries": _decor_entries_for_save(),
		"decor_cells": _cells_to_pairs(decor_cells.keys()),
		"starting_cash": map_starting_cash,
		"worm_kill_reward": map_worm_kill_reward,
		"wave_config": {
			"time_between_waves_sec": map_wave_time_between_waves,
			"waves": _duplicate_wave_array_for_save(map_waves)
		},
		"background_assets": map_background_assets.duplicate(true)
	}
	## Mirror [code]map_waves[/code] into [code]level_data[/code] so a cold load still finds waves if [code]wave_config[/code] is empty or stripped ([method load_map_data] falls back to [code]level_data.waves[/code]).
	if not map_level_data.is_empty():
		var ld_out: Dictionary = map_level_data.duplicate(true)
		ld_out["waves"] = _duplicate_wave_array_for_save(map_waves)
		ld_out["wave_interval_sec"] = map_wave_time_between_waves
		payload["level_data"] = ld_out
	elif not map_waves.is_empty():
		payload["level_data"] = {
			"version": LevelData.VERSION,
			"waves": _duplicate_wave_array_for_save(map_waves),
			"wave_interval_sec": map_wave_time_between_waves,
		}
	return payload

func _duplicate_wave_array_for_save(arr: Array) -> Array:
	var out: Array = []
	for w in arr:
		if w is Dictionary:
			out.append((w as Dictionary).duplicate(true))
	return out

## Only used when loading/sanitizing wave dicts (old saves may use odd keys). After sanitize, `spawn_interval_sec` is always set.
func _coerce_spawn_interval_from_dict(d: Dictionary, fallback: float) -> float:
	for k in d.keys():
		if str(k) in ["spawn_interval_sec", "spawn_interval", "interval_sec"]:
			return maxf(0.25, float(d[k]))
	return maxf(0.25, fallback)

func _sanitize_waves_array(arr: Array) -> Array:
	var out: Array = []
	for item in arr:
		if not (item is Dictionary):
			continue
		var src: Dictionary = item as Dictionary
		var d: Dictionary = {}
		d["worm_type"] = str(LevelData.wave_get(src, "worm_type", "worm"))
		d["spawn_interval_sec"] = maxf(0.25, _coerce_spawn_interval_from_dict(src, 5.0))
		var et_out: Array = []
		if LevelData.wave_has(src, "enemy_entries"):
			var raw_ent: Variant = LevelData.wave_get(src, "enemy_entries", null)
			if raw_ent is Array:
				for e in raw_ent as Array:
					if not (e is Dictionary):
						continue
					var ed: Dictionary = e as Dictionary
					var eid_ent: String = str(LevelData.wave_get(ed, "enemy_id", "")).strip_edges()
					if eid_ent.is_empty():
						continue
					var bcnt: int = maxi(1, int(LevelData.wave_get(ed, "burst_count", 1)))
					bcnt = clampi(bcnt, 1, 500)
					et_out.append({
						"enemy_id": eid_ent,
						"editor_speed_mul": maxf(0.05, float(LevelData.wave_get(ed, "editor_speed_mul", 1.0))),
						"editor_hp_mul": maxf(0.05, float(LevelData.wave_get(ed, "editor_hp_mul", 1.0))),
						"burst": bool(LevelData.wave_get(ed, "burst", false)),
						"burst_count": bcnt,
					})
		if not et_out.is_empty():
			d["enemy_entries"] = et_out
			d["count"] = maxi(1, et_out.size())
			var etypes: Array = []
			for entry in et_out:
				if entry is Dictionary:
					etypes.append(str((entry as Dictionary)["enemy_id"]))
			d["enemy_types"] = etypes
			d["enemy_id"] = str(etypes[0])
		else:
			d["count"] = maxi(1, int(LevelData.wave_get(src, "count", 1)))
			if LevelData.wave_has(src, "enemy_id"):
				d["enemy_id"] = str(LevelData.wave_get(src, "enemy_id", LevelData.DEFAULT_ENEMY_ID))
			if LevelData.wave_has(src, "boss_id"):
				d["boss_id"] = str(LevelData.wave_get(src, "boss_id", ""))
			if LevelData.wave_has(src, "balance_level"):
				d["balance_level"] = maxi(0, int(LevelData.wave_get(src, "balance_level", 0)))
			if LevelData.wave_has(src, "enemy_types"):
				var et_raw: Variant = LevelData.wave_get(src, "enemy_types", null)
				if et_raw is Array:
					var et: Array = []
					for t in et_raw as Array:
						var ts: String = str(t).strip_edges()
						if not ts.is_empty():
							et.append(ts)
					d["enemy_types"] = et
		if LevelData.wave_has(src, "deployment_mode"):
			d["deployment_mode"] = str(LevelData.wave_get(src, "deployment_mode", "sequential"))
		## Path vs parade flocks, traits — must round-trip in [method get_map_data] / library saves.
		if LevelData.wave_has(src, "movement"):
			d["movement"] = str(LevelData.wave_get(src, "movement", "path")).strip_edges()
		if LevelData.wave_has(src, "trait_ids"):
			var traw: Variant = LevelData.wave_get(src, "trait_ids", [])
			if traw is Array:
				var tcopy: Array = []
				for t in traw as Array:
					var ts: String = str(t).strip_edges().to_lower()
					if not ts.is_empty():
						tcopy.append(ts)
				if not tcopy.is_empty():
					d["trait_ids"] = tcopy
		for mk in ["editor_hp_mul", "editor_speed_mul"]:
			if LevelData.wave_has(src, mk):
				d[mk] = maxf(0.05, float(LevelData.wave_get(src, mk, 1.0)))
		var tys: Variant = d.get("enemy_types", [])
		if tys is Array and not (tys as Array).is_empty():
			d["enemy_id"] = str((tys as Array)[0])
		out.append(d)
	return out

func _sync_map_wave_spawn_intervals() -> void:
	map_wave_spawn_intervals.clear()
	for item in map_waves:
		if item is Dictionary:
			var inv: float = 5.0
			var d: Dictionary = item as Dictionary
			for k in d.keys():
				var ks: String = str(k)
				if ks == "spawn_interval_sec" or ks == "spawn_interval" or ks == "interval_sec":
					inv = maxf(0.1, float(d[k]))
					break
			map_wave_spawn_intervals.append(inv)
		else:
			map_wave_spawn_intervals.append(5.0)

## spawn_intervals_per_row: optional sec between spawns per wave row from the menu (same length as waves); preferred over dict alone.
func set_wave_config_from_editor(time_between: float, waves: Array, spawn_intervals_per_row: Array = []) -> void:
	map_wave_time_between_waves = maxf(0.0, time_between)
	var built: Array = []
	for i in range(waves.size()):
		if not (waves[i] is Dictionary):
			continue
		var d: Dictionary = (waves[i] as Dictionary).duplicate(true)
		if i < spawn_intervals_per_row.size():
			d["spawn_interval_sec"] = maxf(0.25, float(spawn_intervals_per_row[i]))
		built.append(d)
	map_waves = _sanitize_waves_array(built)
	_sync_map_wave_spawn_intervals()

## Gameplay: seconds between worm spawns for wave index `w_idx` (from map_wave_spawn_intervals / map_waves).
func spawn_interval_sec_for_wave(w_idx: int) -> float:
	if w_idx >= 0 and w_idx < map_wave_spawn_intervals.size():
		return maxf(0.1, float(map_wave_spawn_intervals[w_idx]))
	if w_idx >= 0 and w_idx < map_waves.size() and map_waves[w_idx] is Dictionary:
		return maxf(0.1, float((map_waves[w_idx] as Dictionary).get("spawn_interval_sec", 5.0)))
	return 5.0

## Single snapshot for wave runtime: no Dictionary.get() on consumers — avoids StringName / JSON key mismatches.
func get_spawn_schedule_for_runtime() -> Dictionary:
	var counts: Array = []
	var intervals_sec: Array = []
	for i in range(map_waves.size()):
		var c: int = 1
		var inv: float = 5.0
		if i < map_wave_spawn_intervals.size():
			inv = maxf(0.1, float(map_wave_spawn_intervals[i]))
		if map_waves[i] is Dictionary:
			var d: Dictionary = map_waves[i] as Dictionary
			for k in d.keys():
				if str(k) == "count":
					c = maxi(1, int(d[k]))
					break
			if i >= map_wave_spawn_intervals.size():
				for k in d.keys():
					var ks: String = str(k)
					if ks == "spawn_interval_sec" or ks == "spawn_interval" or ks == "interval_sec":
						inv = maxf(0.1, float(d[k]))
						break
		counts.append(c)
		intervals_sec.append(inv)
	return {"counts": counts, "intervals_sec": intervals_sec}

func _load_decor_from_map_dict(data: Dictionary) -> void:
	decor_cells.clear()
	var ent: Variant = data.get("decor_entries", [])
	if ent is Array and not (ent as Array).is_empty():
		for item in ent as Array:
			if item is Dictionary:
				var d: Dictionary = item as Dictionary
				var c := Vector2i(int(d.get("x", 0)), int(d.get("y", 0)))
				var did := str(d.get("id", ""))
				decor_cells[c] = did
			elif item is Array:
				var ar: Array = item as Array
				if ar.size() >= 2:
					var c2 := Vector2i(int(ar[0]), int(ar[1]))
					var did2 := str(ar[2]) if ar.size() >= 3 else ""
					decor_cells[c2] = did2
		_prune_decor_on_path_cells()
		return
	for c in _pairs_to_cells(data.get("decor_cells", [])):
		decor_cells[c] = ""
	_prune_decor_on_path_cells()


func load_map_data(data: Dictionary, preserve_wave_config: bool = false) -> void:
	var p: Array[Vector2i] = _pairs_to_cells(data.get("path_cells", []))
	if p.is_empty():
		push_warning("PathGrid.load_map_data: path_cells missing or not parseable (need [[x,y], ...] with at least one point).")
		return
	## Saved maps carry true grid size; live [GridConfig] is viewport-fit. If we do not sync here, [method get_map_data]
	## keeps stale cols/rows and [method StartMenu._sync_iso_battlefield_from_loaded_grid] passes a snapshot [IsoLevel] rejects.
	var lc: int = int(data.get("cols", 0))
	var lr: int = int(data.get("rows", 0))
	if lc < 2 or lr < 2:
		lc = 0
		lr = 0
		for cell: Vector2i in p:
			lc = maxi(lc, cell.x + 1)
			lr = maxi(lr, cell.y + 1)
		lc = maxi(lc, 2)
		lr = maxi(lr, 2)
	path_cells = p
	var s_arr: Array = data.get("start_cell", [])
	var e_arr: Array = data.get("end_cell", [])
	if s_arr.size() >= 2:
		start_cell = Vector2i(int(s_arr[0]), int(s_arr[1]))
	else:
		start_cell = path_cells[0]
	if e_arr.size() >= 2:
		end_cell = Vector2i(int(e_arr[0]), int(e_arr[1]))
	else:
		end_cell = path_cells[path_cells.size() - 1]
	tower_locators.clear()
	for c in _pairs_to_cells(data.get("tower_locators", [])):
		tower_locators[c] = true
	_prune_locators_vs_path_buffer()
	_load_decor_from_map_dict(data)
	map_starting_cash = int(data.get("starting_cash", 350))
	map_worm_kill_reward = int(data.get("worm_kill_reward", 25))
	var ld: Variant = data.get("level_data", null)
	if ld is Dictionary:
		map_level_data = (ld as Dictionary).duplicate(true)
	else:
		map_level_data = {}
	var bg: Variant = data.get("background_assets", [])
	if bg is Array:
		map_background_assets = (bg as Array).duplicate(true)
	else:
		map_background_assets = []
	## When true (Play after menu flush), keep live map_waves / gap from the wave UI — do not replace with last-saved file.
	if not preserve_wave_config:
		var wc: Variant = data.get("wave_config", null)
		var loaded: bool = false
		if wc is Dictionary:
			map_wave_time_between_waves = float(wc.get("time_between_waves_sec", 12.0))
			var wl: Variant = wc.get("waves", [])
			if wl is Array and not (wl as Array).is_empty():
				map_waves = _sanitize_waves_array(wl as Array)
				loaded = true
		if not loaded and not map_level_data.is_empty():
			var wl2: Variant = LevelData.wave_get(map_level_data, "waves", null)
			if wl2 is Array and not (wl2 as Array).is_empty():
				map_waves = _sanitize_waves_array(wl2 as Array)
				loaded = true
				if LevelData.wave_has(map_level_data, "wave_interval_sec"):
					map_wave_time_between_waves = maxf(0.0, float(LevelData.wave_get(map_level_data, "wave_interval_sec", map_wave_time_between_waves)))
		if not loaded:
			map_waves = []
			ensure_wave_config()
	_sync_map_wave_spawn_intervals()
	if _config != null and _config.has_method("apply_editor_map_dimensions"):
		_config.call("apply_editor_map_dimensions", lc, lr)
	## GridConfig clamps cols/rows to editor min/max; path/locators/decor from old saves may still use coordinates outside that box, which breaks Iso rebuild and looks like an oversized map.
	var dims_live: Vector2i = get_grid_dims()
	var cx: int = dims_live.x
	var cy: int = dims_live.y
	var clipped_path: Array[Vector2i] = []
	for cell: Vector2i in path_cells:
		if cell.x >= 0 and cell.x < cx and cell.y >= 0 and cell.y < cy:
			clipped_path.append(cell)
	if clipped_path.size() >= 2:
		path_cells = clipped_path
		if not path_cells.has(start_cell):
			start_cell = path_cells[0]
		if not path_cells.has(end_cell):
			end_cell = path_cells[path_cells.size() - 1]
	elif clipped_path.size() < path_cells.size():
		push_warning("PathGrid.load_map_data: grid clamp would reduce path to fewer than 2 cells; keeping original path (Iso rebuild may fail).")
	var loc_oob: Array[Vector2i] = []
	for c: Vector2i in tower_locators.keys():
		if c.x < 0 or c.x >= cx or c.y < 0 or c.y >= cy:
			loc_oob.append(c)
	for c: Vector2i in loc_oob:
		tower_locators.erase(c)
	var dec_oob: Array[Vector2i] = []
	for c: Vector2i in decor_cells.keys():
		if c.x < 0 or c.x >= cx or c.y < 0 or c.y >= cy:
			dec_oob.append(c)
	for c: Vector2i in dec_oob:
		decor_cells.erase(c)
	_prune_locators_vs_path_buffer()
	_gen_active = false
	_is_revealing = false
	_reveal_progress = 0.0
	_revealed_tiles = path_cells.size()
	_sync_enemy_path_curve()
	queue_redraw()

func _start_generation_attempt() -> void:
	# Progressively relax hard constraints on retries to improve success rate.
	var relax: int = _gen_retry_count
	_gen_relaxed_edge_clearance = max(0, edge_clearance_min - relax)
	_gen_relaxed_side_clear = max(0, side_clear_threshold - int(floor(float(relax) / 2.0)))
	_gen_relaxed_min_seg = max(1, min_segment_len - int(floor(float(relax) / 3.0)))
	var attempts: int = 300
	var ok: bool = false
	var s: Vector2i = Vector2i(0, 0)
	var e: Vector2i = Vector2i(0, 0)
	while attempts > 0 and not ok:
		attempts -= 1
		s = _random_edge_cell(randi() % 4, _gen_cols, _gen_rows)
		e = _random_edge_cell(randi() % 4, _gen_cols, _gen_rows)
		if _is_valid_start_end_pair(s, e, _gen_cols, _gen_rows, _gen_required_sep):
			ok = true
	if not ok:
		path_cells = []
		_gen_active = false
		return
	start_cell = s
	end_cell = e
	_begin_generation(_gen_cols, _gen_rows, s, e, _gen_required_len, _gen_relaxed_min_seg)

func _generate_polyline(cols: int, rows: int, turns: int, min_seg: int, max_seg_len: int) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var visited: Dictionary[Vector2i, bool] = {}
	# Random start on any edge
	var se: int = randi() % 4
	var start: Vector2i = _random_edge_cell(se, cols, rows)
	var dir: Vector2i
	if se == 0:
		dir = Vector2i(0, 1)
	elif se == 1:
		dir = Vector2i(0, -1)
	elif se == 2:
		dir = Vector2i(1, 0)
	else:
		dir = Vector2i(-1, 0)
	var cur: Vector2i = start
	path.append(cur); visited[cur] = true
	# Build required number of segments (turns = segments-1)
	for seg in range(turns + 1):
		var seg_len: int = min_seg + int(randi() % max(1, (max_seg_len - min_seg + 1)))
		# try to ensure space ahead - shrink if needed
		var ok_len := false
		var try_len := seg_len
		while try_len >= min_seg and not ok_len:
			ok_len = _can_draw_segment(cur, dir, try_len, cols, rows, visited)
			if not ok_len: try_len -= 1
		if not ok_len:
			return []
		# draw segment
		for i in range(try_len):
			var nxts: Vector2i = cur + dir
			if visited.has(nxts): return []
			if not _in_bounds(nxts, cols, rows): return []
			path.append(nxts); visited[nxts] = true; cur = nxts
		# choose next direction (turn) except after last mandatory segment
		if seg < turns:
			var perp1: Vector2i = Vector2i(0,1) if abs(dir.x) == 1 else Vector2i(1,0)
			var perp2: Vector2i = -perp1
			# Prefer turn that stays in bounds for at least min_seg
			var options: Array[Vector2i] = []
			if _can_draw_segment(cur, perp1, min_seg, cols, rows, visited): options.append(perp1)
			if _can_draw_segment(cur, perp2, min_seg, cols, rows, visited): options.append(perp2)
			if options.is_empty():
				return []
			dir = options[int(randi() % options.size())]
	# Choose a finish edge perpendicular to current direction such that distance in [min_seg, max_seg_len]
	var candidates: Array[Vector2i] = []
	if abs(dir.x) == 1:
		var dist_top := cur.y
		var dist_bottom := (rows - 1) - cur.y
		if dist_top >= min_seg and dist_top <= max_seg_len:
			candidates.append(Vector2i(cur.x, 0))
		if dist_bottom >= min_seg and dist_bottom <= max_seg_len:
			candidates.append(Vector2i(cur.x, rows - 1))
	else:
		var dist_left := cur.x
		var dist_right := (cols - 1) - cur.x
		if dist_left >= min_seg and dist_left <= max_seg_len:
			candidates.append(Vector2i(0, cur.y))
		if dist_right >= min_seg and dist_right <= max_seg_len:
			candidates.append(Vector2i(cols - 1, cur.y))
	if candidates.is_empty():
		return []
	var finish: Vector2i = candidates[int(randi() % candidates.size())]
	# Draw final segment to finish
	var step_dir: Vector2i = (finish - cur)
	if step_dir.x != 0:
		step_dir = Vector2i(signi(step_dir.x), 0)
	else:
		step_dir = Vector2i(0, signi(step_dir.y))
	var steps: int = abs(finish.x - cur.x) + abs(finish.y - cur.y)
	for s in range(steps):
		var nxtf: Vector2i = cur + step_dir
		if visited.has(nxtf): return []
		if not _in_bounds(nxtf, cols, rows): return []
		path.append(nxtf); visited[nxtf] = true; cur = nxtf
	return path

func _can_draw_segment(origin: Vector2i, dir: Vector2i, length: int, cols: int, rows: int, visited: Dictionary) -> bool:
	var pos := origin
	for i in range(length):
		pos = pos + dir
		if not _in_bounds(pos, cols, rows): return false
		if visited.has(pos): return false
	return true

func _begin_generation(cols: int, rows: int, start: Vector2i, goal: Vector2i, target_len: int, min_seg: int) -> void:
	path_cells = [start]
	_gen_cols = cols
	_gen_rows = rows
	_gen_visited = {}
	_gen_visited[start] = true
	_gen_dead_ends = {}
	_gen_last_dir = Vector2i(0, 0)
	_gen_prev_dir = Vector2i(0, 0)
	_gen_seg_len = 0
	_gen_goal = goal
	_gen_target_len = target_len
	_gen_min_seg = min_seg
	_gen_step_accum = 0.0
	_gen_active = true
	_gen_stall_steps = 0
	_gen_best_goal_dist = int(_heuristic(start, goal))
	# Determine inward direction and force two inward steps
	if start.x == 0:
		_gen_inward_dir = Vector2i(1, 0)
	elif start.x == cols - 1:
		_gen_inward_dir = Vector2i(-1, 0)
	elif start.y == 0:
		_gen_inward_dir = Vector2i(0, 1)
	else:
		_gen_inward_dir = Vector2i(0, -1)
	_gen_forced_inward_remaining = 3

func _step_generation() -> bool:
	var current: Vector2i = path_cells.back()
	var prev_cell: Vector2i = current
	if path_cells.size() >= 2:
		prev_cell = path_cells[path_cells.size() - 2]
	# Stop immediately once we land on finish.
	if current == _gen_goal:
		return false
	# If we keep moving without getting closer for too long, force convergence.
	if _gen_stall_steps >= 35:
		var forced_stall: Vector2i = _forced_step_to_goal(current, _gen_goal, _gen_cols, _gen_rows, _gen_visited, prev_cell)
		if forced_stall != current:
			return _accept_step(forced_stall, forced_stall - current)
	# Hard rescue: after repeated failed attempts, force a constrained connector
	# toward finish so generation cannot stall forever.
	if _gen_retry_count >= 2:
		var relax_level: int = 0
		if _gen_retry_count >= 4:
			relax_level = 1
		if _gen_retry_count >= 6:
			relax_level = 2
		var connector: Array[Vector2i] = _connector_path_to_goal(current, _gen_goal, _gen_cols, _gen_rows, _gen_visited, relax_level)
		if _try_accept_connector_path(connector, current):
			return true
		# Absolute fallback: force progress toward finish after many retries.
		if _gen_retry_count >= 8:
			var forced_next: Vector2i = _forced_step_to_goal(current, _gen_goal, _gen_cols, _gen_rows, _gen_visited, prev_cell)
			if forced_next != current:
				return _accept_step(forced_next, forced_next - current)
	# Forced inward for first two tiles
	if _gen_forced_inward_remaining > 0:
		var chosen: Vector2i = current + _gen_inward_dir
		var ndir: Vector2i = _gen_inward_dir
		# If blocked/out-of-bounds, cancel forced and proceed normally
		if not _in_bounds(chosen, _gen_cols, _gen_rows) or _gen_visited.has(chosen):
			_gen_forced_inward_remaining = 0
		elif _violates_one_tile_buffer(chosen, current, prev_cell, _gen_visited):
			_gen_forced_inward_remaining = 0
		else:
			# accept forced step
			if _accept_step(chosen, ndir):
				_gen_forced_inward_remaining -= 1
				return true
			_gen_forced_inward_remaining = 0
	# Build candidates
	var dirs: Array[Vector2i] = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	var moves: Array = []
	for d: Vector2i in dirs:
		var nxt: Vector2i = current + d
		if not _in_bounds(nxt, _gen_cols, _gen_rows):
			continue
		if _gen_visited.has(nxt):
			continue
		# Finish immediately if this step reaches the goal.
		if nxt == _gen_goal:
			return _accept_step(nxt, d)
		# Prefer strict 2-tile edge gap; near-edge squeeze is only a fallback option.
		var is_squeeze_edge_move: bool = false
		var is_goal_approach: bool = (_heuristic(nxt, _gen_goal) <= 1.0)
		if nxt.x < border_margin or nxt.x > (_gen_cols - 1 - border_margin) or nxt.y < border_margin or nxt.y > (_gen_rows - 1 - border_margin):
			if nxt.x == 0 or nxt.x == _gen_cols - 1 or nxt.y == 0 or nxt.y == _gen_rows - 1:
				continue
			# Always allow the immediate approach tile next to finish.
			if not is_goal_approach and not _can_squeeze_near_edge(nxt, _gen_cols, _gen_rows, _gen_visited):
				continue
			is_squeeze_edge_move = not is_goal_approach
		# Avoid immediate backtrack (180-degree turn)
		if _gen_last_dir != Vector2i(0,0) and d == Vector2i(-_gen_last_dir.x, -_gen_last_dir.y):
			continue
		# Enforce min and max straight lengths
		if d != _gen_last_dir and _gen_seg_len < _gen_min_seg and _gen_last_dir != Vector2i(0,0):
			continue
		if d == _gen_last_dir and _gen_seg_len >= max_segment_len:
			continue
		# Hard steer away from nearest edges in early phase:
		# If current clearance (edge_sum2) is below threshold, only allow moves that increase it.
		var cur_clr: int = _edge_sum2(_gen_cols, _gen_rows, current)
		var cur_edge_min: int = min(min(current.x, (_gen_cols - 1) - current.x), min(current.y, (_gen_rows - 1) - current.y))
		var nxt_edge_min: int = min(min(nxt.x, (_gen_cols - 1) - nxt.x), min(nxt.y, (_gen_rows - 1) - nxt.y))
		var nxt_clr: int = _edge_sum2(_gen_cols, _gen_rows, nxt)
		# Hard guardrail: when near edges, never move to a lower-clearance tile
		# (except when stepping onto finish).
		if nxt != _gen_goal and (cur_edge_min <= border_margin + 1 or nxt_edge_min <= border_margin + 1):
			if nxt_clr < cur_clr:
				continue
		if cur_clr < _gen_relaxed_edge_clearance:
			if nxt_clr <= cur_clr:
				continue
		# Directional side-clear rule: if moving vertically and too close to left/right,
		# require the move to increase horizontal clearance. Similarly for horizontal vs top/bottom.
		var dist_left: int = current.x
		var dist_right: int = (_gen_cols - 1) - current.x
		var dist_top: int = current.y
		var dist_bottom: int = (_gen_rows - 1) - current.y
		var horiz_min_now: int = min(dist_left, dist_right)
		var vert_min_now: int = min(dist_top, dist_bottom)
		if d.y != 0 and horiz_min_now <= _gen_relaxed_side_clear:
			var nxt_hmin: int = min(nxt.x, (_gen_cols - 1) - nxt.x)
			if nxt_hmin <= horiz_min_now:
				continue
		if d.x != 0 and vert_min_now <= _gen_relaxed_side_clear:
			var nxt_vmin: int = min(nxt.y, (_gen_rows - 1) - nxt.y)
			if nxt_vmin <= vert_min_now:
				continue
		# Maintain strict 1-tile buffer from all non-adjacent path tiles.
		if _violates_one_tile_buffer(nxt, current, prev_cell, _gen_visited):
			continue
		moves.append({ "cell": nxt, "dir": d, "cur_clr": cur_clr, "squeeze": is_squeeze_edge_move })
	# If at least one strict-gap move exists, do not use squeeze-edge moves.
	var has_strict_gap_move: bool = false
	for m0 in moves:
		if not m0["squeeze"]:
			has_strict_gap_move = true
			break
	if has_strict_gap_move:
		moves = moves.filter(func(mm): return not mm["squeeze"])
	if moves.is_empty():
		# Immediate fail-safe: when boxed in, force connector progress now
		# instead of ending the attempt.
		var rescue_now: Array[Vector2i] = _connector_path_to_goal(current, _gen_goal, _gen_cols, _gen_rows, _gen_visited, 2)
		if _try_accept_connector_path(rescue_now, current):
			return true
		var forced_now: Vector2i = _forced_step_to_goal(current, _gen_goal, _gen_cols, _gen_rows, _gen_visited, prev_cell)
		if forced_now != current:
			var ok_forced: bool = _accept_step(forced_now, forced_now - current)
			if ok_forced:
				return true
		# Escape hatch: before visual backtracking, allow a relaxed turn choice
		# so generation does not appear to freeze/glitch at corners.
		var relaxed: Array = []
		var relaxed_has_turn: bool = false
		for d2: Vector2i in dirs:
			var nxt2: Vector2i = current + d2
			if not _in_bounds(nxt2, _gen_cols, _gen_rows):
				continue
			if _gen_visited.has(nxt2):
				continue
			if _gen_last_dir != Vector2i(0,0) and d2 == Vector2i(-_gen_last_dir.x, -_gen_last_dir.y):
				continue
			var squeeze2: bool = false
			var goal_approach2: bool = (_heuristic(nxt2, _gen_goal) <= 1.0)
			if nxt2.x < border_margin or nxt2.x > (_gen_cols - 1 - border_margin) or nxt2.y < border_margin or nxt2.y > (_gen_rows - 1 - border_margin):
				if nxt2.x == 0 or nxt2.x == _gen_cols - 1 or nxt2.y == 0 or nxt2.y == _gen_rows - 1:
					continue
				if not goal_approach2 and not _can_squeeze_near_edge(nxt2, _gen_cols, _gen_rows, _gen_visited):
					continue
				squeeze2 = not goal_approach2
			# Never bypass max straight limit in fallback (use polyline geometry, not generator bookkeeping).
			if _would_exceed_max_straight(path_cells, nxt2, max_segment_len):
				continue
			if d2 != _gen_last_dir:
				relaxed_has_turn = true
			# Keep strict 1-tile buffer to avoid self-touching artifacts.
			if _violates_one_tile_buffer(nxt2, current, prev_cell, _gen_visited):
				continue
			var rs: float = _heuristic(nxt2, _gen_goal) - 0.15 * _open_area_score(nxt2, _gen_cols, _gen_rows, _gen_visited, 5)
			# Strongly prefer turns in fallback so we don't generate map-length straight shafts.
			if _gen_last_dir != Vector2i(0,0) and d2 != _gen_last_dir:
				rs -= 1.3
				if _gen_prev_dir != Vector2i(0,0) and d2 == Vector2i(-_gen_prev_dir.x, -_gen_prev_dir.y):
					rs -= 0.8
			elif relaxed_has_turn:
				rs += 1.5
			if squeeze2:
				rs += 2.0
			relaxed.append({ "cell": nxt2, "dir": d2, "score": rs })
		if not relaxed.is_empty():
			relaxed.sort_custom(func(a, b): return a["score"] < b["score"])
			var rp = relaxed[0]
			return _accept_step(rp["cell"], rp["dir"])
		# Backtrack one step to escape dead-ends
		if path_cells.size() > 1:
			var dead: Vector2i = path_cells.back()
			_gen_dead_ends[dead] = int(_gen_dead_ends.get(dead, 0)) + 1
			path_cells.pop_back()
			_gen_visited.erase(dead)
			# Recompute last_dir and seg_len from the new tail
			if path_cells.size() >= 2:
				_gen_last_dir = path_cells[path_cells.size() - 1] - path_cells[path_cells.size() - 2]
				_gen_seg_len = 1
				var i: int = path_cells.size() - 1
				while i >= 2 and (path_cells[i] - path_cells[i - 1]) == (path_cells[i - 1] - path_cells[i - 2]):
					_gen_seg_len += 1
					i -= 1
			else:
				_gen_last_dir = Vector2i(0, 0)
				_gen_prev_dir = Vector2i(0, 0)
				_gen_seg_len = 0
			# Indicate progress so the generator continues next tick
			return true
		# Nothing to backtrack, stop
		return false
	# Determine if a turn option exists
	var has_turn := false
	for m in moves:
		if m["dir"] != _gen_last_dir:
			has_turn = true
			break
	# Per decision turn policy.
	# Normal: 75% chance to turn away from finish.
	# Rescue mode (after repeated failed attempts): prioritize reaching finish.
	var rescue_mode: bool = _gen_retry_count >= 3
	var away_turn_chance: float = 0.75 if not rescue_mode else 0.15
	var prefer_away_turn: bool = randf() < away_turn_chance
	# Score moves with stronger turn bias once min straight satisfied
	var candidates: Array = []
	for m in moves:
		var nxt: Vector2i = m["cell"]
		var d: Vector2i = m["dir"]
		var cur_clr: int = m["cur_clr"]
		var is_squeeze: bool = bool(m.get("squeeze", false))
		var progress := float(path_cells.size()) / float(max(1, _gen_target_len))
		var goal_dist: float = _heuristic(nxt, _gen_goal)
		var open_area: float = _open_area_score(nxt, _gen_cols, _gen_rows, _gen_visited, 5)
		var exits: int = _future_exit_count(nxt, current, prev_cell, _gen_cols, _gen_rows, _gen_visited)
		var dead_hits: int = int(_gen_dead_ends.get(nxt, 0))
		# Early pathing strongly favors locally open space; later pathing converges to finish.
		var t: float = clamp(progress, 0.0, 1.0)
		var open_weight: float = lerp(2.1, 0.45, t)
		var goal_weight: float = lerp(0.15, 1.45, t)
		var score: float = goal_dist * goal_weight - open_area * open_weight
		if rescue_mode:
			# In rescue mode, heavily prioritize convergence to finish.
			score += goal_dist * 2.4
		# Strong early edge-avoidance to prevent border-hugging failure paths.
		var edge_min: int = min(min(nxt.x, (_gen_cols - 1) - nxt.x), min(nxt.y, (_gen_rows - 1) - nxt.y))
		var edge_risk: int = max(0, border_margin + 1 - edge_min)
		score += float(edge_risk) * lerp(2.6, 0.45, t)
		if is_squeeze:
			score += lerp(3.2, 1.0, t)
		# Grid scan adjustment: prefer cells with more onward options and avoid known dead-ends.
		score -= float(exits) * 0.8
		score += float(dead_hits) * 0.9
		var nxt_edge_sum2: int = _edge_sum2(_gen_cols, _gen_rows, nxt)
		if d != _gen_last_dir and _gen_last_dir != Vector2i(0,0):
			var delta_clr: int = nxt_edge_sum2 - cur_clr
			score -= 0.5 * float(max(0, delta_clr))
			if delta_clr <= 0:
				score += 1.0
		else:
			score -= 0.05 * float(max(0, nxt_edge_sum2 - cur_clr))
		if d != _gen_last_dir and _gen_seg_len >= _gen_min_seg:
			# Hard turn safety: avoid turns that push into tighter wall/path pockets.
			var cur_edge_min2: int = min(min(current.x, (_gen_cols - 1) - current.x), min(current.y, (_gen_rows - 1) - current.y))
			var nxt_edge_min2: int = min(min(nxt.x, (_gen_cols - 1) - nxt.x), min(nxt.y, (_gen_rows - 1) - nxt.y))
			if nxt_edge_min2 < cur_edge_min2:
				score += 2.2
			if exits <= 1:
				score += 1.6
			score -= 0.35  # stronger preference to turn after min straight
			var cur_goal_dist: int = int(_heuristic(current, _gen_goal))
			var nxt_goal_dist: int = int(_heuristic(nxt, _gen_goal))
			var away_from_goal: bool = nxt_goal_dist >= cur_goal_dist
			# Only apply away-turn bias when the turn actually heads into open space.
			var open_turn: bool = exits >= 2 and nxt_edge_min2 >= cur_edge_min2
			if prefer_away_turn:
				if away_from_goal and open_turn:
					score -= 0.9
				else:
					score += 0.9
			else:
				if away_from_goal and not open_turn:
					score += 0.7
				elif away_from_goal:
					score += 0.45
				else:
					score -= 0.45
		# Hairpin bias: if this turn would reverse the heading before the last turn, prefer it.
		if not rescue_mode and _gen_prev_dir != Vector2i(0, 0) and d == Vector2i(-_gen_prev_dir.x, -_gen_prev_dir.y) and d != _gen_last_dir:
			score -= 1.15
		if has_turn and d == _gen_last_dir and _gen_seg_len >= _gen_min_seg:
			score += 0.8   # strong penalty to continue straight when a turn is available
		if d == _gen_last_dir and _gen_seg_len < _gen_min_seg:
			score -= 0.1
		score += randf() * 0.05
		candidates.append({ "cell": nxt, "dir": d, "score": score })
	candidates.sort_custom(func(a, b): return a["score"] < b["score"])
	for pick in candidates:
		var pick_cell: Vector2i = pick["cell"]
		var pick_dir: Vector2i = pick["dir"]
		if _accept_step(pick_cell, pick_dir):
			return true
	# Rare: bookkeeping filters disagreed with polyline geometry, or all top picks violate max-straight.
	return false

func _accept_step(cell: Vector2i, ndir: Vector2i) -> bool:
	## Enforce [member max_segment_len] on the *final* polyline too (rescue connectors / forced steps used to bypass this).
	if _would_exceed_max_straight(path_cells, cell, max_segment_len):
		return false
	path_cells.append(cell)
	## Do not assign end_cell here — it must stay the fixed goal from
	## [_start_generation_attempt] (otherwise the finish tile tracks the path head).
	_gen_visited[cell] = true
	var dist_now: int = int(_heuristic(cell, _gen_goal))
	if dist_now < _gen_best_goal_dist:
		_gen_best_goal_dist = dist_now
		_gen_stall_steps = 0
	else:
		_gen_stall_steps += 1
	if ndir == _gen_last_dir:
		_gen_seg_len += 1
	else:
		_gen_prev_dir = _gen_last_dir
		_gen_last_dir = ndir
		_gen_seg_len = 1
	_sync_enemy_path_curve()
	return true


func _try_accept_connector_path(connector: Array[Vector2i], current: Vector2i) -> bool:
	## Accept the earliest **cardinally adjacent** hop along [param connector] that does not violate straight-run limits.
	if connector.is_empty():
		return false
	var start_i: int = 0
	if connector[0] == current:
		start_i = 1
	for i in range(start_i, connector.size()):
		var nxt: Vector2i = connector[i]
		var d: Vector2i = nxt - current
		if abs(d.x) + abs(d.y) != 1:
			continue
		if _accept_step(nxt, d):
			return true
	return false


func _start_reveal() -> void:
	_is_revealing = true
	_reveal_progress = 0.0
	_revealed_tiles = 0

func _random_edge_cell(edge: int, cols: int, rows: int) -> Vector2i:
	match edge:
		0: # top
			return Vector2i(randi() % cols, 0)
		1: # bottom
			return Vector2i(randi() % cols, rows - 1)
		2: # left
			return Vector2i(0, randi() % rows)
		_:
			return Vector2i(cols - 1, randi() % rows) # right

func _neighbors(cell: Vector2i, cols: int, rows: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dirs: Array[Vector2i] = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	for d in dirs:
		var n: Vector2i = cell + d
		if n.x >= 0 and n.x < cols and n.y >= 0 and n.y < rows:
			out.append(n)
	return out

func _connector_path_to_goal(start: Vector2i, goal: Vector2i, cols: int, rows: int, visited: Dictionary, relax_level: int) -> Array[Vector2i]:
	# Constrained BFS connector used in rescue mode.
	var open: Array[Vector2i] = [start]
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var seen: Dictionary[Vector2i, bool] = {}
	seen[start] = true
	while open.size() > 0:
		var cur: Vector2i = open.pop_front()
		if cur == goal:
			return _reconstruct_path(came_from, cur)
		for nb: Vector2i in _neighbors(cur, cols, rows):
			if seen.has(nb):
				continue
			if nb != goal and visited.has(nb):
				continue
			# Keep away from hard edge except the goal itself (unless heavily relaxed).
			if relax_level < 2 and nb != goal and (nb.x == 0 or nb.x == cols - 1 or nb.y == 0 or nb.y == rows - 1):
				continue
			# Always preserve the path↔path Moore-neighborhood buffer (goal entry exempt).
			if nb != goal and _violates_one_tile_buffer(nb, cur, cur, visited):
				continue
			seen[nb] = true
			came_from[nb] = cur
			open.append(nb)
	return []

func _forced_step_to_goal(current: Vector2i, goal: Vector2i, cols: int, rows: int, visited: Dictionary, prev_cell: Vector2i) -> Vector2i:
	# Deterministic last-resort step: cardinal steps that reduce manhattan distance
	# while keeping the same 1-tile buffer rule as normal growth (never step onto visited).
	var preferred: Array[Vector2i] = []
	var dx: int = goal.x - current.x
	var dy: int = goal.y - current.y
	if dx != 0:
		preferred.append(Vector2i(signi(dx), 0))
	if dy != 0:
		preferred.append(Vector2i(0, signi(dy)))
	if preferred.size() == 2 and randi() % 2 == 0:
		preferred.reverse()
	var cur_dist: int = int(_heuristic(current, goal))
	for d in preferred:
		var n: Vector2i = current + d
		if not _in_bounds(n, cols, rows):
			continue
		if int(_heuristic(n, goal)) >= cur_dist:
			continue
		if visited.has(n):
			continue
		if _violates_one_tile_buffer(n, current, prev_cell, visited):
			continue
		return n
	return current

func _heuristic(a: Vector2i, b: Vector2i) -> float:
	return abs(a.x - b.x) + abs(a.y - b.y)

func _astar_path(start: Vector2i, goal: Vector2i, cols: int, rows: int, weights: Dictionary[Vector2i, float]) -> Array[Vector2i]:
	# Basic A* using array as open set
	var open: Array[Vector2i] = [start]
	var came_from: Dictionary[Vector2i, Vector2i] = {}
	var g: Dictionary[Vector2i, float] = {}
	var f: Dictionary[Vector2i, float] = {}
	g[start] = 0.0
	f[start] = _heuristic(start, goal)
	while open.size() > 0:
		# get node with smallest f
		var current: Vector2i = open[0]
		var best_f: float = f.get(current, INF)
		for n: Vector2i in open:
			var fn: float = f.get(n, INF)
			if fn < best_f:
				current = n
				best_f = fn
		if current == goal:
			return _reconstruct_path(came_from, current)
		open.erase(current)
		for nb: Vector2i in _neighbors(current, cols, rows):
			var tentative_g: float = g.get(current, INF) + 1.0 + float(weights.get(nb, 0.0))
			if tentative_g < g.get(nb, INF):
				came_from[nb] = current
				g[nb] = tentative_g
				f[nb] = tentative_g + _heuristic(nb, goal)
				if not open.has(nb):
					open.append(nb)
	# Fallback: straight-line manhattan
	return _simple_manhattan(start, goal)

func _reconstruct_path(came_from: Dictionary[Vector2i, Vector2i], current: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [current]
	while came_from.has(current):
		current = came_from[current]
		path.append(current)
	path.reverse()
	return path

func _simple_manhattan(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var c: Vector2i = start
	path.append(c)
	while c.x != goal.x:
		c.x += 1 if goal.x > c.x else -1
		path.append(c)
	while c.y != goal.y:
		c.y += 1 if goal.y > c.y else -1
		path.append(c)
	return path

func _extend_path_to_goal(base_path: Array[Vector2i], goal: Vector2i, cols: int, rows: int, target_len: int) -> Array[Vector2i]:
	if base_path.is_empty():
		return []
	var visited: Dictionary[Vector2i, bool] = {}
	for c in base_path:
		visited[c] = true
	var last: Vector2i = base_path.back()
	var last_dir: Vector2i = Vector2i(0, 0)
	var seg_len: int = 0
	if base_path.size() >= 2:
		last_dir = base_path[base_path.size() - 1] - base_path[base_path.size() - 2]
		# compute current segment length
		var i := base_path.size() - 1
		seg_len = 1
		while i > 1 and (base_path[i] - base_path[i - 1]) == (base_path[i - 1] - base_path[i - 2]):
			seg_len += 1
			i -= 1
	# Simple guided manhattan with constraints
	var result: Array[Vector2i] = base_path.duplicate()
	var safety := cols * rows * 4
	while last != goal and safety > 0:
		safety -= 1
		var options: Array[Vector2i] = []
		# When short of target length, prefer wandering (increase heuristic) while valid
		var progress := float(result.size()) / float(max(1, target_len))
		var dx: int = goal.x - last.x
		var dy: int = goal.y - last.y
		var primary: Array[Vector2i] = []
		if abs(dx) >= abs(dy):
			primary = [Vector2i(signi(dx), 0), Vector2i(0, signi(dy))]
		else:
			primary = [Vector2i(0, signi(dy)), Vector2i(signi(dx), 0)]
		for dir: Vector2i in primary:
			if dir == Vector2i(0,0):
				continue
			var nxt: Vector2i = last + dir
			# respect min/max straight length before turns
			if _would_exceed_max_straight(result, nxt, max_segment_len):
				continue
			if dir != last_dir and seg_len < min_segment_len and last_dir != Vector2i(0,0):
				continue
			if _valid_move(last, nxt, visited, cols, rows):
				options.append(nxt)
		# if blocked, try orthogonal options
		if options.is_empty():
			for dir: Vector2i in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
				if dir == Vector2i(0,0):
					continue
				var nxt2: Vector2i = last + dir
				if _would_exceed_max_straight(result, nxt2, max_segment_len):
					continue
				if dir != last_dir and seg_len < min_segment_len and last_dir != Vector2i(0,0):
					continue
				if _valid_move(last, nxt2, visited, cols, rows):
					options.append(nxt2)
		if options.is_empty():
			return []
		# Choose move: if still under target, prefer those that do NOT reduce heuristic too quickly and create turns
		var scored: Array = []
		for opt in options:
			var cand_dir: Vector2i = opt - last
			var score := _heuristic(opt, goal)
			if progress < 1.0:
				# prefer staying farther from goal while building length
				score = -score
				if cand_dir != last_dir and seg_len >= min_segment_len:
					score -= 0.4
			else:
				# now prefer moving toward goal
				if cand_dir == last_dir and seg_len < min_segment_len:
					score -= 0.2
			score += randf() * 0.1
			scored.append({ "cell": opt, "score": score, "dir": cand_dir })
		scored.sort_custom(func(a, b): return a["score"] < b["score"])
		var chosen: Vector2i = scored[0]["cell"]
		var ndir: Vector2i = scored[0]["dir"]
		if ndir == last_dir:
			seg_len += 1
		else:
			last_dir = ndir
			seg_len = 1
		result.append(chosen)
		visited[chosen] = true
		last = chosen
	return result

func _pad_path_to_length(base_path: Array[Vector2i], goal: Vector2i, cols: int, rows: int, target_len: int) -> Array[Vector2i]:
	if base_path.is_empty():
		return []
	if base_path.back() != goal:
		return []
	var visited: Dictionary[Vector2i, bool] = {}
	for c in base_path:
		visited[c] = true
	var result: Array[Vector2i] = base_path.duplicate()
	var last: Vector2i = result[result.size() - 2] if result.size() >= 2 else result.back()
	var last_dir: Vector2i = result.back() - last if result.size() >= 2 else Vector2i(0, 0)
	var seg_len: int = 1
	var safety := cols * rows * 8
	while result.size() < target_len and safety > 0:
		safety -= 1
		var current: Vector2i = result.back()
		# Explore candidates around current that keep goal reachable and don't violate constraints
		var candidates: Array[Vector2i] = []
		for dir: Vector2i in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nxt: Vector2i = current + dir
			if visited.has(nxt):
				continue
			if dir == last_dir and seg_len >= max_segment_len:
				continue
			if dir != last_dir and seg_len < min_segment_len and last_dir != Vector2i(0,0):
				continue
			if not _valid_move(current, nxt, visited, cols, rows):
				continue
			# Don't step onto the goal until we reach target length
			if nxt == goal and result.size() < target_len - 1:
				continue
			candidates.append(nxt)
		if candidates.is_empty():
			break
		candidates.shuffle()
		var chosen2: Vector2i = candidates[0]
		var ndir2: Vector2i = chosen2 - current
		if ndir2 == last_dir:
			seg_len += 1
		else:
			last_dir = ndir2
			seg_len = 1
		result.append(chosen2)
		visited[chosen2] = true
	# Ensure we still end at goal; if we drifted, try to reconnect
	if result.back() != goal:
		var reconnect: Array[Vector2i] = _extend_path_to_goal(result, goal, cols, rows, target_len)
		if reconnect.is_empty():
			return []
		return reconnect
	return result

func signi(v: int) -> int:
	return 1 if v > 0 else (-1 if v < 0 else 0)

# ——— Path↔edge, path↔path (cardinal chain only, no diagonal touch), empty neighbors, locators/decor ———
func _validate_path_spacing_geometry(p: Array[Vector2i], cols: int, rows: int) -> bool:
	if p.is_empty():
		return false
	if not _is_edge(p[0], cols, rows) or not _is_edge(p.back(), cols, rows):
		return false
	for i in range(1, p.size() - 1):
		if _is_edge(p[i], cols, rows):
			return false
	var path_set: Dictionary[Vector2i, bool] = {}
	for i in range(p.size()):
		if path_set.has(p[i]):
			return false
		path_set[p[i]] = true
	for i in range(p.size() - 1):
		var step: Vector2i = p[i + 1] - p[i]
		if absi(step.x) + absi(step.y) != 1:
			return false
	var n_path: int = p.size()
	for i in range(n_path):
		var b: Vector2i = p[i]
		for nx in range(-1, 2):
			for ny in range(-1, 2):
				if nx == 0 and ny == 0:
					continue
				var adj: Vector2i = Vector2i(b.x + nx, b.y + ny)
				var cardinal: bool = (nx == 0 or ny == 0)
				if not cardinal:
					if path_set.has(adj):
						return false
					continue
				var prev_ok: bool = i > 0 and adj == p[i - 1]
				var next_ok: bool = i < n_path - 1 and adj == p[i + 1]
				if path_set.has(adj):
					if not prev_ok and not next_ok:
						return false
					continue
				if not _in_bounds(adj, cols, rows):
					continue
				if decor_cells.has(adj):
					return false
				var is_endpoint: bool = (i == 0 or i == n_path - 1)
				if not is_endpoint and _is_edge(adj, cols, rows):
					return false
	return true

# ——— Final validator (applied on any candidate before accepting) ———
func _validate_full(p: Array[Vector2i], cols: int, rows: int, target_len: int) -> bool:
	if p.is_empty():
		return false
	# Length and turns
	var required_len := min_path_tiles
	if p.size() < required_len:
		return false
	if _count_turns(p) < min_turns:
		return false
	# Straight-run cap using tiles
	if _max_straight_tiles(p) > max_segment_len:
		return false
	return _validate_path_spacing_geometry(p, cols, rows)


## For [IsoLevel] / menu ingest: validate spacing without mutating saved library state.
func validate_path_spacing_exported(p: Array[Vector2i], cols: int, rows: int, locators: Dictionary = {}, decors: Dictionary = {}) -> bool:
	var save_loc: Dictionary = tower_locators
	var save_dec: Dictionary = decor_cells
	tower_locators = locators
	decor_cells = decors
	var ok: bool = _validate_path_spacing_geometry(p, cols, rows)
	tower_locators = save_loc
	decor_cells = save_dec
	return ok

# ——— Constrained generator ensuring lateral clearance ———
func _generate_with_side_clearance_v2(start: Vector2i, goal: Vector2i, cols: int, rows: int, target_len: int, min_seg: int) -> Array[Vector2i]:
	var path: Array[Vector2i] = [start]
	var visited: Dictionary[Vector2i, bool] = { start: true }
	var cells_stack: Array[Vector2i] = [start]
	var dirs_stack: Array[Vector2i] = [Vector2i(0, 0)]
	var seglen_stack: Array[int] = [0]
	var turns_stack: Array[int] = [0]
	var current: Vector2i = start
	var last_dir: Vector2i = Vector2i(0, 0)
	var seg_len: int = 0
	var turns_count: int = 0
	var safety: int = cols * rows * 10
	while safety > 0:
		safety -= 1
		var progress := float(path.size()) / float(max(1, target_len))
		# If at goal and reached the target length and turn count, finish
		if current == goal and path.size() >= target_len and turns_count >= min_turns:
			return path
		# Build candidates
		var candidates: Array[Vector2i] = []
		for nb: Vector2i in _neighbors(current, cols, rows):
			if visited.has(nb):
				continue
			# enforce minimum segment length before turning
			var step_dir := nb - current
			# disallow continuing straight past the max straight length
			if _would_exceed_max_straight(path, nb, max_segment_len):
				continue
			if step_dir != last_dir and seg_len < min_seg and last_dir != Vector2i(0, 0):
				continue
			if not _valid_move(current, nb, visited, cols, rows):
				continue
			# Avoid hitting goal until target length and min turns are satisfied
			if nb == goal and (progress < 0.99 or turns_count < min_turns):
				continue
			candidates.append(nb)
		# At the first step, force moving inward from the edge so lateral clearance can be satisfied
		if path.size() == 1:
			var inward_dirs: Array[Vector2i] = []
			if start.x == 0: inward_dirs.append(Vector2i(1, 0))
			if start.x == cols - 1: inward_dirs.append(Vector2i(-1, 0))
			if start.y == 0: inward_dirs.append(Vector2i(0, 1))
			if start.y == rows - 1: inward_dirs.append(Vector2i(0, -1))
			if inward_dirs.size() > 0:
				candidates = candidates.filter(func(c: Vector2i):
					var d := c - start
					for id in inward_dirs:
						if d == id:
							return true
					return false
				)
		if candidates.is_empty():
			# backtrack
			if cells_stack.size() <= 1:
				break
			visited.erase(current)
			cells_stack.pop_back()
			dirs_stack.pop_back()
			seglen_stack.pop_back()
			turns_stack.pop_back()
			current = cells_stack[cells_stack.size() - 1]
			last_dir = dirs_stack[dirs_stack.size() - 1]
			seg_len = seglen_stack[seglen_stack.size() - 1]
			turns_count = turns_stack[turns_stack.size() - 1]
			path.resize(cells_stack.size())
			continue
		# Score candidates
		var scored: Array = []
		for nb in candidates:
			var nd: Vector2i = nb - current
			var base: float = _heuristic(nb, goal)
			# Wander early: prefer being farther from goal in first 60-70%
			if progress < 0.65:
				base = -base
			# Encourage turns after reaching minimum straight length
			if nd != last_dir and seg_len >= min_seg:
				base -= turn_bias
			# Encourage continuing until we satisfy min straight length
			if nd == last_dir and seg_len < min_seg:
				base -= 0.3
			# If we still need turns, prefer moves that turn
			if turns_count < min_turns:
				if nd != last_dir:
					base -= 0.6
				else:
					base += 0.15
			# Light randomness
			base += randf() * 0.2
			scored.append({ "cell": nb, "score": base, "dir": nd })
		scored.sort_custom(func(a, b): return a["score"] < b["score"])
		var chosen = scored[0]
		var next: Vector2i = chosen["cell"]
		var ndir: Vector2i = chosen["dir"]
		# Advance
		current = next
		if ndir == last_dir:
			seg_len += 1
		else:
			if last_dir != Vector2i(0, 0):
				turns_count += 1
			last_dir = ndir
			seg_len = 1
		cells_stack.append(current)
		dirs_stack.append(last_dir)
		seglen_stack.append(seg_len)
		turns_stack.append(turns_count)
		path.append(current)
		visited[current] = true
	# As a fallback, connect to goal if reachable by simple manhattan from last cell
	if path.back() != goal:
		var tail := _simple_manhattan(path.back(), goal)
		for i in range(1, tail.size()):
			var nb2: Vector2i = tail[i]
			if not _valid_move(path.back(), nb2, visited, cols, rows):
				return []
			path.append(nb2)
	return path

func _count_turns(p: Array[Vector2i]) -> int:
	if p.size() < 3:
		return 0
	var turns := 0
	var last_dir := p[1] - p[0]
	for i in range(2, p.size()):
		var dir := p[i] - p[i - 1]
		if dir != last_dir:
			turns += 1
			last_dir = dir
	return turns

func _max_straight_run(p: Array[Vector2i]) -> int:
	if p.size() < 2:
		return 0
	var last_dir := p[1] - p[0]
	var run := 1
	var best := 1
	for i in range(2, p.size()):
		var dir := p[i] - p[i - 1]
		if dir == last_dir:
			run += 1
		else:
			last_dir = dir
			run = 1
		if run > best:
			best = run
	return best

func _max_straight_tiles(p: Array[Vector2i]) -> int:
	if p.size() == 0:
		return 0
	if p.size() == 1:
		return 1
	var best := 2
	var current_len := 2
	var last_dir := p[1] - p[0]
	for i in range(2, p.size()):
		var dir := p[i] - p[i - 1]
		if dir == last_dir:
			current_len += 1
		else:
			last_dir = dir
			current_len = 2
		if current_len > best:
			best = current_len
	return best

func _would_exceed_max_straight(prefix: Array[Vector2i], next_cell: Vector2i, limit_tiles: int) -> bool:
	if prefix.is_empty():
		return false
	var last: Vector2i = prefix.back()
	var dir: Vector2i = next_cell - last
	if abs(dir.x) + abs(dir.y) != 1:
		return true
	var tiles: int = 2 # last + next
	for i in range(prefix.size() - 1, 0, -1):
		var a: Vector2i = prefix[i]
		var b: Vector2i = prefix[i - 1]
		if (a - b) == dir:
			tiles += 1
		else:
			break
	return tiles > limit_tiles
	
func _edge_sum2(cols: int, rows: int, cell: Vector2i) -> int:
	var left: int = cell.x
	var right: int = (cols - 1) - cell.x
	var top: int = cell.y
	var bottom: int = (rows - 1) - cell.y
	var horiz_min: int = min(left, right)
	var vert_min: int = min(top, bottom)
	return horiz_min + vert_min

func _open_area_score(origin: Vector2i, cols: int, rows: int, blocked: Dictionary, radius: int) -> float:
	# Local openness metric tuned to distinguish corridors vs broad regions.
	# Combines neighborhood density + straight run-room in 4 directions.
	if blocked.has(origin):
		return 0
	var score: float = 0.0
	var r: int = max(1, radius)
	var x0: int = max(0, origin.x - r)
	var x1: int = min(cols - 1, origin.x + r)
	var y0: int = max(0, origin.y - r)
	var y1: int = min(rows - 1, origin.y + r)
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			var c: Vector2i = Vector2i(x, y)
			var dman: int = abs(c.x - origin.x) + abs(c.y - origin.y)
			if dman > r:
				continue
			if blocked.has(c):
				continue
			# Weight nearby free cells higher than far cells.
			score += float((r + 1) - dman)
	# Add directional run-room to favor opening into wide lanes/chambers.
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var run: int = 0
		var cur: Vector2i = origin
		while run < (r + 2):
			cur += d
			if not _in_bounds(cur, cols, rows) or blocked.has(cur):
				break
			run += 1
		score += float(run) * 2.0
	return score

# True if placing [candidate] would be Moore-adjacent to any visited cell other than
# the step-from cell [current] or the chain predecessor [prev_cell] (for 90° corners).
# Used for live generation, rescue connector BFS, and forced steps so rescue cannot
# paint parallel path legs one tile apart.
func _violates_one_tile_buffer(candidate: Vector2i, current: Vector2i, prev_cell: Vector2i, visited: Dictionary) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nb: Vector2i = candidate + Vector2i(dx, dy)
			if nb == current:
				continue
			# Allow adjacency to the immediately previous tile to permit valid corner turns.
			if nb == prev_cell:
				continue
			if visited.has(nb):
				return true
	return false

func _future_exit_count(candidate: Vector2i, current: Vector2i, prev_cell: Vector2i, cols: int, rows: int, visited: Dictionary) -> int:
	var count: int = 0
	for d: Vector2i in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var n: Vector2i = candidate + d
		if n == current:
			continue
		if not _in_bounds(n, cols, rows):
			continue
		if visited.has(n):
			continue
		if _violates_one_tile_buffer(n, candidate, current, visited):
			continue
		count += 1
	return count

func _can_squeeze_near_edge(cell: Vector2i, cols: int, rows: int, visited: Dictionary) -> bool:
	# Near-edge (second-from-edge) is allowed only if same row/column already
	# has an occupied tile on the corresponding 3rd-from-edge lane.
	if cell.x == 1 and visited.has(Vector2i(2, cell.y)):
		return true
	if cell.x == cols - 2 and visited.has(Vector2i(cols - 3, cell.y)):
		return true
	if cell.y == 1 and visited.has(Vector2i(cell.x, 2)):
		return true
	if cell.y == rows - 2 and visited.has(Vector2i(cell.x, rows - 3)):
		return true
	return false

func _valid_move(from_cell: Vector2i, to_cell: Vector2i, path_set: Dictionary, cols: int, rows: int) -> bool:
	var dx: int = to_cell.x - from_cell.x
	var dy: int = to_cell.y - from_cell.y
	if abs(dx) + abs(dy) != 1:
		return false
	if _is_edge(to_cell, cols, rows) and to_cell != start_cell and to_cell != end_cell:
		return false
	for d: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		if path_set.has(to_cell + d):
			return false
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = to_cell + d
		if n == from_cell:
			continue
		if path_set.has(n):
			return false
		if not _in_bounds(n, cols, rows):
			continue
		if decor_cells.has(n):
			return false
		var to_is_end: bool = (to_cell == start_cell or to_cell == end_cell)
		if not to_is_end and _is_edge(n, cols, rows):
			return false
	return true

func _side_cells_for_move(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var dx: int = to_cell.x - from_cell.x
	var _dy: int = to_cell.y - from_cell.y
	if dx != 0:
		# moving horizontally; sides are up/down relative to screen
		return [Vector2i(to_cell.x, to_cell.y - 1), Vector2i(to_cell.x, to_cell.y + 1)]
	else:
		# moving vertically; sides are left/right relative to screen
		return [Vector2i(to_cell.x - 1, to_cell.y), Vector2i(to_cell.x + 1, to_cell.y)]

func _in_bounds(c: Vector2i, cols: int, rows: int) -> bool:
	return c.x >= 0 and c.x < cols and c.y >= 0 and c.y < rows

func _is_edge(c: Vector2i, cols: int, rows: int) -> bool:
	return c.x == 0 or c.y == 0 or c.x == cols - 1 or c.y == rows - 1

func _edge_id(c: Vector2i, cols: int, rows: int) -> int:
	if c.y == 0:
		return 0
	if c.y == rows - 1:
		return 1
	if c.x == 0:
		return 2
	if c.x == cols - 1:
		return 3
	return -1

func _required_start_end_distance(cols: int, rows: int) -> int:
	var half_grid: int = int(ceil(0.5 * float(cols + rows)))
	return max(min_start_end_distance, half_grid)

func _target_path_length(cols: int, rows: int) -> int:
	var usage: float = clamp(target_grid_usage, 0.05, 0.35)
	var by_grid: int = int(round(float(cols * rows) * usage))
	return max(75, min_path_tiles, by_grid)

func screen_to_cell(screen_pos: Vector2) -> Variant:
	return _screen_to_cell(screen_pos)

func _screen_to_cell(screen_pos: Vector2):
	var xform: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
	var world: Vector2 = xform * screen_pos
	if _config and _config.has_method("world_to_cell"):
		return _config.world_to_cell(world)
	var tile_size := 32
	var origin := Vector2(16, 16)
	var cols := 0
	var rows := 0
	if _config:
		tile_size = int(_config.tile_size)
		origin = _config.origin
		cols = int(_config.cols)
		rows = int(_config.rows)
	var local := world - origin
	if local.x < 0.0 or local.y < 0.0:
		return null
	var cell := Vector2i(int(floor(local.x / tile_size)), int(floor(local.y / tile_size)))
	if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
		return null
	return cell

func _cells_to_pairs(cells: Array) -> Array:
	var out: Array = []
	for c in cells:
		out.append([int(c.x), int(c.y)])
	return out

func _insert_path_cell(cell: Vector2i) -> bool:
	if path_cells.is_empty() or path_cells.has(cell):
		return false
	var cols: int = 0
	var rows: int = 0
	if _config:
		cols = int(_config.cols)
		rows = int(_config.rows)
	# Visible/editable behavior: insert only when it directly splices into the
	# ordered enemy route (between consecutive nodes) or extends an endpoint.
	# Apply the same path↔edge and path↔path spacing rules as procedural generation.
	if _is_cardinal_neighbor(cell, path_cells[0]):
		var t0: Array[Vector2i] = path_cells.duplicate()
		t0.insert(0, cell)
		if cols > 0 and rows > 0 and not _validate_path_spacing_geometry(t0, cols, rows):
			return false
		path_cells.insert(0, cell)
		start_cell = path_cells[0]
		return true
	if _is_cardinal_neighbor(cell, path_cells[path_cells.size() - 1]):
		var t1: Array[Vector2i] = path_cells.duplicate()
		t1.append(cell)
		if cols > 0 and rows > 0 and not _validate_path_spacing_geometry(t1, cols, rows):
			return false
		path_cells.append(cell)
		end_cell = path_cells[path_cells.size() - 1]
		return true
	for i in range(path_cells.size() - 1):
		var a: Vector2i = path_cells[i]
		var b: Vector2i = path_cells[i + 1]
		if _is_cardinal_neighbor(cell, a) and _is_cardinal_neighbor(cell, b):
			var t2: Array[Vector2i] = path_cells.duplicate()
			t2.insert(i + 1, cell)
			if cols > 0 and rows > 0 and not _validate_path_spacing_geometry(t2, cols, rows):
				return false
			path_cells.insert(i + 1, cell)
			return true
	return false

func _remove_path_cell(cell: Vector2i) -> bool:
	if path_cells.size() < 3 or not path_cells.has(cell):
		return false
	if cell == start_cell or cell == end_cell:
		return false
	var idx: int = path_cells.find(cell)
	if idx <= 0 or idx >= path_cells.size() - 1:
		return false
	var prev: Vector2i = path_cells[idx - 1]
	var next: Vector2i = path_cells[idx + 1]
	# Keep route contiguous after deletion.
	if not _is_cardinal_neighbor(prev, next):
		return false
	path_cells.remove_at(idx)
	return true

func _is_cardinal_neighbor(a: Vector2i, b: Vector2i) -> bool:
	return abs(a.x - b.x) + abs(a.y - b.y) == 1


func _sync_enemy_path_curve() -> void:
	_prune_locators_vs_path_buffer()
	var p: Path2D = get_node_or_null("../EditorPathPreview/Path")
	if p == null:
		return
	var c := Curve2D.new()
	if path_cells.is_empty():
		p.curve = c
		return
	var tile_size := 32
	var origin := Vector2(16, 16)
	if _config:
		tile_size = int(_config.tile_size)
		origin = _config.origin
	var raw: PackedVector2Array = PackedVector2Array()
	for cell in path_cells:
		raw.append(origin + Vector2(cell.x * tile_size + tile_size * 0.5, cell.y * tile_size + tile_size * 0.5))
	var smooth: PackedVector2Array = _smooth_polyline(raw, corner_round_strength, corner_round_passes + 1)
	for pt in smooth:
		c.add_point(pt)
	c.bake_interval = 4.0
	p.curve = c
	path_cells_changed.emit(path_cells.duplicate())

func _dict_from_path_cells() -> Dictionary:
	var d: Dictionary[Vector2i, bool] = {}
	for c in path_cells:
		d[c] = true
	return d

func _pairs_to_cells(arr: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p in arr:
		if p is Array and p.size() >= 2:
			out.append(Vector2i(int(p[0]), int(p[1])))
	return out

func _is_valid_start_end_pair(s: Vector2i, e: Vector2i, cols: int, rows: int, min_sep: int) -> bool:
	var s_edge: int = _edge_id(s, cols, rows)
	var e_edge: int = _edge_id(e, cols, rows)
	if s_edge == -1 or e_edge == -1:
		return false
	if s_edge == e_edge:
		return false
	return _heuristic(s, e) >= min_sep
