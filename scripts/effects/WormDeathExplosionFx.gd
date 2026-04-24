extends Node2D

@onready var _burst: CPUParticles2D = $Burst
@onready var _glow: CPUParticles2D = $GlowHalo
@export var debris_count: int = 22
@export_range(0.1, 2.0, 0.05) var explosion_radius_scale: float = 0.4
@export_range(0.5, 1.5, 0.01) var death_power_scale: float = 0.9
@export_range(0.6, 1.0, 0.01) var explosion_tempo_scale: float = 0.85
@export_range(1.0, 1.8, 0.01) var cinematic_spread_boost: float = 1.35
@export var carry_phase_seconds: float = 0.32
@export var carry_phase_drag: float = 0.52
@export var mid_phase_drag: float = 2.2
@export var late_phase_drag_boost: float = 3.0
@export var inherited_velocity_scale: float = 1.0
@export var inherited_velocity_scale_shrapnel: float = 1.2
@export_range(0.0, 1.0, 0.05) var inherited_directional_bias: float = 0.28
@export var debris_size_min: float = 3.0
@export var debris_size_max: float = 7.0
@export var debris_speed_min: float = 40.0
@export var debris_speed_max: float = 120.0
@export var debris_upward_min: float = 180.0
@export var debris_upward_max: float = 360.0
@export var debris_gravity: float = 820.0
@export var debris_bounce_damping: float = 0.58
@export var debris_ground_friction: float = 0.72
@export var debris_min_speed_after_bounce: float = 16.0
@export var debris_max_bounces: int = 3
@export var debris_arc_visual_scale: float = 1.25
@export var debris_lifetime: float = 1.35
@export var shrapnel_count_min: int = 3
@export var shrapnel_count_max: int = 9
@export var shrapnel_size_min: float = 1.3
@export var shrapnel_size_max: float = 2.4
@export var shrapnel_speed_min: float = 360.0
@export var shrapnel_speed_max: float = 620.0
@export var shrapnel_upward_min: float = 25.0
@export var shrapnel_upward_max: float = 95.0
@export var shrapnel_lifetime: float = 2.2
@export var shrapnel_skip_chance: float = 0.82
@export var shrapnel_skip_upward_min: float = 40.0
@export var shrapnel_skip_upward_max: float = 110.0
@export var shrapnel_max_skips: int = 10
@export var shrapnel_skip_friction: float = 0.93
@export var shrapnel_planar_steer_deg: float = 24.0
@export var shrapnel_drag_multiplier: float = 0.32
@export var shrapnel_drag_multiplier_min: float = 0.1
@export var shrapnel_drag_multiplier_max: float = 0.45
@export var shrapnel_snap_window_seconds: float = 0.012
@export var shrapnel_snap_drag_scale: float = 0.2
@export var shrapnel_immediate_brake: float = 5.4
@export var shrapnel_slide_time_min: float = 0.08
@export var shrapnel_slide_time_max: float = 0.28
@export var shrapnel_slide_friction: float = 8.8
@export var shrapnel_worm_collision_radius: float = 17.0
@export var shrapnel_worm_bounce_damping: float = 0.72
@export var shrapnel_worm_clear_height: float = 22.0
@export var shrapnel_worm_clear_band: float = 10.0
@export var shrapnel_overfly_chance: float = 0.45
@export var shrapnel_smoke_trail_length: int = 8
@export var shrapnel_smoke_trail_width: float = 1.25
@export var shrapnel_smoke_alpha: float = 0.2
@export var shrapnel_inherited_velocity_min: float = 0.18
@export var shrapnel_inherited_velocity_max: float = 0.55
@export var shrapnel_color_cycle_speed_min: float = 6.0
@export var shrapnel_color_cycle_speed_max: float = 14.0
@export var shrapnel_gravity_mul_min: float = 0.65
@export var shrapnel_gravity_mul_max: float = 1.45
@export var shrapnel_arc_mul_min: float = 0.75
@export var shrapnel_arc_mul_max: float = 1.55
@export var shrapnel_release_delay_min: float = 0.0
@export var shrapnel_release_delay_max: float = 0.08
@export var shrapnel_release_stagger_step: float = 0.02
@export var debris_release_delay_min: float = 0.0
@export var debris_release_delay_max: float = 0.1
@export var debris_head_pop_impulse_min: float = 65.0
@export var debris_head_pop_impulse_max: float = 235.0
@export var shrapnel_head_pop_impulse_min: float = 180.0
@export var shrapnel_head_pop_impulse_max: float = 520.0
@export_range(0.0, 1.0, 0.05) var bounce_forward_bias: float = 0.52
@export var bounce_forward_kick: float = 88.0
@export var hvr_distance_multiplier: float = 7.0
@export var death_profile_spread_min: float = 0.75
@export var death_profile_spread_max: float = 1.45
@export var death_profile_debris_count_min: float = 0.55
@export var death_profile_debris_count_max: float = 1.7
@export var death_profile_hvr_count_min: float = 0.45
@export var death_profile_hvr_count_max: float = 1.9
@export var death_profile_debris_size_min: float = 0.7
@export var death_profile_debris_size_max: float = 1.15
@export var death_profile_hvr_size_min: float = 0.65
@export var death_profile_hvr_size_max: float = 1.35
@export var death_profile_debris_speed_min: float = 0.65
@export var death_profile_debris_speed_max: float = 1.8
@export var death_profile_hvr_speed_min: float = 0.55
@export var death_profile_hvr_speed_max: float = 2.4
@export var burst_start_delay_min: float = 0.0
@export var burst_start_delay_max: float = 0.01
@export var glow_start_delay_min: float = 0.0
@export var glow_start_delay_max: float = 0.02

