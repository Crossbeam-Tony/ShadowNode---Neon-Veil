extends Node2D
## Parent of the usual [code]Area2D[/code] [IsoEnemy] child: boids on the same baked route as [Path2D] walkers.

@export var sample_spacing_px: float = 6.0
## Extra lateral jitter at spawn (world units) so the pack starts loose.
@export var spawn_scatter_r_px: float = 42.0
## Persistent lane spread so the group doesn't collapse into single-file.
@export var crowd_lane_offset_max_px: float = 22.0
@export var lane_spring_k: float = 1.25
@export var lane_damp: float = 1.9
## Keep movers inside painted road width with a small inset.
@export var path_half_width_px: float = 18.0
@export var path_edge_buffer_px: float = 3.0

var _path2d: Path2D
var _brain: ParadeFlockBrain
## Total arclength of [Path2D] curve (matches [PathFollow2D] progress range).
var _curve_len: float = 0.0

var _vel: Vector2 = Vector2.ZERO
var _personal: float = 1.0
## Distance along the enemy curve (same units as [PathFollow2D].[member progress]).
var _route_progress: float = 0.0
var _enemy: Node2D
var _iso_level: Node
var _finished_notified: bool = false
var _rng_off: Vector2 = Vector2.ZERO
var _rng_ahead: float = 0.0
var _last_step_dist: float = 0.0
var _lane_offset_px: float = 0.0
var _lane_target_px: float = 0.0


func is_parade_mover() -> bool:
	return true


func _ready() -> void:
	add_to_group("parade_movers")
	## Towers target nodes in group "enemies". Parade movers proxy combat APIs to child Enemy.
	add_to_group("enemies")
	z_as_relative = false
	z_index = 24
	set_physics_process(true)
	_enemy = get_node_or_null("Enemy") as Node2D
	if _brain == null:
		_brain = _find_brain_in_parents()
	if _brain and _brain.is_inside_tree():
		_brain.register_mover(self)
	var rng: float = 0.13
	if _brain:
		rng = _brain.personal_speed_variation
	_personal = 1.0 + randf_range(-rng, rng)
	process_physics_priority = -3000


func take_damage(amount: int, hit_info: Variant = null) -> void:
	if is_instance_valid(_enemy) and _enemy.has_method("take_damage"):
		_enemy.call("take_damage", amount, hit_info)


func build_damage_hit_info(hit_global: Vector2) -> Dictionary:
	if is_instance_valid(_enemy) and _enemy.has_method("build_damage_hit_info"):
		var d: Variant = _enemy.call("build_damage_hit_info", hit_global)
		if d is Dictionary:
			return d as Dictionary
	return {"pos": hit_global, "zone": "body"}


func get_projectile_evade_chance(aim_assist_tracking: bool = false) -> float:
	if is_instance_valid(_enemy) and _enemy.has_method("get_projectile_evade_chance"):
		return float(_enemy.call("get_projectile_evade_chance", aim_assist_tracking))
	return 0.0


func targeting_evasion_for_attack(attack_kind: String) -> float:
	if is_instance_valid(_enemy) and _enemy.has_method("targeting_evasion_for_attack"):
		return float(_enemy.call("targeting_evasion_for_attack", attack_kind))
	return 0.0


func incoming_damage_multiplier_for_attack(attack_kind: String) -> float:
	if is_instance_valid(_enemy) and _enemy.has_method("incoming_damage_multiplier_for_attack"):
		return float(_enemy.call("incoming_damage_multiplier_for_attack", attack_kind))
	return 1.0


func get_balance_kill_reward() -> int:
	if is_instance_valid(_enemy) and _enemy.has_method("get_balance_kill_reward"):
		return int(_enemy.call("get_balance_kill_reward"))
	return -1


func get_path_velocity_world() -> Vector2:
	return _vel


func get_predicted_head_world(seconds_ahead: float) -> Vector2:
	return global_position + _vel * maxf(0.0, seconds_ahead)


func get_path_bridge_deck() -> int:
	if _iso_level and _iso_level.has_method("path_bridge_path_follow_z_index_at_world"):
		return int(_iso_level.call("path_bridge_path_follow_z_index_at_world", global_position))
	return 0


