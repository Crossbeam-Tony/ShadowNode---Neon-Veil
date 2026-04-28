extends Node2D
## Three world-space rain layers (far -> mid -> near) based on the original drop renderer.
## Keeps the existing "real drops in world space" look while preserving depth and motion.

# Shared
@export var respawn_margin_world: float = 220.0
@export var vertical_spawn_extra_world: float = 900.0
@export var respawn_randomize_column: bool = true
@export var wind_clamp_margin_world: float = 520.0
@export_range(0.0, 2.0, 0.05) var parallax_strength: float = 1.0
@export_range(0.0, 1.5, 0.02) var parallax_pan_x_scale: float = 1.0
@export_range(0.0, 1.5, 0.02) var parallax_pan_y_scale: float = 0.0

# Far
@export_range(0, 512, 1) var far_drop_count: int = 40
@export var far_drop_streak_screen_px: float = 2.0
@export var far_drop_color: Color = Color(0.63, 0.72, 0.86, 0.42)
@export var far_fall_speed_min_screen_px: float = 175.0
@export var far_fall_speed_max_screen_px: float = 320.0
@export var far_wind_bias_screen_px: float = 7.0
@export var far_wind_jitter_screen_px: float = 12.0
## X pan lock amount: 0 = world-locked (pans off with map), 1 = screen-locked.
@export_range(0.0, 1.15, 0.01) var far_parallax_slip: float = 0.75
@export_range(0.0, 1.0, 0.01) var far_fade_start: float = 0.25

# Mid
@export_range(0, 512, 1) var mid_drop_count: int = 64
@export var mid_drop_streak_screen_px: float = 2.5
@export var mid_drop_color: Color = Color(0.66, 0.76, 0.9, 0.58)
@export var mid_fall_speed_min_screen_px: float = 220.0
@export var mid_fall_speed_max_screen_px: float = 420.0
@export var mid_wind_bias_screen_px: float = 9.0
@export var mid_wind_jitter_screen_px: float = 16.0
@export_range(0.0, 1.15, 0.01) var mid_parallax_slip: float = 0.5
@export_range(0.0, 1.0, 0.01) var mid_fade_start: float = 0.60

# Near
@export_range(0, 512, 1) var near_drop_count: int = 96
@export var near_drop_streak_screen_px: float = 3.0
@export var near_drop_color: Color = Color(0.72, 0.82, 0.95, 0.82)
@export var near_fall_speed_min_screen_px: float = 280.0
@export var near_fall_speed_max_screen_px: float = 560.0
@export var near_wind_bias_screen_px: float = 10.0
@export var near_wind_jitter_screen_px: float = 18.0
@export_range(0.0, 1.15, 0.01) var near_parallax_slip: float = 0.35
@export_range(0.0, 1.0, 0.01) var near_fade_start: float = 1.0

var _drops_far: Array[Dictionary] = []
var _drops_mid: Array[Dictionary] = []
var _drops_near: Array[Dictionary] = []
var _spawned: bool = false
var _pan_origin: Vector2 = Vector2.ZERO


func _ready() -> void:
	z_as_relative = false
	z_index = 48
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)


func _on_viewport_size_changed() -> void:
	_spawned = false


func _iso_level() -> Node:
	return get_parent()


func _tile_map() -> TileMap:
	var il: Node = _iso_level()
	if il == null:
		return null
	return il.get_node_or_null("YSort/Ground") as TileMap


func _camera() -> Camera2D:
	var il: Node = _iso_level()
	if il == null:
		return null
	return il.get_node_or_null("Camera2D") as Camera2D


func _map_bounds_global() -> Rect2:
	var il: Node = _iso_level()
	var tm: TileMap = _tile_map()
	if il == null or tm == null:
		return Rect2(-4000.0, -4000.0, 8000.0, 8000.0)
	var gw: int = maxi(1, int(il.get("grid_width")))
	var gh: int = maxi(1, int(il.get("grid_height")))
	var r: Rect2 = Rect2()
	var first: bool = true
	for c: Vector2i in [Vector2i.ZERO, Vector2i(gw, 0), Vector2i(gw, gh), Vector2i(0, gh)]:
		var gp: Vector2 = tm.to_global(tm.map_to_local(Vector2(c)))
		if first:
			r = Rect2(gp, Vector2.ZERO)
			first = false
		else:
			r = r.expand(gp)
	return r.grow(respawn_margin_world)