var _debris: Array = []
var _burst_done: bool = false
var _glow_done: bool = false
var _debris_done: bool = false
var _inherited_velocity: Vector2 = Vector2.ZERO
var _started: bool = false
## Iso scrap props: path cyan / pad magenta–purple / grid void — call before [code]add_child[/code].
var _palette_scrap_map_neon: bool = false


## Call on the instantiated explosion **before** adding it to the tree so burst + debris match the map.
func enable_scrap_map_palette() -> void:
	_palette_scrap_map_neon = true


func _scrap_map_sample_color() -> Color:
	var bases: Array[Color] = [
		Color(0.1, 0.88, 1.0, 1.0),
		Color(0.2, 1.0, 0.9, 1.0),
		Color(0.15, 0.92, 1.0, 1.0),
		Color(1.0, 0.28, 0.72, 1.0),
		Color(0.58, 0.32, 1.0, 1.0),
		Color(0.08, 0.52, 0.65, 1.0),
		Color(0.14, 0.75, 0.58, 1.0),
	]
	var base: Color = bases[randi() % bases.size()]
	var mul: float = randf_range(0.52, 1.38)
	return Color(
		clampf(base.r * mul, 0.0, 1.0),
		clampf(base.g * mul, 0.0, 1.0),
		clampf(base.b * mul, 0.0, 1.0),
		1.0
	)


func set_inherited_velocity(v: Vector2) -> void:
	if _started:
		var delta_v: Vector2 = v - _inherited_velocity
		_apply_inherited_velocity_delta(delta_v)
	_inherited_velocity = v

func _ready() -> void:
	z_as_relative = false
	z_index = 110
	set_process(true)
	if _burst:
		_burst.z_as_relative = false
		_burst.z_index = 1
	if _glow:
		_glow.z_as_relative = false
		_glow.z_index = 2
	call_deferred("_start_fx")

func _start_fx() -> void:
	if _started:
		return
	_started = true
	_configure_burst(_burst)
	_configure_glow(_glow)
	_spawn_debris()
	_burst.finished.connect(func(): _burst_done = true; _try_finish())
	_glow.finished.connect(func(): _glow_done = true; _try_finish())
	var burst_delay: float = randf_range(burst_start_delay_min, burst_start_delay_max)
	var glow_delay: float = randf_range(glow_start_delay_min, glow_start_delay_max)
	get_tree().create_timer(burst_delay).timeout.connect(func ():
		if is_inside_tree() and _burst:
			_burst.emitting = true
	)
	get_tree().create_timer(glow_delay).timeout.connect(func ():
		if is_inside_tree() and _glow:
			_glow.emitting = true
	)
	get_tree().create_timer(3.0).timeout.connect(func ():
		if is_inside_tree():
			queue_free()
	)

func _apply_inherited_velocity_delta(delta_v: Vector2) -> void:
	if delta_v.length_squared() <= 0.0001:
		return
	for d in _debris:
		if not d.has("vel"):
			continue
		var is_shrapnel_piece: bool = bool(d.get("shrapnel", false))
		var weight: float = inherited_velocity_scale_shrapnel if is_shrapnel_piece else inherited_velocity_scale
		d["vel"] = (d.get("vel", Vector2.ZERO) as Vector2) + delta_v * weight