func _find_brain_in_parents() -> ParadeFlockBrain:
	var p: Node = get_parent()
	var depth: int = 0
	while p != null and depth < 9:
		var n: Node = p.get_node_or_null("ParadeFlockBrain")
		if n is ParadeFlockBrain:
			return n as ParadeFlockBrain
		p = p.get_parent()
		depth += 1
	return null


## Called by [IsoLevel] after [method add_child], before [method apply_initial_scatter].
func setup_parade_mover(p_path2d: Path2D, p_brain: ParadeFlockBrain, p_level: Node, p_scatter_local: Vector2) -> void:
	_path2d = p_path2d
	_brain = p_brain
	_iso_level = p_level
	if _path2d and _path2d.curve:
		_curve_len = _path2d.curve.get_baked_length()
	_rng_off = p_scatter_local
	_rng_ahead = randf_range(0.0, minf(3.0, _curve_len * 0.01))
	## Fixed lane slot per mover to prevent ping-pong lateral retargeting.
	var lane_max: float = _lane_limit_px()
	var slots: Array[float] = [-lane_max, -lane_max * 0.5, 0.0, lane_max * 0.5, lane_max]
	_lane_offset_px = slots[randi() % slots.size()]
	_lane_target_px = _lane_offset_px


func apply_initial_scatter() -> void:
	if _path2d == null or _path2d.curve == null:
		return
	var c: Curve2D = _path2d.curve
	_curve_len = c.get_baked_length()
	if _curve_len < 0.01:
		return
	var p0g: Vector2 = _path2d.to_global(c.sample_baked(0.0))
	var p1g: Vector2 = _path2d.to_global(c.sample_baked(minf(4.0, _curve_len)))
	var tangent: Vector2 = (p1g - p0g).normalized()
	if tangent.length_squared() < 1e-6:
		tangent = Vector2.RIGHT
	var perp: Vector2 = Vector2(-tangent.y, tangent.x)
	var lateral: float = randf_range(-1.0, 1.0) * spawn_scatter_r_px
	global_position = p0g + perp * lateral + _rng_off + tangent * _rng_ahead
	var pdat: Dictionary = _project_to_route(global_position)
	_route_progress = float(pdat.get("progress", 0.0))


func get_parade_step_distance() -> float:
	return _last_step_dist


func parade_get_velocity() -> Vector2:
	return _vel


func get_parade_path_progress() -> float:
	return _route_progress


func get_march_forward_world() -> Vector2:
	var d: Dictionary = _project_to_route(global_position)
	var t: Vector2 = d.get("tangent", Vector2.RIGHT) as Vector2
	return t if t.length_squared() > 1e-6 else Vector2.RIGHT


func parade_compute_steering_context() -> Dictionary:
	var d: Dictionary = _project_to_route(global_position)
	var forward: Vector2 = d.get("tangent", Vector2.RIGHT) as Vector2
	if forward.length_squared() < 1e-6:
		forward = Vector2.RIGHT
	else:
		forward = forward.normalized()
	var sl: float = 1.0
	if is_instance_valid(_enemy) and _enemy.has_method("parade_get_movement_slow_mul"):
		sl = float(_enemy.call("parade_get_movement_slow_mul"))
	return {
		"pos": global_position,
		"vel": _vel,
		"personal": _personal,
		"slow": sl,
		"march_forward": forward
	}