func _parallax_pan() -> Vector2:
	var cam: Camera2D = _camera()
	if cam == null:
		return Vector2.ZERO
	var pan: Vector2 = cam.get_screen_center_position() - _pan_origin
	pan.x *= parallax_pan_x_scale
	pan.y *= parallax_pan_y_scale
	return pan


func _pick_fall_speed_world(lo_px: float, hi_px: float) -> float:
	var cam: Camera2D = _camera()
	var zy: float = maxf(0.0001, cam.zoom.y) if cam != null else 1.0
	var lo: float = minf(lo_px, hi_px)
	var hi: float = maxf(lo_px, hi_px)
	## Keep rain speeds in a tight, fast band; large spread looked like mixed rain/snow.
	var mid: float = (lo + hi) * 0.5
	var spread: float = maxf(22.0, (hi - lo) * 0.22)
	var pick: float = randf_range(mid - spread, mid + spread)
	pick = clampf(pick, maxf(lo, 260.0), maxf(hi, 360.0))
	return pick / zy


func _pick_vx_world(bias_px: float, jitter_px: float) -> float:
	var cam: Camera2D = _camera()
	var zx: float = maxf(0.0001, cam.zoom.x) if cam != null else 1.0
	var j: float = maxf(0.0, jitter_px)
	var w: float = bias_px + randf_range(-j, j)
	return w / zx


func _rebuild_layer(drops: Array[Dictionary], count: int, lo_px: float, hi_px: float, bias_px: float, jitter_px: float) -> void:
	drops.clear()
	if count < 1:
		return
	var r: Rect2 = _map_bounds_global()
	var top: float = r.position.y - vertical_spawn_extra_world
	var bot: float = r.position.y + r.size.y + vertical_spawn_extra_world
	for _i in range(count):
		var x: float = randf_range(r.position.x, r.position.x + r.size.x)
		var y: float = randf_range(top, bot)
		drops.append({
			"gpos": Vector2(x, y),
			"spd": _pick_fall_speed_world(lo_px, hi_px),
			"vx": _pick_vx_world(bias_px, jitter_px),
		})


func _rebuild_all() -> void:
	_drops_far.clear()
	_drops_mid.clear()
	_drops_near.clear()
	_spawned = true
	var cam: Camera2D = _camera()
	_pan_origin = cam.get_screen_center_position() if cam != null else Vector2.ZERO
	_rebuild_layer(_drops_far, far_drop_count, far_fall_speed_min_screen_px, far_fall_speed_max_screen_px, far_wind_bias_screen_px, far_wind_jitter_screen_px)
	_rebuild_layer(_drops_mid, mid_drop_count, mid_fall_speed_min_screen_px, mid_fall_speed_max_screen_px, mid_wind_bias_screen_px, mid_wind_jitter_screen_px)
	_rebuild_layer(_drops_near, near_drop_count, near_fall_speed_min_screen_px, near_fall_speed_max_screen_px, near_wind_bias_screen_px, near_wind_jitter_screen_px)


func _process(delta: float) -> void:
	var cam: Camera2D = _camera()
	if cam == null:
		return
	if not _spawned:
		_rebuild_all()
	if _drops_far.is_empty() and _drops_mid.is_empty() and _drops_near.is_empty():
		queue_redraw()
		return
	var r: Rect2 = _map_bounds_global()
	var bottom: float = r.position.y + r.size.y + respawn_margin_world
	var top_spawn: float = r.position.y - vertical_spawn_extra_world
	var x_lo: float = r.position.x - wind_clamp_margin_world
	var x_hi: float = r.position.x + r.size.x + wind_clamp_margin_world
	_step_drops(_drops_far, delta, r, bottom, top_spawn, x_lo, x_hi, far_fall_speed_min_screen_px, far_fall_speed_max_screen_px, far_wind_bias_screen_px, far_wind_jitter_screen_px)
	_step_drops(_drops_mid, delta, r, bottom, top_spawn, x_lo, x_hi, mid_fall_speed_min_screen_px, mid_fall_speed_max_screen_px, mid_wind_bias_screen_px, mid_wind_jitter_screen_px)
	_step_drops(_drops_near, delta, r, bottom, top_spawn, x_lo, x_hi, near_fall_speed_min_screen_px, near_fall_speed_max_screen_px, near_wind_bias_screen_px, near_wind_jitter_screen_px)
	queue_redraw()