func _process(delta: float) -> void:
	if _debris_done:
		return
	var sim_dt: float = delta * explosion_tempo_scale
	var any_alive: bool = false
	for d in _debris:
		if not bool(d.get("alive", false)):
			continue
		var age: float = float(d.get("age", 0.0)) + sim_dt
		if age < 0.0:
			age = 0.0
		var max_age: float = float(d.get("life", debris_lifetime))
		if age >= max_age:
			d["alive"] = false
			continue
		var pos: Vector2 = d.get("pos", Vector2.ZERO)
		var vel: Vector2 = d.get("vel", Vector2.ZERO)
		var z: float = float(d.get("z", 0.0))
		var vz: float = float(d.get("vz", 0.0))
		var ang: float = float(d.get("ang", 0.0))
		var ang_vel: float = float(d.get("ang_vel", 0.0))
		var is_shrapnel_piece: bool = bool(d.get("shrapnel", false))
		var age_ratio: float = clampf(age / maxf(0.01, max_age), 0.0, 1.0)
		var drag_now: float
		if age < carry_phase_seconds:
			drag_now = carry_phase_drag
		else:
			drag_now = mid_phase_drag + age_ratio * late_phase_drag_boost
		if is_shrapnel_piece:
			drag_now *= float(d.get("drag_mul", shrapnel_drag_multiplier))
			if age < shrapnel_snap_window_seconds:
				drag_now *= shrapnel_snap_drag_scale
			else:
				drag_now += shrapnel_immediate_brake
		var piece_gravity: float = debris_gravity * float(d.get("grav_mul", 1.0))
		z += vz * sim_dt
		vz -= piece_gravity * sim_dt
		vel *= exp(-drag_now * sim_dt)
		pos += vel * sim_dt
		if vel.length_squared() > 0.0001:
			var flow_dir_now: Vector2 = (d.get("flow_dir", vel.normalized()) as Vector2).lerp(vel.normalized(), 0.35).normalized()
			d["flow_dir"] = flow_dir_now
		if is_shrapnel_piece:
			var travel_accum: float = float(d.get("travel_accum", 0.0))
			travel_accum += vel.length() * sim_dt
			d["travel_accum"] = travel_accum
			var travel_cap: float = float(d.get("travel_cap", -1.0))
			if travel_cap > 0.0 and travel_accum >= travel_cap:
				d["alive"] = false
				continue
		ang += ang_vel * sim_dt
		if is_shrapnel_piece:
			var trail: PackedVector2Array = d.get("trail", PackedVector2Array())
			trail.append(pos + Vector2(0.0, -z * debris_arc_visual_scale))
			while trail.size() > maxi(2, shrapnel_smoke_trail_length):
				trail.remove_at(0)
			d["trail"] = trail
		if is_shrapnel_piece:
			var collide_out: Dictionary = _resolve_worm_collision(pos, vel, z)
			pos = collide_out.get("pos", pos)
			vel = collide_out.get("vel", vel)
			ang_vel += float(collide_out.get("ang_impulse", 0.0))
		if z <= 0.0:
			z = 0.0
			var bounces: int = int(d.get("bounces", 0))
			var is_shrapnel_hit: bool = is_shrapnel_piece
			if is_shrapnel_hit:
				var slide_t: float = float(d.get("slide_t", 0.0))
				if slide_t > 0.0:
					slide_t = maxf(0.0, slide_t - sim_dt)
					var slide_fric_piece: float = float(d.get("slide_friction", shrapnel_slide_friction))
					vel *= maxf(0.0, 1.0 - slide_fric_piece * sim_dt)
					ang_vel *= 0.9
					d["slide_t"] = slide_t
					if vel.length() < debris_min_speed_after_bounce * 0.7 and slide_t <= 0.0:
						d["alive"] = false
					d["bounces"] = bounces
					d["z"] = z
					d["vz"] = 0.0
					d["vel"] = vel
					d["ang_vel"] = ang_vel
					d["age"] = age
					d["pos"] = pos
					d["ang"] = ang
					if bool(d.get("alive", false)):
						any_alive = true
					continue
				var skips_left: int = int(d.get("skips_left", 0))
				var piece_skip_chance: float = float(d.get("skip_chance", shrapnel_skip_chance))
				if skips_left > 0 and vel.length() > debris_min_speed_after_bounce and randf() < piece_skip_chance:
					vz = randf_range(shrapnel_skip_upward_min, shrapnel_skip_upward_max) * explosion_radius_scale
					var steer_deg_piece: float = float(d.get("steer_deg", shrapnel_planar_steer_deg))
					var skip_friction_piece: float = float(d.get("skip_friction", shrapnel_skip_friction))
					var bounce_bias_piece: float = float(d.get("bounce_bias", bounce_forward_bias))
					var bounce_kick_piece: float = float(d.get("bounce_kick", bounce_forward_kick))
					var steer: float = deg_to_rad(randf_range(-steer_deg_piece, steer_deg_piece))
					vel = vel.rotated(steer) * skip_friction_piece
					var piece_fwd: Vector2 = d.get("flow_dir", vel.normalized())
					if piece_fwd.length_squared() > 0.0001:
						piece_fwd = piece_fwd.normalized()
						vel = vel.lerp(piece_fwd * vel.length(), bounce_bias_piece)
						vel += piece_fwd * bounce_kick_piece * randf_range(0.6, 1.35)
					vel = vel.rotated(deg_to_rad(randf_range(-14.0, 14.0)))
					ang_vel *= 0.9
					d["skips_left"] = skips_left - 1
					d["bounces"] = bounces + 1
					d["z"] = z
					d["vz"] = vz
					d["vel"] = vel
					d["ang_vel"] = ang_vel
					d["age"] = age
					d["pos"] = pos
					d["ang"] = ang
					any_alive = true
					continue
				var slide_mul_piece: float = float(d.get("slide_time_mul", 1.0))
				d["slide_t"] = randf_range(shrapnel_slide_time_min, shrapnel_slide_time_max) * slide_mul_piece
				d["skips_left"] = 0
				d["bounces"] = bounces + 1
				d["z"] = z
				d["vz"] = 0.0
				d["vel"] = vel
				d["ang_vel"] = ang_vel
				d["age"] = age
				d["pos"] = pos
				d["ang"] = ang
				any_alive = true
				continue
			if bounces < debris_max_bounces and absf(vz) > debris_min_speed_after_bounce and vz < 0.0:
				var piece_bounce_damping: float = float(d.get("bounce_damping", debris_bounce_damping))
				var piece_ground_friction: float = float(d.get("ground_friction", debris_ground_friction))
				var piece_kick_min: float = float(d.get("kick_min", 4.0))
				var piece_kick_max: float = float(d.get("kick_max", 14.0))
				var piece_turn_jitter: float = float(d.get("bounce_turn_jitter_deg", 10.0))
				vz = -vz * piece_bounce_damping
				vel *= piece_ground_friction
				vel += Vector2.RIGHT.rotated(randf() * TAU) * randf_range(piece_kick_min, piece_kick_max)
				var bounce_bias_piece_base: float = float(d.get("bounce_bias", bounce_forward_bias))
				var bounce_kick_piece_base: float = float(d.get("bounce_kick", bounce_forward_kick))
				var piece_fwd2: Vector2 = d.get("flow_dir", vel.normalized())
				if piece_fwd2.length_squared() > 0.0001:
					piece_fwd2 = piece_fwd2.normalized()
					vel = vel.lerp(piece_fwd2 * vel.length(), bounce_bias_piece_base * 0.75)
					vel += piece_fwd2 * bounce_kick_piece_base * randf_range(0.45, 1.15)
				vel = vel.rotated(deg_to_rad(randf_range(-piece_turn_jitter, piece_turn_jitter)))
				ang_vel *= 0.78
				d["bounces"] = bounces + 1
			else:
				vz = 0.0
				vel *= 0.9
				ang_vel *= 0.92
				if vel.length() < debris_min_speed_after_bounce:
					d["alive"] = false
		d["age"] = age
		d["pos"] = pos
		d["vel"] = vel
		d["z"] = z
		d["vz"] = vz
		d["ang"] = ang
		d["ang_vel"] = ang_vel
		if bool(d.get("alive", false)):
			any_alive = true
	_debris_done = not any_alive
	queue_redraw()
	_try_finish()