func _physics_process(delta: float) -> void:
	_last_step_dist = 0.0
	if _path2d == null or not is_instance_valid(_path2d) or _path2d.curve == null:
		return
	if _finished_notified:
		return
	_curve_len = _path2d.curve.get_baked_length()
	if _brain == null:
		_brain = _find_brain_in_parents()
	var acc: Vector2 = Vector2.ZERO
	if _brain and is_instance_valid(_brain):
		acc = _brain.get_steering_acceleration(self)
	else:
		var dd: Dictionary = _project_to_route(global_position)
		var fwd: Vector2 = ((dd.get("tangent", Vector2.RIGHT) as Vector2)).normalized()
		acc = (fwd * (80.0 * _personal) - _vel) * 2.0
	var dd_lane: Dictionary = _project_to_route(global_position)
	var fwd_lane: Vector2 = (dd_lane.get("tangent", Vector2.RIGHT) as Vector2).normalized()
	var perp_lane: Vector2 = Vector2(-fwd_lane.y, fwd_lane.x)
	var lane_max2: float = _lane_limit_px()
	_lane_offset_px = clampf(_lane_offset_px, -lane_max2, lane_max2)
	var lane_prog: float = float(dd_lane.get("progress", 0.0))
	var lane_pos: Vector2 = _path2d.to_global(_path2d.curve.sample_baked(clampf(lane_prog, 0.0, _curve_len)))
	var desired_lane_world: Vector2 = lane_pos + perp_lane * _lane_offset_px
	var lane_err_world: Vector2 = desired_lane_world - global_position
	var lateral_vel: float = _vel.dot(perp_lane)
	acc += perp_lane * (lane_err_world.dot(perp_lane) * lane_spring_k - lateral_vel * lane_damp)
	_vel += acc * delta
	var sl2: float = 1.0
	if is_instance_valid(_enemy) and _enemy.has_method("parade_get_movement_slow_mul"):
		sl2 = float(_enemy.call("parade_get_movement_slow_mul"))
	var mx: float = 220.0
	if _brain:
		mx = _brain.march_speed * _brain.max_speed_multiplier * sl2
	_vel = _vel.limit_length(maxf(4.0, mx))
	## Safety: never stall at spawn due zeroed steering/brain state.
	if _vel.length_squared() < 16.0:
		var dd2: Dictionary = _project_to_route(global_position)
		var fwd2: Vector2 = (dd2.get("tangent", Vector2.RIGHT) as Vector2).normalized()
		_vel = fwd2 * maxf(6.0, mx * 0.14)
	global_position += _vel * delta
	## Hard boundary: keep movers inside road +/- buffer.
	var lane_signed: float = (global_position - lane_pos).dot(perp_lane)
	var over: float = absf(lane_signed) - lane_max2
	if over > 0.0:
		global_position -= perp_lane * signf(lane_signed) * over
	_last_step_dist = _vel.length() * delta
	var pdat2: Dictionary = _project_to_route(global_position)
	_route_progress = float(pdat2.get("progress", 0.0))
	if _iso_level and _iso_level.has_method("path_bridge_path_follow_z_index_at_world"):
		z_index = int(_iso_level.call("path_bridge_path_follow_z_index_at_world", global_position))
	if _route_progress >= _curve_len - 0.55:
		_notify_end()


## Local search around previous [member _route_progress] (distance along curve in curve space).
func _project_to_route(p_global: Vector2) -> Dictionary:
	if _path2d == null or _path2d.curve == null:
		return {"progress": 0.0, "tangent": Vector2.RIGHT}
	var cl: float = _path2d.curve.get_baked_length()
	if cl < 0.01:
		return {"progress": 0.0, "tangent": Vector2.RIGHT}
	var center: float = clampf(_route_progress, 0.0, cl)
	var win: float = minf(72.0, cl * 0.5)
	var u0: float = maxf(0.0, center - win * 0.5)
	var u1: float = minf(cl, center + win * 0.5)
	var nsteps: int = 25
	var best_d2: float = 1e30
	var best_u: float = center
	for s: int in range(nsteps):
		var uu: float = lerpf(u0, u1, float(s) / float(maxi(1, nsteps - 1)))
		var q: Vector2 = _path2d.to_global(_path2d.curve.sample_baked(uu))
		var d2: float = q.distance_squared_to(p_global)
		if d2 < best_d2:
			best_d2 = d2
			best_u = uu
	var eps: float = 1.25
	var t0: float = maxf(0.0, best_u - eps)
	var t1: float = minf(cl, best_u + eps)
	var p0: Vector2 = _path2d.to_global(_path2d.curve.sample_baked(t0))
	var p1: Vector2 = _path2d.to_global(_path2d.curve.sample_baked(t1))
	var tng: Vector2 = p1 - p0
	if tng.length_squared() < 1e-6:
		tng = Vector2(1, 0)
	else:
		tng = tng.normalized()
	return {"progress": best_u, "tangent": tng}


func _notify_end() -> void:
	if _finished_notified:
		return
	_finished_notified = true
	if is_instance_valid(_enemy) and _enemy.has_method("parade_notify_route_end"):
		_enemy.call("parade_notify_route_end")


func _lane_limit_px() -> float:
	var road_limit: float = maxf(2.0, path_half_width_px - path_edge_buffer_px)
	return minf(crowd_lane_offset_max_px, road_limit)