func _step_drops(
	drops: Array[Dictionary],
	delta: float,
	r: Rect2,
	bottom: float,
	top_spawn: float,
	x_lo: float,
	x_hi: float,
	lo_px: float,
	hi_px: float,
	wbias_px: float,
	wjitter_px: float,
) -> void:
	for d: Dictionary in drops:
		var p: Vector2 = d["gpos"] as Vector2
		var spd: float = float(d["spd"])
		var vx: float = float(d.get("vx", 0.0))
		p.x += vx * delta
		p.x = clampf(p.x, x_lo, x_hi)
		p.y += spd * delta
		if p.y > bottom:
			p.y = top_spawn
			p.x = randf_range(r.position.x, r.position.x + r.size.x) if respawn_randomize_column else p.x
			d["spd"] = _pick_fall_speed_world(lo_px, hi_px)
			d["vx"] = _pick_vx_world(wbias_px, wjitter_px)
		d["gpos"] = p


func _draw() -> void:
	var cam: Camera2D = _camera()
	if cam == null:
		return
	var zx: float = maxf(0.0001, cam.zoom.x)
	var zy: float = maxf(0.0001, cam.zoom.y)
	var pw: float = 1.0 / zx
	var pan: Vector2 = _parallax_pan()
	var vp: Viewport = get_viewport()
	var vis_size: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(640.0, 360.0)
	var vis_h_world: float = vis_size.y / zy
	var cam_y: float = cam.get_screen_center_position().y
	var vis_top: float = cam_y - vis_h_world * 0.5
	var vis_bottom: float = cam_y + vis_h_world * 0.5
	_draw_drop_list(_drops_far, maxf(1.0, far_drop_streak_screen_px) / zy, far_drop_color, pw * 2.0, pan, far_parallax_slip * parallax_strength, vis_top, vis_bottom, far_fade_start)
	_draw_drop_list(_drops_mid, maxf(1.0, mid_drop_streak_screen_px) / zy, mid_drop_color, pw, pan, mid_parallax_slip * parallax_strength, vis_top, vis_bottom, mid_fade_start)
	_draw_drop_list(_drops_near, maxf(1.0, near_drop_streak_screen_px) / zy, near_drop_color, pw, pan, near_parallax_slip * parallax_strength, vis_top, vis_bottom, near_fade_start)


func _draw_drop_list(
	drops: Array[Dictionary],
	ph: float,
	c: Color,
	pw: float,
	pan: Vector2,
	slip: float,
	vis_top: float,
	vis_bottom: float,
	fade_start: float,
) -> void:
	var s: float = maxf(0.0, slip)
	var fs: float = clampf(fade_start, 0.0, 1.0)
	var vis_span: float = maxf(1.0, vis_bottom - vis_top)
	for d: Dictionary in drops:
		var gp: Vector2 = d["gpos"] as Vector2
		var vg := Vector2(gp.x + pan.x * s, gp.y + pan.y * s)
		var t: float = clampf((vg.y - vis_top) / vis_span, 0.0, 1.0)
		var a_mul: float = 1.0
		if fs < 1.0 and t > fs:
			a_mul = 1.0 - ((t - fs) / (1.0 - fs))
			a_mul = clampf(a_mul, 0.0, 1.0)
		var col := Color(c.r, c.g, c.b, c.a * a_mul)
		if col.a <= 0.0:
			continue
		var lp: Vector2 = to_local(vg)
		draw_rect(Rect2(lp.x - pw * 0.5, lp.y - ph * 0.5, pw, ph), col)