func _draw() -> void:
	if _debris.is_empty():
		return
	for d in _debris:
		if not bool(d.get("alive", false)):
			continue
		var pos: Vector2 = d.get("pos", Vector2.ZERO)
		var z: float = float(d.get("z", 0.0))
		var age: float = float(d.get("age", 0.0))
		var life: float = float(d.get("life", debris_lifetime))
		var t: float = clamp(age / maxf(0.01, life), 0.0, 1.0)
		var is_shrapnel: bool = bool(d.get("shrapnel", false))
		var c: Color = d.get("color", Color(1.0, 0.55, 0.15, 1.0))
		if is_shrapnel:
			c = _cycle_shrapnel_color(d, age)
		var bm: float = float(d.get("bright_mul", 1.0))
		c = Color(clampf(c.r * bm, 0.0, 1.0), clampf(c.g * bm, 0.0, 1.0), clampf(c.b * bm, 0.0, 1.0), c.a)
		c.a *= (1.0 - t)
		var shadow_alpha: float = 0.26 * (1.0 - t)
		var size: float = float(d.get("size", 3.0))
		var ang: float = float(d.get("ang", 0.0))
		var aspect: float = float(d.get("aspect", 1.0))
		var cut: float = float(d.get("cut", 0.0))
		var arc_mul_piece: float = float(d.get("arc_mul", 1.0))
		var air_offset: float = z * debris_arc_visual_scale * arc_mul_piece
		var shadow_rect := Rect2(pos - Vector2(size * 0.65, size * 0.22), Vector2(size * 1.3, size * 0.44))
		var sh_col: Color = Color(0.04, 0.03, 0.09, shadow_alpha) if _palette_scrap_map_neon else Color(0.05, 0.02, 0.02, shadow_alpha)
		draw_rect(shadow_rect, sh_col, true)
		var debris_pos: Vector2 = pos + Vector2(0.0, -air_offset)
		var w: float = size * aspect
		var h: float = size * (2.0 - aspect)
		var hw: float = maxf(1.0, w * 0.5)
		var hh: float = maxf(1.0, h * 0.5)
		var cut_px: float = minf(minf(hw, hh) * 0.6, cut)
		var local: PackedVector2Array = PackedVector2Array([
			Vector2(-hw + cut_px, -hh),
			Vector2(hw, -hh + cut_px),
			Vector2(hw - cut_px, hh),
			Vector2(-hw, hh - cut_px)
		])
		var poly_shadow: PackedVector2Array = PackedVector2Array()
		var poly_outer: PackedVector2Array = PackedVector2Array()
		var poly_inner: PackedVector2Array = PackedVector2Array()
		for p0 in local:
			var rp: Vector2 = p0.rotated(ang)
			poly_shadow.append(pos + Vector2(rp.x, rp.y * 0.28))
			poly_outer.append(debris_pos + rp)
			poly_inner.append(debris_pos + rp * 0.72)
		var sh_poly: Color = Color(0.04, 0.03, 0.09, shadow_alpha) if _palette_scrap_map_neon else Color(0.05, 0.02, 0.02, shadow_alpha)
		var out_poly: Color = Color(0.08, 0.1, 0.18, c.a) if _palette_scrap_map_neon else Color(0.1, 0.04, 0.03, c.a)
		draw_colored_polygon(poly_shadow, sh_poly)
		draw_colored_polygon(poly_outer, out_poly)
		draw_colored_polygon(poly_inner, c)
		if is_shrapnel:
			var trail_pts: PackedVector2Array = d.get("trail", PackedVector2Array())
			if trail_pts.size() >= 2:
				var smoke_a: float = shrapnel_smoke_alpha * (1.0 - t)
				var smoke_col: Color = Color(0.14, 0.11, 0.22, smoke_a) if _palette_scrap_map_neon else Color(0.25, 0.23, 0.22, smoke_a)
				draw_polyline(trail_pts, smoke_col, shrapnel_smoke_trail_width, true)
			var streak_to: Vector2 = debris_pos - (d.get("vel", Vector2.ZERO) as Vector2).normalized() * (size * 1.4)
			var streak_col: Color = Color(0.45, 0.92, 1.0, c.a * 0.78) if _palette_scrap_map_neon else Color(1.0, 0.85, 0.5, c.a * 0.75)
			draw_line(debris_pos, streak_to, streak_col, 1.0)

func _spawn_debris() -> void:
	_debris.clear()
	var death_spread_mul: float = randf_range(death_profile_spread_min, death_profile_spread_max)
	var death_debris_count_mul: float = randf_range(death_profile_debris_count_min, death_profile_debris_count_max)
	var death_hvr_count_mul: float = randf_range(death_profile_hvr_count_min, death_profile_hvr_count_max)
	var death_debris_size_mul: float = randf_range(death_profile_debris_size_min, death_profile_debris_size_max)
	var death_hvr_size_mul: float = randf_range(death_profile_hvr_size_min, death_profile_hvr_size_max)
	var death_debris_speed_mul: float = randf_range(death_profile_debris_speed_min, death_profile_debris_speed_max)
	var death_hvr_speed_mul: float = randf_range(death_profile_hvr_speed_min, death_profile_hvr_speed_max)
	var spread_scale: float = explosion_radius_scale * cinematic_spread_boost * death_spread_mul
	var inherited_base: Vector2 = _inherited_velocity * inherited_velocity_scale
	var inherited_shrapnel: Vector2 = _inherited_velocity * inherited_velocity_scale_shrapnel
	var inherited_dir: Vector2 = _inherited_velocity.normalized()
	var debris_count_this_death: int = maxi(0, int(round(float(debris_count) * death_debris_count_mul)))
	for i in range(debris_count_this_death):
		var dir: Vector2 = Vector2.RIGHT.rotated(randf() * TAU)
		if inherited_dir.length_squared() > 0.0001:
			dir = dir.lerp(inherited_dir, inherited_directional_bias).normalized()
		var pop_impulse: float = randf_range(debris_head_pop_impulse_min, debris_head_pop_impulse_max) * spread_scale * randf_range(0.75, 1.8) * death_debris_speed_mul * death_power_scale
		var carry_mix: float = randf_range(0.45, 1.1)
		var release_delay_debris: float = randf_range(debris_release_delay_min, debris_release_delay_max)
		var size: float = randf_range(debris_size_min, debris_size_max) * death_debris_size_mul * randf_range(0.75, 1.35)
		var hue_jitter: float = randf_range(-0.06, 0.06)
		var col: Color
		var chunk_bright: float = 1.0
		if _palette_scrap_map_neon:
			col = _scrap_map_sample_color()
			chunk_bright = randf_range(0.72, 1.22)
		else:
			col = Color.from_hsv(0.07 + hue_jitter, 0.85, randf_range(0.7, 1.0), 1.0)
		_debris.append({
			"alive": true,
			"age": -release_delay_debris,
			"life": debris_lifetime * randf_range(0.7, 1.5),
			"pos": Vector2.ZERO + dir * randf_range(0.6, 7.8) * spread_scale,
			"vel": inherited_base * carry_mix + dir * pop_impulse,
			"z": randf_range(0.0, 10.0) * spread_scale,
			"vz": randf_range(debris_upward_min, debris_upward_max) * spread_scale * randf_range(0.55, 1.75),
			"size": minf(size, debris_size_max * 1.1),
			"aspect": randf_range(0.75, 1.35),
			"cut": randf_range(0.2, 1.6),
			"ang": randf_range(0.0, TAU),
			"ang_vel": randf_range(-7.0, 7.0),
			"bounces": 0,
			"color": col,
			"bright_mul": chunk_bright,
			"flow_dir": dir,
			"ground_friction": clampf(debris_ground_friction * randf_range(0.62, 1.22), 0.35, 0.95),
			"bounce_damping": clampf(debris_bounce_damping * randf_range(0.65, 1.3), 0.3, 0.95),
			"kick_min": randf_range(1.0, 8.0),
			"kick_max": randf_range(9.0, 26.0),
			"bounce_turn_jitter_deg": randf_range(6.0, 28.0),
			"bounce_bias": clampf(bounce_forward_bias * randf_range(0.15, 0.9), 0.05, 0.8),
			"bounce_kick": bounce_forward_kick * randf_range(0.2, 0.95),
			"grav_mul": randf_range(0.45, 1.75),
			"shrapnel": false
		})
	var hvr_count_profile_min: int = maxi(0, int(round(float(shrapnel_count_min) * death_hvr_count_mul)))
	var hvr_count_profile_max: int = maxi(hvr_count_profile_min, int(round(float(shrapnel_count_max) * death_hvr_count_mul)))
	var hvr_count: int = randi_range(hvr_count_profile_min, hvr_count_profile_max)
	var hvr_base_angle: float = randf() * TAU
	for j in range(maxi(0, hvr_count)):
		var spread_step: float = TAU / maxf(1.0, float(hvr_count))
		var lane_angle: float = hvr_base_angle + spread_step * float(j)
		var lane_jitter: float = randf_range(-spread_step * 0.35, spread_step * 0.35)
		var dir2: Vector2 = Vector2.RIGHT.rotated(lane_angle + lane_jitter)
		# HVR can launch in any direction; forward momentum influence varies per shard.
		var inherited_mix: float = randf_range(shrapnel_inherited_velocity_min, shrapnel_inherited_velocity_max)
		if inherited_dir.length_squared() > 0.0001 and inherited_mix > 0.0:
			# Keep some forward influence, but preserve opposite-direction lanes.
			dir2 = dir2.lerp(inherited_dir, inherited_mix * 0.03).normalized()
		var hvr_drag_mul: float = randf_range(shrapnel_drag_multiplier_min, shrapnel_drag_multiplier_max) * randf_range(0.6, 1.1)
		var hvr_skip_chance: float = clampf(shrapnel_skip_chance * randf_range(0.35, 1.55), 0.02, 0.99)
		var hvr_life: float = shrapnel_lifetime * hvr_distance_multiplier * randf_range(0.5, 1.35)
		var hvr_color_phase: float = randf() * TAU
		var hvr_cycle_speed: float = randf_range(shrapnel_color_cycle_speed_min, shrapnel_color_cycle_speed_max)
		var inherited_piece: Vector2 = _inherited_velocity * inherited_velocity_scale_shrapnel * inherited_mix
		var grav_mul_piece: float = randf_range(shrapnel_gravity_mul_min, shrapnel_gravity_mul_max)
		var arc_mul_piece: float = randf_range(shrapnel_arc_mul_min, shrapnel_arc_mul_max)
		var steer_deg_piece: float = shrapnel_planar_steer_deg * randf_range(0.65, 1.7)
		var skip_friction_piece: float = clampf(shrapnel_skip_friction * randf_range(0.72, 1.1), 0.4, 0.995)
		var slide_fric_piece: float = shrapnel_slide_friction * randf_range(0.85, 1.65)
		var slide_time_mul_piece: float = randf_range(0.45, 1.1)
		var per_piece_stagger: float = float(j) * shrapnel_release_stagger_step * randf_range(0.75, 1.25)
		var release_delay: float = randf_range(shrapnel_release_delay_min, shrapnel_release_delay_max) + per_piece_stagger
		var hvr_pop_impulse: float = randf_range(shrapnel_head_pop_impulse_min, shrapnel_head_pop_impulse_max) * spread_scale * randf_range(0.8, 2.8) * death_hvr_speed_mul * death_power_scale
		var hvr_carry_mix: float = randf_range(0.35, 1.3)
		var hvr_skip_count_piece: int = maxi(1, int(round(float(shrapnel_max_skips) * hvr_distance_multiplier * randf_range(0.45, 1.7))))
		var hvr_bounce_bias_piece: float = clampf(bounce_forward_bias * randf_range(0.18, 0.85), 0.08, 0.8)
		var hvr_bounce_kick_piece: float = bounce_forward_kick * randf_range(0.25, 1.35)
		var hvr_travel_cap: float = spread_scale * randf_range(260.0, 1500.0) * hvr_distance_multiplier
		_debris.append({
			"alive": true,
			"age": -release_delay,
			"life": hvr_life,
			"pos": Vector2.ZERO + dir2 * randf_range(0.5, 12.0) * spread_scale,
			"vel": inherited_piece * hvr_carry_mix + dir2 * hvr_pop_impulse,
			"z": randf_range(0.0, 7.0) * spread_scale,
			"vz": randf_range(shrapnel_upward_min, shrapnel_upward_max) * spread_scale * randf_range(0.45, 2.2),
			"size": minf(randf_range(shrapnel_size_min, shrapnel_size_max) * death_hvr_size_mul * randf_range(0.6, 1.6), shrapnel_size_max * 1.4),
			"aspect": randf_range(0.55, 1.65),
			"cut": randf_range(0.0, 1.4),
			"ang": randf_range(0.0, TAU),
			"ang_vel": randf_range(-42.0, 42.0) * randf_range(0.3, 2.5),
			"bounces": 0,
			"color": _scrap_map_sample_color() if _palette_scrap_map_neon else Color(1.0, 0.92, 0.7, 1.0),
			"flow_dir": dir2,
			"shrapnel": true,
			"bright_mul": (randf_range(0.55, 1.35) if _palette_scrap_map_neon else 1.0),
			"skips_left": hvr_skip_count_piece,
			"skip_chance": hvr_skip_chance,
			"drag_mul": hvr_drag_mul,
			"grav_mul": grav_mul_piece,
			"arc_mul": arc_mul_piece,
			"steer_deg": steer_deg_piece,
			"skip_friction": skip_friction_piece,
			"bounce_bias": hvr_bounce_bias_piece,
			"bounce_kick": hvr_bounce_kick_piece,
			"ground_friction": clampf(debris_ground_friction * randf_range(0.55, 1.2), 0.35, 0.95),
			"bounce_damping": clampf(debris_bounce_damping * randf_range(0.6, 1.35), 0.25, 0.95),
			"kick_min": randf_range(1.0, 7.0),
			"kick_max": randf_range(8.0, 24.0),
			"bounce_turn_jitter_deg": randf_range(8.0, 34.0),
			"travel_cap": hvr_travel_cap,
			"slide_friction": slide_fric_piece,
			"slide_time_mul": slide_time_mul_piece,
			"color_phase": hvr_color_phase,
			"color_cycle_speed": hvr_cycle_speed,
			"slide_t": 0.0,
			"trail": PackedVector2Array()
		})

func _cycle_shrapnel_color(d: Dictionary, age: float) -> Color:
	var phase: float = float(d.get("color_phase", 0.0))
	var cyc_speed: float = float(d.get("color_cycle_speed", 8.0))
	var t0: float = age * cyc_speed + phase
	var c0: Color
	var c1: Color
	var c2: Color
	if _palette_scrap_map_neon:
		c0 = Color(0.12, 0.9, 1.0, 1.0)
		c1 = Color(1.0, 0.32, 0.78, 1.0)
		c2 = Color(0.52, 0.36, 1.0, 1.0)
	else:
		c0 = Color(1.0, 0.28, 0.1, 1.0)
		c1 = Color(1.0, 0.9, 0.2, 1.0)
		c2 = Color(1.0, 0.75, 0.18, 1.0)
	var w0: float = maxf(0.0, sin(t0) * 0.5 + 0.5)
	var w1: float = maxf(0.0, sin(t0 + 2.0944) * 0.5 + 0.5)
	var w2: float = maxf(0.0, sin(t0 + 4.1888) * 0.5 + 0.5)
	var sum: float = maxf(0.001, w0 + w1 + w2)
	return Color(
		(c0.r * w0 + c1.r * w1 + c2.r * w2) / sum,
		(c0.g * w0 + c1.g * w1 + c2.g * w2) / sum,
		(c0.b * w0 + c1.b * w1 + c2.b * w2) / sum,
		1.0
	)

func _resolve_worm_collision(pos_local: Vector2, vel_local: Vector2, z_height: float) -> Dictionary:
	var result := {"pos": pos_local, "vel": vel_local, "ang_impulse": 0.0}
	var scene: Node = get_tree().current_scene
	if scene == null:
		return result
	var world_pos: Vector2 = global_position + pos_local
	for n in get_tree().get_nodes_in_group("enemies"):
		var e: Node2D = n as Node2D
		if e == null or not is_instance_valid(e):
			continue
		var to_piece: Vector2 = world_pos - e.global_position
		var dist: float = to_piece.length()
		if dist <= 0.001 or dist > shrapnel_worm_collision_radius:
			continue
		# Depth cue: some planar ricochets skim just over worms.
		var clear_min: float = shrapnel_worm_clear_height - shrapnel_worm_clear_band * 0.5
		var clear_max: float = shrapnel_worm_clear_height + shrapnel_worm_clear_band * 0.5
		if z_height >= clear_min and z_height <= clear_max and randf() < shrapnel_overfly_chance:
			continue
		var normal: Vector2 = to_piece / dist
		var vdot: float = vel_local.dot(normal)
		if vdot >= 0.0:
			continue
		vel_local = vel_local - (1.0 + shrapnel_worm_bounce_damping) * vdot * normal
		world_pos = e.global_position + normal * (shrapnel_worm_collision_radius + 0.5)
		result["ang_impulse"] = randf_range(-6.0, 6.0)
		break
	result["vel"] = vel_local
	result["pos"] = world_pos - global_position
	return result

func _try_finish() -> void:
	if _burst_done and _glow_done and _debris_done:
		queue_free()

func _configure_burst(p: CPUParticles2D) -> void:
	p.one_shot = true
	p.emitting = false
	p.amount = 34
	p.lifetime = 0.72
	p.explosiveness = 0.42
	p.randomness = 0.7
	p.lifetime_randomness = 0.4
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, 55)
	p.initial_velocity_min = 18.0 * explosion_radius_scale * death_power_scale
	p.initial_velocity_max = 95.0 * explosion_radius_scale * death_power_scale
	p.angular_velocity_min = -12.0
	p.angular_velocity_max = 12.0
	p.scale_amount_min = 1.8
	p.scale_amount_max = 4.2
	if _palette_scrap_map_neon:
		var bb: float = randf_range(0.68, 1.25)
		p.color = Color(clampf(0.2 * bb, 0.0, 1.0), clampf(0.88 * bb, 0.0, 1.0), clampf(1.0 * bb, 0.0, 1.0), 1.0)
	else:
		p.color = Color(1.0, 0.55, 0.15, 1.0)
	p.color_ramp = _death_gradient_core()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 10.0 * explosion_radius_scale

func _configure_glow(p: CPUParticles2D) -> void:
	p.one_shot = true
	p.emitting = false
	p.amount = 36
	p.lifetime = 0.62
	p.explosiveness = 0.35
	p.randomness = 0.55
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 4.0 * explosion_radius_scale * death_power_scale
	p.initial_velocity_max = 24.0 * explosion_radius_scale * death_power_scale
	p.scale_amount_min = 5.0
	p.scale_amount_max = 14.0
	if _palette_scrap_map_neon:
		var gb: float = randf_range(0.62, 1.18)
		p.color = Color(clampf(0.75 * gb, 0.0, 1.0), clampf(0.4 * gb, 0.0, 1.0), clampf(1.0 * gb, 0.0, 1.0), clampf(0.55 * gb, 0.0, 1.0))
	else:
		p.color = Color(1.0, 0.75, 0.35, 0.55)
	p.color_ramp = _death_gradient_glow()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 6.0 * explosion_radius_scale

func _death_gradient_core() -> Gradient:
	var g := Gradient.new()
	if _palette_scrap_map_neon:
		g.colors = PackedColorArray([
			Color(0.95, 1.0, 1.0, 1.0),
			Color(0.2, 0.88, 1.0, 1.0),
			Color(0.82, 0.22, 0.92, 0.82),
			Color(0.03, 0.02, 0.1, 0.0)
		])
	else:
		g.colors = PackedColorArray([
			Color(1.0, 0.98, 0.92, 1.0),
			Color(1.0, 0.55, 0.12, 1.0),
			Color(0.85, 0.15, 0.05, 0.75),
			Color(0.35, 0.02, 0.02, 0.0)
		])
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	return g

func _death_gradient_glow() -> Gradient:
	var g := Gradient.new()
	if _palette_scrap_map_neon:
		g.colors = PackedColorArray([
			Color(0.55, 0.95, 1.0, 0.72),
			Color(0.65, 0.3, 0.95, 0.42),
			Color(0.06, 0.04, 0.14, 0.0)
		])
	else:
		g.colors = PackedColorArray([
			Color(1.0, 0.9, 0.5, 0.7),
			Color(1.0, 0.4, 0.1, 0.4),
			Color(0.6, 0.1, 0.05, 0.0)
		])
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	return g
